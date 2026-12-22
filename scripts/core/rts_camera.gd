class_name RtsCamera
extends Node3D

const MIN_ZOOM: float = 12.0
const MAX_ZOOM: float = 185.0
const ZOOM_STEP: float = 8.0
const ZOOM_SMOOTH: float = 10.0
const MOVE_SPEED: float = 62.0
const ROTATE_SPEED: float = 1.6
const MMB_ROTATE_SENSITIVITY: float = 0.005
const BOUNDS_MARGIN: float = 18.0

@export var default_focus_xz: Vector2 = Vector2(132.0, 184.0)
@export var default_zoom: float = 122.0
@export var pitch_degrees: float = -48.0

@onready var camera_pivot: Node3D = $CameraPivot
@onready var camera: Camera3D = $CameraPivot/Camera3D

var _map_size_xz: Vector2 = Vector2(260.0, 260.0)
var _target_zoom: float = 112.0
var _current_zoom: float = 112.0
var _is_rotating_mmb: bool = false


func _ready() -> void:
	position = Vector3(default_focus_xz.x, 0.0, default_focus_xz.y)
	_target_zoom = clampf(default_zoom, MIN_ZOOM, MAX_ZOOM)
	_current_zoom = _target_zoom
	camera_pivot.rotation_degrees = Vector3(pitch_degrees, 0.0, 0.0)
	camera.position = Vector3(0.0, 0.0, _current_zoom)
	clamp_position()


func _process(delta: float) -> void:
	_process_keyboard_movement(delta)
	_process_keyboard_rotation(delta)
	_process_zoom(delta)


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


func get_camera() -> Camera3D:
	return camera


func set_map_bounds(map_size_xz: Vector2) -> void:
	if map_size_xz.x > 0.0 and map_size_xz.y > 0.0:
		_map_size_xz = map_size_xz
	clamp_position()


func set_zoom_distance(distance: float) -> void:
	_target_zoom = clampf(distance, MIN_ZOOM, MAX_ZOOM)


func get_zoom_distance() -> float:
	return _target_zoom


func clamp_position() -> void:
	position.x = clampf(position.x, -BOUNDS_MARGIN, _map_size_xz.x + BOUNDS_MARGIN)
	position.y = 0.0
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


func _process_zoom(delta: float) -> void:
	if is_equal_approx(_current_zoom, _target_zoom):
		return
	_current_zoom = lerpf(_current_zoom, _target_zoom, minf(delta * ZOOM_SMOOTH, 1.0))
	camera.position = Vector3(0.0, 0.0, _current_zoom)
