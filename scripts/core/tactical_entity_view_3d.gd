class_name TacticalEntityView3D
extends Node3D

const COLOR_ALLY_BODY: Color = Color(0.24, 0.56, 0.78, 1.0)
const COLOR_ENEMY_BODY: Color = Color(0.78, 0.24, 0.24, 1.0)
const COLOR_ENEMY_HIDDEN_BODY: Color = Color(0.78, 0.24, 0.24, 0.45)
const COLOR_INACTIVE: Color = Color(0.38, 0.40, 0.38, 1.0)
const COLOR_INACTIVE_DARK: Color = Color(0.24, 0.26, 0.24, 1.0)

const COLOR_HELMET_LEADER: Color = Color(0.95, 0.80, 0.22, 1.0)
const COLOR_HELMET_GRENADIER: Color = Color(0.90, 0.48, 0.18, 1.0)
const COLOR_HELMET_ASSISTANT: Color = Color(0.82, 0.62, 0.34, 1.0)
const COLOR_HELMET_MG: Color = Color(0.72, 0.34, 0.85, 1.0)
const COLOR_HELMET_RIFLEMAN: Color = Color(0.26, 0.34, 0.26, 1.0)
const COLOR_HELMET_ENEMY: Color = Color(0.32, 0.14, 0.14, 1.0)

@export var collision_layer_when_visible: int = 2

var entity_id: int = BattleState.NO_SELECTION

@onready var visual_root: Node3D = get_node_or_null("VisualRoot") as Node3D
@onready var hit_area: Area3D = get_node_or_null("HitArea") as Area3D
@onready var selection_ring: MeshInstance3D = get_node_or_null("SelectionRing") as MeshInstance3D
@onready var effect_radius_ring: MeshInstance3D = get_node_or_null("EffectRadiusRing") as MeshInstance3D

var _body_material: StandardMaterial3D = null
var _helmet_material: StandardMaterial3D = null
var _accent_material: StandardMaterial3D = null
var _inactive_material: StandardMaterial3D = null
var _last_position_xz: Vector2 = Vector2.ZERO
var _has_last_position: bool = false


func apply_data(
	entity: TacticalEntityData,
	is_selected: bool,
	show_undetected: bool,
	show_effect_radius: bool
) -> void:
	if entity == null:
		return

	var prev_pos: Vector2 = _last_position_xz
	var had_prev_pos: bool = _has_last_position

	entity_id = entity.id
	position = Vector3(entity.position_xz.x, 0.0, entity.position_xz.y)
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
		_apply_soldier_visuals(entity)
	elif entity.entity_type == TacticalTypes.EntityType.MINE:
		_apply_mine_visuals(entity)
	elif entity.entity_type == TacticalTypes.EntityType.VEHICLE_BTR or entity.entity_type == TacticalTypes.EntityType.VEHICLE_BMP:
		_apply_vehicle_visuals(entity)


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


func _apply_soldier_visuals(entity: TacticalEntityData) -> void:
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


func _apply_mine_visuals(entity: TacticalEntityData) -> void:
	var disc_mesh: MeshInstance3D = get_node_or_null("VisualRoot/DiscMesh") as MeshInstance3D
	var cap_mesh: MeshInstance3D = get_node_or_null("VisualRoot/CapMesh") as MeshInstance3D
	var override_mat: StandardMaterial3D = null if entity.is_active else _get_inactive_material()

	if disc_mesh != null:
		disc_mesh.material_override = override_mat
	if cap_mesh != null:
		cap_mesh.material_override = override_mat
	if visual_root != null:
		visual_root.scale = Vector3.ONE if entity.is_active else Vector3(0.75, 0.4, 0.75)


func _apply_vehicle_visuals(entity: TacticalEntityData) -> void:
	var hull_mesh: MeshInstance3D = get_node_or_null("VisualRoot/HullMesh") as MeshInstance3D
	var turret_mesh: MeshInstance3D = get_node_or_null("VisualRoot/TurretMesh") as MeshInstance3D
	var override_mat: StandardMaterial3D = null if entity.is_active else _get_inactive_material()

	if hull_mesh != null:
		hull_mesh.material_override = override_mat
	if turret_mesh != null:
		turret_mesh.material_override = override_mat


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
