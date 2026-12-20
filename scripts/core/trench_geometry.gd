class_name TrenchGeometry
extends RefCounted

const CHANNEL_HALF_WIDTH: float = 0.95
const WALL_THICKNESS: float = 0.22
const WALL_HEIGHT: float = 1.18
const BERM_TOP_WIDTH: float = 0.45
const BERM_SLOPE_WIDTH: float = 0.60


static func get_centerline_points() -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(-24.8, 2.4),
		Vector2(-22.0, 2.4),
		Vector2(-22.0, -2.2),
		Vector2(-16.6, -2.2),
		Vector2(-16.6, 2.4),
		Vector2(-11.8, 2.4),
		Vector2(-11.8, -2.2),
		Vector2(-4.2, -2.2),
		Vector2(-4.2, 2.4),
		Vector2(4.2, 2.4),
		Vector2(4.2, -2.4),
		Vector2(10.8, -2.4),
		Vector2(10.8, 2.4),
		Vector2(15.6, 2.4),
		Vector2(15.6, -2.0),
		Vector2(23.4, -2.0),
		Vector2(23.4, 2.4),
		Vector2(26.2, 2.4),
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
				var denom: float = maxf(n_in.dot(miter_sum.normalized()), 0.5)
				var miter_dir: Vector2 = miter_sum.normalized()
				result[i] = points[i] + miter_dir * (left_offset / denom)

	return result
