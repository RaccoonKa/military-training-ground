class_name TrenchBuilder3D
extends Node3D

const TEX_LOGS: Texture2D = preload("res://assets/textures/trench_logs.png")
const TEX_PLANKS: Texture2D = preload("res://assets/textures/trench_planks.png")
const TEX_EARTH: Texture2D = preload("res://assets/textures/trench_earth.png")
const TEX_TERRAIN: Texture2D = preload("res://assets/textures/terrain_forest.png")
const SHADER_BERM_BLEND: Shader = preload("res://scripts/core/trench_berm_blend.gdshader")
const SHADER_BERM_SKIRT: Shader = preload("res://scripts/core/trench_berm_skirt.gdshader")

const FLOOR_Y: float = TrenchGeometry.TRENCH_FLOOR_Y
const DUCKBOARD_Y: float = TrenchGeometry.TRENCH_FLOOR_Y + 0.04
const FIRING_STEP_Y: float = TrenchGeometry.FIRING_STEP_Y
const WALL_TOP_Y: float = TrenchGeometry.WALL_TOP_Y
const BERM_LIP_Y: float = 0.21
const BERM_OUTER_LIP_Y: float = 0.14
const BERM_MID_Y: float = 0.045
const BERM_TOE_Y: float = 0.015
const BERM_UNDER_Y: float = -0.32
const ENTRANCE_RAMP_LENGTH: float = 3.8
const POST_RADIUS: float = 0.095
const POST_TOP_Y: float = 0.28
const POST_SPACING: float = 2.4
const CROSSBEAM_RADIUS: float = 0.085
const CROSSBEAM_Y: float = 0.06


func _ready() -> void:
	rebuild_trench()


func rebuild_trench() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()

	var center: PackedVector2Array = TrenchGeometry.get_centerline_points()
	var w_inner: float = TrenchGeometry.CHANNEL_HALF_WIDTH
	var w_wall_out: float = w_inner + TrenchGeometry.WALL_THICKNESS
	var w_berm_top: float = w_wall_out + TrenchGeometry.BERM_TOP_WIDTH
	var w_berm_mid: float = w_berm_top + TrenchGeometry.BERM_MID_WIDTH
	var w_berm_toe: float = w_berm_mid + TrenchGeometry.BERM_SLOPE_WIDTH

	var left_in: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, w_inner)
	var right_in: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, -w_inner)
	var left_wall_out: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, w_wall_out)
	var right_wall_out: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, -w_wall_out)
	var left_berm_top: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, w_berm_top)
	var right_berm_top: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, -w_berm_top)
	var left_berm_mid: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, w_berm_mid)
	var right_berm_mid: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, -w_berm_mid)
	var left_berm_toe: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, w_berm_toe)
	var right_berm_toe: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, -w_berm_toe)

	_add_mesh_node("LogWallsMesh", _build_log_walls_mesh(left_in, right_in, left_wall_out, right_wall_out), _create_log_material())
	_add_mesh_node(
		"EarthBermsMesh",
		_build_earth_berms_mesh(left_wall_out, right_wall_out, left_berm_top, right_berm_top, left_berm_mid, right_berm_mid),
		_create_earth_blend_material()
	)
	_add_mesh_node(
		"EarthBermBlendSkirtMesh",
		_build_earth_berm_skirt_mesh(left_berm_mid, right_berm_mid, left_berm_toe, right_berm_toe),
		_create_earth_skirt_material()
	)
	_add_mesh_node("TrenchFloorMesh", _build_floor_mesh(left_in, right_in), _create_floor_material())
	_add_mesh_node("TimberDetailsMesh", _build_timber_details_mesh(center, left_in, right_in), _create_plank_material())
	_add_mesh_node("FiringBaySandbagsMesh", _build_firing_bay_sandbags_mesh(), _create_sandbag_material())
	_add_mesh_node("FiringBayMarkersMesh", _build_firing_bay_markers_mesh(), _create_marker_material())


func _add_mesh_node(node_name: String, mesh: ArrayMesh, material: Material) -> void:
	var inst: MeshInstance3D = MeshInstance3D.new()
	inst.name = node_name
	inst.mesh = mesh
	inst.material_override = material
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)


