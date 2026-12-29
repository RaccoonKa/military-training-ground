class_name DeploymentRules
extends RefCounted

enum PlacementTool {
	SELECT,
	PLACE_MINE,
	PLACE_BARBED_WIRE,
	PLACE_ALLY_SOLDIER,
	PLACE_ALLY_BTR,
	PLACE_ALLY_BMP,
	PLACE_ALLY_TANK,
	PLACE_ENEMY_SOLDIER,
	PLACE_ENEMY_BTR,
	PLACE_ENEMY_BMP,
	PLACE_ENEMY_TANK,
}

const MAX_ALLY_SOLDIERS: int = 9
const MAX_ALLY_VEHICLES: int = 1
const MAX_ENEMY_VEHICLES: int = 2
const MAX_ENEMY_SOLDIERS: int = 15
const MAX_BARBED_WIRES: int = 2
const MINE_SOLDIER_OFFSET: int = 2

const MINE_EFFECT_RADIUS: float = 4.0
const BARBED_WIRE_EFFECT_RADIUS: float = 5.0


static func is_vehicle_type(entity_type: TacticalTypes.EntityType) -> bool:
	return (
		entity_type == TacticalTypes.EntityType.VEHICLE_BTR
		or entity_type == TacticalTypes.EntityType.VEHICLE_BMP
		or entity_type == TacticalTypes.EntityType.VEHICLE_TANK
	)


static func get_all_vehicle_variants() -> Array[Dictionary]:
	return [
		{
			"variant": "BTR-82A", "label": "БТР-82А", "short": "БТР-82",
			"type": TacticalTypes.EntityType.VEHICLE_BTR, "length": 7.65,
			"model_path": "res://assets/models/apc/btr_82a/btr_82a.glb",
			"subnode": "", "yaw_deg": 0.0, "turret_node": "",
		},
		{
			"variant": "BTR-80A", "label": "БТР-80А", "short": "БТР-80",
			"type": TacticalTypes.EntityType.VEHICLE_BTR, "length": 7.45,
			"model_path": "res://assets/models/apc/btr_80a/btr_80a.glb",
			"subnode": "", "yaw_deg": 0.0, "turret_node": "turret",
		},
		{
			"variant": "BTR-50PK", "label": "БТР-50ПК", "short": "БТР-50",
			"type": TacticalTypes.EntityType.VEHICLE_BTR, "length": 7.08,
			"model_path": "res://assets/models/apc/btr_50pk/btr_50pk.glb",
			"subnode": "", "yaw_deg": 0.0, "turret_node": "",
		},
		{
			"variant": "BTR-152", "label": "БТР-152", "short": "БТР-152",
			"type": TacticalTypes.EntityType.VEHICLE_BTR, "length": 6.83,
			"model_path": "res://assets/models/apc/btr_152/btr_152.glb",
			"subnode": "", "yaw_deg": 0.0, "turret_node": "",
		},
		{
			"variant": "BRDM", "label": "БРДМ-2", "short": "БРДМ",
			"type": TacticalTypes.EntityType.VEHICLE_BTR, "length": 5.75,
			"model_path": "res://assets/models/apc/brdm_2/brdm_2.glb",
			"subnode": "", "yaw_deg": 0.0, "turret_node": "",
		},
		{
			"variant": "BMP-2", "label": "БМП-2", "short": "БМП-2",
			"type": TacticalTypes.EntityType.VEHICLE_BMP, "length": 6.75,
			"model_path": "res://assets/models/ifv/bmp_2/bmp_2.glb",
			"subnode": "", "yaw_deg": 0.0, "turret_node": "turret",
		},
		{
			"variant": "BMP-3", "label": "БМП-3", "short": "БМП-3",
			"type": TacticalTypes.EntityType.VEHICLE_BMP, "length": 7.14,
			"model_path": "res://assets/models/ifv/bmp_3/bmp_3.glb",
			"subnode": "", "yaw_deg": 0.0, "turret_node": "turret",
		},
		{
			"variant": "M2A3_BRADLEY", "label": "БМП M2A3 Bradley", "short": "Bradley",
			"type": TacticalTypes.EntityType.VEHICLE_BMP, "length": 6.55,
			"model_path": "res://assets/models/ifv/bradley/bradley.glb",
			"subnode": "", "yaw_deg": 90.0, "turret_node": "Bredley_Tower",
		},
		{
			"variant": "MARDER_1A3", "label": "БМП Marder 1A3", "short": "Marder",
			"type": TacticalTypes.EntityType.VEHICLE_BMP, "length": 6.88,
			"model_path": "res://assets/models/ifv/marder/marder_1a3.glb",
			"subnode": "", "yaw_deg": 90.0, "turret_node": "turret",
		},
		{
			"variant": "T-72", "label": "Танк Т-72Б", "short": "Т-72",
			"type": TacticalTypes.EntityType.VEHICLE_TANK, "length": 9.20,
			"model_path": "res://assets/models/tanks/t72/t-72.glb",
			"subnode": "", "yaw_deg": 180.0, "turret_node": "Turret",
		},
		{
			"variant": "T-80U", "label": "Танк Т-80У", "short": "Т-80У",
			"type": TacticalTypes.EntityType.VEHICLE_TANK, "length": 9.65,
			"model_path": "res://assets/models/tanks/t80u/t80u.glb",
			"subnode": "", "yaw_deg": 180.0, "turret_node": "",
		},
		{
			"variant": "T-90S", "label": "Танк Т-90С", "short": "Т-90С",
			"type": TacticalTypes.EntityType.VEHICLE_TANK, "length": 9.53,
			"model_path": "res://assets/models/tanks/t90s/t90s.glb",
			"subnode": "", "yaw_deg": 90.0, "turret_node": "Tourelle_01_46",
		},
		{
			"variant": "T-90M", "label": "Танк Т-90М", "short": "Т-90М",
			"type": TacticalTypes.EntityType.VEHICLE_TANK, "length": 9.53,
			"model_path": "res://assets/models/tanks/t90m/t90m.glb",
			"subnode": "", "yaw_deg": 180.0, "turret_node": "__NONE__",
		},
		{
			"variant": "M1A2_ABRAMS", "label": "Танк M1A2 Abrams", "short": "Abrams",
			"type": TacticalTypes.EntityType.VEHICLE_TANK, "length": 9.77,
			"model_path": "res://assets/models/tanks/abrams/abrams.glb",
			"subnode": "", "yaw_deg": 90.0, "turret_node": "Abrams_Tower",
		},
		{
			"variant": "LEOPARD_2", "label": "Танк Leopard 2", "short": "Leopard",
			"type": TacticalTypes.EntityType.VEHICLE_TANK, "length": 9.95,
			"model_path": "res://assets/models/tanks/leopard/leopard.glb",
			"subnode": "", "yaw_deg": 180.0, "turret_node": "Body 2",
		},
	]


