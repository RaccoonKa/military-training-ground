class_name VehicleAiController
extends RefCounted

const MIN_VEHICLE_SPACING: float = 10.0
const SEPARATION_RADIUS: float = 8.0
const MAX_SEPARATION_RATIO: float = 0.45
const WAYPOINT_REACH_THRESHOLD: float = 0.6
const GOAL_CHANGE_THRESHOLD: float = 0.8
const ARRIVAL_THRESHOLD: float = 0.45
const EDGE_MARGIN: float = 4.5
const DEFAULT_TRENCH_Z_RATIO: float = 0.62
const RETREAT_CLEAR_HYSTERESIS: float = 4.0
const BTR_FLANK_SHIFT_FACTOR: float = 0.78
const BTR_MAX_FLANK_SPAN: float = 36.0
const BMP_FLANK_SHIFT_FACTOR: float = 0.18
const BMP_MAX_HOME_SHIFT: float = 6.0

var _home_positions: Dictionary[int, Vector2] = {}
var _assigned_slots: Dictionary[int, Vector2] = {}
var _priority_targets: Dictionary[int, int] = {}
var _aim_directions: Dictionary[int, Vector2] = {}
var _move_directions: Dictionary[int, Vector2] = {}

var _paths: Dictionary[int, PackedVector2Array] = {}
var _goals: Dictionary[int, Vector2] = {}
var _path_versions: Dictionary[int, int] = {}

var _is_retreating: Dictionary[int, bool] = {}
var _retreat_event_emitted: Dictionary[int, bool] = {}
var _retreat_goals: Dictionary[int, Vector2] = {}


func set_home_position(entity_id: int, pos_xz: Vector2) -> void:
	_home_positions[entity_id] = pos_xz


func set_move_direction(entity_id: int, dir_xz: Vector2) -> void:
	if dir_xz.length_squared() > 0.0001:
		_move_directions[entity_id] = dir_xz.normalized()


func get_priority_target(entity_id: int) -> int:
	return _priority_targets.get(entity_id, BattleState.NO_SELECTION)


func get_assigned_slot(entity_id: int) -> Vector2:
	return _assigned_slots.get(entity_id, Vector2.ZERO)


func has_assigned_slot(entity_id: int) -> bool:
	return _assigned_slots.has(entity_id)


func get_entity_path(entity_id: int) -> PackedVector2Array:
	if not _paths.has(entity_id):
		return PackedVector2Array()
	return _paths[entity_id].duplicate()


func has_aim_direction(entity_id: int) -> bool:
	return _aim_directions.has(entity_id)


func get_aim_direction(entity_id: int) -> Vector2:
	return _aim_directions.get(entity_id, Vector2(0.0, -1.0))


func is_retreating(entity_id: int) -> bool:
	return _is_retreating.get(entity_id, false)


func clear_entity(entity_id: int) -> void:
	_home_positions.erase(entity_id)
	_assigned_slots.erase(entity_id)
	_priority_targets.erase(entity_id)
	_aim_directions.erase(entity_id)
	_move_directions.erase(entity_id)
	_paths.erase(entity_id)
	_goals.erase(entity_id)
	_path_versions.erase(entity_id)
	_is_retreating.erase(entity_id)
	_retreat_event_emitted.erase(entity_id)
	_retreat_goals.erase(entity_id)


func clear_all() -> void:
	_home_positions.clear()
	_assigned_slots.clear()
	_priority_targets.clear()
	_aim_directions.clear()
	_move_directions.clear()
	_paths.clear()
	_goals.clear()
	_path_versions.clear()
	_is_retreating.clear()
	_retreat_event_emitted.clear()
	_retreat_goals.clear()


func invalidate_paths() -> void:
	_paths.clear()
	_path_versions.clear()


func invalidate_paths_for_faction(faction: TacticalTypes.Faction, entities: Array[TacticalEntityData]) -> void:
	for entity: TacticalEntityData in entities:
		if entity == null or entity.faction != faction or not VehicleProfiles.is_vehicle(entity.entity_type):
			continue
		_paths.erase(entity.id)
		_path_versions.erase(entity.id)


func update_coordination(
	entities: Array[TacticalEntityData],
	tactical_grid: TacticalGrid,
	knowledge: AiKnowledge,
	map_size_xz: Vector2
) -> PackedStringArray:
	var events: PackedStringArray = PackedStringArray()

	var ally_vehicles: Array[TacticalEntityData] = []
	var enemy_vehicles: Array[TacticalEntityData] = []
	var active_allies: Array[TacticalEntityData] = []
	var detected_enemies: Array[TacticalEntityData] = []
	var trench_pos: Vector2 = Vector2(-1.0, -1.0)

	for entity: TacticalEntityData in entities:
		if entity == null or not entity.is_active:
			continue
		if entity.entity_type == TacticalTypes.EntityType.TRENCH and entity.faction == TacticalTypes.Faction.ALLY:
			trench_pos = entity.position_xz
			continue
		if not _is_movable_unit(entity):
			continue

		if entity.faction == TacticalTypes.Faction.ALLY:
			active_allies.append(entity)
			if VehicleProfiles.is_vehicle(entity.entity_type):
				ally_vehicles.append(entity)
				if not _home_positions.has(entity.id):
					_home_positions[entity.id] = entity.position_xz
		else:
			if entity.is_detected:
				detected_enemies.append(entity)
			if VehicleProfiles.is_vehicle(entity.entity_type):
				enemy_vehicles.append(entity)
				if not _home_positions.has(entity.id):
					_home_positions[entity.id] = entity.position_xz

	# Gunner layer runs for ALL active vehicles (both MANUAL and AUTONOMOUS)
	_update_gunner_layer(ally_vehicles, detected_enemies, Vector2(0.0, -1.0))
	_update_gunner_layer(enemy_vehicles, active_allies, Vector2(0.0, 1.0))

	# Driver layer: assign support/standoff slots and evaluate threat retreat
	_assigned_slots.clear()
	_update_ally_vehicle_plan(ally_vehicles, detected_enemies, trench_pos, tactical_grid, knowledge, map_size_xz, events)
	_update_enemy_vehicle_plan(enemy_vehicles, active_allies, trench_pos, tactical_grid, knowledge, map_size_xz)

	return events