func _build_log_walls_mesh(
	left_in: PackedVector2Array,
	right_in: PackedVector2Array,
	left_out: PackedVector2Array,
	right_out: PackedVector2Array
) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Sunken timber log walls running from FLOOR_Y (-1.15m) up to WALL_TOP_Y (+0.14m)
	_append_vertical_strip(st, left_in, FLOOR_Y, WALL_TOP_Y, true, 1.8)
	_append_vertical_strip(st, right_in, FLOOR_Y, WALL_TOP_Y, false, 1.8)

	# Narrow top timber rim flush with earthen parapet
	_append_ribbon(st, left_in, WALL_TOP_Y, left_out, WALL_TOP_Y, false, 1.8)
	_append_ribbon(st, right_out, WALL_TOP_Y, right_in, WALL_TOP_Y, false, 1.8)

	# Sloped entry/exit timber endcaps
	var last: int = left_in.size() - 1
	_append_wall_endcap(st, left_in[0], left_out[0], FLOOR_Y, WALL_TOP_Y, false)
	_append_wall_endcap(st, right_out[0], right_in[0], FLOOR_Y, WALL_TOP_Y, false)
	_append_wall_endcap(st, left_out[last], left_in[last], FLOOR_Y, WALL_TOP_Y, false)
	_append_wall_endcap(st, right_in[last], right_out[last], FLOOR_Y, WALL_TOP_Y, false)

	st.generate_normals()
	return st.commit()


func _build_earth_berms_mesh(
	left_wall_out: PackedVector2Array,
	right_wall_out: PackedVector2Array,
	left_berm_top: PackedVector2Array,
	right_berm_top: PackedVector2Array,
	left_berm_mid: PackedVector2Array,
	right_berm_mid: PackedVector2Array
) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Opaque inner & mid earthen parapet completely sealing the dug trench cut,
	# using vertex color R (0.0 -> 0.56) to organically blend fresh earth into meadow grass.
	_append_colored_ribbon(st, left_wall_out, BERM_LIP_Y, 0.0, left_berm_top, BERM_OUTER_LIP_Y, 0.16, false, 3.0)
	_append_colored_ribbon(st, left_berm_top, BERM_OUTER_LIP_Y, 0.16, left_berm_mid, BERM_MID_Y, 0.58, false, 3.0)

	_append_colored_ribbon(st, right_berm_top, BERM_OUTER_LIP_Y, 0.16, right_wall_out, BERM_LIP_Y, 0.0, false, 3.0)
	_append_colored_ribbon(st, right_berm_mid, BERM_MID_Y, 0.58, right_berm_top, BERM_OUTER_LIP_Y, 0.16, false, 3.0)

	# Subtle underground anchor lip right below berm_mid so terrain cut is always watertight
	_append_colored_ribbon(st, left_berm_mid, BERM_MID_Y, 0.62, left_berm_mid, BERM_UNDER_Y, 0.85, false, 3.0)
	_append_colored_ribbon(st, right_berm_mid, BERM_UNDER_Y, 0.85, right_berm_mid, BERM_MID_Y, 0.62, false, 3.0)

	# Sloped earthen endcaps & entrance ramps
	var last: int = left_wall_out.size() - 1
	_append_berm_endcap(st, left_wall_out[0], left_berm_top[0], left_berm_mid[0], false)
	_append_berm_endcap(st, right_wall_out[0], right_berm_top[0], right_berm_mid[0], true)
	_append_berm_endcap(st, left_wall_out[last], left_berm_top[last], left_berm_mid[last], true)
	_append_berm_endcap(st, right_wall_out[last], right_berm_top[last], right_berm_mid[last], false)

	var start_out_dir: Vector2 = (left_wall_out[0] - left_wall_out[1]).normalized()
	var end_out_dir: Vector2 = (left_wall_out[last] - left_wall_out[last - 1]).normalized()
	_append_entrance_ramp(st, left_wall_out[0], right_wall_out[0], left_berm_mid[0], right_berm_mid[0], start_out_dir)
	_append_entrance_ramp(st, right_wall_out[last], left_wall_out[last], right_berm_mid[last], left_berm_mid[last], end_out_dir)

	st.generate_normals()
	return st.commit()


func _build_earth_berm_skirt_mesh(
	left_berm_mid: PackedVector2Array,
	right_berm_mid: PackedVector2Array,
	left_berm_toe: PackedVector2Array,
	right_berm_toe: PackedVector2Array
) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Soft outer skirt lying gently above flat valley grass (0.045m -> 0.015m),
	# feathering COLOR.r from 0.58 to 1.0 so alpha & texture dissolve seamlessly into terrain!
	_append_colored_ribbon(st, left_berm_mid, BERM_MID_Y, 0.56, left_berm_toe, BERM_TOE_Y, 1.0, false, 3.0)
	_append_colored_ribbon(st, right_berm_toe, BERM_TOE_Y, 1.0, right_berm_mid, BERM_MID_Y, 0.56, false, 3.0)

	st.generate_normals()
	return st.commit()


func _append_entrance_ramp(
	st: SurfaceTool,
	inner_a: Vector2,
	inner_b: Vector2,
	outer_a: Vector2,
	outer_b: Vector2,
	outward_dir: Vector2
) -> void:
	var ext_a: Vector2 = inner_a + outward_dir * ENTRANCE_RAMP_LENGTH
	var ext_b: Vector2 = inner_b + outward_dir * ENTRANCE_RAMP_LENGTH
	var wing_a: Vector2 = outer_a + outward_dir * (ENTRANCE_RAMP_LENGTH + 1.1)
	var wing_b: Vector2 = outer_b + outward_dir * (ENTRANCE_RAMP_LENGTH + 1.1)

	var c_earth: Color = Color(0.05, 1.0, 1.0, 1.0)
	var c_grass: Color = Color(0.95, 1.0, 1.0, 1.0)

	# Main walking ramp rising from FLOOR_Y (-1.15m) smoothly up to ground (+0.03m)
	_append_colored_quad_uv(
		st,
		Vector3(inner_a.x, FLOOR_Y, inner_a.y),
		Vector3(inner_b.x, FLOOR_Y, inner_b.y),
		Vector3(ext_b.x, 0.03, ext_b.y),
		Vector3(ext_a.x, 0.03, ext_a.y),
		Vector2(0.0, 0.0),
		Vector2(1.0, 0.0),
		Vector2(1.0, 1.5),
		Vector2(0.0, 1.5),
		c_earth,
		c_earth,
		c_grass,
		c_grass,
		false
	)
	# Flanking earthen ramp wings blending cleanly into meadow grass
	_append_colored_quad_uv(
		st,
		Vector3(outer_a.x, BERM_MID_Y, outer_a.y),
		Vector3(inner_a.x, FLOOR_Y, inner_a.y),
		Vector3(ext_a.x, 0.03, ext_a.y),
		Vector3(wing_a.x, BERM_TOE_Y, wing_a.y),
		Vector2(0.0, 0.0),
		Vector2(0.8, 0.0),
		Vector2(0.8, 1.5),
		Vector2(0.0, 1.5),
		Color(0.58, 1.0, 1.0, 1.0),
		c_earth,
		c_grass,
		c_grass,
		false
	)
	_append_colored_quad_uv(
		st,
		Vector3(inner_b.x, FLOOR_Y, inner_b.y),
		Vector3(outer_b.x, BERM_MID_Y, outer_b.y),
		Vector3(wing_b.x, BERM_TOE_Y, wing_b.y),
		Vector3(ext_b.x, 0.03, ext_b.y),
		Vector2(0.0, 0.0),
		Vector2(0.8, 0.0),
		Vector2(0.8, 1.5),
		Vector2(0.0, 1.5),
		c_earth,
		Color(0.58, 1.0, 1.0, 1.0),
		c_grass,
		c_grass,
		false
	)


func _build_floor_mesh(left_in: PackedVector2Array, right_in: PackedVector2Array) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_ribbon(st, right_in, FLOOR_Y, left_in, FLOOR_Y, false, 2.2)
	st.generate_normals()
	return st.commit()


func _build_timber_details_mesh(
	center: PackedVector2Array,
	left_in: PackedVector2Array,
	right_in: PackedVector2Array
) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Vertical round wooden stakes along both inner log walls
	_append_posts_along_polyline(st, left_in, center)
	_append_posts_along_polyline(st, right_in, center)

	# Wooden duckboard walkways along dug trench bottom
	for i: int in range(center.size() - 1):
		_append_duckboard_segment(st, center[i], center[i + 1])

	# Ground-level wooden cross-braces spanning entrances & traverse throats
	var brace_indices: Array[int] = [0, 4, 12, 16]
	for seg_idx: int in brace_indices:
		if seg_idx < center.size() - 1:
			var mid_l: Vector2 = left_in[seg_idx].lerp(left_in[seg_idx + 1], 0.5)
			var mid_r: Vector2 = right_in[seg_idx].lerp(right_in[seg_idx + 1], 0.5)
			_append_cylinder_between(
				st,
				Vector3(mid_l.x, CROSSBEAM_Y, mid_l.y),
				Vector3(mid_r.x, CROSSBEAM_Y, mid_r.y),
				CROSSBEAM_RADIUS,
				6
			)

	# Raised wooden fire-steps and weapon rest planks at every equipped firing bay
	for bay: Dictionary in TrenchGeometry.get_firing_bays():
		_append_firing_step_timber(st, bay)

	st.generate_normals()
	return st.commit()


