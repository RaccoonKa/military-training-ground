class_name TacticalSimulation
extends Node

enum AiState {
	IDLE,
	MOVING,
	PATROL,
	ADVANCE,
	WATCHING,
	ENGAGING,
}

enum SimulationMode {
	AI_VS_AI,
	PLAYER_VS_AI,
}

const SPEED_SOLDIER: float = 3.2
const SPEED_BTR: float = 7.5
const SPEED_BMP: float = 6.5

const ARRIVAL_THRESHOLD: float = 0.3
const WIRE_SLOW_SOLDIER: float = 0.35
const WIRE_SLOW_VEHICLE: float = 0.85

const DETECT_RADIUS_SOLDIER: float = 36.0
const DETECT_RADIUS_VEHICLE: float = 46.0

const ALLY_HOME_RETURN_THRESHOLD: float = 2.0
const ALLY_WATCH_RADIUS: float = 68.0

signal running_changed(running: bool)
signal event_logged(message: String)
signal simulation_mode_changed(mode: SimulationMode)
signal shot_fired(attacker_id: int, target_id: int, from_xz: Vector2, to_xz: Vector2, weapon_kind: int, hit: bool, damage: float)
signal entity_damaged(entity_id: int, hp: float, max_hp: float)

var is_running: bool = false
var simulation_mode: SimulationMode = SimulationMode.PLAYER_VS_AI

var _battle_state: BattleState = null
var _home_positions: Dictionary[int, Vector2] = {}
var _ai_states: Dictionary[int, AiState] = {}

var _knowledge: AiKnowledge = AiKnowledge.new()
var _tactical_grid: TacticalGrid = TacticalGrid.new()
var _enemy_controller: EnemyAiController = EnemyAiController.new()
var _ally_controller: AllyAiController = AllyAiController.new()
var _vehicle_controller: VehicleAiController = VehicleAiController.new()
var _combat_controller: CombatController = CombatController.new()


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
		_battle_state.entity_updated.connect(_on_entity_updated)
		_battle_state.entity_removed.connect(_on_entity_removed)
		_rebuild_all_state()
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


func set_simulation_mode(mode: SimulationMode) -> void:
	var changed: bool = simulation_mode != mode
	simulation_mode = mode

	if _battle_state != null:
		for entity: TacticalEntityData in _battle_state.get_all_entities():
			if not entity.is_active or not _is_movable_unit(entity):
				continue
			if mode == SimulationMode.AI_VS_AI:
				_battle_state.set_control_mode(entity.id, TacticalTypes.ControlMode.AUTONOMOUS)
			else:
				if entity.faction == TacticalTypes.Faction.ENEMY:
					_battle_state.set_control_mode(entity.id, TacticalTypes.ControlMode.AUTONOMOUS)
				else:
					_battle_state.set_control_mode(entity.id, TacticalTypes.ControlMode.MANUAL)
					if not entity.has_destination:
						_ai_states[entity.id] = AiState.IDLE

	if mode == SimulationMode.PLAYER_VS_AI:
		_ally_controller.invalidate_paths()
		_vehicle_controller.invalidate_paths()

	if changed:
		simulation_mode_changed.emit(simulation_mode)


func set_enemy_learn_exploded_mines(enabled: bool) -> void:
	_knowledge.set_enemy_learn_exploded_mines(enabled)
	_tactical_grid.rebuild_faction(TacticalTypes.Faction.ENEMY, _knowledge)
	_tactical_grid.rebuild_vehicle_faction(TacticalTypes.Faction.ENEMY, _knowledge)


func set_enemy_sees_all_mines(enabled: bool) -> void:
	_knowledge.set_enemy_sees_all_mines(enabled)
	_tactical_grid.rebuild_faction(TacticalTypes.Faction.ENEMY, _knowledge)
	_tactical_grid.rebuild_vehicle_faction(TacticalTypes.Faction.ENEMY, _knowledge)


func get_ai_knowledge() -> AiKnowledge:
	return _knowledge


func get_tactical_grid() -> TacticalGrid:
	return _tactical_grid


func get_enemy_coordinator() -> EnemySquadCoordinator:
	return _enemy_controller.get_coordinator()


