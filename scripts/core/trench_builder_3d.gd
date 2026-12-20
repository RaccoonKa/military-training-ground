class_name TrenchBuilder3D
extends Node3D

const TEX_LOGS: Texture2D = preload("res://assets/textures/trench_logs.png")
const TEX_PLANKS: Texture2D = preload("res://assets/textures/trench_planks.png")
const TEX_EARTH: Texture2D = preload("res://assets/textures/trench_earth.png")

const FLOOR_Y: float = TrenchGeometry.TRENCH_FLOOR_Y
const DUCKBOARD_Y: float = TrenchGeometry.TRENCH_FLOOR_Y + 0.04
const WALL_TOP_Y: float = TrenchGeometry.WALL_TOP_Y
const BERM_LIP_Y: float = 0.22
const BERM_OUTER_LIP_Y: float = 0.14
const BERM_TOE_Y: float = -0.35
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
	var w_berm_toe: float = w_berm_top + TrenchGeometry.BERM_SLOPE_WIDTH

	var left_in: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, w_inner)
	var right_in: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, -w_inner)
	var left_wall_out: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, w_wall_out)
	var right_wall_out: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, -w_wall_out)
	var left_berm_top: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, w_berm_top)
	var right_berm_top: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, -w_berm_top)
	var left_berm_toe: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, w_berm_toe)
	var right_berm_toe: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, -w_berm_toe)

	_add_mesh_node("LogWallsMesh", _build_log_walls_mesh(left_in, right_in, left_wall_out, right_wall_out), _create_log_material())
	_add_mesh_node("EarthBermsMesh", _build_earth_berms_mesh(left_wall_out, right_wall_out, left_berm_top, right_berm_top, left_berm_toe, right_berm_toe), _create_earth_material())
	_add_mesh_node("TrenchFloorMesh", _build_floor_mesh(left_in, right_in), _create_floor_material())
	_add_mesh_node("TimberDetailsMesh", _build_timber_details_mesh(center, left_in, right_in), _create_plank_material())


func _add_mesh_node(node_name: String, mesh: ArrayMesh, material: StandardMaterial3D) -> void:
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
	left_berm_toe: PackedVector2Array,
	right_berm_toe: PackedVector2Array
) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Low natural earthy parapet collar hugging ground level (0.20m -> 0.14m -> -0.22m tuck into terrain)
	_append_ribbon(st, left_wall_out, BERM_LIP_Y, left_berm_top, BERM_OUTER_LIP_Y, false, 3.0)
	_append_ribbon(st, left_berm_top, BERM_OUTER_LIP_Y, left_berm_toe, BERM_TOE_Y, false, 3.0)

	_append_ribbon(st, right_berm_top, BERM_OUTER_LIP_Y, right_wall_out, BERM_LIP_Y, false, 3.0)
	_append_ribbon(st, right_berm_toe, BERM_TOE_Y, right_berm_top, BERM_OUTER_LIP_Y, false, 3.0)

	# Sloped earthen ramps at left & right trench entrances (connecting ground Y=0 down to FLOOR_Y)
	var last: int = left_wall_out.size() - 1
	_append_berm_endcap(st, left_wall_out[0], left_berm_top[0], left_berm_toe[0], false)
	_append_berm_endcap(st, right_wall_out[0], right_berm_top[0], right_berm_toe[0], true)
	_append_berm_endcap(st, left_wall_out[last], left_berm_top[last], left_berm_toe[last], true)
	_append_berm_endcap(st, right_wall_out[last], right_berm_top[last], right_berm_toe[last], false)

	# Solid earthen entrance ramp skirts sealing both open trench ends to ground Y = 0
	var start_out_dir: Vector2 = (left_wall_out[0] - left_wall_out[1]).normalized()
	var end_out_dir: Vector2 = (left_wall_out[last] - left_wall_out[last - 1]).normalized()
	_append_entrance_ramp(st, left_wall_out[0], right_wall_out[0], left_berm_toe[0], right_berm_toe[0], start_out_dir)
	_append_entrance_ramp(st, right_wall_out[last], left_wall_out[last], right_berm_toe[last], left_berm_toe[last], end_out_dir)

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
	var wing_a: Vector2 = outer_a + outward_dir * (ENTRANCE_RAMP_LENGTH + 0.8)
	var wing_b: Vector2 = outer_b + outward_dir * (ENTRANCE_RAMP_LENGTH + 0.8)

	# Main walking ramp rising from FLOOR_Y (-1.15m) smoothly up to ground (+0.03m)
	_append_quad_uv(
		st,
		Vector3(inner_a.x, FLOOR_Y, inner_a.y),
		Vector3(inner_b.x, FLOOR_Y, inner_b.y),
		Vector3(ext_b.x, 0.03, ext_b.y),
		Vector3(ext_a.x, 0.03, ext_a.y),
		Vector2(0.0, 0.0),
		Vector2(1.0, 0.0),
		Vector2(1.0, 1.5),
		Vector2(0.0, 1.5),
		false
	)
	# Flanking earthen ramp wings sealing sides into surrounding ground
	_append_quad_uv(
		st,
		Vector3(outer_a.x, BERM_TOE_Y, outer_a.y),
		Vector3(inner_a.x, FLOOR_Y, inner_a.y),
		Vector3(ext_a.x, 0.03, ext_a.y),
		Vector3(wing_a.x, BERM_TOE_Y, wing_a.y),
		Vector2(0.0, 0.0),
		Vector2(0.8, 0.0),
		Vector2(0.8, 1.5),
		Vector2(0.0, 1.5),
		false
	)
	_append_quad_uv(
		st,
		Vector3(inner_b.x, FLOOR_Y, inner_b.y),
		Vector3(outer_b.x, BERM_TOE_Y, outer_b.y),
		Vector3(wing_b.x, BERM_TOE_Y, wing_b.y),
		Vector3(ext_b.x, 0.03, ext_b.y),
		Vector2(0.0, 0.0),
		Vector2(0.8, 0.0),
		Vector2(0.8, 1.5),
		Vector2(0.0, 1.5),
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
	var brace_indices: Array[int] = [0, 4, 8, 12, 16]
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

	st.generate_normals()
	return st.commit()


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
	p_toe: Vector2,
	flip_winding: bool
) -> void:
	var w_bot: Vector3 = Vector3(p_wall.x, BERM_TOE_Y, p_wall.y)
	var w_top: Vector3 = Vector3(p_wall.x, BERM_LIP_Y, p_wall.y)
	var t_bot: Vector3 = Vector3(p_top.x, BERM_TOE_Y, p_top.y)
	var t_top: Vector3 = Vector3(p_top.x, BERM_OUTER_LIP_Y, p_top.y)
	var toe: Vector3 = Vector3(p_toe.x, BERM_TOE_Y, p_toe.y)

	_append_quad_uv(st, w_bot, t_bot, t_top, w_top, Vector2(0.0, 1.0), Vector2(0.4, 1.0), Vector2(0.4, 0.0), Vector2(0.0, 0.0), flip_winding)
	_append_triangle_uv(st, t_bot, toe, t_top, Vector2(0.4, 1.0), Vector2(1.0, 1.0), Vector2(0.4, 0.0), flip_winding)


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
	mat.albedo_color = Color(0.86, 0.84, 0.80, 1.0)
	mat.roughness = 0.92
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _create_earth_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_EARTH
	mat.albedo_color = Color(0.84, 0.82, 0.74, 1.0)
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _create_floor_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_EARTH
	mat.albedo_color = Color(0.55, 0.50, 0.44, 1.0)
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat
