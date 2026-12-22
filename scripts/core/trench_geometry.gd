class_name TrenchGeometry
extends RefCounted

enum TrenchPosture {
	OUTSIDE,
	DEEP_COVER,
	FIRING_BAY,
}

const CHANNEL_HALF_WIDTH: float = 1.20
const WALL_THICKNESS: float = 0.26
const TRENCH_FLOOR_Y: float = -1.15
const FIRING_STEP_Y: float = -0.67
const WALL_TOP_Y: float = 0.14
const BERM_TOP_WIDTH: float = 0.58
const BERM_MID_WIDTH: float = 1.15
const BERM_SLOPE_WIDTH: float = 1.55
const MIN_MITER_DENOM: float = 0.42
const FIRING_BAY_RADIUS: float = 1.65
const FIRING_BAY_SNAP_RADIUS: float = 1.95
const TRENCH_CHANNEL_COVER_RADIUS: float = CHANNEL_HALF_WIDTH + WALL_THICKNESS + 0.45


static func get_centerline_points() -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(-48.0, 5.6),
		Vector2(-42.5, 2.4),
		Vector2(-38.5, -4.2),
		Vector2(-29.0, -4.2),
		Vector2(-31.2, 3.8),
		Vector2(-19.5, 4.4),
		Vector2(-15.8, -4.8),
		Vector2(-4.2, -3.2),
		Vector2(-2.0, 4.4),
		Vector2(6.0, 4.4),
		Vector2(8.2, -5.4),
		Vector2(20.0, -4.6),
		Vector2(17.8, 4.0),
		Vector2(28.5, 3.8),
		Vector2(32.8, -3.6),
		Vector2(44.5, -2.2),
		Vector2(47.8, 5.0),
		Vector2(52.5, 7.0),
	])


static func distance_to_centerline(local_pos: Vector2) -> float:
	var points: PackedVector2Array = get_centerline_points()
	var min_dist: float = 1e9
	for i: int in range(points.size() - 1):
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(local_pos, points[i], points[i + 1])
		min_dist = minf(min_dist, local_pos.distance_to(closest))
	return min_dist


static func distance_to_dug_channel(local_pos: Vector2) -> float:
	var points: PackedVector2Array = get_centerline_points()
	var count: int = points.size()
	if count < 2:
		return 1e9

	# Trim 0.8m off entrance tips so entrance ramps meet surrounding terrain cleanly
	var start_dir: Vector2 = (points[1] - points[0]).normalized()
	var end_dir: Vector2 = (points[count - 2] - points[count - 1]).normalized()
	var min_dist: float = 1e9
	for i: int in range(count - 1):
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		if i == 0:
			a = a + start_dir * 0.8
		if i == count - 2:
			b = b + end_dir * 0.8
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(local_pos, a, b)
		min_dist = minf(min_dist, local_pos.distance_to(closest))
	return min_dist


static func build_miter_strip_polys(half_width: float, trim_ends: float = 0.8) -> Dictionary:
	var points: PackedVector2Array = get_centerline_points()
	var count: int = points.size()
	if count < 2:
		return {"left": PackedVector2Array(), "right": PackedVector2Array()}

	var trimmed: PackedVector2Array = points.duplicate()
	if trim_ends > 0.0:
		var start_dir: Vector2 = (trimmed[1] - trimmed[0]).normalized()
		var end_dir: Vector2 = (trimmed[count - 2] - trimmed[count - 1]).normalized()
		trimmed[0] = trimmed[0] + start_dir * trim_ends
		trimmed[count - 1] = trimmed[count - 1] + end_dir * trim_ends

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


static func get_firing_bays() -> Array[Dictionary]:
	var pts: PackedVector2Array = get_centerline_points()
	var specs: Array[Dictionary] = [
		{"seg": 2, "t": 0.28},
		{"seg": 2, "t": 0.72},
		{"seg": 6, "t": 0.30},
		{"seg": 6, "t": 0.70},
		{"seg": 8, "t": 0.50},
		{"seg": 10, "t": 0.30},
		{"seg": 10, "t": 0.70},
		{"seg": 14, "t": 0.30},
		{"seg": 14, "t": 0.70},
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
		var center_pos: Vector2 = a.lerp(b, t)
		bays.append({
			"index": i + 1,
			"local_pos": center_pos,
			"step_pos": center_pos + fire_dir * 0.42,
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