func get_enemy_active_flank() -> String:
	return EnemySquadCoordinator.format_flank_lane(_enemy_controller.get_active_flank())


func get_enemy_assigned_slot(entity_id: int) -> Vector2:
	return _enemy_controller.get_assigned_slot(entity_id)


func get_enemy_path(entity_id: int) -> PackedVector2Array:
	return _enemy_controller.get_entity_path(entity_id)


func get_ally_coordinator() -> AllySquadCoordinator:
	return _ally_controller.get_coordinator()


func get_ally_leader_id() -> int:
	return _ally_controller.get_leader_id()


func get_ally_priority_target(entity_id: int) -> int:
	return _ally_controller.get_priority_target(entity_id)


func get_ally_assigned_slot(entity_id: int) -> Vector2:
	return _ally_controller.get_assigned_slot(entity_id)


func get_ally_path(entity_id: int) -> PackedVector2Array:
	return _ally_controller.get_entity_path(entity_id)


func get_vehicle_priority_target(entity_id: int) -> int:
	return _vehicle_controller.get_priority_target(entity_id)


func get_vehicle_assigned_slot(entity_id: int) -> Vector2:
	return _vehicle_controller.get_assigned_slot(entity_id)


func get_vehicle_path(entity_id: int) -> PackedVector2Array:
	return _vehicle_controller.get_entity_path(entity_id)


func get_vehicle_aim_direction(entity_id: int) -> Vector2:
	if _battle_state != null:
		var combat_target_id: int = _combat_controller.get_combat_target_id(entity_id)
		if combat_target_id != BattleState.NO_SELECTION:
			var shooter: TacticalEntityData = _battle_state.get_entity(entity_id)
			var target: TacticalEntityData = _battle_state.get_entity(combat_target_id)
			if shooter != null and target != null and target.is_active:
				var diff: Vector2 = target.position_xz - shooter.position_xz
				if diff.length_squared() > 0.0001:
					return diff.normalized()
	if _vehicle_controller.has_aim_direction(entity_id):
		return _vehicle_controller.get_aim_direction(entity_id)
	if _battle_state != null:
		var entity: TacticalEntityData = _battle_state.get_entity(entity_id)
		if entity != null and entity.faction == TacticalTypes.Faction.ENEMY:
			return Vector2(0.0, 1.0)
	return Vector2(0.0, -1.0)


func get_vehicle_controller() -> VehicleAiController:
	return _vehicle_controller


func set_combat_enabled(enabled: bool) -> void:
	_combat_controller.combat_enabled = enabled


func is_combat_enabled() -> bool:
	return _combat_controller.combat_enabled


func set_manual_units_return_fire(enabled: bool) -> void:
	_combat_controller.manual_units_return_fire = enabled


func is_manual_units_return_fire() -> bool:
	return _combat_controller.manual_units_return_fire


func get_combat_target_id(entity_id: int) -> int:
	return _combat_controller.get_combat_target_id(entity_id)


func get_weapon_display_name(entity_id: int) -> String:
	if _battle_state == null:
		return "Нет"
	var entity: TacticalEntityData = _battle_state.get_entity(entity_id)
	if entity == null:
		return "Нет"
	return WeaponProfiles.get_profile_for_entity(entity).display_name


func get_combat_controller() -> CombatController:
	return _combat_controller


func get_entity_trench_posture(entity_id: int) -> TrenchGeometry.TrenchPosture:
	if _battle_state == null:
		return TrenchGeometry.TrenchPosture.OUTSIDE
	var entity: TacticalEntityData = _battle_state.get_entity(entity_id)
	return _combat_controller.get_entity_trench_posture(entity, _knowledge)


func find_path_for_faction(
	faction: TacticalTypes.Faction,
	from_xz: Vector2,
	to_xz: Vector2
) -> PackedVector2Array:
	_tactical_grid.rebuild_faction(faction, _knowledge)
	return _tactical_grid.find_path(faction, from_xz, to_xz)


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
		AiState.ENGAGING:
			return "Ведёт огонь"
		_:
			return "Ожидание"


