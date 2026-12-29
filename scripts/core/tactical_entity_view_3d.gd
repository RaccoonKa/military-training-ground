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
const COLOR_HELMET_SENIOR_RIFLEMAN: Color = Color(0.68, 0.88, 0.28, 1.0)
const COLOR_HELMET_GRENADIER: Color = Color(0.90, 0.48, 0.18, 1.0)
const COLOR_HELMET_ASSISTANT: Color = Color(0.82, 0.62, 0.34, 1.0)
const COLOR_HELMET_MG: Color = Color(0.72, 0.34, 0.85, 1.0)
const COLOR_HELMET_RIFLEMAN: Color = Color(0.32, 0.68, 0.44, 1.0)
const COLOR_HELMET_DRIVER: Color = Color(0.26, 0.78, 0.86, 1.0)
const COLOR_HELMET_GUNNER: Color = Color(0.92, 0.32, 0.56, 1.0)
const COLOR_HELMET_SNIPER: Color = Color(0.88, 0.96, 1.0, 1.0)
const COLOR_HELMET_ENEMY: Color = Color(0.78, 0.22, 0.22, 1.0)

const TURRET_TURN_SPEED: float = 5.5
const SLOPE_ALIGN_SPEED: float = 7.5
const MAX_SLOPE_TILT_DEG: float = 34.0

@export var collision_layer_when_visible: int = 2
@export var model_scene: PackedScene = null
@export var model_subnode_name: String = ""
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
var _contact_shadow: MeshInstance3D = null
var _loaded_variant_key: String = ""
var _preferred_turret_node_name: String = ""
static var _model_scene_cache: Dictionary[String, PackedScene] = {}
var _animation_player: AnimationPlayer = null
var _soldier_animator: SoldierAnimator3D = null
var _idle_anim_name: StringName = &""
var _move_anim_name: StringName = &""
var _cached_material_overrides: Dictionary[MeshInstance3D, Material] = {}
var _is_inactive_material_applied: bool = false

var _last_position_xz: Vector2 = Vector2.ZERO
var _has_last_position: bool = false
var _desired_yaw: float = 0.0
var _current_terrain_up: Vector3 = Vector3.UP
var _has_terrain_up: bool = false
var _turret_node: Node3D = null
var _turret_base_basis: Basis = Basis.IDENTITY
var _turret_parent_up_axis: Vector3 = Vector3.UP
var _turret_current_yaw: float = 0.0
var _aim_direction_xz: Vector2 = Vector2(0.0, -1.0)


func _ready() -> void:
	if model_scene != null:
		mount_model_scene(model_scene)
	else:
		_refresh_turret_node()


func _ensure_unit_contact_shadow(entity_type: TacticalTypes.EntityType) -> void:
	if visual_root == null or _contact_shadow != null:
		return
	if entity_type == TacticalTypes.EntityType.SOLDIER:
		_contact_shadow = ContactShadow3D.create_shadow_instance(1.25, 1.35, 0.03)
		visual_root.add_child(_contact_shadow)
	elif DeploymentRules.is_vehicle_type(entity_type):
		_contact_shadow = ContactShadow3D.create_shadow_instance(4.6, 8.6, 0.02)
		visual_root.add_child(_contact_shadow)


func _stabilize_model_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			var lower_mesh: String = mi.name.to_lower()
			var is_track_strip: bool = "track" in lower_mesh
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
					if not is_track_strip and sm.cull_mode == BaseMaterial3D.CULL_DISABLED:
						sm.cull_mode = BaseMaterial3D.CULL_BACK
					mi.set_surface_override_material(s, sm)
	for child: Node in node.get_children():
		_stabilize_model_materials(child)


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
	_soldier_animator = null
	_idle_anim_name = &""
	_move_anim_name = &""
	_has_custom_model = false

	if scene == null:
		_set_fallback_children_visible(true)
		_refresh_turret_node()
		return false

	var instance: Node = scene.instantiate()
	if not (instance is Node3D):
		if instance != null:
			instance.queue_free()
		_set_fallback_children_visible(true)
		_refresh_turret_node()
		return false

	var content_node: Node3D = instance as Node3D
	if not model_subnode_name.is_empty():
		var extracted: Node3D = _extract_subnode_preserving_basis(content_node, model_subnode_name)
		if extracted != null:
			instance.free()
			content_node = extracted

	_prune_extra_lod_nodes(content_node)
	_fix_overscaled_shared_skins(content_node)
	_stabilize_model_materials(content_node)
	_set_fallback_children_visible(false)

	var mount: Node3D = Node3D.new()
	mount.name = "CustomModelMount"
	var yaw_pivot: Node3D = Node3D.new()
	yaw_pivot.name = "ModelYawPivot"
	yaw_pivot.rotation_degrees = Vector3(0.0, model_yaw_offset_deg, 0.0)

	yaw_pivot.add_child(content_node)
	mount.add_child(yaw_pivot)
	visual_root.add_child(mount)

	_custom_model_mount = mount
	_has_custom_model = true

	_setup_optional_animation_player(mount)
	_fit_and_ground_custom_model(mount)
	_setup_procedural_soldier_animator(mount)
	_cache_materials_recursive(mount)
	_refresh_turret_node()
	return true


func has_custom_model() -> bool:
	return _has_custom_model


func has_turret_node() -> bool:
	return _turret_node != null and is_instance_valid(_turret_node)


func get_turret_yaw_rad() -> float:
	if not has_turret_node():
		return 0.0
	return _turret_current_yaw


func face_direction_xz(dir_xz: Vector2) -> void:
	if visual_root == null or dir_xz.length_squared() <= 0.0001:
		return
	var norm_dir: Vector2 = dir_xz.normalized()
	_desired_yaw = atan2(-norm_dir.x, -norm_dir.y)
	_apply_visual_basis()


func update_terrain_slope(
	terrain_field: TerrainField3D,
	pos_xz: Vector2,
	half_length: float,
	half_width: float,
	delta: float
) -> void:
	if terrain_field == null or visual_root == null:
		return

	var fwd_xz: Vector2 = Vector2(-sin(_desired_yaw), -cos(_desired_yaw))
	var rgt_xz: Vector2 = Vector2(cos(_desired_yaw), -sin(_desired_yaw))

	var p_fl: Vector2 = pos_xz + fwd_xz * half_length - rgt_xz * half_width
	var p_fr: Vector2 = pos_xz + fwd_xz * half_length + rgt_xz * half_width
	var p_bl: Vector2 = pos_xz - fwd_xz * half_length - rgt_xz * half_width
	var p_br: Vector2 = pos_xz - fwd_xz * half_length + rgt_xz * half_width

	var y_fl: float = terrain_field.sample_mesh_surface_y(p_fl.x, p_fl.y)
	var y_fr: float = terrain_field.sample_mesh_surface_y(p_fr.x, p_fr.y)
	var y_bl: float = terrain_field.sample_mesh_surface_y(p_bl.x, p_bl.y)
	var y_br: float = terrain_field.sample_mesh_surface_y(p_br.x, p_br.y)
	var y_c: float = terrain_field.sample_mesh_surface_y(pos_xz.x, pos_xz.y)

	var dy_fwd: float = (y_fl + y_fr) * 0.5 - (y_bl + y_br) * 0.5
	var dy_rgt: float = (y_fr + y_br) * 0.5 - (y_fl + y_bl) * 0.5
	var vec_fwd: Vector3 = Vector3(fwd_xz.x * half_length * 2.0, dy_fwd, fwd_xz.y * half_length * 2.0)
	var vec_rgt: Vector3 = Vector3(rgt_xz.x * half_width * 2.0, dy_rgt, rgt_xz.y * half_width * 2.0)
	var target_up: Vector3 = vec_rgt.cross(vec_fwd)
	if target_up.length_squared() < 0.0001:
		target_up = Vector3.UP
	else:
		target_up = target_up.normalized()
		if target_up.y < 0.0:
			target_up = -target_up

	var min_up_y: float = cos(deg_to_rad(MAX_SLOPE_TILT_DEG))
	if target_up.y < min_up_y:
		var horiz: Vector2 = Vector2(target_up.x, target_up.z).normalized() * sqrt(maxf(0.0, 1.0 - min_up_y * min_up_y))
		target_up = Vector3(horiz.x, min_up_y, horiz.y).normalized()

	if not _has_terrain_up or delta <= 0.0:
		_current_terrain_up = target_up
		_has_terrain_up = true
	else:
		_current_terrain_up = _current_terrain_up.lerp(target_up, clampf(delta * SLOPE_ALIGN_SPEED, 0.0, 1.0)).normalized()

	# Seat hull firmly onto the 4 wheel/track contact plane so vehicles never float on hill crests
	var avg_4: float = (y_fl + y_fr + y_bl + y_br) * 0.25
	position.y = lerpf(avg_4, y_c, 0.35) - 0.04
	_apply_visual_basis()


func get_visual_up_vector() -> Vector3:
	if visual_root == null:
		return Vector3.UP
	return visual_root.basis.y.normalized()


func has_terrain_slope_initialized() -> bool:
	return _has_terrain_up


func _apply_visual_basis() -> void:
	if visual_root == null:
		return
	var up: Vector3 = _current_terrain_up if _has_terrain_up else Vector3.UP
	var fwd_3d: Vector3 = Vector3(-sin(_desired_yaw), 0.0, -cos(_desired_yaw))
	var right_on_slope: Vector3 = fwd_3d.cross(up)
	if right_on_slope.length_squared() < 0.0001:
		right_on_slope = Vector3(cos(_desired_yaw), 0.0, -sin(_desired_yaw))
	else:
		right_on_slope = right_on_slope.normalized()
	var fwd_on_slope: Vector3 = up.cross(right_on_slope).normalized()
	visual_root.basis = Basis(right_on_slope, up, -fwd_on_slope)


func set_aim_direction(dir_xz: Vector2, delta: float = -1.0) -> void:
	if dir_xz.length_squared() <= 0.0001:
		return
	_aim_direction_xz = dir_xz.normalized()
	if not has_turret_node() or visual_root == null:
		return

	var target_world_yaw: float = atan2(-_aim_direction_xz.x, -_aim_direction_xz.y)
	var local_target_yaw: float = wrapf(target_world_yaw - _desired_yaw, -PI, PI)

	if delta > 0.0:
		_turret_current_yaw = lerp_angle(
			_turret_current_yaw,
			local_target_yaw,
			clampf(delta * TURRET_TURN_SPEED, 0.0, 1.0)
		)
	else:
		_turret_current_yaw = local_target_yaw

	_turret_node.transform.basis = Basis(_turret_parent_up_axis, _turret_current_yaw) * _turret_base_basis


func get_visual_aabb() -> AABB:
	if visual_root == null:
		return AABB()
	if _has_custom_model and _custom_model_mount != null:
		return _compute_effective_hierarchy_aabb(_custom_model_mount, visual_root)
	return _compute_effective_hierarchy_aabb(visual_root, visual_root)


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
	_ensure_unit_contact_shadow(entity.entity_type)
	var entity_y: float = 0.0 if entity.entity_type == TacticalTypes.EntityType.TRENCH else surface_y
	position = Vector3(entity.position_xz.x, entity_y, entity.position_xz.y)
	_last_position_xz = entity.position_xz
	_has_last_position = true

	# Dynamically load or switch vehicle model & subnode for any variant (BTR, BMP, Bradley, Marder, T-72, Abrams, Leopard 2)
	if DeploymentRules.is_vehicle_type(entity.entity_type) and not entity.model_variant.is_empty() and entity.model_variant != _loaded_variant_key:
		var vinfo: Dictionary = DeploymentRules.get_vehicle_variant_info(entity.model_variant)
		if not vinfo.is_empty():
			_loaded_variant_key = entity.model_variant
			var v_model_path: String = String(vinfo.get("model_path", ""))
			var v_subnode: String = String(vinfo.get("subnode", ""))
			var v_len: float = float(vinfo.get("length", 0.0))
			var v_yaw: float = float(vinfo.get("yaw_deg", model_yaw_offset_deg))
			_preferred_turret_node_name = String(vinfo.get("turret_node", ""))
			model_subnode_name = v_subnode
			model_yaw_offset_deg = v_yaw
			if v_len > 0.0:
				model_target_size = v_len
			var target_scene: PackedScene = model_scene
			if not v_model_path.is_empty():
				if not _model_scene_cache.has(v_model_path):
					var loaded_res: Resource = load(v_model_path)
					if loaded_res is PackedScene:
						_model_scene_cache[v_model_path] = loaded_res as PackedScene
				if _model_scene_cache.has(v_model_path):
					target_scene = _model_scene_cache[v_model_path]
			if target_scene != null:
				model_scene = target_scene
				mount_model_scene(model_scene)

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
		elif DeploymentRules.is_vehicle_type(entity.entity_type):
			_apply_vehicle_fallback_visuals(entity)


func get_soldier_animator() -> SoldierAnimator3D:
	return _soldier_animator


func trigger_shot_animation() -> void:
	if _soldier_animator != null:
		_soldier_animator.trigger_shot()


func step_soldier_animation(
	delta: float,
	ai_state: TacticalSimulation.AiState,
	sim_running: bool,
	is_active: bool,
	is_aiming: bool = false
) -> void:
	if _soldier_animator == null:
		return
	var is_moving: bool = (
		ai_state == TacticalSimulation.AiState.MOVING
		or ai_state == TacticalSimulation.AiState.PATROL
		or ai_state == TacticalSimulation.AiState.ADVANCE
	)
	var aiming: bool = is_aiming or ai_state == TacticalSimulation.AiState.ENGAGING
	_soldier_animator.set_dead(not is_active)
	_soldier_animator.step(delta, is_moving, aiming, sim_running)


func update_animation(
	ai_state: TacticalSimulation.AiState,
	sim_running: bool,
	is_active: bool
) -> void:
	if _soldier_animator != null:
		_soldier_animator.set_dead(not is_active)
		return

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
			if _soldier_animator != null:
				visual_root.position = Vector3.ZERO
				_soldier_animator.set_dead(not entity.is_active)
			elif entity.is_active:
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

	# Default spawn orientation: face opposing side (ALLY faces North -Z, ENEMY faces South +Z)
	if facing_dir == Vector2.ZERO and not had_prev_pos:
		facing_dir = Vector2(0.0, -1.0) if entity.faction == TacticalTypes.Faction.ALLY else Vector2(0.0, 1.0)

	if facing_dir != Vector2.ZERO:
		_desired_yaw = atan2(-facing_dir.x, -facing_dir.y)
		_apply_visual_basis()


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
	if entity.entity_type == TacticalTypes.EntityType.VEHICLE_TANK and entity.is_active and visual_root != null:
		var hull_color: Color = Color(0.24, 0.42, 0.48, 1.0) if entity.faction == TacticalTypes.Faction.ALLY else Color(0.42, 0.22, 0.20, 1.0)
		for part_path: String in ["HullMesh", "Turret/TurretMesh", "Turret/BoreEvacuatorMesh"]:
			var part: MeshInstance3D = visual_root.get_node_or_null(part_path) as MeshInstance3D
			if part != null:
				var mat: StandardMaterial3D = StandardMaterial3D.new()
				mat.albedo_color = hull_color
				mat.roughness = 0.84
				part.material_override = mat
				_cached_material_overrides[part] = mat
	_apply_inactive_material_state(not entity.is_active)


func _fit_and_ground_custom_model(mount: Node3D) -> void:
	mount.position = Vector3.ZERO
	mount.scale = Vector3.ONE

	var raw_aabb: AABB = _compute_effective_hierarchy_aabb(mount, mount)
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


func _compute_effective_hierarchy_aabb(node: Node3D, reference_root: Node3D) -> AABB:
	var result: AABB = AABB()
	var has_bounds: bool = false
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances_recursive(node, meshes)

	for mesh_inst: MeshInstance3D in meshes:
		if not mesh_inst.visible or mesh_inst.mesh == null:
			continue
		var local_aabb: AABB = _compute_mesh_or_skinned_aabb(mesh_inst)
		var rel_transform: Transform3D = _get_relative_transform(mesh_inst, reference_root)
		for i: int in range(8):
			var corner: Vector3 = rel_transform * local_aabb.get_endpoint(i)
			if not has_bounds:
				result = AABB(corner, Vector3.ZERO)
				has_bounds = true
			else:
				result = result.expand(corner)
	return result


