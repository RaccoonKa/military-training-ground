class_name EnvironmentProps3D
extends Node3D

const TEX_EARTH: Texture2D = preload("res://assets/textures/trench_earth.png")
const TEX_LOGS: Texture2D = preload("res://assets/textures/trench_logs.png")

const RANDOM_SEED: int = 421945
const PINE_COUNT: int = 85
const BIRCH_COUNT: int = 24
const HILL_COUNT: int = 12
const BOULDER_COUNT: int = 42
const PEBBLE_COUNT: int = 165
const BUSH_COUNT: int = 55
const STUMP_COUNT: int = 22

var _total_prop_instances: int = 0


func rebuild_environment(
	map_size_xz: Vector2,
	trench_pos_xz: Vector2,
	blocked_points: Array[Vector2]
) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()

	_total_prop_instances = 0

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = RANDOM_SEED

	var trench_poly: PackedVector2Array = TrenchGeometry.get_centerline_points()
	var world_trench: PackedVector2Array = PackedVector2Array()
	world_trench.resize(trench_poly.size())
	for i: int in range(trench_poly.size()):
		world_trench[i] = trench_pos_xz + trench_poly[i]

	var hill_transforms: Array[Transform3D] = _generate_hill_transforms(rng, map_size_xz, world_trench, blocked_points)
	var pine_transforms: Array[Transform3D] = _generate_tree_transforms(rng, PINE_COUNT, map_size_xz, world_trench, blocked_points, 10.5)
	var birch_transforms: Array[Transform3D] = _generate_tree_transforms(rng, BIRCH_COUNT, map_size_xz, world_trench, blocked_points, 11.5)
	var boulder_transforms: Array[Transform3D] = _generate_rock_transforms(rng, BOULDER_COUNT, map_size_xz, world_trench, blocked_points, 6.5, 0.75, 1.85)
	var pebble_transforms: Array[Transform3D] = _generate_rock_transforms(rng, PEBBLE_COUNT, map_size_xz, world_trench, blocked_points, 3.6, 0.14, 0.42)
	var bush_transforms: Array[Transform3D] = _generate_bush_transforms(rng, BUSH_COUNT, map_size_xz, world_trench, blocked_points)
	var stump_transforms: Array[Transform3D] = _generate_stump_transforms(rng, STUMP_COUNT, map_size_xz, world_trench, blocked_points)

	_spawn_multimesh("HillsMultiMesh", _build_hill_mesh(), _create_hill_material(), hill_transforms)
	_spawn_multimesh("PineTrunksMultiMesh", _build_pine_trunk_mesh(), _create_pine_bark_material(), pine_transforms)
	_spawn_multimesh("PineCanopiesMultiMesh", _build_pine_canopy_mesh(), _create_pine_foliage_material(), pine_transforms)
	_spawn_multimesh("BirchTrunksMultiMesh", _build_birch_trunk_mesh(), _create_birch_bark_material(), birch_transforms)
	_spawn_multimesh("BirchCanopiesMultiMesh", _build_birch_canopy_mesh(), _create_birch_foliage_material(), birch_transforms)
	_spawn_multimesh("BouldersMultiMesh", _build_rock_mesh(), _create_boulder_material(), boulder_transforms)
	_spawn_multimesh("PebblesMultiMesh", _build_rock_mesh(), _create_pebble_material(), pebble_transforms)
	_spawn_multimesh("BushesMultiMesh", _build_bush_mesh(), _create_bush_material(), bush_transforms)
	_spawn_multimesh("StumpsMultiMesh", _build_stump_mesh(), _create_pine_bark_material(), stump_transforms)

	_total_prop_instances = (
		hill_transforms.size()
		+ pine_transforms.size()
		+ birch_transforms.size()
		+ boulder_transforms.size()
		+ pebble_transforms.size()
		+ bush_transforms.size()
		+ stump_transforms.size()
	)


