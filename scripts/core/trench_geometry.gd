class_name TrenchGeometry
extends RefCounted

enum TrenchPosture {
	OUTSIDE,
	DEEP_COVER,
	FIRING_BAY,
}

const CHANNEL_HALF_WIDTH: float = 0.68
const COMM_HALF_WIDTH: float = 0.56
const WALL_THICKNESS: float = 0.22
const TRENCH_FLOOR_Y: float = -1.15
const FIRING_STEP_Y: float = -0.67
const WALL_TOP_Y: float = 0.14
const BERM_TOP_WIDTH: float = 0.48
const BERM_MID_WIDTH: float = 0.95
const BERM_SLOPE_WIDTH: float = 1.35
const MIN_MITER_DENOM: float = 0.42
const FIRING_BAY_RADIUS: float = 1.45
const FIRING_BAY_SNAP_RADIUS: float = 2.05
const ALCOVE_HALF_WIDTH: float = 0.72
const ALCOVE_DEPTH: float = 1.65
const TRENCH_CHANNEL_COVER_RADIUS: float = CHANNEL_HALF_WIDTH + WALL_THICKNESS + 0.40

const VEHICLE_PIT_FLOOR_Y: float = -1.05
const VEHICLE_PIT_HALF_WIDTH: float = 2.05
const VEHICLE_PIT_HALF_LENGTH: float = 4.10
const VEHICLE_RAMP_LENGTH: float = 4.80
const VEHICLE_BERM_OUTER_MARGIN: float = 3.20


## Main front line trench ("Окоп мотострелкового отделения", ~96 m frontage, North = -Z, South = +Z)
static func get_centerline_points() -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(-48.0, -5.0),  # 0: Ход сообщения к левому соседу
		Vector2(-41.5, -3.5),  # 1: Левый край (Стрелок)
		Vector2(-31.5, 6.0),   # 2: Левый тыловой излом (Ст. стрелок по сегменту 1)
		Vector2(-16.5, -4.5),  # 3: Лево-центральный выступ (Стрелок + Пулемётчик)
		Vector2(5.5, 6.5),     # 4: Центральный тыловой угол (Ком. отделения)
		Vector2(20.0, -4.5),   # 5: Право-центральный выступ (Стрелок)
		Vector2(38.0, -4.5),   # 6: Правый прямой участок (Гранатомётчик + Пом. гранатомётчика)
		Vector2(48.0, 2.5),    # 7: Ход сообщения к правому соседу
	])


## Rear retreat / communication trench ("Ход сообщения в тыл") branching off seg 3 toward South (+Z)
static func get_rear_comm_points() -> PackedVector2Array:
	var j: Vector2 = Vector2(-16.5, -4.5).lerp(Vector2(5.5, 6.5), 0.67)
	return PackedVector2Array([
		j,                     # 0: Точное примыкание к основному окопу (открытый проход!)
		Vector2(-8.2, 13.5),   # 1: Верхний излом (Ниша для боеприпасов)
		Vector2(-8.2, 26.5),   # 2: Средний участок (Ниша для раненых + ответвление)
		Vector2(-10.2, 38.5),  # 3: Выход хода сообщения в тыл (Ниша для имущества)
	])


static func get_rear_comm_junction() -> Dictionary:
	var j: Vector2 = Vector2(-16.5, -4.5).lerp(Vector2(5.5, 6.5), 0.67)
	return {
		"seg": 3,
		"pos": j,
		"half_width": COMM_HALF_WIDTH + 0.16,
	}


## Small side spur off the rear communication trench ("Полевое отхожее место")
static func get_side_spur_points() -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(-8.2, 22.0),
		Vector2(-2.6, 22.0),
	])


