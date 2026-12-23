class_name World3DView
extends Node3D

const LAYER_GROUND: int = 1
const LAYER_UNITS: int = 2
const LAYER_TRENCHES: int = 4
const RAY_LENGTH: float = 500.0
const GRID_STEP_METERS: float = 10.0
const MAX_ACTIVE_TRACERS: int = 48
const TRACER_LIFETIME: float = 0.18
const HIT_FLASH_LIFETIME: float = 0.11

const SCENE_SOLDIER: PackedScene = preload("res://scenes/units/soldier.tscn")
const SCENE_BTR: PackedScene = preload("res://scenes/units/btr.tscn")
const SCENE_BMP: PackedScene = preload("res://scenes/units/bmp.tscn")
const SCENE_TANK: PackedScene = preload("res://scenes/units/tank.tscn")
const SCENE_TRENCH: PackedScene = preload("res://scenes/props/trench.tscn")
const SCENE_BARBED_WIRE: PackedScene = preload("res://scenes/props/barbed_wire.tscn")
const SCENE_MINE: PackedScene = preload("res://scenes/props/mine.tscn")

signal placement_feedback(message: String)

@onready var terrain_field: TerrainField3D = $TerrainField
@onready var ground_collision: CollisionShape3D = $Ground/GroundCollision
@onready var grid_lines_instance: MeshInstance3D = $Ground/GridLines
@onready var environment_props: EnvironmentProps3D = $EnvironmentProps
@onready var entities_root: Node3D = $EntitiesRoot
@onready var destinations_mesh_instance: MeshInstance3D = $DestinationsMesh
@onready var rts_camera: RtsCamera = $RtsCamera

var show_undetected: bool = false
var interaction_mode: MinimapView.InteractionMode = MinimapView.InteractionMode.SELECT
var placement_tool: DeploymentRules.PlacementTool = DeploymentRules.PlacementTool.SELECT
var placement_role: TacticalTypes.SoldierRole = TacticalTypes.SoldierRole.RIFLEMAN
var placement_vehicle_variant: String = ""

var _battle_state: BattleState = null
var _simulation: TacticalSimulation = null
var _entity_views: Dictionary[int, TacticalEntityView3D] = {}
var _tracers_root: Node3D = null
var _active_tracers: Array[Dictionary] = []
var _tracer_rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_tracer_rng.randomize()
	_tracers_root = Node3D.new()
	_tracers_root.name = "TracersRoot"
	add_child(_tracers_root)
	_rebuild_ground(Vector2(260.0, 260.0), Vector2(130.0, 190.0))


func _process(delta: float) -> void:
	_update_active_tracers(delta)

	if _battle_state == null or _simulation == null:
		return
	var sim_running: bool = _simulation.is_running
	for entity: TacticalEntityData in _battle_state.get_all_entities():
		var view: TacticalEntityView3D = _entity_views.get(entity.id, null)
		if view == null or not is_instance_valid(view) or not view.visible:
			continue
		if not entity.is_active:
			if entity.entity_type == TacticalTypes.EntityType.SOLDIER:
				view.step_soldier_animation(delta, TacticalSimulation.AiState.IDLE, sim_running, false, false)
			continue
		if VehicleProfiles.is_vehicle(entity.entity_type):
			var half_ext: Vector2 = _get_vehicle_footprint_half_extents(entity)
			view.update_terrain_slope(terrain_field, entity.position_xz, half_ext.x, half_ext.y, delta)
			var aim_dir: Vector2 = _simulation.get_vehicle_aim_direction(entity.id)
			view.set_aim_direction(aim_dir, delta)
		elif entity.entity_type == TacticalTypes.EntityType.SOLDIER:
			var ai_state: TacticalSimulation.AiState = _simulation.get_ai_state(entity.id)
			var combat_target_id: int = _simulation.get_combat_target_id(entity.id)
			var is_aiming: bool = (
				ai_state == TacticalSimulation.AiState.ENGAGING
				or combat_target_id != BattleState.NO_SELECTION
			)
			if combat_target_id != BattleState.NO_SELECTION:
				if ai_state != TacticalSimulation.AiState.MOVING and ai_state != TacticalSimulation.AiState.ADVANCE:
					var target_entity: TacticalEntityData = _battle_state.get_entity(combat_target_id)
					if target_entity != null and target_entity.is_active:
						view.face_direction_xz(target_entity.position_xz - entity.position_xz)
			view.step_soldier_animation(delta, ai_state, sim_running, true, is_aiming)


