class_name CombatController
extends RefCounted

enum HitMode {
	NORMAL,
	ALWAYS_HIT,
	ALWAYS_MISS,
}

const ENEMY_ENGAGE_SIGHT_RANGE: float = 58.0
const ASSISTANT_RELOAD_RADIUS: float = 5.0
const ASSISTANT_RELOAD_MULT: float = 0.72
const MOVING_ACCURACY_MULT: float = 0.75
const TRENCH_COVER_HIT_MULT: float = 0.58
const TRENCH_COVER_DAMAGE_MULT: float = 0.72
const TRENCH_COVER_EXPLOSIVE_DAMAGE_MULT: float = 0.90
const MIN_RANGE_ACCURACY_FACTOR: float = 0.62
const CONTACT_LOG_COOLDOWN: float = 4.0
const INITIAL_STAGGER_MIN: float = 0.10
const INITIAL_STAGGER_MAX: float = 0.50

var combat_enabled: bool = true
var manual_units_return_fire: bool = true
var hit_mode: HitMode = HitMode.NORMAL

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _cooldowns: Dictionary[int, float] = {}
var _combat_targets: Dictionary[int, int] = {}
var _contact_log_cooldowns: Dictionary[int, float] = {}
var _had_both_factions_active: bool = false
var _battle_ended_reported: bool = false


func _init() -> void:
	_rng.randomize()


func set_rng_seed(seed_value: int) -> void:
	_rng.seed = seed_value


func reset() -> void:
	_cooldowns.clear()
	_combat_targets.clear()
	_contact_log_cooldowns.clear()
	_had_both_factions_active = false
	_battle_ended_reported = false


func clear_entity(entity_id: int) -> void:
	_cooldowns.erase(entity_id)
	_combat_targets.erase(entity_id)


func get_combat_target_id(entity_id: int) -> int:
	return _combat_targets.get(entity_id, BattleState.NO_SELECTION)


func get_remaining_cooldown(entity_id: int) -> float:
	return _cooldowns.get(entity_id, 0.0)


func is_battle_ended() -> bool:
	return _battle_ended_reported


func get_entity_trench_posture(
	entity: TacticalEntityData,
	knowledge: AiKnowledge
) -> TrenchGeometry.TrenchPosture:
	if entity == null or knowledge == null:
		return TrenchGeometry.TrenchPosture.OUTSIDE
	if entity.entity_type != TacticalTypes.EntityType.SOLDIER:
		return TrenchGeometry.TrenchPosture.OUTSIDE

	var in_deep: bool = false
	for trench: Dictionary in knowledge.get_known_trenches():
		var t_pos: Vector2 = trench["position_xz"] as Vector2
		var posture: TrenchGeometry.TrenchPosture = TrenchGeometry.get_trench_posture(entity.position_xz, t_pos)
		if posture == TrenchGeometry.TrenchPosture.FIRING_BAY:
			return TrenchGeometry.TrenchPosture.FIRING_BAY
		if posture == TrenchGeometry.TrenchPosture.DEEP_COVER:
			in_deep = true

	if in_deep:
		return TrenchGeometry.TrenchPosture.DEEP_COVER
	return TrenchGeometry.TrenchPosture.OUTSIDE


func is_entity_in_deep_trench_cover(
	entity: TacticalEntityData,
	knowledge: AiKnowledge
) -> bool:
	return get_entity_trench_posture(entity, knowledge) == TrenchGeometry.TrenchPosture.DEEP_COVER


func is_point_in_trench_cover(pos_xz: Vector2, knowledge: AiKnowledge) -> bool:
	if knowledge == null:
		return false
	for trench: Dictionary in knowledge.get_known_trenches():
		var t_pos: Vector2 = trench["position_xz"] as Vector2
		if TrenchGeometry.get_trench_posture(pos_xz, t_pos) != TrenchGeometry.TrenchPosture.OUTSIDE:
			return true
		var half_size: Vector2 = trench["half_size_xz"] as Vector2
		if (
			absf(pos_xz.x - t_pos.x) <= half_size.x
			and absf(pos_xz.y - t_pos.y) <= half_size.y
		):
			return true
	return false


func get_effective_cooldown(
	attacker: TacticalEntityData,
	weapon: WeaponProfiles.WeaponProfile,
	all_entities: Array[TacticalEntityData]
) -> float:
	if attacker == null or weapon == null:
		return 1.0
	var cd: float = maxf(weapon.fire_cooldown, 0.05)
	if (
		attacker.entity_type == TacticalTypes.EntityType.SOLDIER
		and attacker.soldier_role == TacticalTypes.SoldierRole.GRENADIER
		and _has_nearby_assistant(attacker, all_entities)
	):
		cd *= ASSISTANT_RELOAD_MULT
	return cd


func compute_shot_parameters(
	attacker: TacticalEntityData,
	target: TacticalEntityData,
	weapon: WeaponProfiles.WeaponProfile,
	knowledge: AiKnowledge,
	is_moving: bool
) -> Dictionary:
	var attacker_posture: TrenchGeometry.TrenchPosture = get_entity_trench_posture(attacker, knowledge)
	var target_posture: TrenchGeometry.TrenchPosture = get_entity_trench_posture(target, knowledge)

	# Soldiers deep inside the trench outside firing bays cannot shoot and cannot be hit
	if attacker_posture == TrenchGeometry.TrenchPosture.DEEP_COVER or target_posture == TrenchGeometry.TrenchPosture.DEEP_COVER:
		return {
			"hit_chance": 0.0,
			"damage": 0.0,
			"in_cover": target_posture != TrenchGeometry.TrenchPosture.OUTSIDE,
			"invulnerable_in_trench": target_posture == TrenchGeometry.TrenchPosture.DEEP_COVER,
		}

	var dist: float = attacker.position_xz.distance_to(target.position_xz)
	var span: float = maxf(weapon.max_range - weapon.min_range, 1.0)
	var norm_dist: float = clampf((dist - weapon.min_range) / span, 0.0, 1.0)
	var range_factor: float = lerpf(1.0, MIN_RANGE_ACCURACY_FACTOR, norm_dist)

	var hit_chance: float = weapon.base_hit_chance * range_factor
	if is_moving:
		hit_chance *= MOVING_ACCURACY_MULT

	var dmg: float = weapon.damage
	var target_is_vehicle: bool = VehicleProfiles.is_vehicle(target.entity_type)
	if target_is_vehicle:
		dmg *= weapon.armor_multiplier
	else:
		dmg *= weapon.infantry_multiplier

	var target_in_cover: bool = (
		target.entity_type == TacticalTypes.EntityType.SOLDIER
		and (
			target_posture == TrenchGeometry.TrenchPosture.FIRING_BAY
			or is_point_in_trench_cover(target.position_xz, knowledge)
		)
	)
	if target_in_cover:
		hit_chance *= TRENCH_COVER_HIT_MULT
		dmg *= (TRENCH_COVER_EXPLOSIVE_DAMAGE_MULT if weapon.is_explosive else TRENCH_COVER_DAMAGE_MULT)

	return {
		"hit_chance": clampf(hit_chance, 0.03, 0.96),
		"damage": maxf(dmg, 0.0),
		"in_cover": target_in_cover,
		"invulnerable_in_trench": false,
	}


