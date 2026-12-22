class_name EnvironmentProps3D
extends Node3D

const TEX_BARK_PINE: Texture2D = preload("res://assets/textures/bark_pine.png")
const TEX_BARK_BIRCH: Texture2D = preload("res://assets/textures/bark_birch.png")
const TEX_FOLIAGE_SPRUCE: Texture2D = preload("res://assets/textures/foliage_spruce.png")
const TEX_FOLIAGE_BIRCH: Texture2D = preload("res://assets/textures/foliage_birch.png")
const TEX_FOLIAGE_BUSH: Texture2D = preload("res://assets/textures/foliage_bush.png")
const TEX_ROCK_MOSSY: Texture2D = preload("res://assets/textures/rock_mossy.png")
const TEX_RUIN_BRICK: Texture2D = preload("res://assets/textures/ruin_brick_wall.png")
const TEX_RUIN_RUBBLE: Texture2D = preload("res://assets/textures/ruin_concrete_rubble.png")
const TEX_TRENCH_LOGS: Texture2D = preload("res://assets/textures/trench_logs.png")

const RANDOM_SEED: int = 421945
const PINE_COUNT: int = 340
const BIRCH_COUNT: int = 165
const BUSH_COUNT: int = 290
const SHRUB_COUNT: int = 210
const GRASS_TUFT_COUNT: int = 440
const BOULDER_COUNT: int = 75
const PEBBLE_COUNT: int = 240
const STUMP_COUNT: int = 48
const FALLEN_LOG_COUNT: int = 28

const MOUNTAIN_PINE_COUNT: int = 340
const MOUNTAIN_BIRCH_COUNT: int = 125
const MOUNTAIN_BUSH_COUNT: int = 130
const MOUNTAIN_SHRUB_COUNT: int = 240
const MOUNTAIN_BOULDER_COUNT: int = 95

var _total_prop_instances: int = 0
var _ruin_count: int = 0
var _mountain_flora_count: int = 0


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
	_ruin_count = 0
	_mountain_flora_count = 0

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = RANDOM_SEED

	var trench_poly: PackedVector2Array = TrenchGeometry.get_centerline_points()
	var world_trench: PackedVector2Array = PackedVector2Array()
	world_trench.resize(trench_poly.size())
	for i: int in range(trench_poly.size()):
		world_trench[i] = trench_pos_xz + trench_poly[i]

	# 1. Build ruined buildings first so trees & boulders stay outside their footprints
	var ruin_zones: Array[Dictionary] = _build_ruined_buildings(
		map_size_xz,
		world_trench,
		blocked_points,
		terrain_field
	)
	_ruin_count = ruin_zones.size()

	# 2. Generate dense, multi-layered forest & valley vegetation
	var pine_transforms: Array[Transform3D] = _generate_tree_transforms(
		rng, PINE_COUNT, map_size_xz, world_trench, blocked_points, ruin_zones, terrain_field, 11.0
	)
	var birch_transforms: Array[Transform3D] = _generate_tree_transforms(
		rng, BIRCH_COUNT, map_size_xz, world_trench, blocked_points, ruin_zones, terrain_field, 11.5
	)
	var bush_transforms: Array[Transform3D] = _generate_bush_transforms(
		rng, BUSH_COUNT, map_size_xz, world_trench, blocked_points, ruin_zones, terrain_field, 1.0, 2.05, 0.85, 1.55
	)
	var shrub_transforms: Array[Transform3D] = _generate_bush_transforms(
		rng, SHRUB_COUNT, map_size_xz, world_trench, blocked_points, ruin_zones, terrain_field, 0.85, 1.65, 0.55, 1.05
	)
	var grass_transforms: Array[Transform3D] = _generate_grass_transforms(
		rng, GRASS_TUFT_COUNT, map_size_xz, world_trench, blocked_points, ruin_zones, terrain_field
	)
	var boulder_transforms: Array[Transform3D] = _generate_rock_transforms(
		rng, BOULDER_COUNT, map_size_xz, world_trench, blocked_points, ruin_zones, terrain_field, 7.5, 0.85, 2.25
	)
	var pebble_transforms: Array[Transform3D] = _generate_rock_transforms(
		rng, PEBBLE_COUNT, map_size_xz, world_trench, blocked_points, ruin_zones, terrain_field, 4.2, 0.16, 0.48
	)
	var stump_transforms: Array[Transform3D] = _generate_stump_transforms(
		rng, STUMP_COUNT, map_size_xz, world_trench, blocked_points, ruin_zones, terrain_field
	)
	var log_transforms: Array[Transform3D] = _generate_fallen_log_transforms(
		rng, FALLEN_LOG_COUNT, map_size_xz, world_trench, blocked_points, ruin_zones, terrain_field
	)

	# 3. Populate mountain foothills and slopes up to timberline (0 extra draw calls!)
	if map_size_xz.x >= 160.0 and terrain_field != null:
		var m_pines: Array[Transform3D] = _generate_mountain_tree_transforms(rng, MOUNTAIN_PINE_COUNT, map_size_xz, terrain_field, 1.5, 25.5, 0.72)
		var m_birches: Array[Transform3D] = _generate_mountain_tree_transforms(rng, MOUNTAIN_BIRCH_COUNT, map_size_xz, terrain_field, 1.2, 16.5, 0.58)
		var m_bushes: Array[Transform3D] = _generate_mountain_bush_transforms(rng, MOUNTAIN_BUSH_COUNT, map_size_xz, terrain_field, 1.0, 15.5, 0.95, 1.95, 0.80, 1.45)
		var m_shrubs: Array[Transform3D] = _generate_mountain_bush_transforms(rng, MOUNTAIN_SHRUB_COUNT, map_size_xz, terrain_field, 1.2, 29.0, 0.85, 1.75, 0.50, 1.05)
		var m_boulders: Array[Transform3D] = _generate_mountain_rock_transforms(rng, MOUNTAIN_BOULDER_COUNT, map_size_xz, terrain_field)
		pine_transforms.append_array(m_pines)
		birch_transforms.append_array(m_birches)
		bush_transforms.append_array(m_bushes)
		shrub_transforms.append_array(m_shrubs)
		boulder_transforms.append_array(m_boulders)
		_mountain_flora_count = m_pines.size() + m_birches.size() + m_bushes.size() + m_shrubs.size() + m_boulders.size()

	_spawn_multimesh("PineTrunksMultiMesh", _build_pine_trunk_mesh(), _create_pine_bark_material(), pine_transforms)
	_spawn_multimesh("PineCanopiesMultiMesh", _build_spruce_boughs_mesh(), _create_spruce_foliage_material(), pine_transforms)
	_spawn_multimesh("BirchTrunksMultiMesh", _build_birch_trunk_mesh(), _create_birch_bark_material(), birch_transforms)
	_spawn_multimesh("BirchCanopiesMultiMesh", _build_birch_canopy_mesh(), _create_birch_foliage_material(), birch_transforms)
	_spawn_multimesh("BushesMultiMesh", _build_bush_cards_mesh(), _create_hazel_bush_material(), bush_transforms)
	_spawn_multimesh("EvergreenShrubsMultiMesh", _build_low_shrub_mesh(), _create_shrub_foliage_material(), shrub_transforms)
	_spawn_multimesh("GrassTuftsMultiMesh", _build_grass_tuft_mesh(), _create_grass_tuft_material(), grass_transforms)
	_spawn_multimesh("BouldersMultiMesh", _build_organic_rock_mesh(), _create_boulder_material(), boulder_transforms)
	_spawn_multimesh("PebblesMultiMesh", _build_organic_rock_mesh(), _create_pebble_material(), pebble_transforms)
	_spawn_multimesh("StumpsMultiMesh", _build_stump_mesh(), _create_pine_bark_material(), stump_transforms)
	_spawn_multimesh("FallenLogsMultiMesh", _build_fallen_log_mesh(), _create_fallen_log_material(), log_transforms)

	# 4. Single-draw-call contact shadows under trees, bushes, boulders, and ruined buildings
	var shadow_transforms: Array[Transform3D] = _build_prop_contact_shadow_transforms(
		pine_transforms,
		birch_transforms,
		bush_transforms,
		boulder_transforms,
		ruin_zones,
		terrain_field
	)
	_spawn_multimesh(
		"PropContactShadowsMultiMesh",
		ContactShadow3D.get_shadow_mesh(),
		ContactShadow3D.get_shadow_material(),
		shadow_transforms
	)

	_total_prop_instances = (
		pine_transforms.size()
		+ birch_transforms.size()
		+ bush_transforms.size()
		+ shrub_transforms.size()
		+ grass_transforms.size()
		+ boulder_transforms.size()
		+ pebble_transforms.size()
		+ stump_transforms.size()
		+ log_transforms.size()
		+ _ruin_count
	)