func get_total_prop_instances() -> int:
	return _total_prop_instances


func _generate_hill_transforms(
	rng: RandomNumberGenerator,
	map_size: Vector2,
	world_trench: PackedVector2Array,
	blocked_points: Array[Vector2]
) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	var placed_centers: Array[Vector2] = []
	var attempts: int = 0

	while result.size() < HILL_COUNT and attempts < HILL_COUNT * 25:
		attempts += 1
		var radius_x: float = rng.randf_range(8.5, 16.5)
		var radius_z: float = rng.randf_range(7.5, 15.0)
		var height: float = rng.randf_range(1.4, 3.2)
		var max_r: float = maxf(radius_x, radius_z)

		var pos: Vector2 = _sample_perimeter_or_flank_point(rng, map_size, 10.0, 0.82)
		if not _is_clear(pos, world_trench, max_r + 6.5, blocked_points, max_r + 4.5):
			continue
		if _is_too_close_to_list(pos, placed_centers, max_r * 1.25):
			continue

		placed_centers.append(pos)
		var yaw: float = rng.randf_range(0.0, TAU)
		var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3(radius_x, height, radius_z))
		result.append(Transform3D(basis, Vector3(pos.x, -0.08, pos.y)))

	return result


func _generate_tree_transforms(
	rng: RandomNumberGenerator,
	target_count: int,
	map_size: Vector2,
	world_trench: PackedVector2Array,
	blocked_points: Array[Vector2],
	trench_clearance: float
) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	var attempts: int = 0

	while result.size() < target_count and attempts < target_count * 20:
		attempts += 1
		var pos: Vector2 = _sample_perimeter_or_flank_point(rng, map_size, 4.0, 0.85)
		if not _is_clear(pos, world_trench, trench_clearance, blocked_points, 7.0):
			continue
		# Keep open firing field in front of trench relatively clear for tactical visibility
		if pos.x > map_size.x * 0.24 and pos.x < map_size.x * 0.76 and pos.y > map_size.y * 0.26 and pos.y < map_size.y * 0.86:
			if rng.randf() < 0.92:
				continue

		var scale_xz: float = rng.randf_range(0.82, 1.32)
		var scale_y: float = rng.randf_range(0.80, 1.38)
		var yaw: float = rng.randf_range(0.0, TAU)
		var tilt_x: float = rng.randf_range(-0.04, 0.04)
		var tilt_z: float = rng.randf_range(-0.04, 0.04)
		var basis: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt_x) * Basis(Vector3.FORWARD, tilt_z)
		basis = basis.scaled(Vector3(scale_xz, scale_y, scale_xz))
		result.append(Transform3D(basis, Vector3(pos.x, 0.0, pos.y)))

	return result


func _generate_rock_transforms(
	rng: RandomNumberGenerator,
	target_count: int,
	map_size: Vector2,
	world_trench: PackedVector2Array,
	blocked_points: Array[Vector2],
	trench_clearance: float,
	min_scale: float,
	max_scale: float
) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	var attempts: int = 0

	while result.size() < target_count and attempts < target_count * 12:
		attempts += 1
		var pos: Vector2 = Vector2(
			rng.randf_range(4.0, map_size.x - 4.0),
			rng.randf_range(4.0, map_size.y - 4.0)
		)
		var entity_clearance: float = 4.2 if max_scale > 0.7 else 2.2
		if not _is_clear(pos, world_trench, trench_clearance, blocked_points, entity_clearance):
			continue

		var sx: float = rng.randf_range(min_scale, max_scale)
		var sy: float = rng.randf_range(min_scale * 0.52, max_scale * 0.72)
		var sz: float = rng.randf_range(min_scale, max_scale)
		var yaw: float = rng.randf_range(0.0, TAU)
		var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3(sx, sy, sz))
		result.append(Transform3D(basis, Vector3(pos.x, sy * 0.25, pos.y)))

	return result


