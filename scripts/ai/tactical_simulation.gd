class_name TacticalSimulation
extends Node

enum AiState {
	IDLE,
	MOVING,
	PATROL,
	ADVANCE,
	WATCHING,
}

const SPEED_SOLDIER: float = 3.2
const SPEED_BTR: float = 7.5
const SPEED_BMP: float = 6.5

const ARRIVAL_THRESHOLD: float = 0.3
const WIRE_SLOW_SOLDIER: float = 0.35
const WIRE_SLOW_VEHICLE: float = 0.85

const DETECT_RADIUS_SOLDIER: float = 56.0
const DETECT_RADIUS_VEHICLE: float = 74.0

const ALLY_PATROL_OFFSET_X: float = 0.75
const ALLY_PATROL_SPEED_FACTOR: float = 0.35
const ALLY_HOME_RETURN_THRESHOLD: float = 2.0
const ALLY_WATCH_RADIUS: float = 68.0
const ENEMY_DEFAULT_TRENCH_X: float = 130.0
const ENEMY_DEFAULT_TRENCH_Z: float = 158.0
const ENEMY_TRENCH_HALF_SPAN_X: float = 40.0

signal running_changed(running: bool)
signal event_logged(message: String)

var is_running: bool = false

var _battle_state: BattleState = null
var _home_positions: Dictionary[int, Vector2] = {}
var _ai_states: Dictionary[int, AiState] = {}
var _patrol_directions: Dictionary[int, float] = {}


func _process(delta: float) -> void:
	if not is_running:
		return
	step_simulation(delta)


func bind_battle_state(state: BattleState) -> void:
	if _battle_state != null:
		_disconnect_battle_state(_battle_state)

	_battle_state = state
	if _battle_state != null:
		_battle_state.scenario_loaded.connect(_on_scenario_loaded)
		_battle_state.entity_added.connect(_on_entity_added)
		_battle_state.entity_removed.connect(_on_entity_removed)
		_register_all_entities()
	else:
		_clear_internal_state()


func start() -> void:
	if is_running:
		return
	is_running = true
	running_changed.emit(is_running)


func pause() -> void:
	if not is_running:
		return
	is_running = false
	running_changed.emit(is_running)


func toggle_running() -> void:
	if is_running:
		pause()
	else:
		start()


func get_ai_state(entity_id: int) -> AiState:
	return _ai_states.get(entity_id, AiState.IDLE)


func get_ai_state_label(entity_id: int) -> String:
	if _battle_state != null:
		var entity: TacticalEntityData = _battle_state.get_entity(entity_id)
		if entity != null and not entity.is_active:
			return "Неактивен"
	return format_ai_state(get_ai_state(entity_id))


static func format_ai_state(state: AiState) -> String:
	match state:
		AiState.IDLE:
			return "Ожидание"
		AiState.MOVING:
			return "Движение"
		AiState.PATROL:
			return "Патруль"
		AiState.ADVANCE:
			return "Наступление"
		AiState.WATCHING:
			return "Наблюдение"
		_:
			return "Ожидание"


func step_simulation(delta: float) -> void:
	if _battle_state == null or delta <= 0.0:
		return

	var entities: Array[TacticalEntityData] = _battle_state.get_all_entities()
	_update_detection(entities)
	_update_units_movement(entities, delta)
	_update_detection(entities)
	_update_mines(entities)


func _update_detection(entities: Array[TacticalEntityData]) -> void:
	var active_allies: Array[TacticalEntityData] = []
	for entity: TacticalEntityData in entities:
		if entity.is_active and entity.faction == TacticalTypes.Faction.ALLY and _is_movable_unit(entity):
			active_allies.append(entity)

	for enemy: TacticalEntityData in entities:
		if not enemy.is_active or enemy.faction != TacticalTypes.Faction.ENEMY or enemy.is_detected:
			continue

		for ally: TacticalEntityData in active_allies:
			var detect_radius: float = _get_detection_radius(ally.entity_type)
			if ally.position_xz.distance_to(enemy.position_xz) <= detect_radius:
				_battle_state.set_entity_detected(enemy.id, true)
				event_logged.emit("Обнаружен противник: %s" % enemy.display_name)
				break


