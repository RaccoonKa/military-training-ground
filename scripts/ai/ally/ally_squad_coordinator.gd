class_name AllySquadCoordinator
extends RefCounted

const MIN_SLOT_SPACING: float = 3.2
const TRENCH_MAX_HALF_SPAN: float = 24.0
const EDGE_MARGIN: float = 3.0
const SEPARATION_RADIUS: float = 2.4
const MAX_SEPARATION_RATIO: float = 0.40

var _leader_id: int = BattleState.NO_SELECTION
var _saw_squad_leader: bool = false
var _deputy_took_command: bool = false
var _assigned_slots: Dictionary[int, Vector2] = {}
var _priority_targets: Dictionary[int, int] = {}
var _home_positions: Dictionary[int, Vector2] = {}


func set_home_position(entity_id: int, pos_xz: Vector2) -> void:
	_home_positions[entity_id] = pos_xz


func get_leader_id() -> int:
	return _leader_id


func get_priority_target(entity_id: int) -> int:
	return _priority_targets.get(entity_id, BattleState.NO_SELECTION)


func has_assigned_slot(entity_id: int) -> bool:
	return _assigned_slots.has(entity_id)


func get_assigned_slot(entity_id: int) -> Vector2:
	return _assigned_slots.get(entity_id, Vector2.ZERO)


func clear_entity(entity_id: int) -> void:
	_assigned_slots.erase(entity_id)
	_priority_targets.erase(entity_id)
	_home_positions.erase(entity_id)
	if _leader_id == entity_id:
		_leader_id = BattleState.NO_SELECTION


func clear_all() -> void:
	_leader_id = BattleState.NO_SELECTION
	_saw_squad_leader = false
	_deputy_took_command = false
	_assigned_slots.clear()
	_priority_targets.clear()
	_home_positions.clear()


func update_coordination(
	entities: Array[TacticalEntityData],
	map_size_xz: Vector2
) -> String:
	var active_soldiers: Array[TacticalEntityData] = []
	var active_vehicles: Array[TacticalEntityData] = []
	var detected_enemies: Array[TacticalEntityData] = []
	var trench_pos: Vector2 = Vector2(-1.0, -1.0)
	var has_inactive_squad_leader: bool = false

	for entity: TacticalEntityData in entities:
		if entity == null:
			continue
		if entity.faction == TacticalTypes.Faction.ALLY:
			if entity.entity_type == TacticalTypes.EntityType.TRENCH and entity.is_active:
				trench_pos = entity.position_xz
			elif entity.entity_type == TacticalTypes.EntityType.SOLDIER:
				if entity.is_active:
					active_soldiers.append(entity)
					if not _home_positions.has(entity.id):
						_home_positions[entity.id] = entity.position_xz
				elif entity.soldier_role == TacticalTypes.SoldierRole.SQUAD_LEADER:
					has_inactive_squad_leader = true
			elif entity.is_active and _is_vehicle(entity.entity_type):
				active_vehicles.append(entity)
		elif entity.faction == TacticalTypes.Faction.ENEMY:
			# Strictly detected active enemies only — never cheat on hidden enemies
			if entity.is_active and entity.is_detected and _is_movable_unit(entity):
				detected_enemies.append(entity)

	var event_msg: String = _update_leader(active_soldiers, has_inactive_squad_leader)
	_update_priority_targets(active_soldiers, active_vehicles, detected_enemies)
	_update_position_slots(active_soldiers, active_vehicles, detected_enemies, trench_pos, map_size_xz)
	return event_msg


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
		if other.faction != entity.faction or not _is_movable_unit(other):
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


func _update_leader(
	active_soldiers: Array[TacticalEntityData],
	has_inactive_squad_leader: bool
) -> String:
	var active_leader: TacticalEntityData = null
	var active_deputy: TacticalEntityData = null

	for soldier: TacticalEntityData in active_soldiers:
		if soldier.soldier_role == TacticalTypes.SoldierRole.SQUAD_LEADER and active_leader == null:
			active_leader = soldier
		elif soldier.soldier_role == TacticalTypes.SoldierRole.SENIOR_RIFLEMAN and active_deputy == null:
			active_deputy = soldier

	if active_leader != null:
		_leader_id = active_leader.id
		_saw_squad_leader = true
		_deputy_took_command = false
		return ""

	if active_deputy != null:
		_leader_id = active_deputy.id
		if (_saw_squad_leader or has_inactive_squad_leader) and not _deputy_took_command:
			_deputy_took_command = true
			return "Командование отделением принял старший стрелок"
		return ""

	if not active_soldiers.is_empty():
		_leader_id = active_soldiers[0].id
	else:
		_leader_id = BattleState.NO_SELECTION
	return ""


