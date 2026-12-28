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
const BERM_CREST_Y: float = 0.20
const BERM_MID_Y: float = 0.055
const BERM_TOE_Y: float = 0.022
const ENTRANCE_RAMP_LENGTH: float = 4.2
const POST_RADIUS: float = 0.095
const POST_TOP_Y: float = 0.28
const POST_SPACING: float = 2.4
const CROSSBEAM_RADIUS: float = 0.085
const CROSSBEAM_Y: float = 0.06
const OUTER_BERM_MITER_DENOM: float = 0.65


func _ready() -> void:
	rebuild_trench()


func rebuild_trench() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()

	var center: PackedVector2Array = TrenchGeometry.get_centerline_points()
	var w_inner: float = TrenchGeometry.CHANNEL_HALF_WIDTH
	var w_wall_out: float = w_inner + TrenchGeometry.WALL_THICKNESS
	var w_berm_in: float = w_wall_out - 0.04
	var w_berm_top: float = w_wall_out + TrenchGeometry.BERM_TOP_WIDTH
	var w_berm_mid: float = w_berm_top + TrenchGeometry.BERM_MID_WIDTH
	var w_berm_toe: float = w_berm_mid + TrenchGeometry.BERM_SLOPE_WIDTH

	var left_in: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, w_inner)
	var right_in: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, -w_inner)
	var left_wall_out: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, w_wall_out)
	var right_wall_out: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, -w_wall_out)
	var left_berm_in: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, w_berm_in)
	var right_berm_in: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, -w_berm_in)
	var left_berm_top: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, w_berm_top, 0.52)
	var right_berm_top: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, -w_berm_top, 0.52)
	var left_berm_mid: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, w_berm_mid, OUTER_BERM_MITER_DENOM)
	var right_berm_mid: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, -w_berm_mid, OUTER_BERM_MITER_DENOM)
	var left_berm_toe: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, w_berm_toe, OUTER_BERM_MITER_DENOM)
	var right_berm_toe: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, -w_berm_toe, OUTER_BERM_MITER_DENOM)

	_add_mesh_node("LogWallsMesh", _build_log_walls_mesh(left_in, right_in, left_wall_out, right_wall_out), _create_log_material())
	_add_mesh_node(
		"EarthBermsMesh",
		_build_earth_berms_mesh(left_berm_in, right_berm_in, left_berm_top, right_berm_top, left_berm_mid, right_berm_mid),
		_create_earth_blend_material()
	)
	_add_mesh_node(
		"EarthBermBlendSkirtMesh",
		_build_earth_berm_skirt_mesh(left_berm_mid, right_berm_mid, left_berm_toe, right_berm_toe),
		_create_earth_skirt_material()
	)
	_add_mesh_node("TrenchFloorMesh", _build_floor_mesh(left_in, right_in), _create_floor_material())
	_add_mesh_node("TimberDetailsMesh", _build_timber_details_mesh(center, left_in, right_in), _create_plank_material())
	_add_mesh_node("FiringBayMarkersMesh", _build_firing_bay_markers_mesh(), _create_marker_material())

	# 4 dug-in forward firing alcoves with compact climb-out steps (replaces sandbag stacks)
	_build_firing_alcoves()

	# Rear communication trench ("Ход сообщения в тыл") + small side spur
	_build_branch_channel("RearComm", TrenchGeometry.get_rear_comm_points(), TrenchGeometry.COMM_HALF_WIDTH, false, true, TrenchGeometry.CHANNEL_HALF_WIDTH)
	_build_branch_channel("SideSpur", TrenchGeometry.get_side_spur_points(), 0.48, false, false, TrenchGeometry.COMM_HALF_WIDTH)

	# Covered dugout slit ("Перекрытая щель") + side niches ("Ниши")
	_build_covered_slit()
	_build_niches()

	# Two dug-in vehicle fighting emplacements ("Запасной окоп для БМП" слева, "Окоп для БМП" справа)
	_build_vehicle_trenches()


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

	# Split rear (left_*) wall cleanly at T-junction so rear communication trench connects openly!
	var junc: Dictionary = TrenchGeometry.get_rear_comm_junction()
	var j_seg: int = int(junc["seg"])
	var j_pos: Vector2 = junc["pos"] as Vector2
	var j_hw: float = float(junc["half_width"])

	var left_in_parts: Array[PackedVector2Array] = _split_polyline_for_gap(left_in, j_seg, j_pos, j_hw)
	var left_out_parts: Array[PackedVector2Array] = _split_polyline_for_gap(left_out, j_seg, j_pos, j_hw)

	for p_idx: int in range(left_in_parts.size()):
		var li: PackedVector2Array = left_in_parts[p_idx]
		var lo: PackedVector2Array = left_out_parts[p_idx]
		_append_vertical_strip(st, li, FLOOR_Y, WALL_TOP_Y, true, 1.8)
		_append_vertical_strip(st, lo, FLOOR_Y * 0.45, WALL_TOP_Y, false, 1.8)
		_append_upward_ribbon(st, li, WALL_TOP_Y, lo, WALL_TOP_Y, 1.8)

	# Front (right_*) wall split cleanly at all 4 dug-in firing alcoves!
	var alcove_gaps: Array[Dictionary] = _get_front_alcove_gaps(0.06)
	var right_in_parts: Array[PackedVector2Array] = _split_polyline_for_multiple_gaps(right_in, alcove_gaps)
	var right_out_parts: Array[PackedVector2Array] = _split_polyline_for_multiple_gaps(right_out, alcove_gaps)
	for p_idx: int in range(mini(right_in_parts.size(), right_out_parts.size())):
		var ri: PackedVector2Array = right_in_parts[p_idx]
		var ro: PackedVector2Array = right_out_parts[p_idx]
		_append_vertical_strip(st, ri, FLOOR_Y, WALL_TOP_Y, false, 1.8)
		_append_vertical_strip(st, ro, FLOOR_Y * 0.45, WALL_TOP_Y, true, 1.8)
		_append_upward_ribbon(st, ro, WALL_TOP_Y, ri, WALL_TOP_Y, 1.8)

	# Entry/exit timber endcaps
	var last: int = left_in.size() - 1
	_append_wall_endcap(st, left_in[0], left_out[0], FLOOR_Y, WALL_TOP_Y, false)
	_append_wall_endcap(st, right_out[0], right_in[0], FLOOR_Y, WALL_TOP_Y, false)
	_append_wall_endcap(st, left_out[last], left_in[last], FLOOR_Y, WALL_TOP_Y, false)
	_append_wall_endcap(st, right_in[last], right_out[last], FLOOR_Y, WALL_TOP_Y, false)

	st.generate_normals()
	return st.commit()


