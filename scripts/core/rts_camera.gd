class_name RtsCamera
extends Node3D

enum ViewMode {
	THIRD_PERSON,
	FIRST_PERSON,
}

signal view_mode_changed(mode: ViewMode)

const MIN_ZOOM: float = 10.0
const MAX_ZOOM: float = 185.0
const ZOOM_STEP: float = 8.0
const ZOOM_SMOOTH: float = 10.0
const MOVE_SPEED: float = 62.0
const FP_MOVE_SPEED: float = 52.0
const VERTICAL_MOVE_SPEED: float = 36.0
const HEIGHT_SMOOTH: float = 12.0
const MIN_HEIGHT_OFFSET: float = -140.0
const MAX_HEIGHT_OFFSET: float = 130.0
const MAX_CAMERA_WORLD_Y: float = 230.0

const ROTATE_SPEED: float = 1.6
const MMB_ROTATE_SENSITIVITY: float = 0.005
const MMB_PITCH_SENSITIVITY: float = 0.24
const MIN_PITCH_DEG: float = -82.0
const MAX_PITCH_DEG: float = -8.0
const MIN_PITCH_DEG_FP: float = -85.0
const MAX_PITCH_DEG_FP: float = 12.0
const PITCH_SMOOTH: float = 14.0

const DEFAULT_FOV: float = 52.0
const FP_BASE_FOV: float = 54.0
const MIN_OPTICAL_ZOOM: float = 1.0
const MAX_OPTICAL_ZOOM: float = 4.5
const OPTICAL_ZOOM_STEP: float = 0.35
const OPTICAL_ZOOM_SMOOTH: float = 12.0

const CHASE_BACK_DISTANCE: float = 5.2
const CHASE_UP_OFFSET: float = 1.15
const DRONE_BOUNDS_MARGIN: float = 28.0

const BOUNDS_MARGIN: float = 18.0
const CAMERA_NEAR_CLIP: float = 0.14
const MIN_GROUND_CLEARANCE: float = 1.45
const CLEARANCE_SAMPLE_RADIUS: float = 1.25
const FORWARD_PROBE_DIST: float = 1.65
const TRENCH_BERM_CLEARANCE_Y: float = TrenchGeometry.WALL_TOP_Y + 0.45

@export var default_focus_xz: Vector2 = Vector2(130.0, 178.0)
@export var default_zoom: float = 76.0
@export var pitch_degrees: float = -38.0

@onready var observer_drone: ObserverDrone3D = get_node_or_null("ObserverDrone") as ObserverDrone3D
@onready var camera_pivot: Node3D = $CameraPivot
@onready var camera: Camera3D = $CameraPivot/Camera3D

var _terrain_field: TerrainField3D = null
var _map_size_xz: Vector2 = Vector2(260.0, 260.0)
var _view_mode: ViewMode = ViewMode.THIRD_PERSON
var _target_zoom: float = 76.0
var _current_zoom: float = 76.0
var _target_pitch_deg: float = -38.0
var _current_pitch_deg: float = -38.0
var _target_height_offset: float = 0.0
var _current_height_offset: float = 0.0
var _target_optical_zoom: float = 1.0
var _current_optical_zoom: float = 1.0
var _fp_drone_pos: Vector3 = Vector3(130.0, 48.0, 238.0)
var _fp_target_y: float = 48.0
var _is_rotating_mmb: bool = false
var _last_local_move_vel: Vector2 = Vector2.ZERO
var _last_vertical_vel: float = 0.0
var _last_yaw_rate: float = 0.0
var _mmb_yaw_accum: float = 0.0


func _ready() -> void:
	position = Vector3(default_focus_xz.x, 0.0, default_focus_xz.y)
	_target_zoom = clampf(default_zoom, MIN_ZOOM, MAX_ZOOM)
	_current_zoom = _target_zoom
	_target_pitch_deg = clampf(pitch_degrees, MIN_PITCH_DEG, MAX_PITCH_DEG)
	_current_pitch_deg = _target_pitch_deg
	_target_height_offset = 0.0
	_current_height_offset = 0.0
	_target_optical_zoom = MIN_OPTICAL_ZOOM
	_current_optical_zoom = MIN_OPTICAL_ZOOM
	if camera != null:
		camera.near = CAMERA_NEAR_CLIP
		camera.fov = DEFAULT_FOV
	clamp_position()
	_apply_camera_transform_and_ground_clamp(false)
	_fp_drone_pos = get_drone_world_position()
	_fp_target_y = _fp_drone_pos.y
	if observer_drone != null:
		observer_drone.visible = _view_mode == ViewMode.THIRD_PERSON