func step_simulation(delta: float) -> void:
	if _battle_state == null or delta <= 0.0:
		return

	_tactical_grid.rebuild_faction(TacticalTypes.Faction.ALLY, _knowledge)
	_tactical_grid.rebuild_faction(TacticalTypes.Faction.ENEMY, _knowledge)
	_tactical_grid.rebuild_vehicle_faction(TacticalTypes.Faction.ALLY, _knowledge)
	_tactical_grid.rebuild_vehicle_faction(TacticalTypes.Faction.ENEMY, _knowledge)

	var entities: Array[TacticalEntityData] = _battle_state.get_all_entities()
	var map_size: Vector2 = _get_map_size_xz()
	var trench_target_z: float = _find_trench_target_z(entities)

	_update_detection(entities)

	var ally_event: String = _ally_controller.update_squad_coordination(entities, map_size)
	if not ally_event.is_empty():
		event_logged.emit(ally_event)

	_enemy_controller.update_squad_coordination(entities, _tactical_grid, _knowledge, trench_target_z)

	var vehicle_events: PackedStringArray = _vehicle_controller.update_coordination(
		entities,
		_tactical_grid,
		_knowledge,
		map_size
	)
	for msg: String in vehicle_events:
		if not msg.is_empty():
			event_logged.emit(msg)

	_update_units_movement(entities, delta, trench_target_z)
	_update_detection(entities)
	_update_mines(entities, trench_target_z)
	_update_combat(entities, delta)


func _update_combat(entities: Array[TacticalEntityData], delta: float) -> void:
	var priority_targets: Dictionary[int, int] = {}
	for entity: TacticalEntityData in entities:
		if entity == null or not entity.is_active:
			continue
		if VehicleProfiles.is_vehicle(entity.entity_type):
			var vt: int = _vehicle_controller.get_priority_target(entity.id)
			if vt != BattleState.NO_SELECTION:
				priority_targets[entity.id] = vt
		elif entity.entity_type == TacticalTypes.EntityType.SOLDIER and entity.faction == TacticalTypes.Faction.ALLY:
			var at: int = _ally_controller.get_priority_target(entity.id)
			if at != BattleState.NO_SELECTION:
				priority_targets[entity.id] = at

	var result: Dictionary = _combat_controller.step_combat(
		delta,
		_battle_state,
		entities,
		_knowledge,
		_ai_states,
		priority_targets
	)

	for entity: TacticalEntityData in entities:
		if entity == null or not _is_movable_unit(entity):
			continue
		if not entity.is_active:
			_ai_states[entity.id] = AiState.IDLE
			continue
		if _combat_controller.get_combat_target_id(entity.id) != BattleState.NO_SELECTION:
			var cur_state: AiState = _ai_states.get(entity.id, AiState.IDLE)
			if cur_state != AiState.MOVING and cur_state != AiState.ADVANCE:
				_ai_states[entity.id] = AiState.ENGAGING

	var damaged_list: Array = result["damaged"] as Array
	for dmg_entry_var: Variant in damaged_list:
		var dmg_entry: Dictionary = dmg_entry_var as Dictionary
		entity_damaged.emit(
			int(dmg_entry["entity_id"]),
			float(dmg_entry["hp"]),
			float(dmg_entry["max_hp"])
		)

	var shot_list: Array = result["shots"] as Array
	for shot_var: Variant in shot_list:
		var shot: Dictionary = shot_var as Dictionary
		shot_fired.emit(
			int(shot["attacker_id"]),
			int(shot["target_id"]),
			shot["from_xz"] as Vector2,
			shot["to_xz"] as Vector2,
			int(shot["weapon_kind"]),
			bool(shot["hit"]),
			float(shot["damage"])
		)

	var combat_events: PackedStringArray = result["events"] as PackedStringArray
	for msg: String in combat_events:
		if not msg.is_empty():
			event_logged.emit(msg)


func _find_trench_target_z(entities: Array[TacticalEntityData]) -> float:
	for entity: TacticalEntityData in entities:
		if entity.is_active and entity.entity_type == TacticalTypes.EntityType.TRENCH and entity.faction == TacticalTypes.Faction.ALLY:
			return entity.position_xz.y
	return -1.0