func _generate_bush_transforms(
	rng: RandomNumberGenerator,
	target_count: int,
	map_size: Vector2,
	world_trench: PackedVector2Array,
	blocked_points: Array[Vector2]
) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	var attempts: int = 0

	while result.size() < target_count and attempts < target_count * 12:
		attempts += 1
		var pos: Vector2 = _sample_perimeter_or_flank_point(rng, map_size, 4.0, 0.70)
		if not _is_clear(pos, world_trench, 6.0, blocked_points, 4.0):
			continue

		var sx: float = rng.randf_range(0.8, 1.7)
		var sy: float = rng.randf_range(0.55, 1.15)
		var sz: float = rng.randf_range(0.8, 1.7)
		var yaw: float = rng.randf_range(0.0, TAU)
		var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3(sx, sy, sz))
		result.append(Transform3D(basis, Vector3(pos.x, sy * 0.35, pos.y)))

	return result


func _generate_stump_transforms(
	rng: RandomNumberGenerator,
	target_count: int,
	map_size: Vector2,
	world_trench: PackedVector2Array,
	blocked_points: Array[Vector2]
) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	var attempts: int = 0

	while result.size() < target_count and attempts < target_count * 12:
		attempts += 1
		var pos: Vector2 = Vector2(
			rng.randf_range(8.0, map_size.x - 8.0),
			rng.randf_range(8.0, map_size.y - 8.0)
		)
		if not _is_clear(pos, world_trench, 4.5, blocked_points, 3.8):
			continue

		var s_xz: float = rng.randf_range(0.75, 1.35)
		var s_y: float = rng.randf_range(0.65, 1.35)
		var yaw: float = rng.randf_range(0.0, TAU)
		var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3(s_xz, s_y, s_xz))
		result.append(Transform3D(basis, Vector3(pos.x, 0.0, pos.y)))

	return result


func _sample_perimeter_or_flank_point(
	rng: RandomNumberGenerator,
	map_size: Vector2,
	margin: float,
	edge_bias: float
) -> Vector2:
	if rng.randf() > edge_bias:
		return Vector2(
			rng.randf_range(margin, map_size.x - margin),
			rng.randf_range(margin, map_size.y - margin)
		)

	var band: int = rng.randi_range(0, 3)
	match band:
		0: # Left forest flank
			return Vector2(rng.randf_range(margin, map_size.x * 0.25), rng.randf_range(margin, map_size.y - margin))
		1: # Right forest flank
			return Vector2(rng.randf_range(map_size.x * 0.75, map_size.x - margin), rng.randf_range(margin, map_size.y - margin))
		2: # Northern enemy treeline
			return Vector2(rng.randf_range(margin, map_size.x - margin), rng.randf_range(margin, map_size.y * 0.22))
		_: # Southern rear treeline behind vehicles
			return Vector2(rng.randf_range(margin, map_size.x - margin), rng.randf_range(map_size.y * 0.85, map_size.y - margin))


func _is_clear(
	pos: Vector2,
	world_trench: PackedVector2Array,
	trench_clearance: float,
	blocked_points: Array[Vector2],
	entity_clearance: float
) -> bool:
	for i: int in range(world_trench.size() - 1):
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(pos, world_trench[i], world_trench[i + 1])
		if pos.distance_to(closest) < trench_clearance:
			return false

	for pt: Vector2 in blocked_points:
		if pos.distance_to(pt) < entity_clearance:
			return false

	return true


func _is_too_close_to_list(pos: Vector2, existing: Array[Vector2], min_dist: float) -> bool:
	for pt: Vector2 in existing:
		if pos.distance_to(pt) < min_dist:
			return true
	return false


func _spawn_multimesh(
	node_name: String,
	mesh: Mesh,
	material: StandardMaterial3D,
	transforms: Array[Transform3D]
) -> void:
	if transforms.is_empty():
		return

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i: int in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])

	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _build_hill_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var sides: int = 12
	var rings: Array[Vector2] = [
		Vector2(0.0, 1.0),
		Vector2(0.45, 0.84),
		Vector2(0.78, 0.42),
		Vector2(1.0, 0.0),
	]

	for r: int in range(rings.size() - 1):
		var r0: float = rings[r].x
		var y0: float = rings[r].y
		var r1: float = rings[r + 1].x
		var y1: float = rings[r + 1].y

		for i: int in range(sides):
			var a0: float = float(i) * TAU / float(sides)
			var a1: float = float(i + 1) * TAU / float(sides)
			var c0: float = cos(a0)
			var s0: float = sin(a0)
			var c1: float = cos(a1)
			var s1: float = sin(a1)

			var v00: Vector3 = Vector3(c0 * r0, y0, s0 * r0)
			var v01: Vector3 = Vector3(c1 * r0, y0, s1 * r0)
			var v11: Vector3 = Vector3(c1 * r1, y1, s1 * r1)
			var v10: Vector3 = Vector3(c0 * r1, y1, s0 * r1)

			if r == 0:
				_add_tri(st, v00, v11, v10)
			else:
				_add_tri(st, v00, v01, v11)
				_add_tri(st, v00, v11, v10)

	st.generate_normals()
	return st.commit()


func _build_pine_trunk_mesh() -> ArrayMesh:
	return _build_grounded_cylinder(0.28, 0.12, 7.6, 7)


func _build_pine_canopy_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 3 stacked low-poly conifer tiers
	_append_cone(st, 2.9, 6.2, 2.35, 7)
	_append_cone(st, 4.9, 8.2, 1.80, 7)
	_append_cone(st, 6.8, 9.8, 1.15, 7)

	st.generate_normals()
	return st.commit()


func _build_birch_trunk_mesh() -> ArrayMesh:
	return _build_grounded_cylinder(0.19, 0.09, 6.8, 6)


func _build_birch_canopy_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_append_diamond_crown(st, Vector3(0.0, 6.6, 0.0), 1.9, 2.4)
	_append_diamond_crown(st, Vector3(0.65, 5.7, 0.45), 1.3, 1.6)
	_append_diamond_crown(st, Vector3(-0.6, 5.9, -0.4), 1.2, 1.5)

	st.generate_normals()
	return st.commit()


func _build_rock_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Angular faceted low-poly boulder/stone (8-sided irregular octahedron-like rock)
	var top: Vector3 = Vector3(0.08, 0.92, -0.06)
	var bottom: Vector3 = Vector3(0.0, -0.45, 0.0)
	var ring: Array[Vector3] = [
		Vector3(1.0, 0.12, 0.0),
		Vector3(0.68, 0.25, 0.72),
		Vector3(-0.08, 0.05, 0.96),
		Vector3(-0.78, 0.22, 0.62),
		Vector3(-0.98, 0.10, -0.15),
		Vector3(-0.62, 0.28, -0.78),
		Vector3(0.15, 0.08, -0.92),
		Vector3(0.76, 0.20, -0.60),
	]

	var n: int = ring.size()
	for i: int in range(n):
		var p0: Vector3 = ring[i]
		var p1: Vector3 = ring[(i + 1) % n]
		_add_tri(st, top, p1, p0)
		_add_tri(st, bottom, p0, p1)

	st.generate_normals()
	return st.commit()


func _build_bush_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_diamond_crown(st, Vector3(0.0, 0.45, 0.0), 0.95, 0.75)
	_append_diamond_crown(st, Vector3(0.45, 0.32, 0.28), 0.65, 0.55)
	_append_diamond_crown(st, Vector3(-0.42, 0.30, -0.25), 0.60, 0.50)
	st.generate_normals()
	return st.commit()


func _build_stump_mesh() -> ArrayMesh:
	return _build_grounded_cylinder(0.28, 0.22, 0.58, 7)


