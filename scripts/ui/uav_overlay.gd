class_name UavOverlay
extends Control

## Lightweight procedural 2D UAV optical HUD & telemetry strip.
## Always uses MOUSE_FILTER_IGNORE so 3D raycasts and UI remain unobstructed.

const COLOR_LINE: Color = Color(0.54, 0.90, 0.72, 0.56)
const COLOR_LINE_DIM: Color = Color(0.54, 0.90, 0.72, 0.28)
const COLOR_TEXT: Color = Color(0.86, 0.95, 0.90, 0.90)
const COLOR_TEXT_ACCENT: Color = Color(0.42, 0.92, 0.68, 0.96)
const COLOR_PILL_BG: Color = Color(0.035, 0.062, 0.054, 0.72)
const COLOR_PILL_BORDER: Color = Color(0.24, 0.48, 0.37, 0.68)

var _camera: RtsCamera = null
var _overlay_enabled: bool = true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	if visible and _overlay_enabled and _camera != null and is_instance_valid(_camera):
		queue_redraw()


func bind_camera(camera: RtsCamera) -> void:
	if _camera != null and is_instance_valid(_camera):
		if _camera.view_mode_changed.is_connected(_on_camera_view_mode_changed):
			_camera.view_mode_changed.disconnect(_on_camera_view_mode_changed)
	_camera = camera
	if _camera != null and is_instance_valid(_camera):
		_camera.view_mode_changed.connect(_on_camera_view_mode_changed)
	queue_redraw()


func set_overlay_enabled(enabled: bool) -> void:
	_overlay_enabled = enabled
	visible = enabled
	queue_redraw()


func is_overlay_enabled() -> bool:
	return _overlay_enabled


func is_first_person_active() -> bool:
	return _camera != null and is_instance_valid(_camera) and _camera.get_view_mode() == RtsCamera.ViewMode.FIRST_PERSON


func _on_camera_view_mode_changed(_mode: RtsCamera.ViewMode) -> void:
	queue_redraw()


func _draw() -> void:
	if not _overlay_enabled or _camera == null or not is_instance_valid(_camera):
		return

	var viewport_size: Vector2 = size
	if viewport_size.x < 320.0 or viewport_size.y < 200.0:
		return

	var is_fp: bool = _camera.get_view_mode() == RtsCamera.ViewMode.FIRST_PERSON
	var altitude_m: float = _camera.get_altitude_agl()
	var heading_deg: float = _camera.get_heading_degrees()
	var pitch_deg: float = _camera.get_pitch_degrees()
	var optical_zoom: float = _camera.get_optical_zoom()

	if is_fp:
		_draw_fp_frame(viewport_size, optical_zoom)
		_draw_fp_reticle(viewport_size, optical_zoom)
		_draw_compass_tape(viewport_size, heading_deg, pitch_deg)

	_draw_bottom_telemetry(viewport_size, is_fp, altitude_m, heading_deg, optical_zoom)


func _draw_fp_frame(vp: Vector2, optical_zoom: float) -> void:
	var margin_x: float = 54.0
	var margin_top: float = 68.0
	var margin_bottom: float = 62.0
	var b_len: float = 24.0

	var tl: Vector2 = Vector2(margin_x, margin_top)
	var tr: Vector2 = Vector2(vp.x - margin_x, margin_top)
	var bl: Vector2 = Vector2(margin_x, vp.y - margin_bottom)
	var br: Vector2 = Vector2(vp.x - margin_x, vp.y - margin_bottom)

	# Four minimalist corner brackets
	draw_line(tl, tl + Vector2(b_len, 0.0), COLOR_LINE, 1.6, true)
	draw_line(tl, tl + Vector2(0.0, b_len), COLOR_LINE, 1.6, true)

	draw_line(tr, tr + Vector2(-b_len, 0.0), COLOR_LINE, 1.6, true)
	draw_line(tr, tr + Vector2(0.0, b_len), COLOR_LINE, 1.6, true)

	draw_line(bl, bl + Vector2(b_len, 0.0), COLOR_LINE, 1.6, true)
	draw_line(bl, bl + Vector2(0.0, -b_len), COLOR_LINE, 1.6, true)

	draw_line(br, br + Vector2(-b_len, 0.0), COLOR_LINE, 1.6, true)
	draw_line(br, br + Vector2(0.0, -b_len), COLOR_LINE, 1.6, true)

	# Subtle zoom framing box when optically zoomed in
	if optical_zoom > 1.08:
		var z_t: float = clampf((optical_zoom - 1.0) / (RtsCamera.MAX_OPTICAL_ZOOM - 1.0), 0.0, 1.0)
		var half_w: float = lerpf(92.0, 56.0, z_t)
		var half_h: float = half_w * 0.62
		var c: Vector2 = vp * 0.5
		var t_len: float = 10.0
		var corners: Array[Vector2] = [
			c + Vector2(-half_w, -half_h),
			c + Vector2(half_w, -half_h),
			c + Vector2(-half_w, half_h),
			c + Vector2(half_w, half_h),
		]
		draw_line(corners[0], corners[0] + Vector2(t_len, 0.0), COLOR_LINE_DIM, 1.2, true)
		draw_line(corners[0], corners[0] + Vector2(0.0, t_len), COLOR_LINE_DIM, 1.2, true)
		draw_line(corners[1], corners[1] + Vector2(-t_len, 0.0), COLOR_LINE_DIM, 1.2, true)
		draw_line(corners[1], corners[1] + Vector2(0.0, t_len), COLOR_LINE_DIM, 1.2, true)
		draw_line(corners[2], corners[2] + Vector2(t_len, 0.0), COLOR_LINE_DIM, 1.2, true)
		draw_line(corners[2], corners[2] + Vector2(0.0, -t_len), COLOR_LINE_DIM, 1.2, true)
		draw_line(corners[3], corners[3] + Vector2(-t_len, 0.0), COLOR_LINE_DIM, 1.2, true)
		draw_line(corners[3], corners[3] + Vector2(0.0, -t_len), COLOR_LINE_DIM, 1.2, true)


func _draw_fp_reticle(vp: Vector2, _optical_zoom: float) -> void:
	var c: Vector2 = vp * 0.5
	var gap: float = 10.0
	var tick: float = 12.0

	draw_line(c + Vector2(-gap - tick, 0.0), c + Vector2(-gap, 0.0), COLOR_LINE, 1.4, true)
	draw_line(c + Vector2(gap, 0.0), c + Vector2(gap + tick, 0.0), COLOR_LINE, 1.4, true)
	draw_line(c + Vector2(0.0, -gap - tick), c + Vector2(0.0, -gap), COLOR_LINE, 1.4, true)
	draw_line(c + Vector2(0.0, gap), c + Vector2(0.0, gap + tick), COLOR_LINE, 1.4, true)
	draw_circle(c, 1.6, COLOR_TEXT_ACCENT)


func _draw_compass_tape(vp: Vector2, heading_deg: float, pitch_deg: float) -> void:
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return

	var cx: float = vp.x * 0.5
	var tape_y: float = 70.0
	var half_w: float = 112.0
	var px_per_deg: float = 2.4

	# Thin horizontal baseline
	draw_line(Vector2(cx - half_w, tape_y), Vector2(cx + half_w, tape_y), COLOR_LINE_DIM, 1.2, true)

	# Ticks every 15 degrees within visible span
	var start_deg: int = int(floor((heading_deg - 45.0) / 15.0)) * 15
	var end_deg: int = int(ceil((heading_deg + 45.0) / 15.0)) * 15
	for deg: int in range(start_deg, end_deg + 1, 15):
		var dx: float = (float(deg) - heading_deg) * px_per_deg
		if absf(dx) > half_w:
			continue
		var norm_deg: int = posmod(deg, 360)
		var is_cardinal: bool = norm_deg % 90 == 0
		var tick_h: float = 7.0 if is_cardinal else 4.0
		draw_line(Vector2(cx + dx, tape_y - tick_h), Vector2(cx + dx, tape_y), COLOR_LINE if is_cardinal else COLOR_LINE_DIM, 1.2, true)

		var label: String = _cardinal_label(norm_deg)
		if not label.is_empty():
			var tw: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11).x
			draw_string(font, Vector2(cx + dx - tw * 0.5, tape_y - 10.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, COLOR_TEXT)

	# Center lubber triangle + compact heading / pitch readout
	var tri: PackedVector2Array = PackedVector2Array([
		Vector2(cx, tape_y + 2.0),
		Vector2(cx - 4.0, tape_y + 8.0),
		Vector2(cx + 4.0, tape_y + 8.0),
	])
	draw_colored_polygon(tri, COLOR_TEXT_ACCENT)

	var readout: String = "%03d°  ·  УГОЛ %+d°" % [int(round(heading_deg)) % 360, int(round(pitch_deg))]
	var rw: float = font.get_string_size(readout, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11).x
	draw_string(font, Vector2(cx - rw * 0.5, tape_y + 22.0), readout, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, COLOR_TEXT)


func _draw_bottom_telemetry(vp: Vector2, is_fp: bool, altitude_m: float, heading_deg: float, optical_zoom: float) -> void:
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return

	var heading_int: int = int(round(heading_deg)) % 360
	var alt_int: int = int(round(altitude_m))
	var text: String = ""
	if is_fp:
		text = "БПЛА · 1-Е ЛИЦО  |  ВЫС %d м  |  КУРС %03d°  |  ЗУМ %.1f×  |  [Shift] Быстрее  |  [V] 3-е лицо" % [
			alt_int,
			heading_int,
			optical_zoom,
		]
	else:
		text = "БПЛА · 3-Е ЛИЦО  |  ВЫС %d м  |  КУРС %03d°  |  [Shift] Быстрее  |  [V] 1-е лицо" % [
			alt_int,
			heading_int,
		]

	var font_size: int = 12
	var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
	var pad_x: float = 14.0
	var pill_w: float = text_size.x + pad_x * 2.0
	var pill_h: float = 28.0
	var pill_x: float = (vp.x - pill_w) * 0.5
	var pill_y: float = vp.y - pill_h - 14.0

	# Avoid overlapping bottom-left radar or bottom-right event toast on narrow windows
	if vp.x < 920.0:
		pill_y = 62.0 if not is_fp else vp.y - pill_h - 14.0

	var rect: Rect2 = Rect2(pill_x, pill_y, pill_w, pill_h)
	draw_rect(rect, COLOR_PILL_BG, true)
	draw_rect(rect, COLOR_PILL_BORDER, false, 1.0)

	var text_y: float = pill_y + (pill_h + float(font_size)) * 0.5 - 2.0
	draw_string(font, Vector2(pill_x + pad_x, text_y), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, COLOR_TEXT)


func _cardinal_label(norm_deg: int) -> String:
	match norm_deg:
		0:
			return "С"
		90:
			return "В"
		180:
			return "Ю"
		270:
			return "З"
		_:
			return ""