func plan_autonomous_step(
	entity: TacticalEntityData,
	tactical_grid: TacticalGrid,
	knowledge: AiKnowledge
) -> Dictionary:
	var map_size: Vector2 = tactical_grid.get_map_size_xz()

	# Priority 1: Explicit manual destination on an AUTONOMOUS vehicle (routed around trench & known mines)
	if entity.has_destination:
		var manual_goal: Vector2 = entity.destination_xz.clamp(Vector2.ZERO, map_size)
		if entity.position_xz.distance_to(manual_goal) <= ARRIVAL_THRESHOLD:
			return {
				"has_move": false,
				"waypoint": manual_goal,
				"final_goal": manual_goal,
				"state": TacticalSimulation.AiState.IDLE,
				"is_manual_goal": true,
			}

		var manual_wp: Vector2 = _get_or_update_waypoint(entity, manual_goal, tactical_grid, knowledge)
		_record_movement_aim(entity, manual_wp)
		return {
			"has_move": true,
			"waypoint": manual_wp,
			"final_goal": manual_goal,
			"state": TacticalSimulation.AiState.MOVING,
			"is_manual_goal": true,
		}

	# Priority 2: Threat retreat phase
	if _is_retreating.get(entity.id, false) and _retreat_goals.has(entity.id):
		var retreat_goal: Vector2 = _retreat_goals[entity.id]
		if entity.position_xz.distance_to(retreat_goal) > ARRIVAL_THRESHOLD:
			var retreat_wp: Vector2 = _get_or_update_waypoint(entity, retreat_goal, tactical_grid, knowledge)
			_record_movement_aim(entity, retreat_wp)
			return {
				"has_move": true,
				"waypoint": retreat_wp,
				"final_goal": retreat_goal,
				"state": TacticalSimulation.AiState.MOVING,
				"is_manual_goal": false,
			}

		var retreat_hold_state: TacticalSimulation.AiState = (
			TacticalSimulation.AiState.WATCHING
			if get_priority_target(entity.id) != BattleState.NO_SELECTION
			else TacticalSimulation.AiState.IDLE
		)
		return {
			"has_move": false,
			"waypoint": entity.position_xz,
			"final_goal": retreat_goal,
			"state": retreat_hold_state,
			"is_manual_goal": false,
		}

	# Priority 3: Assigned support / standoff slot
	var slot: Vector2 = _assigned_slots.get(entity.id, entity.position_xz)
	if entity.position_xz.distance_to(slot) > ARRIVAL_THRESHOLD:
		var slot_wp: Vector2 = _get_or_update_waypoint(entity, slot, tactical_grid, knowledge)
		_record_movement_aim(entity, slot_wp)
		var move_state: TacticalSimulation.AiState = (
			TacticalSimulation.AiState.ADVANCE
			if entity.faction == TacticalTypes.Faction.ENEMY
			else TacticalSimulation.AiState.MOVING
		)
		return {
			"has_move": true,
			"waypoint": slot_wp,
			"final_goal": slot,
			"state": move_state,
			"is_manual_goal": false,
		}

	var hold_state: TacticalSimulation.AiState = (
		TacticalSimulation.AiState.WATCHING
		if get_priority_target(entity.id) != BattleState.NO_SELECTION
		else TacticalSimulation.AiState.IDLE
	)
	return {
		"has_move": false,
		"waypoint": entity.position_xz,
		"final_goal": slot,
		"state": hold_state,
		"is_manual_goal": false,
	}


func compute_separation_offset(
	entity: TacticalEntityData,
	all_entities: Array[TacticalEntityData],
	radius: float = SEPARATION_RADIUS
) -> Vector2:
	if entity == null or radius <= 0.0:
		return Vector2.ZERO

	var push: Vector2 = Vector2.ZERO
	for other: TacticalEntityData in all_entities:
		if other == null or other.id == entity.id or not other.is_active:
			continue
		if other.faction != entity.faction or not VehicleProfiles.is_vehicle(other.entity_type):
			continue

		var diff: Vector2 = entity.position_xz - other.position_xz
		var dist: float = diff.length()
		if dist >= radius:
			continue

		if dist <= 0.0001:
			var angle: float = float(entity.id - other.id) * 1.618
			push += Vector2(cos(angle), sin(angle))
		else:
			var falloff: float = (radius - dist) / radius
			push += (diff / dist) * falloff

	if push.length() > 1.0:
		push = push.normalized()
	return push


func _update_gunner_layer(
	vehicles: Array[TacticalEntityData],
	visible_opponents: Array[TacticalEntityData],
	default_front_dir: Vector2
) -> void:
	for vehicle: TacticalEntityData in vehicles:
		var best_target: TacticalEntityData = _pick_best_target(vehicle.position_xz, visible_opponents)
		if best_target != null:
			_priority_targets[vehicle.id] = best_target.id
			var to_target: Vector2 = best_target.position_xz - vehicle.position_xz
			if to_target.length_squared() > 0.0001:
				_aim_directions[vehicle.id] = to_target.normalized()
			else:
				_aim_directions[vehicle.id] = default_front_dir
		else:
			_priority_targets[vehicle.id] = BattleState.NO_SELECTION
			if _move_directions.has(vehicle.id):
				_aim_directions[vehicle.id] = _move_directions[vehicle.id]
			else:
				_aim_directions[vehicle.id] = default_front_dir


func _pick_best_target(
	vehicle_pos: Vector2,
	visible_opponents: Array[TacticalEntityData]
) -> TacticalEntityData:
	var best: TacticalEntityData = null
	var best_score: float = -1e9
	for opponent: TacticalEntityData in visible_opponents:
		if opponent == null or not opponent.is_active or not opponent.is_detected:
			continue
		var score: float = AllyRoleProfiles.score_target(
			TacticalTypes.SoldierRole.GUNNER_OPERATOR,
			vehicle_pos,
			opponent
		)
		if score > best_score:
			best_score = score
			best = opponent
	return best