func _build_earth_berms_mesh(
	left_berm_in: PackedVector2Array,
	right_berm_in: PackedVector2Array,
	left_berm_top: PackedVector2Array,
	right_berm_top: PackedVector2Array,
	left_berm_mid: PackedVector2Array,
	right_berm_mid: PackedVector2Array
) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Split rear (left_*) earth berm at rear communication trench junction so berm never crosses the passage!
	var junc: Dictionary = TrenchGeometry.get_rear_comm_junction()
	var j_seg: int = int(junc["seg"])
	var j_pos: Vector2 = junc["pos"] as Vector2
	var j_hw: float = float(junc["half_width"]) + 0.15

	var l_in_parts: Array[PackedVector2Array] = _split_polyline_for_gap(left_berm_in, j_seg, j_pos, j_hw)
	var l_top_parts: Array[PackedVector2Array] = _split_polyline_for_gap(left_berm_top, j_seg, j_pos, j_hw + 0.25)
	var l_mid_parts: Array[PackedVector2Array] = _split_polyline_for_gap(left_berm_mid, j_seg, j_pos, j_hw + 0.55)
	for p_idx: int in range(l_in_parts.size()):
		_append_upward_colored_ribbon(st, l_in_parts[p_idx], WALL_TOP_Y, 0.0, l_top_parts[p_idx], BERM_CREST_Y, 0.14, 3.0)
		_append_upward_colored_ribbon(st, l_top_parts[p_idx], BERM_CREST_Y, 0.14, l_mid_parts[p_idx], BERM_MID_Y, 0.62, 3.0)

	var r_in_parts: Array[PackedVector2Array] = _split_polyline_for_multiple_gaps(right_berm_in, _get_front_alcove_gaps(0.14))
	var r_top_parts: Array[PackedVector2Array] = _split_polyline_for_multiple_gaps(right_berm_top, _get_front_alcove_gaps(0.32))
	var r_mid_parts: Array[PackedVector2Array] = _split_polyline_for_multiple_gaps(right_berm_mid, _get_front_alcove_gaps(0.55))
	for p_idx: int in range(mini(r_in_parts.size(), mini(r_top_parts.size(), r_mid_parts.size()))):
		_append_upward_colored_ribbon(st, r_in_parts[p_idx], WALL_TOP_Y, 0.0, r_top_parts[p_idx], BERM_CREST_Y, 0.14, 3.0)
		_append_upward_colored_ribbon(st, r_top_parts[p_idx], BERM_CREST_Y, 0.14, r_mid_parts[p_idx], BERM_MID_Y, 0.62, 3.0)

	# Smooth sloped earthen entrance ramps at both ends (strictly upward +Y normals, zero dark artifacts)
	var last: int = left_berm_in.size() - 1
	var start_out_dir: Vector2 = (left_berm_in[0] - left_berm_in[1]).normalized()
	var end_out_dir: Vector2 = (left_berm_in[last] - left_berm_in[last - 1]).normalized()

	_append_clean_entrance_ramp(
		st,
		left_berm_in[0], right_berm_in[0],
		left_berm_top[0], right_berm_top[0],
		left_berm_mid[0], right_berm_mid[0],
		start_out_dir
	)
	_append_clean_entrance_ramp(
		st,
		left_berm_in[last], right_berm_in[last],
		left_berm_top[last], right_berm_top[last],
		left_berm_mid[last], right_berm_mid[last],
		end_out_dir
	)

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

	# Feathering outer skirt lying cleanly above flat valley grass (0.055m -> 0.022m)
	var junc: Dictionary = TrenchGeometry.get_rear_comm_junction()
	var j_seg: int = int(junc["seg"])
	var j_pos: Vector2 = junc["pos"] as Vector2
	var j_hw: float = float(junc["half_width"]) + 0.55
	var l_mid_parts: Array[PackedVector2Array] = _split_polyline_for_gap(left_berm_mid, j_seg, j_pos, j_hw)
	var l_toe_parts: Array[PackedVector2Array] = _split_polyline_for_gap(left_berm_toe, j_seg, j_pos, j_hw + 0.35)
	for p_idx: int in range(l_mid_parts.size()):
		_append_upward_colored_ribbon(st, l_mid_parts[p_idx], BERM_MID_Y, 0.60, l_toe_parts[p_idx], BERM_TOE_Y, 1.0, 3.0)
	var r_mid_s: Array[PackedVector2Array] = _split_polyline_for_multiple_gaps(right_berm_mid, _get_front_alcove_gaps(0.55))
	var r_toe_s: Array[PackedVector2Array] = _split_polyline_for_multiple_gaps(right_berm_toe, _get_front_alcove_gaps(0.75))
	for p_idx: int in range(mini(r_mid_s.size(), r_toe_s.size())):
		_append_upward_colored_ribbon(st, r_mid_s[p_idx], BERM_MID_Y, 0.60, r_toe_s[p_idx], BERM_TOE_Y, 1.0, 3.0)

	# Softly feathered end caps around both entrance ramp aprons
	var last: int = left_berm_mid.size() - 1
	var start_out_dir: Vector2 = (left_berm_mid[0] - left_berm_mid[1]).normalized()
	var end_out_dir: Vector2 = (left_berm_mid[last] - left_berm_mid[last - 1]).normalized()
	_append_entrance_skirt_apron(st, left_berm_mid[0], right_berm_mid[0], left_berm_toe[0], right_berm_toe[0], start_out_dir)
	_append_entrance_skirt_apron(st, left_berm_mid[last], right_berm_mid[last], left_berm_toe[last], right_berm_toe[last], end_out_dir)

	st.generate_normals()
	return st.commit()


func _append_clean_entrance_ramp(
	st: SurfaceTool,
	in_l: Vector2,
	in_r: Vector2,
	top_l: Vector2,
	top_r: Vector2,
	mid_l: Vector2,
	mid_r: Vector2,
	outward_dir: Vector2
) -> void:
	var ext_l: Vector2 = in_l + outward_dir * ENTRANCE_RAMP_LENGTH
	var ext_r: Vector2 = in_r + outward_dir * ENTRANCE_RAMP_LENGTH
	var ext_top_l: Vector2 = top_l + outward_dir * (ENTRANCE_RAMP_LENGTH + 0.5)
	var ext_top_r: Vector2 = top_r + outward_dir * (ENTRANCE_RAMP_LENGTH + 0.5)
	var ext_mid_l: Vector2 = mid_l + outward_dir * (ENTRANCE_RAMP_LENGTH + 1.0)
	var ext_mid_r: Vector2 = mid_r + outward_dir * (ENTRANCE_RAMP_LENGTH + 1.0)

	var c_earth: Color = Color(0.05, 1.0, 1.0, 1.0)
	var c_crest: Color = Color(0.16, 1.0, 1.0, 1.0)
	var c_mid: Color = Color(0.62, 1.0, 1.0, 1.0)
	var c_grass: Color = Color(0.92, 1.0, 1.0, 1.0)

	# Central walking ramp rising smoothly from FLOOR_Y (-1.15m) up to ground (BERM_MID_Y)
	_append_upward_colored_quad(
		st,
		Vector3(in_l.x, FLOOR_Y, in_l.y),
		Vector3(in_r.x, FLOOR_Y, in_r.y),
		Vector3(ext_r.x, BERM_MID_Y, ext_r.y),
		Vector3(ext_l.x, BERM_MID_Y, ext_l.y),
		c_earth, c_earth, c_grass, c_grass
	)

	# Left inner cheek triangle sealing wall endcap smoothly down to walking ramp
	_append_upward_colored_triangle(
		st,
		Vector3(in_l.x, FLOOR_Y, in_l.y),
		Vector3(in_l.x, WALL_TOP_Y, in_l.y),
		Vector3(ext_l.x, BERM_MID_Y, ext_l.y),
		Vector2(in_l.x, in_l.y) / 3.0,
		Vector2(in_l.x, in_l.y) / 3.0,
		Vector2(ext_l.x, ext_l.y) / 3.0,
		c_earth, c_earth, c_grass
	)
	# Left sloped earthen bank seamlessly sharing edge (in_l@WALL_TOP_Y -> top_l -> mid_l) with EarthBermsMesh
	_append_upward_colored_quad(
		st,
		Vector3(in_l.x, WALL_TOP_Y, in_l.y),
		Vector3(ext_l.x, BERM_MID_Y, ext_l.y),
		Vector3(ext_top_l.x, BERM_MID_Y, ext_top_l.y),
		Vector3(top_l.x, BERM_CREST_Y, top_l.y),
		c_earth, c_grass, c_grass, c_crest
	)
	_append_upward_colored_quad(
		st,
		Vector3(top_l.x, BERM_CREST_Y, top_l.y),
		Vector3(ext_top_l.x, BERM_MID_Y, ext_top_l.y),
		Vector3(ext_mid_l.x, BERM_MID_Y, ext_mid_l.y),
		Vector3(mid_l.x, BERM_MID_Y, mid_l.y),
		c_crest, c_grass, c_grass, c_mid
	)

	# Right inner cheek triangle sealing wall endcap smoothly down to walking ramp
	_append_upward_colored_triangle(
		st,
		Vector3(in_r.x, FLOOR_Y, in_r.y),
		Vector3(ext_r.x, BERM_MID_Y, ext_r.y),
		Vector3(in_r.x, WALL_TOP_Y, in_r.y),
		Vector2(in_r.x, in_r.y) / 3.0,
		Vector2(ext_r.x, ext_r.y) / 3.0,
		Vector2(in_r.x, in_r.y) / 3.0,
		c_earth, c_grass, c_earth
	)
	# Right sloped earthen bank seamlessly sharing edge (in_r@WALL_TOP_Y -> top_r -> mid_r) with EarthBermsMesh
	_append_upward_colored_quad(
		st,
		Vector3(in_r.x, WALL_TOP_Y, in_r.y),
		Vector3(top_r.x, BERM_CREST_Y, top_r.y),
		Vector3(ext_top_r.x, BERM_MID_Y, ext_top_r.y),
		Vector3(ext_r.x, BERM_MID_Y, ext_r.y),
		c_earth, c_crest, c_grass, c_grass
	)
	_append_upward_colored_quad(
		st,
		Vector3(top_r.x, BERM_CREST_Y, top_r.y),
		Vector3(mid_r.x, BERM_MID_Y, mid_r.y),
		Vector3(ext_mid_r.x, BERM_MID_Y, ext_mid_r.y),
		Vector3(ext_top_r.x, BERM_MID_Y, ext_top_r.y),
		c_crest, c_mid, c_grass, c_grass
	)