func step_combat(
	delta: float,
	battle_state: BattleState,
	entities: Array[TacticalEntityData],
	knowledge: AiKnowledge,
	ai_states: Dictionary[int, TacticalSimulation.AiState],
	priority_targets: Dictionary[int, int]
) -> Dictionary:
	var shots: Array[Dictionary] = []
	var events: PackedStringArray = PackedStringArray()
	var damaged: Array[Dictionary] = []

	_combat_targets.clear()
	if not combat_enabled or battle_state == null or delta <= 0.0:
		return {
			"shots": shots,
			"events": events,
			"damaged": damaged,
		}

	for faction_key: int in _contact_log_cooldowns.keys():
		var next_t: float = maxf(_contact_log_cooldowns[faction_key] - delta, 0.0)
		_contact_log_cooldowns[faction_key] = next_t

	var active_allies: Array[TacticalEntityData] = []
	var active_enemies: Array[TacticalEntityData] = []
	for entity: TacticalEntityData in entities:
		if entity == null or not entity.is_active or not _is_combat_unit(entity):
			continue
		if entity.faction == TacticalTypes.Faction.ALLY:
			active_allies.append(entity)
		else:
			active_enemies.append(entity)

	if not active_allies.is_empty() and not active_enemies.is_empty():
		_had_both_factions_active = true

	for attacker: TacticalEntityData in entities:
		if attacker == null or not attacker.is_active or not _is_combat_unit(attacker):
			continue
		if attacker.control_mode == TacticalTypes.ControlMode.MANUAL and not manual_units_return_fire:
			continue
		if attacker.ammo == 0:
			continue
		# Soldiers deep inside trench channels outside firing bays cannot shoot
		if is_entity_in_deep_trench_cover(attacker, knowledge):
			if _cooldowns.has(attacker.id):
				_cooldowns[attacker.id] = maxf(_cooldowns[attacker.id] - delta, 0.0)
			continue

		var weapon: WeaponProfiles.WeaponProfile = WeaponProfiles.get_profile_for_entity(attacker)
		if weapon.weapon_kind == WeaponProfiles.WeaponKind.NONE or weapon.max_range <= 0.0:
			continue

		var opponents: Array[TacticalEntityData] = active_enemies if attacker.faction == TacticalTypes.Faction.ALLY else active_allies
		var target: TacticalEntityData = _select_target(attacker, weapon, opponents, battle_state, priority_targets, knowledge)
		if target == null:
			if _cooldowns.has(attacker.id):
				_cooldowns[attacker.id] = maxf(_cooldowns[attacker.id] - delta, 0.0)
			continue

		_combat_targets[attacker.id] = target.id

		if not _cooldowns.has(attacker.id):
			_cooldowns[attacker.id] = _rng.randf_range(INITIAL_STAGGER_MIN, INITIAL_STAGGER_MAX)

		_cooldowns[attacker.id] -= delta
		if _cooldowns[attacker.id] > 0.0:
			continue

		# Execute shot
		if attacker.ammo > 0:
			battle_state.set_entity_ammo(attacker.id, attacker.ammo - 1)

		# Firing reveals hidden enemies so invisible units cannot shoot unpunished
		if attacker.faction == TacticalTypes.Faction.ENEMY and not attacker.is_detected:
			battle_state.set_entity_detected(attacker.id, true)
			events.append("Обнаружена огневая точка: %s" % attacker.display_name)

		var attacker_state: TacticalSimulation.AiState = ai_states.get(attacker.id, TacticalSimulation.AiState.IDLE)
		var is_moving: bool = (
			attacker_state == TacticalSimulation.AiState.MOVING
			or attacker_state == TacticalSimulation.AiState.ADVANCE
		)
		var params: Dictionary = compute_shot_parameters(attacker, target, weapon, knowledge, is_moving)
		var hit_chance: float = float(params["hit_chance"])
		var potential_damage: float = float(params["damage"])

		var is_hit: bool = _roll_hit(hit_chance)
		var applied_damage: float = potential_damage if is_hit else 0.0

		if is_hit and applied_damage > 0.0:
			var was_active: bool = target.is_active
			if battle_state.apply_damage(target.id, applied_damage):
				damaged.append({
					"entity_id": target.id,
					"hp": target.hp,
					"max_hp": target.max_hp,
				})
				if was_active and not target.is_active:
					if VehicleProfiles.is_vehicle(target.entity_type):
						events.append("Подбита техника: %s" % target.display_name)
					else:
						events.append("Выведен из строя: %s" % target.display_name)

		shots.append({
			"attacker_id": attacker.id,
			"target_id": target.id,
			"from_xz": attacker.position_xz,
			"to_xz": target.position_xz,
			"weapon_kind": int(weapon.weapon_kind),
			"hit": is_hit,
			"damage": applied_damage,
		})

		var faction_key: int = int(attacker.faction)
		if _contact_log_cooldowns.get(faction_key, 0.0) <= 0.0:
			_contact_log_cooldowns[faction_key] = CONTACT_LOG_COOLDOWN
			if attacker.faction == TacticalTypes.Faction.ALLY:
				events.append("Союзники ведут огонь по противнику")
			else:
				events.append("Противник открыл огонь по позициям")

		_cooldowns[attacker.id] = get_effective_cooldown(attacker, weapon, entities)

	# Check one-shot battle outcome message if both sides were originally active
	if _had_both_factions_active and not _battle_ended_reported:
		var remaining_allies: int = 0
		var remaining_enemies: int = 0
		for entity: TacticalEntityData in entities:
			if entity == null or not entity.is_active or not _is_combat_unit(entity):
				continue
			if entity.faction == TacticalTypes.Faction.ALLY:
				remaining_allies += 1
			else:
				remaining_enemies += 1

		if remaining_enemies == 0:
			_battle_ended_reported = true
			events.append("Бой завершён: все противники выведены из строя")
		elif remaining_allies == 0:
			_battle_ended_reported = true
			events.append("Бой завершён: союзное подразделение потеряло боеспособность")

	return {
		"shots": shots,
		"events": events,
		"damaged": damaged,
	}


func _select_target(
	attacker: TacticalEntityData,
	weapon: WeaponProfiles.WeaponProfile,
	opponents: Array[TacticalEntityData],
	battle_state: BattleState,
	priority_targets: Dictionary[int, int],
	knowledge: AiKnowledge
) -> TacticalEntityData:
	var max_fire_range: float = weapon.max_range
	if attacker.faction == TacticalTypes.Faction.ENEMY:
		max_fire_range = minf(weapon.max_range, ENEMY_ENGAGE_SIGHT_RANGE)

	if priority_targets.has(attacker.id):
		var pref_id: int = priority_targets[attacker.id]
		if pref_id != BattleState.NO_SELECTION:
			var pref: TacticalEntityData = battle_state.get_entity(pref_id)
			if _is_valid_target_in_range(attacker, pref, weapon.min_range, max_fire_range, knowledge):
				return pref

	var observer_role: TacticalTypes.SoldierRole = attacker.soldier_role
	if VehicleProfiles.is_vehicle(attacker.entity_type):
		observer_role = TacticalTypes.SoldierRole.GUNNER_OPERATOR

	var best: TacticalEntityData = null
	var best_score: float = -1e9
	for candidate: TacticalEntityData in opponents:
		if not _is_valid_target_in_range(attacker, candidate, weapon.min_range, max_fire_range, knowledge):
			continue
		var score: float = _score_combat_target(attacker, observer_role, candidate)
		if score > best_score:
			best_score = score
			best = candidate

	return best


func _is_valid_target_in_range(
	attacker: TacticalEntityData,
	target: TacticalEntityData,
	min_range: float,
	max_range: float,
	knowledge: AiKnowledge
) -> bool:
	if target == null or not target.is_active or not _is_combat_unit(target):
		return false
	if target.faction == attacker.faction:
		return false
	# ALLY units never cheat on undetected enemies
	if attacker.faction == TacticalTypes.Faction.ALLY and not target.is_detected:
		return false
	# Soldiers deep inside trench channels outside firing bays cannot be hit or targeted
	if is_entity_in_deep_trench_cover(target, knowledge):
		return false

	var dist: float = attacker.position_xz.distance_to(target.position_xz)
	return dist >= min_range and dist <= max_range


func _score_combat_target(
	attacker: TacticalEntityData,
	observer_role: TacticalTypes.SoldierRole,
	target: TacticalEntityData
) -> float:
	if target.is_detected:
		var role_score: float = AllyRoleProfiles.score_target(observer_role, attacker.position_xz, target)
		if role_score > -0.5:
			return role_score

	var dist: float = attacker.position_xz.distance_to(target.position_xz)
	var armor_bonus: float = 0.0
	if VehicleProfiles.is_vehicle(target.entity_type):
		if observer_role == TacticalTypes.SoldierRole.GRENADIER or observer_role == TacticalTypes.SoldierRole.GUNNER_OPERATOR:
			armor_bonus = 60.0
	return 50.0 + armor_bonus - dist * 0.5


func _has_nearby_assistant(
	grenadier: TacticalEntityData,
	all_entities: Array[TacticalEntityData]
) -> bool:
	for other: TacticalEntityData in all_entities:
		if other == null or other.id == grenadier.id or not other.is_active:
			continue
		if other.faction != grenadier.faction:
			continue
		if other.entity_type != TacticalTypes.EntityType.SOLDIER:
			continue
		if other.soldier_role != TacticalTypes.SoldierRole.GRENADIER_ASSISTANT:
			continue
		if grenadier.position_xz.distance_to(other.position_xz) <= ASSISTANT_RELOAD_RADIUS:
			return true
	return false


func _roll_hit(hit_chance: float) -> bool:
	match hit_mode:
		HitMode.ALWAYS_HIT:
			return true
		HitMode.ALWAYS_MISS:
			return false
		_:
			return _rng.randf() <= hit_chance


func _is_combat_unit(entity: TacticalEntityData) -> bool:
	return entity.entity_type == TacticalTypes.EntityType.SOLDIER or VehicleProfiles.is_vehicle(entity.entity_type)
