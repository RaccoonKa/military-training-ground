class_name RtsCamera
extends Node3D

enum ViewMode {
	THIRD_PERSON,
	FIRST_PERSON,
}

signal view_mode_changed(mode: ViewMode)

const FIXED_DRONE_ALTITUDE_AGL: float = 55.0
const ALTITUDE_SMOOTH: float = 6.5

const BASE_MOVE_SPEED: float = 22.0
const BOOST_MOVE_SPEED: float = 48.0
const MOVE_ACCEL: float = 8.5

const ROTATE_SPEED: float = 1.35
const MMB_ROTATE_SENSITIVITY: float = 0.0038
const MMB_PITCH_SENSITIVITY: float = 0.20
const MIN_PITCH_DEG: float = -78.0
const MAX_PITCH_DEG: float = -10.0
const MIN_PITCH_DEG_FP: float = -85.0
const MAX_PITCH_DEG_FP: float = 12.0
const PITCH_SMOOTH: float = 14.0

const DEFAULT_FOV: float = 52.0
const FP_BASE_FOV: float = 54.0
const MIN_OPTICAL_ZOOM: float = 1.0
const MAX_OPTICAL_ZOOM: float = 4.5
const OPTICAL_ZOOM_STEP: float = 0.35
const OPTICAL_ZOOM_SMOOTH: float = 12.0

const MIN_CHASE_DISTANCE: float = 4.2
const MAX_CHASE_DISTANCE: float = 10.5
const DEFAULT_CHASE_DISTANCE: float = 5.4
const CHASE_ZOOM_STEP: float = 0.65
const CHASE_ZOOM_SMOOTH: float = 10.0
const CHASE_UP_OFFSET: float = 1.18

const DRONE_BOUNDS_MARGIN: float = 24.0
const CAMERA_NEAR_CLIP: float = 0.75
const CAMERA_FAR_CLIP: float = 620.0
const MIN_GROUND_CLEARANCE: float = 1.45

@export var default_drone_xz: Vector2 = Vector2(130.0, 232.0)
@export var pitch_degrees: float = -34.0

@onready var observer_drone: ObserverDrone3D = get_node_or_null("ObserverDrone") as ObserverDrone3D
@onready var camera_pivot: Node3D = $CameraPivot
@onready var camera: Camera3D = $CameraPivot/Camera3D

var _terrain_field: TerrainField3D = null
var _map_size_xz: Vector2 = Vector2(260.0, 260.0)
var _view_mode: ViewMode = ViewMode.THIRD_PERSON
var _drone_pos: Vector3 = Vector3(130.0, 55.0, 232.0)
var _current_chase_dist: float = DEFAULT_CHASE_DISTANCE
var _target_chase_dist: float = DEFAULT_CHASE_DISTANCE
var _target_pitch_deg: float = -34.0
var _current_pitch_deg: float = -34.0
var _target_optical_zoom: float = MIN_OPTICAL_ZOOM
var _current_optical_zoom: float = MIN_OPTICAL_ZOOM
var _is_rotating_mmb: bool = false
var _current_local_vel: Vector2 = Vector2.ZERO
var _mmb_yaw_accum: float = 0.0


func _ready() -> void:
	_drone_pos = Vector3(default_drone_xz.x, _sample_ground_y(default_drone_xz.x, default_drone_xz.y) + FIXED_DRONE_ALTITUDE_AGL, default_drone_xz.y)
	position = _drone_pos
	_target_chase_dist = DEFAULT_CHASE_DISTANCE
	_current_chase_dist = DEFAULT_CHASE_DISTANCE
	_target_pitch_deg = clampf(pitch_degrees, MIN_PITCH_DEG, MAX_PITCH_DEG)
	_current_pitch_deg = _target_pitch_deg
	_target_optical_zoom = MIN_OPTICAL_ZOOM
	_current_optical_zoom = MIN_OPTICAL_ZOOM
	if camera != null:
		camera.near = CAMERA_NEAR_CLIP
		camera.far = CAMERA_FAR_CLIP
		camera.fov = DEFAULT_FOV
	clamp_position()
	_apply_camera_transform(0.0, true)
	if observer_drone != null:
		observer_drone.visible = _view_mode == ViewMode.THIRD_PERSON