func _append_entrance_skirt_apron(
	st: SurfaceTool,
	mid_l: Vector2,
	mid_r: Vector2,
	toe_l: Vector2,
	toe_r: Vector2,
	outward_dir: Vector2
) -> void:
	var ext_mid_l: Vector2 = mid_l + outward_dir * (ENTRANCE_RAMP_LENGTH + 1.0)
	var ext_mid_r: Vector2 = mid_r + outward_dir * (ENTRANCE_RAMP_LENGTH + 1.0)
	var ext_toe_l: Vector2 = toe_l + outward_dir * (ENTRANCE_RAMP_LENGTH + 2.4)
	var ext_toe_r: Vector2 = toe_r + outward_dir * (ENTRANCE_RAMP_LENGTH + 2.4)

	var c_mid: Color = Color(0.62, 1.0, 1.0, 1.0)
	var c_toe: Color = Color(1.0, 1.0, 1.0, 1.0)

	# Left flank skirt
	_append_upward_colored_quad(
		st,
		Vector3(mid_l.x, BERM_MID_Y, mid_l.y),
		Vector3(ext_mid_l.x, BERM_MID_Y, ext_mid_l.y),
		Vector3(ext_toe_l.x, BERM_TOE_Y, ext_toe_l.y),
		Vector3(toe_l.x, BERM_TOE_Y, toe_l.y),
		c_mid, c_toe, c_toe, c_toe
	)
	# Right flank skirt
	_append_upward_colored_quad(
		st,
		Vector3(mid_r.x, BERM_MID_Y, mid_r.y),
		Vector3(toe_r.x, BERM_TOE_Y, toe_r.y),
		Vector3(ext_toe_r.x, BERM_TOE_Y, ext_toe_r.y),
		Vector3(ext_mid_r.x, BERM_MID_Y, ext_mid_r.y),
		c_mid, c_toe, c_toe, c_toe
	)
	# Front end skirt beyond ramp lip
	_append_upward_colored_quad(
		st,
		Vector3(ext_mid_l.x, BERM_MID_Y, ext_mid_l.y),
		Vector3(ext_mid_r.x, BERM_MID_Y, ext_mid_r.y),
		Vector3(ext_toe_r.x, BERM_TOE_Y, ext_toe_r.y),
		Vector3(ext_toe_l.x, BERM_TOE_Y, ext_toe_l.y),
		c_mid, c_mid, c_toe, c_toe
	)


func _build_floor_mesh(left_in: PackedVector2Array, right_in: PackedVector2Array) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_upward_ribbon(st, right_in, FLOOR_Y, left_in, FLOOR_Y, 2.2)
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

	# Continuous mitered wooden duckboard walkway scaled to narrow trench channel
	var duck_half: float = TrenchGeometry.CHANNEL_HALF_WIDTH * 0.68
	var duck_left: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, duck_half)
	var duck_right: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, -duck_half)
	_append_duckboard_ribbon(st, duck_left, duck_right)

	# Ground-level wooden cross-braces spanning entrances & traverse throats
	var brace_indices: Array[int] = [0, 2, 6]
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


func _append_duckboard_ribbon(
	st: SurfaceTool,
	duck_left: PackedVector2Array,
	duck_right: PackedVector2Array
) -> void:
	var accum_v: float = 0.0
	for i: int in range(duck_left.size() - 1):
		var l0: Vector2 = duck_left[i]
		var l1: Vector2 = duck_left[i + 1]
		var r0: Vector2 = duck_right[i]
		var r1: Vector2 = duck_right[i + 1]
		var seg_len: float = ((l0 + r0) * 0.5).distance_to((l1 + r1) * 0.5)
		var v0_uv: float = accum_v / 1.4
		var v1_uv: float = (accum_v + seg_len) / 1.4
		accum_v += seg_len

		_append_upward_quad_uv(
			st,
			Vector3(r0.x, DUCKBOARD_Y, r0.y),
			Vector3(r1.x, DUCKBOARD_Y, r1.y),
			Vector3(l1.x, DUCKBOARD_Y, l1.y),
			Vector3(l0.x, DUCKBOARD_Y, l0.y),
			Vector2(0.0, v0_uv),
			Vector2(0.0, v1_uv),
			Vector2(0.85, v1_uv),
			Vector2(0.85, v0_uv)
		)


func _append_firing_step_timber(st: SurfaceTool, bay: Dictionary) -> void:
	var c_pos: Vector2 = bay["local_pos"] as Vector2
	var dir: Vector2 = bay["dir"] as Vector2
	var fire_dir: Vector2 = bay["fire_dir"] as Vector2
	var bay_half_w: float = 0.92
	var step_front_dist: float = TrenchGeometry.CHANNEL_HALF_WIDTH - 0.03
	var step_back_dist: float = 0.02

	var front_center: Vector2 = c_pos + fire_dir * step_front_dist
	var back_center: Vector2 = c_pos + fire_dir * step_back_dist
	var fl: Vector2 = front_center - dir * bay_half_w
	var fr: Vector2 = front_center + dir * bay_half_w
	var bl: Vector2 = back_center - dir * bay_half_w
	var br: Vector2 = back_center + dir * bay_half_w

	# Top walking planks of the fire-step (FIRING_STEP_Y = -0.67m)
	_append_upward_quad_uv(
		st,
		Vector3(bl.x, FIRING_STEP_Y, bl.y),
		Vector3(br.x, FIRING_STEP_Y, br.y),
		Vector3(fr.x, FIRING_STEP_Y, fr.y),
		Vector3(fl.x, FIRING_STEP_Y, fl.y),
		Vector2(0.0, 0.0),
		Vector2(1.6, 0.0),
		Vector2(1.6, 0.8),
		Vector2(0.0, 0.8)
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

	# Weapon rest elbow-shelf plank mounted flush on top of the front log wall embrasure
	var rest_center: Vector2 = c_pos + fire_dir * (TrenchGeometry.CHANNEL_HALF_WIDTH + TrenchGeometry.WALL_THICKNESS * 0.52)
	_append_oriented_box(
		st,
		Vector3(rest_center.x, WALL_TOP_Y + 0.06, rest_center.y),
		dir,
		fire_dir,
		Vector3(1.18, 0.12, 0.42)
	)


func _build_firing_bay_sandbags_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var parapet_offset: float = TrenchGeometry.CHANNEL_HALF_WIDTH + TrenchGeometry.WALL_THICKNESS + 0.30
	for bay: Dictionary in TrenchGeometry.get_firing_bays():
		var c_pos: Vector2 = bay["local_pos"] as Vector2
		var dir: Vector2 = bay["dir"] as Vector2
		var fire_dir: Vector2 = bay["fire_dir"] as Vector2
		var base_front: Vector2 = c_pos + fire_dir * parapet_offset

		for side: float in [-1.0, 1.0]:
			for k: int in range(2):
				var lateral: float = side * (0.78 + float(k) * 0.44)
				var forward_jitter: float = float(k) * -0.04
				var p: Vector2 = base_front + dir * lateral + fire_dir * forward_jitter
				_append_oriented_box(
					st,
					Vector3(p.x, WALL_TOP_Y + 0.13, p.y),
					dir,
					fire_dir,
					Vector3(0.46, 0.24, 0.36)
				)
			var top_p: Vector2 = base_front + dir * (side * 0.96) + fire_dir * 0.02
			_append_oriented_box(
				st,
				Vector3(top_p.x, WALL_TOP_Y + 0.32, top_p.y),
				dir,
				fire_dir,
				Vector3(0.56, 0.20, 0.32)
			)

	st.generate_normals()
	return st.commit()


func _build_firing_bay_markers_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var marker_y: float = DUCKBOARD_Y + 0.03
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

		_append_upward_quad_uv(
			st,
			Vector3(left_wing.x, marker_y, left_wing.y),
			Vector3(tip.x, marker_y, tip.y),
			Vector3(inner_tip.x, marker_y, inner_tip.y),
			Vector3(left_in.x, marker_y, left_in.y),
			Vector2.ZERO, Vector2.ONE, Vector2.ONE, Vector2.ZERO
		)
		_append_upward_quad_uv(
			st,
			Vector3(tip.x, marker_y, tip.y),
			Vector3(right_wing.x, marker_y, right_wing.y),
			Vector3(right_in.x, marker_y, right_in.y),
			Vector3(inner_tip.x, marker_y, inner_tip.y),
			Vector2.ZERO, Vector2.ONE, Vector2.ONE, Vector2.ZERO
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

	_append_upward_quad_uv(st, p010, p110, p111, p011, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
	_append_quad_uv(st, p001, p101, p111, p011, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), false)
	_append_quad_uv(st, p100, p000, p010, p110, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), false)
	_append_quad_uv(st, p000, p001, p011, p010, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), false)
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