func bind_battle_state(state: BattleState) -> void:
	if _battle_state != null:
		_disconnect_battle_state(_battle_state)

	_battle_state = state
	if _battle_state != null:
		_battle_state.scenario_loaded.connect(_on_scenario_loaded)
		_battle_state.entity_added.connect(_on_entity_added)
		_battle_state.entity_updated.connect(_on_entity_updated)
		_battle_state.entity_removed.connect(_on_entity_removed)
		_battle_state.selection_changed.connect(_on_selection_changed)

	_rebuild_all_entities()


func bind_simulation(simulation: TacticalSimulation) -> void:
	if _simulation != null:
		if _simulation.running_changed.is_connected(_on_simulation_running_changed):
			_simulation.running_changed.disconnect(_on_simulation_running_changed)
		if _simulation.shot_fired.is_connected(_on_shot_fired):
			_simulation.shot_fired.disconnect(_on_shot_fired)

	_simulation = simulation
	if _simulation != null:
		_simulation.running_changed.connect(_on_simulation_running_changed)
		_simulation.shot_fired.connect(_on_shot_fired)

	_refresh_all_animations()


func set_show_undetected(enabled: bool) -> void:
	if show_undetected == enabled:
		return
	show_undetected = enabled
	_refresh_all_entity_views()
	_rebuild_destinations_mesh()


func set_interaction_mode(mode: MinimapView.InteractionMode) -> void:
	if interaction_mode == mode:
		return
	interaction_mode = mode
	match mode:
		MinimapView.InteractionMode.PLACE_MINE:
			placement_tool = DeploymentRules.PlacementTool.PLACE_MINE
		MinimapView.InteractionMode.PLACE_BARBED_WIRE:
			placement_tool = DeploymentRules.PlacementTool.PLACE_BARBED_WIRE
		_:
			placement_tool = DeploymentRules.PlacementTool.SELECT
	_refresh_all_entity_views()


func set_placement_tool(
	tool: DeploymentRules.PlacementTool,
	role: TacticalTypes.SoldierRole = TacticalTypes.SoldierRole.RIFLEMAN,
	vehicle_variant: String = ""
) -> void:
	placement_tool = tool
	placement_role = role
	placement_vehicle_variant = vehicle_variant
	match tool:
		DeploymentRules.PlacementTool.PLACE_MINE:
			interaction_mode = MinimapView.InteractionMode.PLACE_MINE
		DeploymentRules.PlacementTool.PLACE_BARBED_WIRE:
			interaction_mode = MinimapView.InteractionMode.PLACE_BARBED_WIRE
		_:
			interaction_mode = MinimapView.InteractionMode.SELECT
	_refresh_all_entity_views()


func get_entity_view(entity_id: int) -> TacticalEntityView3D:
	return _entity_views.get(entity_id, null)


func get_entity_view_count() -> int:
	return _entity_views.size()


func _unhandled_input(event: InputEvent) -> void:
	if _battle_state == null:
		return
	if not (event is InputEventMouseButton):
		return

	var mouse_event: InputEventMouseButton = event as InputEventMouseButton
	if not mouse_event.pressed:
		return

	if mouse_event.button_index == MOUSE_BUTTON_LEFT:
		_handle_left_click(mouse_event.position)
	elif mouse_event.button_index == MOUSE_BUTTON_RIGHT:
		_handle_right_click(mouse_event.position)


func _handle_left_click(screen_pos: Vector2) -> void:
	if placement_tool == DeploymentRules.PlacementTool.SELECT:
		var hit_id: int = _raycast_entity_id(screen_pos)
		if hit_id != BattleState.NO_SELECTION:
			_battle_state.select_entity(hit_id)
		else:
			var ground_hit: Dictionary = _raycast_ground(screen_pos)
			if not ground_hit.is_empty():
				_battle_state.clear_selection()
		return

	var ground_hit: Dictionary = _raycast_ground(screen_pos)
	if ground_hit.is_empty():
		return

	var hit_point: Vector3 = ground_hit["position"] as Vector3
	var map_size: Vector2 = _get_map_size_xz()
	var world_pos: Vector2 = Vector2(hit_point.x, hit_point.z).clamp(Vector2.ZERO, map_size)
	var is_ai_vs_ai: bool = (
		_simulation != null
		and _simulation.simulation_mode == TacticalSimulation.SimulationMode.AI_VS_AI
	)
	var result: Dictionary = DeploymentRules.try_place_entity(
		_battle_state,
		placement_tool,
		world_pos,
		placement_role,
		is_ai_vs_ai,
		placement_vehicle_variant
	)
	var msg: String = String(result["message"])
	if not msg.is_empty():
		placement_feedback.emit(msg)


func _handle_right_click(screen_pos: Vector2) -> void:
	if placement_tool != DeploymentRules.PlacementTool.SELECT:
		_try_remove_entity_at_screen_pos(screen_pos)
		return

	var selected: TacticalEntityData = _battle_state.get_entity(_battle_state.selected_entity_id)
	if selected == null or not selected.is_active or not _is_commandable_ally(selected):
		if _simulation == null or not _simulation.is_running:
			_try_remove_entity_at_screen_pos(screen_pos)
		return

	var ground_hit: Dictionary = _raycast_ground(screen_pos)
	if ground_hit.is_empty():
		return

	var hit_point: Vector3 = ground_hit["position"] as Vector3
	var map_size: Vector2 = _get_map_size_xz()
	var target_xz: Vector2 = Vector2(hit_point.x, hit_point.z).clamp(Vector2.ZERO, map_size)
	if selected.entity_type == TacticalTypes.EntityType.SOLDIER and terrain_field != null:
		target_xz = TrenchGeometry.snap_world_point_to_firing_bay(target_xz, terrain_field.get_trench_pos_xz())
	_battle_state.set_destination(selected.id, target_xz)


func _try_remove_entity_at_screen_pos(screen_pos: Vector2) -> bool:
	var target_id: int = _raycast_removable_entity_id(screen_pos)
	if target_id == BattleState.NO_SELECTION:
		return false

	var entity: TacticalEntityData = _battle_state.get_entity(target_id)
	if entity == null or entity.entity_type == TacticalTypes.EntityType.TRENCH:
		return false

	var removed_name: String = entity.display_name
	if _battle_state.remove_entity(entity.id):
		placement_feedback.emit("Удалено: %s" % removed_name)
		return true
	return false


func _raycast_removable_entity_id(screen_pos: Vector2) -> int:
	var cam: Camera3D = rts_camera.get_camera()
	if cam == null:
		return BattleState.NO_SELECTION

	var ray_origin: Vector3 = cam.project_ray_origin(screen_pos)
	var ray_end: Vector3 = ray_origin + cam.project_ray_normal(screen_pos) * RAY_LENGTH
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state

	# Priority 1: Direct hitbox raycast on units, vehicles, mines, barbed wire (layer 2)
	var unit_hit: Dictionary = _raycast_areas(space_state, ray_origin, ray_end, LAYER_UNITS)
	if not unit_hit.is_empty():
		var hit_id: int = _extract_entity_id(unit_hit)
		var hit_entity: TacticalEntityData = _battle_state.get_entity(hit_id)
		if hit_entity != null and hit_entity.entity_type != TacticalTypes.EntityType.TRENCH:
			return hit_id

	# Priority 2: Ground proximity fallback (helps remove small mines/wire easily from 55m drone altitude)
	var ground_hit: Dictionary = _raycast_ground(screen_pos)
	if ground_hit.is_empty():
		return BattleState.NO_SELECTION

	var hit_point: Vector3 = ground_hit["position"] as Vector3
	var click_xz: Vector2 = Vector2(hit_point.x, hit_point.z)
	var best_id: int = BattleState.NO_SELECTION
	var best_dist: float = 4.5
	for entity: TacticalEntityData in _battle_state.get_all_entities():
		if entity == null or entity.entity_type == TacticalTypes.EntityType.TRENCH:
			continue
		var is_hidden_enemy: bool = (
			entity.faction == TacticalTypes.Faction.ENEMY
			and not entity.is_detected
			and not show_undetected
		)
		if is_hidden_enemy:
			continue
		var dist: float = entity.position_xz.distance_to(click_xz)
		if dist < best_dist:
			best_dist = dist
			best_id = entity.id

	return best_id


func _raycast_entity_id(screen_pos: Vector2) -> int:
	var cam: Camera3D = rts_camera.get_camera()
	if cam == null:
		return BattleState.NO_SELECTION

	var ray_origin: Vector3 = cam.project_ray_origin(screen_pos)
	var ray_end: Vector3 = ray_origin + cam.project_ray_normal(screen_pos) * RAY_LENGTH
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state

	# Priority 1: Soldiers, vehicles, mines, barbed wire (layer 2)
	var unit_hit: Dictionary = _raycast_areas(space_state, ray_origin, ray_end, LAYER_UNITS)
	if not unit_hit.is_empty():
		return _extract_entity_id(unit_hit)

	# Priority 2: Trenches (layer 4) so soldiers inside trenches are never blocked
	var trench_hit: Dictionary = _raycast_areas(space_state, ray_origin, ray_end, LAYER_TRENCHES)
	if not trench_hit.is_empty():
		return _extract_entity_id(trench_hit)

	return BattleState.NO_SELECTION


func _raycast_areas(
	space_state: PhysicsDirectSpaceState3D,
	ray_origin: Vector3,
	ray_end: Vector3,
	mask: int
) -> Dictionary:
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(ray_origin, ray_end, mask)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	return space_state.intersect_ray(query)


func _raycast_ground(screen_pos: Vector2) -> Dictionary:
	var cam: Camera3D = rts_camera.get_camera()
	if cam == null:
		return {}

	var ray_origin: Vector3 = cam.project_ray_origin(screen_pos)
	var ray_end: Vector3 = ray_origin + cam.project_ray_normal(screen_pos) * RAY_LENGTH
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(ray_origin, ray_end, LAYER_GROUND)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return space_state.intersect_ray(query)


func _extract_entity_id(hit_result: Dictionary) -> int:
	var collider: Object = hit_result.get("collider", null) as Object
	if collider == null:
		return BattleState.NO_SELECTION
	if collider.has_meta("entity_id"):
		return int(collider.get_meta("entity_id"))
	if collider is Node:
		var parent_node: Node = (collider as Node).get_parent()
		if parent_node is TacticalEntityView3D:
			return (parent_node as TacticalEntityView3D).entity_id
	return BattleState.NO_SELECTION


func _rebuild_all_entities() -> void:
	_clear_active_tracers()
	for view: TacticalEntityView3D in _entity_views.values():
		if is_instance_valid(view):
			view.queue_free()
	_entity_views.clear()

	if _battle_state == null:
		_rebuild_destinations_mesh()
		return

	var map_size: Vector2 = _get_map_size_xz()
	var trench_pos: Vector2 = map_size * 0.5
	var blocked_points: Array[Vector2] = []
	for entity: TacticalEntityData in _battle_state.get_all_entities():
		if entity.entity_type == TacticalTypes.EntityType.TRENCH:
			trench_pos = entity.position_xz
		else:
			blocked_points.append(entity.position_xz)

	_rebuild_ground(map_size, trench_pos)
	rts_camera.set_map_bounds(map_size)

	for entity: TacticalEntityData in _battle_state.get_all_entities():
		_spawn_entity_view(entity)

	if environment_props != null:
		environment_props.rebuild_environment(map_size, trench_pos, blocked_points, terrain_field)

	_rebuild_destinations_mesh()


func _spawn_entity_view(entity: TacticalEntityData) -> void:
	if entity == null:
		return
	if _entity_views.has(entity.id):
		_update_single_view(entity)
		return

	var prefab: PackedScene = _get_prefab_for_type(entity.entity_type)
	if prefab == null:
		return

	var view: TacticalEntityView3D = prefab.instantiate() as TacticalEntityView3D
	if view == null:
		return

	view.name = "Entity_%d" % entity.id
	entities_root.add_child(view)
	_entity_views[entity.id] = view
	_update_single_view(entity)