func get_total_prop_instances() -> int:
	return _total_prop_instances


func _build_prop_contact_shadow_transforms(
	pines: Array[Transform3D],
	birches: Array[Transform3D],
	bushes: Array[Transform3D],
	boulders: Array[Transform3D],
	ruin_zones: Array[Dictionary],
	terrain_field: TerrainField3D
) -> Array[Transform3D]:
	var shadows: Array[Transform3D] = []
	# Slight directional shift away from SunLight (sun comes from +X/+Z -> cast shadow toward -X/-Z)
	var sun_cast_dir: Vector2 = Vector2(-0.48, -0.58)

	for xf: Transform3D in pines:
		var s: float = xf.basis.get_scale().x
		var diam: float = 5.4 * s
		shadows.append(_make_ground_shadow_transform(xf.origin, sun_cast_dir * (1.25 * s), diam, diam * 1.18, terrain_field))

	for xf: Transform3D in birches:
		var s: float = xf.basis.get_scale().x
		var diam: float = 4.6 * s
		shadows.append(_make_ground_shadow_transform(xf.origin, sun_cast_dir * (1.15 * s), diam, diam * 1.16, terrain_field))

	for xf: Transform3D in bushes:
		var s: float = xf.basis.get_scale().x
		var diam: float = 2.6 * s
		shadows.append(_make_ground_shadow_transform(xf.origin, sun_cast_dir * (0.45 * s), diam, diam * 1.12, terrain_field))

	for xf: Transform3D in boulders:
		var s: float = xf.basis.get_scale().x
		var diam: float = 2.5 * s
		shadows.append(_make_ground_shadow_transform(xf.origin, sun_cast_dir * (0.35 * s), diam, diam * 1.10, terrain_field))

	for rz: Dictionary in ruin_zones:
		var c: Vector2 = rz["pos"] as Vector2
		var r: float = float(rz["radius"])
		var ground_y: float = terrain_field.sample_mesh_surface_y(c.x, c.y) if terrain_field != null else 0.0
		var diam: float = r * 2.25
		shadows.append(_make_ground_shadow_transform(Vector3(c.x, ground_y, c.y), sun_cast_dir * 1.1, diam, diam * 1.12, terrain_field))

	return shadows


func _make_ground_shadow_transform(
	base_origin: Vector3,
	offset_xz: Vector2,
	width_x: float,
	length_z: float,
	terrain_field: TerrainField3D
) -> Transform3D:
	var sx: float = base_origin.x + offset_xz.x
	var sz: float = base_origin.z + offset_xz.y
	var sy: float = terrain_field.sample_mesh_surface_y(sx, sz) if terrain_field != null else base_origin.y
	var up: Vector3 = Vector3.UP
	if terrain_field != null:
		var eps: float = 1.2
		var hx: float = terrain_field.sample_mesh_surface_y(sx + eps, sz) - terrain_field.sample_mesh_surface_y(sx - eps, sz)
		var hz: float = terrain_field.sample_mesh_surface_y(sx, sz + eps) - terrain_field.sample_mesh_surface_y(sx, sz - eps)
		up = Vector3(-hx, 2.0 * eps, -hz).normalized()
	var right: Vector3 = Vector3(1.0, 0.0, 0.0)
	var fwd: Vector3 = right.cross(up).normalized()
	right = up.cross(fwd).normalized()
	var basis: Basis = Basis(right * width_x, up, fwd * length_z)
	return Transform3D(basis, Vector3(sx, sy + 0.06, sz))


func get_ruin_count() -> int:
	return _ruin_count


func get_mountain_flora_count() -> int:
	return _mountain_flora_count


func _sample_ground_y(terrain_field: TerrainField3D, pos: Vector2) -> float:
	if terrain_field != null:
		return terrain_field.sample_mesh_surface_y(pos.x, pos.y)
	return 0.0


func _sample_min_footprint_y(terrain_field: TerrainField3D, pos: Vector2, radius: float) -> float:
	var min_y: float = _sample_ground_y(terrain_field, pos)
	if radius <= 0.0 or terrain_field == null:
		return min_y
	min_y = minf(min_y, _sample_ground_y(terrain_field, pos + Vector2(radius, 0.0)))
	min_y = minf(min_y, _sample_ground_y(terrain_field, pos + Vector2(-radius, 0.0)))
	min_y = minf(min_y, _sample_ground_y(terrain_field, pos + Vector2(0.0, radius)))
	min_y = minf(min_y, _sample_ground_y(terrain_field, pos + Vector2(0.0, -radius)))
	return min_y


# =============================================================================
# Ruined Buildings (Combined Static Meshes — 3 draw calls total)
# =============================================================================

func _build_ruined_buildings(
	map_size: Vector2,
	world_trench: PackedVector2Array,
	blocked_points: Array[Vector2],
	terrain_field: TerrainField3D
) -> Array[Dictionary]:
	var placed_zones: Array[Dictionary] = []
	if map_size.x < 160.0 or map_size.y < 160.0:
		return placed_zones

	var specs: Array[Dictionary] = [
		{
			"pos": Vector2(map_size.x * 0.34, map_size.y * 0.45),
			"size": Vector2(14.0, 9.5),
			"yaw": 0.22,
			"style": 3, # 2-story ruined brick residential/admin building
		},
		{
			"pos": Vector2(map_size.x * 0.74, map_size.y * 0.39),
			"size": Vector2(13.5, 9.2),
			"yaw": -0.36,
			"style": 3, # 2-story ruined brick house on right-mid flank
		},
		{
			"pos": Vector2(map_size.x * 0.63, map_size.y * 0.24),
			"size": Vector2(10.5, 9.0),
			"yaw": -0.58,
			"style": 4, # 2-story ruined command/observation building
		},
		{
			"pos": Vector2(map_size.x * 0.21, map_size.y * 0.41),
			"size": Vector2(11.5, 8.5),
			"yaw": 0.35,
			"style": 0, # 1-story ruined farmhouse with windows & beams
		},
		{
			"pos": Vector2(map_size.x * 0.30, map_size.y * 0.25),
			"size": Vector2(12.2, 8.2),
			"yaw": 0.14,
			"style": 1, # 1-story breached depot / warehouse
		},
		{
			"pos": Vector2(map_size.x * 0.81, map_size.y * 0.56),
			"size": Vector2(9.2, 7.6),
			"yaw": -0.64,
			"style": 2, # Compact ruined brick outpost
		},
		{
			"pos": Vector2(map_size.x * 0.19, map_size.y * 0.61),
			"size": Vector2(8.4, 6.8),
			"yaw": 0.48,
			"style": 2, # Flanking broken stone/brick shed
		},
	]

	var st_brick: SurfaceTool = SurfaceTool.new()
	st_brick.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_rubble: SurfaceTool = SurfaceTool.new()
	st_rubble.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_wood: SurfaceTool = SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)

	for spec: Dictionary in specs:
		var pos: Vector2 = spec["pos"] as Vector2
		var b_size: Vector2 = spec["size"] as Vector2
		var yaw: float = float(spec["yaw"])
		var style: int = int(spec["style"])
		var clearance: float = maxf(b_size.x, b_size.y) * 0.60 + 5.0

		if not _is_clear(pos, world_trench, clearance + 6.0, blocked_points, clearance):
			continue

		var base_y: float = _sample_building_base_y(terrain_field, pos, b_size, yaw)
		var xform: Transform3D = Transform3D(Basis(Vector3.UP, yaw), Vector3(pos.x, base_y, pos.y))
		_append_ruined_building_geometry(st_brick, st_rubble, st_wood, xform, b_size, style, terrain_field, base_y)

		placed_zones.append({
			"pos": pos,
			"radius": maxf(b_size.x, b_size.y) * 0.58 + 2.5,
		})

	if placed_zones.is_empty():
		return placed_zones

	st_brick.generate_normals()
	st_rubble.generate_normals()
	st_wood.generate_normals()

	_spawn_static_mesh("RuinsBrickWallsMesh", st_brick.commit(), _create_ruin_brick_material())
	_spawn_static_mesh("RuinsConcreteRubbleMesh", st_rubble.commit(), _create_ruin_rubble_material())
	_spawn_static_mesh("RuinsWoodBeamsMesh", st_wood.commit(), _create_fallen_log_material())

	return placed_zones


func _sample_building_base_y(
	terrain_field: TerrainField3D,
	center_xz: Vector2,
	b_size: Vector2,
	yaw: float
) -> float:
	var hw: float = b_size.x * 0.5 + 0.6
	var hd: float = b_size.y * 0.5 + 0.6
	var c: float = cos(yaw)
	var s: float = sin(yaw)
	var min_y: float = 1e9
	for ix: int in [-1, 0, 1]:
		for iz: int in [-1, 0, 1]:
			var off: Vector2 = Vector2(float(ix) * hw, float(iz) * hd)
			var world_pt: Vector2 = center_xz + Vector2(off.x * c - off.y * s, off.x * s + off.y * c)
			min_y = minf(min_y, _sample_ground_y(terrain_field, world_pt))
	# Anchor building strictly to the lowest corner of its footprint so no wall or plinth ever floats!
	return min_y + 0.06


func _append_ruined_building_geometry(
	st_brick: SurfaceTool,
	st_rubble: SurfaceTool,
	st_wood: SurfaceTool,
	xform: Transform3D,
	b_size: Vector2,
	style: int,
	terrain_field: TerrainField3D,
	base_y: float
) -> void:
	var hw: float = b_size.x * 0.5
	var hd: float = b_size.y * 0.5
	var wt: float = 0.48 # Wall thickness

	# Deep concrete foundation plinth extending down -3.8m so every slope edge is solidly embedded
	_append_box_xform(st_rubble, xform, Vector3(0.0, -1.85, 0.0), Vector3(b_size.x + 0.8, 3.95, b_size.y + 0.8))

	if style == 0:
		# Style 0: Ruined rural brick house with window openings, doorway, and jagged broken roof gable
		# Back wall (-Z): mostly intact with two window cutouts
		_append_wall_with_window(st_brick, xform, Vector3(-hw * 0.5, 0.0, -hd), hw, 4.1, wt, 1.3, 1.2, 2.6, false)
		_append_wall_with_window(st_brick, xform, Vector3(hw * 0.5, 0.0, -hd), hw, 3.3, wt, 1.3, 1.1, 2.5, false)
		# Jagged broken gable crown on left half of back wall
		_append_box_xform(st_brick, xform, Vector3(-hw * 0.52, 4.35, -hd), Vector3(hw * 0.55, 0.75, wt))
		_append_box_xform(st_brick, xform, Vector3(-hw * 0.65, 4.85, -hd), Vector3(hw * 0.25, 0.55, wt))

		# Left wall (-X): tall near back corner, stepping down toward blown-out front
		_append_box_xform(st_brick, xform, Vector3(-hw, 2.0, -hd * 0.48), Vector3(wt, 4.0, hd * 1.05))
		_append_box_xform(st_brick, xform, Vector3(-hw, 1.25, hd * 0.42), Vector3(wt, 2.5, hd * 0.85))
		_append_box_xform(st_brick, xform, Vector3(-hw, 0.65, hd * 0.88), Vector3(wt, 1.3, hd * 0.25))

		# Right wall (+X): blown-out center breach, surviving rear & front pillars
		_append_box_xform(st_brick, xform, Vector3(hw, 1.65, -hd * 0.55), Vector3(wt, 3.3, hd * 0.90))
		_append_box_xform(st_brick, xform, Vector3(hw, 0.55, 0.0), Vector3(wt, 1.1, hd * 0.55))
		_append_box_xform(st_brick, xform, Vector3(hw, 1.15, hd * 0.65), Vector3(wt, 2.3, hd * 0.70))

		# Front wall (+Z): doorway gap in middle + low broken sill wall
		_append_box_xform(st_brick, xform, Vector3(-hw * 0.58, 1.45, hd), Vector3(hw * 0.84, 2.9, wt))
		_append_box_xform(st_brick, xform, Vector3(hw * 0.62, 1.10, hd), Vector3(hw * 0.76, 2.2, wt))

		# Interior partition stub
		_append_box_xform(st_brick, xform, Vector3(-0.6, 1.35, -hd * 0.35), Vector3(wt * 0.8, 2.7, hd * 0.9))

		# Collapsed charred timber rafters leaning into the ruin
		_append_tilted_beam(st_wood, xform, Vector3(-hw * 0.75, 3.6, -hd + 0.3), Vector3(-1.2, 0.45, 1.4), 0.24)
		_append_tilted_beam(st_wood, xform, Vector3(-hw * 0.25, 3.8, -hd + 0.3), Vector3(0.6, 0.55, 1.8), 0.22)
		_append_tilted_beam(st_wood, xform, Vector3(hw * 0.45, 2.8, -hd + 0.3), Vector3(hw * 0.75, 0.40, 0.8), 0.22)

		# Rubble piles & fallen concrete slab inside/outside
		_append_rubble_mound(st_rubble, xform, Vector3(hw * 0.45, 0.15, 0.2), Vector3(3.2, 1.15, 2.8), 0.3, terrain_field, base_y, false)
		_append_rubble_mound(st_rubble, xform, Vector3(hw + 1.3, 0.05, 0.4), Vector3(2.4, 0.80, 2.2), -0.4, terrain_field, base_y, true)
		_append_rubble_mound(st_rubble, xform, Vector3(-0.3, 0.12, hd + 1.1), Vector3(2.6, 0.72, 1.9), 0.6, terrain_field, base_y, true)
		_append_tilted_slab(st_rubble, xform, Vector3(-hw * 0.35, 1.25, -hd * 0.2), Vector3(3.8, 0.28, 3.2), Vector3(0.42, 0.12, -0.18))

	elif style == 1:
		# Style 1: Half-collapsed depot / warehouse with brick piers and fallen concrete roof slabs
		_append_wall_with_window(st_brick, xform, Vector3(-hw * 0.45, 0.0, -hd), hw * 1.1, 4.4, wt, 1.6, 1.4, 3.0, false)
		_append_box_xform(st_brick, xform, Vector3(hw * 0.62, 1.8, -hd), Vector3(hw * 0.76, 3.6, wt))
		_append_box_xform(st_brick, xform, Vector3(hw * 0.35, 0.7, -hd), Vector3(hw * 0.35, 1.4, wt))

		# Side walls with heavy brick buttress columns
		_append_box_xform(st_brick, xform, Vector3(-hw, 2.15, -hd * 0.32), Vector3(wt, 4.3, hd * 1.35))
		_append_box_xform(st_brick, xform, Vector3(-hw, 0.85, hd * 0.68), Vector3(wt, 1.7, hd * 0.65))
		_append_box_xform(st_brick, xform, Vector3(hw, 1.9, -hd * 0.50), Vector3(wt, 3.8, hd * 1.0))
		_append_box_xform(st_brick, xform, Vector3(hw, 1.2, hd * 0.58), Vector3(wt, 2.4, hd * 0.82))

		# Front corner pillars (wide blown-out vehicle bay opening in front)
		_append_box_xform(st_brick, xform, Vector3(-hw * 0.78, 1.55, hd), Vector3(hw * 0.46, 3.1, wt))
		_append_box_xform(st_brick, xform, Vector3(hw * 0.78, 1.35, hd), Vector3(hw * 0.46, 2.7, wt))

		# Fallen concrete roof slabs resting at dramatic angles
		_append_tilted_slab(st_rubble, xform, Vector3(-hw * 0.35, 1.7, -hd * 0.15), Vector3(5.2, 0.32, 3.6), Vector3(0.48, 0.08, 0.16))
		_append_tilted_slab(st_rubble, xform, Vector3(hw * 0.32, 0.95, hd * 0.15), Vector3(4.2, 0.30, 3.1), Vector3(-0.32, -0.25, -0.22))

		# Timber joists & rubble mounds
		_append_tilted_beam(st_wood, xform, Vector3(-hw + 0.3, 3.7, -hd * 0.2), Vector3(-0.8, 0.5, hd * 0.4), 0.26)
		_append_tilted_beam(st_wood, xform, Vector3(hw - 0.3, 3.2, -hd * 0.4), Vector3(1.1, 0.45, 0.5), 0.24)
		_append_rubble_mound(st_rubble, xform, Vector3(0.2, 0.18, -0.5), Vector3(4.0, 1.25, 3.2), 0.2, terrain_field, base_y, false)
		_append_rubble_mound(st_rubble, xform, Vector3(-hw - 1.1, 0.05, hd * 0.45), Vector3(2.6, 0.85, 2.4), 0.7, terrain_field, base_y, true)
		_append_rubble_mound(st_rubble, xform, Vector3(0.8, 0.08, hd + 1.4), Vector3(3.1, 0.78, 2.2), -0.5, terrain_field, base_y, true)

	elif style == 3:
		# Style 3: Ruined 2-story brick house (ground floor + broken 2nd-floor slab + upper windows)
		var f2_y: float = 3.45
		# Ground floor walls with windows & front entrance gap
		_append_wall_with_window(st_brick, xform, Vector3(-hw * 0.5, 0.0, -hd), hw, f2_y, wt, 1.4, 1.1, 2.5, false)
		_append_wall_with_window(st_brick, xform, Vector3(hw * 0.5, 0.0, -hd), hw, f2_y, wt, 1.4, 1.1, 2.5, false)
		_append_wall_with_window(st_brick, xform, Vector3(-hw, 0.0, 0.0), b_size.y, f2_y, wt, 1.5, 1.1, 2.5, true)
		_append_box_xform(st_brick, xform, Vector3(hw, f2_y * 0.5, -hd * 0.45), Vector3(wt, f2_y, hd * 1.1))
		_append_box_xform(st_brick, xform, Vector3(hw, 1.25, hd * 0.55), Vector3(wt, 2.5, hd * 0.90))
		_append_box_xform(st_brick, xform, Vector3(-hw * 0.55, f2_y * 0.5, hd), Vector3(hw * 0.90, f2_y, wt))
		_append_box_xform(st_brick, xform, Vector3(hw * 0.65, 1.15, hd), Vector3(hw * 0.70, 2.3, wt))

		# Partial concrete 2nd-floor slab (left & rear half intact, right-front collapsed!)
		_append_box_xform(st_rubble, xform, Vector3(-hw * 0.34, f2_y, -hd * 0.12), Vector3(b_size.x * 0.64, 0.32, b_size.y * 0.86))
		_append_box_xform(st_rubble, xform, Vector3(hw * 0.38, f2_y, -hd * 0.42), Vector3(b_size.x * 0.38, 0.30, b_size.y * 0.48))

		# Second story walls (height 3.45m -> ~7.1m) with blown-out upper windows and jagged break
		_append_wall_with_window(st_brick, xform, Vector3(-hw * 0.5, f2_y, -hd), hw, 3.55, wt, 1.4, 1.0, 2.5, false)
		_append_box_xform(st_brick, xform, Vector3(hw * 0.32, f2_y + 1.45, -hd), Vector3(hw * 0.72, 2.9, wt))
		_append_box_xform(st_brick, xform, Vector3(hw * 0.80, f2_y + 0.65, -hd), Vector3(hw * 0.36, 1.3, wt))
		_append_wall_with_window(st_brick, xform, Vector3(-hw, f2_y, -hd * 0.25), hd * 1.45, 3.4, wt, 1.35, 1.0, 2.4, true)
		_append_box_xform(st_brick, xform, Vector3(-hw, f2_y + 0.75, hd * 0.72), Vector3(wt, 1.5, hd * 0.52))
		_append_box_xform(st_brick, xform, Vector3(-hw * 0.65, f2_y + 1.10, hd), Vector3(hw * 0.70, 2.2, wt))
		# Broken roof parapet crown on intact 2nd-floor corner
		_append_box_xform(st_brick, xform, Vector3(-hw * 0.62, f2_y + 3.85, -hd), Vector3(hw * 0.68, 0.75, wt))

		# Collapsed slab leaning from 2nd floor down into the breached right room
		_append_tilted_slab(st_rubble, xform, Vector3(hw * 0.34, 1.95, hd * 0.16), Vector3(4.6, 0.30, 3.8), Vector3(0.55, -0.14, -0.28))
		_append_tilted_beam(st_wood, xform, Vector3(-hw * 0.4, f2_y + 3.1, -hd + 0.3), Vector3(-0.2, f2_y + 0.2, 1.2), 0.25)
		_append_tilted_beam(st_wood, xform, Vector3(hw * 0.25, f2_y + 2.4, -hd + 0.3), Vector3(hw * 0.55, 0.45, hd * 0.35), 0.24)

		# Rubble heaps inside breached bay and outside walls
		_append_rubble_mound(st_rubble, xform, Vector3(hw * 0.42, 0.18, hd * 0.35), Vector3(4.2, 1.45, 3.6), 0.35, terrain_field, base_y, false)
		_append_rubble_mound(st_rubble, xform, Vector3(hw + 1.4, 0.08, hd * 0.25), Vector3(2.9, 0.95, 2.8), -0.4, terrain_field, base_y, true)
		_append_rubble_mound(st_rubble, xform, Vector3(0.4, 0.12, hd + 1.3), Vector3(3.2, 0.85, 2.2), 0.5, terrain_field, base_y, true)

	elif style == 4:
		# Style 4: Ruined 2-story corner command post / watch house
		var f2_y: float = 3.35
		# Solid ground floor with front-left shell breach
		_append_wall_with_window(st_brick, xform, Vector3(0.0, 0.0, -hd), b_size.x, f2_y, wt, 1.5, 1.2, 2.4, false)
		_append_box_xform(st_brick, xform, Vector3(hw, f2_y * 0.5, 0.0), Vector3(wt, f2_y, b_size.y))
		_append_box_xform(st_brick, xform, Vector3(-hw, f2_y * 0.5, -hd * 0.45), Vector3(wt, f2_y, hd * 1.1))
		_append_box_xform(st_brick, xform, Vector3(-hw, 0.9, hd * 0.58), Vector3(wt, 1.8, hd * 0.78))
		_append_box_xform(st_brick, xform, Vector3(hw * 0.42, f2_y * 0.5, hd), Vector3(hw * 1.16, f2_y, wt))

		# 2nd floor concrete deck (right-rear corner intact)
		_append_box_xform(st_rubble, xform, Vector3(hw * 0.12, f2_y, -hd * 0.10), Vector3(b_size.x * 0.76, 0.32, b_size.y * 0.82))

		# 2nd story upper watch corner (rising to ~6.9m) with observation cutouts
		_append_wall_with_window(st_brick, xform, Vector3(hw * 0.28, f2_y, -hd), hw * 1.42, 3.35, wt, 1.6, 1.0, 2.3, false)
		_append_wall_with_window(st_brick, xform, Vector3(hw, f2_y, -hd * 0.12), hd * 1.68, 3.25, wt, 1.5, 1.0, 2.3, true)
		_append_box_xform(st_brick, xform, Vector3(hw * 0.55, f2_y + 1.25, hd), Vector3(hw * 0.90, 2.5, wt))
		_append_box_xform(st_brick, xform, Vector3(-hw * 0.65, f2_y + 0.95, -hd), Vector3(hw * 0.65, 1.9, wt))
		_append_box_xform(st_brick, xform, Vector3(hw * 0.60, f2_y + 3.60, -hd), Vector3(hw * 0.75, 0.65, wt))

		# Fallen slab & charred beams from upper floor
		_append_tilted_slab(st_rubble, xform, Vector3(-hw * 0.38, 1.65, hd * 0.22), Vector3(3.9, 0.28, 3.5), Vector3(-0.46, 0.20, 0.34))
		_append_tilted_beam(st_wood, xform, Vector3(hw - 0.3, f2_y + 2.9, -hd * 0.4), Vector3(-0.6, f2_y + 0.2, 0.6), 0.24)
		_append_tilted_beam(st_wood, xform, Vector3(hw * 0.2, f2_y + 2.8, -hd + 0.3), Vector3(-hw * 0.4, 0.45, hd * 0.3), 0.22)
		_append_rubble_mound(st_rubble, xform, Vector3(-hw * 0.45, 0.18, hd * 0.42), Vector3(3.6, 1.35, 3.2), -0.3, terrain_field, base_y, false)
		_append_rubble_mound(st_rubble, xform, Vector3(-hw - 1.2, 0.08, hd * 0.30), Vector3(2.5, 0.85, 2.4), 0.5, terrain_field, base_y, true)

	else:
		# Style 2: Compact ruined brick checkpoint / watch house
		_append_wall_with_window(st_brick, xform, Vector3(0.0, 0.0, -hd), b_size.x, 3.6, wt, 1.4, 1.2, 2.4, false)
		_append_box_xform(st_brick, xform, Vector3(-hw, 1.75, -hd * 0.25), Vector3(wt, 3.5, hd * 1.5))
		_append_box_xform(st_brick, xform, Vector3(hw, 1.30, -hd * 0.40), Vector3(wt, 2.6, hd * 1.2))
		_append_box_xform(st_brick, xform, Vector3(-hw * 0.45, 1.10, hd), Vector3(hw * 1.1, 2.2, wt))
		_append_box_xform(st_brick, xform, Vector3(hw * 0.70, 0.65, hd), Vector3(hw * 0.60, 1.3, wt))

		_append_tilted_beam(st_wood, xform, Vector3(-hw * 0.5, 3.2, -hd + 0.3), Vector3(0.4, 0.4, 1.2), 0.22)
		_append_tilted_slab(st_rubble, xform, Vector3(hw * 0.25, 0.85, 0.2), Vector3(3.2, 0.28, 2.8), Vector3(0.35, 0.30, -0.26))
		_append_rubble_mound(st_rubble, xform, Vector3(hw * 0.55, 0.14, hd * 0.45), Vector3(2.8, 0.95, 2.4), 0.4, terrain_field, base_y, false)
		_append_rubble_mound(st_rubble, xform, Vector3(-hw - 0.9, 0.04, -0.3), Vector3(2.1, 0.68, 2.0), -0.3, terrain_field, base_y, true)