func _append_upward_ribbon(
	st: SurfaceTool,
	poly_a: PackedVector2Array,
	y_a: float,
	poly_b: PackedVector2Array,
	y_b: float,
	uv_tile_meters: float
) -> void:
	for i: int in range(poly_a.size() - 1):
		var a0: Vector2 = poly_a[i]
		var a1: Vector2 = poly_a[i + 1]
		var b0: Vector2 = poly_b[i]
		var b1: Vector2 = poly_b[i + 1]

		_append_upward_quad_uv(
			st,
			Vector3(a0.x, y_a, a0.y),
			Vector3(a1.x, y_a, a1.y),
			Vector3(b1.x, y_b, b1.y),
			Vector3(b0.x, y_b, b0.y),
			a0 / uv_tile_meters,
			a1 / uv_tile_meters,
			b1 / uv_tile_meters,
			b0 / uv_tile_meters
		)


func _append_upward_colored_ribbon(
	st: SurfaceTool,
	poly_a: PackedVector2Array,
	y_a: float,
	blend_a: float,
	poly_b: PackedVector2Array,
	y_b: float,
	blend_b: float,
	uv_tile_meters: float
) -> void:
	var col_a: Color = Color(blend_a, 1.0, 1.0, 1.0)
	var col_b: Color = Color(blend_b, 1.0, 1.0, 1.0)
	for i: int in range(poly_a.size() - 1):
		var a0: Vector2 = poly_a[i]
		var a1: Vector2 = poly_a[i + 1]
		var b0: Vector2 = poly_b[i]
		var b1: Vector2 = poly_b[i + 1]

		_append_upward_colored_quad(
			st,
			Vector3(a0.x, y_a, a0.y),
			Vector3(a1.x, y_a, a1.y),
			Vector3(b1.x, y_b, b1.y),
			Vector3(b0.x, y_b, b0.y),
			col_a,
			col_a,
			col_b,
			col_b,
			uv_tile_meters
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


func _append_posts_along_polyline(
	st: SurfaceTool,
	wall_poly: PackedVector2Array,
	center_poly: PackedVector2Array
) -> void:
	for i: int in range(wall_poly.size()):
		var inward: Vector2 = (center_poly[i] - wall_poly[i]).normalized()
		var corner_pt: Vector2 = wall_poly[i] + inward * (POST_RADIUS * 0.65)
		if not _is_point_in_any_doorway(corner_pt):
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
					if not _is_point_in_any_doorway(pt):
						_append_vertical_post(st, pt)


func _is_point_in_any_doorway(pt: Vector2) -> bool:
	var j_pos: Vector2 = TrenchGeometry.get_rear_comm_junction()["pos"] as Vector2
	if pt.distance_to(j_pos) <= 1.25:
		return true
	for bay: Dictionary in TrenchGeometry.get_firing_bays():
		var anchor: Vector2 = bay["anchor"] as Vector2
		if pt.distance_to(anchor) <= float(bay["half_width"]) + 0.55:
			return true
	return false


func _append_vertical_post(st: SurfaceTool, pos_xz: Vector2) -> void:
	_append_cylinder_between(
		st,
		Vector3(pos_xz.x, FLOOR_Y, pos_xz.y),
		Vector3(pos_xz.x, POST_TOP_Y, pos_xz.y),
		POST_RADIUS,
		6
	)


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


func _append_upward_quad_uv(
	st: SurfaceTool,
	v0: Vector3,
	v1: Vector3,
	v2: Vector3,
	v3: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	uv3: Vector2
) -> void:
	_append_upward_triangle_uv(st, v0, v1, v2, uv0, uv1, uv2)
	_append_upward_triangle_uv(st, v0, v2, v3, uv0, uv2, uv3)


func _append_upward_triangle_uv(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	uv_a: Vector2,
	uv_b: Vector2,
	uv_c: Vector2
) -> void:
	# Godot 4 clockwise front-face: normal = (c - a).cross(b - a); ensure normal.y >= 0
	var normal: Vector3 = (c - a).cross(b - a)
	if normal.y < 0.0:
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


func _append_upward_colored_quad(
	st: SurfaceTool,
	v0: Vector3,
	v1: Vector3,
	v2: Vector3,
	v3: Vector3,
	c0: Color,
	c1: Color,
	c2: Color,
	c3: Color,
	uv_tile_meters: float = 3.0
) -> void:
	var uv0: Vector2 = Vector2(v0.x, v0.z) / uv_tile_meters
	var uv1: Vector2 = Vector2(v1.x, v1.z) / uv_tile_meters
	var uv2: Vector2 = Vector2(v2.x, v2.z) / uv_tile_meters
	var uv3: Vector2 = Vector2(v3.x, v3.z) / uv_tile_meters
	_append_upward_colored_triangle(st, v0, v1, v2, uv0, uv1, uv2, c0, c1, c2)
	_append_upward_colored_triangle(st, v0, v2, v3, uv0, uv2, uv3, c0, c2, c3)


func _append_upward_colored_triangle(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	uv_a: Vector2,
	uv_b: Vector2,
	uv_c: Vector2,
	col_a: Color,
	col_b: Color,
	col_c: Color
) -> void:
	var normal: Vector3 = (c - a).cross(b - a)
	if normal.y < 0.0:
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
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _create_plank_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_PLANKS
	mat.albedo_color = Color(0.88, 0.85, 0.79, 1.0)
	mat.roughness = 0.92
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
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
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _create_sandbag_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_EARTH
	mat.albedo_color = Color(0.76, 0.70, 0.56, 1.0)
	mat.roughness = 0.98
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _create_marker_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.92, 0.84, 0.52, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


# =============================================================================
# Rear Communication Trench, Covered Slit, Niches, and Vehicle Emplacements
# =============================================================================

func _get_front_alcove_gaps(extra_half_width: float) -> Array[Dictionary]:
	var gaps: Array[Dictionary] = []
	for bay: Dictionary in TrenchGeometry.get_firing_bays():
		gaps.append({
			"seg": int(bay["seg"]),
			"pos": bay["anchor"] as Vector2,
			"half_width": float(bay["half_width"]) + extra_half_width,
		})
	return gaps


func _split_polyline_for_multiple_gaps(
	poly: PackedVector2Array,
	gaps: Array[Dictionary]
) -> Array[PackedVector2Array]:
	# Group gaps by segment index, then emit clean non-overlapping polyline strips
	var by_seg: Dictionary = {}
	for g: Dictionary in gaps:
		var s: int = int(g["seg"])
		if not by_seg.has(s):
			by_seg[s] = []
		(by_seg[s] as Array).append(g)

	var out: Array[PackedVector2Array] = []
	var cur: PackedVector2Array = PackedVector2Array()
	cur.append(poly[0])

	for seg_idx: int in range(poly.size() - 1):
		var a: Vector2 = poly[seg_idx]
		var b: Vector2 = poly[seg_idx + 1]
		if not by_seg.has(seg_idx):
			cur.append(b)
			continue

		var seg_vec: Vector2 = b - a
		var seg_len: float = seg_vec.length()
		if seg_len < 0.01:
			cur.append(b)
			continue
		var seg_dir: Vector2 = seg_vec / seg_len

		var intervals: Array[Vector2] = []
		for g: Dictionary in (by_seg[seg_idx] as Array):
			var gc: Vector2 = g["pos"] as Vector2
			var ghw: float = float(g["half_width"])
			var proj: float = clampf((gc - a).dot(seg_dir), 0.0, seg_len)
			intervals.append(Vector2(clampf(proj - ghw, 0.0, seg_len), clampf(proj + ghw, 0.0, seg_len)))
		intervals.sort_custom(func(x: Vector2, y: Vector2) -> bool: return x.x < y.x)

		for iv: Vector2 in intervals:
			if iv.x > 0.05:
				cur.append(a + seg_dir * iv.x)
			if cur.size() >= 2:
				out.append(cur)
			cur = PackedVector2Array()
			if iv.y < seg_len - 0.05:
				cur.append(a + seg_dir * iv.y)
		if cur.size() > 0:
			cur.append(b)
		else:
			cur.append(b)

	if cur.size() >= 2:
		out.append(cur)
	return out


func _build_firing_alcoves() -> void:
	var st_logs: SurfaceTool = SurfaceTool.new()
	st_logs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_floor: SurfaceTool = SurfaceTool.new()
	st_floor.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_planks: SurfaceTool = SurfaceTool.new()
	st_planks.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_berm: SurfaceTool = SurfaceTool.new()
	st_berm.begin(Mesh.PRIMITIVE_TRIANGLES)

	var wt: float = TrenchGeometry.WALL_THICKNESS
	var wall_h: float = WALL_TOP_Y - FLOOR_Y
	var wall_cy: float = (WALL_TOP_Y + FLOOR_Y) * 0.5
	var c_earth: Color = Color(0.06, 1.0, 1.0, 1.0)
	var c_crest: Color = Color(0.18, 1.0, 1.0, 1.0)
	var c_grass: Color = Color(0.92, 1.0, 1.0, 1.0)

	for bay: Dictionary in TrenchGeometry.get_firing_bays():
		var anchor: Vector2 = bay["anchor"] as Vector2
		var dir: Vector2 = (bay["dir"] as Vector2).normalized()
		var fwd: Vector2 = (bay["fire_dir"] as Vector2).normalized()
		var hw: float = float(bay["half_width"])
		var depth: float = float(bay["depth"])
		var start_d: float = TrenchGeometry.CHANNEL_HALF_WIDTH
		var end_d: float = start_d + depth

		# Local basis: +X = dir, +Y = UP, -Z = fwd
		var right_3d: Vector3 = Vector3(dir.x, 0.0, dir.y)
		var fwd_3d: Vector3 = Vector3(fwd.x, 0.0, fwd.y)
		var basis_3d: Basis = Basis(right_3d, Vector3.UP, -fwd_3d)
		if basis_3d.determinant() < 0.0:
			basis_3d = Basis(-right_3d, Vector3.UP, -fwd_3d)
		var xf: Transform3D = Transform3D(basis_3d, Vector3(anchor.x, 0.0, anchor.y))

		# 1. Sunken alcove floor & wooden duckboard connecting straight from main trench
		var fl_a: Vector3 = xf * Vector3(-hw, FLOOR_Y, -start_d + 0.15)
		var fl_b: Vector3 = xf * Vector3(hw, FLOOR_Y, -start_d + 0.15)
		var fl_c: Vector3 = xf * Vector3(hw, FLOOR_Y, -end_d)
		var fl_d: Vector3 = xf * Vector3(-hw, FLOOR_Y, -end_d)
		_append_upward_colored_quad(st_floor, fl_a, fl_b, fl_c, fl_d, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE)

		var dw: float = hw * 0.68
		var dk_a: Vector3 = xf * Vector3(-dw, DUCKBOARD_Y, -start_d + 0.45)
		var dk_b: Vector3 = xf * Vector3(dw, DUCKBOARD_Y, -start_d + 0.45)
		var dk_c: Vector3 = xf * Vector3(dw, DUCKBOARD_Y, -end_d + 0.52)
		var dk_d: Vector3 = xf * Vector3(-dw, DUCKBOARD_Y, -end_d + 0.52)
		_append_upward_colored_quad(st_planks, dk_a, dk_b, dk_c, dk_d, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE)

		# 2. Timber-lined U-shaped alcove walls (left, right, front) + corner stakes
		var side_cz: float = -(start_d + depth * 0.5)
		_append_transform_box(st_logs, xf * Transform3D(Basis.IDENTITY, Vector3(-hw - wt * 0.5, wall_cy, side_cz)), Vector3(wt, wall_h, depth + wt))
		_append_transform_box(st_logs, xf * Transform3D(Basis.IDENTITY, Vector3(hw + wt * 0.5, wall_cy, side_cz)), Vector3(wt, wall_h, depth + wt))
		_append_transform_box(st_logs, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, wall_cy, -end_d - wt * 0.5)), Vector3(hw * 2.0 + wt * 2.0, wall_h, wt))

		# 3. Two compact wooden steps hugging the front wall so a soldier can fire OR climb out!
		var step_w: float = hw * 1.45
		# Lower step (fire-step / 1st climb step: top at -0.78m, depth 0.44m)
		var s1_h: float = 0.37
		var s1_d: float = 0.44
		_append_transform_box(
			st_planks,
			xf * Transform3D(Basis.IDENTITY, Vector3(0.0, FLOOR_Y + s1_h * 0.5, -end_d + s1_d * 0.5)),
			Vector3(step_w, s1_h, s1_d)
		)
		# Upper climb-out step (compact wooden tread: top at -0.36m, depth 0.24m tucked right at front wall)
		var s2_h: float = 0.42
		var s2_d: float = 0.24
		_append_transform_box(
			st_planks,
			xf * Transform3D(Basis.IDENTITY, Vector3(0.0, FLOOR_Y + s1_h + s2_h * 0.5, -end_d + s2_d * 0.5)),
			Vector3(step_w * 0.85, s2_h, s2_d)
		)

		# 4. Earthen parapet berm wrapping cleanly around the front & sides of the alcove
		var in_x: float = hw + wt * 0.75
		var cr_x: float = in_x + 0.46
		var out_x: float = cr_x + 1.25
		var z_back: float = -(start_d + wt * 0.8)
		var in_zf: float = -end_d - wt * 0.75
		var cr_zf: float = in_zf - 0.50
		var out_zf: float = cr_zf - 1.35

		var ring_in: Array[Vector3] = [
			xf * Vector3(-in_x, WALL_TOP_Y, z_back),
			xf * Vector3(-in_x, WALL_TOP_Y, in_zf),
			xf * Vector3(in_x, WALL_TOP_Y, in_zf),
			xf * Vector3(in_x, WALL_TOP_Y, z_back),
		]
		var ring_crest: Array[Vector3] = [
			xf * Vector3(-cr_x, BERM_CREST_Y, z_back),
			xf * Vector3(-cr_x, BERM_CREST_Y + 0.04, cr_zf),
			xf * Vector3(cr_x, BERM_CREST_Y + 0.04, cr_zf),
			xf * Vector3(cr_x, BERM_CREST_Y, z_back),
		]
		var ring_out: Array[Vector3] = [
			xf * Vector3(-out_x, BERM_TOE_Y, z_back),
			xf * Vector3(-out_x, BERM_TOE_Y, out_zf),
			xf * Vector3(out_x, BERM_TOE_Y, out_zf),
			xf * Vector3(out_x, BERM_TOE_Y, z_back),
		]
		for seg_i: int in range(3):
			_append_upward_colored_quad(
				st_berm,
				ring_in[seg_i], ring_in[seg_i + 1], ring_crest[seg_i + 1], ring_crest[seg_i],
				c_earth, c_earth, c_crest, c_crest
			)
			_append_upward_colored_quad(
				st_berm,
				ring_crest[seg_i], ring_crest[seg_i + 1], ring_out[seg_i + 1], ring_out[seg_i],
				c_crest, c_crest, c_grass, c_grass
			)

	st_logs.generate_normals()
	st_floor.generate_normals()
	st_planks.generate_normals()
	st_berm.generate_normals()
	_add_mesh_node("FiringAlcovesLogsMesh", st_logs.commit(), _create_log_material())
	_add_mesh_node("FiringAlcovesFloorMesh", st_floor.commit(), _create_floor_material())
	_add_mesh_node("FiringAlcovesStepsMesh", st_planks.commit(), _create_plank_material())
	_add_mesh_node("FiringAlcovesBermsMesh", st_berm.commit(), _create_earth_blend_material())


func _split_polyline_for_gap(
	poly: PackedVector2Array,
	seg_idx: int,
	gap_center: Vector2,
	gap_half_width: float
) -> Array[PackedVector2Array]:
	if seg_idx < 0 or seg_idx >= poly.size() - 1:
		return [poly]
	var a: Vector2 = poly[seg_idx]
	var b: Vector2 = poly[seg_idx + 1]
	var seg_vec: Vector2 = b - a
	var seg_len: float = seg_vec.length()
	if seg_len < 0.01:
		return [poly]
	var seg_dir: Vector2 = seg_vec / seg_len
	var proj_t: float = clampf((gap_center - a).dot(seg_dir), 0.0, seg_len)
	var t0: float = clampf(proj_t - gap_half_width, 0.0, seg_len)
	var t1: float = clampf(proj_t + gap_half_width, 0.0, seg_len)

	var part_a: PackedVector2Array = PackedVector2Array()
	for i: int in range(seg_idx + 1):
		part_a.append(poly[i])
	if t0 > 0.05:
		part_a.append(a + seg_dir * t0)

	var part_b: PackedVector2Array = PackedVector2Array()
	if t1 < seg_len - 0.05:
		part_b.append(a + seg_dir * t1)
	for i: int in range(seg_idx + 1, poly.size()):
		part_b.append(poly[i])

	var out: Array[PackedVector2Array] = []
	if part_a.size() >= 2:
		out.append(part_a)
	if part_b.size() >= 2:
		out.append(part_b)
	return out


func _build_branch_channel(
	prefix: String,
	center: PackedVector2Array,
	w_inner: float,
	ramp_start: bool,
	ramp_end: bool,
	parent_half_width: float = 0.68
) -> void:
	if center.size() < 2:
		return

	var w_wall_out: float = w_inner + TrenchGeometry.WALL_THICKNESS
	var w_berm_in: float = w_wall_out - 0.04
	var w_berm_top: float = w_wall_out + TrenchGeometry.BERM_TOP_WIDTH * 0.85
	var w_berm_mid: float = w_berm_top + TrenchGeometry.BERM_MID_WIDTH * 0.85
	var w_berm_toe: float = w_berm_mid + TrenchGeometry.BERM_SLOPE_WIDTH * 0.85

	var left_in: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, w_inner)
	var right_in: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, -w_inner)
	var left_out: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, w_wall_out)
	var right_out: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, -w_wall_out)
	var left_berm_in: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, w_berm_in)
	var right_berm_in: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, -w_berm_in)
	var left_berm_top: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, w_berm_top, 0.52)
	var right_berm_top: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, -w_berm_top, 0.52)
	var left_berm_mid: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, w_berm_mid, OUTER_BERM_MITER_DENOM)
	var right_berm_mid: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, -w_berm_mid, OUTER_BERM_MITER_DENOM)
	var left_berm_toe: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, w_berm_toe, OUTER_BERM_MITER_DENOM)
	var right_berm_toe: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, -w_berm_toe, OUTER_BERM_MITER_DENOM)

	# Trim start cleanly to parent trench outer wall edge so walls & berms meet flush without overlapping!
	var start_dir: Vector2 = (center[1] - center[0]).normalized()
	if not ramp_start and center[0].distance_to(center[1]) > 1.8:
		var wall_trim: float = parent_half_width + 0.12
		var berm_trim: float = parent_half_width + TrenchGeometry.WALL_THICKNESS + 0.35
		left_in[0] += start_dir * wall_trim
		right_in[0] += start_dir * wall_trim
		left_out[0] += start_dir * wall_trim
		right_out[0] += start_dir * wall_trim
		left_berm_in[0] += start_dir * berm_trim
		right_berm_in[0] += start_dir * berm_trim
		left_berm_top[0] += start_dir * (berm_trim + 0.25)
		right_berm_top[0] += start_dir * (berm_trim + 0.25)
		left_berm_mid[0] += start_dir * (berm_trim + 0.55)
		right_berm_mid[0] += start_dir * (berm_trim + 0.55)
		left_berm_toe[0] += start_dir * (berm_trim + 0.75)
		right_berm_toe[0] += start_dir * (berm_trim + 0.75)

	# Walls (open side spur doorway on RearComm east wall at (-8.2, 22.0))
	var st_walls: SurfaceTool = SurfaceTool.new()
	st_walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	if prefix == "RearComm":
		var sp_pt: Vector2 = TrenchGeometry.get_side_spur_points()[0]
		var li_p: Array[PackedVector2Array] = _split_polyline_for_gap(left_in, 1, sp_pt, 0.55)
		var lo_p: Array[PackedVector2Array] = _split_polyline_for_gap(left_out, 1, sp_pt, 0.55)
		for idx_p: int in range(li_p.size()):
			_append_vertical_strip(st_walls, li_p[idx_p], FLOOR_Y, WALL_TOP_Y, true, 1.8)
			_append_vertical_strip(st_walls, lo_p[idx_p], FLOOR_Y * 0.45, WALL_TOP_Y, false, 1.8)
			_append_upward_ribbon(st_walls, li_p[idx_p], WALL_TOP_Y, lo_p[idx_p], WALL_TOP_Y, 1.8)
	else:
		_append_vertical_strip(st_walls, left_in, FLOOR_Y, WALL_TOP_Y, true, 1.8)
		_append_vertical_strip(st_walls, left_out, FLOOR_Y * 0.45, WALL_TOP_Y, false, 1.8)
		_append_upward_ribbon(st_walls, left_in, WALL_TOP_Y, left_out, WALL_TOP_Y, 1.8)

	_append_vertical_strip(st_walls, right_in, FLOOR_Y, WALL_TOP_Y, false, 1.8)
	_append_vertical_strip(st_walls, right_out, FLOOR_Y * 0.45, WALL_TOP_Y, true, 1.8)
	_append_upward_ribbon(st_walls, right_out, WALL_TOP_Y, right_in, WALL_TOP_Y, 1.8)
	var last: int = left_in.size() - 1
	if not ramp_end:
		_append_wall_endcap(st_walls, left_in[last], right_in[last], FLOOR_Y, WALL_TOP_Y, false)
	st_walls.generate_normals()
	_add_mesh_node(prefix + "LogWallsMesh", st_walls.commit(), _create_log_material())

	# Berms
	var st_berm: SurfaceTool = SurfaceTool.new()
	st_berm.begin(Mesh.PRIMITIVE_TRIANGLES)
	if prefix == "RearComm":
		var sp_pt_b: Vector2 = TrenchGeometry.get_side_spur_points()[0]
		var lbi_p: Array[PackedVector2Array] = _split_polyline_for_gap(left_berm_in, 1, sp_pt_b, 0.65)
		var lbt_p: Array[PackedVector2Array] = _split_polyline_for_gap(left_berm_top, 1, sp_pt_b, 0.85)
		var lbm_p: Array[PackedVector2Array] = _split_polyline_for_gap(left_berm_mid, 1, sp_pt_b, 1.05)
		for idx_p: int in range(lbi_p.size()):
			_append_upward_colored_ribbon(st_berm, lbi_p[idx_p], WALL_TOP_Y, 0.0, lbt_p[idx_p], BERM_CREST_Y, 0.14, 3.0)
			_append_upward_colored_ribbon(st_berm, lbt_p[idx_p], BERM_CREST_Y, 0.14, lbm_p[idx_p], BERM_MID_Y, 0.62, 3.0)
	else:
		_append_upward_colored_ribbon(st_berm, left_berm_in, WALL_TOP_Y, 0.0, left_berm_top, BERM_CREST_Y, 0.14, 3.0)
		_append_upward_colored_ribbon(st_berm, left_berm_top, BERM_CREST_Y, 0.14, left_berm_mid, BERM_MID_Y, 0.62, 3.0)
	_append_upward_colored_ribbon(st_berm, right_berm_in, WALL_TOP_Y, 0.0, right_berm_top, BERM_CREST_Y, 0.14, 3.0)
	_append_upward_colored_ribbon(st_berm, right_berm_top, BERM_CREST_Y, 0.14, right_berm_mid, BERM_MID_Y, 0.62, 3.0)
	if ramp_end:
		var end_out_dir: Vector2 = (left_berm_in[last] - left_berm_in[last - 1]).normalized()
		_append_clean_entrance_ramp(
			st_berm,
			left_berm_in[last], right_berm_in[last],
			left_berm_top[last], right_berm_top[last],
			left_berm_mid[last], right_berm_mid[last],
			end_out_dir
		)
	st_berm.generate_normals()
	_add_mesh_node(prefix + "EarthBermsMesh", st_berm.commit(), _create_earth_blend_material())

	# Berm skirt
	var st_skirt: SurfaceTool = SurfaceTool.new()
	st_skirt.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_upward_colored_ribbon(st_skirt, left_berm_mid, BERM_MID_Y, 0.60, left_berm_toe, BERM_TOE_Y, 1.0, 3.0)
	_append_upward_colored_ribbon(st_skirt, right_berm_mid, BERM_MID_Y, 0.60, right_berm_toe, BERM_TOE_Y, 1.0, 3.0)
	if ramp_end:
		var end_out_dir_s: Vector2 = (left_berm_mid[last] - left_berm_mid[last - 1]).normalized()
		_append_entrance_skirt_apron(st_skirt, left_berm_mid[last], right_berm_mid[last], left_berm_toe[last], right_berm_toe[last], end_out_dir_s)
	st_skirt.generate_normals()
	_add_mesh_node(prefix + "BermSkirtMesh", st_skirt.commit(), _create_earth_skirt_material())

	# Floor & duckboards
	_add_mesh_node(prefix + "FloorMesh", _build_floor_mesh(left_in, right_in), _create_floor_material())
	var st_duck: SurfaceTool = SurfaceTool.new()
	st_duck.begin(Mesh.PRIMITIVE_TRIANGLES)
	var duck_half: float = minf(w_inner * 0.62, 0.60)
	var duck_l: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, duck_half)
	var duck_r: PackedVector2Array = TrenchGeometry.get_offset_polyline(center, -duck_half)
	_append_upward_ribbon(st_duck, duck_l, DUCKBOARD_Y, duck_r, DUCKBOARD_Y, 1.8)
	st_duck.generate_normals()
	_add_mesh_node(prefix + "DuckboardsMesh", st_duck.commit(), _create_plank_material())