func _process(delta: float) -> void:
	# Keep _drone_pos synchronized if external code (e.g., tests) moved position directly
	_drone_pos.x = position.x
	_drone_pos.z = position.z

	var move_vel_local: Vector2 = _process_keyboard_movement(delta)
	var yaw_rate: float = _process_keyboard_rotation(delta)
	if delta > 0.0001 and absf(_mmb_yaw_accum) > 0.00001:
		yaw_rate += _mmb_yaw_accum / delta
	_mmb_yaw_accum = 0.0

	_process_chase_distance(delta)
	_process_pitch(delta)
	_process_optical_zoom(delta)
	_apply_camera_transform(delta, false)

	if observer_drone != null and observer_drone.visible:
		observer_drone.set_flight_attitude(move_vel_local, 0.0, yaw_rate, delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.physical_keycode == KEY_V:
			toggle_view_mode()
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseButton:
		var mouse_btn: InputEventMouseButton = event as InputEventMouseButton
		if mouse_btn.button_index == MOUSE_BUTTON_WHEEL_UP and mouse_btn.pressed:
			if _view_mode == ViewMode.FIRST_PERSON:
				set_optical_zoom(_target_optical_zoom + OPTICAL_ZOOM_STEP)
			else:
				set_zoom_distance(_target_chase_dist - CHASE_ZOOM_STEP)
		elif mouse_btn.button_index == MOUSE_BUTTON_WHEEL_DOWN and mouse_btn.pressed:
			if _view_mode == ViewMode.FIRST_PERSON:
				set_optical_zoom(_target_optical_zoom - OPTICAL_ZOOM_STEP)
			else:
				set_zoom_distance(_target_chase_dist + CHASE_ZOOM_STEP)
		elif mouse_btn.button_index == MOUSE_BUTTON_MIDDLE:
			_is_rotating_mmb = mouse_btn.pressed
	elif event is InputEventMouseMotion and _is_rotating_mmb:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		var yaw_delta: float = -motion.relative.x * MMB_ROTATE_SENSITIVITY
		rotation.y += yaw_delta
		_mmb_yaw_accum += yaw_delta
		set_pitch_degrees(_target_pitch_deg - motion.relative.y * MMB_PITCH_SENSITIVITY)


func get_camera() -> Camera3D:
	return camera


func get_observer_drone() -> ObserverDrone3D:
	return observer_drone


func get_view_mode() -> ViewMode:
	return _view_mode


func toggle_view_mode() -> void:
	if _view_mode == ViewMode.THIRD_PERSON:
		set_view_mode(ViewMode.FIRST_PERSON)
	else:
		set_view_mode(ViewMode.THIRD_PERSON)


func set_view_mode(mode: ViewMode) -> void:
	if _view_mode == mode:
		return

	_view_mode = mode
	_target_optical_zoom = MIN_OPTICAL_ZOOM
	_current_optical_zoom = MIN_OPTICAL_ZOOM

	if _view_mode == ViewMode.FIRST_PERSON:
		if observer_drone != null:
			observer_drone.visible = false
	else:
		if camera != null:
			camera.fov = DEFAULT_FOV
		_target_pitch_deg = clampf(_target_pitch_deg, MIN_PITCH_DEG, MAX_PITCH_DEG)
		if _target_pitch_deg > -14.0:
			_target_pitch_deg = -24.0
		_current_pitch_deg = _target_pitch_deg
		if observer_drone != null:
			observer_drone.visible = true
			observer_drone.reset_attitude()

	_apply_camera_transform(0.0, true)
	view_mode_changed.emit(_view_mode)


func get_yaw() -> float:
	return rotation.y


func get_heading_degrees() -> float:
	return fposmod(-rad_to_deg(rotation.y), 360.0)


func get_focus_xz() -> Vector2:
	return Vector2(position.x, position.z)


func get_drone_world_position() -> Vector3:
	return _drone_pos


func get_altitude_agl() -> float:
	var ground_y: float = _sample_ground_y(_drone_pos.x, _drone_pos.z)
	return maxf(0.0, _drone_pos.y - ground_y)


func get_fixed_altitude_agl() -> float:
	return FIXED_DRONE_ALTITUDE_AGL


func is_boost_active() -> bool:
	return Input.is_physical_key_pressed(KEY_SHIFT)


func get_current_move_speed() -> float:
	return BOOST_MOVE_SPEED if is_boost_active() else BASE_MOVE_SPEED


func get_optical_zoom() -> float:
	return _current_optical_zoom if _view_mode == ViewMode.FIRST_PERSON else 1.0


func set_optical_zoom(zoom_factor: float) -> void:
	_target_optical_zoom = clampf(zoom_factor, MIN_OPTICAL_ZOOM, MAX_OPTICAL_ZOOM)


func set_terrain_field(terrain_field: TerrainField3D) -> void:
	_terrain_field = terrain_field
	_apply_camera_transform(0.0, true)


func set_map_bounds(map_size_xz: Vector2) -> void:
	if map_size_xz.x > 0.0 and map_size_xz.y > 0.0:
		_map_size_xz = map_size_xz
	clamp_position()
	_apply_camera_transform(0.0, true)


func set_zoom_distance(distance: float) -> void:
	_target_chase_dist = clampf(distance, MIN_CHASE_DISTANCE, MAX_CHASE_DISTANCE)


func get_zoom_distance() -> float:
	return _target_chase_dist


func set_pitch_degrees(degrees: float) -> void:
	if _view_mode == ViewMode.FIRST_PERSON:
		_target_pitch_deg = clampf(degrees, MIN_PITCH_DEG_FP, MAX_PITCH_DEG_FP)
	else:
		_target_pitch_deg = clampf(degrees, MIN_PITCH_DEG, MAX_PITCH_DEG)


func get_pitch_degrees() -> float:
	return _current_pitch_deg


func get_camera_world_position() -> Vector3:
	if camera != null and is_inside_tree():
		return camera.global_position
	return _drone_pos


func clamp_position() -> void:
	_drone_pos.x = clampf(_drone_pos.x, -DRONE_BOUNDS_MARGIN, _map_size_xz.x + DRONE_BOUNDS_MARGIN)
	_drone_pos.z = clampf(_drone_pos.z, -DRONE_BOUNDS_MARGIN, _map_size_xz.y + DRONE_BOUNDS_MARGIN)
	position.x = _drone_pos.x
	position.z = _drone_pos.z


func get_physical_move_input() -> Vector2:
	var move_input: Vector2 = Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		move_input.y += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		move_input.y -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		move_input.x += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		move_input.x -= 1.0
	return move_input


func get_physical_rotate_input() -> float:
	var rot_dir: float = 0.0
	if Input.is_physical_key_pressed(KEY_Q):
		rot_dir += 1.0
	if Input.is_physical_key_pressed(KEY_E):
		rot_dir -= 1.0
	return rot_dir


func compute_world_move_vector(move_input: Vector2) -> Vector3:
	if move_input.length_squared() <= 0.0:
		return Vector3.ZERO

	var normalized_input: Vector2 = move_input.normalized()
	var forward: Vector3 = -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()

	var right: Vector3 = global_transform.basis.x
	right.y = 0.0
	right = right.normalized()

	return right * normalized_input.x + forward * normalized_input.y


func _process_keyboard_movement(delta: float) -> Vector2:
	var move_input: Vector2 = get_physical_move_input()
	var speed: float = get_current_move_speed()
	var target_local_vel: Vector2 = move_input.normalized() * speed if move_input.length_squared() > 0.0 else Vector2.ZERO

	var t: float = minf(delta * MOVE_ACCEL, 1.0)
	_current_local_vel = _current_local_vel.lerp(target_local_vel, t)

	if _current_local_vel.length_squared() > 0.001:
		var world_dir: Vector3 = compute_world_move_vector(_current_local_vel)
		var world_speed: float = _current_local_vel.length()
		_drone_pos += world_dir * world_speed * delta
		clamp_position()

	return _current_local_vel


func _process_keyboard_rotation(delta: float) -> float:
	var rot_dir: float = get_physical_rotate_input()
	if rot_dir != 0.0:
		var yaw_rate: float = rot_dir * ROTATE_SPEED
		rotation.y += yaw_rate * delta
		return yaw_rate
	return 0.0


func _process_chase_distance(delta: float) -> void:
	if is_equal_approx(_current_chase_dist, _target_chase_dist):
		return
	_current_chase_dist = lerpf(_current_chase_dist, _target_chase_dist, minf(delta * CHASE_ZOOM_SMOOTH, 1.0))


func _process_pitch(delta: float) -> void:
	if is_equal_approx(_current_pitch_deg, _target_pitch_deg):
		return
	_current_pitch_deg = lerpf(_current_pitch_deg, _target_pitch_deg, minf(delta * PITCH_SMOOTH, 1.0))


func _process_optical_zoom(delta: float) -> void:
	if camera == null:
		return
	if _view_mode != ViewMode.FIRST_PERSON:
		if not is_equal_approx(camera.fov, DEFAULT_FOV):
			camera.fov = lerpf(camera.fov, DEFAULT_FOV, minf(delta * OPTICAL_ZOOM_SMOOTH, 1.0))
		return

	if not is_equal_approx(_current_optical_zoom, _target_optical_zoom):
		_current_optical_zoom = lerpf(_current_optical_zoom, _target_optical_zoom, minf(delta * OPTICAL_ZOOM_SMOOTH, 1.0))
	camera.fov = clampf(FP_BASE_FOV / _current_optical_zoom, 10.0, FP_BASE_FOV)


func _apply_camera_transform(delta: float, snap_altitude: bool) -> void:
	if camera_pivot == null or camera == null:
		return

	# Lock drone smoothly to FIXED_DRONE_ALTITUDE_AGL (55 m) above local ground
	var ground_y: float = _sample_ground_y(_drone_pos.x, _drone_pos.z)
	var target_y: float = ground_y + FIXED_DRONE_ALTITUDE_AGL
	if snap_altitude or delta <= 0.0:
		_drone_pos.y = target_y
	else:
		_drone_pos.y = lerpf(_drone_pos.y, target_y, minf(delta * ALTITUDE_SMOOTH, 1.0))

	# Guarantee drone never dips below fixed 55 m AGL even over sudden terrain rises
	if _drone_pos.y < target_y - 0.5:
		_drone_pos.y = target_y - 0.5

	position = _drone_pos
	camera_pivot.position = Vector3.ZERO
	camera_pivot.rotation_degrees = Vector3(_current_pitch_deg, 0.0, 0.0)

	if _view_mode == ViewMode.FIRST_PERSON:
		camera.position = Vector3.ZERO
		camera.fov = clampf(FP_BASE_FOV / _current_optical_zoom, 10.0, FP_BASE_FOV)
		if observer_drone != null:
			observer_drone.visible = false
			observer_drone.position = Vector3.ZERO
	else:
		camera.position = Vector3(0.0, CHASE_UP_OFFSET, _current_chase_dist)
		if observer_drone != null:
			observer_drone.visible = true
			observer_drone.position = Vector3.ZERO
			observer_drone.rotation = Vector3.ZERO


func _sample_ground_y(world_x: float, world_z: float) -> float:
	if _terrain_field == null:
		return 0.0
	return maxf(
		0.0,
		maxf(
			_terrain_field.sample_mesh_surface_y(world_x, world_z),
			_terrain_field.get_terrain_height(world_x, world_z)
		)
	)