func _update_single_view(entity: TacticalEntityData) -> void:
	var view: TacticalEntityView3D = _entity_views.get(entity.id, null)
	if view == null or not is_instance_valid(view):
		return

	var is_selected: bool = _battle_state != null and _battle_state.selected_entity_id == entity.id
	var show_radius: bool = _should_show_effect_radii()
	var surface_y: float = _sample_surface_y(entity.position_xz)
	view.apply_data(entity, is_selected, show_undetected, show_radius, surface_y)
	var was_slope_init: bool = view.has_terrain_slope_initialized()
	if VehicleProfiles.is_vehicle(entity.entity_type):
		var half_ext: Vector2 = _get_vehicle_footprint_half_extents(entity)
		var slope_dt: float = -1.0 if not was_slope_init else 0.016
		view.update_terrain_slope(terrain_field, entity.position_xz, half_ext.x, half_ext.y, slope_dt)
	if _simulation != null and VehicleProfiles.is_vehicle(entity.entity_type) and entity.is_active and not was_slope_init:
		view.set_aim_direction(_simulation.get_vehicle_aim_direction(entity.id), -1.0)
	_update_single_animation(view, entity)


func _get_vehicle_footprint_half_extents(entity: TacticalEntityData) -> Vector2:
	var v_len: float = DeploymentRules.get_vehicle_variant_length(entity.model_variant)
	if v_len <= 0.0:
		v_len = 7.4 if entity.entity_type == TacticalTypes.EntityType.VEHICLE_TANK else 6.8
	# Use track/wheel contact span (~70% of hull length, ~1.4m half width)
	return Vector2(clampf(v_len * 0.34, 1.8, 3.0), 1.35)


func _update_single_animation(view: TacticalEntityView3D, entity: TacticalEntityData) -> void:
	var ai_state: TacticalSimulation.AiState = TacticalSimulation.AiState.IDLE
	var sim_running: bool = false
	if _simulation != null:
		ai_state = _simulation.get_ai_state(entity.id)
		sim_running = _simulation.is_running
	view.update_animation(ai_state, sim_running, entity.is_active)


func _refresh_all_animations() -> void:
	if _battle_state == null:
		return
	for entity: TacticalEntityData in _battle_state.get_all_entities():
		var view: TacticalEntityView3D = _entity_views.get(entity.id, null)
		if view != null and is_instance_valid(view):
			_update_single_animation(view, entity)


func _refresh_all_entity_views() -> void:
	if _battle_state == null:
		return
	for entity: TacticalEntityData in _battle_state.get_all_entities():
		_update_single_view(entity)


func _rebuild_ground(map_size: Vector2, trench_pos: Vector2) -> void:
	if terrain_field != null:
		terrain_field.rebuild_terrain(map_size, trench_pos, ground_collision)
	if rts_camera != null:
		rts_camera.set_terrain_field(terrain_field)
	_rebuild_grid_lines(map_size)


func _sample_surface_y(pos_xz: Vector2) -> float:
	if terrain_field != null:
		return terrain_field.get_surface_y(pos_xz.x, pos_xz.y)
	return 0.0


func _rebuild_grid_lines(map_size: Vector2) -> void:
	var vertices: PackedVector3Array = PackedVector3Array()
	var step: float = 20.0 if maxf(map_size.x, map_size.y) >= 150.0 else GRID_STEP_METERS
	var sample_step: float = 6.0

	var x: float = 0.0
	while x <= map_size.x + 0.001:
		var z_cur: float = 0.0
		while z_cur < map_size.y - 0.001:
			var z_next: float = minf(z_cur + sample_step, map_size.y)
			var y0: float = _sample_surface_y(Vector2(x, z_cur)) + 0.09
			var y1: float = _sample_surface_y(Vector2(x, z_next)) + 0.09
			vertices.append(Vector3(x, y0, z_cur))
			vertices.append(Vector3(x, y1, z_next))
			z_cur = z_next
		x += step

	var z: float = 0.0
	while z <= map_size.y + 0.001:
		var x_cur: float = 0.0
		while x_cur < map_size.x - 0.001:
			var x_next: float = minf(x_cur + sample_step, map_size.x)
			var y0: float = _sample_surface_y(Vector2(x_cur, z)) + 0.09
			var y1: float = _sample_surface_y(Vector2(x_next, z)) + 0.09
			vertices.append(Vector3(x_cur, y0, z))
			vertices.append(Vector3(x_next, y1, z))
			x_cur = x_next
		z += step

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices

	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	grid_lines_instance.mesh = mesh


func _rebuild_destinations_mesh() -> void:
	if _battle_state == null:
		destinations_mesh_instance.mesh = null
		return

	var vertices: PackedVector3Array = PackedVector3Array()
	var marker_size: float = 1.0

	for entity: TacticalEntityData in _battle_state.get_all_entities():
		if not entity.has_destination:
			continue
		if entity.faction == TacticalTypes.Faction.ENEMY and not entity.is_detected and not show_undetected:
			continue

		var dist: float = entity.position_xz.distance_to(entity.destination_xz)
		var segs: int = maxi(1, int(ceil(dist / 5.0)))
		for s: int in range(segs):
			var p0: Vector2 = entity.position_xz.lerp(entity.destination_xz, float(s) / float(segs))
			var p1: Vector2 = entity.position_xz.lerp(entity.destination_xz, float(s + 1) / float(segs))
			vertices.append(Vector3(p0.x, _sample_surface_y(p0) + 0.20, p0.y))
			vertices.append(Vector3(p1.x, _sample_surface_y(p1) + 0.20, p1.y))

		var end_y: float = _sample_surface_y(entity.destination_xz) + 0.22
		var end_pos: Vector3 = Vector3(entity.destination_xz.x, end_y, entity.destination_xz.y)
		vertices.append(end_pos + Vector3(-marker_size, 0.0, -marker_size))
		vertices.append(end_pos + Vector3(marker_size, 0.0, marker_size))
		vertices.append(end_pos + Vector3(-marker_size, 0.0, marker_size))
		vertices.append(end_pos + Vector3(marker_size, 0.0, -marker_size))

	# Draw subtle ground aim vector for the currently selected active vehicle
	if _simulation != null and _battle_state.selected_entity_id != BattleState.NO_SELECTION:
		var selected: TacticalEntityData = _battle_state.get_entity(_battle_state.selected_entity_id)
		if selected != null and selected.is_active and VehicleProfiles.is_vehicle(selected.entity_type):
			var is_visible_sel: bool = not (
				selected.faction == TacticalTypes.Faction.ENEMY
				and not selected.is_detected
				and not show_undetected
			)
			if is_visible_sel:
				var aim_dir: Vector2 = _simulation.get_vehicle_aim_direction(selected.id)
				if aim_dir.length_squared() > 0.0001:
					var norm_aim: Vector2 = aim_dir.normalized()
					var aim_len: float = 12.0
					var p_start: Vector2 = selected.position_xz
					var p_end: Vector2 = selected.position_xz + norm_aim * aim_len
					var y_start: float = _sample_surface_y(p_start) + 0.28
					var y_end: float = _sample_surface_y(p_end) + 0.28
					vertices.append(Vector3(p_start.x, y_start, p_start.y))
					vertices.append(Vector3(p_end.x, y_end, p_end.y))
					var perp: Vector2 = Vector2(-norm_aim.y, norm_aim.x)
					var p_left: Vector2 = p_end - norm_aim * 1.6 + perp * 0.9
					var p_right: Vector2 = p_end - norm_aim * 1.6 - perp * 0.9
					vertices.append(Vector3(p_end.x, y_end, p_end.y))
					vertices.append(Vector3(p_left.x, _sample_surface_y(p_left) + 0.28, p_left.y))
					vertices.append(Vector3(p_end.x, y_end, p_end.y))
					vertices.append(Vector3(p_right.x, _sample_surface_y(p_right) + 0.28, p_right.y))

	if vertices.is_empty():
		destinations_mesh_instance.mesh = null
		return

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices

	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	destinations_mesh_instance.mesh = mesh


func _get_prefab_for_type(entity_type: TacticalTypes.EntityType) -> PackedScene:
	match entity_type:
		TacticalTypes.EntityType.SOLDIER:
			return SCENE_SOLDIER
		TacticalTypes.EntityType.VEHICLE_BTR:
			return SCENE_BTR
		TacticalTypes.EntityType.VEHICLE_BMP:
			return SCENE_BMP
		TacticalTypes.EntityType.VEHICLE_TANK:
			return SCENE_TANK
		TacticalTypes.EntityType.TRENCH:
			return SCENE_TRENCH
		TacticalTypes.EntityType.BARBED_WIRE:
			return SCENE_BARBED_WIRE
		TacticalTypes.EntityType.MINE:
			return SCENE_MINE
		_:
			return null


