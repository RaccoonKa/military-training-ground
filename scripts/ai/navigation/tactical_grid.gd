class_name TacticalGrid
extends RefCounted

const DEFAULT_CELL_SIZE: float = 4.0
const WEIGHT_FREE: float = 1.0
const WEIGHT_WIRE: float = 10.0
const WEIGHT_MINE: float = 80.0
const WEIGHT_CROWDING_BONUS: float = 2.5
const OBSTACLE_MARGIN: float = 1.0

const WEIGHT_VEHICLE_WIRE: float = 3.2
const WEIGHT_VEHICLE_MINE: float = 100.0
const WEIGHT_VEHICLE_TRENCH: float = 120.0
const VEHICLE_OBSTACLE_MARGIN: float = 2.1

var _map_size_xz: Vector2 = Vector2(100.0, 100.0)
var _cell_size: float = DEFAULT_CELL_SIZE
var _grid_dims: Vector2i = Vector2i(25, 25)

var _ally_grid: AStarGrid2D = AStarGrid2D.new()
var _enemy_grid: AStarGrid2D = AStarGrid2D.new()
var _ally_built_version: int = -1
var _enemy_built_version: int = -1

var _ally_vehicle_grid: AStarGrid2D = AStarGrid2D.new()
var _enemy_vehicle_grid: AStarGrid2D = AStarGrid2D.new()
var _ally_vehicle_built_version: int = -1
var _enemy_vehicle_built_version: int = -1

var _last_knowledge: AiKnowledge = null


func _init() -> void:
	configure(Vector2(100.0, 100.0), DEFAULT_CELL_SIZE)


func configure(map_size_xz: Vector2, cell_size: float = DEFAULT_CELL_SIZE) -> void:
	if map_size_xz.x > 0.0 and map_size_xz.y > 0.0:
		_map_size_xz = map_size_xz
	else:
		_map_size_xz = Vector2(100.0, 100.0)

	_cell_size = maxf(cell_size, 0.5)
	_grid_dims = Vector2i(
		maxi(1, int(ceil(_map_size_xz.x / _cell_size))),
		maxi(1, int(ceil(_map_size_xz.y / _cell_size)))
	)

	_setup_astar(_ally_grid)
	_setup_astar(_enemy_grid)
	_ally_built_version = -1
	_enemy_built_version = -1

	_setup_astar(_ally_vehicle_grid)
	_setup_astar(_enemy_vehicle_grid)
	_ally_vehicle_built_version = -1
	_enemy_vehicle_built_version = -1


func get_map_size_xz() -> Vector2:
	return _map_size_xz


func get_cell_size() -> float:
	return _cell_size


func get_built_version(faction: TacticalTypes.Faction) -> int:
	if faction == TacticalTypes.Faction.ALLY:
		return _ally_built_version
	return _enemy_built_version


func get_vehicle_built_version(faction: TacticalTypes.Faction) -> int:
	if faction == TacticalTypes.Faction.ALLY:
		return _ally_vehicle_built_version
	return _enemy_vehicle_built_version


func rebuild_vehicle_faction(faction: TacticalTypes.Faction, knowledge: AiKnowledge) -> bool:
	if knowledge == null:
		return false

	_last_knowledge = knowledge

	var target_version: int = knowledge.get_version(faction)
	if get_vehicle_built_version(faction) == target_version:
		return false

	var grid: AStarGrid2D = _get_vehicle_grid(faction)
	grid.fill_weight_scale_region(grid.region, WEIGHT_FREE)

	var wires: Array[Dictionary] = knowledge.get_known_wire_obstacles(faction)
	for wire: Dictionary in wires:
		var pos: Vector2 = wire["position_xz"] as Vector2
		var radius: float = float(wire["radius"])
		_stamp_hazard(grid, pos, radius + VEHICLE_OBSTACLE_MARGIN, WEIGHT_VEHICLE_WIRE)

	var mines: Array[Dictionary] = knowledge.get_known_mine_hazards(faction)
	for mine: Dictionary in mines:
		var pos: Vector2 = mine["position_xz"] as Vector2
		var radius: float = float(mine["radius"])
		_stamp_hazard(grid, pos, radius + VEHICLE_OBSTACLE_MARGIN, WEIGHT_VEHICLE_MINE)

	var trenches: Array[Dictionary] = knowledge.get_known_trenches()
	for trench: Dictionary in trenches:
		var pos: Vector2 = trench["position_xz"] as Vector2
		var half_size: Vector2 = trench["half_size_xz"] as Vector2
		_stamp_rect_hazard(
			grid,
			pos,
			half_size + Vector2(VEHICLE_OBSTACLE_MARGIN, VEHICLE_OBSTACLE_MARGIN),
			WEIGHT_VEHICLE_TRENCH
		)

	if faction == TacticalTypes.Faction.ALLY:
		_ally_vehicle_built_version = target_version
	else:
		_enemy_vehicle_built_version = target_version

	return true