## Covered dugout / slit ("Перекрытая щель") positioned cleanly forward of the front berm
static func get_covered_slit_spec() -> Dictionary:
	var seg_dir: Vector2 = (Vector2(5.5, 6.5) - Vector2(-16.5, -4.5)).normalized()
	var fwd_dir: Vector2 = Vector2(seg_dir.y, -seg_dir.x)
	if fwd_dir.y > 0.0:
		fwd_dir = -fwd_dir
	var anchor: Vector2 = Vector2(-16.5, -4.5).lerp(Vector2(5.5, 6.5), 0.46)
	return {
		"anchor": anchor,
		"center": anchor + fwd_dir * (CHANNEL_HALF_WIDTH + WALL_THICKNESS + 2.05),
		"dir": seg_dir,
		"fwd_dir": fwd_dir,
		"length": 3.4,
		"width": 1.6,
	}


## Side alcoves / niches along the trench and rear communication trench (tucked outside log walls)
static func get_niches_specs() -> Array[Dictionary]:
	return [
		{"pos": Vector2(-24.8, 1.3), "out_dir": Vector2(-0.56, -0.83).normalized(), "width": 1.35, "depth": 0.90, "label": "ammo_front"},
		{"pos": Vector2(-5.6, 9.2), "out_dir": Vector2(-0.86, -0.51).normalized(), "width": 1.40, "depth": 0.90, "label": "ammo_rear"},
		{"pos": Vector2(-8.2, 18.2), "out_dir": Vector2(-1.0, 0.0), "width": 2.10, "depth": 1.05, "label": "wounded"},
		{"pos": Vector2(-9.5, 31.5), "out_dir": Vector2(-0.98, -0.17).normalized(), "width": 1.65, "depth": 0.95, "label": "equipment"},
	]


## Two dug-in vehicle fighting emplacements ("Запасной окоп для БМП" слева, "Окоп для БМП" справа)
static func get_vehicle_trenches() -> Array[Dictionary]:
	return [
		{
			"id": "left",
			"display_name": "Запасной окоп для техники",
			"local_pos": Vector2(-42.0, 34.0),
			"yaw_rad": deg_to_rad(16.0),
			"half_width": VEHICLE_PIT_HALF_WIDTH,
			"half_length": VEHICLE_PIT_HALF_LENGTH,
			"ramp_length": VEHICLE_RAMP_LENGTH,
			"floor_y": VEHICLE_PIT_FLOOR_Y,
		},
		{
			"id": "right",
			"display_name": "Окоп для техники",
			"local_pos": Vector2(40.0, 36.0),
			"yaw_rad": deg_to_rad(-24.0),
			"half_width": VEHICLE_PIT_HALF_WIDTH,
			"half_length": VEHICLE_PIT_HALF_LENGTH,
			"ramp_length": VEHICLE_RAMP_LENGTH,
			"floor_y": VEHICLE_PIT_FLOOR_Y,
		},
	]


static func get_vehicle_trench_world_positions(trench_pos_xz: Vector2) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for vt: Dictionary in get_vehicle_trenches():
		var copy: Dictionary = vt.duplicate()
		copy["world_pos"] = trench_pos_xz + (vt["local_pos"] as Vector2)
		result.append(copy)
	return result


static func get_all_channel_polylines() -> Array[PackedVector2Array]:
	return [
		get_centerline_points(),
		get_rear_comm_points(),
		get_side_spur_points(),
	]


static func distance_to_polyline(local_pos: Vector2, points: PackedVector2Array) -> float:
	var min_dist: float = 1e9
	for i: int in range(points.size() - 1):
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(local_pos, points[i], points[i + 1])
		min_dist = minf(min_dist, local_pos.distance_to(closest))
	return min_dist


static func distance_to_centerline(local_pos: Vector2) -> float:
	var min_dist: float = distance_to_polyline(local_pos, get_centerline_points())
	min_dist = minf(min_dist, distance_to_polyline(local_pos, get_rear_comm_points()))
	min_dist = minf(min_dist, distance_to_polyline(local_pos, get_side_spur_points()))
	for bay: Dictionary in get_firing_bays():
		var a: Vector2 = bay["anchor"] as Vector2
		var b: Vector2 = bay["front_pos"] as Vector2
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(local_pos, a, b)
		min_dist = minf(min_dist, local_pos.distance_to(closest))
	return min_dist


