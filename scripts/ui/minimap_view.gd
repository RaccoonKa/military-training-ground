class_name MinimapView
extends Control

enum InteractionMode {
	SELECT,
	PLACE_MINE,
	PLACE_BARBED_WIRE,
}

const RADAR_MARGIN_PX: float = 12.0
const GRID_STEP_METERS: float = 40.0
const COMPACT_RADAR_RANGE_METERS: float = 92.0
const EXPANDED_RADAR_RANGE_METERS: float = 148.0
const CLICK_SELECT_RADIUS_PX: float = 18.0
const MINE_EFFECT_RADIUS: float = 4.0
const BARBED_WIRE_EFFECT_RADIUS: float = 5.0
const SWEEP_SPEED_RAD: float = 0.85
const TRACER_LIFETIME_2D: float = 0.25
const MAX_ACTIVE_TRACERS_2D: int = 64

const COLOR_RADAR_BG: Color = Color(0.03, 0.08, 0.06, 0.94)
const COLOR_RADAR_RIM_OUTER: Color = Color(0.22, 0.56, 0.42, 0.92)
const COLOR_RADAR_RIM_INNER: Color = Color(0.14, 0.36, 0.27, 0.70)
const COLOR_RADAR_RING: Color = Color(0.18, 0.48, 0.35, 0.34)
const COLOR_RADAR_SPOKE: Color = Color(0.18, 0.48, 0.35, 0.22)
const COLOR_MAP_BORDER: Color = Color(0.26, 0.64, 0.48, 0.42)
const COLOR_GRID: Color = Color(0.18, 0.44, 0.33, 0.18)
const COLOR_AXIS_TEXT: Color = Color(0.56, 0.86, 0.72, 0.88)
const COLOR_COMPASS_NORTH: Color = Color(0.96, 0.42, 0.36, 0.96)
const COLOR_HEADING_MARKER: Color = Color(0.96, 0.92, 0.46, 0.96)
const COLOR_FOV_CONE: Color = Color(0.45, 0.92, 0.72, 0.11)
const COLOR_FOV_EDGE: Color = Color(0.45, 0.92, 0.72, 0.36)
const COLOR_SWEEP_LINE: Color = Color(0.28, 0.95, 0.64, 0.65)
const COLOR_SWEEP_TRAIL: Color = Color(0.22, 0.85, 0.56, 0.14)

const COLOR_ALLY: Color = Color(0.24, 0.74, 0.98, 1.0)
const COLOR_ENEMY: Color = Color(0.95, 0.30, 0.30, 1.0)
const COLOR_ENEMY_HIDDEN: Color = Color(0.95, 0.30, 0.30, 0.42)
const COLOR_TRENCH: Color = Color(0.76, 0.68, 0.46, 0.92)
const COLOR_ENGINEERING: Color = Color(0.95, 0.78, 0.32, 1.0)
const COLOR_ENGINEERING_FILL: Color = Color(0.95, 0.78, 0.32, 0.14)
const COLOR_SELECTION: Color = Color(1.0, 0.96, 0.42, 1.0)
const COLOR_DESTINATION: Color = Color(0.40, 0.96, 0.88, 0.92)
const COLOR_LABEL_DARK: Color = Color(0.04, 0.08, 0.06, 1.0)
const COLOR_LABEL_LIGHT: Color = Color(0.94, 0.98, 0.96, 1.0)
const COLOR_INACTIVE: Color = Color(0.44, 0.48, 0.46, 0.78)
const COLOR_INACTIVE_CROSS: Color = Color(0.84, 0.88, 0.86, 0.90)
const COLOR_AI_PATH_ENEMY: Color = Color(0.98, 0.48, 0.30, 0.72)
const COLOR_AI_PATH_ALLY: Color = Color(0.36, 0.86, 1.0, 0.72)
const COLOR_AI_PATH_VEHICLE: Color = Color(0.56, 0.98, 0.68, 0.78)
const COLOR_DETONATION_ZONE_FILL: Color = Color(0.96, 0.36, 0.22, 0.16)
const COLOR_DETONATION_ZONE_BORDER: Color = Color(0.98, 0.46, 0.28, 0.65)

signal placement_feedback(message: String)

var interaction_mode: InteractionMode = InteractionMode.SELECT
var placement_tool: DeploymentRules.PlacementTool = DeploymentRules.PlacementTool.SELECT
var placement_role: TacticalTypes.SoldierRole = TacticalTypes.SoldierRole.RIFLEMAN
var placement_vehicle_variant: String = ""
var show_undetected: bool = false
var show_ai_paths: bool = false

var _battle_state: BattleState = null
var _simulation: TacticalSimulation = null
var _camera: RtsCamera = null
var _camera_yaw: float = 0.0
var _camera_focus_xz: Vector2 = Vector2(-1.0, -1.0)
var _has_custom_focus: bool = false
var _custom_radar_range: float = -1.0
var _sweep_angle: float = -PI * 0.5
var _active_tracers: Array[Dictionary] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = false


func _process(delta: float) -> void:
	_update_active_tracers(delta)
	if _camera != null and is_instance_valid(_camera):
		_camera_yaw = _camera.get_yaw()
		_camera_focus_xz = _camera.get_focus_xz()
		_has_custom_focus = true
	if not visible:
		return
	_sweep_angle = fposmod(_sweep_angle + SWEEP_SPEED_RAD * delta, TAU)
	queue_redraw()


func bind_camera(camera: RtsCamera) -> void:
	_camera = camera
	if _camera != null and is_instance_valid(_camera):
		_camera_yaw = _camera.get_yaw()
		_camera_focus_xz = _camera.get_focus_xz()
		_has_custom_focus = true
	else:
		_camera_yaw = 0.0
		_has_custom_focus = false
	queue_redraw()


func set_camera_yaw(yaw_rad: float) -> void:
	_camera_yaw = yaw_rad
	queue_redraw()


func get_camera_yaw() -> float:
	return _camera_yaw


func set_camera_focus_xz(focus_xz: Vector2) -> void:
	_camera_focus_xz = focus_xz
	_has_custom_focus = true
	queue_redraw()


func get_camera_focus_xz() -> Vector2:
	if _camera != null and is_instance_valid(_camera):
		return _camera.get_focus_xz()
	if _has_custom_focus:
		return _camera_focus_xz
	return _get_map_size_xz() * 0.5


func set_radar_range_meters(range_m: float) -> void:
	_custom_radar_range = range_m
	queue_redraw()


func get_radar_range_meters() -> float:
	if _custom_radar_range > 0.0:
		return _custom_radar_range
	var map_size: Vector2 = _get_map_size_xz()
	var is_expanded: bool = minf(size.x, size.y) >= 340.0
	var base_range: float = EXPANDED_RADAR_RANGE_METERS if is_expanded else COMPACT_RADAR_RANGE_METERS
	return minf(base_range, maxf(map_size.x, map_size.y) * 0.62)


func get_pixels_per_meter() -> float:
	return get_radar_radius() / maxf(get_radar_range_meters(), 1.0)


func bind_battle_state(state: BattleState) -> void:
	if _battle_state != null:
		_disconnect_battle_state(_battle_state)

	_battle_state = state
	if _battle_state != null:
		_battle_state.entity_added.connect(_on_entity_changed)
		_battle_state.entity_updated.connect(_on_entity_changed)
		_battle_state.entity_removed.connect(_on_entity_id_changed)
		_battle_state.selection_changed.connect(_on_entity_id_changed)
		_battle_state.scenario_loaded.connect(_on_scenario_loaded)

	queue_redraw()


func bind_simulation(simulation: TacticalSimulation) -> void:
	if _simulation != null and _simulation.shot_fired.is_connected(_on_shot_fired):
		_simulation.shot_fired.disconnect(_on_shot_fired)

	_simulation = simulation
	if _simulation != null:
		_simulation.shot_fired.connect(_on_shot_fired)
	queue_redraw()


func set_interaction_mode(mode: InteractionMode) -> void:
	interaction_mode = mode
	match mode:
		InteractionMode.PLACE_MINE:
			placement_tool = DeploymentRules.PlacementTool.PLACE_MINE
		InteractionMode.PLACE_BARBED_WIRE:
			placement_tool = DeploymentRules.PlacementTool.PLACE_BARBED_WIRE
		_:
			placement_tool = DeploymentRules.PlacementTool.SELECT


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
			interaction_mode = InteractionMode.PLACE_MINE
		DeploymentRules.PlacementTool.PLACE_BARBED_WIRE:
			interaction_mode = InteractionMode.PLACE_BARBED_WIRE
		_:
			interaction_mode = InteractionMode.SELECT


func set_show_undetected(enabled: bool) -> void:
	if show_undetected == enabled:
		return
	show_undetected = enabled
	queue_redraw()


func set_show_ai_paths(enabled: bool) -> void:
	if show_ai_paths == enabled:
		return
	show_ai_paths = enabled
	queue_redraw()


func get_debug_path_for_entity(entity: TacticalEntityData) -> PackedVector2Array:
	if _simulation == null or entity == null or not entity.is_active:
		return PackedVector2Array()
	if DeploymentRules.is_vehicle_type(entity.entity_type):
		return _simulation.get_vehicle_path(entity.id)
	if entity.entity_type == TacticalTypes.EntityType.SOLDIER:
		if entity.faction == TacticalTypes.Faction.ENEMY:
			return _simulation.get_enemy_path(entity.id)
		return _simulation.get_ally_path(entity.id)
	return PackedVector2Array()


func get_radar_center() -> Vector2:
	return size * 0.5


func get_radar_radius() -> float:
	return maxf(minf(size.x, size.y) * 0.5 - RADAR_MARGIN_PX, 10.0)


func get_map_rect() -> Rect2:
	var map_size: Vector2 = _get_map_size_xz()
	var radius: float = get_radar_radius()
	# Inscribe map rectangle cleanly inside the circular radar glass
	var inner_radius: float = radius * 0.92
	var diag: float = map_size.length()
	var scale_factor: float = (inner_radius * 2.0) / maxf(diag, 1.0)
	var rect_size: Vector2 = map_size * scale_factor
	var rect_pos: Vector2 = get_radar_center() - rect_size * 0.5
	return Rect2(rect_pos, rect_size)


func world_xz_to_local(pos_xz: Vector2) -> Vector2:
	var center_px: Vector2 = get_radar_center()
	var focus_xz: Vector2 = get_camera_focus_xz()
	var ppm: float = get_pixels_per_meter()
	var offset_px: Vector2 = (pos_xz - focus_xz) * ppm
	if not is_zero_approx(_camera_yaw):
		offset_px = offset_px.rotated(_camera_yaw)
	return center_px + offset_px


func local_to_world_xz(local_pos: Vector2) -> Vector2:
	var center_px: Vector2 = get_radar_center()
	var focus_xz: Vector2 = get_camera_focus_xz()
	var ppm: float = get_pixels_per_meter()
	if ppm <= 0.0:
		return focus_xz
	var offset_px: Vector2 = local_pos - center_px
	if not is_zero_approx(_camera_yaw):
		offset_px = offset_px.rotated(-_camera_yaw)
	return focus_xz + offset_px / ppm


func _gui_input(event: InputEvent) -> void:
	if _battle_state == null:
		return
	if not (event is InputEventMouseButton):
		return

	var mouse_event: InputEventMouseButton = event as InputEventMouseButton
	if not mouse_event.pressed:
		return

	if mouse_event.position.distance_to(get_radar_center()) > get_radar_radius() + 4.0:
		return

	if mouse_event.button_index == MOUSE_BUTTON_LEFT:
		_handle_left_click(mouse_event.position)
	elif mouse_event.button_index == MOUSE_BUTTON_RIGHT:
		_handle_right_click(mouse_event.position)


func _draw() -> void:
	var center: Vector2 = get_radar_center()
	var radius: float = get_radar_radius()
	var map_size: Vector2 = _get_map_size_xz()
	var pixels_per_meter: float = get_pixels_per_meter()

	# Circular radar dish background, scrolling world grid & concentric tactical rings
	draw_circle(center, radius + 3.0, Color(0.02, 0.05, 0.04, 0.85))
	draw_circle(center, radius, COLOR_RADAR_BG)
	_draw_world_grid_and_bounds(center, radius - 2.0, map_size)
	_draw_radar_sweep(center, radius)
	_draw_radar_rings_and_spokes(center, radius)
	_draw_camera_fov_cone(center, radius)

	if _battle_state != null:
		var entities: Array[TacticalEntityData] = _battle_state.get_all_entities()

		# Pass 1: Trenches (clipped strictly to radar circle)
		for entity: TacticalEntityData in entities:
			if entity.entity_type == TacticalTypes.EntityType.TRENCH and _is_entity_visible(entity):
				_draw_trench(entity, pixels_per_meter)

		# Pass 2: Obstacles
		for entity: TacticalEntityData in entities:
			if not _is_entity_visible(entity):
				continue
			if entity.entity_type == TacticalTypes.EntityType.BARBED_WIRE:
				_draw_barbed_wire(entity, pixels_per_meter)
			elif entity.entity_type == TacticalTypes.EntityType.MINE:
				_draw_mine(entity, pixels_per_meter)

		# Pass 2.5: Optional AI debug paths & remembered detonation zones
		if show_ai_paths and _simulation != null:
			_draw_ai_debug_overlay(entities, pixels_per_meter)

		# Pass 3: Destinations
		for entity: TacticalEntityData in entities:
			if entity.has_destination and _is_entity_visible(entity):
				_draw_destination(entity)

		# Pass 4: Vehicles and soldiers (or edge direction pips when outside radar range)
		for entity: TacticalEntityData in entities:
			if not _is_entity_visible(entity):
				continue
			if DeploymentRules.is_vehicle_type(entity.entity_type):
				_draw_vehicle(entity)
			elif entity.entity_type == TacticalTypes.EntityType.SOLDIER:
				_draw_soldier(entity)

		# Pass 4.5: Active fading shot tracers
		_draw_active_tracers()

		# Pass 5: Selection reticle
		var selected: TacticalEntityData = _battle_state.get_entity(_battle_state.selected_entity_id)
		if selected != null and _is_entity_visible(selected):
			_draw_selection_frame(selected)

	# Outer radar bezel, compass directions & center camera crosshair
	draw_arc(center, radius, 0.0, TAU, 64, COLOR_RADAR_RIM_OUTER, 2.2, true)
	draw_arc(center, radius - 3.0, 0.0, TAU, 64, COLOR_RADAR_RIM_INNER, 1.0, true)
	_draw_compass_labels(center, radius)
	_draw_center_camera_marker(center)


func _draw_radar_sweep(center: Vector2, radius: float) -> void:
	var trail_slices: int = 8
	var total_arc: float = 0.55
	var slice_angle: float = total_arc / float(trail_slices)
	for i: int in range(trail_slices):
		var a0: float = _sweep_angle - float(i + 1) * slice_angle
		var a1: float = _sweep_angle - float(i) * slice_angle
		var alpha_factor: float = 1.0 - float(i) / float(trail_slices)
		var col: Color = Color(COLOR_SWEEP_TRAIL.r, COLOR_SWEEP_TRAIL.g, COLOR_SWEEP_TRAIL.b, COLOR_SWEEP_TRAIL.a * alpha_factor)
		var pts: PackedVector2Array = PackedVector2Array([
			center,
			center + Vector2(cos(a0), sin(a0)) * radius,
			center + Vector2(cos(a1), sin(a1)) * radius,
		])
		draw_colored_polygon(pts, col)

	var tip: Vector2 = center + Vector2(cos(_sweep_angle), sin(_sweep_angle)) * radius
	draw_line(center, tip, COLOR_SWEEP_LINE, 1.5, true)


func _draw_radar_rings_and_spokes(center: Vector2, radius: float) -> void:
	for frac: float in [0.25, 0.50, 0.75]:
		draw_arc(center, radius * frac, 0.0, TAU, 48, COLOR_RADAR_RING, 1.0, true)

	for i: int in range(8):
		var angle: float = float(i) * (TAU / 8.0) + _camera_yaw
		var dir: Vector2 = Vector2(cos(angle), sin(angle))
		draw_line(center + dir * 6.0, center + dir * radius, COLOR_RADAR_SPOKE, 1.0, true)

	# Small degree ticks around bezel rotating with compass heading
	for i: int in range(36):
		var angle: float = float(i) * (TAU / 36.0) + _camera_yaw
		var dir: Vector2 = Vector2(cos(angle), sin(angle))
		var tick_len: float = 6.0 if (i % 3 == 0) else 3.0
		draw_line(center + dir * (radius - tick_len), center + dir * radius, COLOR_RADAR_RIM_OUTER, 1.0, true)


func _draw_compass_labels(center: Vector2, radius: float) -> void:
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	var offset: float = radius - 12.0
	var north_dir: Vector2 = Vector2(0.0, -1.0).rotated(_camera_yaw)
	var south_dir: Vector2 = Vector2(0.0, 1.0).rotated(_camera_yaw)
	var west_dir: Vector2 = Vector2(-1.0, 0.0).rotated(_camera_yaw)
	var east_dir: Vector2 = Vector2(1.0, 0.0).rotated(_camera_yaw)

	_draw_centered_text(center + north_dir * offset, "С", 10, COLOR_COMPASS_NORTH)
	_draw_centered_text(center + south_dir * offset, "Ю", 10, COLOR_AXIS_TEXT)
	_draw_centered_text(center + west_dir * offset, "З", 10, COLOR_AXIS_TEXT)
	_draw_centered_text(center + east_dir * offset, "В", 10, COLOR_AXIS_TEXT)

	# Fixed top lubber triangle showing camera forward heading (12 o'clock)
	var apex: Vector2 = center + Vector2(0.0, -radius + 2.0)
	var lubber: PackedVector2Array = PackedVector2Array([
		apex,
		apex + Vector2(-4.2, -5.5),
		apex + Vector2(4.2, -5.5),
	])
	draw_colored_polygon(lubber, COLOR_HEADING_MARKER)


func _get_world_north_screen_dir() -> Vector2:
	return Vector2(0.0, -1.0).rotated(_camera_yaw)


func _get_world_east_screen_dir() -> Vector2:
	return Vector2(1.0, 0.0).rotated(_camera_yaw)


func _draw_grid(map_rect: Rect2, map_size: Vector2) -> void:
	var step: float = GRID_STEP_METERS
	if maxf(map_size.x, map_size.y) >= 240.0:
		step = 50.0
	elif maxf(map_size.x, map_size.y) >= 150.0:
		step = 30.0

	var x: float = step
	while x < map_size.x:
		var top: Vector2 = world_xz_to_local(Vector2(x, 0.0))
		var bottom: Vector2 = world_xz_to_local(Vector2(x, map_size.y))
		draw_line(top, bottom, COLOR_GRID, 1.0)
		x += step

	var z: float = step
	while z < map_size.y:
		var left: Vector2 = world_xz_to_local(Vector2(0.0, z))
		var right: Vector2 = world_xz_to_local(Vector2(map_size.x, z))
		draw_line(left, right, COLOR_GRID, 1.0)
		z += step


func _draw_world_grid_and_bounds(center: Vector2, clip_radius: float, map_size: Vector2) -> void:
	# Subtle world-anchored grid lines scrolling dynamically beneath the radar glass as camera moves
	var step: float = GRID_STEP_METERS
	var x: float = step
	while x < map_size.x - 0.1:
		_draw_clipped_line(world_xz_to_local(Vector2(x, 0.0)), world_xz_to_local(Vector2(x, map_size.y)), center, clip_radius, COLOR_GRID, 1.0)
		x += step
	var z: float = step
	while z < map_size.y - 0.1:
		_draw_clipped_line(world_xz_to_local(Vector2(0.0, z)), world_xz_to_local(Vector2(map_size.x, z)), center, clip_radius, COLOR_GRID, 1.0)
		z += step

	# Soft playable-map boundary clipped cleanly inside the radar circle
	var c0: Vector2 = world_xz_to_local(Vector2(0.0, 0.0))
	var c1: Vector2 = world_xz_to_local(Vector2(map_size.x, 0.0))
	var c2: Vector2 = world_xz_to_local(Vector2(map_size.x, map_size.y))
	var c3: Vector2 = world_xz_to_local(Vector2(0.0, map_size.y))
	_draw_clipped_line(c0, c1, center, clip_radius, COLOR_MAP_BORDER, 1.2)
	_draw_clipped_line(c1, c2, center, clip_radius, COLOR_MAP_BORDER, 1.2)
	_draw_clipped_line(c2, c3, center, clip_radius, COLOR_MAP_BORDER, 1.2)
	_draw_clipped_line(c3, c0, center, clip_radius, COLOR_MAP_BORDER, 1.2)


func _draw_camera_fov_cone(center: Vector2, radius: float) -> void:
	# Subtle translucent field-of-view wedge facing 12 o'clock (camera forward direction)
	var cone_len: float = radius * 0.42
	var half_fov: float = deg_to_rad(26.0)
	var left_dir: Vector2 = Vector2(-sin(half_fov), -cos(half_fov))
	var right_dir: Vector2 = Vector2(sin(half_fov), -cos(half_fov))
	var pts: PackedVector2Array = PackedVector2Array([
		center,
		center + left_dir * cone_len,
		center + Vector2(0.0, -cone_len * 1.05),
		center + right_dir * cone_len,
	])
	draw_colored_polygon(pts, COLOR_FOV_CONE)
	draw_line(center, center + left_dir * cone_len, COLOR_FOV_EDGE, 1.0, true)
	draw_line(center, center + right_dir * cone_len, COLOR_FOV_EDGE, 1.0, true)


func _draw_center_camera_marker(center: Vector2) -> void:
	draw_line(center + Vector2(-4.5, 0.0), center + Vector2(4.5, 0.0), COLOR_HEADING_MARKER, 1.2, true)
	draw_line(center + Vector2(0.0, -4.5), center + Vector2(0.0, 4.5), COLOR_HEADING_MARKER, 1.2, true)
	draw_circle(center, 1.8, COLOR_HEADING_MARKER)


func _draw_clipped_line(
	p0: Vector2,
	p1: Vector2,
	center: Vector2,
	clip_radius: float,
	color: Color,
	width: float
) -> void:
	var seg: PackedVector2Array = _clip_segment_to_circle(p0, p1, center, clip_radius)
	if seg.size() == 2:
		draw_line(seg[0], seg[1], color, width, true)