func _append_firing_step_timber(st: SurfaceTool, bay: Dictionary) -> void:
	var c_pos: Vector2 = bay["local_pos"] as Vector2
	var dir: Vector2 = bay["dir"] as Vector2
	var fire_dir: Vector2 = bay["fire_dir"] as Vector2
	var bay_half_w: float = 1.12
	var step_front_dist: float = TrenchGeometry.CHANNEL_HALF_WIDTH - 0.04
	var step_back_dist: float = 0.08

	# Raised wooden firing platform tucked against the front (enemy-facing) timber wall
	var front_center: Vector2 = c_pos + fire_dir * step_front_dist
	var back_center: Vector2 = c_pos + fire_dir * step_back_dist
	var fl: Vector2 = front_center - dir * bay_half_w
	var fr: Vector2 = front_center + dir * bay_half_w
	var bl: Vector2 = back_center - dir * bay_half_w
	var br: Vector2 = back_center + dir * bay_half_w

	# Top walking planks of the fire-step (FIRING_STEP_Y = -0.67m)
	_append_quad_uv(
		st,
		Vector3(bl.x, FIRING_STEP_Y, bl.y),
		Vector3(br.x, FIRING_STEP_Y, br.y),
		Vector3(fr.x, FIRING_STEP_Y, fr.y),
		Vector3(fl.x, FIRING_STEP_Y, fl.y),
		Vector2(0.0, 0.0),
		Vector2(1.6, 0.0),
		Vector2(1.6, 0.8),
		Vector2(0.0, 0.8),
		false
	)
	# Back riser wall down to FLOOR_Y
	_append_quad_uv(
		st,
		Vector3(bl.x, FLOOR_Y, bl.y),
		Vector3(br.x, FLOOR_Y, br.y),
		Vector3(br.x, FIRING_STEP_Y, br.y),
		Vector3(bl.x, FIRING_STEP_Y, bl.y),
		Vector2(0.0, 0.6),
		Vector2(1.6, 0.6),
		Vector2(1.6, 0.0),
		Vector2(0.0, 0.0),
		false
	)
	# Left and right step side walls
	_append_quad_uv(
		st,
		Vector3(fl.x, FLOOR_Y, fl.y),
		Vector3(bl.x, FLOOR_Y, bl.y),
		Vector3(bl.x, FIRING_STEP_Y, bl.y),
		Vector3(fl.x, FIRING_STEP_Y, fl.y),
		Vector2(0.0, 0.6),
		Vector2(0.8, 0.6),
		Vector2(0.8, 0.0),
		Vector2(0.0, 0.0),
		false
	)
	_append_quad_uv(
		st,
		Vector3(br.x, FLOOR_Y, br.y),
		Vector3(fr.x, FLOOR_Y, fr.y),
		Vector3(fr.x, FIRING_STEP_Y, fr.y),
		Vector3(br.x, FIRING_STEP_Y, br.y),
		Vector2(0.0, 0.6),
		Vector2(0.8, 0.6),
		Vector2(0.8, 0.0),
		Vector2(0.0, 0.0),
		false
	)

	# Weapon rest elbow-shelf plank mounted on top of the front log wall embrasure
	var rest_center: Vector2 = c_pos + fire_dir * (TrenchGeometry.CHANNEL_HALF_WIDTH + TrenchGeometry.WALL_THICKNESS * 0.55)
	_append_oriented_box(
		st,
		Vector3(rest_center.x, WALL_TOP_Y + 0.08, rest_center.y),
		dir,
		fire_dir,
		Vector3(1.18, 0.12, 0.44)
	)


