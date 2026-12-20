class_name TerrainField3D
extends Node3D

const TEX_TERRAIN: Texture2D = preload("res://assets/textures/terrain_forest.png")
const TEX_MOUNTAIN: Texture2D = preload("res://assets/textures/mountain_rock.png")

const VALLEY_SUBDIVISIONS: int = 88
const MOUNTAIN_MARGIN: float = 95.0
const MOUNTAIN_RING_STEPS: int = 84
const TRENCH_FLATTEN_INNER: float = 5.0
const TRENCH_FLATTEN_OUTER: float = 15.0

var _map_size_xz: Vector2 = Vector2(260.0, 260.0)
var _trench_pos_xz: Vector2 = Vector2(130.0, 158.0)
var _hills: Array[Dictionary] = []
var _valley_mesh_instance: MeshInstance3D = null
var _mountain_mesh_instance: MeshInstance3D = null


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

	var valley_mesh: ArrayMesh = _build_valley_mesh()
	_valley_mesh_instance = MeshInstance3D.new()
	_valley_mesh_instance.name = "ValleyTerrainMesh"
	_valley_mesh_instance.mesh = valley_mesh
	_valley_mesh_instance.material_override = _create_valley_material()
	_valley_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_valley_mesh_instance)

	var mountain_mesh: ArrayMesh = _build_mountain_ring_mesh()
	_mountain_mesh_instance = MeshInstance3D.new()
	_mountain_mesh_instance.name = "PerimeterMountainsMesh"
	_mountain_mesh_instance.mesh = mountain_mesh
	_mountain_mesh_instance.material_override = _create_mountain_material()
	_mountain_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mountain_mesh_instance)

	if ground_collision != null:
		var collision_mesh: ArrayMesh = _build_collision_mesh()
		var concave: ConcavePolygonShape3D = collision_mesh.create_trimesh_shape()
		ground_collision.shape = concave
		ground_collision.position = Vector3.ZERO


func get_surface_y(x: float, z: float) -> float:
	var dist_to_trench: float = TrenchGeometry.distance_to_centerline(Vector2(x, z) - _trench_pos_xz)
	if dist_to_trench <= TrenchGeometry.CHANNEL_HALF_WIDTH + 0.15:
		return TrenchGeometry.TRENCH_FLOOR_Y + 0.04
	return get_terrain_height(x, z)


func get_terrain_height(x: float, z: float) -> float:
	# Base organic gentle rolling relief across the playable map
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

	# Smoothly flatten right around the dug-in trench corridor so the trench sits flush at Y = 0
	var dist_to_trench: float = TrenchGeometry.distance_to_centerline(Vector2(x, z) - _trench_pos_xz)
	var flatten_t: float = clampf(
		(dist_to_trench - TRENCH_FLATTEN_INNER) / (TRENCH_FLATTEN_OUTER - TRENCH_FLATTEN_INNER),
		0.0,
		1.0
	)
	flatten_t = flatten_t * flatten_t * (3.0 - 2.0 * flatten_t)
	playable_height *= flatten_t

	# Add dramatic perimeter mountains outside playable bounds
	var mountain_h: float = _compute_mountain_elevation(x, z)
	return playable_height + mountain_h


func get_hill_count() -> int:
	return _hills.size()