static func distance_to_dug_channel(local_pos: Vector2) -> float:
	var min_dist: float = _distance_to_trimmed_polyline(local_pos, get_centerline_points(), 0.8, 0.8)
	# Rear comm starts flush at junction (trim_start = 0.0), exits cleanly at rear (trim_end = 0.8)
	min_dist = minf(min_dist, _distance_to_trimmed_polyline(local_pos, get_rear_comm_points(), 0.0, 0.8))
	min_dist = minf(min_dist, _distance_to_trimmed_polyline(local_pos, get_side_spur_points(), 0.0, 0.2))
	for bay: Dictionary in get_firing_bays():
		var a: Vector2 = bay["anchor"] as Vector2
		var b: Vector2 = bay["front_pos"] as Vector2
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(local_pos, a, b)
		min_dist = minf(min_dist, local_pos.distance_to(closest))
	return min_dist


static func _distance_to_trimmed_polyline(
	local_pos: Vector2,
	points: PackedVector2Array,
	trim_start: float,
	trim_end: float
) -> float:
	var count: int = points.size()
	if count < 2:
		return 1e9
	var start_dir: Vector2 = (points[1] - points[0]).normalized()
	var end_dir: Vector2 = (points[count - 2] - points[count - 1]).normalized()
	var min_dist: float = 1e9
	for i: int in range(count - 1):
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		if i == 0 and trim_start > 0.0:
			a = a + start_dir * trim_start
		if i == count - 2 and trim_end > 0.0:
			b = b + end_dir * trim_end
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(local_pos, a, b)
		min_dist = minf(min_dist, local_pos.distance_to(closest))
	return min_dist


## Transform a trench-local point into a vehicle trench's own local frame:
## local_x = right, local_z = rear (+Z is ramp/exit, -Z is front parapet)
static func world_local_to_vehicle_pit_frame(local_pos: Vector2, vt: Dictionary) -> Vector2:
	var rel: Vector2 = local_pos - (vt["local_pos"] as Vector2)
	var yaw: float = float(vt["yaw_rad"])
	var c: float = cos(-yaw)
	var s: float = sin(-yaw)
	return Vector2(rel.x * c - rel.y * s, rel.x * s + rel.y * c)


## Returns exact sunken floor/ramp Y inside a vehicle trench, or +999.0 if outside.
static func sample_vehicle_trench_surface_y(local_pos: Vector2, margin: float = 0.0) -> float:
	var best_y: float = 999.0
	for vt: Dictionary in get_vehicle_trenches():
		var p: Vector2 = world_local_to_vehicle_pit_frame(local_pos, vt)
		var hw: float = float(vt["half_width"]) + margin
		var hl: float = float(vt["half_length"]) + margin
		var ramp_len: float = float(vt["ramp_length"])
		var floor_y: float = float(vt["floor_y"])

		if absf(p.x) <= hw and p.y >= -hl and p.y <= hl:
			best_y = minf(best_y, floor_y)
		elif absf(p.x) <= hw and p.y > hl and p.y <= hl + ramp_len:
			var t: float = clampf((p.y - hl) / maxf(ramp_len, 0.01), 0.0, 1.0)
			best_y = minf(best_y, lerpf(floor_y, 0.0, t))
	return best_y


static func distance_to_nearest_vehicle_trench(local_pos: Vector2) -> float:
	var min_d: float = 1e9
	for vt: Dictionary in get_vehicle_trenches():
		var p: Vector2 = world_local_to_vehicle_pit_frame(local_pos, vt)
		var hw: float = float(vt["half_width"])
		var hl: float = float(vt["half_length"])
		var ramp_len: float = float(vt["ramp_length"])
		var dx: float = maxf(0.0, absf(p.x) - hw)
		var dz: float = 0.0
		if p.y < -hl:
			dz = -hl - p.y
		elif p.y > hl + ramp_len:
			dz = p.y - (hl + ramp_len)
		min_d = minf(min_d, sqrt(dx * dx + dz * dz))
	return min_d