func _append_wall_with_window(
	st: SurfaceTool,
	xform: Transform3D,
	base_center: Vector3,
	wall_len: float,
	wall_h: float,
	thickness: float,
	win_w: float,
	win_bottom: float,
	win_top: float,
	along_z: bool
) -> void:
	var side_w: float = maxf((wall_len - win_w) * 0.5, 0.5)
	var lintel_h: float = maxf(wall_h - win_top, 0.35)

	if not along_z:
		# Left & right piers
		_append_box_xform(st, xform, base_center + Vector3(-(win_w + side_w) * 0.5, wall_h * 0.5, 0.0), Vector3(side_w, wall_h, thickness))
		_append_box_xform(st, xform, base_center + Vector3((win_w + side_w) * 0.5, wall_h * 0.5, 0.0), Vector3(side_w, wall_h, thickness))
		# Sill under window & lintel above window
		_append_box_xform(st, xform, base_center + Vector3(0.0, win_bottom * 0.5, 0.0), Vector3(win_w, win_bottom, thickness))
		_append_box_xform(st, xform, base_center + Vector3(0.0, win_top + lintel_h * 0.5, 0.0), Vector3(win_w, lintel_h, thickness))
	else:
		_append_box_xform(st, xform, base_center + Vector3(0.0, wall_h * 0.5, -(win_w + side_w) * 0.5), Vector3(thickness, wall_h, side_w))
		_append_box_xform(st, xform, base_center + Vector3(0.0, wall_h * 0.5, (win_w + side_w) * 0.5), Vector3(thickness, wall_h, side_w))
		_append_box_xform(st, xform, base_center + Vector3(0.0, win_bottom * 0.5, 0.0), Vector3(thickness, win_bottom, win_w))
		_append_box_xform(st, xform, base_center + Vector3(0.0, win_top + lintel_h * 0.5, 0.0), Vector3(thickness, lintel_h, win_w))


func _append_rubble_mound(
	st: SurfaceTool,
	xform: Transform3D,
	local_center: Vector3,
	mound_size: Vector3,
	rot_y: float,
	terrain_field: TerrainField3D,
	base_y: float,
	snap_to_ground: bool
) -> void:
	var adjusted_center: Vector3 = local_center
	if snap_to_ground and terrain_field != null:
		var world_pt: Vector3 = xform * local_center
		var ground_y: float = _sample_min_footprint_y(terrain_field, Vector2(world_pt.x, world_pt.z), maxf(mound_size.x, mound_size.z) * 0.42)
		adjusted_center.y = (ground_y - base_y) - 0.10

	# Irregular faceted rubble heap with deep skirt extending underground so slopes never expose undersides
	var m_xform: Transform3D = xform * Transform3D(Basis(Vector3.UP, rot_y), adjusted_center)
	_append_box_xform(st, m_xform, Vector3(0.0, mound_size.y * 0.28 - 0.45, 0.0), Vector3(mound_size.x, mound_size.y * 0.56 + 0.90, mound_size.z))
	_append_box_xform(st, m_xform, Vector3(mound_size.x * 0.14, mound_size.y * 0.55, -mound_size.z * 0.10), Vector3(mound_size.x * 0.58, mound_size.y * 0.52, mound_size.z * 0.62))
	_append_box_xform(st, m_xform, Vector3(-mound_size.x * 0.22, mound_size.y * 0.40, mound_size.z * 0.18), Vector3(mound_size.x * 0.45, mound_size.y * 0.42, mound_size.z * 0.48))


func _append_tilted_slab(
	st: SurfaceTool,
	xform: Transform3D,
	local_center: Vector3,
	slab_size: Vector3,
	euler_rad: Vector3
) -> void:
	var local_basis: Basis = Basis.from_euler(euler_rad)
	var slab_xform: Transform3D = xform * Transform3D(local_basis, local_center)
	_append_box_xform(st, slab_xform, Vector3.ZERO, slab_size)


func _append_tilted_beam(
	st: SurfaceTool,
	xform: Transform3D,
	local_start: Vector3,
	local_end: Vector3,
	thickness: float
) -> void:
	var world_start: Vector3 = xform * local_start
	var world_end: Vector3 = xform * local_end
	_append_tapered_segment(st, world_start, world_end, thickness * 0.55, thickness * 0.48, 6)