func _process(delta: float) -> void:
	var move_vel_local: Vector2 = _process_keyboard_movement(delta)
	var yaw_rate: float = _process_keyboard_rotation(delta)
	if delta > 0.0001 and absf(_mmb_yaw_accum) > 0.00001:
		yaw_rate += _mmb_yaw_accum / delta
	_mmb_yaw_accum = 0.0

	var vertical_input: float = _process_keyboard_vertical(delta)
	_process_zoom(delta)
	_process_pitch(delta)
	_process_height_offset(delta)
	_process_optical_zoom(delta)
	_apply_camera_transform_and_ground_clamp(vertical_input < 0.0)

	_last_local_move_vel = move_vel_local
	_last_vertical_vel = vertical_input * VERTICAL_MOVE_SPEED
	_last_yaw_rate = yaw_rate
	if observer_drone != null and observer_drone.visible:
		observer_drone.set_flight_attitude(_last_local_move_vel, _last_vertical_vel, _last_yaw_rate, delta)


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
				set_zoom_distance(_target_zoom - ZOOM_STEP)
		elif mouse_btn.button_index == MOUSE_BUTTON_WHEEL_DOWN and mouse_btn.pressed:
			if _view_mode == ViewMode.FIRST_PERSON:
				set_optical_zoom(_target_optical_zoom - OPTICAL_ZOOM_STEP)
			else:
				set_zoom_distance(_target_zoom + ZOOM_STEP)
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

	if mode == ViewMode.FIRST_PERSON:
		_fp_drone_pos = get_drone_world_position()
		_fp_drone_pos.x = clampf(_fp_drone_pos.x, -DRONE_BOUNDS_MARGIN, _map_size_xz.x + DRONE_BOUNDS_MARGIN)
		_fp_drone_pos.z = clampf(_fp_drone_pos.z, -DRONE_BOUNDS_MARGIN, _map_size_xz.y + DRONE_BOUNDS_MARGIN)
		_fp_target_y = _fp_drone_pos.y
		_view_mode = ViewMode.FIRST_PERSON
		_target_optical_zoom = MIN_OPTICAL_ZOOM
		_current_optical_zoom = MIN_OPTICAL_ZOOM
		if observer_drone != null:
			observer_drone.visible = false
	else:
		var saved_drone_pos: Vector3 = _fp_drone_pos
		_view_mode = ViewMode.THIRD_PERSON
		_target_optical_zoom = MIN_OPTICAL_ZOOM
		_current_optical_zoom = MIN_OPTICAL_ZOOM
		if camera != null:
			camera.fov = DEFAULT_FOV

		# Ensure pitch points downward enough for comfortable 3rd-person battlefield framing
		_target_pitch_deg = clampf(_target_pitch_deg, MIN_PITCH_DEG, MAX_PITCH_DEG)
		if _target_pitch_deg > -14.0:
			_target_pitch_deg = -24.0
		_current_pitch_deg = _target_pitch_deg

		# Reconstruct focus_xz and height_offset so the drone stays at the exact same aerial spot
		var cam_basis: Basis = Basis(Vector3.UP, rotation.y) * Basis(Vector3.RIGHT, deg_to_rad(_current_pitch_deg))
		var drone_offset: Vector3 = cam_basis * Vector3(0.0, 0.0, _current_zoom)
		var focus_pos: Vector3 = saved_drone_pos - drone_offset
		position.x = clampf(focus_pos.x, -BOUNDS_MARGIN, _map_size_xz.x + BOUNDS_MARGIN)
		position.z = clampf(focus_pos.z, -BOUNDS_MARGIN, _map_size_xz.y + BOUNDS_MARGIN)
		var ground_y: float = _sample_focus_ground_y(position.x, position.z)
		_current_height_offset = clampf(focus_pos.y - ground_y, MIN_HEIGHT_OFFSET, MAX_HEIGHT_OFFSET)
		_target_height_offset = _current_height_offset

		if observer_drone != null:
			observer_drone.visible = true
			observer_drone.reset_attitude()

	_apply_camera_transform_and_ground_clamp(false)
	view_mode_changed.emit(_view_mode)


func get_yaw() -> float:
	return rotation.y


func get_heading_degrees() -> float:
	return fposmod(-rad_to_deg(rotation.y), 360.0)


func get_focus_xz() -> Vector2:
	if _view_mode == ViewMode.FIRST_PERSON:
		return Vector2(_fp_drone_pos.x, _fp_drone_pos.z)
	return Vector2(position.x, position.z)


