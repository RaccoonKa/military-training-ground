class_name EnvironmentProps3D
extends Node3D

const TEX_BARK_PINE: Texture2D = preload("res://assets/textures/bark_pine.png")
const TEX_BARK_BIRCH: Texture2D = preload("res://assets/textures/bark_birch.png")
const TEX_FOLIAGE_SPRUCE: Texture2D = preload("res://assets/textures/foliage_spruce.png")
const TEX_FOLIAGE_BIRCH: Texture2D = preload("res://assets/textures/foliage_birch.png")
const TEX_ROCK_MOSSY: Texture2D = preload("res://assets/textures/rock_mossy.png")

const RANDOM_SEED: int = 421945
const PINE_COUNT: int = 125
const BIRCH_COUNT: int = 42
const BOULDER_COUNT: int = 60
const PEBBLE_COUNT: int = 210
const BUSH_COUNT: int = 75
const STUMP_COUNT: int = 28

var _total_prop_instances: int = 0


func rebuild_environment(
	map_size_xz: Vector2,
	trench_pos_xz: Vector2,
	blocked_points: Array[Vector2],
	terrain_field: TerrainField3D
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

	var pine_transforms: Array[Transform3D] = _generate_tree_transforms(rng, PINE_COUNT, map_size_xz, world_trench, blocked_points, terrain_field, 12.0)
	var birch_transforms: Array[Transform3D] = _generate_tree_transforms(rng, BIRCH_COUNT, map_size_xz, world_trench, blocked_points, terrain_field, 13.0)
	var boulder_transforms: Array[Transform3D] = _generate_rock_transforms(rng, BOULDER_COUNT, map_size_xz, world_trench, blocked_points, terrain_field, 7.5, 0.85, 2.2)
	var pebble_transforms: Array[Transform3D] = _generate_rock_transforms(rng, PEBBLE_COUNT, map_size_xz, world_trench, blocked_points, terrain_field, 4.2, 0.16, 0.48)
	var bush_transforms: Array[Transform3D] = _generate_bush_transforms(rng, BUSH_COUNT, map_size_xz, world_trench, blocked_points, terrain_field)
	var stump_transforms: Array[Transform3D] = _generate_stump_transforms(rng, STUMP_COUNT, map_size_xz, world_trench, blocked_points, terrain_field)

	_spawn_multimesh("PineTrunksMultiMesh", _build_pine_trunk_mesh(), _create_pine_bark_material(), pine_transforms)
	_spawn_multimesh("PineCanopiesMultiMesh", _build_spruce_boughs_mesh(), _create_spruce_foliage_material(), pine_transforms)
	_spawn_multimesh("BirchTrunksMultiMesh", _build_birch_trunk_mesh(), _create_birch_bark_material(), birch_transforms)
	_spawn_multimesh("BirchCanopiesMultiMesh", _build_birch_canopy_mesh(), _create_birch_foliage_material(), birch_transforms)
	_spawn_multimesh("BouldersMultiMesh", _build_organic_rock_mesh(), _create_boulder_material(), boulder_transforms)
	_spawn_multimesh("PebblesMultiMesh", _build_organic_rock_mesh(), _create_pebble_material(), pebble_transforms)
	_spawn_multimesh("BushesMultiMesh", _build_bush_cards_mesh(), _create_bush_foliage_material(), bush_transforms)
	_spawn_multimesh("StumpsMultiMesh", _build_stump_mesh(), _create_pine_bark_material(), stump_transforms)

	_total_prop_instances = (
		pine_transforms.size()
		+ birch_transforms.size()
		+ boulder_transforms.size()
		+ pebble_transforms.size()
		+ bush_transforms.size()
		+ stump_transforms.size()
	)


func get_total_prop_instances() -> int:
	return _total_prop_instances


func _sample_ground_y(terrain_field: TerrainField3D, pos: Vector2) -> float:
	if terrain_field != null:
		return terrain_field.get_terrain_height(pos.x, pos.y)
	return 0.0


func _generate_tree_transforms(
	rng: RandomNumberGenerator,
	target_count: int,
	map_size: Vector2,
	world_trench: PackedVector2Array,
	blocked_points: Array[Vector2],
	terrain_field: TerrainField3D,
	trench_clearance: float
) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	var attempts: int = 0

	while result.size() < target_count and attempts < target_count * 22:
		attempts += 1
		var pos: Vector2 = _sample_perimeter_or_flank_point(rng, map_size, 5.0, 0.84)
		if not _is_clear(pos, world_trench, trench_clearance, blocked_points, 8.5):
			continue
		# Keep open firing sector directly between trench and obstacles clear for visibility
		if pos.x > map_size.x * 0.25 and pos.x < map_size.x * 0.75 and pos.y > map_size.y * 0.28 and pos.y < map_size.y * 0.84:
			if rng.randf() < 0.90:
				continue

		var ground_y: float = _sample_ground_y(terrain_field, pos)
		var scale_xz: float = rng.randf_range(0.85, 1.38)
		var scale_y: float = rng.randf_range(0.85, 1.45)
		var yaw: float = rng.randf_range(0.0, TAU)
		var tilt_x: float = rng.randf_range(-0.045, 0.045)
		var tilt_z: float = rng.randf_range(-0.045, 0.045)
		var basis: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt_x) * Basis(Vector3.FORWARD, tilt_z)
		basis = basis.scaled(Vector3(scale_xz, scale_y, scale_xz))
		result.append(Transform3D(basis, Vector3(pos.x, ground_y - 0.15, pos.y)))

	return result


