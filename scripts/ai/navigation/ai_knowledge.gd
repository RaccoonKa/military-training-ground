class_name AiKnowledge
extends RefCounted

const DETONATION_SAFE_MARGIN: float = 1.5
const DEFAULT_TRENCH_HALF_SIZE_XZ: Vector2 = Vector2(18.0, 3.0)
const LARGE_MAP_TRENCH_HALF_SIZE_XZ: Vector2 = Vector2(53.0, 8.0)
const LARGE_MAP_THRESHOLD_X: float = 160.0

var enemy_learn_exploded_mines: bool = true
var enemy_sees_all_mines: bool = false

var _wires: Dictionary[int, Dictionary] = {}
var _mines: Dictionary[int, Dictionary] = {}
var _trenches: Dictionary[int, Dictionary] = {}
var _detonated_hazards: Array[Dictionary] = []
var _trench_half_size_xz: Vector2 = DEFAULT_TRENCH_HALF_SIZE_XZ

var _ally_version: int = 1
var _enemy_version: int = 1


func get_version(faction: TacticalTypes.Faction) -> int:
	if faction == TacticalTypes.Faction.ALLY:
		return _ally_version
	return _enemy_version


func set_enemy_learn_exploded_mines(enabled: bool) -> void:
	if enemy_learn_exploded_mines == enabled:
		return
	enemy_learn_exploded_mines = enabled
	if not _detonated_hazards.is_empty():
		_enemy_version += 1


func set_enemy_sees_all_mines(enabled: bool) -> void:
	if enemy_sees_all_mines == enabled:
		return
	enemy_sees_all_mines = enabled
	if not _mines.is_empty():
		_enemy_version += 1


func rebuild_from_state(battle_state: BattleState) -> void:
	_wires.clear()
	_mines.clear()
	_trenches.clear()
	_detonated_hazards.clear()
	_trench_half_size_xz = DEFAULT_TRENCH_HALF_SIZE_XZ

	if battle_state != null:
		_trench_half_size_xz = get_trench_half_size_for_map(battle_state.map_size_xz)
		for entity: TacticalEntityData in battle_state.get_all_entities():
			_store_entity_silent(entity)

	_ally_version += 1
	_enemy_version += 1


static func get_trench_half_size_for_map(map_size_xz: Vector2) -> Vector2:
	if map_size_xz.x >= LARGE_MAP_THRESHOLD_X:
		return LARGE_MAP_TRENCH_HALF_SIZE_XZ
	return DEFAULT_TRENCH_HALF_SIZE_XZ


func sync_entity(entity: TacticalEntityData) -> void:
	if entity == null:
		return

	if entity.entity_type == TacticalTypes.EntityType.BARBED_WIRE:
		var changed: bool = _sync_obstacle_dict(_wires, entity)
		if changed:
			_ally_version += 1
			_enemy_version += 1
	elif entity.entity_type == TacticalTypes.EntityType.MINE:
		var changed: bool = _sync_obstacle_dict(_mines, entity)
		if changed:
			_ally_version += 1
			if enemy_sees_all_mines:
				_enemy_version += 1
	elif entity.entity_type == TacticalTypes.EntityType.TRENCH:
		var changed: bool = _sync_trench_dict(entity)
		if changed:
			_ally_version += 1
			_enemy_version += 1


func remove_entity(entity_id: int) -> void:
	if _wires.has(entity_id):
		_wires.erase(entity_id)
		_ally_version += 1
		_enemy_version += 1
	if _mines.has(entity_id):
		_mines.erase(entity_id)
		_ally_version += 1
		if enemy_sees_all_mines:
			_enemy_version += 1
	if _trenches.has(entity_id):
		_trenches.erase(entity_id)
		_ally_version += 1
		_enemy_version += 1


func record_detonation(pos_xz: Vector2, radius: float) -> void:
	var safe_radius: float = maxf(radius, 0.0) + DETONATION_SAFE_MARGIN
	_detonated_hazards.append({
		"position_xz": pos_xz,
		"radius": safe_radius,
	})
	if enemy_learn_exploded_mines:
		_enemy_version += 1


func get_known_wire_obstacles(_faction: TacticalTypes.Faction) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in _wires.values():
		result.append(entry)
	return result


func get_known_mine_hazards(faction: TacticalTypes.Faction) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if faction == TacticalTypes.Faction.ALLY:
		for entry: Dictionary in _mines.values():
			result.append(entry)
		return result

	if enemy_sees_all_mines:
		for entry: Dictionary in _mines.values():
			result.append(entry)

	if enemy_learn_exploded_mines:
		for hazard: Dictionary in _detonated_hazards:
			result.append(hazard)

	return result


func get_known_trenches() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in _trenches.values():
		result.append(entry)
	return result


func _store_entity_silent(entity: TacticalEntityData) -> void:
	if entity == null or not entity.is_active:
		return
	if entity.entity_type == TacticalTypes.EntityType.TRENCH:
		_trenches[entity.id] = _make_trench_entry(entity.position_xz, _trench_half_size_xz)
		return
	if entity.effect_radius <= 0.0:
		return
	if entity.entity_type == TacticalTypes.EntityType.BARBED_WIRE:
		_wires[entity.id] = _make_hazard_entry(entity.position_xz, entity.effect_radius)
	elif entity.entity_type == TacticalTypes.EntityType.MINE:
		_mines[entity.id] = _make_hazard_entry(entity.position_xz, entity.effect_radius)


func _sync_trench_dict(entity: TacticalEntityData) -> bool:
	if not entity.is_active:
		if _trenches.has(entity.id):
			_trenches.erase(entity.id)
			return true
		return false

	if _trenches.has(entity.id):
		var existing: Dictionary = _trenches[entity.id]
		var prev_pos: Vector2 = existing["position_xz"] as Vector2
		if prev_pos.is_equal_approx(entity.position_xz):
			return false

	_trenches[entity.id] = _make_trench_entry(entity.position_xz, _trench_half_size_xz)
	return true


func _make_trench_entry(pos_xz: Vector2, half_size_xz: Vector2) -> Dictionary:
	return {
		"position_xz": pos_xz,
		"half_size_xz": half_size_xz,
	}


func _sync_obstacle_dict(target_dict: Dictionary[int, Dictionary], entity: TacticalEntityData) -> bool:
	var should_exist: bool = entity.is_active and entity.effect_radius > 0.0
	if not should_exist:
		if target_dict.has(entity.id):
			target_dict.erase(entity.id)
			return true
		return false

	if target_dict.has(entity.id):
		var existing: Dictionary = target_dict[entity.id]
		var prev_pos: Vector2 = existing["position_xz"] as Vector2
		var prev_radius: float = float(existing["radius"])
		if prev_pos.is_equal_approx(entity.position_xz) and is_equal_approx(prev_radius, entity.effect_radius):
			return false

	target_dict[entity.id] = _make_hazard_entry(entity.position_xz, entity.effect_radius)
	return true


func _make_hazard_entry(pos_xz: Vector2, radius: float) -> Dictionary:
	return {
		"position_xz": pos_xz,
		"radius": radius,
	}