func _update_ally_vehicle_plan(
	ally_vehicles: Array[TacticalEntityData],
	detected_enemies: Array[TacticalEntityData],
	trench_pos: Vector2,
	tactical_grid: TacticalGrid,
	knowledge: AiKnowledge,
	map_size_xz: Vector2,
	events: PackedStringArray
) -> void:
	if ally_vehicles.is_empty():
		return

	var has_trench: bool = trench_pos.x >= 0.0
	var anchor: Vector2 = trench_pos if has_trench else Vector2(map_size_xz.x * 0.5, map_size_xz.y * DEFAULT_TRENCH_Z_RATIO)
	var threat_x: float = anchor.x
	var has_threat: bool = not detected_enemies.is_empty()
	if has_threat:
		var sum_x: float = 0.0
		for enemy: TacticalEntityData in detected_enemies:
			sum_x += enemy.position_xz.x
		threat_x = sum_x / float(detected_enemies.size())

	var occupied: Array[Vector2] = []
	var bmp_auto: Array[TacticalEntityData] = []
	var btr_auto: Array[TacticalEntityData] = []

	for vehicle: TacticalEntityData in ally_vehicles:
		if vehicle.control_mode != TacticalTypes.ControlMode.AUTONOMOUS or vehicle.has_destination:
			occupied.append(vehicle.position_xz)
			_is_retreating.erase(vehicle.id)
			_retreat_event_emitted.erase(vehicle.id)
			_retreat_goals.erase(vehicle.id)
			continue
		if vehicle.entity_type == TacticalTypes.EntityType.VEHICLE_BMP:
			bmp_auto.append(vehicle)
		else:
			btr_auto.append(vehicle)

	# Process BMPs (deep anchor) before BTRs (mobile flank shift) so spacing keeps both clear
	var ordered_auto: Array[TacticalEntityData] = []
	ordered_auto.append_array(bmp_auto)
	ordered_auto.append_array(btr_auto)

	var trench_half_z: float = _get_max_trench_half_z(knowledge)
	var min_rear_z: float = (anchor.y + maxf(8.0, trench_half_z + 3.0)) if has_trench else EDGE_MARGIN

	for vehicle: TacticalEntityData in ordered_auto:
		var profile: VehicleProfiles.VehicleProfile = VehicleProfiles.get_profile(vehicle.entity_type)
		var closest_threat: TacticalEntityData = _find_most_dangerous_close_threat(
			vehicle.position_xz,
			detected_enemies,
			profile.danger_distance
		)

		if closest_threat != null:
			var was_retreating: bool = _is_retreating.get(vehicle.id, false)
			_is_retreating[vehicle.id] = true

			var need_new_goal: bool = not was_retreating or not _retreat_goals.has(vehicle.id)
			if not need_new_goal:
				var cur_goal: Vector2 = _retreat_goals[vehicle.id]
				if not tactical_grid.is_point_safe_for_vehicle(TacticalTypes.Faction.ALLY, cur_goal, knowledge):
					need_new_goal = true
				elif cur_goal.distance_to(closest_threat.position_xz) < profile.danger_distance and cur_goal.y < map_size_xz.y - EDGE_MARGIN - 1.0:
					need_new_goal = true

			if need_new_goal:
				var retreat_goal: Vector2 = _compute_safe_retreat_goal(
					vehicle.position_xz,
					closest_threat.position_xz,
					anchor,
					has_trench,
					profile,
					occupied,
					tactical_grid,
					knowledge,
					map_size_xz
				)
				_retreat_goals[vehicle.id] = retreat_goal

			if not _retreat_event_emitted.get(vehicle.id, false):
				_retreat_event_emitted[vehicle.id] = true
				events.append("%s меняет позицию: отход от угрозы" % vehicle.display_name)

			var active_retreat: Vector2 = _retreat_goals[vehicle.id]
			occupied.append(active_retreat)
			_assigned_slots[vehicle.id] = active_retreat
			continue

		# Check whether an active retreat phase can safely end
		if _is_retreating.get(vehicle.id, false):
			var nearest_any: float = _distance_to_closest_enemy(vehicle.position_xz, detected_enemies)
			if nearest_any > profile.danger_distance + RETREAT_CLEAR_HYSTERESIS:
				_is_retreating[vehicle.id] = false
				_retreat_event_emitted[vehicle.id] = false
				_retreat_goals.erase(vehicle.id)
			elif _retreat_goals.has(vehicle.id):
				var keep_retreat: Vector2 = _retreat_goals[vehicle.id]
				occupied.append(keep_retreat)
				_assigned_slots[vehicle.id] = keep_retreat
				continue

		var home_pos: Vector2 = _home_positions.get(vehicle.id, vehicle.position_xz)
		var desired_x: float = home_pos.x
		if has_threat:
			if profile.flank_shift_enabled:
				var shifted: float = lerpf(home_pos.x, threat_x, BTR_FLANK_SHIFT_FACTOR)
				desired_x = clampf(shifted, anchor.x - BTR_MAX_FLANK_SPAN, anchor.x + BTR_MAX_FLANK_SPAN)
			else:
				var gentle: float = lerpf(home_pos.x, threat_x, BMP_FLANK_SHIFT_FACTOR)
				desired_x = clampf(gentle, home_pos.x - BMP_MAX_HOME_SHIFT, home_pos.x + BMP_MAX_HOME_SHIFT)

		var desired_z: float = anchor.y + profile.support_offset_z
		var slot: Vector2 = _claim_safe_vehicle_slot(
			Vector2(desired_x, desired_z),
			occupied,
			TacticalTypes.Faction.ALLY,
			tactical_grid,
			knowledge,
			map_size_xz,
			min_rear_z,
			map_size_xz.y - EDGE_MARGIN
		)
		_assigned_slots[vehicle.id] = slot


func _update_enemy_vehicle_plan(
	enemy_vehicles: Array[TacticalEntityData],
	active_allies: Array[TacticalEntityData],
	trench_pos: Vector2,
	tactical_grid: TacticalGrid,
	knowledge: AiKnowledge,
	map_size_xz: Vector2
) -> void:
	if enemy_vehicles.is_empty():
		return

	var has_trench: bool = trench_pos.x >= 0.0
	var anchor: Vector2 = trench_pos if has_trench else Vector2(map_size_xz.x * 0.5, map_size_xz.y * DEFAULT_TRENCH_Z_RATIO)
	var trench_half_z: float = _get_max_trench_half_z(knowledge)
	var max_front_z: float = (anchor.y - maxf(8.0, trench_half_z + 3.0)) if has_trench else (map_size_xz.y - EDGE_MARGIN)

	var occupied: Array[Vector2] = []
	for vehicle: TacticalEntityData in enemy_vehicles:
		if vehicle.control_mode != TacticalTypes.ControlMode.AUTONOMOUS or vehicle.has_destination:
			occupied.append(vehicle.position_xz)

	var ally_center_x: float = anchor.x
	if not active_allies.is_empty():
		var sum_x: float = 0.0
		for ally: TacticalEntityData in active_allies:
			sum_x += ally.position_xz.x
		ally_center_x = sum_x / float(active_allies.size())

	for vehicle: TacticalEntityData in enemy_vehicles:
		if vehicle.control_mode != TacticalTypes.ControlMode.AUTONOMOUS or vehicle.has_destination:
			continue

		var profile: VehicleProfiles.VehicleProfile = VehicleProfiles.get_profile(vehicle.entity_type)
		var home_pos: Vector2 = _home_positions.get(vehicle.id, vehicle.position_xz)
		var desired_x: float = lerpf(home_pos.x, ally_center_x, 0.25) if profile.flank_shift_enabled else home_pos.x
		var desired_z: float = anchor.y - profile.support_offset_z

		var slot: Vector2 = _claim_safe_vehicle_slot(
			Vector2(desired_x, desired_z),
			occupied,
			TacticalTypes.Faction.ENEMY,
			tactical_grid,
			knowledge,
			map_size_xz,
			EDGE_MARGIN,
			maxf(max_front_z, EDGE_MARGIN)
		)
		_assigned_slots[vehicle.id] = slot


func _compute_safe_retreat_goal(
	origin: Vector2,
	threat_pos: Vector2,
	anchor: Vector2,
	has_trench: bool,
	profile: VehicleProfiles.VehicleProfile,
	occupied: Array[Vector2],
	tactical_grid: TacticalGrid,
	knowledge: AiKnowledge,
	map_size_xz: Vector2
) -> Vector2:
	var target_z: float = maxf(origin.y + 10.0, anchor.y + profile.retreat_distance)
	if not has_trench:
		target_z = origin.y + maxf(profile.retreat_distance - origin.distance_to(threat_pos), 10.0)

	var away_x: float = origin.x - threat_pos.x
	var shift_x: float = 0.0
	if absf(away_x) > 1.0:
		shift_x = signf(away_x) * 4.0

	var desired: Vector2 = Vector2(origin.x + shift_x, target_z)
	var min_z: float = maxf(origin.y + 2.0, (anchor.y + 8.0) if has_trench else EDGE_MARGIN)
	min_z = minf(min_z, map_size_xz.y - EDGE_MARGIN)
	return _claim_safe_vehicle_slot(
		desired,
		occupied,
		TacticalTypes.Faction.ALLY,
		tactical_grid,
		knowledge,
		map_size_xz,
		min_z,
		map_size_xz.y - EDGE_MARGIN
	)


func _claim_safe_vehicle_slot(
	desired: Vector2,
	occupied: Array[Vector2],
	faction: TacticalTypes.Faction,
	tactical_grid: TacticalGrid,
	knowledge: AiKnowledge,
	map_size_xz: Vector2,
	min_z: float,
	max_z: float
) -> Vector2:
	var clamped_min_z: float = minf(min_z, max_z)
	var clamped_max_z: float = maxf(min_z, max_z)
	var base: Vector2 = _clamp_vehicle_pos(desired, map_size_xz, clamped_min_z, clamped_max_z)

	if _is_slot_valid(base, occupied, faction, tactical_grid, knowledge):
		occupied.append(base)
		return base

	var z_offsets: PackedFloat32Array = PackedFloat32Array([0.0, 4.0, -4.0, 8.0, -8.0])
	for z_off: float in z_offsets:
		for step_idx: int in range(0, 7):
			var x_mag: float = float(step_idx) * 6.0
			var x_signs: PackedFloat32Array = PackedFloat32Array([0.0]) if step_idx == 0 else PackedFloat32Array([1.0, -1.0])
			for sign_val: float in x_signs:
				var candidate: Vector2 = _clamp_vehicle_pos(
					desired + Vector2(sign_val * x_mag, z_off),
					map_size_xz,
					clamped_min_z,
					clamped_max_z
				)
				if _is_slot_valid(candidate, occupied, faction, tactical_grid, knowledge):
					occupied.append(candidate)
					return candidate

	occupied.append(base)
	return base


func _is_slot_valid(
	pos: Vector2,
	occupied: Array[Vector2],
	faction: TacticalTypes.Faction,
	tactical_grid: TacticalGrid,
	knowledge: AiKnowledge
) -> bool:
	if not tactical_grid.is_point_safe_for_vehicle(faction, pos, knowledge):
		return false
	for other_pt: Vector2 in occupied:
		if pos.distance_to(other_pt) < MIN_VEHICLE_SPACING:
			return false
	return true