func _update_priority_targets(
	active_soldiers: Array[TacticalEntityData],
	active_vehicles: Array[TacticalEntityData],
	detected_enemies: Array[TacticalEntityData]
) -> void:
	_priority_targets.clear()

	for soldier: TacticalEntityData in active_soldiers:
		_priority_targets[soldier.id] = _pick_best_target_id(soldier.soldier_role, soldier.position_xz, detected_enemies)

	for vehicle: TacticalEntityData in active_vehicles:
		_priority_targets[vehicle.id] = _pick_best_target_id(TacticalTypes.SoldierRole.GUNNER_OPERATOR, vehicle.position_xz, detected_enemies)


func _pick_best_target_id(
	observer_role: TacticalTypes.SoldierRole,
	observer_pos: Vector2,
	detected_enemies: Array[TacticalEntityData]
) -> int:
	if detected_enemies.is_empty():
		return BattleState.NO_SELECTION

	var best_id: int = BattleState.NO_SELECTION
	var best_score: float = -1e9
	for enemy: TacticalEntityData in detected_enemies:
		var score: float = AllyRoleProfiles.score_target(observer_role, observer_pos, enemy)
		if score > best_score:
			best_score = score
			best_id = enemy.id
	return best_id


func _update_position_slots(
	active_soldiers: Array[TacticalEntityData],
	active_vehicles: Array[TacticalEntityData],
	detected_enemies: Array[TacticalEntityData],
	trench_pos: Vector2,
	map_size_xz: Vector2
) -> void:
	_assigned_slots.clear()
	if active_soldiers.is_empty():
		return

	var anchor: Vector2 = trench_pos
	if anchor.x < 0.0:
		anchor = _compute_average_home(active_soldiers, map_size_xz)

	var threat_x: float = anchor.x
	var nearest_armor_x: float = -1.0
	if not detected_enemies.is_empty():
		var sum_x: float = 0.0
		var best_armor_dist: float = 1e9
		for enemy: TacticalEntityData in detected_enemies:
			sum_x += enemy.position_xz.x
			if _is_vehicle(enemy.entity_type):
				var d: float = anchor.distance_to(enemy.position_xz)
				if d < best_armor_dist:
					best_armor_dist = d
					nearest_armor_x = enemy.position_xz.x
		threat_x = sum_x / float(detected_enemies.size())

	var active_grenadier: TacticalEntityData = _find_role(active_soldiers, TacticalTypes.SoldierRole.GRENADIER)
	var active_leader: TacticalEntityData = _find_by_id(active_soldiers, _leader_id)

	var occupied: Array[Vector2] = []
	var rifle_pool: Array[TacticalEntityData] = []
	var assistants: Array[TacticalEntityData] = []
	var half_span: float = minf(map_size_xz.x * 0.24, TRENCH_MAX_HALF_SPAN)
	var firing_bays: PackedVector2Array = PackedVector2Array()
	if trench_pos.x >= 0.0 and map_size_xz.x >= 160.0:
		for bay_pt: Vector2 in TrenchGeometry.get_firing_positions_world(trench_pos):
			if (
				bay_pt.x >= EDGE_MARGIN and bay_pt.x <= map_size_xz.x - EDGE_MARGIN
				and bay_pt.y >= EDGE_MARGIN and bay_pt.y <= map_size_xz.y - EDGE_MARGIN
			):
				firing_bays.append(bay_pt)

	# Record manual/fixed allies so autonomous slots don't stack on top of them
	for soldier: TacticalEntityData in active_soldiers:
		if soldier.control_mode == TacticalTypes.ControlMode.MANUAL or soldier.has_destination:
			occupied.append(soldier.position_xz)

	# Pass 1: Assign primary specialized roles (leader, deputy, grenadier, MG, sniper, crew)
	for soldier: TacticalEntityData in active_soldiers:
		if soldier.control_mode != TacticalTypes.ControlMode.AUTONOMOUS or soldier.has_destination:
			continue

		var slot: Vector2 = Vector2.ZERO
		match soldier.soldier_role:
			TacticalTypes.SoldierRole.SQUAD_LEADER:
				var shift_x: float = clampf((threat_x - anchor.x) * 0.15, -3.0, 3.0)
				slot = _claim_trench_or_spaced_slot(Vector2(anchor.x + shift_x, anchor.y), firing_bays, occupied, map_size_xz)
				_assigned_slots[soldier.id] = slot
			TacticalTypes.SoldierRole.SENIOR_RIFLEMAN:
				if soldier.id == _leader_id:
					# Acting leader moves to central command position
					slot = _claim_trench_or_spaced_slot(Vector2(anchor.x, anchor.y), firing_bays, occupied, map_size_xz)
				else:
					var side: float = -1.0 if threat_x >= anchor.x else 1.0
					slot = _claim_trench_or_spaced_slot(Vector2(anchor.x + side * 5.0, anchor.y), firing_bays, occupied, map_size_xz)
				_assigned_slots[soldier.id] = slot
			TacticalTypes.SoldierRole.GRENADIER:
				var target_x: float = nearest_armor_x if nearest_armor_x >= 0.0 else threat_x
				var desired_x: float = clampf(target_x, anchor.x - half_span, anchor.x + half_span)
				slot = _claim_trench_or_spaced_slot(Vector2(desired_x, anchor.y), firing_bays, occupied, map_size_xz)
				_assigned_slots[soldier.id] = slot
			TacticalTypes.SoldierRole.GRENADIER_ASSISTANT:
				if active_grenadier != null:
					assistants.append(soldier)
				else:
					rifle_pool.append(soldier)
			TacticalTypes.SoldierRole.MACHINE_GUNNER:
				var mg_x: float = clampf(lerpf(anchor.x, threat_x, 0.45), anchor.x - half_span, anchor.x + half_span)
				slot = _claim_trench_or_spaced_slot(Vector2(mg_x, anchor.y), firing_bays, occupied, map_size_xz)
				_assigned_slots[soldier.id] = slot
			TacticalTypes.SoldierRole.DRIVER_MECHANIC:
				var vehicle: TacticalEntityData = _find_nearest_vehicle(soldier.position_xz, active_vehicles)
				if vehicle != null:
					slot = _claim_spaced_slot(vehicle.position_xz + Vector2(-3.2, 2.4), occupied, map_size_xz)
				else:
					slot = _claim_spaced_slot(Vector2(anchor.x - 4.0, anchor.y + 10.0), occupied, map_size_xz)
				_assigned_slots[soldier.id] = slot
			TacticalTypes.SoldierRole.GUNNER_OPERATOR:
				var vehicle: TacticalEntityData = _find_nearest_vehicle(soldier.position_xz, active_vehicles)
				if vehicle != null:
					slot = _claim_spaced_slot(vehicle.position_xz + Vector2(3.2, -1.6), occupied, map_size_xz)
				elif active_leader != null:
					slot = _claim_spaced_slot(active_leader.position_xz + Vector2(3.5, 1.5), occupied, map_size_xz)
				else:
					slot = _claim_spaced_slot(Vector2(anchor.x + 4.0, anchor.y + 6.0), occupied, map_size_xz)
				_assigned_slots[soldier.id] = slot
			TacticalTypes.SoldierRole.SNIPER:
				var flank_dir: float = -1.0 if threat_x >= anchor.x else 1.0
				var sniper_x: float = anchor.x + flank_dir * (half_span * 0.85)
				var sniper_z: float = anchor.y + AllyRoleProfiles.get_profile(TacticalTypes.SoldierRole.SNIPER).rear_offset_z
				slot = _claim_spaced_slot(Vector2(sniper_x, sniper_z), occupied, map_size_xz)
				_assigned_slots[soldier.id] = slot
			_:
				rifle_pool.append(soldier)

	# Pass 2: Pair GRENADIER_ASSISTANT right beside active GRENADIER (preferring an adjacent firing bay within ~5m)
	for assistant: TacticalEntityData in assistants:
		var gren_anchor: Vector2 = active_grenadier.position_xz
		if _assigned_slots.has(active_grenadier.id):
			var gren_slot: Vector2 = _assigned_slots[active_grenadier.id]
			if active_grenadier.position_xz.distance_to(gren_slot) <= 4.0:
				gren_anchor = gren_slot
		var side_sign: float = 1.0 if gren_anchor.x <= anchor.x else -1.0
		var pair_pos: Vector2 = gren_anchor + Vector2(side_sign * 3.0, 0.6)
		var picked_bay: Vector2 = _find_nearest_free_firing_bay(pair_pos, firing_bays, occupied, 5.2)
		if picked_bay.x >= 0.0:
			occupied.append(picked_bay)
			_assigned_slots[assistant.id] = picked_bay
		else:
			var clamped_pair: Vector2 = _clamp_to_map(pair_pos, map_size_xz)
			occupied.append(clamped_pair)
			_assigned_slots[assistant.id] = clamped_pair

	# Pass 3: Distribute riflemen evenly across remaining trench firing bays
	if not rifle_pool.is_empty():
		rifle_pool.sort_custom(func(a: TacticalEntityData, b: TacticalEntityData) -> bool:
			return a.position_xz.x < b.position_xz.x
		)
		var count: int = rifle_pool.size()
		for i: int in range(count):
			var t: float = 0.5 if count == 1 else (float(i) / float(count - 1))
			var desired_x: float = lerpf(anchor.x - half_span, anchor.x + half_span, t)
			var slot: Vector2 = _claim_trench_or_spaced_slot(Vector2(desired_x, anchor.y), firing_bays, occupied, map_size_xz)
			_assigned_slots[rifle_pool[i].id] = slot


