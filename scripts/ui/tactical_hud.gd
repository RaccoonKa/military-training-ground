class_name TacticalHud
extends Control

const MINIMAP_COMPACT_SIZE: Vector2 = Vector2(246.0, 246.0)
const MINIMAP_EXPANDED_SIZE: Vector2 = Vector2(460.0, 460.0)
const MAX_EVENT_LOG_LINES: int = 2
const DEFAULT_EVENT_LOG_TEXT: String = "Симуляция на паузе · Space — старт"

signal interaction_mode_changed(mode: MinimapView.InteractionMode)
signal placement_tool_changed(tool: DeploymentRules.PlacementTool, role: TacticalTypes.SoldierRole, vehicle_variant: String)
signal show_undetected_changed(enabled: bool)
signal show_ai_paths_changed(enabled: bool)
signal scenario_selected(scenario_index: int)
signal auto_deploy_requested()
signal reset_requested()
signal menu_requested()

@onready var uav_overlay: UavOverlay = $UavOverlay
@onready var menu_button: Button = $RootMargin/OverlayRoot/TopBarRow/SimPill/SimHBox/MenuButton
@onready var sim_toggle_button: Button = $RootMargin/OverlayRoot/TopBarRow/SimPill/SimHBox/SimToggleButton
@onready var sim_reset_button: Button = $RootMargin/OverlayRoot/TopBarRow/SimPill/SimHBox/SimResetButton
@onready var sim_status_label: Label = $RootMargin/OverlayRoot/TopBarRow/SimPill/SimHBox/SimStatusLabel
@onready var sim_mode_option: OptionButton = $RootMargin/OverlayRoot/TopBarRow/ModePill/ModeHBox/SimModeOption
@onready var drone_view_button: Button = $RootMargin/OverlayRoot/TopBarRow/ModePill/ModeHBox/DroneViewButton

@onready var engineering_menu_button: Button = $RootMargin/OverlayRoot/TopBarRow/ToolsPill/ToolsHBox/EngineeringMenuButton
@onready var view_menu_button: Button = $RootMargin/OverlayRoot/TopBarRow/ToolsPill/ToolsHBox/ViewMenuButton
@onready var squad_drawer_button: Button = $RootMargin/OverlayRoot/TopBarRow/SquadTogglePill/SquadDrawerButton

@onready var engineering_dropdown: PanelContainer = $RootMargin/OverlayRoot/EngineeringDropdown
@onready var mode_select_button: Button = $RootMargin/OverlayRoot/EngineeringDropdown/EngVBox/ModeActionRow/ModeSelectButton
@onready var auto_deploy_button: Button = $RootMargin/OverlayRoot/EngineeringDropdown/EngVBox/ModeActionRow/AutoDeployButton
@onready var ally_header_label: Label = $RootMargin/OverlayRoot/EngineeringDropdown/EngVBox/AllyHeaderLabel
@onready var ally_role_option: OptionButton = $RootMargin/OverlayRoot/EngineeringDropdown/EngVBox/AllySoldierRow/AllyRoleOption
@onready var place_ally_soldier_button: Button = $RootMargin/OverlayRoot/EngineeringDropdown/EngVBox/AllySoldierRow/PlaceAllySoldierButton
@onready var ally_vehicle_option: OptionButton = $RootMargin/OverlayRoot/EngineeringDropdown/EngVBox/AllyVehicleRow/AllyVehicleOption
@onready var place_ally_vehicle_button: Button = $RootMargin/OverlayRoot/EngineeringDropdown/EngVBox/AllyVehicleRow/PlaceAllyVehicleButton
@onready var mode_mine_button: Button = $RootMargin/OverlayRoot/EngineeringDropdown/EngVBox/ObstaclesRow/ModeMineButton
@onready var mode_wire_button: Button = $RootMargin/OverlayRoot/EngineeringDropdown/EngVBox/ObstaclesRow/ModeWireButton
@onready var enemy_header_label: Label = $RootMargin/OverlayRoot/EngineeringDropdown/EngVBox/EnemyHeaderLabel
@onready var enemy_role_option: OptionButton = $RootMargin/OverlayRoot/EngineeringDropdown/EngVBox/EnemySoldierRow/EnemyRoleOption
@onready var place_enemy_soldier_button: Button = $RootMargin/OverlayRoot/EngineeringDropdown/EngVBox/EnemySoldierRow/PlaceEnemySoldierButton
@onready var enemy_vehicle_option: OptionButton = $RootMargin/OverlayRoot/EngineeringDropdown/EngVBox/EnemyVehicleRow/EnemyVehicleOption
@onready var place_enemy_vehicle_button: Button = $RootMargin/OverlayRoot/EngineeringDropdown/EngVBox/EnemyVehicleRow/PlaceEnemyVehicleButton

@onready var view_dropdown: PanelContainer = $RootMargin/OverlayRoot/ViewDropdown
@onready var show_undetected_check: CheckBox = $RootMargin/OverlayRoot/ViewDropdown/ViewVBox/ShowUndetectedCheck
@onready var show_ai_paths_check: CheckBox = $RootMargin/OverlayRoot/ViewDropdown/ViewVBox/ShowAiPathsCheck
@onready var combat_enabled_check: CheckBox = $RootMargin/OverlayRoot/ViewDropdown/ViewVBox/CombatEnabledCheck
@onready var show_radar_check: CheckBox = $RootMargin/OverlayRoot/ViewDropdown/ViewVBox/ShowRadarCheck
@onready var show_events_check: CheckBox = $RootMargin/OverlayRoot/ViewDropdown/ViewVBox/ShowEventsCheck
@onready var show_uav_telemetry_check: CheckBox = $RootMargin/OverlayRoot/ViewDropdown/ViewVBox/ShowUavTelemetryCheck
@onready var scenario_option: OptionButton = $RootMargin/OverlayRoot/ViewDropdown/ViewVBox/ScenarioOption

@onready var squad_drawer: PanelContainer = $RootMargin/OverlayRoot/RightColumn/SquadDrawer
@onready var squad_unit_list: ItemList = $RootMargin/OverlayRoot/RightColumn/SquadDrawer/SquadVBox/SquadUnitList
@onready var card_panel: PanelContainer = $RootMargin/OverlayRoot/RightColumn/CardPanel
@onready var close_card_button: Button = $RootMargin/OverlayRoot/RightColumn/CardPanel/CardVBox/CardHeaderHBox/CloseCardButton
@onready var card_details_label: Label = $RootMargin/OverlayRoot/RightColumn/CardPanel/CardVBox/CardDetailsLabel
@onready var control_mode_button: Button = $RootMargin/OverlayRoot/RightColumn/CardPanel/CardVBox/CardActionsHBox/ControlModeButton
@onready var clear_destination_button: Button = $RootMargin/OverlayRoot/RightColumn/CardPanel/CardVBox/CardActionsHBox/ClearDestinationButton
@onready var delete_entity_button: Button = $RootMargin/OverlayRoot/RightColumn/CardPanel/CardVBox/CardActionsHBox/DeleteEntityButton

@onready var radar_dock: Control = $RootMargin/OverlayRoot/RadarDock
@onready var minimap_toggle_button: Button = $RootMargin/OverlayRoot/RadarDock/MinimapToggleButton
@onready var minimap_view: MinimapView = $RootMargin/OverlayRoot/RadarDock/MinimapView
@onready var event_toast: PanelContainer = $RootMargin/OverlayRoot/EventToast
@onready var event_log_label: Label = $RootMargin/OverlayRoot/EventToast/EventLogLabel

var _battle_state: BattleState = null
var _simulation: TacticalSimulation = null
var _camera: RtsCamera = null
var _is_minimap_expanded: bool = false
var _event_log_lines: PackedStringArray = PackedStringArray()
var _active_placement_tool: DeploymentRules.PlacementTool = DeploymentRules.PlacementTool.SELECT


func _ready() -> void:
	_apply_modern_button_styles()
	_populate_vehicle_options()

	menu_button.pressed.connect(_on_menu_button_pressed)
	sim_toggle_button.pressed.connect(_on_sim_toggle_pressed)
	sim_reset_button.pressed.connect(_on_sim_reset_pressed)
	sim_mode_option.item_selected.connect(_on_sim_mode_option_selected)
	drone_view_button.pressed.connect(_on_drone_view_button_pressed)
	engineering_menu_button.pressed.connect(_on_engineering_menu_pressed)
	auto_deploy_button.pressed.connect(_on_auto_deploy_pressed)
	view_menu_button.pressed.connect(_on_view_menu_pressed)
	squad_drawer_button.pressed.connect(_on_squad_drawer_pressed)

	mode_select_button.pressed.connect(_on_mode_select_pressed)
	place_ally_soldier_button.pressed.connect(_on_place_ally_soldier_pressed)
	place_ally_vehicle_button.pressed.connect(_on_place_ally_vehicle_pressed)
	mode_mine_button.pressed.connect(_on_mode_mine_pressed)
	mode_wire_button.pressed.connect(_on_mode_wire_pressed)
	place_enemy_soldier_button.pressed.connect(_on_place_enemy_soldier_pressed)
	place_enemy_vehicle_button.pressed.connect(_on_place_enemy_vehicle_pressed)
	ally_role_option.item_selected.connect(_on_ally_role_changed)
	enemy_role_option.item_selected.connect(_on_enemy_role_changed)
	ally_vehicle_option.item_selected.connect(_on_ally_vehicle_option_changed)
	enemy_vehicle_option.item_selected.connect(_on_enemy_vehicle_option_changed)

	show_undetected_check.toggled.connect(_on_show_undetected_toggled)
	show_ai_paths_check.toggled.connect(_on_show_ai_paths_toggled)
	combat_enabled_check.toggled.connect(_on_combat_enabled_toggled)
	show_radar_check.toggled.connect(_on_show_radar_toggled)
	show_events_check.toggled.connect(_on_show_events_toggled)
	show_uav_telemetry_check.toggled.connect(_on_show_uav_telemetry_toggled)
	scenario_option.item_selected.connect(_on_scenario_option_selected)

	minimap_toggle_button.pressed.connect(_on_minimap_toggle_pressed)
	minimap_view.placement_feedback.connect(show_status_message)
	squad_unit_list.item_selected.connect(_on_squad_item_selected)
	close_card_button.pressed.connect(_on_close_card_pressed)
	control_mode_button.pressed.connect(_on_control_mode_button_pressed)
	clear_destination_button.pressed.connect(_on_clear_destination_button_pressed)
	delete_entity_button.pressed.connect(_on_delete_entity_button_pressed)

	_apply_minimap_size()
	set_placement_tool(DeploymentRules.PlacementTool.SELECT)
	_update_sim_toggle_button()
	_sync_sim_mode_option()
	_sync_drone_view_button()
	_refresh_deployment_limits()
	clear_event_log()
	_refresh_selected_card()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed:
			_close_dropdowns()
	elif event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if not key_event.pressed or key_event.echo:
			return
		if key_event.keycode == KEY_SPACE and _simulation != null:
			_simulation.toggle_running()
			get_viewport().set_input_as_handled()
		elif key_event.keycode == KEY_ESCAPE:
			_close_dropdowns()
			if _battle_state != null:
				_battle_state.clear_selection()
			get_viewport().set_input_as_handled()


func bind_battle_state(state: BattleState) -> void:
	if _battle_state != null:
		_disconnect_battle_state(_battle_state)

	_battle_state = state
	minimap_view.bind_battle_state(_battle_state)

	if _battle_state != null:
		_battle_state.entity_added.connect(_on_entity_changed)
		_battle_state.entity_updated.connect(_on_entity_changed)
		_battle_state.entity_removed.connect(_on_entity_removed)
		_battle_state.selection_changed.connect(_on_selection_changed)
		_battle_state.scenario_loaded.connect(_on_scenario_loaded)

	_refresh_squad_list()
	_refresh_deployment_limits()
	_refresh_selected_card()


func bind_simulation(simulation: TacticalSimulation) -> void:
	if _simulation != null:
		_disconnect_simulation(_simulation)

	_simulation = simulation
	minimap_view.bind_simulation(_simulation)
	if _simulation != null:
		_simulation.running_changed.connect(_on_simulation_running_changed)
		_simulation.event_logged.connect(_on_simulation_event_logged)
		_simulation.simulation_mode_changed.connect(_on_simulation_mode_changed)
		_simulation.entity_damaged.connect(_on_entity_damaged)
		if combat_enabled_check != null:
			combat_enabled_check.set_pressed_no_signal(_simulation.is_combat_enabled())

	_update_sim_toggle_button()
	_sync_sim_mode_option()
	_refresh_squad_list()
	_refresh_selected_card()


func bind_camera(camera: RtsCamera) -> void:
	if _camera != null and is_instance_valid(_camera):
		if _camera.view_mode_changed.is_connected(_on_camera_view_mode_changed):
			_camera.view_mode_changed.disconnect(_on_camera_view_mode_changed)
	_camera = camera
	if _camera != null and is_instance_valid(_camera):
		_camera.view_mode_changed.connect(_on_camera_view_mode_changed)
	if minimap_view != null:
		minimap_view.bind_camera(camera)
	if uav_overlay != null:
		uav_overlay.bind_camera(camera)
	_sync_drone_view_button()


func set_combat_enabled(enabled: bool) -> void:
	if combat_enabled_check != null:
		combat_enabled_check.set_pressed_no_signal(enabled)
	if _simulation != null:
		_simulation.set_combat_enabled(enabled)


func set_simulation_mode(mode: TacticalSimulation.SimulationMode) -> void:
	if _simulation != null:
		_simulation.set_simulation_mode(mode)
	_sync_sim_mode_option()


func set_show_ai_paths(enabled: bool) -> void:
	if show_ai_paths_check != null:
		show_ai_paths_check.set_pressed_no_signal(enabled)
	minimap_view.set_show_ai_paths(enabled)
	show_ai_paths_changed.emit(enabled)


func clear_event_log() -> void:
	_event_log_lines.clear()
	if event_log_label != null:
		event_log_label.text = DEFAULT_EVENT_LOG_TEXT


func show_status_message(message: String) -> void:
	if message.is_empty():
		return
	_on_simulation_event_logged(message)


func set_placement_tool(tool: DeploymentRules.PlacementTool) -> void:
	_active_placement_tool = tool
	var role: TacticalTypes.SoldierRole = _get_selected_role_for_tool(tool)
	var variant: String = _get_selected_vehicle_variant_for_tool(tool)
	_sync_placement_buttons(tool)
	minimap_view.set_placement_tool(tool, role, variant)
	placement_tool_changed.emit(tool, role, variant)

	match tool:
		DeploymentRules.PlacementTool.PLACE_MINE:
			interaction_mode_changed.emit(MinimapView.InteractionMode.PLACE_MINE)
		DeploymentRules.PlacementTool.PLACE_BARBED_WIRE:
			interaction_mode_changed.emit(MinimapView.InteractionMode.PLACE_BARBED_WIRE)
		_:
			interaction_mode_changed.emit(MinimapView.InteractionMode.SELECT)

	engineering_menu_button.text = "Расстановка: %s ▾" % _format_tool_short_name(tool, variant)


func set_selected_scenario_index(index: int) -> void:
	if scenario_option != null and index >= 0 and index < scenario_option.item_count:
		scenario_option.select(index)


func set_minimap_expanded(expanded: bool) -> void:
	if _is_minimap_expanded == expanded:
		return
	_is_minimap_expanded = expanded
	_apply_minimap_size()


func is_minimap_expanded() -> bool:
	return _is_minimap_expanded


func _apply_modern_button_styles() -> void:
	var btn_normal: StyleBoxFlat = _make_button_box(Color(0.09, 0.11, 0.105, 0.92), Color(0.24, 0.30, 0.28, 0.72))
	var btn_hover: StyleBoxFlat = _make_button_box(Color(0.14, 0.17, 0.16, 0.96), Color(0.38, 0.48, 0.44, 0.90))
	var btn_pressed: StyleBoxFlat = _make_button_box(Color(0.16, 0.27, 0.23, 0.98), Color(0.42, 0.68, 0.56, 0.95))
	var btn_disabled: StyleBoxFlat = _make_button_box(Color(0.06, 0.075, 0.07, 0.55), Color(0.16, 0.20, 0.19, 0.40))

	var standard_buttons: Array[Button] = [
		menu_button,
		sim_reset_button,
		sim_mode_option,
		drone_view_button,
		engineering_menu_button,
		auto_deploy_button,
		view_menu_button,
		squad_drawer_button,
		mode_select_button,
		ally_role_option,
		place_ally_soldier_button,
		ally_vehicle_option,
		place_ally_vehicle_button,
		mode_mine_button,
		mode_wire_button,
		enemy_role_option,
		place_enemy_soldier_button,
		enemy_vehicle_option,
		place_enemy_vehicle_button,
		scenario_option,
		minimap_toggle_button,
		close_card_button,
		control_mode_button,
		clear_destination_button,
		delete_entity_button,
	]
	for btn: Button in standard_buttons:
		btn.add_theme_stylebox_override("normal", btn_normal)
		btn.add_theme_stylebox_override("hover", btn_hover)
		btn.add_theme_stylebox_override("pressed", btn_pressed)
		btn.add_theme_stylebox_override("disabled", btn_disabled)
		btn.add_theme_color_override("font_color", Color(0.88, 0.91, 0.89, 1.0))
		btn.add_theme_color_override("font_hover_color", Color(0.96, 0.98, 0.97, 1.0))
		btn.add_theme_color_override("font_pressed_color", Color(0.96, 0.99, 0.97, 1.0))
		btn.add_theme_color_override("font_disabled_color", Color(0.48, 0.52, 0.50, 0.65))

	var list_bg: StyleBoxFlat = _make_button_box(Color(0.04, 0.052, 0.048, 0.88), Color(0.20, 0.26, 0.24, 0.65))
	squad_unit_list.add_theme_stylebox_override("panel", list_bg)


func _make_button_box(bg: Color, border: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(6)
	box.content_margin_left = 10.0
	box.content_margin_right = 10.0
	box.content_margin_top = 5.0
	box.content_margin_bottom = 5.0
	return box


func _apply_minimap_size() -> void:
	var target_size: Vector2 = MINIMAP_EXPANDED_SIZE if _is_minimap_expanded else MINIMAP_COMPACT_SIZE
	minimap_view.custom_minimum_size = target_size
	radar_dock.offset_top = -target_size.y
	radar_dock.offset_right = target_size.x
	minimap_toggle_button.text = "⤡" if _is_minimap_expanded else "⤢"
	minimap_toggle_button.tooltip_text = "Свернуть радар" if _is_minimap_expanded else "Развернуть радар"
	minimap_view.queue_redraw()


func _update_sim_toggle_button() -> void:
	if sim_toggle_button == null:
		return
	var running: bool = _simulation != null and _simulation.is_running
	sim_toggle_button.text = "Пауза" if running else "Старт"
	sim_status_label.text = "● В БОЮ" if running else "● ПАУЗА"
	sim_status_label.add_theme_color_override(
		"font_color",
		Color(0.32, 0.92, 0.64, 1.0) if running else Color(0.76, 0.78, 0.70, 0.85)
	)

	var accent_bg: Color = Color(0.56, 0.38, 0.12, 0.95) if running else Color(0.14, 0.44, 0.31, 0.96)
	var accent_hover: Color = Color(0.68, 0.46, 0.16, 0.98) if running else Color(0.18, 0.56, 0.40, 0.98)
	var accent_border: Color = Color(0.95, 0.72, 0.30, 0.95) if running else Color(0.36, 0.86, 0.62, 0.95)
	sim_toggle_button.add_theme_stylebox_override("normal", _make_button_box(accent_bg, accent_border))
	sim_toggle_button.add_theme_stylebox_override("hover", _make_button_box(accent_hover, accent_border))
	sim_toggle_button.add_theme_stylebox_override("pressed", _make_button_box(accent_hover, accent_border))


func _sync_placement_buttons(tool: DeploymentRules.PlacementTool) -> void:
	mode_select_button.set_pressed_no_signal(tool == DeploymentRules.PlacementTool.SELECT)
	place_ally_soldier_button.set_pressed_no_signal(tool == DeploymentRules.PlacementTool.PLACE_ALLY_SOLDIER)
	var is_ally_veh: bool = (
		tool == DeploymentRules.PlacementTool.PLACE_ALLY_BTR
		or tool == DeploymentRules.PlacementTool.PLACE_ALLY_BMP
		or tool == DeploymentRules.PlacementTool.PLACE_ALLY_TANK
	)
	place_ally_vehicle_button.set_pressed_no_signal(is_ally_veh)
	mode_mine_button.set_pressed_no_signal(tool == DeploymentRules.PlacementTool.PLACE_MINE)
	mode_wire_button.set_pressed_no_signal(tool == DeploymentRules.PlacementTool.PLACE_BARBED_WIRE)
	place_enemy_soldier_button.set_pressed_no_signal(tool == DeploymentRules.PlacementTool.PLACE_ENEMY_SOLDIER)
	var is_enemy_veh: bool = (
		tool == DeploymentRules.PlacementTool.PLACE_ENEMY_TANK
		or tool == DeploymentRules.PlacementTool.PLACE_ENEMY_BTR
		or tool == DeploymentRules.PlacementTool.PLACE_ENEMY_BMP
	)
	place_enemy_vehicle_button.set_pressed_no_signal(is_enemy_veh)


func _refresh_deployment_limits() -> void:
	var counts: Dictionary = DeploymentRules.get_counts(_battle_state)
	var ally_s: int = int(counts["ally_soldiers"])
	var ally_v: int = int(counts["ally_vehicles"])
	var enemy_s: int = int(counts["enemy_soldiers"])
	var enemy_v: int = int(counts["enemy_vehicles"])
	var mines: int = int(counts["mines"])
	var max_mines: int = int(counts["max_mines"])
	var wires: int = int(counts["wires"])

	ally_header_label.text = "СОЮЗНИКИ · %d/%d · ТЕХНИКА %d/%d" % [
		ally_s,
		DeploymentRules.MAX_ALLY_SOLDIERS,
		ally_v,
		DeploymentRules.MAX_ALLY_VEHICLES,
	]
	place_ally_vehicle_button.disabled = ally_v >= DeploymentRules.MAX_ALLY_VEHICLES
	ally_vehicle_option.disabled = ally_v >= DeploymentRules.MAX_ALLY_VEHICLES

	# Refresh per-role limits (1 each for unique roles, 2 for RIFLEMAN; max 9 total)
	var role_counts: Dictionary[int, int] = DeploymentRules.get_ally_role_counts(_battle_state)
	var first_available_idx: int = -1
	for idx: int in range(ally_role_option.item_count):
		var role_id: int = ally_role_option.get_item_id(idx)
		var role_enum: TacticalTypes.SoldierRole = role_id as TacticalTypes.SoldierRole
		var cur_r: int = role_counts.get(role_id, 0)
		var max_r: int = DeploymentRules.get_ally_role_limit(role_enum)
		var role_title: String = _format_ally_dropdown_role(role_enum)
		ally_role_option.set_item_text(idx, "%s (%d/%d)" % [role_title, cur_r, max_r])
		var is_full: bool = (cur_r >= max_r) or (ally_s >= DeploymentRules.MAX_ALLY_SOLDIERS)
		ally_role_option.set_item_disabled(idx, is_full)
		if not is_full and first_available_idx == -1:
			first_available_idx = idx

	# Auto-advance selected ally role to next free role if current one just filled up
	var sel_idx: int = ally_role_option.selected
	if sel_idx >= 0 and sel_idx < ally_role_option.item_count and ally_role_option.is_item_disabled(sel_idx):
		if first_available_idx != -1:
			ally_role_option.select(first_available_idx)
			if _active_placement_tool == DeploymentRules.PlacementTool.PLACE_ALLY_SOLDIER:
				var next_role: TacticalTypes.SoldierRole = ally_role_option.get_selected_id() as TacticalTypes.SoldierRole
				minimap_view.set_placement_tool(_active_placement_tool, next_role, "")
				placement_tool_changed.emit(_active_placement_tool, next_role, "")

	place_ally_soldier_button.disabled = (ally_s >= DeploymentRules.MAX_ALLY_SOLDIERS) or (first_available_idx == -1)

	mode_mine_button.text = "Мина (%d/%d)" % [mines, max_mines]
	mode_wire_button.text = "Проволока (%d/%d)" % [wires, DeploymentRules.MAX_BARBED_WIRES]
	mode_mine_button.disabled = mines >= max_mines
	mode_wire_button.disabled = wires >= DeploymentRules.MAX_BARBED_WIRES

	enemy_header_label.text = "ПРОТИВНИК · %d/%d · ТЕХНИКА %d/%d" % [
		enemy_s,
		DeploymentRules.MAX_ENEMY_SOLDIERS,
		enemy_v,
		DeploymentRules.MAX_ENEMY_VEHICLES,
	]
	place_enemy_soldier_button.text = "+ Враг"
	place_enemy_soldier_button.disabled = enemy_s >= DeploymentRules.MAX_ENEMY_SOLDIERS

	var enemy_veh_full: bool = enemy_v >= DeploymentRules.MAX_ENEMY_VEHICLES
	place_enemy_vehicle_button.disabled = enemy_veh_full
	enemy_vehicle_option.disabled = enemy_veh_full


func _format_ally_dropdown_role(role: TacticalTypes.SoldierRole) -> String:
	match role:
		TacticalTypes.SoldierRole.SQUAD_LEADER:
			return "Командир отделения"
		TacticalTypes.SoldierRole.GUNNER_OPERATOR:
			return "Наводчик-оператор"
		TacticalTypes.SoldierRole.DRIVER_MECHANIC:
			return "Механик-водитель"
		TacticalTypes.SoldierRole.SENIOR_RIFLEMAN:
			return "Старший стрелок"
		TacticalTypes.SoldierRole.SNIPER:
			return "Снайпер"
		TacticalTypes.SoldierRole.GRENADIER:
			return "Гранатомётчик"
		TacticalTypes.SoldierRole.GRENADIER_ASSISTANT:
			return "Пом. гранатомётчика"
		_:
			return "Стрелок"


func _get_selected_role_for_tool(tool: DeploymentRules.PlacementTool) -> TacticalTypes.SoldierRole:
	if tool == DeploymentRules.PlacementTool.PLACE_ALLY_SOLDIER and ally_role_option != null:
		return ally_role_option.get_selected_id() as TacticalTypes.SoldierRole
	if tool == DeploymentRules.PlacementTool.PLACE_ENEMY_SOLDIER and enemy_role_option != null:
		return enemy_role_option.get_selected_id() as TacticalTypes.SoldierRole
	return TacticalTypes.SoldierRole.RIFLEMAN


func _populate_vehicle_options() -> void:
	var variants: Array[Dictionary] = DeploymentRules.get_all_vehicle_variants()
	if ally_vehicle_option != null:
		ally_vehicle_option.clear()
		for i: int in range(variants.size()):
			ally_vehicle_option.add_item(String(variants[i]["label"]), i)
		if ally_vehicle_option.item_count > 0:
			ally_vehicle_option.select(0)

	if enemy_vehicle_option != null:
		enemy_vehicle_option.clear()
		var abrams_idx: int = 0
		for i: int in range(variants.size()):
			enemy_vehicle_option.add_item(String(variants[i]["label"]), i)
			if String(variants[i]["variant"]) == "M1A2_ABRAMS":
				abrams_idx = i
		if enemy_vehicle_option.item_count > 0:
			enemy_vehicle_option.select(abrams_idx)


func _get_vehicle_variant_by_option_id(option_id: int) -> String:
	var variants: Array[Dictionary] = DeploymentRules.get_all_vehicle_variants()
	if option_id >= 0 and option_id < variants.size():
		return String(variants[option_id]["variant"])
	return "BTR-80A"


func _get_selected_vehicle_variant_for_tool(tool: DeploymentRules.PlacementTool) -> String:
	match tool:
		DeploymentRules.PlacementTool.PLACE_ALLY_BTR, \
		DeploymentRules.PlacementTool.PLACE_ALLY_BMP, \
		DeploymentRules.PlacementTool.PLACE_ALLY_TANK:
			if ally_vehicle_option != null:
				return _get_vehicle_variant_by_option_id(ally_vehicle_option.get_selected_id())
			return "BTR-80A"
		DeploymentRules.PlacementTool.PLACE_ENEMY_BTR, \
		DeploymentRules.PlacementTool.PLACE_ENEMY_BMP, \
		DeploymentRules.PlacementTool.PLACE_ENEMY_TANK:
			if enemy_vehicle_option != null:
				return _get_vehicle_variant_by_option_id(enemy_vehicle_option.get_selected_id())
			return "T-72"
		_:
			return ""


func _format_tool_short_name(tool: DeploymentRules.PlacementTool, variant: String = "") -> String:
	match tool:
		DeploymentRules.PlacementTool.PLACE_ALLY_SOLDIER:
			return "Боец (Наши)"
		DeploymentRules.PlacementTool.PLACE_ALLY_BTR, \
		DeploymentRules.PlacementTool.PLACE_ALLY_BMP, \
		DeploymentRules.PlacementTool.PLACE_ALLY_TANK:
			return "%s (Наши)" % DeploymentRules.get_vehicle_variant_label(variant)
		DeploymentRules.PlacementTool.PLACE_MINE:
			return "Мина"
		DeploymentRules.PlacementTool.PLACE_BARBED_WIRE:
			return "Проволока"
		DeploymentRules.PlacementTool.PLACE_ENEMY_SOLDIER:
			return "Боец (Враг)"
		DeploymentRules.PlacementTool.PLACE_ENEMY_TANK, \
		DeploymentRules.PlacementTool.PLACE_ENEMY_BTR, \
		DeploymentRules.PlacementTool.PLACE_ENEMY_BMP:
			return "%s (Враг)" % DeploymentRules.get_vehicle_variant_label(variant)
		_:
			return "Выбор"


func _close_dropdowns() -> void:
	engineering_dropdown.visible = false
	view_dropdown.visible = false


func _position_dropdown_under(dropdown: PanelContainer, anchor_btn: Button) -> void:
	var btn_rect: Rect2 = anchor_btn.get_global_rect()
	var parent_ctrl: Control = dropdown.get_parent() as Control
	var root_rect: Rect2 = parent_ctrl.get_global_rect()
	var drop_w: float = maxf(dropdown.size.x, dropdown.custom_minimum_size.x)
	var desired_x: float = btn_rect.end.x - root_rect.position.x - drop_w
	var clamped_x: float = clampf(desired_x, 0.0, maxf(0.0, root_rect.size.x - drop_w))
	dropdown.position = Vector2(clamped_x, btn_rect.end.y - root_rect.position.y + 8.0)


func _refresh_squad_list() -> void:
	squad_unit_list.clear()
	if _battle_state == null:
		squad_drawer_button.text = "Отделение (0) ▾"
		return

	var allied_units: Array[TacticalEntityData] = []
	for entity: TacticalEntityData in _battle_state.get_all_entities():
		if _is_commandable_ally(entity):
			allied_units.append(entity)

	allied_units.sort_custom(func(a: TacticalEntityData, b: TacticalEntityData) -> bool:
		return a.id < b.id
	)

	for entity: TacticalEntityData in allied_units:
		var prefix: String = _get_short_tag(entity)
		var short_name: String = _format_list_name(entity.display_name)
		var status_tag: String = "НЕАКТ"
		if entity.is_active:
			status_tag = "АВТО" if entity.control_mode == TacticalTypes.ControlMode.AUTONOMOUS else "РУЧН"
		var item_text: String = "[%s] %s (%s)" % [prefix, short_name, status_tag]
		var idx: int = squad_unit_list.add_item(item_text)
		squad_unit_list.set_item_metadata(idx, entity.id)

	var arrow: String = "▴" if squad_drawer.visible else "▾"
	squad_drawer_button.text = "Отделение (%d) %s" % [allied_units.size(), arrow]
	_sync_squad_list_selection()


func _sync_squad_list_selection() -> void:
	squad_unit_list.deselect_all()
	if _battle_state == null or _battle_state.selected_entity_id == BattleState.NO_SELECTION:
		return

	for i: int in range(squad_unit_list.item_count):
		var item_id: int = int(squad_unit_list.get_item_metadata(i))
		if item_id == _battle_state.selected_entity_id:
			squad_unit_list.select(i)
			squad_unit_list.ensure_current_is_visible()
			return


func _refresh_selected_card() -> void:
	if _battle_state == null or _battle_state.selected_entity_id == BattleState.NO_SELECTION:
		card_panel.visible = false
		card_details_label.text = "Объект не выбран."
		control_mode_button.visible = false
		clear_destination_button.visible = false
		delete_entity_button.visible = false
		return

	var entity: TacticalEntityData = _battle_state.get_entity(_battle_state.selected_entity_id)
	if entity == null:
		card_panel.visible = false
		card_details_label.text = "Объект не найден."
		control_mode_button.visible = false
		clear_destination_button.visible = false
		delete_entity_button.visible = false
		return

	card_panel.visible = true
	var can_command: bool = _is_commandable_ally(entity) and entity.is_active
	var is_unit: bool = _is_unit_type(entity.entity_type)
	var lines: PackedStringArray = PackedStringArray()
	lines.append("%s (ID %d)" % [entity.display_name, entity.id])
	lines.append("Фракция: %s · %s" % [_format_faction(entity.faction), _format_entity_type(entity.entity_type)])

	if entity.entity_type == TacticalTypes.EntityType.SOLDIER:
		var role_line: String = "Роль: %s" % _format_soldier_role(entity.soldier_role)
		if (
			_simulation != null
			and entity.faction == TacticalTypes.Faction.ALLY
			and entity.is_active
			and _simulation.get_ally_leader_id() == entity.id
		):
			role_line += " ★ (Лидер)"
		lines.append(role_line)

	if is_unit:
		if entity.max_hp > 0.0:
			lines.append("Здоровье: %.0f / %.0f" % [entity.hp, entity.max_hp])
		var weapon_name: String = (
			_simulation.get_weapon_display_name(entity.id)
			if _simulation != null
			else WeaponProfiles.get_profile_for_entity(entity).display_name
		)
		lines.append("Оружие: %s" % weapon_name)
		lines.append("Режим: %s" % _format_control_mode(entity.control_mode))
		lines.append("Состояние ИИ: %s" % _get_ai_state_text(entity))
		_append_tactical_ai_details(lines, entity)

	lines.append("Позиция: (%.1f, %.1f) м" % [entity.position_xz.x, entity.position_xz.y])

	if entity.has_destination:
		lines.append("Цель: (%.1f, %.1f) м" % [entity.destination_xz.x, entity.destination_xz.y])

	lines.append("Статус: %s · %s" % [
		"обнаружен" if entity.is_detected else "скрыт",
		"активен" if entity.is_active else "выведен из строя",
	])

	if entity.effect_radius > 0.0:
		lines.append("Радиус действия: %.1f м" % entity.effect_radius)

	card_details_label.text = "\n".join(lines)

	control_mode_button.visible = can_command
	if can_command:
		control_mode_button.text = "Режим: %s" % _format_control_mode(entity.control_mode)

	clear_destination_button.visible = can_command and entity.has_destination
	delete_entity_button.visible = entity.entity_type != TacticalTypes.EntityType.TRENCH


func _append_tactical_ai_details(lines: PackedStringArray, entity: TacticalEntityData) -> void:
	if _simulation == null or _battle_state == null:
		return

	if entity.entity_type == TacticalTypes.EntityType.SOLDIER:
		var posture: TrenchGeometry.TrenchPosture = _simulation.get_entity_trench_posture(entity.id)
		match posture:
			TrenchGeometry.TrenchPosture.FIRING_BAY:
				lines.append("Укрытие: Огневая ячейка (стрельба + укрытие)")
			TrenchGeometry.TrenchPosture.DEEP_COVER:
				lines.append("Укрытие: Глубина окопа (неуязвим, без стрельбы)")
			_:
				lines.append("Укрытие: Открытая местность")
		if entity.faction == TacticalTypes.Faction.ALLY and entity.is_active:
			var target_id: int = _simulation.get_ally_priority_target(entity.id)
			if target_id >= 0:
				var target_entity: TacticalEntityData = _battle_state.get_entity(target_id)
				if target_entity != null:
					lines.append("Цель наблюдения: %s" % target_entity.display_name)
		elif entity.faction == TacticalTypes.Faction.ENEMY and (entity.is_detected or minimap_view.show_undetected):
			lines.append("Фланг группы: %s" % _simulation.get_enemy_active_flank())
	elif DeploymentRules.is_vehicle_type(entity.entity_type):
		if entity.is_active:
			var v_target_id: int = _simulation.get_vehicle_priority_target(entity.id)
			if v_target_id >= 0:
				var v_target: TacticalEntityData = _battle_state.get_entity(v_target_id)
				if v_target != null:
					lines.append("Цель наводчика: %s" % v_target.display_name)


func _get_ai_state_text(entity: TacticalEntityData) -> String:
	if not entity.is_active:
		return "Неактивен"
	if _simulation != null:
		return _simulation.get_ai_state_label(entity.id)
	return "Ожидание"


func _is_unit_type(entity_type: TacticalTypes.EntityType) -> bool:
	return entity_type == TacticalTypes.EntityType.SOLDIER or DeploymentRules.is_vehicle_type(entity_type)


func _is_commandable_ally(entity: TacticalEntityData) -> bool:
	return entity.faction == TacticalTypes.Faction.ALLY and _is_unit_type(entity.entity_type)


func _format_list_name(raw_name: String) -> String:
	var compact: String = raw_name.replace("Помощник гранатомётчика", "Пом. гранатомётчика")
	compact = compact.replace("Командир отделения", "Командир отд.")
	compact = compact.replace("Старший стрелок", "Ст. стрелок")
	compact = compact.replace("Механик-водитель", "Мех.-водитель")
	compact = compact.replace("Оператор-наводчик", "Опер.-наводчик")
	return compact


func _get_short_tag(entity: TacticalEntityData) -> String:
	if entity.entity_type == TacticalTypes.EntityType.VEHICLE_BTR:
		return "БТР"
	if entity.entity_type == TacticalTypes.EntityType.VEHICLE_BMP:
		return "БМП"
	if entity.entity_type == TacticalTypes.EntityType.VEHICLE_TANK:
		return "ТАНК"
	match entity.soldier_role:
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


func _format_control_mode(mode: TacticalTypes.ControlMode) -> String:
	return "Автономный" if mode == TacticalTypes.ControlMode.AUTONOMOUS else "Ручной"


func _format_faction(faction: TacticalTypes.Faction) -> String:
	match faction:
		TacticalTypes.Faction.ALLY:
			return "Союзники"
		TacticalTypes.Faction.ENEMY:
			return "Противник"
		_:
			return "Неизвестно"


func _format_entity_type(entity_type: TacticalTypes.EntityType) -> String:
	match entity_type:
		TacticalTypes.EntityType.SOLDIER:
			return "Боец"
		TacticalTypes.EntityType.VEHICLE_BTR:
			return "БТР"
		TacticalTypes.EntityType.VEHICLE_BMP:
			return "БМП"
		TacticalTypes.EntityType.VEHICLE_TANK:
			return "Танк"
		TacticalTypes.EntityType.TRENCH:
			return "Окоп"
		TacticalTypes.EntityType.BARBED_WIRE:
			return "Колючая проволока"
		TacticalTypes.EntityType.MINE:
			return "Мина"
		_:
			return "Неизвестно"


func _format_soldier_role(role: TacticalTypes.SoldierRole) -> String:
	match role:
		TacticalTypes.SoldierRole.SQUAD_LEADER:
			return "Командир отделения"
		TacticalTypes.SoldierRole.GRENADIER:
			return "Гранатомётчик"
		TacticalTypes.SoldierRole.GRENADIER_ASSISTANT:
			return "Помощник гранатомётчика"
		TacticalTypes.SoldierRole.MACHINE_GUNNER:
			return "Пулемётчик"
		TacticalTypes.SoldierRole.RIFLEMAN:
			return "Стрелок"
		TacticalTypes.SoldierRole.SENIOR_RIFLEMAN:
			return "Старший стрелок"
		TacticalTypes.SoldierRole.DRIVER_MECHANIC:
			return "Механик-водитель"
		TacticalTypes.SoldierRole.GUNNER_OPERATOR:
			return "Оператор-наводчик"
		TacticalTypes.SoldierRole.SNIPER:
			return "Снайпер"
		_:
			return "Нет"


func _disconnect_battle_state(state: BattleState) -> void:
	if state.entity_added.is_connected(_on_entity_changed):
		state.entity_added.disconnect(_on_entity_changed)
	if state.entity_updated.is_connected(_on_entity_changed):
		state.entity_updated.disconnect(_on_entity_changed)
	if state.entity_removed.is_connected(_on_entity_removed):
		state.entity_removed.disconnect(_on_entity_removed)
	if state.selection_changed.is_connected(_on_selection_changed):
		state.selection_changed.disconnect(_on_selection_changed)
	if state.scenario_loaded.is_connected(_on_scenario_loaded):
		state.scenario_loaded.disconnect(_on_scenario_loaded)


func _disconnect_simulation(simulation: TacticalSimulation) -> void:
	if simulation.running_changed.is_connected(_on_simulation_running_changed):
		simulation.running_changed.disconnect(_on_simulation_running_changed)
	if simulation.event_logged.is_connected(_on_simulation_event_logged):
		simulation.event_logged.disconnect(_on_simulation_event_logged)
	if simulation.simulation_mode_changed.is_connected(_on_simulation_mode_changed):
		simulation.simulation_mode_changed.disconnect(_on_simulation_mode_changed)
	if simulation.entity_damaged.is_connected(_on_entity_damaged):
		simulation.entity_damaged.disconnect(_on_entity_damaged)


func _sync_sim_mode_option() -> void:
	if sim_mode_option == null:
		return
	var is_ai_vs_ai: bool = (
		_simulation != null
		and _simulation.simulation_mode == TacticalSimulation.SimulationMode.AI_VS_AI
	)
	sim_mode_option.select(1 if is_ai_vs_ai else 0)


func _sync_drone_view_button() -> void:
	if drone_view_button == null:
		return
	var is_fp: bool = (
		_camera != null
		and is_instance_valid(_camera)
		and _camera.get_view_mode() == RtsCamera.ViewMode.FIRST_PERSON
	)
	drone_view_button.text = "БПЛА: 1-е лицо" if is_fp else "БПЛА: 3-е лицо"
	var normal_bg: Color = Color(0.14, 0.28, 0.23, 0.96) if is_fp else Color(0.09, 0.11, 0.105, 0.92)
	var normal_border: Color = Color(0.36, 0.72, 0.56, 0.92) if is_fp else Color(0.24, 0.30, 0.28, 0.72)
	drone_view_button.add_theme_stylebox_override("normal", _make_button_box(normal_bg, normal_border))


func _on_drone_view_button_pressed() -> void:
	_close_dropdowns()
	if _camera != null and is_instance_valid(_camera):
		_camera.toggle_view_mode()


func _on_camera_view_mode_changed(_mode: RtsCamera.ViewMode) -> void:
	_sync_drone_view_button()


func _on_show_uav_telemetry_toggled(toggled_on: bool) -> void:
	if uav_overlay != null:
		uav_overlay.set_overlay_enabled(toggled_on)


func _on_sim_mode_option_selected(index: int) -> void:
	if _simulation == null:
		return
	var mode: TacticalSimulation.SimulationMode = (
		TacticalSimulation.SimulationMode.AI_VS_AI
		if index == 1
		else TacticalSimulation.SimulationMode.PLAYER_VS_AI
	)
	_simulation.set_simulation_mode(mode)


func _on_simulation_mode_changed(_mode: TacticalSimulation.SimulationMode) -> void:
	_sync_sim_mode_option()
	_refresh_squad_list()
	_refresh_selected_card()


func _on_sim_toggle_pressed() -> void:
	if _simulation != null:
		_simulation.toggle_running()


func _on_sim_reset_pressed() -> void:
	_close_dropdowns()
	reset_requested.emit()


func _on_menu_button_pressed() -> void:
	_close_dropdowns()
	menu_requested.emit()


func _on_engineering_menu_pressed() -> void:
	var will_open: bool = not engineering_dropdown.visible
	_close_dropdowns()
	if will_open:
		_position_dropdown_under(engineering_dropdown, engineering_menu_button)
		engineering_dropdown.visible = true


func _on_view_menu_pressed() -> void:
	var will_open: bool = not view_dropdown.visible
	_close_dropdowns()
	if will_open:
		_position_dropdown_under(view_dropdown, view_menu_button)
		view_dropdown.visible = true


func _on_squad_drawer_pressed() -> void:
	_close_dropdowns()
	squad_drawer.visible = not squad_drawer.visible
	_refresh_squad_list()


func _on_close_card_pressed() -> void:
	if _battle_state != null:
		_battle_state.clear_selection()


func _on_simulation_running_changed(running: bool) -> void:
	_update_sim_toggle_button()
	if _event_log_lines.is_empty():
		event_log_label.text = "Симуляция запущена · ЛКМ — выбор, ПКМ — цель" if running else DEFAULT_EVENT_LOG_TEXT


func _on_simulation_event_logged(message: String) -> void:
	_event_log_lines.append(message)
	while _event_log_lines.size() > MAX_EVENT_LOG_LINES:
		_event_log_lines.remove_at(0)
	event_log_label.text = "\n".join(_event_log_lines)
	_refresh_selected_card()


func _on_mode_select_pressed() -> void:
	set_placement_tool(DeploymentRules.PlacementTool.SELECT)
	_close_dropdowns()


func _on_place_ally_soldier_pressed() -> void:
	set_placement_tool(DeploymentRules.PlacementTool.PLACE_ALLY_SOLDIER)
	_close_dropdowns()


func _on_place_ally_vehicle_pressed() -> void:
	var variant: String = _get_vehicle_variant_by_option_id(ally_vehicle_option.get_selected_id())
	var tool: DeploymentRules.PlacementTool = DeploymentRules.get_placement_tool_for_vehicle_variant(variant, true)
	set_placement_tool(tool)
	_close_dropdowns()


func _on_mode_mine_pressed() -> void:
	set_placement_tool(DeploymentRules.PlacementTool.PLACE_MINE)
	_close_dropdowns()


func _on_mode_wire_pressed() -> void:
	set_placement_tool(DeploymentRules.PlacementTool.PLACE_BARBED_WIRE)
	_close_dropdowns()


func _on_place_enemy_soldier_pressed() -> void:
	set_placement_tool(DeploymentRules.PlacementTool.PLACE_ENEMY_SOLDIER)
	_close_dropdowns()


func _on_place_enemy_vehicle_pressed() -> void:
	var variant: String = _get_vehicle_variant_by_option_id(enemy_vehicle_option.get_selected_id())
	var tool: DeploymentRules.PlacementTool = DeploymentRules.get_placement_tool_for_vehicle_variant(variant, false)
	set_placement_tool(tool)
	_close_dropdowns()


func _on_ally_vehicle_option_changed(_index: int) -> void:
	if (
		_active_placement_tool == DeploymentRules.PlacementTool.PLACE_ALLY_BTR
		or _active_placement_tool == DeploymentRules.PlacementTool.PLACE_ALLY_BMP
		or _active_placement_tool == DeploymentRules.PlacementTool.PLACE_ALLY_TANK
	):
		var variant: String = _get_vehicle_variant_by_option_id(ally_vehicle_option.get_selected_id())
		set_placement_tool(DeploymentRules.get_placement_tool_for_vehicle_variant(variant, true))


func _on_enemy_vehicle_option_changed(_index: int) -> void:
	if (
		_active_placement_tool == DeploymentRules.PlacementTool.PLACE_ENEMY_BTR
		or _active_placement_tool == DeploymentRules.PlacementTool.PLACE_ENEMY_BMP
		or _active_placement_tool == DeploymentRules.PlacementTool.PLACE_ENEMY_TANK
	):
		var variant: String = _get_vehicle_variant_by_option_id(enemy_vehicle_option.get_selected_id())
		set_placement_tool(DeploymentRules.get_placement_tool_for_vehicle_variant(variant, false))


func _on_ally_role_changed(_index: int) -> void:
	if _active_placement_tool == DeploymentRules.PlacementTool.PLACE_ALLY_SOLDIER:
		set_placement_tool(DeploymentRules.PlacementTool.PLACE_ALLY_SOLDIER)


func _on_enemy_role_changed(_index: int) -> void:
	if _active_placement_tool == DeploymentRules.PlacementTool.PLACE_ENEMY_SOLDIER:
		set_placement_tool(DeploymentRules.PlacementTool.PLACE_ENEMY_SOLDIER)


func _on_auto_deploy_pressed() -> void:
	_close_dropdowns()
	set_placement_tool(DeploymentRules.PlacementTool.SELECT)
	auto_deploy_requested.emit()


func _on_delete_entity_button_pressed() -> void:
	if _battle_state == null or _battle_state.selected_entity_id == BattleState.NO_SELECTION:
		return
	var entity: TacticalEntityData = _battle_state.get_entity(_battle_state.selected_entity_id)
	if entity == null or entity.entity_type == TacticalTypes.EntityType.TRENCH:
		return
	var removed_name: String = entity.display_name
	_battle_state.remove_entity(entity.id)
	show_status_message("Удалено: %s" % removed_name)


func _on_show_undetected_toggled(toggled_on: bool) -> void:
	minimap_view.set_show_undetected(toggled_on)
	show_undetected_changed.emit(toggled_on)
	_refresh_selected_card()


func _on_show_ai_paths_toggled(toggled_on: bool) -> void:
	minimap_view.set_show_ai_paths(toggled_on)
	show_ai_paths_changed.emit(toggled_on)


func _on_combat_enabled_toggled(toggled_on: bool) -> void:
	if _simulation != null:
		_simulation.set_combat_enabled(toggled_on)


func _on_entity_damaged(entity_id: int, _hp: float, _max_hp: float) -> void:
	if _battle_state != null and _battle_state.selected_entity_id == entity_id:
		_refresh_selected_card()


func _on_scenario_option_selected(index: int) -> void:
	_close_dropdowns()
	scenario_selected.emit(index)


func _on_show_radar_toggled(toggled_on: bool) -> void:
	radar_dock.visible = toggled_on


func _on_show_events_toggled(toggled_on: bool) -> void:
	event_toast.visible = toggled_on


func _on_minimap_toggle_pressed() -> void:
	set_minimap_expanded(not _is_minimap_expanded)


func _on_squad_item_selected(index: int) -> void:
	if _battle_state == null:
		return
	var entity_id: int = int(squad_unit_list.get_item_metadata(index))
	_battle_state.select_entity(entity_id)


func _on_control_mode_button_pressed() -> void:
	if _battle_state == null or _battle_state.selected_entity_id == BattleState.NO_SELECTION:
		return
	var entity: TacticalEntityData = _battle_state.get_entity(_battle_state.selected_entity_id)
	if entity == null or not entity.is_active or not _is_commandable_ally(entity):
		return

	var next_mode: TacticalTypes.ControlMode = (
		TacticalTypes.ControlMode.AUTONOMOUS
		if entity.control_mode == TacticalTypes.ControlMode.MANUAL
		else TacticalTypes.ControlMode.MANUAL
	)
	_battle_state.set_control_mode(entity.id, next_mode)


func _on_clear_destination_button_pressed() -> void:
	if _battle_state == null or _battle_state.selected_entity_id == BattleState.NO_SELECTION:
		return
	_battle_state.clear_destination(_battle_state.selected_entity_id)


func _on_entity_changed(_entity: TacticalEntityData) -> void:
	_refresh_squad_list()
	_refresh_deployment_limits()
	_refresh_selected_card()


func _on_entity_removed(_entity_id: int) -> void:
	_refresh_squad_list()
	_refresh_deployment_limits()
	_refresh_selected_card()


func _on_selection_changed(_selected_id: int) -> void:
	_sync_squad_list_selection()
	_refresh_selected_card()


func _on_scenario_loaded() -> void:
	_sync_sim_mode_option()
	_refresh_squad_list()
	_refresh_deployment_limits()
	_refresh_selected_card()
