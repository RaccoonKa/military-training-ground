class_name TerrainField3D
extends Node3D

const SHADER_TERRAIN: Shader = preload("res://scripts/core/terrain_blend.gdshader")
const TEX_TERRAIN: Texture2D = preload("res://assets/textures/terrain_forest.png")
const TEX_MOUNTAIN: Texture2D = preload("res://assets/textures/mountain_rock.png")

const VALLEY_CELLS: int = 104
const MOUNTAIN_MARGIN: float = 95.0
const MOUNTAIN_EDGE_CELLS: int = 18
const TRENCH_FINE_STEP: float = 0.72
const TRENCH_FLATTEN_INNER: float = 9.5
const TRENCH_FLATTEN_OUTER: float = 19.0
const TRENCH_DEPRESS_HALF_WIDTH: float = TrenchGeometry.CHANNEL_HALF_WIDTH + TrenchGeometry.WALL_THICKNESS + 0.45
const COMM_DEPRESS_HALF_WIDTH: float = TrenchGeometry.COMM_HALF_WIDTH + TrenchGeometry.WALL_THICKNESS + 0.42
const TRENCH_DEPRESS_RADIUS: float = TrenchGeometry.CHANNEL_HALF_WIDTH + TrenchGeometry.WALL_THICKNESS + 0.42
const TRENCH_DEPRESS_Y: float = TrenchGeometry.TRENCH_FLOOR_Y - 0.55

var _map_size_xz: Vector2 = Vector2(260.0, 260.0)
var _trench_pos_xz: Vector2 = Vector2(130.0, 190.0)
var _hills: Array[Dictionary] = []
var _terrain_mesh_instance: MeshInstance3D = null
var _grid_xs: PackedFloat32Array = PackedFloat32Array()
var _grid_zs: PackedFloat32Array = PackedFloat32Array()
var _grid_heights: PackedFloat32Array = PackedFloat32Array()


func rebuild_terrain(
	map_size_xz: Vector2,
	trench_pos_xz: Vector2,
	ground_collision: CollisionShape3D
) -> void:
	_map_size_xz = map_size_xz
	_trench_pos_xz = trench_pos_xz
	_build_hill_definitions()

	for child: Node in get_children():
		remove_child(child)
		child.queue_free()

	var unified_mesh: ArrayMesh = _build_unified_terrain_mesh()
	_terrain_mesh_instance = MeshInstance3D.new()
	_terrain_mesh_instance.name = "UnifiedTerrainMesh"
	_terrain_mesh_instance.mesh = unified_mesh
	_terrain_mesh_instance.material_override = _create_unified_terrain_material()
	_terrain_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_terrain_mesh_instance)

	if ground_collision != null:
		var collision_mesh: ArrayMesh = _build_collision_mesh()
		var concave: ConcavePolygonShape3D = collision_mesh.create_trimesh_shape()
		ground_collision.shape = concave
		ground_collision.position = Vector3.ZERO


func get_surface_y(x: float, z: float) -> float:
	var local_trench: Vector2 = Vector2(x, z) - _trench_pos_xz
	if TrenchGeometry.is_local_point_in_firing_bay(local_trench, TrenchGeometry.FIRING_BAY_RADIUS):
		return TrenchGeometry.TRENCH_FLOOR_Y + 0.04
	var dist_to_trench: float = TrenchGeometry.distance_to_centerline(local_trench)
	if dist_to_trench <= TrenchGeometry.CHANNEL_HALF_WIDTH + 0.15:
		return TrenchGeometry.TRENCH_FLOOR_Y + 0.04
	var veh_pit_y: float = TrenchGeometry.sample_vehicle_trench_surface_y(local_trench, 0.25)
	if veh_pit_y < 900.0:
		return veh_pit_y + 0.04
	return get_terrain_height(x, z)