func _build_hill_definitions() -> void:
	_hills.clear()
	var sx: float = _map_size_xz.x
	var sz: float = _map_size_xz.y

	# Curated visible rolling hills / knolls across flanks, mid-field, rear & enemy side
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
	# Distance outside the inner flat-ish playable rectangle (starts rising slightly before border)
	var border_inset: float = 14.0
	var out_x: float = maxf(border_inset - x, x - (_map_size_xz.x - border_inset))
	var out_z: float = maxf(border_inset - z, z - (_map_size_xz.y - border_inset))
	var out_dist: float = maxf(out_x, out_z)
	if out_dist <= 0.0:
		return 0.0

	var t: float = clampf(out_dist / MOUNTAIN_MARGIN, 0.0, 1.0)
	var envelope: float = pow(t, 1.35)

	# Multi-octave ridged noise for sharp realistic mountain peaks of varied height (18m to 62m)
	var r1: float = 1.0 - absf(sin(x * 0.023 + z * 0.014 + 0.7))
	var r2: float = 1.0 - absf(sin(x * 0.041 - z * 0.036 + 2.1))
	var r3: float = 1.0 - absf(cos(x * 0.075 + z * 0.068 - 1.3))
	var peak_variation: float = 0.55 + 0.45 * sin(x * 0.015 - z * 0.019 + 0.5)
	var ridge: float = (r1 * r1 * 0.55 + r2 * r2 * 0.30 + r3 * 0.15) * peak_variation

	# Taper down slightly at very outer edge so mesh forms natural mountain ranges
	var outer_taper: float = 1.0 - maxf((t - 0.84) / 0.16, 0.0) * 0.35
	return envelope * outer_taper * (24.0 + ridge * 68.0)


func _build_valley_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var nx: int = VALLEY_SUBDIVISIONS
	var nz: int = VALLEY_SUBDIVISIONS
	var step_x: float = _map_size_xz.x / float(nx)
	var step_z: float = _map_size_xz.y / float(nz)

	var verts: Array[Vector3] = []
	var colors: Array[Color] = []
	verts.resize((nx + 1) * (nz + 1))
	colors.resize((nx + 1) * (nz + 1))

	for iz: int in range(nz + 1):
		var z: float = float(iz) * step_z
		for ix: int in range(nx + 1):
			var x: float = float(ix) * step_x
			var idx: int = iz * (nx + 1) + ix
			var dist_to_trench: float = TrenchGeometry.distance_to_centerline(Vector2(x, z) - _trench_pos_xz)
			var y: float = get_terrain_height(x, z)
			if dist_to_trench < TrenchGeometry.CHANNEL_HALF_WIDTH + 0.55:
				y = TrenchGeometry.TRENCH_FLOOR_Y - 0.25
			verts[idx] = Vector3(x, y, z)
			colors[idx] = _compute_valley_vertex_color(x, y, z, dist_to_trench)

	var cutout_radius: float = TrenchGeometry.CHANNEL_HALF_WIDTH + 0.35
	for iz: int in range(nz):
		for ix: int in range(nx):
			var i00: int = iz * (nx + 1) + ix
			var i10: int = i00 + 1
			var i01: int = i00 + (nx + 1)
			var i11: int = i01 + 1

			var v00: Vector3 = verts[i00]
			var v10: Vector3 = verts[i10]
			var v01: Vector3 = verts[i01]
			var v11: Vector3 = verts[i11]

			var tri1_center: Vector2 = Vector2((v00.x + v10.x + v11.x) / 3.0, (v00.z + v10.z + v11.z) / 3.0)
			if TrenchGeometry.distance_to_centerline(tri1_center - _trench_pos_xz) > cutout_radius:
				_add_colored_tri(st, v00, v10, v11, colors[i00], colors[i10], colors[i11], 14.0)

			var tri2_center: Vector2 = Vector2((v00.x + v11.x + v01.x) / 3.0, (v00.z + v11.z + v01.z) / 3.0)
			if TrenchGeometry.distance_to_centerline(tri2_center - _trench_pos_xz) > cutout_radius:
				_add_colored_tri(st, v00, v11, v01, colors[i00], colors[i11], colors[i01], 14.0)

	st.generate_normals()
	return st.commit()