static func is_local_point_in_vehicle_trench(local_pos: Vector2, margin: float = 0.0) -> bool:
	return sample_vehicle_trench_surface_y(local_pos, margin) < 900.0


static func build_miter_strip_polys(half_width: float, trim_ends: float = 0.8) -> Dictionary:
	return build_miter_strip_for_polyline(get_centerline_points(), half_width, trim_ends, trim_ends)


static func build_miter_strip_for_polyline(
	points: PackedVector2Array,
	half_width: float,
	trim_start: float = 0.8,
	trim_end: float = 0.8
) -> Dictionary:
	var count: int = points.size()
	if count < 2:
		return {"left": PackedVector2Array(), "right": PackedVector2Array()}

	var trimmed: PackedVector2Array = points.duplicate()
	if trim_start > 0.0:
		var start_dir: Vector2 = (trimmed[1] - trimmed[0]).normalized()
		trimmed[0] = trimmed[0] + start_dir * trim_start
	if trim_end > 0.0:
		var end_dir: Vector2 = (trimmed[count - 2] - trimmed[count - 1]).normalized()
		trimmed[count - 1] = trimmed[count - 1] + end_dir * trim_end

	return {
		"left": get_offset_polyline(trimmed, half_width),
		"right": get_offset_polyline(trimmed, -half_width),
	}


static func is_point_inside_cached_strip(
	local_pos: Vector2,
	left_poly: PackedVector2Array,
	right_poly: PackedVector2Array
) -> bool:
	var count: int = mini(left_poly.size(), right_poly.size())
	for i: int in range(count - 1):
		var l0: Vector2 = left_poly[i]
		var l1: Vector2 = left_poly[i + 1]
		var r0: Vector2 = right_poly[i]
		var r1: Vector2 = right_poly[i + 1]
		if Geometry2D.point_is_inside_triangle(local_pos, l0, l1, r1):
			return true
		if Geometry2D.point_is_inside_triangle(local_pos, l0, r1, r0):
			return true
	return false


static func is_point_inside_miter_strip(
	local_pos: Vector2,
	half_width: float,
	trim_ends: float = 0.8
) -> bool:
	var polys: Dictionary = build_miter_strip_polys(half_width, trim_ends)
	return is_point_inside_cached_strip(
		local_pos,
		polys["left"] as PackedVector2Array,
		polys["right"] as PackedVector2Array
	)


static func get_offset_polyline(
	points: PackedVector2Array,
	left_offset: float,
	min_miter_denom: float = MIN_MITER_DENOM
) -> PackedVector2Array:
	var count: int = points.size()
	var result: PackedVector2Array = PackedVector2Array()
	if count < 2:
		return result

	result.resize(count)
	for i: int in range(count):
		if i == 0:
			var d0: Vector2 = (points[1] - points[0]).normalized()
			var n0: Vector2 = Vector2(-d0.y, d0.x)
			result[i] = points[0] + n0 * left_offset
		elif i == count - 1:
			var d_last: Vector2 = (points[count - 1] - points[count - 2]).normalized()
			var n_last: Vector2 = Vector2(-d_last.y, d_last.x)
			result[i] = points[i] + n_last * left_offset
		else:
			var d_in: Vector2 = (points[i] - points[i - 1]).normalized()
			var d_out: Vector2 = (points[i + 1] - points[i]).normalized()
			var n_in: Vector2 = Vector2(-d_in.y, d_in.x)
			var n_out: Vector2 = Vector2(-d_out.y, d_out.x)
			var miter_sum: Vector2 = n_in + n_out
			if miter_sum.length_squared() < 0.001:
				result[i] = points[i] + n_in * left_offset
			else:
				var miter_dir: Vector2 = miter_sum.normalized()
				var denom: float = maxf(n_in.dot(miter_dir), min_miter_denom)
				result[i] = points[i] + miter_dir * (left_offset / denom)

	return result