func rebuild_faction(faction: TacticalTypes.Faction, knowledge: AiKnowledge) -> bool:
	if knowledge == null:
		return false

	_last_knowledge = knowledge

	var target_version: int = knowledge.get_version(faction)
	if get_built_version(faction) == target_version:
		return false

	var grid: AStarGrid2D = _get_grid(faction)
	grid.fill_weight_scale_region(grid.region, WEIGHT_FREE)

	var wires: Array[Dictionary] = knowledge.get_known_wire_obstacles(faction)
	for wire: Dictionary in wires:
		var pos: Vector2 = wire["position_xz"] as Vector2
		var radius: float = float(wire["radius"])
		_stamp_hazard(grid, pos, radius + OBSTACLE_MARGIN, WEIGHT_WIRE)

	var mines: Array[Dictionary] = knowledge.get_known_mine_hazards(faction)
	for mine: Dictionary in mines:
		var pos: Vector2 = mine["position_xz"] as Vector2
		var radius: float = float(mine["radius"])
		_stamp_hazard(grid, pos, radius + OBSTACLE_MARGIN, WEIGHT_MINE)

	if faction == TacticalTypes.Faction.ALLY:
		_ally_built_version = target_version
	else:
		_enemy_built_version = target_version

	return true


func world_to_cell(pos_xz: Vector2) -> Vector2i:
	var clamped: Vector2 = pos_xz.clamp(Vector2.ZERO, _map_size_xz)
	var cx: int = clampi(int(floor(clamped.x / _cell_size)), 0, _grid_dims.x - 1)
	var cz: int = clampi(int(floor(clamped.y / _cell_size)), 0, _grid_dims.y - 1)
	return Vector2i(cx, cz)


func cell_to_world(cell: Vector2i) -> Vector2:
	var clamped_x: int = clampi(cell.x, 0, _grid_dims.x - 1)
	var clamped_z: int = clampi(cell.y, 0, _grid_dims.y - 1)
	var wx: float = minf((float(clamped_x) + 0.5) * _cell_size, _map_size_xz.x)
	var wz: float = minf((float(clamped_z) + 0.5) * _cell_size, _map_size_xz.y)
	return Vector2(wx, wz)


func get_cell_weight(faction: TacticalTypes.Faction, pos_xz: Vector2) -> float:
	var grid: AStarGrid2D = _get_grid(faction)
	var cell: Vector2i = world_to_cell(pos_xz)
	return grid.get_point_weight_scale(cell)


func get_vehicle_cell_weight(faction: TacticalTypes.Faction, pos_xz: Vector2) -> float:
	if _last_knowledge != null:
		rebuild_vehicle_faction(faction, _last_knowledge)
	var grid: AStarGrid2D = _get_vehicle_grid(faction)
	var cell: Vector2i = world_to_cell(pos_xz)
	return grid.get_point_weight_scale(cell)


func find_vehicle_path(
	faction: TacticalTypes.Faction,
	from_xz: Vector2,
	to_xz: Vector2,
	smooth: bool = true,
	crowded_points: PackedVector2Array = PackedVector2Array()
) -> PackedVector2Array:
	if _last_knowledge != null:
		rebuild_vehicle_faction(faction, _last_knowledge)

	var clamped_from: Vector2 = from_xz.clamp(Vector2.ZERO, _map_size_xz)
	var clamped_to: Vector2 = to_xz.clamp(Vector2.ZERO, _map_size_xz)
	var start_cell: Vector2i = world_to_cell(clamped_from)
	var end_cell: Vector2i = world_to_cell(clamped_to)

	if start_cell == end_cell:
		return PackedVector2Array([clamped_to])

	var grid: AStarGrid2D = _get_vehicle_grid(faction)
	var restored_cells: Array[Vector2i] = []
	if not crowded_points.is_empty():
		restored_cells = _apply_temporary_crowding(grid, crowded_points, start_cell, end_cell)

	var id_path: Array[Vector2i] = grid.get_id_path(start_cell, end_cell)

	for cell: Vector2i in restored_cells:
		grid.set_point_weight_scale(cell, WEIGHT_FREE)

	if id_path.is_empty():
		return PackedVector2Array([clamped_to])

	var simplified_cells: Array[Vector2i] = _simplify_collinear_cells(id_path)
	var full_path: PackedVector2Array = PackedVector2Array([clamped_from])

	for i: int in range(simplified_cells.size()):
		var cell: Vector2i = simplified_cells[i]
		if i == 0 and cell == start_cell:
			continue
		if i == simplified_cells.size() - 1:
			full_path.append(clamped_to)
		else:
			full_path.append(cell_to_world(cell))

	if full_path.size() < 2:
		full_path.append(clamped_to)

	var processed: PackedVector2Array = full_path
	if smooth and _last_knowledge != null:
		processed = smooth_vehicle_path(faction, full_path, _last_knowledge)

	var result: PackedVector2Array = PackedVector2Array()
	for i: int in range(1, processed.size()):
		result.append(processed[i])

	if result.is_empty():
		result.append(clamped_to)

	return result


func smooth_vehicle_path(
	faction: TacticalTypes.Faction,
	raw_path: PackedVector2Array,
	knowledge: AiKnowledge
) -> PackedVector2Array:
	if raw_path.size() <= 2 or knowledge == null:
		return raw_path.duplicate()

	var circle_hazards: Array[Dictionary] = _collect_vehicle_circle_hazards(faction, knowledge)
	var rect_hazards: Array[Dictionary] = _collect_vehicle_rect_hazards(knowledge)
	var smoothed: PackedVector2Array = PackedVector2Array([raw_path[0]])
	var anchor_idx: int = 0
	var last_idx: int = raw_path.size() - 1

	while anchor_idx < last_idx:
		var chosen_idx: int = anchor_idx + 1
		var candidate_idx: int = last_idx
		while candidate_idx > anchor_idx + 1:
			if _is_segment_clear_for_vehicle(raw_path[anchor_idx], raw_path[candidate_idx], circle_hazards, rect_hazards):
				chosen_idx = candidate_idx
				break
			candidate_idx -= 1

		smoothed.append(raw_path[chosen_idx])
		anchor_idx = chosen_idx

	return smoothed


func is_point_safe_for_vehicle(
	faction: TacticalTypes.Faction,
	pos_xz: Vector2,
	knowledge: AiKnowledge
) -> bool:
	if knowledge == null:
		return true

	for mine: Dictionary in knowledge.get_known_mine_hazards(faction):
		var m_pos: Vector2 = mine["position_xz"] as Vector2
		var safe_r: float = float(mine["radius"]) + VEHICLE_OBSTACLE_MARGIN
		if pos_xz.distance_to(m_pos) < safe_r:
			return false

	for trench: Dictionary in knowledge.get_known_trenches():
		var t_pos: Vector2 = trench["position_xz"] as Vector2
		var half_size: Vector2 = (trench["half_size_xz"] as Vector2) + Vector2(VEHICLE_OBSTACLE_MARGIN, VEHICLE_OBSTACLE_MARGIN)
		if (
			pos_xz.x >= t_pos.x - half_size.x
			and pos_xz.x <= t_pos.x + half_size.x
			and pos_xz.y >= t_pos.y - half_size.y
			and pos_xz.y <= t_pos.y + half_size.y
		):
			return false

	return true


