class_name WeaponProfiles
extends RefCounted

enum WeaponKind {
	NONE,
	ASSAULT_RIFLE,
	MACHINE_GUN,
	RPG,
	SNIPER_RIFLE,
	AUTOCANNON_BTR,
	AUTOCANNON_BMP,
	TANK_CANNON,
}


class WeaponProfile extends RefCounted:
	var weapon_kind: WeaponKind = WeaponKind.NONE
	var display_name: String = "Нет"
	var max_range: float = 0.0
	var min_range: float = 0.0
	var fire_cooldown: float = 1.0
	var damage: float = 0.0
	var base_hit_chance: float = 0.0
	var armor_multiplier: float = 0.1
	var infantry_multiplier: float = 1.0
	var tracer_color: Color = Color(1.0, 0.90, 0.45, 1.0)
	var is_explosive: bool = false
	var burst_visual_count: int = 1


static func get_profile_for_entity(entity: TacticalEntityData) -> WeaponProfile:
	var p: WeaponProfile = WeaponProfile.new()
	if entity == null:
		return p

	if entity.entity_type == TacticalTypes.EntityType.VEHICLE_BTR:
		p.weapon_kind = WeaponKind.AUTOCANNON_BTR
		p.display_name = "30-мм 2А72 (БТР)"
		p.max_range = 62.0
		p.min_range = 0.0
		p.fire_cooldown = 0.85
		p.damage = 34.0
		p.base_hit_chance = 0.56
		p.armor_multiplier = 0.75
		p.infantry_multiplier = 1.0
		p.tracer_color = Color(0.98, 0.78, 0.30, 1.0)
		p.is_explosive = false
		p.burst_visual_count = 2
		return p

	if entity.entity_type == TacticalTypes.EntityType.VEHICLE_BMP:
		p.weapon_kind = WeaponKind.AUTOCANNON_BMP
		p.display_name = "30-мм 2А42 (БМП)"
		p.max_range = 68.0
		p.min_range = 0.0
		p.fire_cooldown = 1.15
		p.damage = 50.0
		p.base_hit_chance = 0.62
		p.armor_multiplier = 1.15
		p.infantry_multiplier = 1.0
		p.tracer_color = Color(1.0, 0.62, 0.22, 1.0)
		p.is_explosive = true
		p.burst_visual_count = 2
		return p

	if entity.entity_type == TacticalTypes.EntityType.VEHICLE_TANK:
		p.weapon_kind = WeaponKind.TANK_CANNON
		p.display_name = "125-мм 2А46 (Танк)"
		p.max_range = 76.0
		p.min_range = 0.0
		p.fire_cooldown = 2.6
		p.damage = 140.0
		p.base_hit_chance = 0.68
		p.armor_multiplier = 1.35
		p.infantry_multiplier = 0.85
		p.tracer_color = Color(1.0, 0.48, 0.12, 1.0)
		p.is_explosive = true
		p.burst_visual_count = 1
		return p

	if entity.entity_type != TacticalTypes.EntityType.SOLDIER:
		return p

	match entity.soldier_role:
		TacticalTypes.SoldierRole.GRENADIER:
			p.weapon_kind = WeaponKind.RPG
			p.display_name = "РПГ-7В"
			p.min_range = 6.0
			p.max_range = 48.0
			p.fire_cooldown = 3.8
			p.damage = 125.0
			p.base_hit_chance = 0.62
			p.armor_multiplier = 1.25
			p.infantry_multiplier = 0.70
			p.tracer_color = Color(1.0, 0.42, 0.16, 1.0)
			p.is_explosive = true
			p.burst_visual_count = 1
		TacticalTypes.SoldierRole.GRENADIER_ASSISTANT:
			p.weapon_kind = WeaponKind.ASSAULT_RIFLE
			p.display_name = "АК-74М (прикрытие)"
			p.max_range = 38.0
			p.fire_cooldown = 0.60
			p.damage = 12.0
			p.base_hit_chance = 0.44
			p.armor_multiplier = 0.08
			p.infantry_multiplier = 1.0
			p.tracer_color = Color(1.0, 0.88, 0.46, 1.0)
			p.burst_visual_count = 1
		TacticalTypes.SoldierRole.MACHINE_GUNNER:
			p.weapon_kind = WeaponKind.MACHINE_GUN
			p.display_name = "ПКМ"
			p.max_range = 52.0
			p.fire_cooldown = 0.32
			p.damage = 12.0
			p.base_hit_chance = 0.40
			p.armor_multiplier = 0.10
			p.infantry_multiplier = 1.0
			p.tracer_color = Color(1.0, 0.74, 0.28, 1.0)
			p.burst_visual_count = 2
		TacticalTypes.SoldierRole.SNIPER:
			p.weapon_kind = WeaponKind.SNIPER_RIFLE
			p.display_name = "СВД"
			p.max_range = 68.0
			p.fire_cooldown = 1.8
			p.damage = 55.0
			p.base_hit_chance = 0.76
			p.armor_multiplier = 0.12
			p.infantry_multiplier = 1.0
			p.tracer_color = Color(0.86, 0.96, 1.0, 1.0)
			p.burst_visual_count = 1
		_:
			p.weapon_kind = WeaponKind.ASSAULT_RIFLE
			p.display_name = "АК-74М"
			p.max_range = 44.0
			p.fire_cooldown = 0.55
			p.damage = 14.0
			p.base_hit_chance = 0.48
			p.armor_multiplier = 0.08
			p.infantry_multiplier = 1.0
			p.tracer_color = Color(1.0, 0.90, 0.48, 1.0)
			p.burst_visual_count = 1

	return p


static func get_tracer_color_for_kind(kind: WeaponKind) -> Color:
	match kind:
		WeaponKind.MACHINE_GUN:
			return Color(1.0, 0.74, 0.28, 1.0)
		WeaponKind.RPG:
			return Color(1.0, 0.42, 0.16, 1.0)
		WeaponKind.SNIPER_RIFLE:
			return Color(0.86, 0.96, 1.0, 1.0)
		WeaponKind.AUTOCANNON_BTR:
			return Color(0.98, 0.78, 0.30, 1.0)
		WeaponKind.AUTOCANNON_BMP:
			return Color(1.0, 0.62, 0.22, 1.0)
		WeaponKind.TANK_CANNON:
			return Color(1.0, 0.48, 0.12, 1.0)
		_:
			return Color(1.0, 0.90, 0.48, 1.0)