func _update_detection(entities: Array[TacticalEntityData]) -> void:
	var active_allies: Array[TacticalEntityData] = []
	for entity: TacticalEntityData in entities:
		if entity.is_active and entity.faction == TacticalTypes.Faction.ALLY and _is_movable_unit(entity):
			active_allies.append(entity)

	for enemy: TacticalEntityData in entities:
		if not enemy.is_active or enemy.faction != TacticalTypes.Faction.ENEMY or enemy.is_detected:
			continue

		for ally: TacticalEntityData in active_allies:
			var detect_radius: float = AllyRoleProfiles.get_detection_radius(ally.soldier_role, ally.entity_type)
			if ally.position_xz.distance_to(enemy.position_xz) <= detect_radius:
				_battle_state.set_entity_detected(enemy.id, true)
				event_logged.emit("Обнаружен противник: %s" % enemy.display_name)
				break


func _update_units_movement(
	entities: Array[TacticalEntityData],
	delta: float,
	trench_target_z: float
) -> void:
	var active_wires: Array[TacticalEntityData] = []

	for entity: TacticalEntityData in entities:
		if not entity.is_active:
			continue
		if entity.entity_type == TacticalTypes.EntityType.BARBED_WIRE and entity.effect_radius > 0.0:
			active_wires.append(entity)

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

		# Armored vehicles (ALLY & ENEMY, MANUAL & AUTONOMOUS) are handled by VehicleAiController
		if VehicleProfiles.is_vehicle(entity.entity_type):
			_step_vehicle(entity, entities, move_step, map_size)
			continue

		# AUTONOMOUS enemies navigate via EnemyAiController + EnemySquadCoordinator + TacticalGrid
		if entity.faction == TacticalTypes.Faction.ENEMY and entity.control_mode == TacticalTypes.ControlMode.AUTONOMOUS:
			_step_autonomous_enemy(entity, entities, move_step, map_size, trench_target_z)
			continue

		# Priority 1: Explicit manual destination (allies or MANUAL enemies)
		if entity.has_destination:
			_ai_states[entity.id] = AiState.MOVING
			var target_xz: Vector2 = entity.destination_xz.clamp(Vector2.ZERO, map_size)
			var arrived: bool = _move_towards(entity, target_xz, move_step, map_size)
			if arrived:
				_battle_state.clear_destination(entity.id)
				_ai_states[entity.id] = AiState.IDLE
				event_logged.emit("Цель достигнута: %s" % entity.display_name)
			continue

		# Priority 2: MANUAL mode without destination stays strictly in place
		if entity.control_mode == TacticalTypes.ControlMode.MANUAL:
			_ai_states[entity.id] = AiState.IDLE
			continue

		# Priority 3: AUTONOMOUS ally soldier behavior
		_step_autonomous_ally_soldier(entity, entities, move_step, map_size)


func _step_autonomous_ally_soldier(
	entity: TacticalEntityData,
	all_entities: Array[TacticalEntityData],
	move_step: float,
	map_size: Vector2
) -> void:
	var is_ai_vs_ai: bool = simulation_mode == SimulationMode.AI_VS_AI
	var plan: Dictionary = _ally_controller.plan_autonomous_step(
		entity,
		all_entities,
		_tactical_grid,
		_knowledge,
		is_ai_vs_ai
	)

	_ai_states[entity.id] = plan["state"] as AiState
	if not bool(plan["has_move"]):
		return

	var waypoint: Vector2 = plan["waypoint"] as Vector2
	var speed_factor: float = float(plan["speed_factor"])
	var sep_vec: Vector2 = _ally_controller.compute_separation_offset(entity, all_entities)
	_move_with_safe_separation(
		entity,
		waypoint,
		sep_vec,
		move_step * speed_factor,
		AllySquadCoordinator.MAX_SEPARATION_RATIO,
		TacticalTypes.Faction.ALLY,
		map_size
	)