func _get_or_update_waypoint(
	entity: TacticalEntityData,
	goal_xz: Vector2,
	tactical_grid: TacticalGrid,
	knowledge: AiKnowledge
) -> Vector2:
	tactical_grid.rebuild_vehicle_faction(entity.faction, knowledge)
	var grid_version: int = tactical_grid.get_vehicle_built_version(entity.faction)
	var needs_rebuild: bool = false

	if not _paths.has(entity.id) or _paths[entity.id].is_empty():
		needs_rebuild = true
	elif _path_versions.get(entity.id, -1) != grid_version:
		needs_rebuild = true
	elif not _goals.has(entity.id) or _goals[entity.id].distance_to(goal_xz) > GOAL_CHANGE_THRESHOLD:
		needs_rebuild = true

	if needs_rebuild:
		var new_path: PackedVector2Array = tactical_grid.find_vehicle_path(
			entity.faction,
			entity.position_xz,
			goal_xz,
			true
		)
		_paths[entity.id] = new_path
		_goals[entity.id] = goal_xz
		_path_versions[entity.id] = grid_version

	var path: PackedVector2Array = _paths.get(entity.id, PackedVector2Array())
	while path.size() > 1 and entity.position_xz.distance_to(path[0]) <= WAYPOINT_REACH_THRESHOLD:
		path.remove_at(0)

	_paths[entity.id] = path
	if path.is_empty():
		return goal_xz
	return path[0]


func _record_movement_aim(entity: TacticalEntityData, waypoint: Vector2) -> void:
	var dir: Vector2 = waypoint - entity.position_xz
	if dir.length_squared() <= 0.0001:
		return
	var norm_dir: Vector2 = dir.normalized()
	_move_directions[entity.id] = norm_dir
	if get_priority_target(entity.id) == BattleState.NO_SELECTION:
		_aim_directions[entity.id] = norm_dir


func _find_most_dangerous_close_threat(
	origin: Vector2,
	detected_enemies: Array[TacticalEntityData],
	danger_distance: float
) -> TacticalEntityData:
	var best: TacticalEntityData = null
	var best_priority: float = -1e9
	for enemy: TacticalEntityData in detected_enemies:
		if enemy == null or not enemy.is_active or not enemy.is_detected:
			continue
		var dist: float = origin.distance_to(enemy.position_xz)
		if dist >= danger_distance:
			continue
		var bonus: float = 0.0
		if VehicleProfiles.is_vehicle(enemy.entity_type):
			bonus = 30.0
		elif enemy.soldier_role == TacticalTypes.SoldierRole.GRENADIER:
			bonus = 25.0
		var threat_score: float = bonus + (danger_distance - dist)
		if threat_score > best_priority:
			best_priority = threat_score
			best = enemy
	return best


func _distance_to_closest_enemy(
	origin: Vector2,
	detected_enemies: Array[TacticalEntityData]
) -> float:
	var best_dist: float = 1e9
	for enemy: TacticalEntityData in detected_enemies:
		if enemy == null or not enemy.is_active or not enemy.is_detected:
			continue
		var d: float = origin.distance_to(enemy.position_xz)
		if d < best_dist:
			best_dist = d
	return best_dist


func _clamp_vehicle_pos(
	pos: Vector2,
	map_size_xz: Vector2,
	min_z: float,
	max_z: float
) -> Vector2:
	var min_x: float = minf(EDGE_MARGIN, map_size_xz.x * 0.5)
	var max_x: float = maxf(map_size_xz.x - EDGE_MARGIN, map_size_xz.x * 0.5)
	return Vector2(clampf(pos.x, min_x, max_x), clampf(pos.y, min_z, max_z))


func _get_max_trench_half_z(knowledge: AiKnowledge) -> float:
	if knowledge == null:
		return 3.0
	var max_hz: float = 3.0
	for trench: Dictionary in knowledge.get_known_trenches():
		var hs: Vector2 = trench["half_size_xz"] as Vector2
		max_hz = maxf(max_hz, hs.y)
	return max_hz


func _is_movable_unit(entity: TacticalEntityData) -> bool:
	return entity.entity_type == TacticalTypes.EntityType.SOLDIER or VehicleProfiles.is_vehicle(entity.entity_type)
