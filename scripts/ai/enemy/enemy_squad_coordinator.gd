class_name EnemySquadCoordinator
extends RefCounted

enum FlankLane {
	LEFT,
	CENTER,
	RIGHT,
}

const WIRE_LANE_PENALTY: float = 12.0
const MINE_LANE_PENALTY: float = 45.0
const FLANK_HYSTERESIS: float = 8.0
const DETONATION_SWITCH_THRESHOLD: float = 2.0
const MIN_SLOT_SPACING: float = 5.0
const SEPARATION_RADIUS: float = 2.6
const MAX_SEPARATION_RATIO: float = 0.45
const EDGE_MARGIN: float = 4.0
const DEFAULT_TRENCH_Z_RATIO: float = 0.62

var _active_flank: FlankLane = FlankLane.CENTER
var _has_selected_flank: bool = false
var _assigned_slots: Dictionary[int, Vector2] = {}
var _home_x: Dictionary[int, float] = {}
var _last_evaluated_version: int = -1
var _last_squad_signature: PackedInt32Array = PackedInt32Array()


func get_active_flank() -> FlankLane:
	return _active_flank


static func format_flank_lane(lane: FlankLane) -> String:
	match lane:
		FlankLane.LEFT:
			return "Левый"
		FlankLane.RIGHT:
			return "Правый"
		_:
			return "Центр"


static func format_flank_accusative(lane: FlankLane) -> String:
	match lane:
		FlankLane.LEFT:
			return "левый фланг"
		FlankLane.RIGHT:
			return "правый фланг"
		_:
			return "центр"


func set_home_x(entity_id: int, home_x: float) -> void:
	_home_x[entity_id] = home_x


func has_assigned_slot(entity_id: int) -> bool:
	return _assigned_slots.has(entity_id)


func get_assigned_slot(entity_id: int) -> Vector2:
	return _assigned_slots.get(entity_id, Vector2.ZERO)


func clear_entity(entity_id: int) -> void:
	_assigned_slots.erase(entity_id)
	_home_x.erase(entity_id)
	_last_squad_signature.clear()


func clear_all() -> void:
	_active_flank = FlankLane.CENTER
	_has_selected_flank = false
	_assigned_slots.clear()
	_home_x.clear()
	_last_evaluated_version = -1
	_last_squad_signature.clear()


func evaluate_lanes(
	map_size_xz: Vector2,
	knowledge: AiKnowledge,
	trench_z: float = -1.0,
	squad_avg_x: float = -1.0
) -> Dictionary:
	var scores: Dictionary = {
		FlankLane.LEFT: 0.0,
		FlankLane.CENTER: 0.0,
		FlankLane.RIGHT: 0.0,
	}

	if map_size_xz.x <= 0.0 or knowledge == null:
		return scores

	var effective_trench_z: float = trench_z if trench_z >= 0.0 else (map_size_xz.y * DEFAULT_TRENCH_Z_RATIO)
	var max_approach_z: float = effective_trench_z + 10.0

	var wires: Array[Dictionary] = knowledge.get_known_wire_obstacles(TacticalTypes.Faction.ENEMY)
	for wire: Dictionary in wires:
		var pos: Vector2 = wire["position_xz"] as Vector2
		if pos.y > max_approach_z:
			continue
		var radius: float = float(wire["radius"]) + TacticalGrid.OBSTACLE_MARGIN
		_add_hazard_penalty_to_lanes(scores, map_size_xz.x, pos.x, radius, WIRE_LANE_PENALTY)

	var mines: Array[Dictionary] = knowledge.get_known_mine_hazards(TacticalTypes.Faction.ENEMY)
	for mine: Dictionary in mines:
		var pos: Vector2 = mine["position_xz"] as Vector2
		if pos.y > max_approach_z:
			continue
		var radius: float = float(mine["radius"]) + TacticalGrid.OBSTACLE_MARGIN
		_add_hazard_penalty_to_lanes(scores, map_size_xz.x, pos.x, radius, MINE_LANE_PENALTY)

	# Small deterministic proximity tie-breaker (far smaller than obstacle penalties & hysteresis)
	var ref_x: float = squad_avg_x if squad_avg_x >= 0.0 else (map_size_xz.x * 0.5)
	for lane: FlankLane in [FlankLane.LEFT, FlankLane.CENTER, FlankLane.RIGHT]:
		var lane_center_x: float = _get_lane_center_x(lane, map_size_xz.x)
		var norm_dist: float = absf(ref_x - lane_center_x) / maxf(map_size_xz.x, 1.0)
		scores[lane] = float(scores[lane]) + norm_dist * 1.5

	return scores