func _claim_trench_or_spaced_slot(
	desired: Vector2,
	firing_bays: PackedVector2Array,
	occupied: Array[Vector2],
	map_size_xz: Vector2
) -> Vector2:
	var bay_slot: Vector2 = _find_nearest_free_firing_bay(desired, firing_bays, occupied, 1e9)
	if bay_slot.x >= 0.0:
		occupied.append(bay_slot)
		return bay_slot
	return _claim_spaced_slot(desired, occupied, map_size_xz)


func _find_nearest_free_firing_bay(
	desired: Vector2,
	firing_bays: PackedVector2Array,
	occupied: Array[Vector2],
	max_dist: float
) -> Vector2:
	if firing_bays.is_empty():
		return Vector2(-1.0, -1.0)
	var best: Vector2 = Vector2(-1.0, -1.0)
	var best_dist: float = max_dist
	for bay_pt: Vector2 in firing_bays:
		if _is_too_close(bay_pt, occupied, MIN_SLOT_SPACING * 0.75):
			continue
		var d: float = desired.distance_to(bay_pt)
		if d < best_dist:
			best_dist = d
			best = bay_pt
	return best


func _claim_spaced_slot(
	desired: Vector2,
	occupied: Array[Vector2],
	map_size_xz: Vector2
) -> Vector2:
	var candidate: Vector2 = _clamp_to_map(desired, map_size_xz)
	if not _is_too_close(candidate, occupied, MIN_SLOT_SPACING):
		occupied.append(candidate)
		return candidate

	for step_idx: int in range(1, 8):
		var offset_x: float = float(step_idx) * MIN_SLOT_SPACING
		var right_try: Vector2 = _clamp_to_map(desired + Vector2(offset_x, 0.0), map_size_xz)
		if not _is_too_close(right_try, occupied, MIN_SLOT_SPACING):
			occupied.append(right_try)
			return right_try
		var left_try: Vector2 = _clamp_to_map(desired + Vector2(-offset_x, 0.0), map_size_xz)
		if not _is_too_close(left_try, occupied, MIN_SLOT_SPACING):
			occupied.append(left_try)
			return left_try

	occupied.append(candidate)
	return candidate


