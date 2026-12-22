class_name VehicleProfiles
extends RefCounted

const BTR_MAX_SPEED: float = 7.5
const BMP_MAX_SPEED: float = 6.5
const TANK_MAX_SPEED: float = 5.6


class VehicleProfile extends RefCounted:
	var entity_type: TacticalTypes.EntityType = TacticalTypes.EntityType.VEHICLE_BTR
	var max_speed: float = 7.5
	var support_offset_z: float = 16.0
	var danger_distance: float = 20.0
	var retreat_distance: float = 26.0
	var flank_shift_enabled: bool = true
	var obstacle_margin: float = 2.0
	var wire_weight: float = 3.0
	var mine_weight: float = 100.0
	var trench_weight: float = 120.0
	var detection_radius: float = 46.0
	var driver_profile: AllyRoleProfiles.RoleProfile = null
	var gunner_profile: AllyRoleProfiles.RoleProfile = null


static func is_vehicle(entity_type: TacticalTypes.EntityType) -> bool:
	return (
		entity_type == TacticalTypes.EntityType.VEHICLE_BTR
		or entity_type == TacticalTypes.EntityType.VEHICLE_BMP
		or entity_type == TacticalTypes.EntityType.VEHICLE_TANK
	)


static func get_profile(entity_type: TacticalTypes.EntityType) -> VehicleProfile:
	var p: VehicleProfile = VehicleProfile.new()
	p.entity_type = entity_type
	p.driver_profile = AllyRoleProfiles.get_profile(TacticalTypes.SoldierRole.DRIVER_MECHANIC)
	p.gunner_profile = AllyRoleProfiles.get_profile(TacticalTypes.SoldierRole.GUNNER_OPERATOR)
	p.detection_radius = p.gunner_profile.detection_radius

	match entity_type:
		TacticalTypes.EntityType.VEHICLE_BMP:
			p.max_speed = BMP_MAX_SPEED
			p.support_offset_z = 21.0
			p.danger_distance = 22.0
			p.retreat_distance = 30.0
			p.flank_shift_enabled = false
			p.obstacle_margin = 2.2
			p.wire_weight = 3.5
			p.mine_weight = 100.0
			p.trench_weight = 120.0
		TacticalTypes.EntityType.VEHICLE_TANK:
			p.max_speed = TANK_MAX_SPEED
			p.support_offset_z = 26.0
			p.danger_distance = 24.0
			p.retreat_distance = 32.0
			p.flank_shift_enabled = false
			p.obstacle_margin = 2.4
			p.wire_weight = 2.0
			p.mine_weight = 100.0
			p.trench_weight = 120.0
			p.detection_radius = 48.0
		_:
			p.max_speed = BTR_MAX_SPEED
			p.support_offset_z = 16.0
			p.danger_distance = 20.0
			p.retreat_distance = 26.0
			p.flank_shift_enabled = true
			p.obstacle_margin = 2.0
			p.wire_weight = 3.0
			p.mine_weight = 100.0
			p.trench_weight = 120.0

	return p