static func get_default_variant_for_type(entity_type: TacticalTypes.EntityType) -> String:
	match entity_type:
		TacticalTypes.EntityType.VEHICLE_BTR:
			return "BTR-80A"
		TacticalTypes.EntityType.VEHICLE_BMP:
			return "BMP-2"
		TacticalTypes.EntityType.VEHICLE_TANK:
			return "T-72"
		_:
			return ""


static func get_vehicle_variant_info(variant: String) -> Dictionary:
	for info: Dictionary in get_all_vehicle_variants():
		if String(info["variant"]) == variant:
			return info
	return {}


static func get_vehicle_variant_length(variant: String) -> float:
	var info: Dictionary = get_vehicle_variant_info(variant)
	if not info.is_empty():
		return float(info["length"])
	return 0.0


static func get_vehicle_variant_label(variant: String, fallback_type: TacticalTypes.EntityType = TacticalTypes.EntityType.VEHICLE_BTR) -> String:
	var info: Dictionary = get_vehicle_variant_info(variant)
	if not info.is_empty():
		return String(info["label"])
	match fallback_type:
		TacticalTypes.EntityType.VEHICLE_BMP:
			return "БМП-2"
		TacticalTypes.EntityType.VEHICLE_TANK:
			return "Танк Т-72Б"
		_:
			return "БТР-80А"


static func get_vehicle_variant_short(variant: String, entity_type: TacticalTypes.EntityType) -> String:
	var info: Dictionary = get_vehicle_variant_info(variant)
	if not info.is_empty():
		return String(info["short"])
	match entity_type:
		TacticalTypes.EntityType.VEHICLE_BMP:
			return "БМП-2"
		TacticalTypes.EntityType.VEHICLE_TANK:
			return "Т-72"
		_:
			return "БТР-80"


static func get_placement_tool_for_vehicle_variant(variant: String, is_ally: bool) -> PlacementTool:
	var info: Dictionary = get_vehicle_variant_info(variant)
	var v_type: TacticalTypes.EntityType = (
		info["type"] as TacticalTypes.EntityType
		if not info.is_empty()
		else TacticalTypes.EntityType.VEHICLE_BTR
	)
	if is_ally:
		match v_type:
			TacticalTypes.EntityType.VEHICLE_TANK:
				return PlacementTool.PLACE_ALLY_TANK
			TacticalTypes.EntityType.VEHICLE_BMP:
				return PlacementTool.PLACE_ALLY_BMP
			_:
				return PlacementTool.PLACE_ALLY_BTR
	match v_type:
		TacticalTypes.EntityType.VEHICLE_TANK:
			return PlacementTool.PLACE_ENEMY_TANK
		TacticalTypes.EntityType.VEHICLE_BMP:
			return PlacementTool.PLACE_ENEMY_BMP
		_:
			return PlacementTool.PLACE_ENEMY_BTR


static func get_allowed_ally_roles() -> Array[TacticalTypes.SoldierRole]:
	return [
		TacticalTypes.SoldierRole.SQUAD_LEADER,
		TacticalTypes.SoldierRole.GUNNER_OPERATOR,
		TacticalTypes.SoldierRole.DRIVER_MECHANIC,
		TacticalTypes.SoldierRole.SENIOR_RIFLEMAN,
		TacticalTypes.SoldierRole.SNIPER,
		TacticalTypes.SoldierRole.GRENADIER,
		TacticalTypes.SoldierRole.GRENADIER_ASSISTANT,
		TacticalTypes.SoldierRole.RIFLEMAN,
	]


static func get_ally_role_limit(role: TacticalTypes.SoldierRole) -> int:
	match role:
		TacticalTypes.SoldierRole.RIFLEMAN:
			return 2
		TacticalTypes.SoldierRole.SQUAD_LEADER, \
		TacticalTypes.SoldierRole.GUNNER_OPERATOR, \
		TacticalTypes.SoldierRole.DRIVER_MECHANIC, \
		TacticalTypes.SoldierRole.SENIOR_RIFLEMAN, \
		TacticalTypes.SoldierRole.SNIPER, \
		TacticalTypes.SoldierRole.GRENADIER, \
		TacticalTypes.SoldierRole.GRENADIER_ASSISTANT:
			return 1
		_:
			return 0


static func get_ally_role_counts(state: BattleState) -> Dictionary[int, int]:
	var role_counts: Dictionary[int, int] = {}
	for role: TacticalTypes.SoldierRole in get_allowed_ally_roles():
		role_counts[int(role)] = 0

	if state == null:
		return role_counts

	for entity: TacticalEntityData in state.get_all_entities():
		if entity == null:
			continue
		if entity.faction == TacticalTypes.Faction.ALLY and entity.entity_type == TacticalTypes.EntityType.SOLDIER:
			var r_key: int = int(entity.soldier_role)
			role_counts[r_key] = role_counts.get(r_key, 0) + 1

	return role_counts


static func get_counts(state: BattleState) -> Dictionary:
	var counts: Dictionary = {
		"ally_soldiers": 0,
		"ally_vehicles": 0,
		"enemy_soldiers": 0,
		"enemy_vehicles": 0,
		"mines": 0,
		"wires": 0,
		"max_mines": 0,
	}
	if state == null:
		return counts

	for entity: TacticalEntityData in state.get_all_entities():
		if entity == null:
			continue
		if entity.entity_type == TacticalTypes.EntityType.MINE:
			counts["mines"] = int(counts["mines"]) + 1
		elif entity.entity_type == TacticalTypes.EntityType.BARBED_WIRE:
			counts["wires"] = int(counts["wires"]) + 1
		elif entity.entity_type == TacticalTypes.EntityType.SOLDIER:
			if entity.faction == TacticalTypes.Faction.ALLY:
				counts["ally_soldiers"] = int(counts["ally_soldiers"]) + 1
			else:
				counts["enemy_soldiers"] = int(counts["enemy_soldiers"]) + 1
		elif is_vehicle_type(entity.entity_type):
			if entity.faction == TacticalTypes.Faction.ALLY:
				counts["ally_vehicles"] = int(counts["ally_vehicles"]) + 1
			else:
				counts["enemy_vehicles"] = int(counts["enemy_vehicles"]) + 1

	counts["max_mines"] = maxi(0, int(counts["ally_soldiers"]) - MINE_SOLDIER_OFFSET)
	return counts


static func get_max_mines(state: BattleState) -> int:
	return int(get_counts(state)["max_mines"])


static func can_place(
	state: BattleState,
	tool: PlacementTool,
	soldier_role: TacticalTypes.SoldierRole = TacticalTypes.SoldierRole.RIFLEMAN
) -> Dictionary:
	if state == null:
		return {"allowed": false, "reason": "Состояние боя не инициализировано"}

	var counts: Dictionary = get_counts(state)
	match tool:
		PlacementTool.SELECT:
			return {"allowed": true, "reason": ""}
		PlacementTool.PLACE_ALLY_SOLDIER:
			var cur_as: int = int(counts["ally_soldiers"])
			if cur_as >= MAX_ALLY_SOLDIERS:
				return {
					"allowed": false,
					"reason": "Лимит отделения: максимум %d бойцов" % MAX_ALLY_SOLDIERS,
				}
			var role_limit: int = get_ally_role_limit(soldier_role)
			if role_limit <= 0:
				return {
					"allowed": false,
					"reason": "Роль «%s» не входит в штат отделения" % _short_role_label(soldier_role),
				}
			var role_counts: Dictionary[int, int] = get_ally_role_counts(state)
			var cur_role: int = role_counts.get(int(soldier_role), 0)
			if cur_role >= role_limit:
				return {
					"allowed": false,
					"reason": "Роль «%s» уже занята (%d/%d)" % [_short_role_label(soldier_role), cur_role, role_limit],
				}
			return {"allowed": true, "reason": ""}
		PlacementTool.PLACE_ALLY_BTR, PlacementTool.PLACE_ALLY_BMP, PlacementTool.PLACE_ALLY_TANK:
			var cur_av: int = int(counts["ally_vehicles"])
			if cur_av >= MAX_ALLY_VEHICLES:
				return {
					"allowed": false,
					"reason": "Лимит техники союзников: максимум %d ед." % MAX_ALLY_VEHICLES,
				}
			return {"allowed": true, "reason": ""}
		PlacementTool.PLACE_ENEMY_SOLDIER:
			var cur_es: int = int(counts["enemy_soldiers"])
			if cur_es >= MAX_ENEMY_SOLDIERS:
				return {
					"allowed": false,
					"reason": "Лимит пехоты противника: максимум %d бойцов" % MAX_ENEMY_SOLDIERS,
				}
			return {"allowed": true, "reason": ""}
		PlacementTool.PLACE_ENEMY_BTR, PlacementTool.PLACE_ENEMY_BMP, PlacementTool.PLACE_ENEMY_TANK:
			var cur_ev: int = int(counts["enemy_vehicles"])
			if cur_ev >= MAX_ENEMY_VEHICLES:
				return {
					"allowed": false,
					"reason": "Лимит техники противника: максимум %d ед." % MAX_ENEMY_VEHICLES,
				}
			return {"allowed": true, "reason": ""}
		PlacementTool.PLACE_MINE:
			var cur_mines: int = int(counts["mines"])
			var max_mines: int = int(counts["max_mines"])
			if cur_mines >= max_mines:
				if max_mines == 0:
					return {
						"allowed": false,
						"reason": "Лимит мин: 0 (нужно минимум 3 бойца в отделении: бойцы − 2)",
					}
				return {
					"allowed": false,
					"reason": "Лимит мин достигнут: %d / %d (бойцы − 2)" % [cur_mines, max_mines],
				}
			return {"allowed": true, "reason": ""}
		PlacementTool.PLACE_BARBED_WIRE:
			var cur_wires: int = int(counts["wires"])
			if cur_wires >= MAX_BARBED_WIRES:
				return {
					"allowed": false,
					"reason": "Лимит колючей проволоки: максимум %d участка" % MAX_BARBED_WIRES,
				}
			return {"allowed": true, "reason": ""}
		_:
			return {"allowed": false, "reason": "Неизвестный инструмент расстановки"}