func _is_too_close(pos: Vector2, existing: Array[Vector2], min_dist: float) -> bool:
	for pt: Vector2 in existing:
		if pos.distance_to(pt) < min_dist:
			return true
	return false


func _compute_average_home(soldiers: Array[TacticalEntityData], map_size_xz: Vector2) -> Vector2:
	if soldiers.is_empty():
		return map_size_xz * 0.5
	var sum: Vector2 = Vector2.ZERO
	for s: TacticalEntityData in soldiers:
		sum += _home_positions.get(s.id, s.position_xz)
	return sum / float(soldiers.size())


func _find_role(soldiers: Array[TacticalEntityData], role: TacticalTypes.SoldierRole) -> TacticalEntityData:
	for s: TacticalEntityData in soldiers:
		if s.soldier_role == role:
			return s
	return null


func _find_by_id(soldiers: Array[TacticalEntityData], entity_id: int) -> TacticalEntityData:
	for s: TacticalEntityData in soldiers:
		if s.id == entity_id:
			return s
	return null


func _find_nearest_vehicle(
	origin: Vector2,
	vehicles: Array[TacticalEntityData]
) -> TacticalEntityData:
	var best: TacticalEntityData = null
	var best_dist: float = 1e9
	for v: TacticalEntityData in vehicles:
		var d: float = origin.distance_to(v.position_xz)
		if d < best_dist:
			best_dist = d
			best = v
	return best


func _clamp_to_map(pos: Vector2, map_size_xz: Vector2) -> Vector2:
	var min_x: float = minf(EDGE_MARGIN, map_size_xz.x * 0.5)
	var min_z: float = minf(EDGE_MARGIN, map_size_xz.y * 0.5)
	var max_x: float = maxf(map_size_xz.x - EDGE_MARGIN, map_size_xz.x * 0.5)
	var max_z: float = maxf(map_size_xz.y - EDGE_MARGIN, map_size_xz.y * 0.5)
	return Vector2(clampf(pos.x, min_x, max_x), clampf(pos.y, min_z, max_z))


func _is_vehicle(entity_type: TacticalTypes.EntityType) -> bool:
	return (
		entity_type == TacticalTypes.EntityType.VEHICLE_BTR
		or entity_type == TacticalTypes.EntityType.VEHICLE_BMP
		or entity_type == TacticalTypes.EntityType.VEHICLE_TANK
	)


func _is_movable_unit(entity: TacticalEntityData) -> bool:
	return entity.entity_type == TacticalTypes.EntityType.SOLDIER or _is_vehicle(entity.entity_type)