func find_path(
	faction: TacticalTypes.Faction,
	from_xz: Vector2,
	to_xz: Vector2,
	smooth: bool = true,
	crowded_points: PackedVector2Array = PackedVector2Array()
) -> PackedVector2Array:
	var clamped_from: Vector2 = from_xz.clamp(Vector2.ZERO, _map_size_xz)
	var clamped_to: Vector2 = to_xz.clamp(Vector2.ZERO, _map_size_xz)
	var start_cell: Vector2i = world_to_cell(clamped_from)
	var end_cell: Vector2i = world_to_cell(clamped_to)

	if start_cell == end_cell:
		return PackedVector2Array([clamped_to])

	var grid: AStarGrid2D = _get_grid(faction)
	var restored_cells: Array[Vector2i] = []
	if not crowded_points.is_empty():
		restored_cells = _apply_temporary_crowding(grid, crowded_points, start_cell, end_cell)

	var id_path: Array[Vector2i] = grid.get_id_path(start_cell, end_cell)

	for cell: Vector2i in restored_cells:
		grid.set_point_weight_scale(cell, WEIGHT_FREE)

	if id_path.is_empty():
		return PackedVector2Array([clamped_to])

	var simplified_cells: Array[Vector2i] = _simplify_collinear_cells(id_path)
	var full_path: PackedVector2Array = PackedVector2Array([clamped_from])

	for i: int in range(simplified_cells.size()):
		var cell: Vector2i = simplified_cells[i]
		if i == 0 and cell == start_cell:
			continue
		if i == simplified_cells.size() - 1:
			full_path.append(clamped_to)
		else:
			full_path.append(cell_to_world(cell))

	if full_path.size() < 2:
		full_path.append(clamped_to)

	var processed: PackedVector2Array = full_path
	if smooth and _last_knowledge != null:
		processed = smooth_path(faction, full_path, _last_knowledge)

	# Strip origin point (unit is already at from_xz), keeping exact target clamped_to at end
	var result: PackedVector2Array = PackedVector2Array()
	for i: int in range(1, processed.size()):
		result.append(processed[i])

	if result.is_empty():
		result.append(clamped_to)

	return result


func smooth_path(
	faction: TacticalTypes.Faction,
	raw_path: PackedVector2Array,
	knowledge: AiKnowledge
) -> PackedVector2Array:
	if raw_path.size() <= 2 or knowledge == null:
		return raw_path.duplicate()

	var hazards: Array[Dictionary] = _collect_faction_hazards(faction, knowledge)
	var smoothed: PackedVector2Array = PackedVector2Array([raw_path[0]])
	var anchor_idx: int = 0
	var last_idx: int = raw_path.size() - 1

	while anchor_idx < last_idx:
		var chosen_idx: int = anchor_idx + 1
		var candidate_idx: int = last_idx
		while candidate_idx > anchor_idx + 1:
			if _is_segment_clear_of_hazards(raw_path[anchor_idx], raw_path[candidate_idx], hazards):
				chosen_idx = candidate_idx
				break
			candidate_idx -= 1

		smoothed.append(raw_path[chosen_idx])
		anchor_idx = chosen_idx

	return smoothed


func is_point_safe_for_faction(
	faction: TacticalTypes.Faction,
	pos_xz: Vector2,
	knowledge: AiKnowledge
) -> bool:
	if knowledge == null:
		return true
	var hazards: Array[Dictionary] = _collect_faction_hazards(faction, knowledge)
	for hazard: Dictionary in hazards:
		var h_pos: Vector2 = hazard["position_xz"] as Vector2
		var safe_r: float = float(hazard["safe_radius"])
		if pos_xz.distance_to(h_pos) < safe_r:
			return false
	return true


func _collect_faction_hazards(faction: TacticalTypes.Faction, knowledge: AiKnowledge) -> Array[Dictionary]:
	var hazards: Array[Dictionary] = []
	for wire: Dictionary in knowledge.get_known_wire_obstacles(faction):
		hazards.append({
			"position_xz": wire["position_xz"] as Vector2,
			"safe_radius": float(wire["radius"]) + OBSTACLE_MARGIN,
		})
	for mine: Dictionary in knowledge.get_known_mine_hazards(faction):
		hazards.append({
			"position_xz": mine["position_xz"] as Vector2,
			"safe_radius": float(mine["radius"]) + OBSTACLE_MARGIN,
		})
	return hazards