func _append_box_xform(
	st: SurfaceTool,
	xform: Transform3D,
	local_center: Vector3,
	box_size: Vector3
) -> void:
	var hx: float = box_size.x * 0.5
	var hy: float = box_size.y * 0.5
	var hz: float = box_size.z * 0.5
	var uv_scale: float = 0.35

	var p000: Vector3 = xform * (local_center + Vector3(-hx, -hy, -hz))
	var p100: Vector3 = xform * (local_center + Vector3(hx, -hy, -hz))
	var p110: Vector3 = xform * (local_center + Vector3(hx, hy, -hz))
	var p010: Vector3 = xform * (local_center + Vector3(-hx, hy, -hz))
	var p001: Vector3 = xform * (local_center + Vector3(-hx, -hy, hz))
	var p101: Vector3 = xform * (local_center + Vector3(hx, -hy, hz))
	var p111: Vector3 = xform * (local_center + Vector3(hx, hy, hz))
	var p011: Vector3 = xform * (local_center + Vector3(-hx, hy, hz))

	var ux: float = box_size.x * uv_scale
	var uy: float = box_size.y * uv_scale
	var uz: float = box_size.z * uv_scale

	# Front (+Z) & Back (-Z)
	_add_quad_uv(st, p001, p101, p111, p011, ux, uy)
	_add_quad_uv(st, p100, p000, p010, p110, ux, uy)
	# Right (+X) & Left (-X)
	_add_quad_uv(st, p101, p100, p110, p111, uz, uy)
	_add_quad_uv(st, p000, p001, p011, p010, uz, uy)
	# Top (+Y) & Bottom (-Y)
	_add_quad_uv(st, p011, p111, p110, p010, ux, uz)
	_add_quad_uv(st, p000, p100, p101, p001, ux, uz)


func _add_quad_uv(
	st: SurfaceTool,
	v0: Vector3,
	v1: Vector3,
	v2: Vector3,
	v3: Vector3,
	u_max: float,
	v_max: float
) -> void:
	_add_tri_uv(st, v0, v1, v2, Vector2(0.0, v_max), Vector2(u_max, v_max), Vector2(u_max, 0.0))
	_add_tri_uv(st, v0, v2, v3, Vector2(0.0, v_max), Vector2(u_max, 0.0), Vector2(0.0, 0.0))


func _spawn_static_mesh(node_name: String, mesh: ArrayMesh, material: StandardMaterial3D) -> void:
	var inst: MeshInstance3D = MeshInstance3D.new()
	inst.name = node_name
	inst.mesh = mesh
	inst.material_override = material
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)


# =============================================================================
# Vegetation & Natural Props Placement
# =============================================================================

func _generate_tree_transforms(
	rng: RandomNumberGenerator,
	target_count: int,
	map_size: Vector2,
	world_trench: PackedVector2Array,
	blocked_points: Array[Vector2],
	ruin_zones: Array[Dictionary],
	terrain_field: TerrainField3D,
	trench_clearance: float
) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	var attempts: int = 0

	# Organic mid-valley grove centers so forest copses naturally dot the battlefield, not just edges
	var grove_centers: Array[Vector2] = [
		Vector2(map_size.x * 0.46, map_size.y * 0.33),
		Vector2(map_size.x * 0.56, map_size.y * 0.47),
		Vector2(map_size.x * 0.40, map_size.y * 0.54),
		Vector2(map_size.x * 0.62, map_size.y * 0.35),
		Vector2(map_size.x * 0.50, map_size.y * 0.22),
		Vector2(map_size.x * 0.29, map_size.y * 0.55),
		Vector2(map_size.x * 0.72, map_size.y * 0.52),
		Vector2(map_size.x * 0.48, map_size.y * 0.87),
	]

	while result.size() < target_count and attempts < target_count * 20:
		attempts += 1
		var roll: float = rng.randf()
		var pos: Vector2 = Vector2.ZERO
		if roll < 0.34:
			# Mid-valley organic copse cluster
			var grove: Vector2 = grove_centers[rng.randi_range(0, grove_centers.size() - 1)]
			var angle: float = rng.randf_range(0.0, TAU)
			var dist: float = sqrt(rng.randf()) * 20.0
			pos = (grove + Vector2(cos(angle) * dist, sin(angle) * dist)).clamp(
				Vector2(6.0, 6.0),
				map_size - Vector2(6.0, 6.0)
			)
		elif roll < 0.62:
			# Uniform scatter across the entire valley floor and hills
			pos = Vector2(
				rng.randf_range(6.0, map_size.x - 6.0),
				rng.randf_range(6.0, map_size.y - 6.0)
			)
		else:
			# Perimeter & foothill woods framing the valley
			pos = _sample_perimeter_or_flank_point(rng, map_size, 5.0, 0.90)

		if not _is_clear(pos, world_trench, trench_clearance, blocked_points, 6.5):
			continue
		if not _is_clear_of_ruins(pos, ruin_zones, 2.4):
			continue

		var ground_y: float = _sample_min_footprint_y(terrain_field, pos, 0.65)
		var scale_xz: float = rng.randf_range(0.80, 1.44)
		var scale_y: float = rng.randf_range(0.80, 1.50)
		var yaw: float = rng.randf_range(0.0, TAU)
		var tilt_x: float = rng.randf_range(-0.045, 0.045)
		var tilt_z: float = rng.randf_range(-0.045, 0.045)
		var basis: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt_x) * Basis(Vector3.FORWARD, tilt_z)
		basis = basis.scaled(Vector3(scale_xz, scale_y, scale_xz))
		result.append(Transform3D(basis, Vector3(pos.x, ground_y - 0.12, pos.y)))

	return result


func _generate_bush_transforms(
	rng: RandomNumberGenerator,
	target_count: int,
	map_size: Vector2,
	world_trench: PackedVector2Array,
	blocked_points: Array[Vector2],
	ruin_zones: Array[Dictionary],
	terrain_field: TerrainField3D,
	min_xz: float,
	max_xz: float,
	min_y: float,
	max_y: float
) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	var attempts: int = 0

	while result.size() < target_count and attempts < target_count * 14:
		attempts += 1
		var pos: Vector2 = _sample_perimeter_or_flank_point(rng, map_size, 5.0, 0.50)
		if not _is_clear(pos, world_trench, 5.8, blocked_points, 4.2):
			continue
		if not _is_clear_of_ruins(pos, ruin_zones, 0.4):
			continue

		var ground_y: float = _sample_min_footprint_y(terrain_field, pos, 0.70)
		var sx: float = rng.randf_range(min_xz, max_xz)
		var sy: float = rng.randf_range(min_y, max_y)
		var sz: float = rng.randf_range(min_xz, max_xz)
		var yaw: float = rng.randf_range(0.0, TAU)
		var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3(sx, sy, sz))
		result.append(Transform3D(basis, Vector3(pos.x, ground_y - 0.16, pos.y)))

	return result


func _generate_grass_transforms(
	rng: RandomNumberGenerator,
	target_count: int,
	map_size: Vector2,
	world_trench: PackedVector2Array,
	blocked_points: Array[Vector2],
	ruin_zones: Array[Dictionary],
	terrain_field: TerrainField3D
) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	var attempts: int = 0

	while result.size() < target_count and attempts < target_count * 10:
		attempts += 1
		var pos: Vector2 = Vector2(
			rng.randf_range(5.0, map_size.x - 5.0),
			rng.randf_range(5.0, map_size.y - 5.0)
		)
		if not _is_clear(pos, world_trench, 4.4, blocked_points, 2.2):
			continue
		if not _is_clear_of_ruins(pos, ruin_zones, -0.4):
			continue

		var ground_y: float = _sample_min_footprint_y(terrain_field, pos, 0.45)
		var sx: float = rng.randf_range(0.75, 1.55)
		var sy: float = rng.randf_range(0.55, 1.15)
		var yaw: float = rng.randf_range(0.0, TAU)
		var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3(sx, sy, sx))
		result.append(Transform3D(basis, Vector3(pos.x, ground_y - 0.12, pos.y)))

	return result


func _generate_rock_transforms(
	rng: RandomNumberGenerator,
	target_count: int,
	map_size: Vector2,
	world_trench: PackedVector2Array,
	blocked_points: Array[Vector2],
	ruin_zones: Array[Dictionary],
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
		if max_scale > 0.7 and not _is_clear_of_ruins(pos, ruin_zones, 1.8):
			continue

		var sx: float = rng.randf_range(min_scale, max_scale)
		var sy: float = rng.randf_range(min_scale * 0.55, max_scale * 0.78)
		var sz: float = rng.randf_range(min_scale, max_scale)
		var ground_y: float = _sample_min_footprint_y(terrain_field, pos, maxf(sx, sz) * 0.55)
		var yaw: float = rng.randf_range(0.0, TAU)
		var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3(sx, sy, sz))
		result.append(Transform3D(basis, Vector3(pos.x, ground_y - sy * 0.08, pos.y)))

	return result