func get_terrain_height(x: float, z: float) -> float:
	# Organic gentle rolling relief across the playable map
	var nx: float = x * 0.028
	var nz: float = z * 0.028
	var base_roll: float = (
		sin(nx * 1.1 + 0.4) * cos(nz * 0.9 - 0.3) * 0.95
		+ sin(nx * 2.3 - nz * 1.7 + 1.2) * 0.45
	)

	var hill_sum: float = 0.0
	for h: Dictionary in _hills:
		var center: Vector2 = h["center"] as Vector2
		var rx: float = float(h["rx"])
		var rz: float = float(h["rz"])
		var peak: float = float(h["height"])
		var dx: float = (x - center.x) / rx
		var dz: float = (z - center.y) / rz
		var d2: float = dx * dx + dz * dz
		if d2 < 1.0:
			var t: float = 1.0 - d2
			hill_sum += peak * t * t

	var playable_height: float = maxf(0.0, base_roll + 0.65) + hill_sum

	# Smoothly flatten around the dug-in trench network AND both vehicle emplacements
	var local_t: Vector2 = Vector2(x, z) - _trench_pos_xz
	var dist_to_fort: float = minf(
		TrenchGeometry.distance_to_centerline(local_t),
		TrenchGeometry.distance_to_nearest_vehicle_trench(local_t)
	)
	var flatten_t: float = clampf(
		(dist_to_fort - TRENCH_FLATTEN_INNER) / (TRENCH_FLATTEN_OUTER - TRENCH_FLATTEN_INNER),
		0.0,
		1.0
	)
	flatten_t = flatten_t * flatten_t * (3.0 - 2.0 * flatten_t)
	playable_height *= flatten_t

	# Add dramatic perimeter mountains smoothly rising outside playable bounds
	var mountain_h: float = _compute_mountain_elevation(x, z)
	return playable_height + mountain_h * flatten_t


func get_hill_count() -> int:
	return _hills.size()


func get_trench_pos_xz() -> Vector2:
	return _trench_pos_xz


func sample_mesh_surface_y(x: float, z: float) -> float:
	var count_x: int = _grid_xs.size()
	var count_z: int = _grid_zs.size()
	if count_x < 2 or count_z < 2 or _grid_heights.size() != count_x * count_z:
		return get_terrain_height(x, z)

	var ix: int = _find_grid_interval(_grid_xs, x)
	var iz: int = _find_grid_interval(_grid_zs, z)
	var x0: float = _grid_xs[ix]
	var x1: float = _grid_xs[ix + 1]
	var z0: float = _grid_zs[iz]
	var z1: float = _grid_zs[iz + 1]
	var u: float = clampf((x - x0) / maxf(x1 - x0, 0.0001), 0.0, 1.0)
	var v: float = clampf((z - z0) / maxf(z1 - z0, 0.0001), 0.0, 1.0)

	var i00: int = iz * count_x + ix
	var y00: float = _grid_heights[i00]
	var y10: float = _grid_heights[i00 + 1]
	var y01: float = _grid_heights[i00 + count_x]
	var y11: float = _grid_heights[i00 + count_x + 1]

	# Exact triangle interpolation matching _build_unified_terrain_mesh diagonal (i00 -> i11)
	if u >= v:
		# Triangle (i00, i10, i11): y00 + u*(y10 - y00) + v*(y11 - y10)
		return y00 + u * (y10 - y00) + v * (y11 - y10)
	# Triangle (i00, i11, i01): y00 + v*(y01 - y00) + u*(y11 - y01)
	return y00 + v * (y01 - y00) + u * (y11 - y01)


func sample_mesh_slope(x: float, z: float) -> float:
	var eps: float = 1.5
	var hx0: float = sample_mesh_surface_y(x - eps, z)
	var hx1: float = sample_mesh_surface_y(x + eps, z)
	var hz0: float = sample_mesh_surface_y(x, z - eps)
	var hz1: float = sample_mesh_surface_y(x, z + eps)
	var gx: float = (hx1 - hx0) / (2.0 * eps)
	var gz: float = (hz1 - hz0) / (2.0 * eps)
	return sqrt(gx * gx + gz * gz)


func _find_grid_interval(coords: PackedFloat32Array, value: float) -> int:
	var n: int = coords.size()
	if value <= coords[0]:
		return 0
	if value >= coords[n - 1]:
		return n - 2
	var lo: int = 0
	var hi: int = n - 2
	while lo < hi:
		var mid: int = (lo + hi + 1) >> 1
		if coords[mid] <= value:
			lo = mid
		else:
			hi = mid - 1
	return lo