func _is_segment_clear_of_hazards(
	a: Vector2,
	b: Vector2,
	hazards: Array[Dictionary]
) -> bool:
	for hazard: Dictionary in hazards:
		var h_pos: Vector2 = hazard["position_xz"] as Vector2
		var safe_r: float = float(hazard["safe_radius"])
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(h_pos, a, b)
		if h_pos.distance_to(closest) < safe_r:
			return false
	return true


func _apply_temporary_crowding(
	grid: AStarGrid2D,
	crowded_points: PackedVector2Array,
	start_cell: Vector2i,
	end_cell: Vector2i
) -> Array[Vector2i]:
	var modified: Array[Vector2i] = []
	for pt: Vector2 in crowded_points:
		var cell: Vector2i = world_to_cell(pt)
		if cell == start_cell or cell == end_cell:
			continue
		if is_equal_approx(grid.get_point_weight_scale(cell), WEIGHT_FREE):
			grid.set_point_weight_scale(cell, WEIGHT_FREE + WEIGHT_CROWDING_BONUS)
			modified.append(cell)
	return modified


func _setup_astar(grid: AStarGrid2D) -> void:
	grid.region = Rect2i(Vector2i.ZERO, _grid_dims)
	grid.cell_size = Vector2(_cell_size, _cell_size)
	grid.offset = Vector2(_cell_size * 0.5, _cell_size * 0.5)
	# Cardinal steps guarantee free-cell paths never cut diagonally across hazard corners
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	grid.update()
	grid.fill_weight_scale_region(grid.region, WEIGHT_FREE)


func _stamp_hazard(grid: AStarGrid2D, center_xz: Vector2, radius: float, weight: float) -> void:
	var min_cell: Vector2i = world_to_cell(center_xz - Vector2(radius, radius))
	var max_cell: Vector2i = world_to_cell(center_xz + Vector2(radius, radius))
	var half_cell: Vector2 = Vector2(_cell_size * 0.5, _cell_size * 0.5)

	for cz: int in range(min_cell.y, max_cell.y + 1):
		for cx: int in range(min_cell.x, max_cell.x + 1):
			var cell: Vector2i = Vector2i(cx, cz)
			var cell_center: Vector2 = Vector2((float(cx) + 0.5) * _cell_size, (float(cz) + 0.5) * _cell_size)
			var closest_pt: Vector2 = center_xz.clamp(cell_center - half_cell, cell_center + half_cell)
			if center_xz.distance_to(closest_pt) <= radius:
				var current_w: float = grid.get_point_weight_scale(cell)
				if weight > current_w:
					grid.set_point_weight_scale(cell, weight)


func _simplify_collinear_cells(cells: Array[Vector2i]) -> Array[Vector2i]:
	if cells.size() <= 2:
		return cells

	var simplified: Array[Vector2i] = [cells[0]]
	for i: int in range(1, cells.size() - 1):
		var prev_dir: Vector2i = cells[i] - cells[i - 1]
		var next_dir: Vector2i = cells[i + 1] - cells[i]
		if prev_dir != next_dir:
			simplified.append(cells[i])
	simplified.append(cells[cells.size() - 1])
	return simplified


func _collect_vehicle_circle_hazards(faction: TacticalTypes.Faction, knowledge: AiKnowledge) -> Array[Dictionary]:
	var hazards: Array[Dictionary] = []
	for mine: Dictionary in knowledge.get_known_mine_hazards(faction):
		hazards.append({
			"position_xz": mine["position_xz"] as Vector2,
			"safe_radius": float(mine["radius"]) + VEHICLE_OBSTACLE_MARGIN,
		})
	return hazards


func _collect_vehicle_rect_hazards(knowledge: AiKnowledge) -> Array[Dictionary]:
	var rects: Array[Dictionary] = []
	var margin_vec: Vector2 = Vector2(VEHICLE_OBSTACLE_MARGIN, VEHICLE_OBSTACLE_MARGIN)
	for trench: Dictionary in knowledge.get_known_trenches():
		var t_pos: Vector2 = trench["position_xz"] as Vector2
		var half_size: Vector2 = (trench["half_size_xz"] as Vector2) + margin_vec
		rects.append({
			"min": t_pos - half_size,
			"max": t_pos + half_size,
		})
	return rects


func _is_segment_clear_for_vehicle(
	a: Vector2,
	b: Vector2,
	circle_hazards: Array[Dictionary],
	rect_hazards: Array[Dictionary]
) -> bool:
	if not _is_segment_clear_of_hazards(a, b, circle_hazards):
		return false
	for rect: Dictionary in rect_hazards:
		var r_min: Vector2 = rect["min"] as Vector2
		var r_max: Vector2 = rect["max"] as Vector2
		if _segment_intersects_rect(a, b, r_min, r_max):
			return false
	return true


func _segment_intersects_rect(a: Vector2, b: Vector2, rect_min: Vector2, rect_max: Vector2) -> bool:
	var d: Vector2 = b - a
	var t_min: float = 0.0
	var t_max: float = 1.0

	if absf(d.x) < 0.00001:
		if a.x < rect_min.x or a.x > rect_max.x:
			return false
	else:
		var inv_dx: float = 1.0 / d.x
		var tx1: float = (rect_min.x - a.x) * inv_dx
		var tx2: float = (rect_max.x - a.x) * inv_dx
		if tx1 > tx2:
			var tmp_x: float = tx1
			tx1 = tx2
			tx2 = tmp_x
		t_min = maxf(t_min, tx1)
		t_max = minf(t_max, tx2)
		if t_min > t_max:
			return false

	if absf(d.y) < 0.00001:
		if a.y < rect_min.y or a.y > rect_max.y:
			return false
	else:
		var inv_dy: float = 1.0 / d.y
		var ty1: float = (rect_min.y - a.y) * inv_dy
		var ty2: float = (rect_max.y - a.y) * inv_dy
		if ty1 > ty2:
			var tmp_y: float = ty1
			ty1 = ty2
			ty2 = tmp_y
		t_min = maxf(t_min, ty1)
		t_max = minf(t_max, ty2)
		if t_min > t_max:
			return false

	return true


func _stamp_rect_hazard(grid: AStarGrid2D, center_xz: Vector2, half_size_xz: Vector2, weight: float) -> void:
	var rect_min: Vector2 = center_xz - half_size_xz
	var rect_max: Vector2 = center_xz + half_size_xz
	var min_cell: Vector2i = world_to_cell(rect_min)
	var max_cell: Vector2i = world_to_cell(rect_max)
	var half_cell: Vector2 = Vector2(_cell_size * 0.5, _cell_size * 0.5)

	for cz: int in range(min_cell.y, max_cell.y + 1):
		for cx: int in range(min_cell.x, max_cell.x + 1):
			var cell: Vector2i = Vector2i(cx, cz)
			var cell_center: Vector2 = Vector2((float(cx) + 0.5) * _cell_size, (float(cz) + 0.5) * _cell_size)
			var cell_min: Vector2 = cell_center - half_cell
			var cell_max: Vector2 = cell_center + half_cell
			var overlaps: bool = (
				cell_max.x >= rect_min.x
				and cell_min.x <= rect_max.x
				and cell_max.y >= rect_min.y
				and cell_min.y <= rect_max.y
			)
			if overlaps:
				var current_w: float = grid.get_point_weight_scale(cell)
				if weight > current_w:
					grid.set_point_weight_scale(cell, weight)


func _get_grid(faction: TacticalTypes.Faction) -> AStarGrid2D:
	if faction == TacticalTypes.Faction.ALLY:
		return _ally_grid
	return _enemy_grid


func _get_vehicle_grid(faction: TacticalTypes.Faction) -> AStarGrid2D:
	if faction == TacticalTypes.Faction.ALLY:
		return _ally_vehicle_grid
	return _enemy_vehicle_grid