func _generate_rock_transforms(
	rng: RandomNumberGenerator,
	target_count: int,
	map_size: Vector2,
	world_trench: PackedVector2Array,
	blocked_points: Array[Vector2],
	terrain_field: TerrainField3D,
	trench_clearance: float,
	min_scale: float,
	max_scale: float
) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	var attempts: int = 0

	while result.size() < target_count and attempts < target_count * 12:
		attempts += 1
		var pos: Vector2 = Vector2(
			rng.randf_range(6.0, map_size.x - 6.0),
			rng.randf_range(6.0, map_size.y - 6.0)
		)
		var entity_clearance: float = 5.0 if max_scale > 0.7 else 2.5
		if not _is_clear(pos, world_trench, trench_clearance, blocked_points, entity_clearance):
			continue

		var ground_y: float = _sample_ground_y(terrain_field, pos)
		var sx: float = rng.randf_range(min_scale, max_scale)
		var sy: float = rng.randf_range(min_scale * 0.55, max_scale * 0.78)
		var sz: float = rng.randf_range(min_scale, max_scale)
		var yaw: float = rng.randf_range(0.0, TAU)
		var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3(sx, sy, sz))
		result.append(Transform3D(basis, Vector3(pos.x, ground_y + sy * 0.15, pos.y)))

	return result


func _generate_bush_transforms(
	rng: RandomNumberGenerator,
	target_count: int,
	map_size: Vector2,
	world_trench: PackedVector2Array,
	blocked_points: Array[Vector2],
	terrain_field: TerrainField3D
) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	var attempts: int = 0

	while result.size() < target_count and attempts < target_count * 14:
		attempts += 1
		var pos: Vector2 = _sample_perimeter_or_flank_point(rng, map_size, 5.0, 0.72)
		if not _is_clear(pos, world_trench, 6.5, blocked_points, 4.5):
			continue

		var ground_y: float = _sample_ground_y(terrain_field, pos)
		var sx: float = rng.randf_range(0.9, 1.85)
		var sy: float = rng.randf_range(0.8, 1.45)
		var sz: float = rng.randf_range(0.9, 1.85)
		var yaw: float = rng.randf_range(0.0, TAU)
		var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3(sx, sy, sz))
		result.append(Transform3D(basis, Vector3(pos.x, ground_y - 0.05, pos.y)))

	return result


func _generate_stump_transforms(
	rng: RandomNumberGenerator,
	target_count: int,
	map_size: Vector2,
	world_trench: PackedVector2Array,
	blocked_points: Array[Vector2],
	terrain_field: TerrainField3D
) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	var attempts: int = 0

	while result.size() < target_count and attempts < target_count * 14:
		attempts += 1
		var pos: Vector2 = Vector2(
			rng.randf_range(10.0, map_size.x - 10.0),
			rng.randf_range(10.0, map_size.y - 10.0)
		)
		if not _is_clear(pos, world_trench, 5.2, blocked_points, 4.5):
			continue

		var ground_y: float = _sample_ground_y(terrain_field, pos)
		var s_xz: float = rng.randf_range(0.8, 1.4)
		var s_y: float = rng.randf_range(0.7, 1.35)
		var yaw: float = rng.randf_range(0.0, TAU)
		var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3(s_xz, s_y, s_xz))
		result.append(Transform3D(basis, Vector3(pos.x, ground_y - 0.05, pos.y)))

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
		0: # Left forest flank & foothills
			return Vector2(rng.randf_range(margin, map_size.x * 0.27), rng.randf_range(margin, map_size.y - margin))
		1: # Right forest flank & foothills
			return Vector2(rng.randf_range(map_size.x * 0.73, map_size.x - margin), rng.randf_range(margin, map_size.y - margin))
		2: # Northern enemy forest edge
			return Vector2(rng.randf_range(margin, map_size.x - margin), rng.randf_range(margin, map_size.y * 0.24))
		_: # Southern rear forest edge
			return Vector2(rng.randf_range(margin, map_size.x - margin), rng.randf_range(map_size.y * 0.84, map_size.y - margin))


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


func _build_pine_trunk_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Flared root base + gently curved organic pine trunk
	_append_tapered_segment(st, Vector3(0.0, 0.0, 0.0), Vector3(0.04, 1.4, 0.02), 0.36, 0.24, 7)
	_append_tapered_segment(st, Vector3(0.04, 1.4, 0.02), Vector3(0.10, 5.2, -0.04), 0.24, 0.16, 7)
	_append_tapered_segment(st, Vector3(0.10, 5.2, -0.04), Vector3(0.04, 9.2, 0.02), 0.16, 0.05, 6)
	st.generate_normals()
	return st.commit()


func _build_spruce_boughs_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 7 drooping layered textured evergreen bough umbrellas (using foliage_spruce.png!)
	var tiers: Array[Array] = [
		[2.3, 3.1, 0.95, 0.15],
		[3.5, 2.8, 0.85, 0.95],
		[4.7, 2.45, 0.78, 1.75],
		[5.9, 2.05, 0.70, 2.55],
		[7.0, 1.65, 0.62, 3.35],
		[8.0, 1.25, 0.55, 4.15],
		[9.0, 0.85, 0.45, 4.95],
	]
	for tier: Array in tiers:
		var y_center: float = float(tier[0])
		var radius: float = float(tier[1])
		var droop: float = float(tier[2])
		var rot_y: float = float(tier[3])
		_append_drooping_frond_umbrella(st, Vector3(0.05, y_center, 0.0), radius, droop, rot_y)

	# 2 vertical crossed needle cards in the upper crown for rich silhouette from low angles
	_append_foliage_card(st, Vector3(0.05, 6.2, 0.0), 3.6, 5.8, 0.2, 0.0)
	_append_foliage_card(st, Vector3(0.05, 6.2, 0.0), 3.6, 5.8, 1.77, 0.0)

	st.generate_normals()
	return st.commit()


func _build_birch_trunk_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Slender white-bark birch trunk with realistic forked upper branches
	_append_tapered_segment(st, Vector3(0.0, 0.0, 0.0), Vector3(-0.08, 2.6, 0.05), 0.22, 0.15, 6)
	_append_tapered_segment(st, Vector3(-0.08, 2.6, 0.05), Vector3(0.10, 5.6, -0.06), 0.15, 0.10, 6)
	_append_tapered_segment(st, Vector3(0.10, 5.6, -0.06), Vector3(-0.06, 8.2, 0.04), 0.10, 0.04, 5)
	# Side limbs
	_append_tapered_segment(st, Vector3(0.02, 4.5, -0.02), Vector3(1.15, 6.5, 0.55), 0.08, 0.03, 5)
	_append_tapered_segment(st, Vector3(0.04, 5.0, -0.04), Vector3(-1.05, 6.8, -0.50), 0.07, 0.03, 5)
	st.generate_normals()
	return st.commit()