func _build_grounded_cylinder(bottom_r: float, top_r: float, height: float, sides: int) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top_center: Vector3 = Vector3(0.0, height, 0.0)
	for i: int in range(sides):
		var a0: float = float(i) * TAU / float(sides)
		var a1: float = float(i + 1) * TAU / float(sides)
		var c0: float = cos(a0)
		var s0: float = sin(a0)
		var c1: float = cos(a1)
		var s1: float = sin(a1)
		var b0: Vector3 = Vector3(c0 * bottom_r, 0.0, s0 * bottom_r)
		var b1: Vector3 = Vector3(c1 * bottom_r, 0.0, s1 * bottom_r)
		var t0: Vector3 = Vector3(c0 * top_r, height, s0 * top_r)
		var t1: Vector3 = Vector3(c1 * top_r, height, s1 * top_r)
		_add_tri(st, b0, t1, b1)
		_add_tri(st, b0, t0, t1)
		_add_tri(st, top_center, t1, t0)
	st.generate_normals()
	return st.commit()


func _append_cone(st: SurfaceTool, base_y: float, tip_y: float, radius: float, sides: int) -> void:
	var tip: Vector3 = Vector3(0.0, tip_y, 0.0)
	var center: Vector3 = Vector3(0.0, base_y, 0.0)
	for i: int in range(sides):
		var a0: float = float(i) * TAU / float(sides)
		var a1: float = float(i + 1) * TAU / float(sides)
		var p0: Vector3 = Vector3(cos(a0) * radius, base_y, sin(a0) * radius)
		var p1: Vector3 = Vector3(cos(a1) * radius, base_y, sin(a1) * radius)
		_add_tri(st, tip, p1, p0)
		_add_tri(st, center, p0, p1)


func _append_diamond_crown(st: SurfaceTool, center: Vector3, radius: float, height: float) -> void:
	var sides: int = 6
	var half_h: float = height * 0.5
	var top: Vector3 = center + Vector3(0.0, half_h, 0.0)
	var bot: Vector3 = center + Vector3(0.0, -half_h, 0.0)
	for i: int in range(sides):
		var a0: float = float(i) * TAU / float(sides)
		var a1: float = float(i + 1) * TAU / float(sides)
		var p0: Vector3 = center + Vector3(cos(a0) * radius, 0.0, sin(a0) * radius)
		var p1: Vector3 = center + Vector3(cos(a1) * radius, 0.0, sin(a1) * radius)
		_add_tri(st, top, p1, p0)
		_add_tri(st, bot, p0, p1)


func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.set_uv(Vector2(a.x * 0.25, a.z * 0.25))
	st.add_vertex(a)
	st.set_uv(Vector2(b.x * 0.25, b.z * 0.25))
	st.add_vertex(b)
	st.set_uv(Vector2(c.x * 0.25, c.z * 0.25))
	st.add_vertex(c)


func _create_hill_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_EARTH
	mat.albedo_color = Color(0.58, 0.64, 0.50, 1.0)
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


func _create_pine_bark_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_LOGS
	mat.albedo_color = Color(0.62, 0.52, 0.42, 1.0)
	mat.roughness = 0.96
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


func _create_pine_foliage_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.27, 0.15, 1.0)
	mat.roughness = 0.95
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


func _create_birch_bark_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.76, 0.75, 0.70, 1.0)
	mat.roughness = 0.92
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


func _create_birch_foliage_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.32, 0.42, 0.20, 1.0)
	mat.roughness = 0.94
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


func _create_boulder_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.42, 0.43, 0.40, 1.0)
	mat.roughness = 0.96
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


func _create_pebble_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.48, 0.46, 0.42, 1.0)
	mat.roughness = 0.98
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


func _create_bush_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.24, 0.34, 0.18, 1.0)
	mat.roughness = 0.96
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat
