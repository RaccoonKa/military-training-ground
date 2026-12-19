class_name TacticalEntityData
extends Resource

@export var id: int = -1
@export var display_name: String = ""
@export var faction: TacticalTypes.Faction = TacticalTypes.Faction.ALLY
@export var entity_type: TacticalTypes.EntityType = TacticalTypes.EntityType.SOLDIER
@export var soldier_role: TacticalTypes.SoldierRole = TacticalTypes.SoldierRole.NONE
@export var control_mode: TacticalTypes.ControlMode = TacticalTypes.ControlMode.MANUAL
@export var position_xz: Vector2 = Vector2.ZERO
@export var has_destination: bool = false
@export var destination_xz: Vector2 = Vector2.ZERO
@export var is_detected: bool = true
@export var effect_radius: float = 0.0
@export var is_active: bool = true


func is_valid() -> bool:
	if id < 0:
		return false
	if effect_radius < 0.0:
		return false
	if entity_type != TacticalTypes.EntityType.SOLDIER and soldier_role != TacticalTypes.SoldierRole.NONE:
		return false
	return true


func set_destination(target_xz: Vector2) -> void:
	destination_xz = target_xz
	has_destination = true


func clear_destination() -> void:
	has_destination = false
	destination_xz = Vector2.ZERO