func _generate_stump_transforms(
	rng: RandomNumberGenerator,
	target_count: int,
	map_size: Vector2,
	world_trench: PackedVector2Array,
	blocked_points: Array[Vector2],
	ruin_zones: Array[Dictionary],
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
		if not _is_clear_of_ruins(pos, ruin_zones, 1.5):
			continue

		var ground_y: float = _sample_min_footprint_y(terrain_field, pos, 0.40)
		var s_xz: float = rng.randf_range(0.8, 1.45)
		var s_y: float = rng.randf_range(0.7, 1.35)
		var yaw: float = rng.randf_range(0.0, TAU)
		var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3(s_xz, s_y, s_xz))
		result.append(Transform3D(basis, Vector3(pos.x, ground_y - 0.10, pos.y)))

	return result


func _generate_fallen_log_transforms(
	rng: RandomNumberGenerator,
	target_count: int,
	map_size: Vector2,
	world_trench: PackedVector2Array,
	blocked_points: Array[Vector2],
	ruin_zones: Array[Dictionary],
	terrain_field: TerrainField3D
) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	var attempts: int = 0

	while result.size() < target_count and attempts < target_count * 16:
		attempts += 1
		var pos: Vector2 = _sample_perimeter_or_flank_point(rng, map_size, 8.0, 0.78)
		if not _is_clear(pos, world_trench, 8.0, blocked_points, 6.0):
			continue
		if not _is_clear_of_ruins(pos, ruin_zones, 2.2):
			continue

		var s_len: float = rng.randf_range(0.85, 1.45)
		var s_rad: float = rng.randf_range(0.80, 1.25)
		var yaw: float = rng.randf_range(0.0, TAU)
		var forward_xz: Vector2 = Vector2(sin(yaw), cos(yaw))
		var half_len: float = 2.0 * s_len
		var y_back: float = _sample_ground_y(terrain_field, pos - forward_xz * half_len)
		var y_fwd: float = _sample_ground_y(terrain_field, pos + forward_xz * half_len)
		var y_mid: float = _sample_ground_y(terrain_field, pos)
		var log_pitch: float = -atan2(y_fwd - y_back, half_len * 2.0)
		var grounded_y: float = minf(y_mid, (y_back + y_fwd) * 0.5) + 0.08 * s_rad
		var basis: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, log_pitch)
		basis = basis.scaled(Vector3(s_rad, s_rad, s_len))
		result.append(Transform3D(basis, Vector3(pos.x, grounded_y, pos.y)))

	return result


func _sample_mountain_ring_point(rng: RandomNumberGenerator, map_size: Vector2) -> Vector2:
	var outer: float = 78.0
	var inner_inset: float = 18.0
	var side: int = rng.randi_range(0, 3)
	match side:
		0: # West mountain foothills & slopes
			return Vector2(rng.randf_range(-outer, inner_inset), rng.randf_range(-outer, map_size.y + outer))
		1: # East mountain foothills & slopes
			return Vector2(rng.randf_range(map_size.x - inner_inset, map_size.x + outer), rng.randf_range(-outer, map_size.y + outer))
		2: # North mountain foothills & slopes
			return Vector2(rng.randf_range(-outer, map_size.x + outer), rng.randf_range(-outer, inner_inset))
		_: # South mountain foothills & slopes
			return Vector2(rng.randf_range(-outer, map_size.x + outer), rng.randf_range(map_size.y - inner_inset, map_size.y + outer))


func _generate_mountain_tree_transforms(
	rng: RandomNumberGenerator,
	target_count: int,
	map_size: Vector2,
	terrain_field: TerrainField3D,
	min_y: float,
	max_y: float,
	max_slope: float
) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	var attempts: int = 0
	while result.size() < target_count and attempts < target_count * 18:
		attempts += 1
		var pos: Vector2 = _sample_mountain_ring_point(rng, map_size)
		var h: float = terrain_field.sample_mesh_surface_y(pos.x, pos.y)
		if h < min_y or h > max_y:
			continue
		if terrain_field.sample_mesh_slope(pos.x, pos.y) > max_slope:
			continue
		# Thin out naturally approaching timberline
		var alt_t: float = clampf((h - min_y) / maxf(max_y - min_y, 1.0), 0.0, 1.0)
		if alt_t > 0.65 and rng.randf() < (alt_t - 0.65) * 1.6:
			continue

		var ground_y: float = _sample_min_footprint_y(terrain_field, pos, 0.9)
		var alt_scale: float = lerpf(1.08, 0.64, alt_t)
		var scale_xz: float = rng.randf_range(0.78, 1.32) * alt_scale
		var scale_y: float = rng.randf_range(0.80, 1.38) * alt_scale
		var yaw: float = rng.randf_range(0.0, TAU)
		var tilt_x: float = rng.randf_range(-0.04, 0.04)
		var tilt_z: float = rng.randf_range(-0.04, 0.04)
		var basis: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt_x) * Basis(Vector3.FORWARD, tilt_z)
		basis = basis.scaled(Vector3(scale_xz, scale_y, scale_xz))
		result.append(Transform3D(basis, Vector3(pos.x, ground_y - 0.25, pos.y)))
	return result


func _generate_mountain_bush_transforms(
	rng: RandomNumberGenerator,
	target_count: int,
	map_size: Vector2,
	terrain_field: TerrainField3D,
	min_y: float,
	max_y: float,
	min_xz: float,
	max_xz: float,
	min_h: float,
	max_h: float
) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	var attempts: int = 0
	while result.size() < target_count and attempts < target_count * 16:
		attempts += 1
		var pos: Vector2 = _sample_mountain_ring_point(rng, map_size)
		var h: float = terrain_field.sample_mesh_surface_y(pos.x, pos.y)
		if h < min_y or h > max_y:
			continue
		if terrain_field.sample_mesh_slope(pos.x, pos.y) > 0.85:
			continue

		var ground_y: float = _sample_min_footprint_y(terrain_field, pos, 0.85)
		var sx: float = rng.randf_range(min_xz, max_xz)
		var sy: float = rng.randf_range(min_h, max_h)
		var sz: float = rng.randf_range(min_xz, max_xz)
		var yaw: float = rng.randf_range(0.0, TAU)
		var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3(sx, sy, sz))
		result.append(Transform3D(basis, Vector3(pos.x, ground_y - 0.24, pos.y)))
	return result


func _generate_mountain_rock_transforms(
	rng: RandomNumberGenerator,
	target_count: int,
	map_size: Vector2,
	terrain_field: TerrainField3D
) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	var attempts: int = 0
	while result.size() < target_count and attempts < target_count * 14:
		attempts += 1
		var pos: Vector2 = _sample_mountain_ring_point(rng, map_size)
		var h: float = terrain_field.sample_mesh_surface_y(pos.x, pos.y)
		if h < 1.5 or h > 36.0:
			continue

		var sx: float = rng.randf_range(1.2, 3.2)
		var sy: float = rng.randf_range(0.8, 2.2)
		var sz: float = rng.randf_range(1.2, 3.2)
		var ground_y: float = _sample_min_footprint_y(terrain_field, pos, maxf(sx, sz) * 0.55)
		var yaw: float = rng.randf_range(0.0, TAU)
		var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3(sx, sy, sz))
		result.append(Transform3D(basis, Vector3(pos.x, ground_y - sy * 0.14, pos.y)))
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
			return Vector2(rng.randf_range(margin, map_size.x * 0.28), rng.randf_range(margin, map_size.y - margin))
		1: # Right forest flank & foothills
			return Vector2(rng.randf_range(map_size.x * 0.72, map_size.x - margin), rng.randf_range(margin, map_size.y - margin))
		2: # Northern enemy forest edge & upper hills
			return Vector2(rng.randf_range(margin, map_size.x - margin), rng.randf_range(margin, map_size.y * 0.30))
		_: # Southern rear forest edge
			return Vector2(rng.randf_range(margin, map_size.x - margin), rng.randf_range(map_size.y * 0.87, map_size.y - margin))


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


