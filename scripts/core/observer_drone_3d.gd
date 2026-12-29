class_name ObserverDrone3D
extends Node3D

## Wrapper for the reconnaissance UAV 3D model (res://assets/models/drone.glb).
## Centralizes wingspan scale, nose orientation (-Z), hover centering, continuous
## rotor animation, and responsive flight attitude (pitch/bank tilt).

const MODEL_TARGET_WINGSPAN: float = 1.50
const MODEL_RAW_WINGSPAN: float = 2.806358
const HOVER_MAIN_JOINT_Y: float = 1.405
const MODEL_YAW_OFFSET_DEG: float = 180.0
const ROTOR_ANIM_SPEED: float = 1.2

const MAX_PITCH_TILT_DEG: float = 14.0
const MAX_ROLL_TILT_DEG: float = 18.0
const ATTITUDE_SMOOTH: float = 8.5
const BOB_AMPLITUDE: float = 0.045
const BOB_FREQUENCY: float = 2.2

@export var drone_model_scene: PackedScene = preload("res://assets/models/drones/recon_drone/drone.glb")

@onready var attitude_pivot: Node3D = $AttitudePivot
@onready var model_holder: Node3D = $AttitudePivot/ModelHolder

var _model_instance: Node3D = null
var _skeleton: Skeleton3D = null
var _destroy_bone_indices: PackedInt32Array = PackedInt32Array()
var _anim_player: AnimationPlayer = null
var _active_anim_name: String = ""
var _current_pitch_deg: float = 0.0
var _current_roll_deg: float = 0.0
var _bob_phase: float = 0.0


func _ready() -> void:
	_mount_drone_model()


func _process(delta: float) -> void:
	_bob_phase = fposmod(_bob_phase + delta * BOB_FREQUENCY, TAU)
	if attitude_pivot != null:
		attitude_pivot.position.y = sin(_bob_phase) * BOB_AMPLITUDE
	_hide_destroyed_bones()


func set_flight_attitude(
	local_velocity_xz: Vector2,
	vertical_speed: float,
	yaw_rate: float,
	delta: float
) -> void:
	if attitude_pivot == null:
		return

	# local_velocity_xz: x = right (+), y = forward (+)
	var target_pitch_deg: float = clampf(-local_velocity_xz.y * 0.42 + vertical_speed * 0.14, -MAX_PITCH_TILT_DEG, MAX_PITCH_TILT_DEG)
	var target_roll_deg: float = clampf(-local_velocity_xz.x * 0.52 + yaw_rate * 8.5, -MAX_ROLL_TILT_DEG, MAX_ROLL_TILT_DEG)

	var t: float = minf(delta * ATTITUDE_SMOOTH, 1.0)
	_current_pitch_deg = lerpf(_current_pitch_deg, target_pitch_deg, t)
	_current_roll_deg = lerpf(_current_roll_deg, target_roll_deg, t)
	attitude_pivot.rotation_degrees = Vector3(_current_pitch_deg, 0.0, _current_roll_deg)


func reset_attitude() -> void:
	_current_pitch_deg = 0.0
	_current_roll_deg = 0.0
	if attitude_pivot != null:
		attitude_pivot.rotation_degrees = Vector3.ZERO


func get_attitude_degrees() -> Vector2:
	return Vector2(_current_pitch_deg, _current_roll_deg)


func is_rotors_animating() -> bool:
	return _anim_player != null and _anim_player.is_playing()


func get_active_animation_name() -> String:
	return _active_anim_name


func get_model_instance() -> Node3D:
	return _model_instance


func _mount_drone_model() -> void:
	if model_holder == null or drone_model_scene == null:
		return

	var inst: Node = drone_model_scene.instantiate()
	if not (inst is Node3D):
		inst.queue_free()
		return

	_model_instance = inst as Node3D
	model_holder.add_child(_model_instance)

	var scale_factor: float = MODEL_TARGET_WINGSPAN / MODEL_RAW_WINGSPAN
	_model_instance.scale = Vector3.ONE * scale_factor
	# In drone.glb the front/weapon is +Z and tail rotor is -Z; rotate 180 deg so nose faces -Z.
	_model_instance.rotation_degrees = Vector3(0.0, MODEL_YAW_OFFSET_DEG, 0.0)
	# Compensate hover animation elevation so the drone body centers around ObserverDrone3D origin.
	_model_instance.position = Vector3(0.0, -HOVER_MAIN_JOINT_Y * scale_factor, 0.0)

	_configure_meshes(_model_instance)
	_cache_destroyed_bones(_model_instance)
	_setup_rotor_animation(_model_instance)
	_hide_destroyed_bones()


func _configure_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		mi.extra_cull_margin = 2.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_active_material(s)
				if mat == null:
					mat = mi.mesh.surface_get_material(s)
				if mat is StandardMaterial3D:
					var sm: StandardMaterial3D = (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					sm.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
					sm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
					sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
					sm.metallic = 0.0
					sm.metallic_texture = null
					sm.roughness = 1.0
					sm.roughness_texture = null
					sm.normal_enabled = false
					sm.ao_light_affect = 0.30
					mi.set_surface_override_material(s, sm)
	for child: Node in node.get_children():
		_configure_meshes(child)


func _cache_destroyed_bones(root_node: Node) -> void:
	_skeleton = _find_skeleton(root_node)
	_destroy_bone_indices.clear()
	if _skeleton == null:
		return
	for i: int in range(_skeleton.get_bone_count()):
		var bname: String = _skeleton.get_bone_name(i).to_lower()
		if "destroy" in bname:
			_destroy_bone_indices.append(i)


func _hide_destroyed_bones() -> void:
	if _skeleton == null or _destroy_bone_indices.is_empty():
		return
	for idx: int in _destroy_bone_indices:
		_skeleton.set_bone_pose_scale(idx, Vector3.ZERO)


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child: Node in node.get_children():
		var found: Skeleton3D = _find_skeleton(child)
		if found != null:
			return found
	return null


func get_hidden_destroy_bone_count() -> int:
	return _destroy_bone_indices.size()


func _setup_rotor_animation(root_node: Node) -> void:
	_anim_player = _find_animation_player(root_node)
	if _anim_player == null:
		return

	var anim_list: PackedStringArray = _anim_player.get_animation_list()
	if anim_list.is_empty():
		return

	var chosen: String = ""
	for anim_name: String in anim_list:
		var lower: String = anim_name.to_lower()
		if "stationnaire" in lower or "hover" in lower or "idle" in lower or "fly" in lower:
			chosen = anim_name
			break
	if chosen.is_empty():
		chosen = anim_list[0]

	var anim: Animation = _anim_player.get_animation(chosen)
	if anim != null:
		anim.loop_mode = Animation.LOOP_LINEAR

	_active_anim_name = chosen
	_anim_player.speed_scale = ROTOR_ANIM_SPEED
	_anim_player.play(chosen)


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child: Node in node.get_children():
		var found: AnimationPlayer = _find_animation_player(child)
		if found != null:
			return found
	return null
