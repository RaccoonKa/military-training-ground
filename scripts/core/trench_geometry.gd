class_name TrenchGeometry
extends RefCounted

const CHANNEL_HALF_WIDTH: float = 1.20
const WALL_THICKNESS: float = 0.26
const TRENCH_FLOOR_Y: float = -1.15
const WALL_TOP_Y: float = 0.14
const BERM_TOP_WIDTH: float = 0.90
const BERM_SLOPE_WIDTH: float = 1.95
const MIN_MITER_DENOM: float = 0.42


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


static func get_offset_polyline(points: PackedVector2Array, left_offset: float) -> PackedVector2Array:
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
				var denom: float = maxf(n_in.dot(miter_dir), MIN_MITER_DENOM)
				result[i] = points[i] + miter_dir * (left_offset / denom)

	return result