func _should_show_effect_radii() -> bool:
	return (
		interaction_mode == MinimapView.InteractionMode.PLACE_MINE
		or interaction_mode == MinimapView.InteractionMode.PLACE_BARBED_WIRE
	)


func _is_commandable_ally(entity: TacticalEntityData) -> bool:
	if entity.faction != TacticalTypes.Faction.ALLY:
		return false
	return entity.entity_type == TacticalTypes.EntityType.SOLDIER or DeploymentRules.is_vehicle_type(entity.entity_type)


func _get_map_size_xz() -> Vector2:
	if _battle_state != null and _battle_state.map_size_xz.x > 0.0 and _battle_state.map_size_xz.y > 0.0:
		return _battle_state.map_size_xz
	return Vector2(100.0, 100.0)


func _disconnect_battle_state(state: BattleState) -> void:
	if state.scenario_loaded.is_connected(_on_scenario_loaded):
		state.scenario_loaded.disconnect(_on_scenario_loaded)
	if state.entity_added.is_connected(_on_entity_added):
		state.entity_added.disconnect(_on_entity_added)
	if state.entity_updated.is_connected(_on_entity_updated):
		state.entity_updated.disconnect(_on_entity_updated)
	if state.entity_removed.is_connected(_on_entity_removed):
		state.entity_removed.disconnect(_on_entity_removed)
	if state.selection_changed.is_connected(_on_selection_changed):
		state.selection_changed.disconnect(_on_selection_changed)


func _on_scenario_loaded() -> void:
	_rebuild_all_entities()


func _on_entity_added(entity: TacticalEntityData) -> void:
	_spawn_entity_view(entity)
	_rebuild_destinations_mesh()


func _on_entity_updated(entity: TacticalEntityData) -> void:
	_update_single_view(entity)
	_rebuild_destinations_mesh()


func _on_entity_removed(entity_id: int) -> void:
	var view: TacticalEntityView3D = _entity_views.get(entity_id, null)
	if view != null:
		_entity_views.erase(entity_id)
		if is_instance_valid(view):
			view.queue_free()
	_rebuild_destinations_mesh()


func _on_selection_changed(_selected_id: int) -> void:
	_refresh_all_entity_views()
	_rebuild_destinations_mesh()


func _on_simulation_running_changed(_running: bool) -> void:
	_refresh_all_animations()


func _on_shot_fired(
	attacker_id: int,
	target_id: int,
	from_xz: Vector2,
	to_xz: Vector2,
	weapon_kind: int,
	hit: bool,
	_damage: float
) -> void:
	if _battle_state == null or _tracers_root == null:
		return

	var attacker: TacticalEntityData = _battle_state.get_entity(attacker_id)
	var target: TacticalEntityData = _battle_state.get_entity(target_id)
	var dir_xz: Vector2 = to_xz - from_xz

	var attacker_view: TacticalEntityView3D = _entity_views.get(attacker_id, null)
	if attacker_view != null and is_instance_valid(attacker_view) and attacker != null and dir_xz.length_squared() > 0.0001:
		if VehicleProfiles.is_vehicle(attacker.entity_type):
			attacker_view.set_aim_direction(dir_xz, -1.0)
		else:
			attacker_view.face_direction_xz(dir_xz)
			attacker_view.trigger_shot_animation()

	var from_y: float = _sample_surface_y(from_xz) + (2.1 if (attacker != null and VehicleProfiles.is_vehicle(attacker.entity_type)) else 1.35)
	var to_end_xz: Vector2 = to_xz
	if not hit and dir_xz.length_squared() > 0.01:
		var perp: Vector2 = Vector2(-dir_xz.y, dir_xz.x).normalized()
		var miss_side: float = _tracer_rng.randf_range(0.8, 1.8) * (1.0 if _tracer_rng.randf() > 0.5 else -1.0)
		to_end_xz = to_xz + perp * miss_side

	var to_y: float = _sample_surface_y(to_end_xz) + (1.35 if (target != null and VehicleProfiles.is_vehicle(target.entity_type)) else 1.15)
	var from_3d: Vector3 = Vector3(from_xz.x, from_y, from_xz.y)
	var to_3d: Vector3 = Vector3(to_end_xz.x, to_y, to_end_xz.y)
	var kind_enum: WeaponProfiles.WeaponKind = weapon_kind as WeaponProfiles.WeaponKind
	var color: Color = WeaponProfiles.get_tracer_color_for_kind(kind_enum)
	var is_heavy: bool = (
		kind_enum == WeaponProfiles.WeaponKind.RPG
		or kind_enum == WeaponProfiles.WeaponKind.AUTOCANNON_BTR
		or kind_enum == WeaponProfiles.WeaponKind.AUTOCANNON_BMP
		or kind_enum == WeaponProfiles.WeaponKind.TANK_CANNON
	)

	_spawn_tracer_beam(from_3d, to_3d, color, 0.11 if is_heavy else 0.06, TRACER_LIFETIME)
	if hit:
		_spawn_hit_flash(to_3d, color, 0.72 if is_heavy else 0.36, HIT_FLASH_LIFETIME)


func _spawn_tracer_beam(from_3d: Vector3, to_3d: Vector3, color: Color, thickness: float, lifetime: float) -> void:
	var seg_len: float = from_3d.distance_to(to_3d)
	if seg_len <= 0.05:
		return

	_enforce_tracer_limit()

	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3(thickness, thickness, seg_len)

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color

	var inst: MeshInstance3D = MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tracers_root.add_child(inst)

	var mid: Vector3 = (from_3d + to_3d) * 0.5
	inst.global_position = mid
	var up_vec: Vector3 = Vector3.UP if absf((to_3d - from_3d).normalized().y) < 0.98 else Vector3.RIGHT
	inst.look_at(to_3d, up_vec)

	_active_tracers.append({
		"node": inst,
		"material": mat,
		"base_color": color,
		"ttl": lifetime,
		"max_ttl": lifetime,
	})


func _spawn_hit_flash(pos_3d: Vector3, color: Color, box_size: float, lifetime: float) -> void:
	_enforce_tracer_limit()

	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3(box_size, box_size, box_size)

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.92, 0.55, 0.95) if color.a > 0.0 else color

	var inst: MeshInstance3D = MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tracers_root.add_child(inst)
	inst.global_position = pos_3d

	_active_tracers.append({
		"node": inst,
		"material": mat,
		"base_color": mat.albedo_color,
		"ttl": lifetime,
		"max_ttl": lifetime,
	})


func _enforce_tracer_limit() -> void:
	while _active_tracers.size() >= MAX_ACTIVE_TRACERS:
		var oldest: Dictionary = _active_tracers[0]
		_active_tracers.remove_at(0)
		var old_node: Node3D = oldest["node"] as Node3D
		if old_node != null and is_instance_valid(old_node):
			old_node.queue_free()


func _update_active_tracers(delta: float) -> void:
	if _active_tracers.is_empty():
		return
	var idx: int = _active_tracers.size() - 1
	while idx >= 0:
		var entry: Dictionary = _active_tracers[idx]
		var ttl: float = float(entry["ttl"]) - delta
		if ttl <= 0.0:
			var node_ref: Node3D = entry["node"] as Node3D
			if node_ref != null and is_instance_valid(node_ref):
				node_ref.queue_free()
			_active_tracers.remove_at(idx)
		else:
			entry["ttl"] = ttl
			var max_ttl: float = maxf(float(entry["max_ttl"]), 0.001)
			var mat: StandardMaterial3D = entry["material"] as StandardMaterial3D
			var base_col: Color = entry["base_color"] as Color
			if mat != null:
				mat.albedo_color = Color(base_col.r, base_col.g, base_col.b, base_col.a * clampf(ttl / max_ttl, 0.0, 1.0))
		idx -= 1


func _clear_active_tracers() -> void:
	for entry: Dictionary in _active_tracers:
		var node_ref: Node3D = entry["node"] as Node3D
		if node_ref != null and is_instance_valid(node_ref):
			node_ref.queue_free()
	_active_tracers.clear()