func _build_hill_definitions() -> void:
	_hills.clear()
	var sx: float = _map_size_xz.x
	var sz: float = _map_size_xz.y

	_add_hill(Vector2(sx * 0.16, sz * 0.56), 24.0, 20.0, 4.4)
	_add_hill(Vector2(sx * 0.84, sz * 0.54), 25.0, 21.0, 4.8)
	_add_hill(Vector2(sx * 0.25, sz * 0.37), 20.0, 17.0, 3.2)
	_add_hill(Vector2(sx * 0.75, sz * 0.36), 22.0, 18.0, 3.5)
	_add_hill(Vector2(sx * 0.50, sz * 0.31), 19.0, 15.0, 2.5)
	_add_hill(Vector2(sx * 0.27, sz * 0.18), 26.0, 20.0, 5.4)
	_add_hill(Vector2(sx * 0.73, sz * 0.19), 28.0, 21.0, 5.8)
	_add_hill(Vector2(sx * 0.52, sz * 0.14), 22.0, 16.0, 4.2)
	_add_hill(Vector2(sx * 0.19, sz * 0.82), 25.0, 20.0, 4.5)
	_add_hill(Vector2(sx * 0.81, sz * 0.83), 26.0, 22.0, 4.9)
	_add_hill(Vector2(sx * 0.50, sz * 0.88), 24.0, 16.0, 3.3)
	_add_hill(Vector2(sx * 0.36, sz * 0.48), 15.0, 13.0, 2.1)
	_add_hill(Vector2(sx * 0.64, sz * 0.47), 16.0, 13.0, 2.3)


func _add_hill(center: Vector2, rx: float, rz: float, height: float) -> void:
	_hills.append({
		"center": center,
		"rx": rx,
		"rz": rz,
		"height": height,
	})


func _compute_mountain_elevation(x: float, z: float) -> float:
	# Organic wavy foothill onset so mountains never start along a rigid straight square!
	var wavy_inset: float = 12.0 + sin(x * 0.032 + z * 0.025) * 6.0 + cos(x * 0.055 - z * 0.048) * 3.5
	var out_x: float = maxf(wavy_inset - x, x - (_map_size_xz.x - wavy_inset))
	var out_z: float = maxf(wavy_inset - z, z - (_map_size_xz.y - wavy_inset))
	var out_dist: float = maxf(out_x, out_z)
	if out_dist <= 0.0:
		return 0.0

	var t: float = clampf(out_dist / MOUNTAIN_MARGIN, 0.0, 1.0)
	var envelope: float = pow(t, 1.45)

	var r1: float = 1.0 - absf(sin(x * 0.023 + z * 0.014 + 0.7))
	var r2: float = 1.0 - absf(sin(x * 0.041 - z * 0.036 + 2.1))
	var r3: float = 1.0 - absf(cos(x * 0.075 + z * 0.068 - 1.3))
	var peak_variation: float = 0.55 + 0.45 * sin(x * 0.015 - z * 0.019 + 0.5)
	var ridge: float = (r1 * r1 * 0.55 + r2 * r2 * 0.30 + r3 * 0.15) * peak_variation

	var outer_taper: float = 1.0 - maxf((t - 0.86) / 0.14, 0.0) * 0.30
	return envelope * outer_taper * (28.0 + ridge * 78.0)


