class_name TacticalGrid
extends RefCounted

const DEFAULT_CELL_SIZE: float = 4.0
const WEIGHT_FREE: float = 1.0
const WEIGHT_WIRE: float = 10.0
const WEIGHT_MINE: float = 80.0
const OBSTACLE_MARGIN: float = 1.0

var _map_size_xz: Vector2 = Vector2(100.0, 100.0)
var _cell_size: float = DEFAULT_CELL_SIZE
var _grid_dims: Vector2i = Vector2i(25, 25)

var _ally_grid: AStarGrid2D = AStarGrid2D.new()
var _enemy_grid: AStarGrid2D = AStarGrid2D.new()
var _ally_built_version: int = -1
var _enemy_built_version: int = -1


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


func get_map_size_xz() -> Vector2:
	return _map_size_xz


func get_cell_size() -> float:
	return _cell_size


func get_built_version(faction: TacticalTypes.Faction) -> int:
	if faction == TacticalTypes.Faction.ALLY:
		return _ally_built_version
	return _enemy_built_version


func rebuild_faction(faction: TacticalTypes.Faction, knowledge: AiKnowledge) -> bool:
	if knowledge == null:
		return false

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


func find_path(faction: TacticalTypes.Faction, from_xz: Vector2, to_xz: Vector2) -> PackedVector2Array:
	var clamped_to: Vector2 = to_xz.clamp(Vector2.ZERO, _map_size_xz)
	var start_cell: Vector2i = world_to_cell(from_xz)
	var end_cell: Vector2i = world_to_cell(clamped_to)

	if start_cell == end_cell:
		return PackedVector2Array([clamped_to])

	var grid: AStarGrid2D = _get_grid(faction)
	var id_path: Array[Vector2i] = grid.get_id_path(start_cell, end_cell)
	if id_path.is_empty():
		return PackedVector2Array([clamped_to])

	var simplified_cells: Array[Vector2i] = _simplify_collinear_cells(id_path)
	var result: PackedVector2Array = PackedVector2Array()

	for i: int in range(simplified_cells.size()):
		var cell: Vector2i = simplified_cells[i]
		# Skip start cell when unit is already inside it
		if i == 0 and cell == start_cell:
			continue
		# Replace final cell center with the exact target world coordinate
		if i == simplified_cells.size() - 1:
			result.append(clamped_to)
		else:
			result.append(cell_to_world(cell))

	if result.is_empty():
		result.append(clamped_to)

	return result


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


func _get_grid(faction: TacticalTypes.Faction) -> AStarGrid2D:
	if faction == TacticalTypes.Faction.ALLY:
		return _ally_grid
	return _enemy_grid
