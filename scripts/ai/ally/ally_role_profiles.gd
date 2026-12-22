class_name AllyRoleProfiles
extends RefCounted

enum CrewSpecialty {
	NONE,
	DRIVER,
	GUNNER,
}

const VEHICLE_DETECTION_RADIUS: float = 46.0


class RoleProfile extends RefCounted:
	var role: TacticalTypes.SoldierRole = TacticalTypes.SoldierRole.NONE
	var detection_radius: float = 36.0
	var preferred_range: float = 35.0
	var retreat_distance: float = 0.0
	var rear_offset_z: float = 0.0
	var flank_preference: float = 0.0
	var is_leader: bool = false
	var is_deputy: bool = false
	var is_vehicle_crew: bool = false
	var crew_specialty: CrewSpecialty = CrewSpecialty.NONE
	var pairs_with_role: TacticalTypes.SoldierRole = TacticalTypes.SoldierRole.NONE
	var pair_offset_distance: float = 3.0
	var prefers_armor_targets: bool = false
	var prefers_high_value_targets: bool = false
	var allows_trench_patrol: bool = false


static func get_profile(role: TacticalTypes.SoldierRole) -> RoleProfile:
	var p: RoleProfile = RoleProfile.new()
	p.role = role

	match role:
		TacticalTypes.SoldierRole.SQUAD_LEADER:
			p.detection_radius = 40.0
			p.preferred_range = 38.0
			p.is_leader = true
			p.prefers_high_value_targets = true
		TacticalTypes.SoldierRole.SENIOR_RIFLEMAN:
			p.detection_radius = 38.0
			p.preferred_range = 36.0
			p.is_deputy = true
			p.allows_trench_patrol = true
		TacticalTypes.SoldierRole.GRENADIER:
			p.detection_radius = 36.0
			p.preferred_range = 34.0
			p.prefers_armor_targets = true
		TacticalTypes.SoldierRole.GRENADIER_ASSISTANT:
			p.detection_radius = 36.0
			p.preferred_range = 34.0
			p.pairs_with_role = TacticalTypes.SoldierRole.GRENADIER
			p.pair_offset_distance = 3.0
		TacticalTypes.SoldierRole.MACHINE_GUNNER:
			p.detection_radius = 42.0
			p.preferred_range = 42.0
			p.allows_trench_patrol = true
		TacticalTypes.SoldierRole.RIFLEMAN:
			p.detection_radius = 36.0
			p.preferred_range = 34.0
			p.allows_trench_patrol = true
		TacticalTypes.SoldierRole.DRIVER_MECHANIC:
			p.detection_radius = 36.0
			p.preferred_range = 32.0
			p.rear_offset_z = 4.0
			p.is_vehicle_crew = true
			p.crew_specialty = CrewSpecialty.DRIVER
		TacticalTypes.SoldierRole.GUNNER_OPERATOR:
			p.detection_radius = 46.0
			p.preferred_range = 46.0
			p.rear_offset_z = 3.0
			p.is_vehicle_crew = true
			p.crew_specialty = CrewSpecialty.GUNNER
			p.prefers_armor_targets = true
			p.prefers_high_value_targets = true
		TacticalTypes.SoldierRole.SNIPER:
			p.detection_radius = 58.0
			p.preferred_range = 56.0
			p.retreat_distance = 18.0
			p.rear_offset_z = 8.0
			p.flank_preference = 1.0
			p.prefers_high_value_targets = true
		_:
			p.detection_radius = 36.0
			p.preferred_range = 34.0

	return p


static func get_detection_radius(
	role: TacticalTypes.SoldierRole,
	entity_type: TacticalTypes.EntityType
) -> float:
	if entity_type == TacticalTypes.EntityType.VEHICLE_TANK:
		return 48.0
	if entity_type == TacticalTypes.EntityType.VEHICLE_BTR or entity_type == TacticalTypes.EntityType.VEHICLE_BMP:
		return VEHICLE_DETECTION_RADIUS
	return get_profile(role).detection_radius


static func score_target(
	observer_role: TacticalTypes.SoldierRole,
	observer_pos: Vector2,
	target: TacticalEntityData
) -> float:
	if target == null or not target.is_active or not target.is_detected:
		return -1.0

	var dist: float = observer_pos.distance_to(target.position_xz)
	var is_armor: bool = (
		target.entity_type == TacticalTypes.EntityType.VEHICLE_BTR
		or target.entity_type == TacticalTypes.EntityType.VEHICLE_BMP
		or target.entity_type == TacticalTypes.EntityType.VEHICLE_TANK
	)

	var value_score: float = 30.0
	var dist_penalty_weight: float = 0.45

	match observer_role:
		TacticalTypes.SoldierRole.SNIPER:
			dist_penalty_weight = 0.15
			if is_armor:
				value_score = 25.0
			else:
				value_score = _sniper_role_priority(target.soldier_role)
		TacticalTypes.SoldierRole.GRENADIER:
			dist_penalty_weight = 0.40
			if is_armor:
				value_score = 120.0
			else:
				value_score = _standard_role_priority(target.soldier_role)
		TacticalTypes.SoldierRole.GUNNER_OPERATOR:
			dist_penalty_weight = 0.25
			if is_armor:
				value_score = 115.0
			else:
				value_score = _gunner_role_priority(target.soldier_role)
		TacticalTypes.SoldierRole.MACHINE_GUNNER:
			dist_penalty_weight = 0.65
			value_score = 45.0 if is_armor else (_standard_role_priority(target.soldier_role) + 12.0)
		_:
			dist_penalty_weight = 0.55
			value_score = 50.0 if is_armor else _standard_role_priority(target.soldier_role)

	return value_score - dist * dist_penalty_weight


static func _sniper_role_priority(target_role: TacticalTypes.SoldierRole) -> float:
	match target_role:
		TacticalTypes.SoldierRole.SQUAD_LEADER:
			return 110.0
		TacticalTypes.SoldierRole.GRENADIER:
			return 92.0
		TacticalTypes.SoldierRole.SNIPER:
			return 86.0
		TacticalTypes.SoldierRole.MACHINE_GUNNER:
			return 76.0
		TacticalTypes.SoldierRole.SENIOR_RIFLEMAN:
			return 66.0
		TacticalTypes.SoldierRole.GUNNER_OPERATOR:
			return 60.0
		_:
			return 40.0


static func _gunner_role_priority(target_role: TacticalTypes.SoldierRole) -> float:
	match target_role:
		TacticalTypes.SoldierRole.SQUAD_LEADER:
			return 88.0
		TacticalTypes.SoldierRole.GRENADIER:
			return 82.0
		TacticalTypes.SoldierRole.SNIPER:
			return 78.0
		TacticalTypes.SoldierRole.MACHINE_GUNNER:
			return 68.0
		_:
			return 42.0


static func _standard_role_priority(target_role: TacticalTypes.SoldierRole) -> float:
	match target_role:
		TacticalTypes.SoldierRole.SQUAD_LEADER:
			return 58.0
		TacticalTypes.SoldierRole.MACHINE_GUNNER:
			return 54.0
		TacticalTypes.SoldierRole.GRENADIER:
			return 52.0
		TacticalTypes.SoldierRole.SNIPER:
			return 50.0
		_:
			return 40.0
