class_name AllyAiController
extends RefCounted

const WAYPOINT_REACH_THRESHOLD: float = 0.45
const GOAL_CHANGE_THRESHOLD: float = 0.6
const ARRIVAL_THRESHOLD: float = 0.35
const SNIPER_RETREAT_STEP_DIST: float = 16.0
const PATROL_OFFSET_X: float = 1.0
const PATROL_SPEED_FACTOR: float = 0.35
const EDGE_MARGIN: float = 3.0

var _coordinator: AllySquadCoordinator = AllySquadCoordinator.new()
var _paths: Dictionary[int, PackedVector2Array] = {}
var _goals: Dictionary[int, Vector2] = {}
var _path_versions: Dictionary[int, int] = {}
var _patrol_directions: Dictionary[int, float] = {}


func get_coordinator() -> AllySquadCoordinator:
	return _coordinator


func set_home_position(entity_id: int, pos_xz: Vector2) -> void:
	_coordinator.set_home_position(entity_id, pos_xz)
	if not _patrol_directions.has(entity_id):
		_patrol_directions[entity_id] = 1.0 if (entity_id % 2 == 0) else -1.0


func update_squad_coordination(
	entities: Array[TacticalEntityData],
	map_size_xz: Vector2
) -> String:
	return _coordinator.update_coordination(entities, map_size_xz)


func get_leader_id() -> int:
	return _coordinator.get_leader_id()


func get_priority_target(entity_id: int) -> int:
	return _coordinator.get_priority_target(entity_id)


func get_assigned_slot(entity_id: int) -> Vector2:
	return _coordinator.get_assigned_slot(entity_id)


func get_entity_path(entity_id: int) -> PackedVector2Array:
	if not _paths.has(entity_id):
		return PackedVector2Array()
	return _paths[entity_id].duplicate()


func compute_separation_offset(
	entity: TacticalEntityData,
	all_entities: Array[TacticalEntityData]
) -> Vector2:
	return _coordinator.compute_separation_offset(entity, all_entities)


func clear_entity(entity_id: int) -> void:
	_paths.erase(entity_id)
	_goals.erase(entity_id)
	_path_versions.erase(entity_id)
	_patrol_directions.erase(entity_id)
	_coordinator.clear_entity(entity_id)


func clear_all() -> void:
	_paths.clear()
	_goals.clear()
	_path_versions.clear()
	_patrol_directions.clear()
	_coordinator.clear_all()


func invalidate_paths() -> void:
	_paths.clear()
	_path_versions.clear()


func plan_autonomous_step(
	entity: TacticalEntityData,
	all_entities: Array[TacticalEntityData],
	tactical_grid: TacticalGrid,
	knowledge: AiKnowledge,
	is_ai_vs_ai: bool
) -> Dictionary:
	var profile: AllyRoleProfiles.RoleProfile = AllyRoleProfiles.get_profile(entity.soldier_role)
	var map_size: Vector2 = tactical_grid.get_map_size_xz()

	# 1. Sniper safe retreat check when detected active enemy gets closer than retreat_distance
	if profile.retreat_distance > 0.0:
		var closest_threat: TacticalEntityData = _find_closest_detected_enemy(entity.position_xz, all_entities)
		if closest_threat != null and entity.position_xz.distance_to(closest_threat.position_xz) < profile.retreat_distance:
			var retreat_goal: Vector2 = _compute_safe_retreat_goal(
				entity.position_xz,
				closest_threat.position_xz,
				map_size,
				tactical_grid,
				knowledge
			)
			var retreat_wp: Vector2 = _get_or_update_waypoint(entity, retreat_goal, tactical_grid)
			return {
				"has_move": true,
				"waypoint": retreat_wp,
				"speed_factor": 1.0,
				"state": TacticalSimulation.AiState.MOVING,
			}

	# 2. Assigned role slot (or stay put if none assigned)
	var slot: Vector2 = _coordinator.get_assigned_slot(entity.id) if _coordinator.has_assigned_slot(entity.id) else entity.position_xz
	if entity.position_xz.distance_to(slot) > ARRIVAL_THRESHOLD:
		var slot_wp: Vector2 = _get_or_update_waypoint(entity, slot, tactical_grid)
		return {
			"has_move": true,
			"waypoint": slot_wp,
			"speed_factor": 1.0,
			"state": TacticalSimulation.AiState.MOVING,
		}

	# 3. At assigned slot: watch priority target if any enemy is detected
	if _coordinator.get_priority_target(entity.id) != BattleState.NO_SELECTION:
		return {
			"has_move": false,
			"waypoint": entity.position_xz,
			"speed_factor": 0.0,
			"state": TacticalSimulation.AiState.WATCHING,
		}

	# 4. Idle or gentle safe trench patrol for rifle roles in AI_VS_AI
	if is_ai_vs_ai and profile.allows_trench_patrol:
		var dir: float = _patrol_directions.get(entity.id, 1.0)
		var patrol_pt: Vector2 = Vector2(
			clampf(slot.x + dir * PATROL_OFFSET_X, EDGE_MARGIN, maxf(map_size.x - EDGE_MARGIN, EDGE_MARGIN)),
			slot.y
		)
		if tactical_grid.is_point_safe_for_faction(TacticalTypes.Faction.ALLY, patrol_pt, knowledge):
			if entity.position_xz.distance_to(patrol_pt) <= ARRIVAL_THRESHOLD:
				_patrol_directions[entity.id] = -dir
			return {
				"has_move": true,
				"waypoint": patrol_pt,
				"speed_factor": PATROL_SPEED_FACTOR,
				"state": TacticalSimulation.AiState.PATROL,
			}

	return {
		"has_move": false,
		"waypoint": entity.position_xz,
		"speed_factor": 0.0,
		"state": TacticalSimulation.AiState.IDLE,
	}


func _get_or_update_waypoint(
	entity: TacticalEntityData,
	goal_xz: Vector2,
	tactical_grid: TacticalGrid
) -> Vector2:
	var grid_version: int = tactical_grid.get_built_version(TacticalTypes.Faction.ALLY)
	var needs_rebuild: bool = false

	if not _paths.has(entity.id) or _paths[entity.id].is_empty():
		needs_rebuild = true
	elif _path_versions.get(entity.id, -1) != grid_version:
		needs_rebuild = true
	elif not _goals.has(entity.id) or _goals[entity.id].distance_to(goal_xz) > GOAL_CHANGE_THRESHOLD:
		needs_rebuild = true

	if needs_rebuild:
		var new_path: PackedVector2Array = tactical_grid.find_path(
			TacticalTypes.Faction.ALLY,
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


func _find_closest_detected_enemy(
	origin: Vector2,
	all_entities: Array[TacticalEntityData]
) -> TacticalEntityData:
	var best: TacticalEntityData = null
	var best_dist: float = 1e9
	for entity: TacticalEntityData in all_entities:
		if entity == null or not entity.is_active:
			continue
		if entity.faction != TacticalTypes.Faction.ENEMY or not entity.is_detected:
			continue
		if entity.entity_type != TacticalTypes.EntityType.SOLDIER and entity.entity_type != TacticalTypes.EntityType.VEHICLE_BTR and entity.entity_type != TacticalTypes.EntityType.VEHICLE_BMP:
			continue
		var d: float = origin.distance_to(entity.position_xz)
		if d < best_dist:
			best_dist = d
			best = entity
	return best


func _compute_safe_retreat_goal(
	origin: Vector2,
	threat_pos: Vector2,
	map_size: Vector2,
	tactical_grid: TacticalGrid,
	knowledge: AiKnowledge
) -> Vector2:
	var away: Vector2 = origin - threat_pos
	if away.length_squared() < 0.01:
		away = Vector2(0.0, 1.0)
	else:
		away = away.normalized()

	# Bias retreat toward friendly rear (+Z) so sniper falls back into safe rear ground
	var retreat_dir: Vector2 = (away + Vector2(0.0, 0.75)).normalized()
	var base_goal: Vector2 = _clamp_to_map(origin + retreat_dir * SNIPER_RETREAT_STEP_DIST, map_size)
	if tactical_grid.is_point_safe_for_faction(TacticalTypes.Faction.ALLY, base_goal, knowledge):
		return base_goal

	for shift: float in [6.0, -6.0, 12.0, -12.0]:
		var alt: Vector2 = _clamp_to_map(base_goal + Vector2(shift, 0.0), map_size)
		if tactical_grid.is_point_safe_for_faction(TacticalTypes.Faction.ALLY, alt, knowledge):
			return alt

	return base_goal


func _clamp_to_map(pos: Vector2, map_size: Vector2) -> Vector2:
	var min_x: float = minf(EDGE_MARGIN, map_size.x * 0.5)
	var min_z: float = minf(EDGE_MARGIN, map_size.y * 0.5)
	var max_x: float = maxf(map_size.x - EDGE_MARGIN, map_size.x * 0.5)
	var max_z: float = maxf(map_size.y - EDGE_MARGIN, map_size.y * 0.5)
	return Vector2(clampf(pos.x, min_x, max_x), clampf(pos.y, min_z, max_z))