func update_plan(
	entities: Array[TacticalEntityData],
	tactical_grid: TacticalGrid,
	knowledge: AiKnowledge,
	trench_z: float
) -> bool:
	if tactical_grid == null or knowledge == null:
		return false

	var squad: Array[TacticalEntityData] = _collect_autonomous_enemies(entities)
	var signature: PackedInt32Array = _build_signature(squad)
	var knowledge_version: int = knowledge.get_version(TacticalTypes.Faction.ENEMY)

	if knowledge_version == _last_evaluated_version and signature == _last_squad_signature and _has_selected_flank:
		return false

	_last_evaluated_version = knowledge_version
	_last_squad_signature = signature

	if squad.is_empty():
		_assigned_slots.clear()
		return false

	var map_size: Vector2 = tactical_grid.get_map_size_xz()
	var avg_x: float = 0.0
	for enemy: TacticalEntityData in squad:
		if not _home_x.has(enemy.id):
			_home_x[enemy.id] = enemy.position_xz.x
		avg_x += enemy.position_xz.x
	avg_x /= float(squad.size())

	var scores: Dictionary = evaluate_lanes(map_size, knowledge, trench_z, avg_x)
	var flank_changed: bool = _select_flank_from_scores(scores, false)
	_assign_slots(squad, map_size, trench_z)
	return flank_changed


func notify_detonation(
	pos_xz: Vector2,
	tactical_grid: TacticalGrid,
	knowledge: AiKnowledge,
	entities: Array[TacticalEntityData] = [],
	trench_z: float = -1.0
) -> bool:
	if tactical_grid == null or knowledge == null:
		return false

	var map_size: Vector2 = tactical_grid.get_map_size_xz()
	var effective_trench_z: float = trench_z if trench_z >= 0.0 else (map_size.y * DEFAULT_TRENCH_Z_RATIO)
	var det_lane: FlankLane = _lane_for_x(pos_xz.x, map_size.x)
	var hit_active_lane: bool = _has_selected_flank and (det_lane == _active_flank)

	var squad: Array[TacticalEntityData] = _collect_autonomous_enemies(entities)
	var avg_x: float = -1.0
	if not squad.is_empty():
		avg_x = 0.0
		for enemy: TacticalEntityData in squad:
			avg_x += enemy.position_xz.x
		avg_x /= float(squad.size())

	var scores: Dictionary = evaluate_lanes(map_size, knowledge, effective_trench_z, avg_x)
	var flank_changed: bool = _select_flank_from_scores(scores, true)

	_last_evaluated_version = -1
	_last_squad_signature.clear()

	if not squad.is_empty():
		_assign_slots(squad, map_size, effective_trench_z)
		_last_evaluated_version = knowledge.get_version(TacticalTypes.Faction.ENEMY)
		_last_squad_signature = _build_signature(squad)

	return flank_changed or hit_active_lane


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
		if other.faction != entity.faction:
			continue
		if not _is_movable_unit(other):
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


func _select_flank_from_scores(scores: Dictionary, after_detonation: bool) -> bool:
	var best_lane: FlankLane = FlankLane.CENTER
	var best_score: float = float(scores.get(FlankLane.CENTER, 0.0))

	for candidate: FlankLane in [FlankLane.LEFT, FlankLane.RIGHT]:
		var candidate_score: float = float(scores.get(candidate, 0.0))
		if candidate_score < best_score - 0.001:
			best_score = candidate_score
			best_lane = candidate

	if not _has_selected_flank:
		_active_flank = best_lane
		_has_selected_flank = true
		return false

	if best_lane == _active_flank:
		return false

	var current_score: float = float(scores.get(_active_flank, 0.0))
	var threshold: float = DETONATION_SWITCH_THRESHOLD if after_detonation else FLANK_HYSTERESIS
	if current_score - best_score >= threshold:
		_active_flank = best_lane
		return true

	return false


func _assign_slots(
	squad: Array[TacticalEntityData],
	map_size: Vector2,
	trench_z: float
) -> void:
	_assigned_slots.clear()
	if squad.is_empty():
		return

	var target_z: float = clampf(
		trench_z if trench_z >= 0.0 else (map_size.y * DEFAULT_TRENCH_Z_RATIO),
		0.0,
		map_size.y
	)
	var min_map_x: float = minf(EDGE_MARGIN, map_size.x * 0.5)
	var max_map_x: float = maxf(map_size.x - EDGE_MARGIN, map_size.x * 0.5)
	var lane_bounds: Vector2 = _get_lane_bounds_x(_active_flank, map_size.x)

	# Preserve clean single-enemy lane if their home X is already inside the chosen flank
	if squad.size() == 1:
		var sole: TacticalEntityData = squad[0]
		var hx: float = clampf(_home_x.get(sole.id, sole.position_xz.x), min_map_x, max_map_x)
		var slot_x: float = hx
		if hx < lane_bounds.x or hx > lane_bounds.y:
			slot_x = clampf(_get_lane_center_x(_active_flank, map_size.x), min_map_x, max_map_x)
		_assigned_slots[sole.id] = Vector2(slot_x, target_z)
		return

	# Sort left-to-right to minimize crossing paths between squadmates
	var sorted_squad: Array[TacticalEntityData] = squad.duplicate()
	sorted_squad.sort_custom(func(a: TacticalEntityData, b: TacticalEntityData) -> bool:
		if is_equal_approx(a.position_xz.x, b.position_xz.x):
			return a.id < b.id
		return a.position_xz.x < b.position_xz.x
	)

	var count: int = sorted_squad.size()
	var required_span: float = float(count - 1) * MIN_SLOT_SPACING
	var lane_center: float = _get_lane_center_x(_active_flank, map_size.x)
	var lane_usable_span: float = maxf((lane_bounds.y - lane_bounds.x) - EDGE_MARGIN, required_span)
	var actual_span: float = minf(maxf(required_span, lane_usable_span * 0.72), max_map_x - min_map_x)

	var start_x: float = clampf(lane_center - actual_span * 0.5, min_map_x, max_map_x - actual_span)
	var step_x: float = actual_span / float(count - 1)

	for i: int in range(count):
		var enemy: TacticalEntityData = sorted_squad[i]
		var slot_x: float = clampf(start_x + float(i) * step_x, min_map_x, max_map_x)
		_assigned_slots[enemy.id] = Vector2(slot_x, target_z)


func _collect_autonomous_enemies(entities: Array[TacticalEntityData]) -> Array[TacticalEntityData]:
	var result: Array[TacticalEntityData] = []
	for entity: TacticalEntityData in entities:
		if entity == null or not entity.is_active:
			continue
		if entity.faction != TacticalTypes.Faction.ENEMY:
			continue
		if not _is_movable_unit(entity):
			continue
		if entity.control_mode != TacticalTypes.ControlMode.AUTONOMOUS:
			continue
		if entity.has_destination:
			continue
		result.append(entity)
	return result


func _build_signature(squad: Array[TacticalEntityData]) -> PackedInt32Array:
	var ids: PackedInt32Array = PackedInt32Array()
	for enemy: TacticalEntityData in squad:
		ids.append(enemy.id)
	ids.sort()
	return ids


func _add_hazard_penalty_to_lanes(
	scores: Dictionary,
	map_width: float,
	hazard_x: float,
	hazard_radius: float,
	penalty: float
) -> void:
	var h_min: float = hazard_x - hazard_radius
	var h_max: float = hazard_x + hazard_radius
	for lane: FlankLane in [FlankLane.LEFT, FlankLane.CENTER, FlankLane.RIGHT]:
		var bounds: Vector2 = _get_lane_bounds_x(lane, map_width)
		if h_max >= bounds.x and h_min <= bounds.y:
			scores[lane] = float(scores[lane]) + penalty


func _get_lane_bounds_x(lane: FlankLane, map_width: float) -> Vector2:
	var third: float = map_width / 3.0
	match lane:
		FlankLane.LEFT:
			return Vector2(0.0, third)
		FlankLane.RIGHT:
			return Vector2(third * 2.0, map_width)
		_:
			return Vector2(third, third * 2.0)


func _get_lane_center_x(lane: FlankLane, map_width: float) -> float:
	match lane:
		FlankLane.LEFT:
			return map_width * 0.18
		FlankLane.RIGHT:
			return map_width * 0.82
		_:
			return map_width * 0.50


func _lane_for_x(x: float, map_width: float) -> FlankLane:
	var third: float = map_width / 3.0
	if x < third:
		return FlankLane.LEFT
	if x > third * 2.0:
		return FlankLane.RIGHT
	return FlankLane.CENTER


func _is_movable_unit(entity: TacticalEntityData) -> bool:
	return (
		entity.entity_type == TacticalTypes.EntityType.SOLDIER
		or entity.entity_type == TacticalTypes.EntityType.VEHICLE_BTR
		or entity.entity_type == TacticalTypes.EntityType.VEHICLE_BMP
	)