func _build_firing_bay_sandbags_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var parapet_offset: float = TrenchGeometry.CHANNEL_HALF_WIDTH + TrenchGeometry.WALL_THICKNESS + 0.34
	for bay: Dictionary in TrenchGeometry.get_firing_bays():
		var c_pos: Vector2 = bay["local_pos"] as Vector2
		var dir: Vector2 = bay["dir"] as Vector2
		var fire_dir: Vector2 = bay["fire_dir"] as Vector2
		var base_front: Vector2 = c_pos + fire_dir * parapet_offset

		# Left and right sandbag flanks framing a clear ~0.95m firing embrasure
		for side: float in [-1.0, 1.0]:
			# Bottom tier (2 sandbags side by side)
			for k: int in range(2):
				var lateral: float = side * (0.78 + float(k) * 0.44)
				var forward_jitter: float = float(k) * -0.05
				var p: Vector2 = base_front + dir * lateral + fire_dir * forward_jitter
				_append_oriented_box(
					st,
					Vector3(p.x, WALL_TOP_Y + 0.12, p.y),
					dir,
					fire_dir,
					Vector3(0.46, 0.22, 0.34)
				)
			# Upper tier (1 staggered sandbag + slightly higher cheek cover)
			var top_p: Vector2 = base_front + dir * (side * 0.96) + fire_dir * 0.03
			_append_oriented_box(
				st,
				Vector3(top_p.x, WALL_TOP_Y + 0.31, top_p.y),
				dir,
				fire_dir,
				Vector3(0.56, 0.20, 0.30)
			)

	st.generate_normals()
	return st.commit()


func _build_firing_bay_markers_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Subtle tactical forward-chevron painted on each fire-step platform so firing spots read clearly from RTS altitude
	var marker_y: float = FIRING_STEP_Y + 0.025
	for bay: Dictionary in TrenchGeometry.get_firing_bays():
		var c_pos: Vector2 = bay["local_pos"] as Vector2
		var dir: Vector2 = bay["dir"] as Vector2
		var fire_dir: Vector2 = bay["fire_dir"] as Vector2
		var step_c: Vector2 = c_pos + fire_dir * 0.58

		var tip: Vector2 = step_c + fire_dir * 0.34
		var left_wing: Vector2 = step_c - dir * 0.42 - fire_dir * 0.12
		var right_wing: Vector2 = step_c + dir * 0.42 - fire_dir * 0.12
		var inner_tip: Vector2 = step_c + fire_dir * 0.14
		var left_in: Vector2 = step_c - dir * 0.26 - fire_dir * 0.18
		var right_in: Vector2 = step_c + dir * 0.26 - fire_dir * 0.18

		_append_quad_uv(
			st,
			Vector3(left_wing.x, marker_y, left_wing.y),
			Vector3(tip.x, marker_y, tip.y),
			Vector3(inner_tip.x, marker_y, inner_tip.y),
			Vector3(left_in.x, marker_y, left_in.y),
			Vector2.ZERO, Vector2.ONE, Vector2.ONE, Vector2.ZERO,
			false
		)
		_append_quad_uv(
			st,
			Vector3(tip.x, marker_y, tip.y),
			Vector3(right_wing.x, marker_y, right_wing.y),
			Vector3(right_in.x, marker_y, right_in.y),
			Vector3(inner_tip.x, marker_y, inner_tip.y),
			Vector2.ZERO, Vector2.ONE, Vector2.ONE, Vector2.ZERO,
			false
		)

	st.generate_normals()
	return st.commit()


func _append_oriented_box(
	st: SurfaceTool,
	center: Vector3,
	axis_x_xz: Vector2,
	axis_z_xz: Vector2,
	size: Vector3
) -> void:
	var ax: Vector3 = Vector3(axis_x_xz.x, 0.0, axis_x_xz.y).normalized() * (size.x * 0.5)
	var ay: Vector3 = Vector3(0.0, size.y * 0.5, 0.0)
	var az: Vector3 = Vector3(axis_z_xz.x, 0.0, axis_z_xz.y).normalized() * (size.z * 0.5)

	var p000: Vector3 = center - ax - ay - az
	var p100: Vector3 = center + ax - ay - az
	var p101: Vector3 = center + ax - ay + az
	var p001: Vector3 = center - ax - ay + az
	var p010: Vector3 = center - ax + ay - az
	var p110: Vector3 = center + ax + ay - az
	var p111: Vector3 = center + ax + ay + az
	var p011: Vector3 = center - ax + ay + az

	# Top
	_append_quad_uv(st, p010, p110, p111, p011, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), false)
	# Front (+az)
	_append_quad_uv(st, p001, p101, p111, p011, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), false)
	# Back (-az)
	_append_quad_uv(st, p100, p000, p010, p110, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), false)
	# Left (-ax)
	_append_quad_uv(st, p000, p001, p011, p010, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), false)
	# Right (+ax)
	_append_quad_uv(st, p101, p100, p110, p111, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), false)