## 4 dug-in forward firing alcoves ("выступы-ячейки в земле") projecting from the front wall
## of the main trench, each equipped with compact wooden steps for firing and climbing out.
static func get_firing_bays() -> Array[Dictionary]:
	var pts: PackedVector2Array = get_centerline_points()
	var specs: Array[Dictionary] = [
		{"seg": 1, "t": 0.45},  # 1: Левый фланг
		{"seg": 3, "t": 0.20},  # 2: Лево-центральный выступ (перед перекрытой щелью)
		{"seg": 4, "t": 0.56},  # 3: Право-центральный участок
		{"seg": 5, "t": 0.50},  # 4: Правый фланг (ячейка гранатомётчика)
	]
	var bays: Array[Dictionary] = []
	for i: int in range(specs.size()):
		var seg: int = int(specs[i]["seg"])
		var t: float = float(specs[i]["t"])
		if seg < 0 or seg >= pts.size() - 1:
			continue
		var a: Vector2 = pts[seg]
		var b: Vector2 = pts[seg + 1]
		var seg_dir: Vector2 = (b - a).normalized()
		var fire_dir: Vector2 = Vector2(-seg_dir.y, seg_dir.x)
		if fire_dir.y > 0.0:
			fire_dir = -fire_dir
		var anchor: Vector2 = a.lerp(b, t)
		var front_pos: Vector2 = anchor + fire_dir * (CHANNEL_HALF_WIDTH + ALCOVE_DEPTH)
		var stand_pos: Vector2 = anchor + fire_dir * (CHANNEL_HALF_WIDTH + ALCOVE_DEPTH * 0.50)
		bays.append({
			"index": i + 1,
			"seg": seg,
			"t": t,
			"anchor": anchor,
			"local_pos": stand_pos,
			"step_pos": front_pos - fire_dir * 0.35,
			"front_pos": front_pos,
			"half_width": ALCOVE_HALF_WIDTH,
			"depth": ALCOVE_DEPTH,
			"dir": seg_dir,
			"fire_dir": fire_dir,
		})
	return bays


static func get_firing_positions_world(trench_pos_xz: Vector2) -> PackedVector2Array:
	var bays: Array[Dictionary] = get_firing_bays()
	var positions: PackedVector2Array = PackedVector2Array()
	positions.resize(bays.size())
	for i: int in range(bays.size()):
		positions[i] = trench_pos_xz + (bays[i]["local_pos"] as Vector2)
	return positions


static func is_local_point_in_firing_bay(
	local_pos: Vector2,
	radius: float = FIRING_BAY_RADIUS
) -> bool:
	var r_sq: float = radius * radius
	for bay: Dictionary in get_firing_bays():
		var b_pos: Vector2 = bay["local_pos"] as Vector2
		if local_pos.distance_squared_to(b_pos) <= r_sq:
			return true
	return false


static func is_local_point_in_trench_channel(local_pos: Vector2) -> bool:
	return distance_to_centerline(local_pos) <= TRENCH_CHANNEL_COVER_RADIUS


static func get_trench_posture(
	world_pos_xz: Vector2,
	trench_pos_xz: Vector2
) -> TrenchPosture:
	var local_pos: Vector2 = world_pos_xz - trench_pos_xz
	if is_local_point_in_firing_bay(local_pos):
		return TrenchPosture.FIRING_BAY
	if is_local_point_in_trench_channel(local_pos):
		return TrenchPosture.DEEP_COVER
	return TrenchPosture.OUTSIDE


static func snap_world_point_to_firing_bay(
	world_pos_xz: Vector2,
	trench_pos_xz: Vector2,
	snap_radius: float = FIRING_BAY_SNAP_RADIUS
) -> Vector2:
	var best_pos: Vector2 = world_pos_xz
	var best_dist: float = snap_radius
	for bay_world: Vector2 in get_firing_positions_world(trench_pos_xz):
		var d: float = world_pos_xz.distance_to(bay_world)
		if d <= best_dist:
			best_dist = d
			best_pos = bay_world
	return best_pos