func _build_mountain_ring_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var min_x: float = -MOUNTAIN_MARGIN
	var max_x: float = _map_size_xz.x + MOUNTAIN_MARGIN
	var min_z: float = -MOUNTAIN_MARGIN
	var max_z: float = _map_size_xz.y + MOUNTAIN_MARGIN
	var steps: int = MOUNTAIN_RING_STEPS
	var dx: float = (max_x - min_x) / float(steps)
	var dz: float = (max_z - min_z) / float(steps)

	var inner_min_x: float = 8.0
	var inner_max_x: float = _map_size_xz.x - 8.0
	var inner_min_z: float = 8.0
	var inner_max_z: float = _map_size_xz.y - 8.0

	var verts: Array[Vector3] = []
	var colors: Array[Color] = []
	verts.resize((steps + 1) * (steps + 1))
	colors.resize((steps + 1) * (steps + 1))

	for iz: int in range(steps + 1):
		var z: float = min_z + float(iz) * dz
		for ix: int in range(steps + 1):
			var x: float = min_x + float(ix) * dx
			var idx: int = iz * (steps + 1) + ix
			var y: float = get_terrain_height(x, z)
			verts[idx] = Vector3(x, y, z)
			colors[idx] = _compute_mountain_vertex_color(y)

	for iz: int in range(steps):
		for ix: int in range(steps):
			var cx: float = min_x + (float(ix) + 0.5) * dx
			var cz: float = min_z + (float(iz) + 0.5) * dz
			# Skip interior playable valley (already rendered by ValleyTerrainMesh)
			if cx > inner_min_x and cx < inner_max_x and cz > inner_min_z and cz < inner_max_z:
				continue

			var i00: int = iz * (steps + 1) + ix
			var i10: int = i00 + 1
			var i01: int = i00 + (steps + 1)
			var i11: int = i01 + 1

			_add_colored_tri(st, verts[i00], verts[i10], verts[i11], colors[i00], colors[i10], colors[i11], 24.0)
			_add_colored_tri(st, verts[i00], verts[i11], verts[i01], colors[i00], colors[i11], colors[i01], 24.0)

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


func _compute_valley_vertex_color(x: float, y: float, z: float, dist_to_trench: float) -> Color:
	var hill_tint: float = clampf(y / 5.5, 0.0, 1.0)
	var patch: float = 0.5 + 0.5 * sin(x * 0.045) * cos(z * 0.052)
	var base: Color = Color(0.74, 0.80, 0.66, 1.0).lerp(Color(0.88, 0.86, 0.72, 1.0), hill_tint * 0.65)
	base = base.lerp(Color(0.66, 0.72, 0.56, 1.0), patch * 0.25)

	if dist_to_trench < 8.0:
		var trench_blend: float = 1.0 - clampf(dist_to_trench / 8.0, 0.0, 1.0)
		base = base.lerp(Color(0.62, 0.56, 0.46, 1.0), trench_blend * 0.45)

	return base


func _compute_mountain_vertex_color(y: float) -> Color:
	var low_foothill: Color = Color(0.42, 0.48, 0.34, 1.0)
	var mid_cliff: Color = Color(0.64, 0.62, 0.58, 1.0)
	var high_peak: Color = Color(0.88, 0.90, 0.92, 1.0)

	if y < 14.0:
		return low_foothill.lerp(mid_cliff, clampf(y / 14.0, 0.0, 1.0))
	return mid_cliff.lerp(high_peak, clampf((y - 14.0) / 34.0, 0.0, 1.0))


func _add_colored_tri(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	ca: Color,
	cb: Color,
	cc: Color,
	uv_tile: float
) -> void:
	st.set_color(ca)
	st.set_uv(Vector2(a.x / uv_tile, a.z / uv_tile))
	st.add_vertex(a)

	st.set_color(cb)
	st.set_uv(Vector2(b.x / uv_tile, b.z / uv_tile))
	st.add_vertex(b)

	st.set_color(cc)
	st.set_uv(Vector2(c.x / uv_tile, c.z / uv_tile))
	st.add_vertex(c)


func _create_valley_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_TERRAIN
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


func _create_mountain_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_MOUNTAIN
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.96
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat
