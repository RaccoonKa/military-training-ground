class_name MinimapView
extends Control

enum InteractionMode {
	SELECT,
	PLACE_MINE,
	PLACE_BARBED_WIRE,
}

const MAP_PADDING_PX: float = 20.0
const GRID_STEP_METERS: float = 10.0
const CLICK_SELECT_RADIUS_PX: float = 18.0
const MINE_EFFECT_RADIUS: float = 3.0
const BARBED_WIRE_EFFECT_RADIUS: float = 4.0

const COLOR_OUTER_BG: Color = Color(0.08, 0.10, 0.09, 1.0)
const COLOR_MAP_BG: Color = Color(0.13, 0.16, 0.14, 1.0)
const COLOR_GRID: Color = Color(0.24, 0.30, 0.26, 0.65)
const COLOR_BORDER: Color = Color(0.50, 0.58, 0.52, 0.95)
const COLOR_AXIS_TEXT: Color = Color(0.68, 0.74, 0.68, 0.85)
const COLOR_ALLY: Color = Color(0.26, 0.68, 0.88, 1.0)
const COLOR_ENEMY: Color = Color(0.88, 0.30, 0.30, 1.0)
const COLOR_ENEMY_HIDDEN: Color = Color(0.88, 0.30, 0.30, 0.42)
const COLOR_TRENCH: Color = Color(0.60, 0.55, 0.42, 0.95)
const COLOR_ENGINEERING: Color = Color(0.86, 0.74, 0.34, 1.0)
const COLOR_ENGINEERING_FILL: Color = Color(0.86, 0.74, 0.34, 0.16)
const COLOR_SELECTION: Color = Color(1.0, 0.95, 0.40, 1.0)
const COLOR_DESTINATION: Color = Color(0.45, 0.92, 1.0, 0.90)
const COLOR_LABEL_DARK: Color = Color(0.05, 0.07, 0.06, 1.0)
const COLOR_LABEL_LIGHT: Color = Color(0.95, 0.97, 0.95, 1.0)
const COLOR_INACTIVE: Color = Color(0.46, 0.48, 0.46, 0.80)
const COLOR_INACTIVE_CROSS: Color = Color(0.84, 0.86, 0.84, 0.92)

var interaction_mode: InteractionMode = InteractionMode.SELECT
var show_undetected: bool = false

var _battle_state: BattleState = null
var _placed_mine_index: int = 1
var _placed_wire_index: int = 1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true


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


func set_interaction_mode(mode: InteractionMode) -> void:
	interaction_mode = mode


func set_show_undetected(enabled: bool) -> void:
	if show_undetected == enabled:
		return
	show_undetected = enabled
	queue_redraw()


func get_map_rect() -> Rect2:
	var map_size: Vector2 = _get_map_size_xz()
	var available_w: float = maxf(size.x - MAP_PADDING_PX * 2.0, 1.0)
	var available_h: float = maxf(size.y - MAP_PADDING_PX * 2.0, 1.0)
	var scale_factor: float = minf(available_w / map_size.x, available_h / map_size.y)
	var rect_size: Vector2 = Vector2(map_size.x * scale_factor, map_size.y * scale_factor)
	var rect_pos: Vector2 = (size - rect_size) * 0.5
	return Rect2(rect_pos, rect_size)


func world_xz_to_local(pos_xz: Vector2) -> Vector2:
	var map_rect: Rect2 = get_map_rect()
	var map_size: Vector2 = _get_map_size_xz()
	var nx: float = pos_xz.x / map_size.x
	var nz: float = pos_xz.y / map_size.y
	return Vector2(
		map_rect.position.x + nx * map_rect.size.x,
		map_rect.position.y + nz * map_rect.size.y
	)


func local_to_world_xz(local_pos: Vector2) -> Vector2:
	var map_rect: Rect2 = get_map_rect()
	var map_size: Vector2 = _get_map_size_xz()
	if map_rect.size.x <= 0.0 or map_rect.size.y <= 0.0:
		return Vector2.ZERO
	var nx: float = (local_pos.x - map_rect.position.x) / map_rect.size.x
	var nz: float = (local_pos.y - map_rect.position.y) / map_rect.size.y
	return Vector2(nx * map_size.x, nz * map_size.y)


func _gui_input(event: InputEvent) -> void:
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


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_OUTER_BG, true)

	var map_rect: Rect2 = get_map_rect()
	var map_size: Vector2 = _get_map_size_xz()
	draw_rect(map_rect, COLOR_MAP_BG, true)
	_draw_grid(map_rect, map_size)
	draw_rect(map_rect, COLOR_BORDER, false, 2.0)

	if _battle_state == null:
		return

	var pixels_per_meter: float = map_rect.size.x / map_size.x
	var entities: Array[TacticalEntityData] = _battle_state.get_all_entities()

	# Pass 1: Trenches
	for entity: TacticalEntityData in entities:
		if entity.entity_type == TacticalTypes.EntityType.TRENCH and _is_entity_visible(entity):
			_draw_trench(entity, pixels_per_meter)

	# Pass 2: Obstacles (barbed wire & mines)
	for entity: TacticalEntityData in entities:
		if not _is_entity_visible(entity):
			continue
		if entity.entity_type == TacticalTypes.EntityType.BARBED_WIRE:
			_draw_barbed_wire(entity, pixels_per_meter)
		elif entity.entity_type == TacticalTypes.EntityType.MINE:
			_draw_mine(entity, pixels_per_meter)

	# Pass 3: Destinations
	for entity: TacticalEntityData in entities:
		if entity.has_destination and _is_entity_visible(entity):
			_draw_destination(entity)

	# Pass 4: Vehicles and soldiers
	for entity: TacticalEntityData in entities:
		if not _is_entity_visible(entity):
			continue
		if entity.entity_type == TacticalTypes.EntityType.VEHICLE_BTR or entity.entity_type == TacticalTypes.EntityType.VEHICLE_BMP:
			_draw_vehicle(entity)
		elif entity.entity_type == TacticalTypes.EntityType.SOLDIER:
			_draw_soldier(entity)

	# Pass 5: Selection highlight
	var selected: TacticalEntityData = _battle_state.get_entity(_battle_state.selected_entity_id)
	if selected != null and _is_entity_visible(selected):
		_draw_selection_frame(selected)


func _draw_grid(map_rect: Rect2, map_size: Vector2) -> void:
	var font: Font = ThemeDB.fallback_font
	var font_size: int = 10
	var step: float = GRID_STEP_METERS
	if maxf(map_size.x, map_size.y) >= 240.0:
		step = 40.0
	elif maxf(map_size.x, map_size.y) >= 150.0:
		step = 20.0

	var x: float = step
	while x < map_size.x:
		var top: Vector2 = world_xz_to_local(Vector2(x, 0.0))
		var bottom: Vector2 = world_xz_to_local(Vector2(x, map_size.y))
		draw_line(top, bottom, COLOR_GRID, 1.0)
		if font != null and top.x + 22.0 < map_rect.end.x:
			draw_string(font, top + Vector2(2.0, 11.0), "%d" % int(x), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, COLOR_AXIS_TEXT)
		x += step

	var z: float = step
	while z < map_size.y:
		var left: Vector2 = world_xz_to_local(Vector2(0.0, z))
		var right: Vector2 = world_xz_to_local(Vector2(map_size.x, z))
		draw_line(left, right, COLOR_GRID, 1.0)
		if font != null:
			draw_string(font, left + Vector2(3.0, -3.0), "%d" % int(z), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, COLOR_AXIS_TEXT)
		z += step

	if font != null:
		draw_string(font, map_rect.position + Vector2(4.0, 12.0), "0 м", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, COLOR_AXIS_TEXT)


func _draw_trench(entity: TacticalEntityData, pixels_per_meter: float) -> void:
	var local_centerline: PackedVector2Array = TrenchGeometry.get_centerline_points()
	var screen_pts: PackedVector2Array = PackedVector2Array()
	screen_pts.resize(local_centerline.size())
	for i: int in range(local_centerline.size()):
		screen_pts[i] = world_xz_to_local(entity.position_xz + local_centerline[i])

	var outer_width: float = maxf(3.2 * pixels_per_meter, 6.0)
	var inner_width: float = maxf(1.8 * pixels_per_meter, 3.0)
	draw_polyline(screen_pts, COLOR_TRENCH, outer_width, true)
	draw_polyline(screen_pts, Color(0.18, 0.16, 0.12, 0.92), inner_width, true)

	# Forward tactical ticks along firing bays (segments where local Z < 0)
	for i: int in range(local_centerline.size() - 1):
		var a_local: Vector2 = local_centerline[i]
		var b_local: Vector2 = local_centerline[i + 1]
		if a_local.y < 0.0 and b_local.y < 0.0 and absf(a_local.y - b_local.y) < 0.1:
			var mid_screen: Vector2 = screen_pts[i].lerp(screen_pts[i + 1], 0.5)
			draw_line(mid_screen + Vector2(0.0, -outer_width * 0.5), mid_screen + Vector2(0.0, -outer_width * 0.5 - 4.0), COLOR_TRENCH, 1.5)


func _draw_barbed_wire(entity: TacticalEntityData, pixels_per_meter: float) -> void:
	var center: Vector2 = world_xz_to_local(entity.position_xz)
	if entity.effect_radius > 0.0:
		var radius_px: float = entity.effect_radius * pixels_per_meter
		draw_circle(center, radius_px, COLOR_ENGINEERING_FILL)
		draw_arc(center, radius_px, 0.0, TAU, 32, Color(COLOR_ENGINEERING.r, COLOR_ENGINEERING.g, COLOR_ENGINEERING.b, 0.55), 1.0)

	var half_w: float = maxf(entity.effect_radius * pixels_per_meter * 0.85, 14.0)
	var cross_r: float = 4.0
	var count: int = 3
	for i: int in range(count):
		var t: float = float(i) / float(count - 1) if count > 1 else 0.5
		var cx: float = center.x - half_w + t * half_w * 2.0
		var pt: Vector2 = Vector2(cx, center.y)
		draw_line(pt + Vector2(-cross_r, -cross_r), pt + Vector2(cross_r, cross_r), COLOR_ENGINEERING, 1.8)
		draw_line(pt + Vector2(-cross_r, cross_r), pt + Vector2(cross_r, -cross_r), COLOR_ENGINEERING, 1.8)
	draw_line(Vector2(center.x - half_w, center.y), Vector2(center.x + half_w, center.y), COLOR_ENGINEERING, 1.2)


func _draw_mine(entity: TacticalEntityData, pixels_per_meter: float) -> void:
	var center: Vector2 = world_xz_to_local(entity.position_xz)
	if not entity.is_active:
		draw_circle(center, 4.0, COLOR_INACTIVE)
		_draw_inactive_cross(center, 6.0)
		return

	if entity.effect_radius > 0.0:
		var radius_px: float = entity.effect_radius * pixels_per_meter
		draw_circle(center, radius_px, COLOR_ENGINEERING_FILL)
		_draw_dashed_circle(center, radius_px, Color(COLOR_ENGINEERING.r, COLOR_ENGINEERING.g, COLOR_ENGINEERING.b, 0.70), 1.2, 16)

	draw_circle(center, 4.5, COLOR_ENGINEERING)
	draw_line(center + Vector2(-3.0, -3.0), center + Vector2(3.0, 3.0), COLOR_LABEL_DARK, 1.5)
	draw_line(center + Vector2(-3.0, 3.0), center + Vector2(3.0, -3.0), COLOR_LABEL_DARK, 1.5)


func _draw_destination(entity: TacticalEntityData) -> void:
	var start_pt: Vector2 = world_xz_to_local(entity.position_xz)
	var end_pt: Vector2 = world_xz_to_local(entity.destination_xz)
	draw_line(start_pt, end_pt, COLOR_DESTINATION, 1.8)
	draw_line(end_pt + Vector2(-5.0, -5.0), end_pt + Vector2(5.0, 5.0), COLOR_DESTINATION, 2.0)
	draw_line(end_pt + Vector2(-5.0, 5.0), end_pt + Vector2(5.0, -5.0), COLOR_DESTINATION, 2.0)


func _draw_vehicle(entity: TacticalEntityData) -> void:
	var center: Vector2 = world_xz_to_local(entity.position_xz)
	var color: Color = _get_unit_color(entity)
	var half_size: Vector2 = Vector2(18.0, 11.0)
	var rect: Rect2 = Rect2(center - half_size, half_size * 2.0)

	draw_rect(rect, Color(color.r, color.g, color.b, 0.30), true)
	draw_rect(rect, color, false, 2.0)

	var label_text: String = "БТР" if entity.entity_type == TacticalTypes.EntityType.VEHICLE_BTR else "БМП"
	_draw_centered_text(center, label_text, 11, COLOR_LABEL_LIGHT)

	if not entity.is_active:
		_draw_inactive_cross(center, 11.0)


func _draw_soldier(entity: TacticalEntityData) -> void:
	var center: Vector2 = world_xz_to_local(entity.position_xz)
	var color: Color = _get_unit_color(entity)
	var radius: float = 9.5

	draw_circle(center, radius, color)
	draw_arc(center, radius, 0.0, TAU, 24, COLOR_LABEL_LIGHT, 1.2)

	var role_code: String = _get_role_short_code(entity.soldier_role)
	_draw_centered_text(center, role_code, 10, COLOR_LABEL_DARK)

	if not entity.is_active:
		_draw_inactive_cross(center, 8.0)