func get_drone_world_position() -> Vector3:
	if _view_mode == ViewMode.FIRST_PERSON:
		return _fp_drone_pos
	if observer_drone != null and is_inside_tree():
		return observer_drone.global_position
	var focus_y: float = _sample_focus_ground_y(position.x, position.z) + _current_height_offset
	var cam_basis: Basis = Basis(Vector3.UP, rotation.y) * Basis(Vector3.RIGHT, deg_to_rad(_current_pitch_deg))
	var lift_y: float = camera_pivot.position.y if camera_pivot != null else 0.0
	return Vector3(position.x, focus_y + lift_y, position.z) + cam_basis * Vector3(0.0, 0.0, _current_zoom)


func get_altitude_agl() -> float:
	var drone_pos: Vector3 = get_drone_world_position()
	var ground_y: float = 0.0
	if _terrain_field != null:
		ground_y = maxf(
			_terrain_field.sample_mesh_surface_y(drone_pos.x, drone_pos.z),
			_terrain_field.get_terrain_height(drone_pos.x, drone_pos.z)
		)
	return maxf(0.0, drone_pos.y - ground_y)


func get_optical_zoom() -> float:
	return _current_optical_zoom if _view_mode == ViewMode.FIRST_PERSON else 1.0


func set_optical_zoom(zoom_factor: float) -> void:
	_target_optical_zoom = clampf(zoom_factor, MIN_OPTICAL_ZOOM, MAX_OPTICAL_ZOOM)


func set_terrain_field(terrain_field: TerrainField3D) -> void:
	_terrain_field = terrain_field
	_apply_camera_transform_and_ground_clamp(false)


func set_map_bounds(map_size_xz: Vector2) -> void:
	if map_size_xz.x > 0.0 and map_size_xz.y > 0.0:
		_map_size_xz = map_size_xz
	clamp_position()
	_apply_camera_transform_and_ground_clamp(false)


func set_zoom_distance(distance: float) -> void:
	_target_zoom = clampf(distance, MIN_ZOOM, MAX_ZOOM)


func get_zoom_distance() -> float:
	return _target_zoom


func set_pitch_degrees(degrees: float) -> void:
	if _view_mode == ViewMode.FIRST_PERSON:
		_target_pitch_deg = clampf(degrees, MIN_PITCH_DEG_FP, MAX_PITCH_DEG_FP)
	else:
		_target_pitch_deg = clampf(degrees, MIN_PITCH_DEG, MAX_PITCH_DEG)


func get_pitch_degrees() -> float:
	return _current_pitch_deg


func set_height_offset(offset_y: float) -> void:
	if _view_mode == ViewMode.FIRST_PERSON:
		var moving_down_fp: bool = offset_y < _fp_target_y
		_fp_target_y = clampf(offset_y, -20.0, MAX_CAMERA_WORLD_Y)
		_fp_drone_pos.y = _fp_target_y
		_apply_camera_transform_and_ground_clamp(moving_down_fp)
		return

	var moving_down: bool = offset_y < _target_height_offset
	_target_height_offset = clampf(offset_y, MIN_HEIGHT_OFFSET, MAX_HEIGHT_OFFSET)
	_current_height_offset = _target_height_offset
	_apply_camera_transform_and_ground_clamp(moving_down)


func get_height_offset() -> float:
	if _view_mode == ViewMode.FIRST_PERSON:
		return _fp_drone_pos.y
	return _current_height_offset


func get_camera_world_position() -> Vector3:
	if camera != null and is_inside_tree():
		return camera.global_position
	if _view_mode == ViewMode.FIRST_PERSON:
		return _fp_drone_pos
	var focus_y: float = _sample_focus_ground_y(position.x, position.z) + _current_height_offset
	var cam_basis: Basis = Basis(Vector3.UP, rotation.y) * Basis(Vector3.RIGHT, deg_to_rad(_current_pitch_deg))
	var lift_y: float = camera_pivot.position.y if camera_pivot != null else 0.0
	return Vector3(position.x, focus_y + lift_y, position.z) + cam_basis * Vector3(0.0, CHASE_UP_OFFSET, _current_zoom + CHASE_BACK_DISTANCE)


func get_safe_min_camera_y_at(cam_pos: Vector3, cam_forward: Vector3) -> float:
	return _compute_safe_min_camera_y(cam_pos, cam_forward)