func _build_covered_slit() -> void:
	var spec: Dictionary = TrenchGeometry.get_covered_slit_spec()
	var center: Vector2 = spec["center"] as Vector2
	var dir: Vector2 = (spec["dir"] as Vector2).normalized()
	var fwd: Vector2 = (spec["fwd_dir"] as Vector2).normalized()
	var length: float = float(spec["length"])
	var width: float = float(spec["width"])
	var yaw: float = atan2(-dir.y, dir.x)

	# Heavy log roof beams & support frame
	var st_logs: SurfaceTool = SurfaceTool.new()
	st_logs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var beam_count: int = 8
	for i: int in range(beam_count):
		var t: float = -0.5 + (float(i) + 0.5) / float(beam_count)
		var b_pos: Vector2 = center + dir * (t * length)
		var b_xform: Transform3D = Transform3D(Basis(Vector3.UP, yaw), Vector3(b_pos.x, 0.34, b_pos.y))
		_append_transform_box(st_logs, b_xform, Vector3(length / float(beam_count) * 0.92, 0.24, width + 0.8))

	# Side timber retaining walls around the covered slit
	for side_sign: float in [-1.0, 1.0]:
		var wall_p: Vector2 = center + dir * (side_sign * (length * 0.5 + 0.14))
		var w_xform: Transform3D = Transform3D(Basis(Vector3.UP, yaw), Vector3(wall_p.x, -0.35, wall_p.y))
		_append_transform_box(st_logs, w_xform, Vector3(0.28, 1.35, width + 0.5))
	st_logs.generate_normals()
	_add_mesh_node("CoveredSlitLogsMesh", st_logs.commit(), _create_log_material())

	# Earth camouflage mound over the log roof (strictly clear of the main trench channel!)
	var st_mound: SurfaceTool = SurfaceTool.new()
	st_mound.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_l: float = length * 0.5 + 0.20
	var half_w: float = width * 0.5 + 0.20
	var outer_l: float = half_l + 0.85
	var outer_w: float = half_w + 0.85
	var top_y: float = 0.52
	var toe_y: float = 0.04

	var p_top: Array[Vector2] = [
		center - dir * half_l - fwd * half_w,
		center + dir * half_l - fwd * half_w,
		center + dir * half_l + fwd * half_w,
		center - dir * half_l + fwd * half_w,
	]
	var p_out: Array[Vector2] = [
		center - dir * outer_l - fwd * outer_w,
		center + dir * outer_l - fwd * outer_w,
		center + dir * outer_l + fwd * outer_w,
		center - dir * outer_l + fwd * outer_w,
	]
	var c_earth: Color = Color(0.15, 1.0, 1.0, 1.0)
	var c_grass: Color = Color(0.88, 1.0, 1.0, 1.0)

	_append_upward_colored_quad(
		st_mound,
		Vector3(p_top[0].x, top_y, p_top[0].y),
		Vector3(p_top[1].x, top_y, p_top[1].y),
		Vector3(p_top[2].x, top_y, p_top[2].y),
		Vector3(p_top[3].x, top_y, p_top[3].y),
		c_earth, c_earth, c_earth, c_earth
	)
	for i: int in range(4):
		var ni: int = (i + 1) % 4
		_append_upward_colored_quad(
			st_mound,
			Vector3(p_top[i].x, top_y, p_top[i].y),
			Vector3(p_top[ni].x, top_y, p_top[ni].y),
			Vector3(p_out[ni].x, toe_y, p_out[ni].y),
			Vector3(p_out[i].x, toe_y, p_out[i].y),
			c_earth, c_earth, c_grass, c_grass
		)
	st_mound.generate_normals()
	_add_mesh_node("CoveredSlitMoundMesh", st_mound.commit(), _create_earth_blend_material())


func _build_niches() -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for niche: Dictionary in TrenchGeometry.get_niches_specs():
		var pos: Vector2 = niche["pos"] as Vector2
		var out_dir: Vector2 = (niche["out_dir"] as Vector2).normalized()
		var w: float = float(niche["width"])
		var d: float = float(niche["depth"])
		var center: Vector2 = pos + out_dir * (TrenchGeometry.COMM_HALF_WIDTH + d * 0.5)
		var yaw: float = atan2(-out_dir.x, -out_dir.y)
		var xform: Transform3D = Transform3D(Basis(Vector3.UP, yaw), Vector3(center.x, 0.22, center.y))
		# Timber overhead cover slab & side posts marking ammo/wounded/equipment niches
		_append_transform_box(st, xform, Vector3(w, 0.18, d))
		for sx: float in [-w * 0.45, w * 0.45]:
			var post_xf: Transform3D = Transform3D(Basis(Vector3.UP, yaw), Vector3(center.x, -0.45, center.y)) * Transform3D(Basis.IDENTITY, Vector3(sx, 0.0, 0.0))
			_append_transform_box(st, post_xf, Vector3(0.18, 1.30, 0.18))
	st.generate_normals()
	_add_mesh_node("TrenchNichesMesh", st.commit(), _create_log_material())