func _append_vertical_strip(
	st: SurfaceTool,
	poly: PackedVector2Array,
	y_bottom: float,
	y_top: float,
	flip_winding: bool,
	u_scale_meters: float
) -> void:
	var accum_u: float = 0.0
	for i: int in range(poly.size() - 1):
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[i + 1]
		var seg_len: float = a.distance_to(b)
		var u0: float = accum_u / u_scale_meters
		var u1: float = (accum_u + seg_len) / u_scale_meters
		accum_u += seg_len

		var v0: Vector3 = Vector3(a.x, y_bottom, a.y)
		var v1: Vector3 = Vector3(b.x, y_bottom, b.y)
		var v2: Vector3 = Vector3(b.x, y_top, b.y)
		var v3: Vector3 = Vector3(a.x, y_top, a.y)
		_append_quad_uv(st, v0, v1, v2, v3, Vector2(u0, 1.0), Vector2(u1, 1.0), Vector2(u1, 0.0), Vector2(u0, 0.0), flip_winding)


func _append_ribbon(
	st: SurfaceTool,
	poly_a: PackedVector2Array,
	y_a: float,
	poly_b: PackedVector2Array,
	y_b: float,
	flip_winding: bool,
	uv_tile_meters: float
) -> void:
	for i: int in range(poly_a.size() - 1):
		var a0: Vector2 = poly_a[i]
		var a1: Vector2 = poly_a[i + 1]
		var b0: Vector2 = poly_b[i]
		var b1: Vector2 = poly_b[i + 1]

		var v0: Vector3 = Vector3(a0.x, y_a, a0.y)
		var v1: Vector3 = Vector3(a1.x, y_a, a1.y)
		var v2: Vector3 = Vector3(b1.x, y_b, b1.y)
		var v3: Vector3 = Vector3(b0.x, y_b, b0.y)

		_append_quad_uv(
			st,
			v0,
			v1,
			v2,
			v3,
			a0 / uv_tile_meters,
			a1 / uv_tile_meters,
			b1 / uv_tile_meters,
			b0 / uv_tile_meters,
			flip_winding
		)


func _append_colored_ribbon(
	st: SurfaceTool,
	poly_a: PackedVector2Array,
	y_a: float,
	blend_a: float,
	poly_b: PackedVector2Array,
	y_b: float,
	blend_b: float,
	flip_winding: bool,
	uv_tile_meters: float
) -> void:
	var col_a: Color = Color(blend_a, 1.0, 1.0, 1.0)
	var col_b: Color = Color(blend_b, 1.0, 1.0, 1.0)
	for i: int in range(poly_a.size() - 1):
		var a0: Vector2 = poly_a[i]
		var a1: Vector2 = poly_a[i + 1]
		var b0: Vector2 = poly_b[i]
		var b1: Vector2 = poly_b[i + 1]

		var v0: Vector3 = Vector3(a0.x, y_a, a0.y)
		var v1: Vector3 = Vector3(a1.x, y_a, a1.y)
		var v2: Vector3 = Vector3(b1.x, y_b, b1.y)
		var v3: Vector3 = Vector3(b0.x, y_b, b0.y)

		_append_colored_quad_uv(
			st,
			v0,
			v1,
			v2,
			v3,
			a0 / uv_tile_meters,
			a1 / uv_tile_meters,
			b1 / uv_tile_meters,
			b0 / uv_tile_meters,
			col_a,
			col_a,
			col_b,
			col_b,
			flip_winding
		)


func _append_wall_endcap(
	st: SurfaceTool,
	p0: Vector2,
	p1: Vector2,
	y_bottom: float,
	y_top: float,
	flip_winding: bool
) -> void:
	var v0: Vector3 = Vector3(p0.x, y_bottom, p0.y)
	var v1: Vector3 = Vector3(p1.x, y_bottom, p1.y)
	var v2: Vector3 = Vector3(p1.x, y_top, p1.y)
	var v3: Vector3 = Vector3(p0.x, y_top, p0.y)
	_append_quad_uv(st, v0, v1, v2, v3, Vector2(0.0, 1.0), Vector2(0.25, 1.0), Vector2(0.25, 0.0), Vector2(0.0, 0.0), flip_winding)


func _append_berm_endcap(
	st: SurfaceTool,
	p_wall: Vector2,
	p_top: Vector2,
	p_mid: Vector2,
	flip_winding: bool
) -> void:
	var w_bot: Vector3 = Vector3(p_wall.x, BERM_UNDER_Y, p_wall.y)
	var w_top: Vector3 = Vector3(p_wall.x, BERM_LIP_Y, p_wall.y)
	var t_bot: Vector3 = Vector3(p_top.x, BERM_UNDER_Y, p_top.y)
	var t_top: Vector3 = Vector3(p_top.x, BERM_OUTER_LIP_Y, p_top.y)
	var mid_top: Vector3 = Vector3(p_mid.x, BERM_MID_Y, p_mid.y)
	var mid_bot: Vector3 = Vector3(p_mid.x, BERM_UNDER_Y, p_mid.y)

	var c0: Color = Color(0.0, 1.0, 1.0, 1.0)
	var c1: Color = Color(0.18, 1.0, 1.0, 1.0)
	var c2: Color = Color(0.62, 1.0, 1.0, 1.0)

	_append_colored_quad_uv(st, w_bot, t_bot, t_top, w_top, Vector2(0.0, 1.0), Vector2(0.4, 1.0), Vector2(0.4, 0.0), Vector2(0.0, 0.0), c0, c1, c1, c0, flip_winding)
	_append_colored_quad_uv(st, t_bot, mid_bot, mid_top, t_top, Vector2(0.4, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), Vector2(0.4, 0.0), c1, c2, c2, c1, flip_winding)


func _append_posts_along_polyline(
	st: SurfaceTool,
	wall_poly: PackedVector2Array,
	center_poly: PackedVector2Array
) -> void:
	for i: int in range(wall_poly.size()):
		var inward: Vector2 = (center_poly[i] - wall_poly[i]).normalized()
		var corner_pt: Vector2 = wall_poly[i] + inward * (POST_RADIUS * 0.65)
		_append_vertical_post(st, corner_pt)

		if i < wall_poly.size() - 1:
			var a: Vector2 = wall_poly[i]
			var b: Vector2 = wall_poly[i + 1]
			var seg_len: float = a.distance_to(b)
			var subdivisions: int = int(floor(seg_len / POST_SPACING))
			if subdivisions >= 2:
				var seg_inward: Vector2 = (center_poly[i].lerp(center_poly[i + 1], 0.5) - a.lerp(b, 0.5)).normalized()
				for k: int in range(1, subdivisions):
					var t: float = float(k) / float(subdivisions)
					var pt: Vector2 = a.lerp(b, t) + seg_inward * (POST_RADIUS * 0.65)
					_append_vertical_post(st, pt)


func _append_vertical_post(st: SurfaceTool, pos_xz: Vector2) -> void:
	_append_cylinder_between(
		st,
		Vector3(pos_xz.x, FLOOR_Y, pos_xz.y),
		Vector3(pos_xz.x, POST_TOP_Y, pos_xz.y),
		POST_RADIUS,
		6
	)


func _append_duckboard_segment(st: SurfaceTool, a: Vector2, b: Vector2) -> void:
	var dir: Vector2 = (b - a).normalized()
	var side: Vector2 = Vector2(-dir.y, dir.x) * 0.66
	var inset_a: Vector2 = a + dir * 0.25
	var inset_b: Vector2 = b - dir * 0.25
	if inset_a.distance_to(inset_b) < 0.4:
		return

	var p0: Vector2 = inset_a - side
	var p1: Vector2 = inset_b - side
	var p2: Vector2 = inset_b + side
	var p3: Vector2 = inset_a + side

	var v0: Vector3 = Vector3(p0.x, DUCKBOARD_Y, p0.y)
	var v1: Vector3 = Vector3(p1.x, DUCKBOARD_Y, p1.y)
	var v2: Vector3 = Vector3(p2.x, DUCKBOARD_Y, p2.y)
	var v3: Vector3 = Vector3(p3.x, DUCKBOARD_Y, p3.y)
	var seg_len: float = inset_a.distance_to(inset_b)
	_append_quad_uv(st, v0, v1, v2, v3, Vector2(0.0, 0.0), Vector2(0.0, seg_len / 1.4), Vector2(0.8, seg_len / 1.4), Vector2(0.8, 0.0), false)


func _append_cylinder_between(
	st: SurfaceTool,
	start: Vector3,
	end: Vector3,
	radius: float,
	sides: int
) -> void:
	var axis: Vector3 = end - start
	var length: float = axis.length()
	if length < 0.001:
		return

	var up_dir: Vector3 = axis / length
	var ref_vec: Vector3 = Vector3.RIGHT if absf(up_dir.dot(Vector3.UP)) > 0.9 else Vector3.UP
	var tangent: Vector3 = up_dir.cross(ref_vec).normalized()
	var bitangent: Vector3 = up_dir.cross(tangent).normalized()

	var step: float = TAU / float(sides)
	for i: int in range(sides):
		var a0: float = float(i) * step
		var a1: float = float(i + 1) * step
		var r0: Vector3 = (tangent * cos(a0) + bitangent * sin(a0)) * radius
		var r1: Vector3 = (tangent * cos(a1) + bitangent * sin(a1)) * radius

		var b0: Vector3 = start + r0
		var b1: Vector3 = start + r1
		var t0: Vector3 = end + r0
		var t1: Vector3 = end + r1

		var u0: float = float(i) / float(sides)
		var u1: float = float(i + 1) / float(sides)
		_append_quad_uv(st, b0, b1, t1, t0, Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, length), Vector2(u0, length), true)
		_append_triangle_uv(st, end, t0, t1, Vector2(0.5, 0.5), Vector2(u0, 0.5), Vector2(u1, 0.5), false)


func _append_quad_uv(
	st: SurfaceTool,
	v0: Vector3,
	v1: Vector3,
	v2: Vector3,
	v3: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	uv3: Vector2,
	flip_winding: bool
) -> void:
	_append_triangle_uv(st, v0, v1, v2, uv0, uv1, uv2, flip_winding)
	_append_triangle_uv(st, v0, v2, v3, uv0, uv2, uv3, flip_winding)


func _append_triangle_uv(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	uv_a: Vector2,
	uv_b: Vector2,
	uv_c: Vector2,
	flip_winding: bool
) -> void:
	if flip_winding:
		st.set_uv(uv_a)
		st.add_vertex(a)
		st.set_uv(uv_c)
		st.add_vertex(c)
		st.set_uv(uv_b)
		st.add_vertex(b)
	else:
		st.set_uv(uv_a)
		st.add_vertex(a)
		st.set_uv(uv_b)
		st.add_vertex(b)
		st.set_uv(uv_c)
		st.add_vertex(c)


func _append_colored_quad_uv(
	st: SurfaceTool,
	v0: Vector3,
	v1: Vector3,
	v2: Vector3,
	v3: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	uv3: Vector2,
	c0: Color,
	c1: Color,
	c2: Color,
	c3: Color,
	flip_winding: bool
) -> void:
	_append_colored_triangle_uv(st, v0, v1, v2, uv0, uv1, uv2, c0, c1, c2, flip_winding)
	_append_colored_triangle_uv(st, v0, v2, v3, uv0, uv2, uv3, c0, c2, c3, flip_winding)


func _append_colored_triangle_uv(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	uv_a: Vector2,
	uv_b: Vector2,
	uv_c: Vector2,
	col_a: Color,
	col_b: Color,
	col_c: Color,
	flip_winding: bool
) -> void:
	if flip_winding:
		st.set_color(col_a)
		st.set_uv(uv_a)
		st.add_vertex(a)
		st.set_color(col_c)
		st.set_uv(uv_c)
		st.add_vertex(c)
		st.set_color(col_b)
		st.set_uv(uv_b)
		st.add_vertex(b)
	else:
		st.set_color(col_a)
		st.set_uv(uv_a)
		st.add_vertex(a)
		st.set_color(col_b)
		st.set_uv(uv_b)
		st.add_vertex(b)
		st.set_color(col_c)
		st.set_uv(uv_c)
		st.add_vertex(c)


func _create_log_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_LOGS
	mat.roughness = 0.94
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _create_plank_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_PLANKS
	mat.albedo_color = Color(0.88, 0.85, 0.79, 1.0)
	mat.roughness = 0.92
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _create_earth_blend_material() -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = SHADER_BERM_BLEND
	mat.set_shader_parameter("earth_tex", TEX_EARTH)
	mat.set_shader_parameter("grass_tex", TEX_TERRAIN)
	mat.set_shader_parameter("earth_uv_scale", 0.34)
	mat.set_shader_parameter("grass_uv_scale", 0.068)
	return mat


func _create_earth_skirt_material() -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = SHADER_BERM_SKIRT
	mat.set_shader_parameter("earth_tex", TEX_EARTH)
	mat.set_shader_parameter("grass_tex", TEX_TERRAIN)
	mat.set_shader_parameter("earth_uv_scale", 0.34)
	mat.set_shader_parameter("grass_uv_scale", 0.068)
	return mat


func _create_floor_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_EARTH
	mat.albedo_color = Color(0.55, 0.50, 0.44, 1.0)
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _create_sandbag_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_EARTH
	mat.albedo_color = Color(0.76, 0.70, 0.56, 1.0)
	mat.roughness = 0.98
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _create_marker_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.92, 0.84, 0.52, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat
