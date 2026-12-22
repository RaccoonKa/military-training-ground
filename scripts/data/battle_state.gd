class_name BattleState
extends Node

const NO_SELECTION: int = -1

signal entity_added(entity: TacticalEntityData)
signal entity_updated(entity: TacticalEntityData)
signal entity_removed(entity_id: int)
signal selection_changed(selected_id: int)
signal scenario_loaded()

var scenario_name: String = ""
var map_size_xz: Vector2 = Vector2(100.0, 100.0)
var selected_entity_id: int = NO_SELECTION

var _entities: Dictionary[int, TacticalEntityData] = {}
var _next_entity_id: int = 1


func load_scenario(scenario: ScenarioData) -> void:
	_entities.clear()
	_next_entity_id = 1

	if selected_entity_id != NO_SELECTION:
		selected_entity_id = NO_SELECTION
		selection_changed.emit(selected_entity_id)

	if scenario == null:
		scenario_name = ""
		map_size_xz = Vector2(100.0, 100.0)
		scenario_loaded.emit()
		return

	scenario_name = scenario.scenario_name
	map_size_xz = scenario.map_size_xz

	for source_entity: TacticalEntityData in scenario.entities:
		if source_entity == null:
			continue
		var entity_copy: TacticalEntityData = source_entity.duplicate(true) as TacticalEntityData
		if entity_copy == null:
			continue
		if entity_copy.id < 0 or _entities.has(entity_copy.id):
			entity_copy.id = _allocate_id()
		else:
			_next_entity_id = maxi(_next_entity_id, entity_copy.id + 1)
		entity_copy.ensure_default_combat_stats()
		_entities[entity_copy.id] = entity_copy

	scenario_loaded.emit()


func add_entity(entity: TacticalEntityData) -> int:
	if entity == null:
		return NO_SELECTION

	if entity.id < 0 or _entities.has(entity.id):
		entity.id = _allocate_id()
	else:
		_next_entity_id = maxi(_next_entity_id, entity.id + 1)

	entity.ensure_default_combat_stats()
	_entities[entity.id] = entity
	entity_added.emit(entity)
	return entity.id


func remove_entity(entity_id: int) -> bool:
	if not _entities.has(entity_id):
		return false

	_entities.erase(entity_id)
	if selected_entity_id == entity_id:
		clear_selection()

	entity_removed.emit(entity_id)
	return true


func get_entity(entity_id: int) -> TacticalEntityData:
	return _entities.get(entity_id, null)


func get_all_entities() -> Array[TacticalEntityData]:
	var result: Array[TacticalEntityData] = []
	for entity: TacticalEntityData in _entities.values():
		result.append(entity)
	return result


func get_entities_by_type(entity_type: TacticalTypes.EntityType) -> Array[TacticalEntityData]:
	var result: Array[TacticalEntityData] = []
	for entity: TacticalEntityData in _entities.values():
		if entity.entity_type == entity_type:
			result.append(entity)
	return result


func select_entity(entity_id: int) -> void:
	if entity_id == NO_SELECTION:
		clear_selection()
		return
	if not _entities.has(entity_id):
		return
	if selected_entity_id == entity_id:
		return

	selected_entity_id = entity_id
	selection_changed.emit(selected_entity_id)


func clear_selection() -> void:
	if selected_entity_id == NO_SELECTION:
		return

	selected_entity_id = NO_SELECTION
	selection_changed.emit(selected_entity_id)


func set_control_mode(entity_id: int, mode: TacticalTypes.ControlMode) -> bool:
	var entity: TacticalEntityData = get_entity(entity_id)
	if entity == null:
		return false

	if entity.control_mode != mode:
		entity.control_mode = mode
		entity_updated.emit(entity)
	return true


func set_destination(entity_id: int, target_xz: Vector2) -> bool:
	var entity: TacticalEntityData = get_entity(entity_id)
	if entity == null:
		return false

	entity.set_destination(target_xz)
	entity_updated.emit(entity)
	return true


func clear_destination(entity_id: int) -> bool:
	var entity: TacticalEntityData = get_entity(entity_id)
	if entity == null:
		return false

	if entity.has_destination:
		entity.clear_destination()
		entity_updated.emit(entity)
	return true


func move_entity(entity_id: int, new_position_xz: Vector2) -> bool:
	var entity: TacticalEntityData = get_entity(entity_id)
	if entity == null:
		return false

	entity.position_xz = new_position_xz
	entity_updated.emit(entity)
	return true


func set_entity_detected(entity_id: int, detected: bool) -> bool:
	var entity: TacticalEntityData = get_entity(entity_id)
	if entity == null:
		return false

	if entity.is_detected != detected:
		entity.is_detected = detected
		entity_updated.emit(entity)
	return true


func set_entity_active(entity_id: int, active: bool) -> bool:
	var entity: TacticalEntityData = get_entity(entity_id)
	if entity == null:
		return false

	if entity.is_active != active:
		entity.is_active = active
		if not active and entity.has_destination:
			entity.clear_destination()
		entity_updated.emit(entity)
	return true


func apply_damage(entity_id: int, amount: float) -> bool:
	var entity: TacticalEntityData = get_entity(entity_id)
	if entity == null or not entity.is_active or amount <= 0.0:
		return false
	if not _is_damageable_unit(entity.entity_type):
		return false

	entity.ensure_default_combat_stats()
	if entity.max_hp <= 0.0:
		return false

	entity.hp = clampf(entity.hp - amount, 0.0, entity.max_hp)
	if entity.hp <= 0.0:
		set_entity_active(entity_id, false)
	else:
		entity_updated.emit(entity)
	return true


func set_entity_ammo(entity_id: int, new_ammo: int) -> bool:
	var entity: TacticalEntityData = get_entity(entity_id)
	if entity == null:
		return false

	var target_ammo: int = new_ammo
	if entity.max_ammo >= 0:
		target_ammo = clampi(new_ammo, 0, entity.max_ammo)
	elif new_ammo < -1:
		target_ammo = -1

	if entity.ammo != target_ammo:
		entity.ammo = target_ammo
		entity_updated.emit(entity)
	return true


func _is_damageable_unit(entity_type: TacticalTypes.EntityType) -> bool:
	return (
		entity_type == TacticalTypes.EntityType.SOLDIER
		or entity_type == TacticalTypes.EntityType.VEHICLE_BTR
		or entity_type == TacticalTypes.EntityType.VEHICLE_BMP
		or entity_type == TacticalTypes.EntityType.VEHICLE_TANK
	)


func _allocate_id() -> int:
	while _entities.has(_next_entity_id):
		_next_entity_id += 1
	var allocated_id: int = _next_entity_id
	_next_entity_id += 1
	return allocated_id
