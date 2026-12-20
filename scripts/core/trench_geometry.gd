class_name TrenchGeometry
extends RefCounted

const CHANNEL_HALF_WIDTH: float = 1.15
const WALL_THICKNESS: float = 0.26
const WALL_HEIGHT: float = 1.28
const BERM_TOP_WIDTH: float = 0.55
const BERM_SLOPE_WIDTH: float = 0.75
const MIN_MITER_DENOM: float = 0.42


static func get_centerline_points() -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(-44.0, 5.2),
		Vector2(-39.5, 2.2),
		Vector2(-36.0, -3.8),
		Vector2(-27.0, -3.8),
		Vector2(-29.0, 3.6),
		Vector2(-18.5, 4.2),
		Vector2(-15.0, -4.4),
		Vector2(-4.0, -3.0),
		Vector2(-2.0, 4.0),
		Vector2(5.5, 4.0),
		Vector2(7.5, -5.0),
		Vector2(18.5, -4.4),
		Vector2(16.5, 3.8),
		Vector2(26.5, 3.6),
		Vector2(30.5, -3.4),
		Vector2(41.5, -2.0),
		Vector2(44.5, 4.8),
		Vector2(49.0, 6.6),
	])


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