func _update_units_movement(entities: Array[TacticalEntityData], delta: float) -> void:
	var active_wires: Array[TacticalEntityData] = []
	var detected_enemies: Array[TacticalEntityData] = []
	var trench_target: Vector2 = Vector2(ENEMY_DEFAULT_TRENCH_X, ENEMY_DEFAULT_TRENCH_Z)

	for entity: TacticalEntityData in entities:
		if not entity.is_active:
			continue
		if entity.entity_type == TacticalTypes.EntityType.BARBED_WIRE and entity.effect_radius > 0.0:
			active_wires.append(entity)
		elif entity.entity_type == TacticalTypes.EntityType.TRENCH and entity.faction == TacticalTypes.Faction.ALLY:
			trench_target = entity.position_xz
		elif entity.faction == TacticalTypes.Faction.ENEMY and entity.is_detected and _is_movable_unit(entity):
			detected_enemies.append(entity)

	var map_size: Vector2 = _get_map_size_xz()

	for entity: TacticalEntityData in entities:
		if not _is_movable_unit(entity):
			continue
		if not entity.is_active:
			_ai_states[entity.id] = AiState.IDLE
			continue

		if not _home_positions.has(entity.id):
			_register_entity(entity)

		var base_speed: float = _get_base_speed(entity.entity_type)
		var slow_mult: float = _get_wire_speed_multiplier(entity, active_wires)
		var move_step: float = base_speed * slow_mult * delta

		# Priority 1: Explicit manual destination (applies to both MANUAL and AUTONOMOUS)
		if entity.has_destination:
			_ai_states[entity.id] = AiState.MOVING
			var target_xz: Vector2 = entity.destination_xz.clamp(Vector2.ZERO, map_size)
			var arrived: bool = _move_towards(entity, target_xz, move_step, map_size)
			if arrived:
				_battle_state.clear_destination(entity.id)
				_ai_states[entity.id] = AiState.IDLE
				event_logged.emit("Цель достигнута: %s" % entity.display_name)
			continue

		# Priority 2: MANUAL mode without destination stays idle
		if entity.control_mode == TacticalTypes.ControlMode.MANUAL:
			_ai_states[entity.id] = AiState.IDLE
			continue

		# Priority 3: AUTONOMOUS behavior
		if entity.faction == TacticalTypes.Faction.ALLY:
			_step_autonomous_ally(entity, move_step, map_size, detected_enemies)
		else:
			_step_autonomous_enemy(entity, move_step, map_size, trench_target)


func _step_autonomous_ally(
	entity: TacticalEntityData,
	move_step: float,
	map_size: Vector2,
	detected_enemies: Array[TacticalEntityData]
) -> void:
	var home_xz: Vector2 = _home_positions.get(entity.id, entity.position_xz)

	# Return to home position if displaced far from initial post
	if entity.position_xz.distance_to(home_xz) > ALLY_HOME_RETURN_THRESHOLD:
		_ai_states[entity.id] = AiState.PATROL
		_move_towards(entity, home_xz, move_step, map_size)
		return

	# Switch to WATCHING if a detected enemy is within watch range
	if _has_enemy_in_range(entity.position_xz, detected_enemies, ALLY_WATCH_RADIUS):
		_ai_states[entity.id] = AiState.WATCHING
		return

	# Subtle trench patrol along X for soldiers
	if entity.entity_type == TacticalTypes.EntityType.SOLDIER:
		_ai_states[entity.id] = AiState.PATROL
		var dir: float = _patrol_directions.get(entity.id, 1.0)
		var patrol_target: Vector2 = Vector2(
			clampf(home_xz.x + dir * ALLY_PATROL_OFFSET_X, 0.0, map_size.x),
			home_xz.y
		)
		var arrived: bool = _move_towards(entity, patrol_target, move_step * ALLY_PATROL_SPEED_FACTOR, map_size)
		if arrived:
			_patrol_directions[entity.id] = -dir
	else:
		_ai_states[entity.id] = AiState.IDLE


func _step_autonomous_enemy(
	entity: TacticalEntityData,
	move_step: float,
	map_size: Vector2,
	trench_target: Vector2
) -> void:
	var home_xz: Vector2 = _home_positions.get(entity.id, entity.position_xz)
	var min_x: float = maxf(trench_target.x - ENEMY_TRENCH_HALF_SPAN_X, 0.0)
	var max_x: float = minf(trench_target.x + ENEMY_TRENCH_HALF_SPAN_X, map_size.x)
	var target_x: float = clampf(
		lerpf(home_xz.x, trench_target.x, 0.15),
		min_x,
		max_x
	)
	var advance_target: Vector2 = Vector2(target_x, trench_target.y).clamp(Vector2.ZERO, map_size)

	if entity.position_xz.distance_to(advance_target) <= ARRIVAL_THRESHOLD:
		_ai_states[entity.id] = AiState.WATCHING
		return

	_ai_states[entity.id] = AiState.ADVANCE
	_move_towards(entity, advance_target, move_step, map_size)


func _update_mines(entities: Array[TacticalEntityData]) -> void:
	var active_mines: Array[TacticalEntityData] = []
	var active_enemies: Array[TacticalEntityData] = []

	for entity: TacticalEntityData in entities:
		if not entity.is_active:
			continue
		if entity.entity_type == TacticalTypes.EntityType.MINE and entity.effect_radius > 0.0:
			active_mines.append(entity)
		elif entity.faction == TacticalTypes.Faction.ENEMY and _is_movable_unit(entity):
			active_enemies.append(entity)

	for mine: TacticalEntityData in active_mines:
		if not mine.is_active:
			continue
		for enemy: TacticalEntityData in active_enemies:
			if not enemy.is_active:
				continue
			if enemy.position_xz.distance_to(mine.position_xz) <= mine.effect_radius:
				_battle_state.set_entity_active(mine.id, false)
				_battle_state.set_entity_active(enemy.id, false)
				_ai_states[enemy.id] = AiState.IDLE
				event_logged.emit("Мина сработала: %s (%s)" % [mine.display_name, enemy.display_name])
				break


func _move_towards(
	entity: TacticalEntityData,
	target_xz: Vector2,
	max_step: float,
	map_size: Vector2
) -> bool:
	var to_target: Vector2 = target_xz - entity.position_xz
	var distance: float = to_target.length()
	if distance <= ARRIVAL_THRESHOLD or distance <= max_step:
		var final_pos: Vector2 = target_xz.clamp(Vector2.ZERO, map_size)
		if not entity.position_xz.is_equal_approx(final_pos):
			_battle_state.move_entity(entity.id, final_pos)
		return true

	var next_pos: Vector2 = (entity.position_xz + (to_target / distance) * max_step).clamp(Vector2.ZERO, map_size)
	_battle_state.move_entity(entity.id, next_pos)
	return next_pos.distance_to(target_xz) <= ARRIVAL_THRESHOLD


func _get_wire_speed_multiplier(
	entity: TacticalEntityData,
	active_wires: Array[TacticalEntityData]
) -> float:
	for wire: TacticalEntityData in active_wires:
		if entity.position_xz.distance_to(wire.position_xz) <= wire.effect_radius:
			if entity.entity_type == TacticalTypes.EntityType.SOLDIER:
				return WIRE_SLOW_SOLDIER
			return WIRE_SLOW_VEHICLE
	return 1.0


func _has_enemy_in_range(
	origin_xz: Vector2,
	detected_enemies: Array[TacticalEntityData],
	radius: float
) -> bool:
	for enemy: TacticalEntityData in detected_enemies:
		if origin_xz.distance_to(enemy.position_xz) <= radius:
			return true
	return false


func _get_base_speed(entity_type: TacticalTypes.EntityType) -> float:
	match entity_type:
		TacticalTypes.EntityType.SOLDIER:
			return SPEED_SOLDIER
		TacticalTypes.EntityType.VEHICLE_BTR:
			return SPEED_BTR
		TacticalTypes.EntityType.VEHICLE_BMP:
			return SPEED_BMP
		_:
			return 0.0


func _get_detection_radius(entity_type: TacticalTypes.EntityType) -> float:
	match entity_type:
		TacticalTypes.EntityType.VEHICLE_BTR, TacticalTypes.EntityType.VEHICLE_BMP:
			return DETECT_RADIUS_VEHICLE
		_:
			return DETECT_RADIUS_SOLDIER


func _is_movable_unit(entity: TacticalEntityData) -> bool:
	return (
		entity.entity_type == TacticalTypes.EntityType.SOLDIER
		or entity.entity_type == TacticalTypes.EntityType.VEHICLE_BTR
		or entity.entity_type == TacticalTypes.EntityType.VEHICLE_BMP
	)


func _get_map_size_xz() -> Vector2:
	if _battle_state != null and _battle_state.map_size_xz.x > 0.0 and _battle_state.map_size_xz.y > 0.0:
		return _battle_state.map_size_xz
	return Vector2(100.0, 100.0)


func _clear_internal_state() -> void:
	_home_positions.clear()
	_ai_states.clear()
	_patrol_directions.clear()


func _register_all_entities() -> void:
	_clear_internal_state()
	if _battle_state == null:
		return
	for entity: TacticalEntityData in _battle_state.get_all_entities():
		_register_entity(entity)


func _register_entity(entity: TacticalEntityData) -> void:
	if entity == null:
		return
	_home_positions[entity.id] = entity.position_xz
	_ai_states[entity.id] = AiState.IDLE
	_patrol_directions[entity.id] = 1.0 if (entity.id % 2 == 0) else -1.0


func _disconnect_battle_state(state: BattleState) -> void:
	if state.scenario_loaded.is_connected(_on_scenario_loaded):
		state.scenario_loaded.disconnect(_on_scenario_loaded)
	if state.entity_added.is_connected(_on_entity_added):
		state.entity_added.disconnect(_on_entity_added)
	if state.entity_removed.is_connected(_on_entity_removed):
		state.entity_removed.disconnect(_on_entity_removed)


func _on_scenario_loaded() -> void:
	_register_all_entities()


func _on_entity_added(entity: TacticalEntityData) -> void:
	_register_entity(entity)


func _on_entity_removed(entity_id: int) -> void:
	_home_positions.erase(entity_id)
	_ai_states.erase(entity_id)
	_patrol_directions.erase(entity_id)