func _build_vehicle_trenches() -> void:
	var st_logs: SurfaceTool = SurfaceTool.new()
	st_logs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_floor: SurfaceTool = SurfaceTool.new()
	st_floor.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_planks: SurfaceTool = SurfaceTool.new()
	st_planks.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_berm: SurfaceTool = SurfaceTool.new()
	st_berm.begin(Mesh.PRIMITIVE_TRIANGLES)

	for vt: Dictionary in TrenchGeometry.get_vehicle_trenches():
		var origin: Vector2 = vt["local_pos"] as Vector2
		var yaw: float = float(vt["yaw_rad"])
		var hw: float = float(vt["half_width"])
		var hl: float = float(vt["half_length"])
		var ramp_len: float = float(vt["ramp_length"])
		var fy: float = float(vt["floor_y"])
		var wall_top: float = 0.22
		var berm_crest_y: float = 0.62
		var berm_toe_y: float = 0.04
		var c_earth: Color = Color(0.08, 1.0, 1.0, 1.0)
		var c_crest: Color = Color(0.22, 1.0, 1.0, 1.0)
		var c_grass: Color = Color(0.92, 1.0, 1.0, 1.0)

		var xf: Transform3D = Transform3D(Basis(Vector3.UP, -yaw), Vector3(origin.x, 0.0, origin.y))

		# 1. Pit floor (-hw..+hw, -hl..+hl at fy) + rear drive-in ramp (+hl..+hl+ramp_len rising fy -> 0.02)
		var p_fl: Vector3 = xf * Vector3(-hw, fy, -hl)
		var p_fr: Vector3 = xf * Vector3(hw, fy, -hl)
		var p_bl: Vector3 = xf * Vector3(-hw, fy, hl)
		var p_br: Vector3 = xf * Vector3(hw, fy, hl)
		var p_rl: Vector3 = xf * Vector3(-hw, 0.03, hl + ramp_len)
		var p_rr: Vector3 = xf * Vector3(hw, 0.03, hl + ramp_len)

		_append_upward_colored_quad(st_floor, p_fl, p_fr, p_br, p_bl, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE)
		_append_upward_colored_quad(st_floor, p_bl, p_br, p_rr, p_rl, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE)

		# Heavy timber wheel/track plank runners on pit floor & ramp
		for track_x: float in [-1.05, 1.05]:
			var tw: float = 0.44
			var t_fl: Vector3 = xf * Vector3(track_x - tw, fy + 0.035, -hl + 0.35)
			var t_fr: Vector3 = xf * Vector3(track_x + tw, fy + 0.035, -hl + 0.35)
			var t_bl: Vector3 = xf * Vector3(track_x - tw, fy + 0.035, hl)
			var t_br: Vector3 = xf * Vector3(track_x + tw, fy + 0.035, hl)
			var t_rl: Vector3 = xf * Vector3(track_x - tw, 0.06, hl + ramp_len - 0.3)
			var t_rr: Vector3 = xf * Vector3(track_x + tw, 0.06, hl + ramp_len - 0.3)
			_append_upward_colored_quad(st_planks, t_fl, t_fr, t_br, t_bl, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE)
			_append_upward_colored_quad(st_planks, t_bl, t_br, t_rr, t_rl, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE)

		# 2. Timber-revetted walls on front (-Z), left (-X), right (+X) + tapered ramp side walls
		var wall_h: float = wall_top - fy
		var wall_cy: float = (wall_top + fy) * 0.5
		var wt: float = 0.24
		# Front wall
		_append_transform_box(st_logs, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, wall_cy, -hl - wt * 0.5)), Vector3(hw * 2.0 + wt * 2.0, wall_h, wt))
		# Left & right pit walls
		_append_transform_box(st_logs, xf * Transform3D(Basis.IDENTITY, Vector3(-hw - wt * 0.5, wall_cy, 0.0)), Vector3(wt, wall_h, hl * 2.0))
		_append_transform_box(st_logs, xf * Transform3D(Basis.IDENTITY, Vector3(hw + wt * 0.5, wall_cy, 0.0)), Vector3(wt, wall_h, hl * 2.0))

		# Tapered earthen ramp cheek triangles sealing the ramp sides
		_append_upward_colored_triangle(
			st_berm,
			xf * Vector3(-hw, fy, hl),
			xf * Vector3(-hw, wall_top, hl),
			xf * Vector3(-hw, 0.03, hl + ramp_len),
			Vector2(0.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 0.0),
			c_earth, c_earth, c_grass
		)
		_append_upward_colored_triangle(
			st_berm,
			xf * Vector3(hw, fy, hl),
			xf * Vector3(hw, 0.03, hl + ramp_len),
			xf * Vector3(hw, wall_top, hl),
			Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(0.0, 1.0),
			c_earth, c_grass, c_earth
		)

		# 3. Compact horseshoe earthen parapet / berm wrapping around front and both sides
		var in_x: float = hw + wt * 0.7
		var cr_x: float = in_x + 0.85
		var out_x: float = cr_x + 2.15
		var in_zf: float = -hl - wt * 0.7
		var cr_zf: float = in_zf - 0.95
		var out_zf: float = cr_zf - 2.25
		var back_z: float = hl + 0.45
		var back_out_z: float = hl + ramp_len * 0.72

		# Inner horseshoe ring -> crest -> outer toe (4 key vertices on U-shape)
		var ring_in: Array[Vector3] = [
			xf * Vector3(-in_x, wall_top, back_z),
			xf * Vector3(-in_x, wall_top, in_zf),
			xf * Vector3(in_x, wall_top, in_zf),
			xf * Vector3(in_x, wall_top, back_z),
		]
		var ring_crest: Array[Vector3] = [
			xf * Vector3(-cr_x, 0.24, back_z + 1.2),
			xf * Vector3(-cr_x, berm_crest_y, cr_zf),
			xf * Vector3(cr_x, berm_crest_y, cr_zf),
			xf * Vector3(cr_x, 0.24, back_z + 1.2),
		]
		var ring_out: Array[Vector3] = [
			xf * Vector3(-out_x, berm_toe_y, back_out_z),
			xf * Vector3(-out_x, berm_toe_y, out_zf),
			xf * Vector3(out_x, berm_toe_y, out_zf),
			xf * Vector3(out_x, berm_toe_y, back_out_z),
		]

		for seg_i: int in range(3):
			_append_upward_colored_quad(
				st_berm,
				ring_in[seg_i], ring_in[seg_i + 1], ring_crest[seg_i + 1], ring_crest[seg_i],
				c_earth, c_earth, c_crest, c_crest
			)
			_append_upward_colored_quad(
				st_berm,
				ring_crest[seg_i], ring_crest[seg_i + 1], ring_out[seg_i + 1], ring_out[seg_i],
				c_crest, c_crest, c_grass, c_grass
			)
		# Tapered rear apron closing left & right berm ends down to ramp exit
		_append_upward_colored_quad(
			st_berm,
			ring_in[0], ring_crest[0], ring_out[0], xf * Vector3(-hw, 0.03, hl + ramp_len),
			c_earth, c_crest, c_grass, c_grass
		)
		_append_upward_colored_quad(
			st_berm,
			ring_in[3], xf * Vector3(hw, 0.03, hl + ramp_len), ring_out[3], ring_crest[3],
			c_earth, c_grass, c_grass, c_crest
		)

	st_logs.generate_normals()
	st_floor.generate_normals()
	st_planks.generate_normals()
	st_berm.generate_normals()
	_add_mesh_node("VehicleTrenchesLogsMesh", st_logs.commit(), _create_log_material())
	_add_mesh_node("VehicleTrenchesFloorMesh", st_floor.commit(), _create_floor_material())
	_add_mesh_node("VehicleTrenchesPlanksMesh", st_planks.commit(), _create_plank_material())
	_add_mesh_node("VehicleTrenchesBermsMesh", st_berm.commit(), _create_earth_blend_material())


func _append_transform_box(st: SurfaceTool, xform: Transform3D, size: Vector3) -> void:
	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5
	var v0: Vector3 = xform * Vector3(-hx, -hy, -hz)
	var v1: Vector3 = xform * Vector3(hx, -hy, -hz)
	var v2: Vector3 = xform * Vector3(hx, hy, -hz)
	var v3: Vector3 = xform * Vector3(-hx, hy, -hz)
	var v4: Vector3 = xform * Vector3(-hx, -hy, hz)
	var v5: Vector3 = xform * Vector3(hx, -hy, hz)
	var v6: Vector3 = xform * Vector3(hx, hy, hz)
	var v7: Vector3 = xform * Vector3(-hx, hy, hz)
	var faces: Array = [
		[v4, v5, v6, v7], # +Z
		[v1, v0, v3, v2], # -Z
		[v0, v4, v7, v3], # -X
		[v5, v1, v2, v6], # +X
		[v3, v7, v6, v2], # +Y
		[v0, v1, v5, v4], # -Y
	]
	for f: Array in faces:
		var a: Vector3 = f[0] as Vector3
		var b: Vector3 = f[1] as Vector3
		var c: Vector3 = f[2] as Vector3
		var d: Vector3 = f[3] as Vector3
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(a)
		st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(b)
		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(c)
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(a)
		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(c)
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(d)
