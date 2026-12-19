class_name TacticalEntityView3D
extends Node3D

const COLOR_ALLY_BODY: Color = Color(0.24, 0.56, 0.78, 1.0)
const COLOR_ENEMY_BODY: Color = Color(0.78, 0.24, 0.24, 1.0)
const COLOR_ENEMY_HIDDEN_BODY: Color = Color(0.78, 0.24, 0.24, 0.45)

const COLOR_HELMET_LEADER: Color = Color(0.95, 0.80, 0.22, 1.0)
const COLOR_HELMET_GRENADIER: Color = Color(0.90, 0.48, 0.18, 1.0)
const COLOR_HELMET_ASSISTANT: Color = Color(0.82, 0.62, 0.34, 1.0)
const COLOR_HELMET_MG: Color = Color(0.72, 0.34, 0.85, 1.0)
const COLOR_HELMET_RIFLEMAN: Color = Color(0.26, 0.34, 0.26, 1.0)
const COLOR_HELMET_ENEMY: Color = Color(0.32, 0.14, 0.14, 1.0)

@export var collision_layer_when_visible: int = 2

var entity_id: int = BattleState.NO_SELECTION

@onready var hit_area: Area3D = get_node_or_null("HitArea") as Area3D
@onready var selection_ring: MeshInstance3D = get_node_or_null("SelectionRing") as MeshInstance3D
@onready var effect_radius_ring: MeshInstance3D = get_node_or_null("EffectRadiusRing") as MeshInstance3D

var _body_material: StandardMaterial3D = null
var _helmet_material: StandardMaterial3D = null
var _accent_material: StandardMaterial3D = null


func apply_data(
	entity: TacticalEntityData,
	is_selected: bool,
	show_undetected: bool,
	show_effect_radius: bool
) -> void:
	if entity == null:
		return

	entity_id = entity.id
	position = Vector3(entity.position_xz.x, 0.0, entity.position_xz.y)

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
		effect_radius_ring.visible = visible and has_radius and (is_selected or show_effect_radius)
		if has_radius:
			effect_radius_ring.scale = Vector3(entity.effect_radius, 1.0, entity.effect_radius)

	if entity.entity_type == TacticalTypes.EntityType.SOLDIER:
		_apply_soldier_visuals(entity)


func _apply_soldier_visuals(entity: TacticalEntityData) -> void:
	var body_mesh: MeshInstance3D = get_node_or_null("VisualRoot/BodyMesh") as MeshInstance3D
	var helmet_mesh: MeshInstance3D = get_node_or_null("VisualRoot/HelmetMesh") as MeshInstance3D
	var accent_mesh: MeshInstance3D = get_node_or_null("VisualRoot/RoleAccentMesh") as MeshInstance3D

	if body_mesh != null:
		if _body_material == null:
			_body_material = StandardMaterial3D.new()
			_body_material.roughness = 0.85
			body_mesh.material_override = _body_material

		if entity.faction == TacticalTypes.Faction.ALLY:
			_body_material.albedo_color = COLOR_ALLY_BODY
			_body_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		elif not entity.is_detected:
			_body_material.albedo_color = COLOR_ENEMY_HIDDEN_BODY
			_body_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		else:
			_body_material.albedo_color = COLOR_ENEMY_BODY
			_body_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED

	var role_color: Color = _get_role_color(entity)
	if helmet_mesh != null:
		if _helmet_material == null:
			_helmet_material = StandardMaterial3D.new()
			_helmet_material.roughness = 0.75
			helmet_mesh.material_override = _helmet_material
		_helmet_material.albedo_color = role_color

	if accent_mesh != null:
		var show_accent: bool = (
			entity.faction == TacticalTypes.Faction.ALLY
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
