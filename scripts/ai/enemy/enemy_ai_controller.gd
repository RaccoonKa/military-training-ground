class_name EnemyAiController
extends RefCounted

const WAYPOINT_REACH_THRESHOLD: float = 0.45
const GOAL_CHANGE_THRESHOLD: float = 0.5
const DEFAULT_TRENCH_Z_RATIO: float = 0.62
const EDGE_X_MARGIN: float = 2.0

var _coordinator: EnemySquadCoordinator = EnemySquadCoordinator.new()
var _paths: Dictionary[int, PackedVector2Array] = {}
var _goals: Dictionary[int, Vector2] = {}
var _path_versions: Dictionary[int, int] = {}
var _home_x: Dictionary[int, float] = {}


func get_coordinator() -> EnemySquadCoordinator:
	return _coordinator


func set_home_x(entity_id: int, home_x: float) -> void:
	_home_x[entity_id] = home_x
	_coordinator.set_home_x(entity_id, home_x)


func update_squad_coordination(
	entities: Array[TacticalEntityData],
	tactical_grid: TacticalGrid,
	knowledge: AiKnowledge,
	trench_target_z: float
) -> bool:
	var flank_changed: bool = _coordinator.update_plan(entities, tactical_grid, knowledge, trench_target_z)
	if flank_changed:
		invalidate_paths()
	return flank_changed


func notify_detonation(
	pos_xz: Vector2,
	tactical_grid: TacticalGrid,
	knowledge: AiKnowledge,
	entities: Array[TacticalEntityData] = [],
	trench_target_z: float = -1.0
) -> bool:
	invalidate_paths()
	return _coordinator.notify_detonation(pos_xz, tactical_grid, knowledge, entities, trench_target_z)


func compute_separation_offset(
	entity: TacticalEntityData,
	all_entities: Array[TacticalEntityData]
) -> Vector2:
	return _coordinator.compute_separation_offset(entity, all_entities)


func get_active_flank() -> EnemySquadCoordinator.FlankLane:
	return _coordinator.get_active_flank()


func get_assigned_slot(entity_id: int) -> Vector2:
	return _coordinator.get_assigned_slot(entity_id)


func get_next_waypoint(
	entity: TacticalEntityData,
	tactical_grid: TacticalGrid,
	trench_target_z: float
) -> Vector2:
	if entity == null or tactical_grid == null:
		return Vector2.ZERO

	var map_size: Vector2 = tactical_grid.get_map_size_xz()
	var goal_xz: Vector2 = _resolve_goal(entity, map_size, trench_target_z)
	var grid_version: int = tactical_grid.get_built_version(TacticalTypes.Faction.ENEMY)

	var needs_rebuild: bool = false
	if not _paths.has(entity.id) or _paths[entity.id].is_empty():
		needs_rebuild = true
	elif _path_versions.get(entity.id, -1) != grid_version:
		needs_rebuild = true
	elif not _goals.has(entity.id) or _goals[entity.id].distance_to(goal_xz) > GOAL_CHANGE_THRESHOLD:
		needs_rebuild = true

	if needs_rebuild:
		var crowded: PackedVector2Array = _collect_crowded_waypoints(entity.id)
		var new_path: PackedVector2Array = tactical_grid.find_path(
			TacticalTypes.Faction.ENEMY,
			entity.position_xz,
			goal_xz,
			true,
			crowded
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


func get_entity_path(entity_id: int) -> PackedVector2Array:
	if not _paths.has(entity_id):
		return PackedVector2Array()
	return _paths[entity_id].duplicate()


func get_entity_goal(entity_id: int) -> Vector2:
	return _goals.get(entity_id, Vector2.ZERO)


func clear_entity(entity_id: int) -> void:
	_paths.erase(entity_id)
	_goals.erase(entity_id)
	_path_versions.erase(entity_id)
	_home_x.erase(entity_id)
	_coordinator.clear_entity(entity_id)


func clear_all() -> void:
	_paths.clear()
	_goals.clear()
	_path_versions.clear()
	_home_x.clear()
	_coordinator.clear_all()


func invalidate_paths() -> void:
	_paths.clear()
	_path_versions.clear()


func _collect_crowded_waypoints(exclude_entity_id: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for other_id: int in _paths.keys():
		if other_id == exclude_entity_id:
			continue
		var other_path: PackedVector2Array = _paths[other_id]
		for i: int in range(other_path.size() - 1):
			pts.append(other_path[i])
	return pts


func _resolve_goal(
	entity: TacticalEntityData,
	map_size: Vector2,
	trench_target_z: float
) -> Vector2:
	if entity.has_destination:
		return entity.destination_xz.clamp(Vector2.ZERO, map_size)

	if _coordinator.has_assigned_slot(entity.id):
		return _coordinator.get_assigned_slot(entity.id).clamp(Vector2.ZERO, map_size)

	if not _home_x.has(entity.id):
		_home_x[entity.id] = entity.position_xz.x

	var min_x: float = minf(EDGE_X_MARGIN, map_size.x * 0.5)
	var max_x: float = maxf(map_size.x - EDGE_X_MARGIN, map_size.x * 0.5)
	var target_x: float = clampf(_home_x[entity.id], min_x, max_x)
	var target_z: float = trench_target_z if trench_target_z >= 0.0 else (map_size.y * DEFAULT_TRENCH_Z_RATIO)
	return Vector2(target_x, clampf(target_z, 0.0, map_size.y))
