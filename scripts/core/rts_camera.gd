class_name RtsCamera
extends Node3D

const MIN_ZOOM: float = 10.0
const MAX_ZOOM: float = 185.0
const ZOOM_STEP: float = 8.0
const ZOOM_SMOOTH: float = 10.0
const MOVE_SPEED: float = 62.0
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
const PITCH_SMOOTH: float = 14.0

const BOUNDS_MARGIN: float = 18.0
const CAMERA_NEAR_CLIP: float = 0.14
const MIN_GROUND_CLEARANCE: float = 1.45
const CLEARANCE_SAMPLE_RADIUS: float = 1.25
const FORWARD_PROBE_DIST: float = 1.65
const TRENCH_BERM_CLEARANCE_Y: float = TrenchGeometry.WALL_TOP_Y + 0.45

@export var default_focus_xz: Vector2 = Vector2(132.0, 184.0)
@export var default_zoom: float = 122.0
@export var pitch_degrees: float = -48.0

@onready var camera_pivot: Node3D = $CameraPivot
@onready var camera: Camera3D = $CameraPivot/Camera3D

var _terrain_field: TerrainField3D = null
var _map_size_xz: Vector2 = Vector2(260.0, 260.0)
var _target_zoom: float = 112.0
var _current_zoom: float = 112.0
var _target_pitch_deg: float = -48.0
var _current_pitch_deg: float = -48.0
var _target_height_offset: float = 0.0
var _current_height_offset: float = 0.0
var _is_rotating_mmb: bool = false


func _ready() -> void:
	position = Vector3(default_focus_xz.x, 0.0, default_focus_xz.y)
	_target_zoom = clampf(default_zoom, MIN_ZOOM, MAX_ZOOM)
	_current_zoom = _target_zoom
	_target_pitch_deg = clampf(pitch_degrees, MIN_PITCH_DEG, MAX_PITCH_DEG)
	_current_pitch_deg = _target_pitch_deg
	_target_height_offset = 0.0
	_current_height_offset = 0.0
	if camera != null:
		camera.near = CAMERA_NEAR_CLIP
	clamp_position()
	_apply_camera_transform_and_ground_clamp(false)


