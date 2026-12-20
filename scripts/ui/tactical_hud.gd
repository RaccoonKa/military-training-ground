class_name TacticalHud
extends Control

const MINIMAP_COMPACT_SIZE: Vector2 = Vector2(260.0, 260.0)
const MINIMAP_EXPANDED_SIZE: Vector2 = Vector2(520.0, 520.0)
const MAX_EVENT_LOG_LINES: int = 3
const DEFAULT_EVENT_LOG_TEXT: String = "Симуляция на паузе. Нажмите Старт или Space."

signal interaction_mode_changed(mode: MinimapView.InteractionMode)
signal show_undetected_changed(enabled: bool)
signal reset_requested()

@onready var sim_toggle_button: Button = $RootMargin/MainVBox/TopToolbar/ToolbarHBox/SimToggleButton
@onready var sim_reset_button: Button = $RootMargin/MainVBox/TopToolbar/ToolbarHBox/SimResetButton
@onready var mode_select_button: Button = $RootMargin/MainVBox/TopToolbar/ToolbarHBox/ModeSelectButton
@onready var mode_mine_button: Button = $RootMargin/MainVBox/TopToolbar/ToolbarHBox/ModeMineButton
@onready var mode_wire_button: Button = $RootMargin/MainVBox/TopToolbar/ToolbarHBox/ModeWireButton
@onready var show_undetected_check: CheckBox = $RootMargin/MainVBox/TopToolbar/ToolbarHBox/ShowUndetectedCheck
@onready var hint_label: Label = $RootMargin/MainVBox/TopToolbar/ToolbarHBox/HintLabel

@onready var minimap_panel: PanelContainer = $RootMargin/MainVBox/ContentHBox/LeftArea/MinimapAlignHBox/MinimapPanel
@onready var minimap_toggle_button: Button = $RootMargin/MainVBox/ContentHBox/LeftArea/MinimapAlignHBox/MinimapPanel/MinimapMargin/MinimapVBox/MinimapHeaderHBox/MinimapToggleButton
@onready var minimap_view: MinimapView = $RootMargin/MainVBox/ContentHBox/LeftArea/MinimapAlignHBox/MinimapPanel/MinimapMargin/MinimapVBox/MinimapView

@onready var squad_unit_list: ItemList = $RootMargin/MainVBox/ContentHBox/SidePanel/SquadPanel/SquadMargin/SquadVBox/SquadUnitList
@onready var card_details_label: Label = $RootMargin/MainVBox/ContentHBox/SidePanel/CardPanel/CardMargin/CardVBox/CardDetailsLabel
@onready var control_mode_button: Button = $RootMargin/MainVBox/ContentHBox/SidePanel/CardPanel/CardMargin/CardVBox/CardActionsHBox/ControlModeButton
@onready var clear_destination_button: Button = $RootMargin/MainVBox/ContentHBox/SidePanel/CardPanel/CardMargin/CardVBox/CardActionsHBox/ClearDestinationButton
@onready var event_log_label: Label = $RootMargin/MainVBox/ContentHBox/SidePanel/EventLogPanel/EventLogMargin/EventLogVBox/EventLogLabel

var _battle_state: BattleState = null
var _simulation: TacticalSimulation = null
var _is_minimap_expanded: bool = false
var _event_log_lines: PackedStringArray = PackedStringArray()


func _ready() -> void:
	sim_toggle_button.pressed.connect(_on_sim_toggle_pressed)
	sim_reset_button.pressed.connect(_on_sim_reset_pressed)
	mode_select_button.pressed.connect(_on_mode_select_pressed)
	mode_mine_button.pressed.connect(_on_mode_mine_pressed)
	mode_wire_button.pressed.connect(_on_mode_wire_pressed)
	show_undetected_check.toggled.connect(_on_show_undetected_toggled)
	minimap_toggle_button.pressed.connect(_on_minimap_toggle_pressed)
	squad_unit_list.item_selected.connect(_on_squad_item_selected)
	control_mode_button.pressed.connect(_on_control_mode_button_pressed)
	clear_destination_button.pressed.connect(_on_clear_destination_button_pressed)

	_apply_minimap_size()
	_apply_interaction_mode(MinimapView.InteractionMode.SELECT)
	_update_sim_toggle_button()
	clear_event_log()
	_refresh_selected_card()


func _unhandled_input(event: InputEvent) -> void:
	if _simulation == null:
		return
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.keycode == KEY_SPACE and key_event.pressed and not key_event.echo:
			_simulation.toggle_running()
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
	_refresh_selected_card()


func bind_simulation(simulation: TacticalSimulation) -> void:
	if _simulation != null:
		_disconnect_simulation(_simulation)

	_simulation = simulation
	if _simulation != null:
		_simulation.running_changed.connect(_on_simulation_running_changed)
		_simulation.event_logged.connect(_on_simulation_event_logged)

	_update_sim_toggle_button()
	_refresh_selected_card()


func clear_event_log() -> void:
	_event_log_lines.clear()
	if event_log_label != null:
		event_log_label.text = DEFAULT_EVENT_LOG_TEXT


func set_minimap_expanded(expanded: bool) -> void:
	if _is_minimap_expanded == expanded:
		return
	_is_minimap_expanded = expanded
	_apply_minimap_size()


func is_minimap_expanded() -> bool:
	return _is_minimap_expanded


func _apply_minimap_size() -> void:
	var target_size: Vector2 = MINIMAP_EXPANDED_SIZE if _is_minimap_expanded else MINIMAP_COMPACT_SIZE
	minimap_view.custom_minimum_size = target_size
	minimap_toggle_button.text = "Свернуть" if _is_minimap_expanded else "Развернуть"
	minimap_view.queue_redraw()


func _update_sim_toggle_button() -> void:
	if sim_toggle_button == null:
		return
	var running: bool = _simulation != null and _simulation.is_running
	sim_toggle_button.text = "Пауза" if running else "Старт"


func _apply_interaction_mode(mode: MinimapView.InteractionMode) -> void:
	mode_select_button.set_pressed_no_signal(mode == MinimapView.InteractionMode.SELECT)
	mode_mine_button.set_pressed_no_signal(mode == MinimapView.InteractionMode.PLACE_MINE)
	mode_wire_button.set_pressed_no_signal(mode == MinimapView.InteractionMode.PLACE_BARBED_WIRE)
	minimap_view.set_interaction_mode(mode)
	interaction_mode_changed.emit(mode)

	match mode:
		MinimapView.InteractionMode.SELECT:
			hint_label.text = "ЛКМ — выбрать | ПКМ — цель | Space — старт/пауза"
		MinimapView.InteractionMode.PLACE_MINE:
			hint_label.text = "ЛКМ по полю или карте — установить мину (3 м)"
		MinimapView.InteractionMode.PLACE_BARBED_WIRE:
			hint_label.text = "ЛКМ по полю или карте — установить проволоку (4 м)"


func _refresh_squad_list() -> void:
	squad_unit_list.clear()
	if _battle_state == null:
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
		card_details_label.text = "Объект не выбран.\nКликните в 3D, на миникарте или в списке."
		control_mode_button.visible = false
		clear_destination_button.visible = false
		return

	var entity: TacticalEntityData = _battle_state.get_entity(_battle_state.selected_entity_id)
	if entity == null:
		card_details_label.text = "Объект не найден."
		control_mode_button.visible = false
		clear_destination_button.visible = false
		return

	var can_command: bool = _is_commandable_ally(entity) and entity.is_active
	var is_unit: bool = _is_unit_type(entity.entity_type)
	var lines: PackedStringArray = PackedStringArray()
	lines.append("Название: %s (ID %d)" % [entity.display_name, entity.id])
	lines.append("Фракция: %s" % _format_faction(entity.faction))
	lines.append("Тип: %s" % _format_entity_type(entity.entity_type))

	if entity.entity_type == TacticalTypes.EntityType.SOLDIER:
		lines.append("Роль: %s" % _format_soldier_role(entity.soldier_role))

	if is_unit:
		lines.append("Режим: %s" % _format_control_mode(entity.control_mode))
		var ai_label: String = _get_ai_state_text(entity)
		lines.append("Состояние ИИ: %s" % ai_label)

	lines.append("Позиция (X, Z): (%.1f, %.1f) м" % [entity.position_xz.x, entity.position_xz.y])

	if entity.has_destination:
		lines.append("Цель (X, Z): (%.1f, %.1f) м" % [entity.destination_xz.x, entity.destination_xz.y])
	else:
		lines.append("Цель (X, Z): не задана")

	lines.append("Обнаружение: %s" % ("обнаружен" if entity.is_detected else "скрыт"))
	lines.append("Статус: %s" % ("активен" if entity.is_active else "выведен из строя"))

	if entity.effect_radius > 0.0:
		lines.append("Радиус действия: %.1f м" % entity.effect_radius)

	card_details_label.text = "\n".join(lines)

	control_mode_button.visible = can_command
	if can_command:
		control_mode_button.text = "Режим: %s" % _format_control_mode(entity.control_mode)

	clear_destination_button.visible = can_command and entity.has_destination


func _get_ai_state_text(entity: TacticalEntityData) -> String:
	if not entity.is_active:
		return "Неактивен"
	if _simulation != null:
		return _simulation.get_ai_state_label(entity.id)
	return "Ожидание"


func _is_unit_type(entity_type: TacticalTypes.EntityType) -> bool:
	return (
		entity_type == TacticalTypes.EntityType.SOLDIER
		or entity_type == TacticalTypes.EntityType.VEHICLE_BTR
		or entity_type == TacticalTypes.EntityType.VEHICLE_BMP
	)


func _is_commandable_ally(entity: TacticalEntityData) -> bool:
	return entity.faction == TacticalTypes.Faction.ALLY and _is_unit_type(entity.entity_type)


func _format_list_name(raw_name: String) -> String:
	var compact: String = raw_name.replace("Помощник гранатомётчика", "Пом. гранатомётчика")
	compact = compact.replace("Командир отделения", "Командир отд.")
	return compact


func _get_short_tag(entity: TacticalEntityData) -> String:
	if entity.entity_type == TacticalTypes.EntityType.VEHICLE_BTR:
		return "БТР"
	if entity.entity_type == TacticalTypes.EntityType.VEHICLE_BMP:
		return "БМП"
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


func _on_sim_toggle_pressed() -> void:
	if _simulation != null:
		_simulation.toggle_running()


func _on_sim_reset_pressed() -> void:
	reset_requested.emit()


func _on_simulation_running_changed(running: bool) -> void:
	_update_sim_toggle_button()
	if _event_log_lines.is_empty():
		event_log_label.text = "Симуляция запущена." if running else DEFAULT_EVENT_LOG_TEXT


func _on_simulation_event_logged(message: String) -> void:
	_event_log_lines.append(message)
	while _event_log_lines.size() > MAX_EVENT_LOG_LINES:
		_event_log_lines.remove_at(0)
	event_log_label.text = "\n".join(_event_log_lines)
	_refresh_selected_card()


func _on_mode_select_pressed() -> void:
	_apply_interaction_mode(MinimapView.InteractionMode.SELECT)


func _on_mode_mine_pressed() -> void:
	_apply_interaction_mode(MinimapView.InteractionMode.PLACE_MINE)


func _on_mode_wire_pressed() -> void:
	_apply_interaction_mode(MinimapView.InteractionMode.PLACE_BARBED_WIRE)


func _on_show_undetected_toggled(toggled_on: bool) -> void:
	minimap_view.set_show_undetected(toggled_on)
	show_undetected_changed.emit(toggled_on)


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
	_refresh_selected_card()


func _on_entity_removed(_entity_id: int) -> void:
	_refresh_squad_list()
	_refresh_selected_card()


func _on_selection_changed(_selected_id: int) -> void:
	_sync_squad_list_selection()
	_refresh_selected_card()


func _on_scenario_loaded() -> void:
	_refresh_squad_list()
	_refresh_selected_card()