func _step_vehicle(
	entity: TacticalEntityData,
	all_entities: Array[TacticalEntityData],
	move_step: float,
	map_size: Vector2
) -> void:
	if entity.control_mode == TacticalTypes.ControlMode.MANUAL:
		if entity.has_destination:
			_ai_states[entity.id] = AiState.MOVING
			var target_xz: Vector2 = entity.destination_xz.clamp(Vector2.ZERO, map_size)
			_vehicle_controller.set_move_direction(entity.id, target_xz - entity.position_xz)
			var arrived: bool = _move_towards(entity, target_xz, move_step, map_size)
			if arrived:
				_battle_state.clear_destination(entity.id)
				_ai_states[entity.id] = AiState.IDLE
				event_logged.emit("Цель достигнута: %s" % entity.display_name)
		else:
			_ai_states[entity.id] = AiState.IDLE
		return

	var plan: Dictionary = _vehicle_controller.plan_autonomous_step(
		entity,
		_tactical_grid,
		_knowledge
	)
	_ai_states[entity.id] = plan["state"] as AiState
	var is_manual_goal: bool = bool(plan["is_manual_goal"])
	var final_goal: Vector2 = plan["final_goal"] as Vector2

	if not bool(plan["has_move"]):
		if is_manual_goal and entity.has_destination:
			_battle_state.clear_destination(entity.id)
			_ai_states[entity.id] = AiState.IDLE
			event_logged.emit("Цель достигнута: %s" % entity.display_name)
		return

	var waypoint: Vector2 = plan["waypoint"] as Vector2
	var sep_vec: Vector2 = _vehicle_controller.compute_separation_offset(entity, all_entities)
	_move_vehicle_with_safe_separation(entity, waypoint, sep_vec, move_step, map_size)

	if is_manual_goal and entity.has_destination and entity.position_xz.distance_to(final_goal) <= VehicleAiController.ARRIVAL_THRESHOLD:
		_battle_state.clear_destination(entity.id)
		_ai_states[entity.id] = AiState.IDLE
		event_logged.emit("Цель достигнута: %s" % entity.display_name)


func _move_vehicle_with_safe_separation(
	entity: TacticalEntityData,
	waypoint: Vector2,
	sep_vec: Vector2,
	max_step: float,
	map_size: Vector2
) -> void:
	var to_target: Vector2 = waypoint - entity.position_xz
	var dist: float = to_target.length()
	if dist <= 0.0001:
		return

	var base_delta: Vector2 = to_target if dist <= max_step else (to_target / dist) * max_step
	var combined_delta: Vector2 = base_delta
	if sep_vec.length_squared() > 0.0001:
		var sep_delta: Vector2 = sep_vec * (max_step * VehicleAiController.MAX_SEPARATION_RATIO)
		var candidate_delta: Vector2 = base_delta + sep_delta
		if candidate_delta.length() > max_step:
			candidate_delta = candidate_delta.normalized() * max_step
		var candidate_pos: Vector2 = (entity.position_xz + candidate_delta).clamp(Vector2.ZERO, map_size)
		if _tactical_grid.is_point_safe_for_vehicle(entity.faction, candidate_pos, _knowledge):
			combined_delta = candidate_delta

	var next_pos: Vector2 = (entity.position_xz + combined_delta).clamp(Vector2.ZERO, map_size)
	if not entity.position_xz.is_equal_approx(next_pos):
		_battle_state.move_entity(entity.id, next_pos)


func _step_autonomous_enemy(
	entity: TacticalEntityData,
	all_entities: Array[TacticalEntityData],
	move_step: float,
	map_size: Vector2,
	trench_target_z: float
) -> void:
	var waypoint: Vector2 = _enemy_controller.get_next_waypoint(entity, _tactical_grid, trench_target_z)
	var final_goal: Vector2 = _enemy_controller.get_entity_goal(entity.id)

	if entity.position_xz.distance_to(final_goal) <= ARRIVAL_THRESHOLD:
		if entity.has_destination:
			_battle_state.clear_destination(entity.id)
			_ai_states[entity.id] = AiState.IDLE
			event_logged.emit("Цель достигнута: %s" % entity.display_name)
		else:
			_ai_states[entity.id] = AiState.WATCHING
		return

	_ai_states[entity.id] = AiState.MOVING if entity.has_destination else AiState.ADVANCE
	var sep_vec: Vector2 = _enemy_controller.compute_separation_offset(entity, all_entities)
	_move_with_safe_separation(
		entity,
		waypoint,
		sep_vec,
		move_step,
		EnemySquadCoordinator.MAX_SEPARATION_RATIO,
		TacticalTypes.Faction.ENEMY,
		map_size
	)

	if entity.has_destination and entity.position_xz.distance_to(final_goal) <= ARRIVAL_THRESHOLD:
		_battle_state.clear_destination(entity.id)
		_ai_states[entity.id] = AiState.IDLE
		event_logged.emit("Цель достигнута: %s" % entity.display_name)