func _clip_segment_to_circle(
	p0: Vector2,
	p1: Vector2,
	center: Vector2,
	clip_radius: float
) -> PackedVector2Array:
	var d: Vector2 = p1 - p0
	var f: Vector2 = p0 - center
	var a: float = d.dot(d)
	var r2: float = clip_radius * clip_radius
	if a < 0.0001:
		if f.length_squared() <= r2:
			return PackedVector2Array([p0, p1])
		return PackedVector2Array()

	var b: float = 2.0 * f.dot(d)
	var c: float = f.dot(f) - r2
	var disc: float = b * b - 4.0 * a * c
	if disc < 0.0:
		return PackedVector2Array()

	var sqrt_disc: float = sqrt(disc)
	var t0: float = (-b - sqrt_disc) / (2.0 * a)
	var t1: float = (-b + sqrt_disc) / (2.0 * a)
	if t1 < 0.0 or t0 > 1.0:
		return PackedVector2Array()

	var ct0: float = clampf(t0, 0.0, 1.0)
	var ct1: float = clampf(t1, 0.0, 1.0)
	if ct1 <= ct0 + 0.0001:
		return PackedVector2Array()
	return PackedVector2Array([p0 + d * ct0, p0 + d * ct1])


func _is_point_inside_radar(pt: Vector2, margin: float = 6.0) -> bool:
	var r: float = maxf(get_radar_radius() - margin, 4.0)
	return pt.distance_squared_to(get_radar_center()) <= r * r


func _draw_edge_direction_pip(world_screen_pt: Vector2, color: Color, is_vehicle: bool) -> void:
	var radar_c: Vector2 = get_radar_center()
	var dir: Vector2 = (world_screen_pt - radar_c)
	if dir.length_squared() < 0.001:
		return
	dir = dir.normalized()
	var perp: Vector2 = Vector2(-dir.y, dir.x)
	var tip: Vector2 = radar_c + dir * (get_radar_radius() - 3.5)
	var pip_len: float = 6.5 if is_vehicle else 4.8
	var pip_w: float = 3.8 if is_vehicle else 2.6
	var pts: PackedVector2Array = PackedVector2Array([
		tip,
		tip - dir * pip_len - perp * pip_w,
		tip - dir * pip_len + perp * pip_w,
	])
	draw_colored_polygon(pts, Color(color.r, color.g, color.b, 0.85))


func _draw_trench(entity: TacticalEntityData, pixels_per_meter: float) -> void:
	var local_centerline: PackedVector2Array = TrenchGeometry.get_centerline_points()
	var screen_pts: PackedVector2Array = PackedVector2Array()
	screen_pts.resize(local_centerline.size())
	for i: int in range(local_centerline.size()):
		screen_pts[i] = world_xz_to_local(entity.position_xz + local_centerline[i])

	var radar_c: Vector2 = get_radar_center()
	var clip_r: float = get_radar_radius() - 3.0

	# Russian Armed Forces map symbol for trench: bold zig-zag line + rear communication trench + side spur
	var line_width: float = maxf(2.0, pixels_per_meter * 1.1)
	for i: int in range(screen_pts.size() - 1):
		_draw_clipped_line(screen_pts[i], screen_pts[i + 1], radar_c, clip_r, COLOR_TRENCH, line_width)

	# Rear communication trench ("Ход сообщения в тыл") and side spur
	var comm_width: float = maxf(1.5, pixels_per_meter * 0.85)
	for branch_poly: PackedVector2Array in [TrenchGeometry.get_rear_comm_points(), TrenchGeometry.get_side_spur_points()]:
		for i: int in range(branch_poly.size() - 1):
			var p0: Vector2 = world_xz_to_local(entity.position_xz + branch_poly[i])
			var p1: Vector2 = world_xz_to_local(entity.position_xz + branch_poly[i + 1])
			_draw_clipped_line(p0, p1, radar_c, clip_r, COLOR_TRENCH, comm_width)

	# Covered slit ("Перекрытая щель") small fortified shelter mark
	var slit: Dictionary = TrenchGeometry.get_covered_slit_spec()
	var slit_c: Vector2 = world_xz_to_local(entity.position_xz + (slit["center"] as Vector2))
	if _is_point_inside_radar(slit_c, 6.0):
		draw_rect(Rect2(slit_c - Vector2(3.5, 2.5), Vector2(7.0, 5.0)), Color(0.18, 0.22, 0.16, 0.85), true)
		draw_rect(Rect2(slit_c - Vector2(3.5, 2.5), Vector2(7.0, 5.0)), COLOR_TRENCH, false, 1.2)

	# Two dug-in vehicle trenches ("Окопы для техники" — horseshoe symbol, open toward rear)
	for vt: Dictionary in TrenchGeometry.get_vehicle_trenches():
		var origin: Vector2 = entity.position_xz + (vt["local_pos"] as Vector2)
		var yaw: float = float(vt["yaw_rad"])
		var hw: float = float(vt["half_width"]) + 0.8
		var hl: float = float(vt["half_length"]) + 0.8
		var c_y: float = cos(yaw)
		var s_y: float = sin(yaw)
		var local_u: Array[Vector2] = [
			Vector2(-hw, hl),
			Vector2(-hw, -hl),
			Vector2(hw, -hl),
			Vector2(hw, hl),
		]
		var world_u: Array[Vector2] = []
		for lp: Vector2 in local_u:
			var rot_p: Vector2 = Vector2(lp.x * c_y - lp.y * s_y, lp.x * s_y + lp.y * c_y)
			world_u.append(world_xz_to_local(origin + rot_p))
		for seg_i: int in range(3):
			_draw_clipped_line(world_u[seg_i], world_u[seg_i + 1], radar_c, clip_r, COLOR_TRENCH, maxf(1.8, pixels_per_meter * 0.95))

	var notch_len: float = maxf(4.5, pixels_per_meter * 2.4)
	var bay_color: Color = Color(0.95, 0.86, 0.54, 0.96)
	for bay: Dictionary in TrenchGeometry.get_firing_bays():
		var local_pos: Vector2 = bay["local_pos"] as Vector2
		var fire_dir_world: Vector2 = bay["fire_dir"] as Vector2
		var dir_world: Vector2 = bay["dir"] as Vector2
		var base_pt: Vector2 = world_xz_to_local(entity.position_xz + local_pos)
		if not _is_point_inside_radar(base_pt, 7.0):
			continue
		var tip_pt: Vector2 = world_xz_to_local(entity.position_xz + local_pos + fire_dir_world * 3.0)
		var fire_screen: Vector2 = (tip_pt - base_pt)
		if fire_screen.length_squared() < 0.001:
			continue
		fire_screen = fire_screen.normalized()
		var dir_pt: Vector2 = world_xz_to_local(entity.position_xz + local_pos + dir_world * 3.0)
		var wing_screen: Vector2 = (dir_pt - base_pt).normalized() * 2.4
		var notch_tip: Vector2 = base_pt + fire_screen * notch_len
		draw_line(base_pt, notch_tip, bay_color, 1.5, true)
		draw_line(notch_tip - wing_screen, notch_tip + wing_screen, bay_color, 1.4, true)
		draw_circle(base_pt, 1.7, bay_color)


func _draw_barbed_wire(entity: TacticalEntityData, pixels_per_meter: float) -> void:
	var center: Vector2 = world_xz_to_local(entity.position_xz)
	if not _is_point_inside_radar(center, 10.0):
		return
	if entity.effect_radius > 0.0:
		var radius_px: float = entity.effect_radius * pixels_per_meter
		draw_circle(center, radius_px, COLOR_ENGINEERING_FILL)
		draw_arc(center, radius_px, 0.0, TAU, 28, Color(COLOR_ENGINEERING.r, COLOR_ENGINEERING.g, COLOR_ENGINEERING.b, 0.42), 1.0)

	# Russian Armed Forces barbed wire symbol: line of X crosses aligned along world East-West axis
	var east_dir: Vector2 = _get_world_east_screen_dir()
	var north_dir: Vector2 = _get_world_north_screen_dir()
	var half_w: float = maxf(entity.effect_radius * pixels_per_meter * 0.95, 11.0)
	var cross_r: float = 3.4
	draw_line(
		center - east_dir * (half_w + 2.0),
		center + east_dir * (half_w + 2.0),
		Color(COLOR_ENGINEERING.r, COLOR_ENGINEERING.g, COLOR_ENGINEERING.b, 0.65),
		1.0
	)
	var crosses: int = 4
	var diag_a: Vector2 = (east_dir + north_dir) * cross_r
	var diag_b: Vector2 = (east_dir - north_dir) * cross_r
	for i: int in range(crosses):
		var t: float = float(i) / float(crosses - 1)
		var pt: Vector2 = center + east_dir * lerpf(-half_w, half_w, t)
		draw_line(pt - diag_a, pt + diag_a, COLOR_ENGINEERING, 1.6, true)
		draw_line(pt - diag_b, pt + diag_b, COLOR_ENGINEERING, 1.6, true)


func _draw_mine(entity: TacticalEntityData, pixels_per_meter: float) -> void:
	var center: Vector2 = world_xz_to_local(entity.position_xz)
	if not _is_point_inside_radar(center, 8.0):
		return
	if not entity.is_active:
		draw_circle(center, 3.5, COLOR_INACTIVE)
		_draw_inactive_cross(center, 5.0)
		return

	if entity.effect_radius > 0.0:
		var radius_px: float = entity.effect_radius * pixels_per_meter
		draw_circle(center, radius_px, COLOR_ENGINEERING_FILL)
		_draw_dashed_circle(center, radius_px, Color(COLOR_ENGINEERING.r, COLOR_ENGINEERING.g, COLOR_ENGINEERING.b, 0.58), 1.0, 14)

	# Russian Armed Forces mine symbol: circle with center dot and 4 diagonal fuze prongs
	var r: float = 4.2
	draw_circle(center, r, Color(0.04, 0.08, 0.06, 0.9))
	draw_arc(center, r, 0.0, TAU, 16, COLOR_ENGINEERING, 1.6, true)
	draw_circle(center, 1.5, COLOR_ENGINEERING)
	var prong_in: float = r - 0.4
	var prong_out: float = r + 3.2
	for k: int in range(4):
		var ang: float = PI * 0.25 + float(k) * (PI * 0.5)
		var d: Vector2 = Vector2(cos(ang), sin(ang))
		draw_line(center + d * prong_in, center + d * prong_out, COLOR_ENGINEERING, 1.5, true)


func _draw_destination(entity: TacticalEntityData) -> void:
	var start_pt: Vector2 = world_xz_to_local(entity.position_xz)
	var end_pt: Vector2 = world_xz_to_local(entity.destination_xz)
	_draw_clipped_line(start_pt, end_pt, get_radar_center(), get_radar_radius() - 3.0, COLOR_DESTINATION, 1.5)
	if _is_point_inside_radar(end_pt, 6.0):
		draw_arc(end_pt, 4.0, 0.0, TAU, 14, COLOR_DESTINATION, 1.4, true)
		draw_line(end_pt + Vector2(-5.5, 0.0), end_pt + Vector2(5.5, 0.0), COLOR_DESTINATION, 1.2)
		draw_line(end_pt + Vector2(0.0, -5.5), end_pt + Vector2(0.0, 5.5), COLOR_DESTINATION, 1.2)


func _draw_vehicle(entity: TacticalEntityData) -> void:
	var center: Vector2 = world_xz_to_local(entity.position_xz)
	var color: Color = _get_unit_color(entity)
	if not _is_point_inside_radar(center, 12.0):
		if entity.is_active:
			_draw_edge_direction_pip(center, color, true)
		return
	var fill_col: Color = Color(color.r, color.g, color.b, 0.22)
	# Facing direction on rotated radar: ALLY faces world North (-Z), ENEMY faces world South (+Z)
	var fwd_dir: Vector2 = _get_world_north_screen_dir() if entity.faction == TacticalTypes.Faction.ALLY else -_get_world_north_screen_dir()
	var right_dir: Vector2 = Vector2(-fwd_dir.y, fwd_dir.x)
	var bar_offset_y: float = 15.0

	if entity.entity_type == TacticalTypes.EntityType.VEHICLE_TANK:
		# Russian Armed Forces Tank symbol: tracked oval (stadium), central turret dot & long cannon barrel forward with caliber cross-tick
		var hw: float = 11.5
		var hh: float = 6.2
		_draw_stadium_outline(center, hw, hh, fill_col, color, 2.0, right_dir, fwd_dir)
		draw_circle(center, 3.2, color)
		var barrel_end: Vector2 = center + fwd_dir * 14.0
		draw_line(center, barrel_end, color, 2.2, true)
		var tick_center: Vector2 = center + fwd_dir * 10.5
		draw_line(tick_center - right_dir * 3.2, tick_center + right_dir * 3.2, color, 1.6, true)
		_draw_centered_text(center - fwd_dir * 10.5, DeploymentRules.get_vehicle_variant_short(entity.model_variant, entity.entity_type), 7, COLOR_LABEL_LIGHT)
		bar_offset_y = 17.0
	elif entity.entity_type == TacticalTypes.EntityType.VEHICLE_BMP:
		# Russian Armed Forces BMP symbol: pointed hull pentagon (nose toward enemy) + tracked base + autocannon barrel
		var pts: PackedVector2Array = PackedVector2Array([
			center - right_dir * 8.5 - fwd_dir * 6.5,
			center + right_dir * 8.5 - fwd_dir * 6.5,
			center + right_dir * 8.5 + fwd_dir * 3.0,
			center + fwd_dir * 8.5,
			center - right_dir * 8.5 + fwd_dir * 3.0,
		])
		draw_colored_polygon(pts, fill_col)
		var closed: PackedVector2Array = pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, color, 1.8, true)
		# Track oval line along base
		var track_center: Vector2 = center - fwd_dir * 8.2
		draw_line(track_center - right_dir * 7.5, track_center + right_dir * 7.5, color, 1.6, true)
		# 30mm autocannon forward line
		draw_line(center + fwd_dir * 1.0, center + fwd_dir * 13.0, color, 1.6, true)
		_draw_centered_text(center - fwd_dir * 1.5, DeploymentRules.get_vehicle_variant_short(entity.model_variant, entity.entity_type), 7, COLOR_LABEL_LIGHT)
		bar_offset_y = 15.5
	else:
		# Russian Armed Forces BTR symbol: wheeled armored carrier rectangle with sloped front & 3 wheels underneath
		var pts: PackedVector2Array = PackedVector2Array([
			center - right_dir * 8.5 - fwd_dir * 5.8,
			center + right_dir * 8.5 - fwd_dir * 5.8,
			center + right_dir * 8.5 + fwd_dir * 2.8,
			center + right_dir * 4.2 + fwd_dir * 6.8,
			center - right_dir * 4.2 + fwd_dir * 6.8,
			center - right_dir * 8.5 + fwd_dir * 2.8,
		])
		draw_colored_polygon(pts, fill_col)
		var closed: PackedVector2Array = pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, color, 1.8, true)
		# 3 small wheel circles along rear/bottom edge
		var wheel_base: Vector2 = center - fwd_dir * 8.0
		for wx: float in [-5.5, 0.0, 5.5]:
			draw_arc(wheel_base + right_dir * wx, 1.8, 0.0, TAU, 10, color, 1.4, true)
		# Turret gun line
		draw_line(center + fwd_dir * 2.5, center + fwd_dir * 11.2, color, 1.4, true)
		_draw_centered_text(center - fwd_dir * 0.8, DeploymentRules.get_vehicle_variant_short(entity.model_variant, entity.entity_type), 6, COLOR_LABEL_LIGHT)
		bar_offset_y = 15.5

	if not entity.is_active:
		_draw_inactive_cross(center, 10.0)
	elif entity.max_hp > 0.0 and entity.hp < entity.max_hp:
		_draw_hp_bar(center + Vector2(0.0, bar_offset_y), 26.0, 3.0, entity.hp / entity.max_hp)


func _draw_stadium_outline(
	center: Vector2,
	half_w: float,
	half_h: float,
	fill_col: Color,
	stroke_col: Color,
	width: float,
	axis_x: Vector2 = Vector2.RIGHT,
	axis_y: Vector2 = Vector2.DOWN
) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	var straight_half: float = maxf(half_w - half_h, 1.0)
	var arc_steps: int = 8
	for i: int in range(arc_steps + 1):
		var a: float = -PI * 0.5 + float(i) * (PI / float(arc_steps))
		var lx: float = straight_half + cos(a) * half_h
		var ly: float = sin(a) * half_h
		pts.append(center + axis_x * lx + axis_y * ly)
	for i: int in range(arc_steps + 1):
		var a: float = PI * 0.5 + float(i) * (PI / float(arc_steps))
		var lx: float = -straight_half + cos(a) * half_h
		var ly: float = sin(a) * half_h
		pts.append(center + axis_x * lx + axis_y * ly)
	draw_colored_polygon(pts, fill_col)
	var closed: PackedVector2Array = pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, stroke_col, width, true)


func _draw_ai_debug_overlay(entities: Array[TacticalEntityData], pixels_per_meter: float) -> void:
	var knowledge: AiKnowledge = _simulation.get_ai_knowledge()
	if knowledge != null:
		var enemy_hazards: Array[Dictionary] = knowledge.get_known_mine_hazards(TacticalTypes.Faction.ENEMY)
		for hazard: Dictionary in enemy_hazards:
			var h_pos: Vector2 = hazard["position_xz"] as Vector2
			var h_radius: float = float(hazard["radius"])
			if h_radius <= 0.0:
				continue
			var center_px: Vector2 = world_xz_to_local(h_pos)
			if not _is_point_inside_radar(center_px, 8.0):
				continue
			var radius_px: float = h_radius * pixels_per_meter
			draw_circle(center_px, radius_px, COLOR_DETONATION_ZONE_FILL)
			_draw_dashed_circle(center_px, radius_px, COLOR_DETONATION_ZONE_BORDER, 1.2, 16)

	for entity: TacticalEntityData in entities:
		if not entity.is_active or not _is_entity_visible(entity):
			continue
		var path: PackedVector2Array = get_debug_path_for_entity(entity)
		if path.is_empty():
			continue

		var line_color: Color = COLOR_AI_PATH_ALLY
		if DeploymentRules.is_vehicle_type(entity.entity_type):
			line_color = COLOR_AI_PATH_VEHICLE
		elif entity.faction == TacticalTypes.Faction.ENEMY:
			line_color = COLOR_AI_PATH_ENEMY

		var pts: PackedVector2Array = PackedVector2Array([world_xz_to_local(entity.position_xz)])
		for wp: Vector2 in path:
			pts.append(world_xz_to_local(wp))

		var radar_c: Vector2 = get_radar_center()
		var clip_r: float = get_radar_radius() - 3.0
		if pts.size() >= 2:
			for pi: int in range(pts.size() - 1):
				_draw_clipped_line(pts[pi], pts[pi + 1], radar_c, clip_r, line_color, 1.4)
			var last_pt: Vector2 = pts[pts.size() - 1]
			if _is_point_inside_radar(last_pt, 5.0):
				draw_circle(last_pt, 2.6, line_color)


func _draw_soldier(entity: TacticalEntityData) -> void:
	var center: Vector2 = world_xz_to_local(entity.position_xz)
	var color: Color = _get_unit_color(entity)
	if not _is_point_inside_radar(center, 10.0):
		if entity.is_active:
			_draw_edge_direction_pip(center, color, false)
		return
	var fwd_dir: Vector2 = _get_world_north_screen_dir() if entity.faction == TacticalTypes.Faction.ALLY else -_get_world_north_screen_dir()
	var right_dir: Vector2 = Vector2(-fwd_dir.y, fwd_dir.x)
	var role: TacticalTypes.SoldierRole = entity.soldier_role

	# Subtle dark backing disc so Russian tactical line symbols stay ultra-crisp over radar rings
	draw_circle(center, 7.5, Color(0.02, 0.06, 0.05, 0.72))

	match role:
		TacticalTypes.SoldierRole.SQUAD_LEADER:
			# Russian Armed Forces Command Post / Squad Leader pennant flag on staff (stays upright)
			var base: Vector2 = center + Vector2(-2.5, 5.5)
			var top: Vector2 = center + Vector2(-2.5, -7.5)
			draw_circle(base, 2.2, color)
			draw_line(base, top, color, 1.8, true)
			var flag_pts: PackedVector2Array = PackedVector2Array([
				top,
				top + Vector2(9.5, 2.6),
				top + Vector2(0.0, 5.2),
			])
			draw_colored_polygon(flag_pts, Color(color.r, color.g, color.b, 0.45))
			draw_polyline(PackedVector2Array([flag_pts[0], flag_pts[1], flag_pts[2], flag_pts[0]]), color, 1.6, true)
		TacticalTypes.SoldierRole.GRENADIER:
			# Russian Armed Forces RPG symbol: shaft forward with wide V-chevron warhead & rear exhaust flare
			var tail: Vector2 = center - fwd_dir * 5.0
			var tip: Vector2 = center + fwd_dir * 7.5
			draw_line(tail, tip, color, 1.8, true)
			draw_line(tip - fwd_dir * 4.0 - right_dir * 4.5, tip, color, 1.8, true)
			draw_line(tip - fwd_dir * 4.0 + right_dir * 4.5, tip, color, 1.8, true)
			var flare: Vector2 = tail - fwd_dir * 2.0
			draw_line(flare - right_dir * 2.8, flare + right_dir * 2.8, color, 1.6, true)
		TacticalTypes.SoldierRole.MACHINE_GUNNER:
			# Russian Armed Forces Machine Gun symbol: shaft with bipod legs & cross-bar
			var tail: Vector2 = center - fwd_dir * 5.0
			var tip: Vector2 = center + fwd_dir * 7.5
			draw_line(tail, tip, color, 1.8, true)
			draw_line(tip - fwd_dir * 3.6 - right_dir * 3.8, tip, color, 1.6, true)
			draw_line(tip - fwd_dir * 3.6 + right_dir * 3.8, tip, color, 1.6, true)
			draw_line(center - right_dir * 4.5, center + right_dir * 4.5, color, 1.8, true)
			draw_line(tail - right_dir * 3.0, tail + right_dir * 3.0, color, 1.4, true)
		TacticalTypes.SoldierRole.SNIPER:
			# Russian Armed Forces Sniper symbol: long slender arrow with optical scope circle in middle
			var tail: Vector2 = center - fwd_dir * 5.5
			var tip: Vector2 = center + fwd_dir * 8.5
			draw_line(tail, tip, color, 1.6, true)
			draw_line(tip - fwd_dir * 3.2 - right_dir * 3.0, tip, color, 1.6, true)
			draw_line(tip - fwd_dir * 3.2 + right_dir * 3.0, tip, color, 1.6, true)
			draw_arc(center, 3.0, 0.0, TAU, 14, color, 1.5, true)
		TacticalTypes.SoldierRole.SENIOR_RIFLEMAN:
			# Senior Rifleman: rifle arrow with twin crossbars
			var tail: Vector2 = center - fwd_dir * 5.0
			var tip: Vector2 = center + fwd_dir * 7.0
			draw_circle(tail, 2.0, color)
			draw_line(tail, tip, color, 1.7, true)
			draw_line(tip - fwd_dir * 3.0 - right_dir * 3.2, tip, color, 1.6, true)
			draw_line(tip - fwd_dir * 3.0 + right_dir * 3.2, tip, color, 1.6, true)
			var bar1: Vector2 = center - fwd_dir * 0.5
			var bar2: Vector2 = center + fwd_dir * 1.8
			draw_line(bar1 - right_dir * 3.2, bar1 + right_dir * 3.2, color, 1.5, true)
			draw_line(bar2 - right_dir * 2.6, bar2 + right_dir * 2.6, color, 1.3, true)
		TacticalTypes.SoldierRole.GRENADIER_ASSISTANT:
			# Grenadier Assistant: rifle arrow with small side ammo bar
			var tail: Vector2 = center - fwd_dir * 4.8
			var tip: Vector2 = center + fwd_dir * 6.5
			draw_circle(tail, 2.0, color)
			draw_line(tail, tip, color, 1.6, true)
			draw_line(tip - fwd_dir * 2.8 - right_dir * 3.0, tip, color, 1.5, true)
			draw_line(tip - fwd_dir * 2.8 + right_dir * 3.0, tip, color, 1.5, true)
			var box_c: Vector2 = center + right_dir * 4.2
			var box_pts: PackedVector2Array = PackedVector2Array([
				box_c - right_dir * 1.6 - fwd_dir * 2.0,
				box_c + right_dir * 1.6 - fwd_dir * 2.0,
				box_c + right_dir * 1.6 + fwd_dir * 2.0,
				box_c - right_dir * 1.6 + fwd_dir * 2.0,
				box_c - right_dir * 1.6 - fwd_dir * 2.0,
			])
			draw_polyline(box_pts, color, 1.2, true)
		TacticalTypes.SoldierRole.DRIVER_MECHANIC, TacticalTypes.SoldierRole.GUNNER_OPERATOR:
			# Vehicle crew symbol: circle with role code (МВ / ОН)
			draw_arc(center, 6.2, 0.0, TAU, 18, color, 1.6, true)
			_draw_centered_text(center, get_role_short_code(role), 7, color)
		_:
			# Rifleman (Стрелок): classic Russian Armed Forces rifleman dot + forward arrow
			var tail: Vector2 = center - fwd_dir * 4.8
			var tip: Vector2 = center + fwd_dir * 6.5
			draw_circle(tail, 2.2, color)
			draw_line(tail, tip, color, 1.7, true)
			draw_line(tip - fwd_dir * 3.2 - right_dir * 3.2, tip, color, 1.6, true)
			draw_line(tip - fwd_dir * 3.2 + right_dir * 3.2, tip, color, 1.6, true)

	if not entity.is_active:
		_draw_inactive_cross(center, 7.5)
	elif entity.max_hp > 0.0 and entity.hp < entity.max_hp:
		_draw_hp_bar(center + Vector2(0.0, 10.5), 18.0, 2.5, entity.hp / entity.max_hp)


func _draw_hp_bar(center: Vector2, width: float, height: float, ratio: float) -> void:
	var clamped_ratio: float = clampf(ratio, 0.0, 1.0)
	var bg_rect: Rect2 = Rect2(center - Vector2(width * 0.5, height * 0.5), Vector2(width, height))
	draw_rect(bg_rect, Color(0.06, 0.08, 0.07, 0.88), true)
	var fill_color: Color = Color(0.28, 0.88, 0.44, 0.95)
	if clamped_ratio <= 0.30:
		fill_color = Color(0.95, 0.28, 0.24, 0.95)
	elif clamped_ratio <= 0.60:
		fill_color = Color(0.96, 0.80, 0.24, 0.95)
	var fill_rect: Rect2 = Rect2(bg_rect.position, Vector2(width * clamped_ratio, height))
	draw_rect(fill_rect, fill_color, true)


func _draw_active_tracers() -> void:
	var radar_c: Vector2 = get_radar_center()
	var clip_r: float = get_radar_radius() - 3.0
	for entry: Dictionary in _active_tracers:
		var ttl: float = float(entry["ttl"])
		var max_ttl: float = maxf(float(entry["max_ttl"]), 0.001)
		var alpha: float = clampf(ttl / max_ttl, 0.0, 1.0)
		var base_col: Color = entry["color"] as Color
		var col: Color = Color(base_col.r, base_col.g, base_col.b, alpha * 0.90)
		var p0: Vector2 = world_xz_to_local(entry["from_xz"] as Vector2)
		var p1: Vector2 = world_xz_to_local(entry["to_xz"] as Vector2)
		_draw_clipped_line(p0, p1, radar_c, clip_r, col, 1.5)
		if bool(entry["hit"]) and _is_point_inside_radar(p1, 5.0):
			draw_circle(p1, 2.4, col)


func _update_active_tracers(delta: float) -> void:
	if _active_tracers.is_empty():
		return
	var idx: int = _active_tracers.size() - 1
	while idx >= 0:
		var entry: Dictionary = _active_tracers[idx]
		var ttl: float = float(entry["ttl"]) - delta
		if ttl <= 0.0:
			_active_tracers.remove_at(idx)
		else:
			entry["ttl"] = ttl
		idx -= 1


func _on_shot_fired(
	_attacker_id: int,
	_target_id: int,
	from_xz: Vector2,
	to_xz: Vector2,
	weapon_kind: int,
	hit: bool,
	_damage: float
) -> void:
	while _active_tracers.size() >= MAX_ACTIVE_TRACERS_2D:
		_active_tracers.remove_at(0)

	_active_tracers.append({
		"from_xz": from_xz,
		"to_xz": to_xz,
		"color": WeaponProfiles.get_tracer_color_for_kind(weapon_kind as WeaponProfiles.WeaponKind),
		"ttl": TRACER_LIFETIME_2D,
		"max_ttl": TRACER_LIFETIME_2D,
		"hit": hit,
	})
	queue_redraw()


func _draw_inactive_cross(center: Vector2, half_extent: float) -> void:
	draw_line(center + Vector2(-half_extent, -half_extent), center + Vector2(half_extent, half_extent), COLOR_INACTIVE_CROSS, 1.8)
	draw_line(center + Vector2(-half_extent, half_extent), center + Vector2(half_extent, -half_extent), COLOR_INACTIVE_CROSS, 1.8)


func _draw_selection_frame(entity: TacticalEntityData) -> void:
	var center: Vector2 = world_xz_to_local(entity.position_xz)
	if not _is_point_inside_radar(center, 6.0):
		return
	var half_extent: Vector2 = Vector2(12.0, 12.0)
	if DeploymentRules.is_vehicle_type(entity.entity_type):
		half_extent = Vector2(22.0, 15.0) if entity.entity_type == TacticalTypes.EntityType.VEHICLE_TANK else Vector2(19.0, 14.0)
	elif entity.entity_type == TacticalTypes.EntityType.TRENCH:
		half_extent = Vector2(44.0, 12.0)

	# Modern tactical corner reticle brackets
	var corner: float = 5.5
	var tl: Vector2 = center - half_extent
	var tr: Vector2 = Vector2(center.x + half_extent.x, center.y - half_extent.y)
	var bl: Vector2 = Vector2(center.x - half_extent.x, center.y + half_extent.y)
	var br: Vector2 = center + half_extent

	draw_line(tl, tl + Vector2(corner, 0.0), COLOR_SELECTION, 2.0)
	draw_line(tl, tl + Vector2(0.0, corner), COLOR_SELECTION, 2.0)
	draw_line(tr, tr + Vector2(-corner, 0.0), COLOR_SELECTION, 2.0)
	draw_line(tr, tr + Vector2(0.0, corner), COLOR_SELECTION, 2.0)
	draw_line(bl, bl + Vector2(corner, 0.0), COLOR_SELECTION, 2.0)
	draw_line(bl, bl + Vector2(0.0, -corner), COLOR_SELECTION, 2.0)
	draw_line(br, br + Vector2(-corner, 0.0), COLOR_SELECTION, 2.0)
	draw_line(br, br + Vector2(0.0, -corner), COLOR_SELECTION, 2.0)


func _draw_dashed_circle(center: Vector2, radius: float, color: Color, width: float, segments: int) -> void:
	var step: float = TAU / float(segments)
	for i: int in range(0, segments, 2):
		var start_angle: float = float(i) * step
		var end_angle: float = start_angle + step * 0.65
		draw_arc(center, radius, start_angle, end_angle, 6, color, width)


func _draw_centered_text(center: Vector2, text: String, font_size: int, color: Color) -> void:
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline_pos: Vector2 = Vector2(
		center.x - text_size.x * 0.5,
		center.y + text_size.y * 0.28
	)
	draw_string(font, baseline_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _handle_left_click(click_pos: Vector2) -> void:
	if placement_tool == DeploymentRules.PlacementTool.SELECT:
		var closest_id: int = _find_closest_entity_id(click_pos)
		if closest_id != BattleState.NO_SELECTION:
			_battle_state.select_entity(closest_id)
		else:
			_battle_state.clear_selection()
		return

	if not _is_point_inside_radar(click_pos, 0.0):
		return

	var map_size: Vector2 = _get_map_size_xz()
	var world_pos: Vector2 = local_to_world_xz(click_pos).clamp(Vector2.ZERO, map_size)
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


func _handle_right_click(click_pos: Vector2) -> void:
	if not _is_point_inside_radar(click_pos, 0.0):
		return

	if placement_tool != DeploymentRules.PlacementTool.SELECT:
		_try_remove_entity_at_radar_pos(click_pos)
		return

	var selected: TacticalEntityData = _battle_state.get_entity(_battle_state.selected_entity_id)
	if selected == null or not selected.is_active or not _is_commandable_ally(selected):
		if _simulation == null or not _simulation.is_running:
			_try_remove_entity_at_radar_pos(click_pos)
		return

	var map_size: Vector2 = _get_map_size_xz()
	var target_xz: Vector2 = local_to_world_xz(click_pos).clamp(Vector2.ZERO, map_size)
	if selected.entity_type == TacticalTypes.EntityType.SOLDIER:
		for ent: TacticalEntityData in _battle_state.get_all_entities():
			if ent != null and ent.entity_type == TacticalTypes.EntityType.TRENCH:
				target_xz = TrenchGeometry.snap_world_point_to_firing_bay(target_xz, ent.position_xz)
				break
	_battle_state.set_destination(selected.id, target_xz)


func _try_remove_entity_at_radar_pos(click_pos: Vector2) -> bool:
	var best_id: int = BattleState.NO_SELECTION
	var best_dist: float = CLICK_SELECT_RADIUS_PX
	for entity: TacticalEntityData in _battle_state.get_all_entities():
		if entity == null or entity.entity_type == TacticalTypes.EntityType.TRENCH:
			continue
		if not _is_entity_visible(entity):
			continue
		var screen_pos: Vector2 = world_xz_to_local(entity.position_xz)
		if not _is_point_inside_radar(screen_pos, 4.0):
			continue
		var dist: float = click_pos.distance_to(screen_pos)
		if dist <= best_dist:
			best_dist = dist
			best_id = entity.id

	if best_id == BattleState.NO_SELECTION:
		return false

	var target: TacticalEntityData = _battle_state.get_entity(best_id)
	if target == null:
		return false
	var removed_name: String = target.display_name
	if _battle_state.remove_entity(target.id):
		placement_feedback.emit("Удалено: %s" % removed_name)
		return true
	return false


func _find_closest_entity_id(click_pos: Vector2) -> int:
	var best_id: int = BattleState.NO_SELECTION
	var best_dist: float = CLICK_SELECT_RADIUS_PX

	for entity: TacticalEntityData in _battle_state.get_all_entities():
		if not _is_entity_visible(entity):
			continue
		var screen_pos: Vector2 = world_xz_to_local(entity.position_xz)
		if not _is_point_inside_radar(screen_pos, 4.0):
			continue
		var dist: float = click_pos.distance_to(screen_pos)
		if dist <= best_dist:
			best_dist = dist
			best_id = entity.id

	return best_id


func _is_entity_visible(entity: TacticalEntityData) -> bool:
	if entity.faction == TacticalTypes.Faction.ENEMY and not entity.is_detected and not show_undetected:
		return false
	return true


func _is_commandable_ally(entity: TacticalEntityData) -> bool:
	if entity.faction != TacticalTypes.Faction.ALLY:
		return false
	return entity.entity_type == TacticalTypes.EntityType.SOLDIER or DeploymentRules.is_vehicle_type(entity.entity_type)


func _get_unit_color(entity: TacticalEntityData) -> Color:
	if not entity.is_active:
		return COLOR_INACTIVE
	if entity.faction == TacticalTypes.Faction.ALLY:
		return COLOR_ALLY
	if not entity.is_detected:
		return COLOR_ENEMY_HIDDEN
	return COLOR_ENEMY


static func get_role_short_code(role: TacticalTypes.SoldierRole) -> String:
	match role:
		TacticalTypes.SoldierRole.SQUAD_LEADER:
			return "К"
		TacticalTypes.SoldierRole.GRENADIER:
			return "Г"
		TacticalTypes.SoldierRole.GRENADIER_ASSISTANT:
			return "ПГ"
		TacticalTypes.SoldierRole.MACHINE_GUNNER:
			return "П"
		TacticalTypes.SoldierRole.RIFLEMAN:
			return "С"
		TacticalTypes.SoldierRole.SENIOR_RIFLEMAN:
			return "СС"
		TacticalTypes.SoldierRole.DRIVER_MECHANIC:
			return "МВ"
		TacticalTypes.SoldierRole.GUNNER_OPERATOR:
			return "ОН"
		TacticalTypes.SoldierRole.SNIPER:
			return "СН"
		_:
			return "?"


func _get_role_short_code(role: TacticalTypes.SoldierRole) -> String:
	return get_role_short_code(role)


func _get_map_size_xz() -> Vector2:
	if _battle_state != null and _battle_state.map_size_xz.x > 0.0 and _battle_state.map_size_xz.y > 0.0:
		return _battle_state.map_size_xz
	return Vector2(260.0, 260.0)


func _disconnect_battle_state(state: BattleState) -> void:
	if state.entity_added.is_connected(_on_entity_changed):
		state.entity_added.disconnect(_on_entity_changed)
	if state.entity_updated.is_connected(_on_entity_changed):
		state.entity_updated.disconnect(_on_entity_changed)
	if state.entity_removed.is_connected(_on_entity_id_changed):
		state.entity_removed.disconnect(_on_entity_id_changed)
	if state.selection_changed.is_connected(_on_entity_id_changed):
		state.selection_changed.disconnect(_on_entity_id_changed)
	if state.scenario_loaded.is_connected(_on_scenario_loaded):
		state.scenario_loaded.disconnect(_on_scenario_loaded)


func _on_entity_changed(_entity: TacticalEntityData) -> void:
	queue_redraw()


func _on_entity_id_changed(_entity_id: int) -> void:
	queue_redraw()


func _on_scenario_loaded() -> void:
	_active_tracers.clear()
	queue_redraw()