func _process(delta: float) -> void:
	_process_keyboard_movement(delta)
	_process_keyboard_rotation(delta)
	var vertical_input: float = _process_keyboard_vertical(delta)
	_process_zoom(delta)
	_process_pitch(delta)
	_process_height_offset(delta)
	_apply_camera_transform_and_ground_clamp(vertical_input < 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_btn: InputEventMouseButton = event as InputEventMouseButton
		if mouse_btn.button_index == MOUSE_BUTTON_WHEEL_UP and mouse_btn.pressed:
			set_zoom_distance(_target_zoom - ZOOM_STEP)
		elif mouse_btn.button_index == MOUSE_BUTTON_WHEEL_DOWN and mouse_btn.pressed:
			set_zoom_distance(_target_zoom + ZOOM_STEP)
		elif mouse_btn.button_index == MOUSE_BUTTON_MIDDLE:
			_is_rotating_mmb = mouse_btn.pressed
	elif event is InputEventMouseMotion and _is_rotating_mmb:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		rotation.y -= motion.relative.x * MMB_ROTATE_SENSITIVITY
		set_pitch_degrees(_target_pitch_deg - motion.relative.y * MMB_PITCH_SENSITIVITY)


func get_camera() -> Camera3D:
	return camera


func get_yaw() -> float:
	return rotation.y


func get_focus_xz() -> Vector2:
	return Vector2(position.x, position.z)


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
	_target_pitch_deg = clampf(degrees, MIN_PITCH_DEG, MAX_PITCH_DEG)


func get_pitch_degrees() -> float:
	return _current_pitch_deg


func set_height_offset(offset_y: float) -> void:
	var moving_down: bool = offset_y < _target_height_offset
	_target_height_offset = clampf(offset_y, MIN_HEIGHT_OFFSET, MAX_HEIGHT_OFFSET)
	_current_height_offset = _target_height_offset
	_apply_camera_transform_and_ground_clamp(moving_down)


func get_height_offset() -> float:
	return _current_height_offset


func get_camera_world_position() -> Vector3:
	if camera != null and is_inside_tree():
		return camera.global_position
	var focus_y: float = _sample_focus_ground_y(position.x, position.z) + _current_height_offset
	var cam_basis: Basis = Basis(Vector3.UP, rotation.y) * Basis(Vector3.RIGHT, deg_to_rad(_current_pitch_deg))
	var lift_y: float = camera_pivot.position.y if camera_pivot != null else 0.0
	return Vector3(position.x, focus_y + lift_y, position.z) + cam_basis * Vector3(0.0, 0.0, _current_zoom)


func get_safe_min_camera_y_at(cam_pos: Vector3, cam_forward: Vector3) -> float:
	return _compute_safe_min_camera_y(cam_pos, cam_forward)


func clamp_position() -> void:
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


func _process_keyboard_movement(delta: float) -> void:
	var move_input: Vector2 = get_physical_move_input()
	if move_input.length_squared() <= 0.0:
		return

	var move_dir: Vector3 = compute_world_move_vector(move_input)
	var speed_scale: float = clampf(_current_zoom / default_zoom, 0.5, 1.8)
	position += move_dir * MOVE_SPEED * speed_scale * delta
	clamp_position()


func _process_keyboard_rotation(delta: float) -> void:
	var rot_dir: float = get_physical_rotate_input()
	if rot_dir != 0.0:
		rotation.y += rot_dir * ROTATE_SPEED * delta


func _process_keyboard_vertical(delta: float) -> float:
	var vert_dir: float = get_physical_vertical_input()
	if vert_dir != 0.0:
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
	if is_equal_approx(_current_height_offset, _target_height_offset):
		return
	_current_height_offset = lerpf(_current_height_offset, _target_height_offset, minf(delta * HEIGHT_SMOOTH, 1.0))


func _apply_camera_transform_and_ground_clamp(moving_down: bool) -> void:
	if camera_pivot == null or camera == null:
		return

	var focus_ground_y: float = _sample_focus_ground_y(position.x, position.z)
	var rig_y: float = focus_ground_y + _current_height_offset
	var cam_basis: Basis = Basis(Vector3.UP, rotation.y) * Basis(Vector3.RIGHT, deg_to_rad(_current_pitch_deg))
	var cam_offset: Vector3 = cam_basis * Vector3(0.0, 0.0, _current_zoom)
	var desired_cam_pos: Vector3 = Vector3(position.x, rig_y, position.z) + cam_offset
	var cam_forward: Vector3 = (-cam_basis.z).normalized()

	var safe_min_y: float = _compute_safe_min_camera_y(desired_cam_pos, cam_forward)
	var lift_y: float = 0.0

	if desired_cam_pos.y < safe_min_y:
		lift_y = safe_min_y - desired_cam_pos.y
		# Prevent dead-zone accumulation when player actively lowers camera into the ground
		if moving_down or _target_height_offset < _current_height_offset:
			_current_height_offset = clampf(_current_height_offset + lift_y, MIN_HEIGHT_OFFSET, MAX_HEIGHT_OFFSET)
			_target_height_offset = maxf(_target_height_offset, _current_height_offset)
			rig_y = focus_ground_y + _current_height_offset
			desired_cam_pos.y = rig_y + cam_offset.y
			lift_y = maxf(0.0, safe_min_y - desired_cam_pos.y)

	var final_cam_y: float = desired_cam_pos.y + lift_y
	if final_cam_y > MAX_CAMERA_WORLD_Y:
		var excess: float = final_cam_y - MAX_CAMERA_WORLD_Y
		_current_height_offset = clampf(_current_height_offset - excess, MIN_HEIGHT_OFFSET, MAX_HEIGHT_OFFSET)
		_target_height_offset = minf(_target_height_offset, _current_height_offset)
		rig_y = focus_ground_y + _current_height_offset
		desired_cam_pos.y = rig_y + cam_offset.y
		lift_y = maxf(0.0, safe_min_y - desired_cam_pos.y)

	position.y = rig_y
	camera_pivot.position = Vector3(0.0, lift_y, 0.0)
	camera_pivot.rotation_degrees = Vector3(_current_pitch_deg, 0.0, 0.0)
	camera.position = Vector3(0.0, 0.0, _current_zoom)


func _sample_focus_ground_y(world_x: float, world_z: float) -> float:
	if _terrain_field == null:
		return 0.0
	return maxf(0.0, _terrain_field.sample_mesh_surface_y(world_x, world_z))


func _sample_collision_surface_y(world_x: float, world_z: float) -> float:
	if _terrain_field == null:
		return 0.0

	# Take the conservative maximum of the exact triangulated mesh and analytical relief
	var surface_y: float = maxf(
		_terrain_field.sample_mesh_surface_y(world_x, world_z),
		_terrain_field.get_terrain_height(world_x, world_z)
	)

	# Protect against clipping into trench wooden walls and earth berms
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

	# Sample cardinal footprint around camera to protect the near-clip frustum on slopes
	var r: float = CLEARANCE_SAMPLE_RADIUS
	max_ground_y = maxf(max_ground_y, _sample_collision_surface_y(cam_pos.x + r, cam_pos.z))
	max_ground_y = maxf(max_ground_y, _sample_collision_surface_y(cam_pos.x - r, cam_pos.z))
	max_ground_y = maxf(max_ground_y, _sample_collision_surface_y(cam_pos.x, cam_pos.z + r))
	max_ground_y = maxf(max_ground_y, _sample_collision_surface_y(cam_pos.x, cam_pos.z - r))

	# Sample slightly ahead along the camera look ray so tilting into a hillside never clips the near plane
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