func clamp_position() -> void:
	if _view_mode == ViewMode.FIRST_PERSON:
		_fp_drone_pos.x = clampf(_fp_drone_pos.x, -DRONE_BOUNDS_MARGIN, _map_size_xz.x + DRONE_BOUNDS_MARGIN)
		_fp_drone_pos.z = clampf(_fp_drone_pos.z, -DRONE_BOUNDS_MARGIN, _map_size_xz.y + DRONE_BOUNDS_MARGIN)
		position.x = _fp_drone_pos.x
		position.z = _fp_drone_pos.z
	else:
		position.x = clampf(position.x, -BOUNDS_MARGIN, _map_size_xz.x + BOUNDS_MARGIN)
		position.z = clampf(position.z, -BOUNDS_MARGIN, _map_size_xz.y + BOUNDS_MARGIN)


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


func get_physical_vertical_input() -> float:
	var vert_dir: float = 0.0
	if Input.is_physical_key_pressed(KEY_R) or Input.is_physical_key_pressed(KEY_PAGEUP):
		vert_dir += 1.0
	if Input.is_physical_key_pressed(KEY_F) or Input.is_physical_key_pressed(KEY_PAGEDOWN):
		vert_dir -= 1.0
	return vert_dir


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
	if move_input.length_squared() <= 0.0:
		return Vector2.ZERO

	var move_dir: Vector3 = compute_world_move_vector(move_input)
	var normalized_in: Vector2 = move_input.normalized()

	if _view_mode == ViewMode.FIRST_PERSON:
		var agl_scale: float = clampf(get_altitude_agl() / 45.0, 0.45, 1.85)
		var speed: float = FP_MOVE_SPEED * agl_scale
		_fp_drone_pos += move_dir * speed * delta
		clamp_position()
		return normalized_in * speed

	var speed_scale: float = clampf(_current_zoom / default_zoom, 0.5, 1.8)
	var move_speed: float = MOVE_SPEED * speed_scale
	position += move_dir * move_speed * delta
	clamp_position()
	return normalized_in * move_speed


func _process_keyboard_rotation(delta: float) -> float:
	var rot_dir: float = get_physical_rotate_input()
	if rot_dir != 0.0:
		var yaw_rate: float = rot_dir * ROTATE_SPEED
		rotation.y += yaw_rate * delta
		return yaw_rate
	return 0.0


func _process_keyboard_vertical(delta: float) -> float:
	var vert_dir: float = get_physical_vertical_input()
	if vert_dir != 0.0:
		if _view_mode == ViewMode.FIRST_PERSON:
			var speed_scale_fp: float = clampf(get_altitude_agl() / 45.0, 0.5, 1.5)
			_fp_target_y = clampf(
				_fp_target_y + vert_dir * VERTICAL_MOVE_SPEED * speed_scale_fp * delta,
				-20.0,
				MAX_CAMERA_WORLD_Y
			)
		else:
			var speed_scale: float = clampf(_current_zoom / default_zoom, 0.55, 1.45)
			_target_height_offset = clampf(
				_target_height_offset + vert_dir * VERTICAL_MOVE_SPEED * speed_scale * delta,
				MIN_HEIGHT_OFFSET,
				MAX_HEIGHT_OFFSET
			)
	return vert_dir


func _process_zoom(delta: float) -> void:
	if is_equal_approx(_current_zoom, _target_zoom):
		return
	_current_zoom = lerpf(_current_zoom, _target_zoom, minf(delta * ZOOM_SMOOTH, 1.0))


func _process_pitch(delta: float) -> void:
	if is_equal_approx(_current_pitch_deg, _target_pitch_deg):
		return
	_current_pitch_deg = lerpf(_current_pitch_deg, _target_pitch_deg, minf(delta * PITCH_SMOOTH, 1.0))


func _process_height_offset(delta: float) -> void:
	if _view_mode == ViewMode.FIRST_PERSON:
		if not is_equal_approx(_fp_drone_pos.y, _fp_target_y):
			_fp_drone_pos.y = lerpf(_fp_drone_pos.y, _fp_target_y, minf(delta * HEIGHT_SMOOTH, 1.0))
		return

	if is_equal_approx(_current_height_offset, _target_height_offset):
		return
	_current_height_offset = lerpf(_current_height_offset, _target_height_offset, minf(delta * HEIGHT_SMOOTH, 1.0))