func _build_birch_canopy_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 10 airy crossed & tilted birch-branch cards (foliage_birch.png) around the crown
	var cards: Array[Array] = [
		[Vector3(0.0, 7.6, 0.0), 3.6, 3.6, 0.0, 0.15],
		[Vector3(0.0, 7.6, 0.0), 3.6, 3.6, 1.57, -0.15],
		[Vector3(0.85, 6.5, 0.45), 3.1, 3.1, 0.65, 0.25],
		[Vector3(0.85, 6.5, 0.45), 3.1, 3.1, 2.22, -0.22],
		[Vector3(-0.85, 6.7, -0.45), 3.0, 3.0, 1.10, 0.20],
		[Vector3(-0.85, 6.7, -0.45), 3.0, 3.0, 2.67, -0.20],
		[Vector3(-0.55, 5.5, 0.75), 2.7, 2.7, 0.40, 0.30],
		[Vector3(0.60, 5.4, -0.75), 2.7, 2.7, 1.95, 0.30],
		[Vector3(0.0, 8.2, 0.0), 3.2, 3.2, 0.78, 1.10], # angled top cap for RTS view
		[Vector3(0.0, 6.3, 0.0), 3.4, 3.4, 2.35, 1.20], # angled mid layer for RTS view
	]
	for card: Array in cards:
		_append_foliage_card(
			st,
			card[0] as Vector3,
			float(card[1]),
			float(card[2]),
			float(card[3]),
			float(card[4])
		)

	st.generate_normals()
	return st.commit()


func _build_bush_cards_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_foliage_card(st, Vector3(0.0, 0.72, 0.0), 1.8, 1.5, 0.0, 0.18)
	_append_foliage_card(st, Vector3(0.0, 0.72, 0.0), 1.8, 1.5, 1.05, -0.18)
	_append_foliage_card(st, Vector3(0.0, 0.72, 0.0), 1.8, 1.5, 2.10, 0.15)
	_append_foliage_card(st, Vector3(0.0, 0.80, 0.0), 1.7, 1.7, 0.50, 1.15)
	st.generate_normals()
	return st.commit()


func _build_organic_rock_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Subdivided noise-perturbed boulder with irregular craggy faces
	var lat_steps: int = 4
	var lon_steps: int = 8
	var ring_verts: Array[Array] = []

	for ilat: int in range(lat_steps + 1):
		var v: float = float(ilat) / float(lat_steps)
		var phi: float = v * PI
		var row: Array[Vector3] = []
		for ilon: int in range(lon_steps):
			var u: float = float(ilon) / float(lon_steps)
			var theta: float = u * TAU
			var dir: Vector3 = Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
			# Deterministic craggy rock perturbation
			var n: float = (
				1.0
				+ 0.22 * sin(dir.x * 4.3 + dir.z * 2.9)
				+ 0.16 * cos(dir.y * 5.1 - dir.x * 3.7)
				+ 0.10 * sin(dir.z * 6.7 + dir.y * 4.1)
			)
			var pt: Vector3 = dir * n
			if pt.y < -0.35:
				pt.y = -0.35
			row.append(pt)
		ring_verts.append(row)

	for ilat: int in range(lat_steps):
		var r0: Array = ring_verts[ilat]
		var r1: Array = ring_verts[ilat + 1]
		for ilon: int in range(lon_steps):
			var next_lon: int = (ilon + 1) % lon_steps
			var p00: Vector3 = r0[ilon] as Vector3
			var p01: Vector3 = r0[next_lon] as Vector3
			var p10: Vector3 = r1[ilon] as Vector3
			var p11: Vector3 = r1[next_lon] as Vector3
			_add_tri_auto_uv(st, p00, p10, p11)
			_add_tri_auto_uv(st, p00, p11, p01)

	st.generate_normals()
	return st.commit()


func _build_stump_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_tapered_segment(st, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.62, 0.0), 0.34, 0.22, 7)
	st.generate_normals()
	return st.commit()


func _append_drooping_frond_umbrella(
	st: SurfaceTool,
	center: Vector3,
	radius: float,
	droop: float,
	rot_y: float
) -> void:
	# 8-slice tented/drooping umbrella mapped directly to the radial spruce_foliage_sprite
	var sides: int = 8
	var tip: Vector3 = center + Vector3(0.0, droop * 0.45, 0.0)
	var uv_center: Vector2 = Vector2(0.5, 0.5)

	for i: int in range(sides):
		var a0: float = rot_y + float(i) * TAU / float(sides)
		var a1: float = rot_y + float(i + 1) * TAU / float(sides)
		var p0: Vector3 = center + Vector3(cos(a0) * radius, -droop, sin(a0) * radius)
		var p1: Vector3 = center + Vector3(cos(a1) * radius, -droop, sin(a1) * radius)

		var u0: float = float(i) * TAU / float(sides)
		var u1: float = float(i + 1) * TAU / float(sides)
		var uv0: Vector2 = Vector2(0.5 + cos(u0) * 0.48, 0.5 + sin(u0) * 0.48)
		var uv1: Vector2 = Vector2(0.5 + cos(u1) * 0.48, 0.5 + sin(u1) * 0.48)

		_add_tri_uv(st, tip, p1, p0, uv_center, uv1, uv0)


