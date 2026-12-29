class_name MainMenu
extends Control

const MAIN_GAME_SCENE_PATH: String = "res://scenes/core/main.tscn"

@onready var header_block: VBoxContainer = $ContentMargin/MainColumn/HeaderBlock
@onready var accent_line: ColorRect = $ContentMargin/MainColumn/HeaderBlock/AccentLine
@onready var start_button: Button = $ContentMargin/MainColumn/ButtonsColumn/StartButton
@onready var controls_button: Button = $ContentMargin/MainColumn/ButtonsColumn/ControlsButton
@onready var about_button: Button = $ContentMargin/MainColumn/ButtonsColumn/AboutButton
@onready var quit_button: Button = $ContentMargin/MainColumn/ButtonsColumn/QuitButton

@onready var modal_dimmer: ColorRect = $ModalDimmer
@onready var controls_modal: PanelContainer = $ModalDimmer/ControlsModal
@onready var about_modal: PanelContainer = $ModalDimmer/AboutModal
@onready var close_controls_button: Button = $ModalDimmer/ControlsModal/ControlsVBox/ControlsHeader/CloseControlsButton
@onready var close_about_button: Button = $ModalDimmer/AboutModal/AboutVBox/AboutHeader/CloseAboutButton
@onready var fade_overlay: ColorRect = $FadeOverlay

var _is_transitioning: bool = false
var _menu_buttons: Array[Button] = []


func _ready() -> void:
	_menu_buttons = [start_button, controls_button, about_button, quit_button]
	_apply_neon_styles()
	_connect_signals()
	modal_dimmer.visible = false
	controls_modal.visible = false
	about_modal.visible = false
	fade_overlay.visible = false
	fade_overlay.modulate.a = 0.0
	_play_entrance_animation()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_ESCAPE:
			if modal_dimmer.visible:
				_close_modals()
				get_viewport().set_input_as_handled()


func _connect_signals() -> void:
	start_button.pressed.connect(_on_start_pressed)
	controls_button.pressed.connect(_on_controls_pressed)
	about_button.pressed.connect(_on_about_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	close_controls_button.pressed.connect(_close_modals)
	close_about_button.pressed.connect(_close_modals)
	modal_dimmer.gui_input.connect(_on_modal_dimmer_gui_input)

	for btn: Button in _menu_buttons:
		btn.mouse_entered.connect(_on_button_hover.bind(btn, true))
		btn.mouse_exited.connect(_on_button_hover.bind(btn, false))


func _apply_neon_styles() -> void:
	# Primary button ("НАЧАТЬ УЧЕНИЯ") — brighter neon emerald border & subtle glow
	var primary_normal: StyleBoxFlat = _make_neon_box(
		Color(0.055, 0.16, 0.115, 0.88),
		Color(0.22, 0.86, 0.56, 0.88),
		3, 1, 1, 1
	)
	var primary_hover: StyleBoxFlat = _make_neon_box(
		Color(0.085, 0.25, 0.175, 0.96),
		Color(0.36, 0.98, 0.68, 1.0),
		4, 1, 1, 1
	)
	primary_hover.shadow_color = Color(0.18, 0.92, 0.56, 0.26)
	primary_hover.shadow_size = 10

	var primary_pressed: StyleBoxFlat = _make_neon_box(
		Color(0.12, 0.34, 0.23, 1.0),
		Color(0.48, 1.0, 0.76, 1.0),
		4, 1, 1, 1
	)
	_apply_box_set(start_button, primary_normal, primary_hover, primary_pressed, Color(0.92, 0.99, 0.95, 1.0))

	# Secondary sleek dark-neon buttons
	var sec_normal: StyleBoxFlat = _make_neon_box(
		Color(0.035, 0.068, 0.056, 0.82),
		Color(0.16, 0.44, 0.32, 0.68),
		2, 1, 1, 1
	)
	var sec_hover: StyleBoxFlat = _make_neon_box(
		Color(0.06, 0.14, 0.105, 0.94),
		Color(0.28, 0.92, 0.60, 0.95),
		4, 1, 1, 1
	)
	sec_hover.shadow_color = Color(0.16, 0.88, 0.54, 0.20)
	sec_hover.shadow_size = 8

	var sec_pressed: StyleBoxFlat = _make_neon_box(
		Color(0.09, 0.20, 0.15, 0.98),
		Color(0.38, 0.98, 0.70, 1.0),
		4, 1, 1, 1
	)

	for btn: Button in [controls_button, about_button, quit_button]:
		_apply_box_set(btn, sec_normal, sec_hover, sec_pressed, Color(0.84, 0.93, 0.88, 1.0))

	# Close buttons inside modals
	var close_normal: StyleBoxFlat = _make_neon_box(Color(0.05, 0.09, 0.075, 0.88), Color(0.20, 0.48, 0.36, 0.75), 1, 1, 1, 1)
	var close_hover: StyleBoxFlat = _make_neon_box(Color(0.09, 0.18, 0.14, 0.96), Color(0.32, 0.92, 0.62, 0.96), 1, 1, 1, 1)
	for cbtn: Button in [close_controls_button, close_about_button]:
		_apply_box_set(cbtn, close_normal, close_hover, close_hover, Color(0.86, 0.95, 0.90, 1.0))


func _apply_box_set(
	btn: Button,
	normal_box: StyleBoxFlat,
	hover_box: StyleBoxFlat,
	pressed_box: StyleBoxFlat,
	font_col: Color
) -> void:
	btn.add_theme_stylebox_override("normal", normal_box)
	btn.add_theme_stylebox_override("hover", hover_box)
	btn.add_theme_stylebox_override("pressed", pressed_box)
	btn.add_theme_stylebox_override("focus", hover_box)
	btn.add_theme_color_override("font_color", font_col)
	btn.add_theme_color_override("font_hover_color", Color(0.96, 1.0, 0.98, 1.0))
	btn.add_theme_color_override("font_pressed_color", Color(1.0, 1.0, 1.0, 1.0))


func _make_neon_box(
	bg: Color,
	border: Color,
	b_left: int,
	b_top: int,
	b_right: int,
	b_bottom: int
) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.border_width_left = b_left
	box.border_width_top = b_top
	box.border_width_right = b_right
	box.border_width_bottom = b_bottom
	box.set_corner_radius_all(6)
	box.content_margin_left = 20.0
	box.content_margin_right = 20.0
	box.content_margin_top = 12.0
	box.content_margin_bottom = 12.0
	return box


func _play_entrance_animation() -> void:
	header_block.modulate.a = 0.0
	accent_line.scale.x = 0.0
	for btn: Button in _menu_buttons:
		btn.modulate.a = 0.0

	var tween: Tween = create_tween()
	tween.set_ease(Tween.EASE_OUT)
	tween.set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(header_block, "modulate:a", 1.0, 0.42)
	tween.parallel().tween_property(accent_line, "scale:x", 1.0, 0.55)

	for i: int in range(_menu_buttons.size()):
		var btn: Button = _menu_buttons[i]
		tween.parallel().tween_property(btn, "modulate:a", 1.0, 0.32).set_delay(0.14 + float(i) * 0.08)


func _on_button_hover(btn: Button, hovered: bool) -> void:
	var tw: Tween = create_tween()
	tw.set_ease(Tween.EASE_OUT)
	tw.set_trans(Tween.TRANS_QUAD)
	tw.tween_property(btn, "position:x", 8.0 if hovered else 0.0, 0.14)


func _on_start_pressed() -> void:
	if _is_transitioning:
		return
	_is_transitioning = true
	_close_modals()
	fade_overlay.visible = true
	var tw: Tween = create_tween()
	tw.set_ease(Tween.EASE_IN_OUT)
	tw.set_trans(Tween.TRANS_SINE)
	tw.tween_property(fade_overlay, "modulate:a", 1.0, 0.28)
	tw.tween_callback(_load_training_ground)


func _load_training_ground() -> void:
	get_tree().change_scene_to_file(MAIN_GAME_SCENE_PATH)


func _on_controls_pressed() -> void:
	_open_modal(controls_modal)


func _on_about_pressed() -> void:
	_open_modal(about_modal)


func _open_modal(modal: PanelContainer) -> void:
	controls_modal.visible = false
	about_modal.visible = false
	modal_dimmer.visible = true
	modal.visible = true
	modal.pivot_offset = modal.size * 0.5
	modal_dimmer.modulate.a = 0.0
	modal.scale = Vector2(0.96, 0.96)
	var tw: Tween = create_tween()
	tw.set_ease(Tween.EASE_OUT)
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(modal_dimmer, "modulate:a", 1.0, 0.18)
	tw.parallel().tween_property(modal, "scale", Vector2.ONE, 0.20)


func _close_modals() -> void:
	if not modal_dimmer.visible:
		return
	modal_dimmer.visible = false
	controls_modal.visible = false
	about_modal.visible = false


func _on_modal_dimmer_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_close_modals()


func _on_quit_pressed() -> void:
	get_tree().quit()