func _move_with_safe_separation(
	entity: TacticalEntityData,
	waypoint: Vector2,
	sep_vec: Vector2,
	max_step: float,
	max_sep_ratio: float,
	faction: TacticalTypes.Faction,
	map_size: Vector2
) -> void:
	var to_target: Vector2 = waypoint - entity.position_xz
	var dist: float = to_target.length()
	if dist <= 0.0001:
		return

	var base_delta: Vector2 = to_target if dist <= max_step else (to_target / dist) * max_step
	var combined_delta: Vector2 = base_delta
	if sep_vec.length_squared() > 0.0001:
		var sep_delta: Vector2 = sep_vec * (max_step * max_sep_ratio)
		var candidate_delta: Vector2 = base_delta + sep_delta
		if candidate_delta.length() > max_step:
			candidate_delta = candidate_delta.normalized() * max_step
		var candidate_pos: Vector2 = (entity.position_xz + candidate_delta).clamp(Vector2.ZERO, map_size)
		if _tactical_grid.is_point_safe_for_faction(faction, candidate_pos, _knowledge):
			combined_delta = candidate_delta

	var next_pos: Vector2 = (entity.position_xz + combined_delta).clamp(Vector2.ZERO, map_size)
	if not entity.position_xz.is_equal_approx(next_pos):
		_battle_state.move_entity(entity.id, next_pos)


func _update_mines(entities: Array[TacticalEntityData], trench_target_z: float) -> void:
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
				var detonation_pos: Vector2 = mine.position_xz
				var detonation_radius: float = mine.effect_radius
				_battle_state.set_entity_active(mine.id, false)
				_battle_state.set_entity_active(enemy.id, false)
				_ai_states[enemy.id] = AiState.IDLE
				_enemy_controller.clear_entity(enemy.id)
				_vehicle_controller.clear_entity(enemy.id)
				_combat_controller.clear_entity(enemy.id)
				_knowledge.record_detonation(detonation_pos, detonation_radius)
				_tactical_grid.rebuild_faction(TacticalTypes.Faction.ENEMY, _knowledge)
				_tactical_grid.rebuild_vehicle_faction(TacticalTypes.Faction.ENEMY, _knowledge)
				event_logged.emit("Мина сработала: %s (%s)" % [mine.display_name, enemy.display_name])

				if _knowledge.enemy_learn_exploded_mines:
					_vehicle_controller.invalidate_paths_for_faction(TacticalTypes.Faction.ENEMY, entities)
					var replanned: bool = _enemy_controller.notify_detonation(
						detonation_pos,
						_tactical_grid,
						_knowledge,
						entities,
						trench_target_z
					)
					if replanned:
						var flank_text: String = EnemySquadCoordinator.format_flank_accusative(
							_enemy_controller.get_active_flank()
						)
						event_logged.emit("Противник перестраивается: обход через %s" % flank_text)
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


func _get_base_speed(entity_type: TacticalTypes.EntityType) -> float:
	if VehicleProfiles.is_vehicle(entity_type):
		return VehicleProfiles.get_profile(entity_type).max_speed
	if entity_type == TacticalTypes.EntityType.SOLDIER:
		return SPEED_SOLDIER
	return 0.0


func _is_movable_unit(entity: TacticalEntityData) -> bool:
	return entity.entity_type == TacticalTypes.EntityType.SOLDIER or VehicleProfiles.is_vehicle(entity.entity_type)


func _get_map_size_xz() -> Vector2:
	if _battle_state != null and _battle_state.map_size_xz.x > 0.0 and _battle_state.map_size_xz.y > 0.0:
		return _battle_state.map_size_xz
	return Vector2(100.0, 100.0)


func _clear_internal_state() -> void:
	_home_positions.clear()
	_ai_states.clear()
	_enemy_controller.clear_all()
	_ally_controller.clear_all()
	_vehicle_controller.clear_all()
	_combat_controller.reset()
	_knowledge.rebuild_from_state(null)


func _rebuild_all_state() -> void:
	_clear_internal_state()
	if _battle_state == null:
		return

	for entity: TacticalEntityData in _battle_state.get_all_entities():
		_register_entity(entity)

	_knowledge.rebuild_from_state(_battle_state)
	_tactical_grid.configure(_get_map_size_xz())
	_tactical_grid.rebuild_faction(TacticalTypes.Faction.ALLY, _knowledge)
	_tactical_grid.rebuild_faction(TacticalTypes.Faction.ENEMY, _knowledge)
	_tactical_grid.rebuild_vehicle_faction(TacticalTypes.Faction.ALLY, _knowledge)
	_tactical_grid.rebuild_vehicle_faction(TacticalTypes.Faction.ENEMY, _knowledge)


func _register_entity(entity: TacticalEntityData) -> void:
	if entity == null:
		return
	entity.ensure_default_combat_stats()
	_home_positions[entity.id] = entity.position_xz
	_ai_states[entity.id] = AiState.IDLE
	if VehicleProfiles.is_vehicle(entity.entity_type):
		_vehicle_controller.set_home_position(entity.id, entity.position_xz)
	elif entity.faction == TacticalTypes.Faction.ENEMY and entity.entity_type == TacticalTypes.EntityType.SOLDIER:
		_enemy_controller.set_home_x(entity.id, entity.position_xz.x)
	elif entity.faction == TacticalTypes.Faction.ALLY and entity.entity_type == TacticalTypes.EntityType.SOLDIER:
		_ally_controller.set_home_position(entity.id, entity.position_xz)


func _disconnect_battle_state(state: BattleState) -> void:
	if state.scenario_loaded.is_connected(_on_scenario_loaded):
		state.scenario_loaded.disconnect(_on_scenario_loaded)
	if state.entity_added.is_connected(_on_entity_added):
		state.entity_added.disconnect(_on_entity_added)
	if state.entity_updated.is_connected(_on_entity_updated):
		state.entity_updated.disconnect(_on_entity_updated)
	if state.entity_removed.is_connected(_on_entity_removed):
		state.entity_removed.disconnect(_on_entity_removed)


func _on_scenario_loaded() -> void:
	_rebuild_all_state()


func _on_entity_added(entity: TacticalEntityData) -> void:
	_register_entity(entity)
	_knowledge.sync_entity(entity)
	_tactical_grid.rebuild_faction(TacticalTypes.Faction.ALLY, _knowledge)
	_tactical_grid.rebuild_faction(TacticalTypes.Faction.ENEMY, _knowledge)
	_tactical_grid.rebuild_vehicle_faction(TacticalTypes.Faction.ALLY, _knowledge)
	_tactical_grid.rebuild_vehicle_faction(TacticalTypes.Faction.ENEMY, _knowledge)


func _on_entity_updated(entity: TacticalEntityData) -> void:
	_knowledge.sync_entity(entity)


func _on_entity_removed(entity_id: int) -> void:
	_home_positions.erase(entity_id)
	_ai_states.erase(entity_id)
	_enemy_controller.clear_entity(entity_id)
	_ally_controller.clear_entity(entity_id)
	_vehicle_controller.clear_entity(entity_id)
	_combat_controller.clear_entity(entity_id)
	_knowledge.remove_entity(entity_id)
	_tactical_grid.rebuild_faction(TacticalTypes.Faction.ALLY, _knowledge)
	_tactical_grid.rebuild_faction(TacticalTypes.Faction.ENEMY, _knowledge)
	_tactical_grid.rebuild_vehicle_faction(TacticalTypes.Faction.ALLY, _knowledge)
	_tactical_grid.rebuild_vehicle_faction(TacticalTypes.Faction.ENEMY, _knowledge)