static func try_place_entity(
	state: BattleState,
	tool: PlacementTool,
	world_pos_xz: Vector2,
	soldier_role: TacticalTypes.SoldierRole = TacticalTypes.SoldierRole.RIFLEMAN,
	ai_vs_ai_mode: bool = false,
	vehicle_variant: String = ""
) -> Dictionary:
	var check: Dictionary = can_place(state, tool, soldier_role)
	if not bool(check["allowed"]):
		return {
			"ok": false,
			"entity_id": BattleState.NO_SELECTION,
			"message": String(check["reason"]),
		}

	if tool == PlacementTool.SELECT:
		return {"ok": false, "entity_id": BattleState.NO_SELECTION, "message": ""}

	var map_size: Vector2 = state.map_size_xz if (state.map_size_xz.x > 0.0 and state.map_size_xz.y > 0.0) else Vector2(260.0, 260.0)
	var clamped_pos: Vector2 = world_pos_xz.clamp(Vector2(2.0, 2.0), map_size - Vector2(2.0, 2.0))
	if tool == PlacementTool.PLACE_ALLY_SOLDIER or tool == PlacementTool.PLACE_ENEMY_SOLDIER:
		for existing: TacticalEntityData in state.get_all_entities():
			if existing != null and existing.entity_type == TacticalTypes.EntityType.TRENCH:
				clamped_pos = TrenchGeometry.snap_world_point_to_firing_bay(clamped_pos, existing.position_xz)
				break
	var counts: Dictionary = get_counts(state)

	var entity: TacticalEntityData = TacticalEntityData.new()
	entity.position_xz = clamped_pos
	entity.is_active = true
	entity.is_detected = true

	var ally_mode: TacticalTypes.ControlMode = (
		TacticalTypes.ControlMode.AUTONOMOUS
		if ai_vs_ai_mode
		else TacticalTypes.ControlMode.MANUAL
	)

	match tool:
		PlacementTool.PLACE_ALLY_SOLDIER:
			var role: TacticalTypes.SoldierRole = soldier_role if soldier_role != TacticalTypes.SoldierRole.NONE else TacticalTypes.SoldierRole.RIFLEMAN
			entity.faction = TacticalTypes.Faction.ALLY
			entity.entity_type = TacticalTypes.EntityType.SOLDIER
			entity.soldier_role = role
			entity.control_mode = ally_mode
			if role == TacticalTypes.SoldierRole.RIFLEMAN:
				var rifle_num: int = get_ally_role_counts(state).get(int(role), 0) + 1
				entity.display_name = "Стрелок %d" % rifle_num
			else:
				entity.display_name = _full_role_label(role)
		PlacementTool.PLACE_ALLY_BTR:
			var btr_var: String = vehicle_variant if not vehicle_variant.is_empty() else "BTR-80A"
			entity.faction = TacticalTypes.Faction.ALLY
			entity.entity_type = TacticalTypes.EntityType.VEHICLE_BTR
			entity.model_variant = btr_var
			entity.soldier_role = TacticalTypes.SoldierRole.NONE
			entity.control_mode = ally_mode
			entity.display_name = get_vehicle_variant_label(btr_var, TacticalTypes.EntityType.VEHICLE_BTR)
		PlacementTool.PLACE_ALLY_BMP:
			var bmp_var: String = vehicle_variant if not vehicle_variant.is_empty() else "BMP-2"
			entity.faction = TacticalTypes.Faction.ALLY
			entity.entity_type = TacticalTypes.EntityType.VEHICLE_BMP
			entity.model_variant = bmp_var
			entity.soldier_role = TacticalTypes.SoldierRole.NONE
			entity.control_mode = ally_mode
			entity.display_name = get_vehicle_variant_label(bmp_var, TacticalTypes.EntityType.VEHICLE_BMP)
		PlacementTool.PLACE_ALLY_TANK:
			entity.faction = TacticalTypes.Faction.ALLY
			entity.entity_type = TacticalTypes.EntityType.VEHICLE_TANK
			entity.model_variant = "T-72"
			entity.soldier_role = TacticalTypes.SoldierRole.NONE
			entity.control_mode = ally_mode
			entity.display_name = "Танк Т-72Б"
		PlacementTool.PLACE_ENEMY_SOLDIER:
			var e_role: TacticalTypes.SoldierRole = soldier_role if soldier_role != TacticalTypes.SoldierRole.NONE else TacticalTypes.SoldierRole.RIFLEMAN
			entity.faction = TacticalTypes.Faction.ENEMY
			entity.entity_type = TacticalTypes.EntityType.SOLDIER
			entity.soldier_role = e_role
			entity.control_mode = TacticalTypes.ControlMode.AUTONOMOUS
			entity.display_name = "%s врага %d" % [_short_role_label(e_role), int(counts["enemy_soldiers"]) + 1]
		PlacementTool.PLACE_ENEMY_BTR:
			var ebtr_var: String = vehicle_variant if not vehicle_variant.is_empty() else "BTR-80A"
			entity.faction = TacticalTypes.Faction.ENEMY
			entity.entity_type = TacticalTypes.EntityType.VEHICLE_BTR
			entity.model_variant = ebtr_var
			entity.soldier_role = TacticalTypes.SoldierRole.NONE
			entity.control_mode = TacticalTypes.ControlMode.AUTONOMOUS
			entity.display_name = "%s противника %d" % [get_vehicle_variant_label(ebtr_var, TacticalTypes.EntityType.VEHICLE_BTR), int(counts["enemy_vehicles"]) + 1]
		PlacementTool.PLACE_ENEMY_BMP:
			var ebmp_var: String = vehicle_variant if not vehicle_variant.is_empty() else "BMP-2"
			entity.faction = TacticalTypes.Faction.ENEMY
			entity.entity_type = TacticalTypes.EntityType.VEHICLE_BMP
			entity.model_variant = ebmp_var
			entity.soldier_role = TacticalTypes.SoldierRole.NONE
			entity.control_mode = TacticalTypes.ControlMode.AUTONOMOUS
			entity.display_name = "%s противника %d" % [get_vehicle_variant_label(ebmp_var, TacticalTypes.EntityType.VEHICLE_BMP), int(counts["enemy_vehicles"]) + 1]
		PlacementTool.PLACE_ENEMY_TANK:
			entity.faction = TacticalTypes.Faction.ENEMY
			entity.entity_type = TacticalTypes.EntityType.VEHICLE_TANK
			entity.model_variant = "T-72"
			entity.soldier_role = TacticalTypes.SoldierRole.NONE
			entity.control_mode = TacticalTypes.ControlMode.AUTONOMOUS
			entity.display_name = "Танк Т-72Б противника %d" % (int(counts["enemy_vehicles"]) + 1)
		PlacementTool.PLACE_MINE:
			entity.faction = TacticalTypes.Faction.ALLY
			entity.entity_type = TacticalTypes.EntityType.MINE
			entity.soldier_role = TacticalTypes.SoldierRole.NONE
			entity.control_mode = TacticalTypes.ControlMode.MANUAL
			entity.effect_radius = MINE_EFFECT_RADIUS
			entity.display_name = "Мина %d" % (int(counts["mines"]) + 1)
		PlacementTool.PLACE_BARBED_WIRE:
			entity.faction = TacticalTypes.Faction.ALLY
			entity.entity_type = TacticalTypes.EntityType.BARBED_WIRE
			entity.soldier_role = TacticalTypes.SoldierRole.NONE
			entity.control_mode = TacticalTypes.ControlMode.MANUAL
			entity.effect_radius = BARBED_WIRE_EFFECT_RADIUS
			entity.display_name = "Колючая проволока %d" % (int(counts["wires"]) + 1)

	var new_id: int = state.add_entity(entity)
	return {
		"ok": new_id != BattleState.NO_SELECTION,
		"entity_id": new_id,
		"message": "Установлено: %s" % entity.display_name,
	}


static func auto_deploy(
	state: BattleState,
	ai_vs_ai_mode: bool = false,
	rng: RandomNumberGenerator = null
) -> String:
	if state == null:
		return ""

	var local_rng: RandomNumberGenerator = rng
	if local_rng == null:
		local_rng = RandomNumberGenerator.new()
		local_rng.randomize()

	var map_size: Vector2 = state.map_size_xz if (state.map_size_xz.x > 0.0 and state.map_size_xz.y > 0.0) else Vector2(260.0, 260.0)
	var trench_pos: Vector2 = Vector2(map_size.x * 0.5, map_size.y * 0.73)
	for entity: TacticalEntityData in state.get_all_entities():
		if entity.entity_type == TacticalTypes.EntityType.TRENCH:
			trench_pos = entity.position_xz
			break

	# Preserve player-placed allied soldiers if any exist; clear all enemies and vehicles so
	# each side gets 1 random vehicle and enemies match allied soldier count!
	var existing_ally_soldiers: int = 0
	var ids_to_remove: Array[int] = []
	for entity: TacticalEntityData in state.get_all_entities():
		if entity.entity_type == TacticalTypes.EntityType.TRENCH:
			continue
		if entity.faction == TacticalTypes.Faction.ALLY and entity.entity_type == TacticalTypes.EntityType.SOLDIER and entity.is_active:
			existing_ally_soldiers += 1
		elif entity.faction == TacticalTypes.Faction.ENEMY or is_vehicle_type(entity.entity_type):
			ids_to_remove.append(entity.id)

	for rem_id: int in ids_to_remove:
		state.remove_entity(rem_id)

	var ally_mode: TacticalTypes.ControlMode = (
		TacticalTypes.ControlMode.AUTONOMOUS
		if ai_vs_ai_mode
		else TacticalTypes.ControlMode.MANUAL
	)

	# 1 random allied vehicle from available BTR / BMP / Tank models (max 1)
	var all_variants: Array[Dictionary] = get_all_vehicle_variants()
	var ally_v_info: Dictionary = all_variants[local_rng.randi_range(0, all_variants.size() - 1)]
	var ally_vehicle_type: TacticalTypes.EntityType = ally_v_info["type"] as TacticalTypes.EntityType
	var ally_vehicle_variant: String = String(ally_v_info["variant"])
	var ally_vehicle_name: String = String(ally_v_info["label"])
	var ally_veh: TacticalEntityData = TacticalEntityData.new()
	ally_veh.faction = TacticalTypes.Faction.ALLY
	ally_veh.entity_type = ally_vehicle_type
	ally_veh.model_variant = ally_vehicle_variant
	ally_veh.soldier_role = TacticalTypes.SoldierRole.NONE
	ally_veh.control_mode = ally_mode
	ally_veh.display_name = ally_vehicle_name
	var veh_trenches: Array[Dictionary] = TrenchGeometry.get_vehicle_trench_world_positions(trench_pos)
	if not veh_trenches.is_empty():
		var chosen_vt: Dictionary = veh_trenches[local_rng.randi_range(0, veh_trenches.size() - 1)]
		ally_veh.position_xz = (chosen_vt["world_pos"] as Vector2).clamp(Vector2(18.0, 10.0), map_size - Vector2(18.0, 16.0))
	else:
		var ally_veh_x: float = clampf(trench_pos.x + local_rng.randf_range(-34.0, 34.0), 18.0, map_size.x - 18.0)
		var ally_veh_z: float = clampf(trench_pos.y + 34.0, 10.0, map_size.y - 16.0)
		ally_veh.position_xz = Vector2(ally_veh_x, ally_veh_z)
	ally_veh.is_detected = true
	ally_veh.is_active = true
	state.add_entity(ally_veh)

	# If player hasn't placed allied soldiers yet, deploy squad into the 4 dug-in firing alcoves + trench cover
	var ally_count: int = existing_ally_soldiers
	if ally_count == 0:
		var bays: PackedVector2Array = TrenchGeometry.get_firing_positions_world(trench_pos)
		var b0: Vector2 = bays[0] if bays.size() > 0 else trench_pos + Vector2(-36.5, 0.2)
		var b1: Vector2 = bays[1] if bays.size() > 1 else trench_pos + Vector2(-11.5, -3.5)
		var b2: Vector2 = bays[2] if bays.size() > 2 else trench_pos + Vector2(13.0, -1.0)
		var b3: Vector2 = bays[3] if bays.size() > 3 else trench_pos + Vector2(29.0, -6.0)
		var squad_slots: Array[Dictionary] = [
			{"role": TacticalTypes.SoldierRole.SQUAD_LEADER, "name": "Командир отделения", "pos": b1},
			{"role": TacticalTypes.SoldierRole.SENIOR_RIFLEMAN, "name": "Старший стрелок", "pos": b0},
			{"role": TacticalTypes.SoldierRole.GRENADIER, "name": "Гранатомётчик", "pos": b3},
			{"role": TacticalTypes.SoldierRole.GRENADIER_ASSISTANT, "name": "Помощник гранатомётчика", "pos": trench_pos + Vector2(33.5, -4.5)},
			{"role": TacticalTypes.SoldierRole.RIFLEMAN, "name": "Стрелок 1", "pos": b2},
			{"role": TacticalTypes.SoldierRole.RIFLEMAN, "name": "Стрелок 2", "pos": trench_pos + Vector2(-24.0, 0.5)},
			{"role": TacticalTypes.SoldierRole.SNIPER, "name": "Снайпер", "pos": trench_pos + Vector2(5.5, 6.5)},
			{"role": TacticalTypes.SoldierRole.DRIVER_MECHANIC, "name": "Механик-водитель", "pos": ally_veh.position_xz + Vector2(-4.5, 2.0)},
			{"role": TacticalTypes.SoldierRole.GUNNER_OPERATOR, "name": "Наводчик-оператор", "pos": ally_veh.position_xz + Vector2(4.5, -1.5)},
		]
		for slot: Dictionary in squad_slots:
			var s: TacticalEntityData = TacticalEntityData.new()
			s.faction = TacticalTypes.Faction.ALLY
			s.entity_type = TacticalTypes.EntityType.SOLDIER
			s.soldier_role = slot["role"] as TacticalTypes.SoldierRole
			s.display_name = String(slot["name"])
			s.control_mode = ally_mode
			s.position_xz = (slot["pos"] as Vector2).clamp(Vector2(6.0, 6.0), map_size - Vector2(6.0, 6.0))
			s.is_detected = true
			s.is_active = true
			state.add_entity(s)
		ally_count = squad_slots.size()

	# Enemy soldiers: exact match to allied count (clamped to MAX_ENEMY_SOLDIERS = 15)
	var enemy_count: int = clampi(ally_count, 1, MAX_ENEMY_SOLDIERS)
	var enemy_roles_cycle: Array[TacticalTypes.SoldierRole] = [
		TacticalTypes.SoldierRole.SQUAD_LEADER,
		TacticalTypes.SoldierRole.RIFLEMAN,
		TacticalTypes.SoldierRole.MACHINE_GUNNER,
		TacticalTypes.SoldierRole.GRENADIER,
		TacticalTypes.SoldierRole.RIFLEMAN,
		TacticalTypes.SoldierRole.SENIOR_RIFLEMAN,
		TacticalTypes.SoldierRole.SNIPER,
	]
	var spread_half_w: float = minf(map_size.x * 0.28, maxf(24.0, float(enemy_count) * 7.0))
	var base_enemy_z: float = clampf(trench_pos.y - 128.0, 26.0, maxf(30.0, trench_pos.y - 60.0))

	for i: int in range(enemy_count):
		var t: float = 0.5 if enemy_count == 1 else (float(i) / float(enemy_count - 1))
		var ex: float = clampf(
			trench_pos.x + lerpf(-spread_half_w, spread_half_w, t) + local_rng.randf_range(-4.0, 4.0),
			14.0,
			map_size.x - 14.0
		)
		var ez: float = clampf(base_enemy_z + local_rng.randf_range(-10.0, 12.0), 20.0, map_size.y - 20.0)
		var erole: TacticalTypes.SoldierRole = enemy_roles_cycle[i % enemy_roles_cycle.size()]
		var enemy: TacticalEntityData = TacticalEntityData.new()
		enemy.faction = TacticalTypes.Faction.ENEMY
		enemy.entity_type = TacticalTypes.EntityType.SOLDIER
		enemy.soldier_role = erole
		enemy.control_mode = TacticalTypes.ControlMode.AUTONOMOUS
		enemy.display_name = "%s врага %d" % [_short_role_label(erole), i + 1]
		enemy.position_xz = Vector2(ex, ez)
		enemy.is_detected = (i % 3 != 2)
		enemy.is_active = true
		state.add_entity(enemy)

	# 1 random enemy vehicle from all available models (BTR-80A, BTR-50PK, BTR-152, BRDM-2, BMP-2, BMP-3, T-72B)
	var enemy_v_info: Dictionary = all_variants[local_rng.randi_range(0, all_variants.size() - 1)]
	var enemy_veh_type: TacticalTypes.EntityType = enemy_v_info["type"] as TacticalTypes.EntityType
	var enemy_veh_variant: String = String(enemy_v_info["variant"])
	var enemy_veh_name: String = "%s противника" % String(enemy_v_info["label"])

	var enemy_veh: TacticalEntityData = TacticalEntityData.new()
	enemy_veh.faction = TacticalTypes.Faction.ENEMY
	enemy_veh.entity_type = enemy_veh_type
	enemy_veh.model_variant = enemy_veh_variant
	enemy_veh.soldier_role = TacticalTypes.SoldierRole.NONE
	enemy_veh.control_mode = TacticalTypes.ControlMode.AUTONOMOUS
	enemy_veh.display_name = enemy_veh_name
	var enemy_veh_x: float = clampf(trench_pos.x + local_rng.randf_range(-36.0, 36.0), 20.0, map_size.x - 20.0)
	var enemy_veh_z: float = clampf(base_enemy_z - 12.0, 18.0, map_size.y - 20.0)
	enemy_veh.position_xz = Vector2(enemy_veh_x, enemy_veh_z)
	enemy_veh.is_detected = true
	enemy_veh.is_active = true
	state.add_entity(enemy_veh)

	return "Авторасстановка: %d vs %d · Наши: %s · Враг: %s" % [
		ally_count,
		enemy_count,
		ally_vehicle_name,
		enemy_veh_name,
	]


static func _full_role_label(role: TacticalTypes.SoldierRole) -> String:
	match role:
		TacticalTypes.SoldierRole.SQUAD_LEADER:
			return "Командир отделения"
		TacticalTypes.SoldierRole.SENIOR_RIFLEMAN:
			return "Старший стрелок"
		TacticalTypes.SoldierRole.GRENADIER:
			return "Гранатомётчик"
		TacticalTypes.SoldierRole.GRENADIER_ASSISTANT:
			return "Помощник гранатомётчика"
		TacticalTypes.SoldierRole.MACHINE_GUNNER:
			return "Пулемётчик"
		TacticalTypes.SoldierRole.DRIVER_MECHANIC:
			return "Механик-водитель"
		TacticalTypes.SoldierRole.GUNNER_OPERATOR:
			return "Наводчик-оператор"
		TacticalTypes.SoldierRole.SNIPER:
			return "Снайпер"
		_:
			return "Стрелок"


static func _short_role_label(role: TacticalTypes.SoldierRole) -> String:
	match role:
		TacticalTypes.SoldierRole.SQUAD_LEADER:
			return "Командир"
		TacticalTypes.SoldierRole.SENIOR_RIFLEMAN:
			return "Ст. стрелок"
		TacticalTypes.SoldierRole.GRENADIER:
			return "Гранатомётчик"
		TacticalTypes.SoldierRole.GRENADIER_ASSISTANT:
			return "Пом. гранатомётчика"
		TacticalTypes.SoldierRole.MACHINE_GUNNER:
			return "Пулемётчик"
		TacticalTypes.SoldierRole.DRIVER_MECHANIC:
			return "Мех.-водитель"
		TacticalTypes.SoldierRole.GUNNER_OPERATOR:
			return "Наводчик-оператор"
		TacticalTypes.SoldierRole.SNIPER:
			return "Снайпер"
		_:
			return "Стрелок"