func _process_optical_zoom(delta: float) -> void:
	if camera == null:
		return
	if _view_mode != ViewMode.FIRST_PERSON:
		if not is_equal_approx(camera.fov, DEFAULT_FOV):
			camera.fov = lerpf(camera.fov, DEFAULT_FOV, minf(delta * OPTICAL_ZOOM_SMOOTH, 1.0))
		return

	if not is_equal_approx(_current_optical_zoom, _target_optical_zoom):
		_current_optical_zoom = lerpf(_current_optical_zoom, _target_optical_zoom, minf(delta * OPTICAL_ZOOM_SMOOTH, 1.0))
	var target_fov: float = clampf(FP_BASE_FOV / _current_optical_zoom, 10.0, FP_BASE_FOV)
	camera.fov = target_fov


func _apply_camera_transform_and_ground_clamp(moving_down: bool) -> void:
	if camera_pivot == null or camera == null:
		return

	if _view_mode == ViewMode.FIRST_PERSON:
		_apply_first_person_transform(moving_down)
	else:
		_apply_third_person_transform(moving_down)


func _apply_first_person_transform(moving_down: bool) -> void:
	var cam_basis: Basis = Basis(Vector3.UP, rotation.y) * Basis(Vector3.RIGHT, deg_to_rad(_current_pitch_deg))
	var cam_forward: Vector3 = (-cam_basis.z).normalized()
	var safe_min_y: float = _compute_safe_min_camera_y(_fp_drone_pos, cam_forward)

	if _fp_drone_pos.y < safe_min_y:
		_fp_drone_pos.y = safe_min_y
		if moving_down or _fp_target_y < _fp_drone_pos.y:
			_fp_target_y = _fp_drone_pos.y

	if _fp_drone_pos.y > MAX_CAMERA_WORLD_Y:
		_fp_drone_pos.y = MAX_CAMERA_WORLD_Y
		_fp_target_y = minf(_fp_target_y, MAX_CAMERA_WORLD_Y)

	position = _fp_drone_pos
	camera_pivot.position = Vector3.ZERO
	camera_pivot.rotation_degrees = Vector3(_current_pitch_deg, 0.0, 0.0)
	camera.position = Vector3.ZERO
	camera.fov = clampf(FP_BASE_FOV / _current_optical_zoom, 10.0, FP_BASE_FOV)
	if observer_drone != null:
		observer_drone.visible = false
		observer_drone.position = Vector3.ZERO


func _apply_third_person_transform(moving_down: bool) -> void:
	var focus_ground_y: float = _sample_focus_ground_y(position.x, position.z)
	var rig_y: float = focus_ground_y + _current_height_offset
	var cam_basis: Basis = Basis(Vector3.UP, rotation.y) * Basis(Vector3.RIGHT, deg_to_rad(_current_pitch_deg))
	var cam_forward: Vector3 = (-cam_basis.z).normalized()

	var drone_offset: Vector3 = cam_basis * Vector3(0.0, 0.0, _current_zoom)
	var cam_offset: Vector3 = cam_basis * Vector3(0.0, CHASE_UP_OFFSET, _current_zoom + CHASE_BACK_DISTANCE)
	var desired_drone_pos: Vector3 = Vector3(position.x, rig_y, position.z) + drone_offset
	var desired_cam_pos: Vector3 = Vector3(position.x, rig_y, position.z) + cam_offset

	var safe_min_drone_y: float = _compute_safe_min_camera_y(desired_drone_pos, cam_forward)
	var safe_min_cam_y: float = _compute_safe_min_camera_y(desired_cam_pos, cam_forward)
	var drone_lift: float = maxf(0.0, safe_min_drone_y - desired_drone_pos.y)
	var cam_lift: float = maxf(0.0, safe_min_cam_y - desired_cam_pos.y)
	var lift_y: float = maxf(drone_lift, cam_lift)

	if lift_y > 0.0:
		# Prevent dead-zone accumulation when player actively lowers drone/camera into the ground
		if moving_down or _target_height_offset < _current_height_offset:
			_current_height_offset = clampf(_current_height_offset + lift_y, MIN_HEIGHT_OFFSET, MAX_HEIGHT_OFFSET)
			_target_height_offset = maxf(_target_height_offset, _current_height_offset)
			rig_y = focus_ground_y + _current_height_offset
			desired_drone_pos.y = rig_y + drone_offset.y
			desired_cam_pos.y = rig_y + cam_offset.y
			lift_y = maxf(
				maxf(0.0, safe_min_drone_y - desired_drone_pos.y),
				maxf(0.0, safe_min_cam_y - desired_cam_pos.y)
			)

	var final_cam_y: float = desired_cam_pos.y + lift_y
	if final_cam_y > MAX_CAMERA_WORLD_Y:
		var excess: float = final_cam_y - MAX_CAMERA_WORLD_Y
		_current_height_offset = clampf(_current_height_offset - excess, MIN_HEIGHT_OFFSET, MAX_HEIGHT_OFFSET)
		_target_height_offset = minf(_target_height_offset, _current_height_offset)
		rig_y = focus_ground_y + _current_height_offset
		desired_drone_pos.y = rig_y + drone_offset.y
		desired_cam_pos.y = rig_y + cam_offset.y
		lift_y = maxf(
			maxf(0.0, safe_min_drone_y - desired_drone_pos.y),
			maxf(0.0, safe_min_cam_y - desired_cam_pos.y)
		)

	position.y = rig_y
	camera_pivot.position = Vector3(0.0, lift_y, 0.0)
	camera_pivot.rotation_degrees = Vector3(_current_pitch_deg, 0.0, 0.0)
	camera.position = Vector3(0.0, CHASE_UP_OFFSET, _current_zoom + CHASE_BACK_DISTANCE)

	if observer_drone != null:
		observer_drone.visible = true
		var pitch_basis: Basis = Basis(Vector3.RIGHT, deg_to_rad(_current_pitch_deg))
		observer_drone.position = Vector3(0.0, lift_y, 0.0) + pitch_basis * Vector3(0.0, 0.0, _current_zoom)
		observer_drone.rotation = Vector3.ZERO