func _is_clear_of_ruins(pos: Vector2, ruin_zones: Array[Dictionary], extra_margin: float) -> bool:
	for zone: Dictionary in ruin_zones:
		var r_pos: Vector2 = zone["pos"] as Vector2
		var r_rad: float = float(zone["radius"]) + extra_margin
		if r_rad > 0.0 and pos.distance_to(r_pos) < r_rad:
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


# =============================================================================
# Procedural Low-Poly Meshes
# =============================================================================

func _build_pine_trunk_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Deep underground root collar (-1.6m) so trunks stay firmly grounded even on steep mountain slopes
	_append_tapered_segment(st, Vector3(0.0, -1.6, 0.0), Vector3(0.0, 0.0, 0.0), 0.44, 0.36, 7)
	_append_tapered_segment(st, Vector3(0.0, 0.0, 0.0), Vector3(0.04, 1.4, 0.02), 0.36, 0.24, 7)
	_append_tapered_segment(st, Vector3(0.04, 1.4, 0.02), Vector3(0.10, 5.2, -0.04), 0.24, 0.16, 7)
	_append_tapered_segment(st, Vector3(0.10, 5.2, -0.04), Vector3(0.04, 9.2, 0.02), 0.16, 0.05, 6)
	st.generate_normals()
	return st.commit()


func _build_spruce_boughs_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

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
		_append_drooping_frond_umbrella(
			st,
			Vector3(0.05, float(tier[0]), 0.0),
			float(tier[1]),
			float(tier[2]),
			float(tier[3])
		)

	_append_foliage_card(st, Vector3(0.05, 6.2, 0.0), 3.6, 5.8, 0.2, 0.0)
	_append_foliage_card(st, Vector3(0.05, 6.2, 0.0), 3.6, 5.8, 1.77, 0.0)
	st.generate_normals()
	return st.commit()


func _build_birch_trunk_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Deep underground root collar (-1.5m) so birches never float on hillsides or foothills
	_append_tapered_segment(st, Vector3(0.0, -1.5, 0.0), Vector3(0.0, 0.0, 0.0), 0.28, 0.22, 6)
	_append_tapered_segment(st, Vector3(0.0, 0.0, 0.0), Vector3(-0.08, 2.6, 0.05), 0.22, 0.15, 6)
	_append_tapered_segment(st, Vector3(-0.08, 2.6, 0.05), Vector3(0.10, 5.6, -0.06), 0.15, 0.10, 6)
	_append_tapered_segment(st, Vector3(0.10, 5.6, -0.06), Vector3(-0.06, 8.2, 0.04), 0.10, 0.04, 5)
	_append_tapered_segment(st, Vector3(0.02, 4.5, -0.02), Vector3(1.15, 6.5, 0.55), 0.08, 0.03, 5)
	_append_tapered_segment(st, Vector3(0.04, 5.0, -0.04), Vector3(-1.05, 6.8, -0.50), 0.07, 0.03, 5)
	st.generate_normals()
	return st.commit()


func _build_birch_canopy_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var cards: Array[Array] = [
		[Vector3(0.0, 7.6, 0.0), 3.6, 3.6, 0.0, 0.15],
		[Vector3(0.0, 7.6, 0.0), 3.6, 3.6, 1.57, -0.15],
		[Vector3(0.85, 6.5, 0.45), 3.1, 3.1, 0.65, 0.25],
		[Vector3(0.85, 6.5, 0.45), 3.1, 3.1, 2.22, -0.22],
		[Vector3(-0.85, 6.7, -0.45), 3.0, 3.0, 1.10, 0.20],
		[Vector3(-0.85, 6.7, -0.45), 3.0, 3.0, 2.67, -0.20],
		[Vector3(-0.55, 5.5, 0.75), 2.7, 2.7, 0.40, 0.30],
		[Vector3(0.60, 5.4, -0.75), 2.7, 2.7, 1.95, 0.30],
		[Vector3(0.0, 8.2, 0.0), 3.2, 3.2, 0.78, 1.10],
		[Vector3(0.0, 6.3, 0.0), 3.4, 3.4, 2.35, 1.20],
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
	_append_foliage_card(st, Vector3(0.0, 0.85, 0.0), 2.05, 1.75, 0.0, 0.16)
	_append_foliage_card(st, Vector3(0.0, 0.85, 0.0), 2.05, 1.75, 1.05, -0.16)
	_append_foliage_card(st, Vector3(0.0, 0.85, 0.0), 2.05, 1.75, 2.10, 0.14)
	_append_foliage_card(st, Vector3(0.0, 1.02, 0.0), 1.95, 1.95, 0.50, 1.18)
	_append_foliage_card(st, Vector3(0.0, 0.65, 0.0), 2.15, 2.15, 2.15, 1.32)
	st.generate_normals()
	return st.commit()


func _build_low_shrub_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_drooping_frond_umbrella(st, Vector3(0.0, 0.68, 0.0), 1.35, 0.45, 0.0)
	_append_drooping_frond_umbrella(st, Vector3(0.0, 0.98, 0.0), 0.95, 0.35, 0.85)
	_append_foliage_card(st, Vector3(0.0, 0.55, 0.0), 1.6, 1.05, 0.4, 0.0)
	_append_foliage_card(st, Vector3(0.0, 0.55, 0.0), 1.6, 1.05, 1.97, 0.0)
	st.generate_normals()
	return st.commit()


func _build_grass_tuft_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_foliage_card(st, Vector3(0.0, 0.42, 0.0), 1.25, 0.88, 0.0, 0.24)
	_append_foliage_card(st, Vector3(0.0, 0.42, 0.0), 1.25, 0.88, 1.05, -0.24)
	_append_foliage_card(st, Vector3(0.0, 0.42, 0.0), 1.25, 0.88, 2.10, 0.20)
	st.generate_normals()
	return st.commit()


func _build_organic_rock_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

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
	_append_tapered_segment(st, Vector3(0.0, -0.75, 0.0), Vector3(0.0, 0.62, 0.0), 0.38, 0.22, 7)
	st.generate_normals()
	return st.commit()


func _build_fallen_log_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_tapered_segment(st, Vector3(0.0, 0.0, -2.1), Vector3(0.08, 0.03, 2.2), 0.24, 0.16, 7)
	_append_tapered_segment(st, Vector3(0.04, 0.02, 0.6), Vector3(0.55, 0.38, 1.35), 0.09, 0.04, 5)
	st.generate_normals()
	return st.commit()


func _append_drooping_frond_umbrella(
	st: SurfaceTool,
	center: Vector3,
	radius: float,
	droop: float,
	rot_y: float
) -> void:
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


# =============================================================================
# Lightweight Compatibility Materials
# =============================================================================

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


func _create_hazel_bush_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_FOLIAGE_BUSH
	mat.albedo_color = Color(0.76, 0.86, 0.68, 1.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.42
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.95
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


func _create_shrub_foliage_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_FOLIAGE_SPRUCE
	mat.albedo_color = Color(0.56, 0.72, 0.48, 1.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.52
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.96
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


func _create_grass_tuft_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_FOLIAGE_BUSH
	mat.albedo_color = Color(0.72, 0.80, 0.54, 1.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.45
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.98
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


func _create_fallen_log_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_TRENCH_LOGS
	mat.albedo_color = Color(0.72, 0.68, 0.62, 1.0)
	mat.roughness = 0.96
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


func _create_ruin_brick_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_RUIN_BRICK
	mat.roughness = 0.95
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


func _create_ruin_rubble_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = TEX_RUIN_RUBBLE
	mat.roughness = 0.97
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat
