class_name TacticalEntityView3D
extends Node3D

enum ModelFitAxis {
	NONE,
	HEIGHT_Y,
	LENGTH_Z,
	WIDTH_X,
	MAX_XZ,
}

const COLOR_ALLY_BODY: Color = Color(0.24, 0.56, 0.78, 1.0)
const COLOR_ENEMY_BODY: Color = Color(0.78, 0.24, 0.24, 1.0)
const COLOR_ENEMY_HIDDEN_BODY: Color = Color(0.78, 0.24, 0.24, 0.45)
const COLOR_INACTIVE: Color = Color(0.38, 0.40, 0.38, 1.0)
const COLOR_INACTIVE_DARK: Color = Color(0.24, 0.26, 0.24, 1.0)

const COLOR_HELMET_LEADER: Color = Color(0.95, 0.80, 0.22, 1.0)
const COLOR_HELMET_GRENADIER: Color = Color(0.90, 0.48, 0.18, 1.0)
const COLOR_HELMET_ASSISTANT: Color = Color(0.82, 0.62, 0.34, 1.0)
const COLOR_HELMET_MG: Color = Color(0.72, 0.34, 0.85, 1.0)
const COLOR_HELMET_RIFLEMAN: Color = Color(0.32, 0.68, 0.44, 1.0)
const COLOR_HELMET_ENEMY: Color = Color(0.78, 0.22, 0.22, 1.0)

@export var collision_layer_when_visible: int = 2
@export var model_scene: PackedScene = null
@export var model_fit_axis: ModelFitAxis = ModelFitAxis.NONE
@export var model_target_size: float = 0.0
@export var model_yaw_offset_deg: float = 0.0

var entity_id: int = BattleState.NO_SELECTION

@onready var visual_root: Node3D = get_node_or_null("VisualRoot") as Node3D
@onready var hit_area: Area3D = get_node_or_null("HitArea") as Area3D
@onready var selection_ring: MeshInstance3D = get_node_or_null("SelectionRing") as MeshInstance3D
@onready var effect_radius_ring: MeshInstance3D = get_node_or_null("EffectRadiusRing") as MeshInstance3D
@onready var faction_ring: MeshInstance3D = get_node_or_null("FactionRing") as MeshInstance3D
@onready var role_marker: MeshInstance3D = get_node_or_null("RoleMarker") as MeshInstance3D

var _body_material: StandardMaterial3D = null
var _helmet_material: StandardMaterial3D = null
var _accent_material: StandardMaterial3D = null
var _faction_ring_material: StandardMaterial3D = null
var _role_marker_material: StandardMaterial3D = null
var _inactive_material: StandardMaterial3D = null

var _has_custom_model: bool = false
var _custom_model_mount: Node3D = null
var _animation_player: AnimationPlayer = null
var _idle_anim_name: StringName = &""
var _move_anim_name: StringName = &""
var _cached_material_overrides: Dictionary[MeshInstance3D, Material] = {}
var _is_inactive_material_applied: bool = false

var _last_position_xz: Vector2 = Vector2.ZERO
var _has_last_position: bool = false


func _ready() -> void:
	if model_scene != null:
		mount_model_scene(model_scene)


func mount_model_scene(scene: PackedScene) -> bool:
	if visual_root == null:
		return false

	_restore_cached_materials()
	_cached_material_overrides.clear()
	_is_inactive_material_applied = false

	if _custom_model_mount != null and is_instance_valid(_custom_model_mount):
		_custom_model_mount.queue_free()
	_custom_model_mount = null
	_animation_player = null
	_idle_anim_name = &""
	_move_anim_name = &""
	_has_custom_model = false

	if scene == null:
		_set_fallback_children_visible(true)
		return false

	var instance: Node = scene.instantiate()
	if not (instance is Node3D):
		if instance != null:
			instance.queue_free()
		_set_fallback_children_visible(true)
		return false

	_set_fallback_children_visible(false)

	var mount: Node3D = Node3D.new()
	mount.name = "CustomModelMount"
	var yaw_pivot: Node3D = Node3D.new()
	yaw_pivot.name = "ModelYawPivot"
	yaw_pivot.rotation_degrees = Vector3(0.0, model_yaw_offset_deg, 0.0)

	yaw_pivot.add_child(instance)
	mount.add_child(yaw_pivot)
	visual_root.add_child(mount)

	_custom_model_mount = mount
	_has_custom_model = true

	_fit_and_ground_custom_model(mount)
	_cache_materials_recursive(mount)
	_setup_optional_animation_player(mount)
	return true


func has_custom_model() -> bool:
	return _has_custom_model


func get_visual_aabb() -> AABB:
	if visual_root == null:
		return AABB()
	if _has_custom_model and _custom_model_mount != null:
		return _compute_hierarchy_aabb(_custom_model_mount, visual_root)
	return _compute_hierarchy_aabb(visual_root, visual_root)


func apply_data(
	entity: TacticalEntityData,
	is_selected: bool,
	show_undetected: bool,
	show_effect_radius: bool,
	surface_y: float = 0.0
) -> void:
	if entity == null:
		return

	var prev_pos: Vector2 = _last_position_xz
	var had_prev_pos: bool = _has_last_position

	entity_id = entity.id
	var entity_y: float = 0.0 if entity.entity_type == TacticalTypes.EntityType.TRENCH else surface_y
	position = Vector3(entity.position_xz.x, entity_y, entity.position_xz.y)
	_last_position_xz = entity.position_xz
	_has_last_position = true

	var is_hidden_enemy: bool = (
		entity.faction == TacticalTypes.Faction.ENEMY
		and not entity.is_detected
		and not show_undetected
	)
	visible = not is_hidden_enemy

	if hit_area != null:
		hit_area.collision_layer = collision_layer_when_visible if visible else 0
		hit_area.set_meta("entity_id", entity_id)

	if selection_ring != null:
		selection_ring.visible = is_selected and visible

	if effect_radius_ring != null:
		var has_radius: bool = entity.effect_radius > 0.0
		effect_radius_ring.visible = (
			visible
			and entity.is_active
			and has_radius
			and (is_selected or show_effect_radius)
		)
		if has_radius:
			effect_radius_ring.scale = Vector3(entity.effect_radius, 1.0, entity.effect_radius)

	_apply_facing_rotation(entity, prev_pos, had_prev_pos)

	if entity.entity_type == TacticalTypes.EntityType.SOLDIER:
		_apply_soldier_indicators(entity)

	if _has_custom_model:
		_apply_custom_model_state(entity)
	else:
		if entity.entity_type == TacticalTypes.EntityType.SOLDIER:
			_apply_soldier_fallback_visuals(entity)
		elif entity.entity_type == TacticalTypes.EntityType.MINE:
			_apply_mine_fallback_visuals(entity)
		elif entity.entity_type == TacticalTypes.EntityType.VEHICLE_BTR or entity.entity_type == TacticalTypes.EntityType.VEHICLE_BMP:
			_apply_vehicle_fallback_visuals(entity)


func update_animation(
	ai_state: TacticalSimulation.AiState,
	sim_running: bool,
	is_active: bool
) -> void:
	if _animation_player == null:
		return

	if not is_active:
		if _animation_player.is_playing():
			_animation_player.stop()
		return

	if not sim_running:
		if _animation_player.is_playing():
			_animation_player.pause()
		return

	var is_moving_state: bool = (
		ai_state == TacticalSimulation.AiState.MOVING
		or ai_state == TacticalSimulation.AiState.PATROL
		or ai_state == TacticalSimulation.AiState.ADVANCE
	)
	var target_anim: StringName = _move_anim_name if is_moving_state else _idle_anim_name
	if target_anim == &"":
		target_anim = _idle_anim_name if _idle_anim_name != &"" else _move_anim_name
	if target_anim == &"":
		return

	if _animation_player.current_animation != target_anim or not _animation_player.is_playing():
		_animation_player.play(target_anim)


func _apply_custom_model_state(entity: TacticalEntityData) -> void:
	if _custom_model_mount == null:
		return

	_apply_inactive_material_state(not entity.is_active)

	if visual_root != null:
		if entity.entity_type == TacticalTypes.EntityType.SOLDIER:
			if entity.is_active:
				visual_root.position = Vector3.ZERO
				visual_root.rotation.x = 0.0
			else:
				visual_root.position = Vector3(0.0, 0.25, 0.0)
				visual_root.rotation.x = deg_to_rad(82.0)
		elif entity.entity_type == TacticalTypes.EntityType.MINE:
			visual_root.scale = Vector3.ONE if entity.is_active else Vector3(0.75, 0.4, 0.75)


func _apply_soldier_indicators(entity: TacticalEntityData) -> void:
	if faction_ring != null:
		if _faction_ring_material == null:
			_faction_ring_material = StandardMaterial3D.new()
			_faction_ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			faction_ring.material_override = _faction_ring_material

		if not entity.is_active:
			_faction_ring_material.albedo_color = COLOR_INACTIVE
			_faction_ring_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		elif entity.faction == TacticalTypes.Faction.ALLY:
			_faction_ring_material.albedo_color = COLOR_ALLY_BODY
			_faction_ring_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		elif not entity.is_detected:
			_faction_ring_material.albedo_color = COLOR_ENEMY_HIDDEN_BODY
			_faction_ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		else:
			_faction_ring_material.albedo_color = COLOR_ENEMY_BODY
			_faction_ring_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED

	if role_marker != null:
		var show_marker: bool = visible and entity.is_active
		role_marker.visible = show_marker
		if show_marker:
			if _role_marker_material == null:
				_role_marker_material = StandardMaterial3D.new()
				_role_marker_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				role_marker.material_override = _role_marker_material
			_role_marker_material.albedo_color = _get_role_color(entity)


func _apply_facing_rotation(
	entity: TacticalEntityData,
	prev_pos: Vector2,
	had_prev_pos: bool
) -> void:
	if visual_root == null or not entity.is_active:
		return
	if not _is_movable_unit(entity):
		return

	var facing_dir: Vector2 = Vector2.ZERO
	if had_prev_pos:
		var delta_pos: Vector2 = entity.position_xz - prev_pos
		if delta_pos.length_squared() > 0.0001:
			facing_dir = delta_pos.normalized()

	if facing_dir == Vector2.ZERO and entity.has_destination:
		var to_dest: Vector2 = entity.destination_xz - entity.position_xz
		if to_dest.length_squared() > 0.01:
			facing_dir = to_dest.normalized()

	if facing_dir != Vector2.ZERO:
		visual_root.rotation.y = atan2(-facing_dir.x, -facing_dir.y)


func _apply_soldier_fallback_visuals(entity: TacticalEntityData) -> void:
	var body_mesh: MeshInstance3D = get_node_or_null("VisualRoot/BodyMesh") as MeshInstance3D
	var helmet_mesh: MeshInstance3D = get_node_or_null("VisualRoot/HelmetMesh") as MeshInstance3D
	var accent_mesh: MeshInstance3D = get_node_or_null("VisualRoot/RoleAccentMesh") as MeshInstance3D

	if visual_root != null:
		if entity.is_active:
			visual_root.position = Vector3.ZERO
			visual_root.rotation.x = 0.0
		else:
			visual_root.position = Vector3(0.0, 0.28, 0.0)
			visual_root.rotation.x = deg_to_rad(82.0)

	if body_mesh != null:
		if _body_material == null:
			_body_material = StandardMaterial3D.new()
			_body_material.roughness = 0.85
			body_mesh.material_override = _body_material

		if not entity.is_active:
			_body_material.albedo_color = COLOR_INACTIVE
			_body_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		elif entity.faction == TacticalTypes.Faction.ALLY:
			_body_material.albedo_color = COLOR_ALLY_BODY
			_body_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		elif not entity.is_detected:
			_body_material.albedo_color = COLOR_ENEMY_HIDDEN_BODY
			_body_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		else:
			_body_material.albedo_color = COLOR_ENEMY_BODY
			_body_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED

	var role_color: Color = COLOR_INACTIVE_DARK if not entity.is_active else _get_role_color(entity)
	if helmet_mesh != null:
		if _helmet_material == null:
			_helmet_material = StandardMaterial3D.new()
			_helmet_material.roughness = 0.75
			helmet_mesh.material_override = _helmet_material
		_helmet_material.albedo_color = role_color

	if accent_mesh != null:
		var show_accent: bool = (
			entity.is_active
			and entity.faction == TacticalTypes.Faction.ALLY
			and entity.soldier_role != TacticalTypes.SoldierRole.RIFLEMAN
			and entity.soldier_role != TacticalTypes.SoldierRole.NONE
		)
		accent_mesh.visible = show_accent
		if show_accent:
			if _accent_material == null:
				_accent_material = StandardMaterial3D.new()
				_accent_material.roughness = 0.70
				accent_mesh.material_override = _accent_material
			_accent_material.albedo_color = role_color


func _apply_mine_fallback_visuals(entity: TacticalEntityData) -> void:
	_cache_materials_recursive(visual_root)
	_apply_inactive_material_state(not entity.is_active)
	if visual_root != null:
		visual_root.scale = Vector3.ONE if entity.is_active else Vector3(0.75, 0.4, 0.75)


func _apply_vehicle_fallback_visuals(entity: TacticalEntityData) -> void:
	_cache_materials_recursive(visual_root)
	_apply_inactive_material_state(not entity.is_active)


func _fit_and_ground_custom_model(mount: Node3D) -> void:
	mount.position = Vector3.ZERO
	mount.scale = Vector3.ONE

	var raw_aabb: AABB = _compute_hierarchy_aabb(mount, mount)
	if raw_aabb.size.length_squared() <= 0.000001:
		return

	var scale_factor: float = 1.0
	if model_target_size > 0.0 and model_fit_axis != ModelFitAxis.NONE:
		var measured: float = _measure_aabb_axis(raw_aabb, model_fit_axis)
		if measured > 0.0001:
			scale_factor = model_target_size / measured

	mount.scale = Vector3.ONE * scale_factor
	var scaled_min: Vector3 = raw_aabb.position * scale_factor
	var scaled_center: Vector3 = raw_aabb.get_center() * scale_factor
	mount.position = Vector3(-scaled_center.x, -scaled_min.y, -scaled_center.z)


func _measure_aabb_axis(aabb: AABB, axis: ModelFitAxis) -> float:
	match axis:
		ModelFitAxis.HEIGHT_Y:
			return aabb.size.y
		ModelFitAxis.LENGTH_Z:
			return aabb.size.z
		ModelFitAxis.WIDTH_X:
			return aabb.size.x
		ModelFitAxis.MAX_XZ:
			return maxf(aabb.size.x, aabb.size.z)
		_:
			return 0.0


func _compute_hierarchy_aabb(node: Node3D, reference_root: Node3D) -> AABB:
	var result: AABB = AABB()
	var has_bounds: bool = false
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances_recursive(node, meshes)

	for mesh_inst: MeshInstance3D in meshes:
		if not mesh_inst.visible or mesh_inst.mesh == null:
			continue
		var local_aabb: AABB = mesh_inst.get_aabb()
		var rel_transform: Transform3D = _get_relative_transform(mesh_inst, reference_root)
		for i: int in range(8):
			var corner: Vector3 = rel_transform * local_aabb.get_endpoint(i)
			if not has_bounds:
				result = AABB(corner, Vector3.ZERO)
				has_bounds = true
			else:
				result = result.expand(corner)

	return result


func _get_relative_transform(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xform: Transform3D = Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != ancestor:
		if current is Node3D:
			xform = (current as Node3D).transform * xform
		current = current.get_parent()
	return xform


func _collect_mesh_instances_recursive(root_node: Node, out_meshes: Array[MeshInstance3D]) -> void:
	if root_node is MeshInstance3D:
		out_meshes.append(root_node as MeshInstance3D)
	for child: Node in root_node.get_children():
		_collect_mesh_instances_recursive(child, out_meshes)


func _cache_materials_recursive(root_node: Node) -> void:
	if root_node == null:
		return
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances_recursive(root_node, meshes)
	for mesh_inst: MeshInstance3D in meshes:
		if not _cached_material_overrides.has(mesh_inst):
			_cached_material_overrides[mesh_inst] = mesh_inst.material_override


func _apply_inactive_material_state(inactive: bool) -> void:
	if _is_inactive_material_applied == inactive:
		return
	_is_inactive_material_applied = inactive

	if inactive:
		var inactive_mat: StandardMaterial3D = _get_inactive_material()
		for mesh_inst: MeshInstance3D in _cached_material_overrides.keys():
			if is_instance_valid(mesh_inst):
				mesh_inst.material_override = inactive_mat
	else:
		_restore_cached_materials()


func _restore_cached_materials() -> void:
	for mesh_inst: MeshInstance3D in _cached_material_overrides.keys():
		if is_instance_valid(mesh_inst):
			mesh_inst.material_override = _cached_material_overrides[mesh_inst]


func _set_fallback_children_visible(show_fallback: bool) -> void:
	if visual_root == null:
		return
	for child: Node in visual_root.get_children():
		if child == _custom_model_mount:
			continue
		if child is Node3D:
			(child as Node3D).visible = show_fallback


func _setup_optional_animation_player(root_node: Node) -> void:
	_animation_player = _find_animation_player_recursive(root_node)
	if _animation_player == null:
		return

	var anim_list: PackedStringArray = _animation_player.get_animation_list()
	for anim_name: String in anim_list:
		var lower: String = anim_name.to_lower()
		if _idle_anim_name == &"" and (lower.contains("idle") or lower.contains("stand") or lower.contains("breath")):
			_idle_anim_name = StringName(anim_name)
		if _move_anim_name == &"" and (lower.contains("run") or lower.contains("walk") or lower.contains("move") or lower.contains("jog")):
			_move_anim_name = StringName(anim_name)

	if _idle_anim_name == &"" and not anim_list.is_empty():
		_idle_anim_name = StringName(anim_list[0])


func _find_animation_player_recursive(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child: Node in node.get_children():
		var found: AnimationPlayer = _find_animation_player_recursive(child)
		if found != null:
			return found
	return null


func _get_inactive_material() -> StandardMaterial3D:
	if _inactive_material == null:
		_inactive_material = StandardMaterial3D.new()
		_inactive_material.albedo_color = COLOR_INACTIVE_DARK
		_inactive_material.roughness = 0.95
	return _inactive_material


func _is_movable_unit(entity: TacticalEntityData) -> bool:
	return (
		entity.entity_type == TacticalTypes.EntityType.SOLDIER
		or entity.entity_type == TacticalTypes.EntityType.VEHICLE_BTR
		or entity.entity_type == TacticalTypes.EntityType.VEHICLE_BMP
	)


func _get_role_color(entity: TacticalEntityData) -> Color:
	if entity.faction == TacticalTypes.Faction.ENEMY:
		return COLOR_HELMET_ENEMY

	match entity.soldier_role:
		TacticalTypes.SoldierRole.SQUAD_LEADER:
			return COLOR_HELMET_LEADER
		TacticalTypes.SoldierRole.GRENADIER:
			return COLOR_HELMET_GRENADIER
		TacticalTypes.SoldierRole.GRENADIER_ASSISTANT:
			return COLOR_HELMET_ASSISTANT
		TacticalTypes.SoldierRole.MACHINE_GUNNER:
			return COLOR_HELMET_MG
		_:
			return COLOR_HELMET_RIFLEMAN