func _sample_focus_ground_y(world_x: float, world_z: float) -> float:
	if _terrain_field == null:
		return 0.0
	return maxf(0.0, _terrain_field.sample_mesh_surface_y(world_x, world_z))


func _sample_collision_surface_y(world_x: float, world_z: float) -> float:
	if _terrain_field == null:
		return 0.0

	var surface_y: float = maxf(
		_terrain_field.sample_mesh_surface_y(world_x, world_z),
		_terrain_field.get_terrain_height(world_x, world_z)
	)

	var trench_pos: Vector2 = _terrain_field.get_trench_pos_xz()
	var dist_to_trench: float = TrenchGeometry.distance_to_centerline(Vector2(world_x, world_z) - trench_pos)
	var berm_outer: float = (
		TrenchGeometry.CHANNEL_HALF_WIDTH
		+ TrenchGeometry.WALL_THICKNESS
		+ TrenchGeometry.BERM_TOP_WIDTH
		+ TrenchGeometry.BERM_SLOPE_WIDTH
		+ 0.6
	)
	if dist_to_trench <= berm_outer:
		surface_y = maxf(surface_y, TRENCH_BERM_CLEARANCE_Y)

	return surface_y


func _compute_safe_min_camera_y(cam_pos: Vector3, cam_forward: Vector3) -> float:
	var max_ground_y: float = _sample_collision_surface_y(cam_pos.x, cam_pos.z)

	var r: float = CLEARANCE_SAMPLE_RADIUS
	max_ground_y = maxf(max_ground_y, _sample_collision_surface_y(cam_pos.x + r, cam_pos.z))
	max_ground_y = maxf(max_ground_y, _sample_collision_surface_y(cam_pos.x - r, cam_pos.z))
	max_ground_y = maxf(max_ground_y, _sample_collision_surface_y(cam_pos.x, cam_pos.z + r))
	max_ground_y = maxf(max_ground_y, _sample_collision_surface_y(cam_pos.x, cam_pos.z - r))

	var fwd_xz: Vector2 = Vector2(cam_forward.x, cam_forward.z)
	if fwd_xz.length_squared() > 0.0001:
		var fwd_dir: Vector2 = fwd_xz.normalized()
		var p_mid: Vector2 = Vector2(cam_pos.x, cam_pos.z) + fwd_dir * (FORWARD_PROBE_DIST * 0.5)
		var p_far: Vector2 = Vector2(cam_pos.x, cam_pos.z) + fwd_dir * FORWARD_PROBE_DIST
		max_ground_y = maxf(max_ground_y, _sample_collision_surface_y(p_mid.x, p_mid.y))
		max_ground_y = maxf(max_ground_y, _sample_collision_surface_y(p_far.x, p_far.y))

	var slope_margin: float = 0.0
	if _terrain_field != null:
		var slope: float = _terrain_field.sample_mesh_slope(cam_pos.x, cam_pos.z)
		slope_margin = clampf(slope * 0.55, 0.0, 1.45)

	return max_ground_y + MIN_GROUND_CLEARANCE + slope_margin