func _build_axis_samples(axis_length: float, fine_min: float, fine_max: float) -> PackedFloat32Array:
	var coords: PackedFloat32Array = PackedFloat32Array()
	# Outer negative mountain margin
	for i: int in range(MOUNTAIN_EDGE_CELLS):
		var t: float = float(i) / float(MOUNTAIN_EDGE_CELLS)
		coords.append(-MOUNTAIN_MARGIN + t * MOUNTAIN_MARGIN)

	# Playable valley with high-resolution band around the dug-in zigzag trench
	var clamped_min: float = clampf(fine_min, 0.0, axis_length)
	var clamped_max: float = clampf(fine_max, clamped_min, axis_length)
	var coarse_step: float = axis_length / float(VALLEY_CELLS)
	var cursor: float = 0.0
	while cursor < axis_length - 0.001:
		coords.append(cursor)
		var in_fine_band: bool = cursor >= clamped_min - coarse_step and cursor <= clamped_max
		var step: float = TRENCH_FINE_STEP if in_fine_band else coarse_step
		cursor = minf(cursor + step, axis_length)
	coords.append(axis_length)

	# Outer positive mountain margin
	for i: int in range(1, MOUNTAIN_EDGE_CELLS + 1):
		var t: float = float(i) / float(MOUNTAIN_EDGE_CELLS)
		coords.append(axis_length + t * MOUNTAIN_MARGIN)
	return coords


func _build_unified_terrain_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var xs: PackedFloat32Array = _build_axis_samples(_map_size_xz.x, _trench_pos_xz.x - 56.0, _trench_pos_xz.x + 58.0)
	var zs: PackedFloat32Array = _build_axis_samples(_map_size_xz.y, _trench_pos_xz.y - 12.0, _trench_pos_xz.y + 50.0)
	var count_x: int = xs.size()
	var count_z: int = zs.size()

	_grid_xs = xs
	_grid_zs = zs
	_grid_heights = PackedFloat32Array()
	_grid_heights.resize(count_x * count_z)

	var verts: Array[Vector3] = []
	var colors: Array[Color] = []
	verts.resize(count_x * count_z)
	colors.resize(count_x * count_z)

	var main_strip: Dictionary = TrenchGeometry.build_miter_strip_for_polyline(
		TrenchGeometry.get_centerline_points(), TRENCH_DEPRESS_HALF_WIDTH, 0.8, 0.8
	)
	var main_left: PackedVector2Array = main_strip["left"] as PackedVector2Array
	var main_right: PackedVector2Array = main_strip["right"] as PackedVector2Array

	var rear_strip: Dictionary = TrenchGeometry.build_miter_strip_for_polyline(
		TrenchGeometry.get_rear_comm_points(), COMM_DEPRESS_HALF_WIDTH, 0.0, 0.8
	)
	var rear_left: PackedVector2Array = rear_strip["left"] as PackedVector2Array
	var rear_right: PackedVector2Array = rear_strip["right"] as PackedVector2Array

	var spur_strip: Dictionary = TrenchGeometry.build_miter_strip_for_polyline(
		TrenchGeometry.get_side_spur_points(), COMM_DEPRESS_HALF_WIDTH, 0.0, 0.2
	)
	var spur_left: PackedVector2Array = spur_strip["left"] as PackedVector2Array
	var spur_right: PackedVector2Array = spur_strip["right"] as PackedVector2Array

	for iz: int in range(count_z):
		var z: float = zs[iz]
		var in_z_band: bool = z >= _trench_pos_xz.y - 13.0 and z <= _trench_pos_xz.y + 52.0
		for ix: int in range(count_x):
			var x: float = xs[ix]
			var idx: int = iz * count_x + ix
			var local_trench: Vector2 = Vector2(x, z) - _trench_pos_xz
			var dist_dug: float = 1e9
			var inside_trench_cut: bool = false
			var veh_pit_y: float = 999.0
			if in_z_band and local_trench.x >= -56.0 and local_trench.x <= 58.0:
				dist_dug = TrenchGeometry.distance_to_dug_channel(local_trench)
				inside_trench_cut = (
					dist_dug < TRENCH_DEPRESS_RADIUS
					or TrenchGeometry.is_point_inside_cached_strip(local_trench, main_left, main_right)
					or TrenchGeometry.is_point_inside_cached_strip(local_trench, rear_left, rear_right)
					or TrenchGeometry.is_point_inside_cached_strip(local_trench, spur_left, spur_right)
				)
				veh_pit_y = TrenchGeometry.sample_vehicle_trench_surface_y(local_trench, 0.65)
				dist_dug = minf(dist_dug, TrenchGeometry.distance_to_nearest_vehicle_trench(local_trench))
			var y: float = get_terrain_height(x, z)
			if inside_trench_cut:
				y = TRENCH_DEPRESS_Y
			elif veh_pit_y < 900.0:
				y = minf(y, veh_pit_y - 0.35)
			_grid_heights[idx] = y
			verts[idx] = Vector3(x, y, z)
			colors[idx] = _compute_terrain_vertex_color(x, y, z, dist_dug)

	# Continuous watertight grid: zero deleted triangles -> zero sky holes anywhere!
	for iz: int in range(count_z - 1):
		for ix: int in range(count_x - 1):
			var i00: int = iz * count_x + ix
			var i10: int = i00 + 1
			var i01: int = i00 + count_x
			var i11: int = i01 + 1

			_add_colored_tri(st, verts[i00], verts[i10], verts[i11], colors[i00], colors[i10], colors[i11])
			_add_colored_tri(st, verts[i00], verts[i11], verts[i01], colors[i00], colors[i11], colors[i01])

	st.generate_normals()
	return st.commit()