func _compute_mesh_or_skinned_aabb(mesh_inst: MeshInstance3D) -> AABB:
	var sk: Skin = mesh_inst.skin
	var parent_skel: Skeleton3D = mesh_inst.get_parent() as Skeleton3D
	if sk == null or parent_skel == null or mesh_inst.mesh == null:
		return mesh_inst.get_aabb()

	# Compute exact skinned AABB in current skeleton pose so rigged characters scale & ground accurately
	var box: AABB = AABB()
	var has: bool = false
	for s: int in range(mesh_inst.mesh.get_surface_count()):
		var arr: Array = mesh_inst.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES] as PackedInt32Array
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array
		if verts.is_empty() or bones.is_empty() or weights.is_empty():
			continue
		var stride: int = bones.size() / maxi(verts.size(), 1)
		for vi: int in range(verts.size()):
			var v: Vector3 = verts[vi]
			var out_v: Vector3 = Vector3.ZERO
			var w_sum: float = 0.0
			for k: int in range(stride):
				var w: float = weights[vi * stride + k]
				if w <= 0.0001:
					continue
				var bi: int = bones[vi * stride + k]
				var real_b: int = sk.get_bind_bone(bi)
				if real_b < 0:
					real_b = parent_skel.find_bone(sk.get_bind_name(bi))
				if real_b >= 0:
					var xf: Transform3D = parent_skel.get_bone_global_pose(real_b) * sk.get_bind_pose(bi)
					out_v += (xf * v) * w
					w_sum += w
			if w_sum > 0.001:
				out_v /= w_sum
			else:
				out_v = v
			box = box.expand(out_v) if has else AABB(out_v, Vector3.ZERO)
			has = true
	return box if has else mesh_inst.get_aabb()


func _fix_overscaled_shared_skins(root_node: Node) -> void:
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances_recursive(root_node, meshes)
	for mi: MeshInstance3D in meshes:
		if mi.skin == null or mi.mesh == null:
			continue
		var parent_skel: Skeleton3D = mi.get_parent() as Skeleton3D
		if parent_skel == null or mi.skin.get_bind_count() < 2:
			continue
		var raw_size: Vector3 = mi.mesh.get_aabb().size
		var raw_max: float = maxf(raw_size.x, maxf(raw_size.y, raw_size.z))
		var bp1_scale: float = mi.skin.get_bind_pose(1).basis.get_scale().x
		# Detect Sketchfab FBX bug where body meshes already in skeleton units share a scaled prop Skin
		if raw_max > 500.0 and bp1_scale > 2.0:
			var fixed_skin: Skin = mi.skin.duplicate() as Skin
			for k: int in range(fixed_skin.get_bind_count()):
				var bp: Transform3D = fixed_skin.get_bind_pose(k)
				var s_val: float = bp.basis.get_scale().x
				if s_val > 2.0:
					fixed_skin.set_bind_pose(k, Transform3D(bp.basis * (1.0 / s_val), bp.origin))
			mi.skin = fixed_skin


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

	for anim_key: StringName in [_idle_anim_name, _move_anim_name]:
		if anim_key != &"":
			var anim_res: Animation = _animation_player.get_animation(anim_key)
			if anim_res != null and anim_res.loop_mode == Animation.LOOP_NONE:
				anim_res.loop_mode = Animation.LOOP_LINEAR

	# Apply initial idle/standing pose immediately so rigged models never freeze in T-pose on pause
	if _idle_anim_name != &"":
		_animation_player.play(_idle_anim_name)
		_animation_player.advance(0.05)
		_animation_player.pause()


func _setup_procedural_soldier_animator(mount: Node3D) -> void:
	_soldier_animator = null
	# Use procedural Skeleton3D animation when a rigged character has no dedicated walk/run clip
	if _move_anim_name != &"":
		return
	var skel: Skeleton3D = _find_skeleton_recursive(mount)
	if skel == null:
		return
	if _animation_player != null:
		# Disable static AnimationPlayer so it never overwrites procedural bone poses
		_animation_player.active = false
	_soldier_animator = SoldierAnimator3D.new()
	_soldier_animator.setup(skel, mount, entity_id)


func _find_skeleton_recursive(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child: Node in node.get_children():
		var found: Skeleton3D = _find_skeleton_recursive(child)
		if found != null:
			return found
	return null


func _extract_subnode_preserving_basis(root_node: Node3D, subnode_name: String) -> Node3D:
	var target: Node3D = root_node.find_child(subnode_name, true, false) as Node3D
	if target == null:
		return null
	var rel_xf: Transform3D = _get_relative_transform(target, root_node)
	var parent_node: Node = target.get_parent()
	if parent_node != null:
		parent_node.remove_child(target)
	target.transform = Transform3D(rel_xf.basis, Vector3.ZERO)
	return target


func _prune_extra_lod_nodes(node: Node) -> void:
	var children: Array[Node] = node.get_children()
	for child: Node in children:
		var lower_name: String = child.name.to_lower()
		if lower_name.ends_with("_lod1") or lower_name.ends_with("_lod2") or lower_name.ends_with("_lod3"):
			if child is Node3D:
				(child as Node3D).visible = false
			node.remove_child(child)
			child.free()
		else:
			_prune_extra_lod_nodes(child)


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


func _refresh_turret_node() -> void:
	_turret_node = null
	_turret_base_basis = Basis.IDENTITY
	_turret_parent_up_axis = Vector3.UP
	_turret_current_yaw = 0.0
	if visual_root == null:
		return

	var search_root: Node = _custom_model_mount if (_has_custom_model and _custom_model_mount != null) else visual_root
	if _preferred_turret_node_name == "__NONE__":
		return
	if not _preferred_turret_node_name.is_empty():
		var pref_exact: Node3D = _find_named_node3d_recursive(search_root, _preferred_turret_node_name.to_lower(), true)
		if pref_exact != null:
			_turret_node = pref_exact
		else:
			_turret_node = _find_named_node3d_recursive(search_root, _preferred_turret_node_name.to_lower(), false)
	if _turret_node == null:
		var exact: Node3D = _find_named_node3d_recursive(search_root, "turret", true)
		if exact != null:
			_turret_node = exact
		else:
			_turret_node = _find_named_node3d_recursive(search_root, "turret", false)
	if _turret_node == null:
		_turret_node = _find_named_node3d_recursive(search_root, "tower", false)

	if _turret_node != null:
		_turret_base_basis = _turret_node.transform.basis
		var parent_3d: Node3D = _turret_node.get_parent() as Node3D
		if parent_3d != null:
			var parent_rel_basis: Basis = _get_relative_transform(parent_3d, visual_root).basis.orthonormalized()
			var up_local: Vector3 = parent_rel_basis.inverse() * Vector3.UP
			if up_local.length_squared() > 0.0001:
				_turret_parent_up_axis = up_local.normalized()


func _find_named_node3d_recursive(node: Node, pattern_lower: String, exact_match: bool) -> Node3D:
	if node == null:
		return null
	for child: Node in node.get_children():
		if child is Node3D:
			var lower_name: String = child.name.to_lower()
			var matched: bool = (lower_name == pattern_lower) if exact_match else lower_name.contains(pattern_lower)
			if matched:
				return child as Node3D
		var nested: Node3D = _find_named_node3d_recursive(child, pattern_lower, exact_match)
		if nested != null:
			return nested
	return null


func _is_movable_unit(entity: TacticalEntityData) -> bool:
	return entity.entity_type == TacticalTypes.EntityType.SOLDIER or DeploymentRules.is_vehicle_type(entity.entity_type)


static func get_role_color_for(role: TacticalTypes.SoldierRole, faction: TacticalTypes.Faction) -> Color:
	if faction == TacticalTypes.Faction.ENEMY:
		return COLOR_HELMET_ENEMY

	match role:
		TacticalTypes.SoldierRole.SQUAD_LEADER:
			return COLOR_HELMET_LEADER
		TacticalTypes.SoldierRole.SENIOR_RIFLEMAN:
			return COLOR_HELMET_SENIOR_RIFLEMAN
		TacticalTypes.SoldierRole.GRENADIER:
			return COLOR_HELMET_GRENADIER
		TacticalTypes.SoldierRole.GRENADIER_ASSISTANT:
			return COLOR_HELMET_ASSISTANT
		TacticalTypes.SoldierRole.MACHINE_GUNNER:
			return COLOR_HELMET_MG
		TacticalTypes.SoldierRole.DRIVER_MECHANIC:
			return COLOR_HELMET_DRIVER
		TacticalTypes.SoldierRole.GUNNER_OPERATOR:
			return COLOR_HELMET_GUNNER
		TacticalTypes.SoldierRole.SNIPER:
			return COLOR_HELMET_SNIPER
		_:
			return COLOR_HELMET_RIFLEMAN


func _get_role_color(entity: TacticalEntityData) -> Color:
	return get_role_color_for(entity.soldier_role, entity.faction)
