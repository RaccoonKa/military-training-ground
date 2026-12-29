class_name MainMenuBg
extends Control

## Minimalist tech-military animated background rendered procedurally via _draw().
## Ultra-lightweight for Compatibility / integrated GPUs (zero shaders, zero extra textures).

const GRID_STEP_PX: float = 64.0
const PARTICLE_COUNT: int = 22

var _time: float = 0.0
var _particles: Array[Dictionary] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_init_particles()


func _process(delta: float) -> void:
	_time += delta
	for p: Dictionary in _particles:
		var y: float = float(p["y"]) - float(p["speed"]) * delta
		if y < -0.04:
			y = 1.04
		p["y"] = y
	queue_redraw()


func _init_particles() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 20261229
	_particles.clear()
	for i: int in range(PARTICLE_COUNT):
		_particles.append({
			"x": rng.randf_range(0.06, 0.94),
			"y": rng.randf_range(0.0, 1.0),
			"speed": rng.randf_range(0.008, 0.024),
			"radius": rng.randf_range(1.0, 2.2),
			"phase": rng.randf_range(0.0, TAU),
		})


func _draw() -> void:
	var vp: Vector2 = size
	if vp.x < 100.0 or vp.y < 100.0:
		return

	# 1. Deep black-to-dark-emerald vertical/diagonal gradient backdrop (smooth stepped bands)
	var bands: int = 24
	var top_col: Color = Color(0.018, 0.032, 0.027, 1.0)
	var mid_col: Color = Color(0.032, 0.065, 0.052, 1.0)
	var bot_col: Color = Color(0.012, 0.022, 0.018, 1.0)
	for i: int in range(bands):
		var t0: float = float(i) / float(bands)
		var t1: float = float(i + 1) / float(bands)
		var c: Color = top_col.lerp(mid_col, t0 * 2.0) if t0 < 0.5 else mid_col.lerp(bot_col, (t0 - 0.5) * 2.0)
		draw_rect(Rect2(0.0, t0 * vp.y, vp.x, (t1 - t0) * vp.y + 1.0), c, true)

	# 2. Breathing soft emerald ambient halo behind the left-center menu area
	var pulse: float = 0.5 + 0.5 * sin(_time * 1.15)
	var glow_center: Vector2 = Vector2(vp.x * 0.28, vp.y * 0.48)
	for ring: int in range(6, 0, -1):
		var r: float = vp.x * (0.075 * float(ring))
		var alpha: float = (0.026 + 0.012 * pulse) * (1.0 - float(ring - 1) / 6.5)
		draw_circle(glow_center, r, Color(0.14, 0.85, 0.52, alpha))

	# Subtle secondary cool-emerald accent glow on the far right edge
	var right_glow: Vector2 = Vector2(vp.x * 0.86, vp.y * 0.24)
	for ring_r: int in range(4, 0, -1):
		var rr: float = vp.x * (0.06 * float(ring_r))
		var ra: float = (0.016 + 0.008 * (1.0 - pulse)) * (1.0 - float(ring_r - 1) / 4.5)
		draw_circle(right_glow, rr, Color(0.12, 0.72, 0.48, ra))

	# 3. Ultra-fine minimalist tactical grid
	var grid_col: Color = Color(0.20, 0.68, 0.46, 0.055)
	var x: float = GRID_STEP_PX
	while x < vp.x:
		draw_line(Vector2(x, 0.0), Vector2(x, vp.y), grid_col, 1.0)
		x += GRID_STEP_PX
	var y: float = GRID_STEP_PX
	while y < vp.y:
		draw_line(Vector2(0.0, y), Vector2(vp.x, y), grid_col, 1.0)
		y += GRID_STEP_PX

	# 4. Gentle slow horizontal scanline sweeping smoothly down the viewport
	var scan_y: float = fposmod(_time * 46.0, vp.y + 120.0) - 60.0
	draw_line(Vector2(0.0, scan_y), Vector2(vp.x, scan_y), Color(0.26, 0.94, 0.60, 0.14), 1.5)
	draw_rect(Rect2(0.0, scan_y - 26.0, vp.x, 26.0), Color(0.20, 0.86, 0.54, 0.025), true)

	# 5. Subtle drifting emerald telemetry particles
	for p: Dictionary in _particles:
		var px: float = float(p["x"]) * vp.x
		var py: float = float(p["y"]) * vp.y
		var pr: float = float(p["radius"])
		var p_alpha: float = 0.12 + 0.14 * (0.5 + 0.5 * sin(_time * 1.8 + float(p["phase"])))
		draw_circle(Vector2(px, py), pr, Color(0.32, 0.96, 0.64, p_alpha))

	# 6. Minimalist optical frame corner brackets
	var m: float = 34.0
	var b: float = 28.0
	var b_col: Color = Color(0.28, 0.90, 0.58, 0.42 + 0.12 * pulse)
	draw_line(Vector2(m, m), Vector2(m + b, m), b_col, 1.6)
	draw_line(Vector2(m, m), Vector2(m, m + b), b_col, 1.6)
	draw_line(Vector2(vp.x - m, m), Vector2(vp.x - m - b, m), b_col, 1.6)
	draw_line(Vector2(vp.x - m, m), Vector2(vp.x - m, m + b), b_col, 1.6)
	draw_line(Vector2(m, vp.y - m), Vector2(m + b, vp.y - m), b_col, 1.6)
	draw_line(Vector2(m, vp.y - m), Vector2(m, vp.y - m - b), b_col, 1.6)
	draw_line(Vector2(vp.x - m, vp.y - m), Vector2(vp.x - m - b, vp.y - m), b_col, 1.6)
	draw_line(Vector2(vp.x - m, vp.y - m), Vector2(vp.x - m, vp.y - m - b), b_col, 1.6)