func _append_foliage_card(
	st: SurfaceTool,
	center: Vector3,
	width: float,
	height: float,
	yaw: float,
	pitch: float
) -> void:
	var basis: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var hw: float = width * 0.5
	var hh: float = height * 0.5

	var v0: Vector3 = center + basis * Vector3(-hw, -hh, 0.0)
	var v1: Vector3 = center + basis * Vector3(hw, -hh, 0.0)
	var v2: Vector3 = center + basis * Vector3(hw, hh, 0.0)
	var v3: Vector3 = center + basis * Vector3(-hw, hh, 0.0)

	_add_tri_uv(st, v0, v1, v2, Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0))
	_add_tri_uv(st, v0, v2, v3, Vector2(0.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 0.0))


func _append_tapered_segment(
	st: SurfaceTool,
	start: Vector3,
	end: Vector3,
	bottom_r: float,
	top_r: float,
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
		var dir0: Vector3 = tangent * cos(a0) + bitangent * sin(a0)
		var dir1: Vector3 = tangent * cos(a1) + bitangent * sin(a1)

		var b0: Vector3 = start + dir0 * bottom_r
		var b1: Vector3 = start + dir1 * bottom_r
		var t0: Vector3 = end + dir0 * top_r
		var t1: Vector3 = end + dir1 * top_r

		var u0: float = float(i) / float(sides)
		var u1: float = float(i + 1) / float(sides)
		var v_top: float = length * 0.45

		_add_tri_uv(st, b0, t1, b1, Vector2(u0, 0.0), Vector2(u1, v_top), Vector2(u1, 0.0))
		_add_tri_uv(st, b0, t0, t1, Vector2(u0, 0.0), Vector2(u0, v_top), Vector2(u1, v_top))
		_add_tri_uv(st, end, t1, t0, Vector2(0.5, 0.5), Vector2(u1, 0.5), Vector2(u0, 0.5))


func _add_tri_uv(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	uv_a: Vector2,
	uv_b: Vector2,
	uv_c: Vector2
) -> void:
	st.set_uv(uv_a)
	st.add_vertex(a)
	st.set_uv(uv_b)
	st.add_vertex(b)
	st.set_uv(uv_c)
	st.add_vertex(c)


func _add_tri_auto_uv(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	_add_tri_uv(
		st,
		a,
		b,
		c,
		Vector2(a.x * 0.5 + a.y * 0.3, a.z * 0.5 + a.y * 0.3),
		Vector2(b.x * 0.5 + b.y * 0.3, b.z * 0.5 + b.y * 0.3),
		Vector2(c.x * 0.5 + c.y * 0.3, c.z * 0.5 + c.y * 0.3)
	)


func _create_pine_bark_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_BARK_PINE
	mat.roughness = 0.96
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


func _create_spruce_foliage_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_FOLIAGE_SPRUCE
	mat.albedo_color = Color(0.60, 0.74, 0.54, 1.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.55
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.96
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


func _create_birch_bark_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_BARK_BIRCH
	mat.roughness = 0.92
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


func _create_birch_foliage_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_FOLIAGE_BIRCH
	mat.albedo_color = Color(0.84, 0.90, 0.72, 1.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.52
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.94
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


func _create_bush_foliage_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_FOLIAGE_BIRCH
	mat.albedo_color = Color(0.76, 0.84, 0.68, 1.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.40
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.95
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


func _create_boulder_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_ROCK_MOSSY
	mat.roughness = 0.96
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


func _create_pebble_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_ROCK_MOSSY
	mat.albedo_color = Color(0.86, 0.84, 0.80, 1.0)
	mat.roughness = 0.98
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat
