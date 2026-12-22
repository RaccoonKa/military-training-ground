class_name TacticalEntityData
extends Resource

const DEFAULT_HP_SOLDIER: float = 100.0
const DEFAULT_HP_BTR: float = 300.0
const DEFAULT_HP_BMP: float = 400.0
const DEFAULT_HP_TANK: float = 650.0

@export var id: int = -1
@export var display_name: String = ""
@export var model_variant: String = ""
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
@export var max_hp: float = 0.0
@export var hp: float = 0.0
@export var ammo: int = -1
@export var max_ammo: int = -1


static func get_default_max_hp(target_type: TacticalTypes.EntityType) -> float:
	match target_type:
		TacticalTypes.EntityType.SOLDIER:
			return DEFAULT_HP_SOLDIER
		TacticalTypes.EntityType.VEHICLE_BTR:
			return DEFAULT_HP_BTR
		TacticalTypes.EntityType.VEHICLE_BMP:
			return DEFAULT_HP_BMP
		TacticalTypes.EntityType.VEHICLE_TANK:
			return DEFAULT_HP_TANK
		_:
			return 0.0


func ensure_default_combat_stats() -> void:
	var default_max: float = get_default_max_hp(entity_type)
	if default_max <= 0.0:
		return
	if max_hp <= 0.0:
		max_hp = default_max
		if hp <= 0.0 and is_active:
			hp = max_hp
	hp = clampf(hp, 0.0, max_hp)
	if max_ammo >= 0 and ammo < 0:
		ammo = max_ammo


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