func _draw_inactive_cross(center: Vector2, half_extent: float) -> void:
	draw_line(
		center + Vector2(-half_extent, -half_extent),
		center + Vector2(half_extent, half_extent),
		COLOR_INACTIVE_CROSS,
		2.0
	)
	draw_line(
		center + Vector2(-half_extent, half_extent),
		center + Vector2(half_extent, -half_extent),
		COLOR_INACTIVE_CROSS,
		2.0
	)


func _draw_selection_frame(entity: TacticalEntityData) -> void:
	var center: Vector2 = world_xz_to_local(entity.position_xz)
	var half_extent: Vector2 = Vector2(14.0, 14.0)
	if entity.entity_type == TacticalTypes.EntityType.VEHICLE_BTR or entity.entity_type == TacticalTypes.EntityType.VEHICLE_BMP:
		half_extent = Vector2(23.0, 16.0)
	elif entity.entity_type == TacticalTypes.EntityType.TRENCH:
		half_extent = Vector2(56.0, 14.0)

	var rect: Rect2 = Rect2(center - half_extent, half_extent * 2.0)
	draw_rect(rect, COLOR_SELECTION, false, 2.2)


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
	if interaction_mode == InteractionMode.SELECT:
		var closest_id: int = _find_closest_entity_id(click_pos)
		if closest_id != BattleState.NO_SELECTION:
			_battle_state.select_entity(closest_id)
		else:
			_battle_state.clear_selection()
		return

	var map_rect: Rect2 = get_map_rect()
	if not map_rect.has_point(click_pos):
		return

	var map_size: Vector2 = _get_map_size_xz()
	var world_pos: Vector2 = local_to_world_xz(click_pos).clamp(Vector2.ZERO, map_size)

	var entity: TacticalEntityData = TacticalEntityData.new()
	entity.faction = TacticalTypes.Faction.ALLY
	entity.soldier_role = TacticalTypes.SoldierRole.NONE
	entity.control_mode = TacticalTypes.ControlMode.MANUAL
	entity.position_xz = world_pos
	entity.is_detected = true
	entity.is_active = true

	if interaction_mode == InteractionMode.PLACE_MINE:
		entity.entity_type = TacticalTypes.EntityType.MINE
		entity.effect_radius = MINE_EFFECT_RADIUS
		entity.display_name = "Мина (уст. %d)" % _placed_mine_index
		_placed_mine_index += 1
	elif interaction_mode == InteractionMode.PLACE_BARBED_WIRE:
		entity.entity_type = TacticalTypes.EntityType.BARBED_WIRE
		entity.effect_radius = BARBED_WIRE_EFFECT_RADIUS
		entity.display_name = "Колючая проволока (уст. %d)" % _placed_wire_index
		_placed_wire_index += 1

	_battle_state.add_entity(entity)


func _handle_right_click(click_pos: Vector2) -> void:
	if interaction_mode != InteractionMode.SELECT:
		return

	var map_rect: Rect2 = get_map_rect()
	if not map_rect.has_point(click_pos):
		return

	var selected: TacticalEntityData = _battle_state.get_entity(_battle_state.selected_entity_id)
	if selected == null or not selected.is_active or not _is_commandable_ally(selected):
		return

	var map_size: Vector2 = _get_map_size_xz()
	var target_xz: Vector2 = local_to_world_xz(click_pos).clamp(Vector2.ZERO, map_size)
	_battle_state.set_destination(selected.id, target_xz)


func _find_closest_entity_id(click_pos: Vector2) -> int:
	var best_id: int = BattleState.NO_SELECTION
	var best_dist: float = CLICK_SELECT_RADIUS_PX

	for entity: TacticalEntityData in _battle_state.get_all_entities():
		if not _is_entity_visible(entity):
			continue
		var screen_pos: Vector2 = world_xz_to_local(entity.position_xz)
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
	return (
		entity.entity_type == TacticalTypes.EntityType.SOLDIER
		or entity.entity_type == TacticalTypes.EntityType.VEHICLE_BTR
		or entity.entity_type == TacticalTypes.EntityType.VEHICLE_BMP
	)


func _get_unit_color(entity: TacticalEntityData) -> Color:
	if not entity.is_active:
		return COLOR_INACTIVE
	if entity.faction == TacticalTypes.Faction.ALLY:
		return COLOR_ALLY
	if not entity.is_detected:
		return COLOR_ENEMY_HIDDEN
	return COLOR_ENEMY


func _get_role_short_code(role: TacticalTypes.SoldierRole) -> String:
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
		_:
			return "?"


func _get_map_size_xz() -> Vector2:
	if _battle_state != null and _battle_state.map_size_xz.x > 0.0 and _battle_state.map_size_xz.y > 0.0:
		return _battle_state.map_size_xz
	return Vector2(100.0, 100.0)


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
	queue_redraw()