func _build_collision_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var nx: int = 56
	var nz: int = 56
	var step_x: float = _map_size_xz.x / float(nx)
	var step_z: float = _map_size_xz.y / float(nz)

	var verts: Array[Vector3] = []
	verts.resize((nx + 1) * (nz + 1))
	for iz: int in range(nz + 1):
		var z: float = float(iz) * step_z
		for ix: int in range(nx + 1):
			var x: float = float(ix) * step_x
			verts[iz * (nx + 1) + ix] = Vector3(x, get_surface_y(x, z), z)

	for iz: int in range(nz):
		for ix: int in range(nx):
			var i00: int = iz * (nx + 1) + ix
			var i10: int = i00 + 1
			var i01: int = i00 + (nx + 1)
			var i11: int = i01 + 1
			st.add_vertex(verts[i00])
			st.add_vertex(verts[i10])
			st.add_vertex(verts[i11])
			st.add_vertex(verts[i00])
			st.add_vertex(verts[i11])
			st.add_vertex(verts[i01])

	return st.commit()


func _compute_terrain_vertex_color(x: float, y: float, z: float, dist_to_trench: float) -> Color:
	var patch: float = 0.5 + 0.5 * sin(x * 0.045) * cos(z * 0.052)

	if y > 7.0:
		var foothill: Color = Color(0.66, 0.70, 0.58, 1.0)
		var cliff: Color = Color(0.76, 0.74, 0.71, 1.0)
		var high_ridge: Color = Color(0.86, 0.88, 0.92, 1.0)
		var ridge_tint: float = 0.5 + 0.5 * sin(x * 0.019 + z * 0.016)
		cliff = cliff.lerp(Color(0.80, 0.75, 0.69, 1.0), ridge_tint * 0.45)
		if y < 22.0:
			return foothill.lerp(cliff, clampf((y - 7.0) / 15.0, 0.0, 1.0))
		return cliff.lerp(high_ridge, clampf((y - 22.0) / 26.0, 0.0, 1.0))

	var hill_tint: float = clampf(y / 5.5, 0.0, 1.0)
	var base: Color = Color(0.74, 0.80, 0.66, 1.0).lerp(Color(0.86, 0.85, 0.72, 1.0), hill_tint * 0.60)
	base = base.lerp(Color(0.66, 0.72, 0.56, 1.0), patch * 0.25)

	if dist_to_trench < 11.5:
		var trench_blend: float = 1.0 - clampf(dist_to_trench / 11.5, 0.0, 1.0)
		trench_blend = trench_blend * trench_blend * (3.0 - 2.0 * trench_blend)
		base = base.lerp(Color(0.66, 0.62, 0.50, 1.0), trench_blend * 0.42)

	return base


func _add_colored_tri(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	ca: Color,
	cb: Color,
	cc: Color
) -> void:
	st.set_color(ca)
	st.add_vertex(a)
	st.set_color(cb)
	st.add_vertex(b)
	st.set_color(cc)
	st.add_vertex(c)


func _create_unified_terrain_material() -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = SHADER_TERRAIN
	mat.set_shader_parameter("grass_tex", TEX_TERRAIN)
	mat.set_shader_parameter("rock_tex", TEX_MOUNTAIN)
	return mat
