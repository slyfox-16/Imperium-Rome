extends RefCounted
## Hex grid math on axial coordinates (q, r), stored as Vector2i(q, r).
##
## Pure functions only. Nothing here may touch nodes, rendering or input, so
## the simulation can run headless in tests and in AI-versus-AI games.

const DIRECTIONS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1),
	Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1),
]


static func neighbors(hex: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for direction in DIRECTIONS:
		result.append(hex + direction)
	return result


static func distance(a: Vector2i, b: Vector2i) -> int:
	var dq := a.x - b.x
	var dr := a.y - b.y
	return (absi(dq) + absi(dr) + absi(dq + dr)) / 2


## Every hex within `radius` steps of `center`, including `center` itself.
static func in_range(center: Vector2i, radius: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for dq in range(-radius, radius + 1):
		var r_min := maxi(-radius, -dq - radius)
		var r_max := mini(radius, -dq + radius)
		for dr in range(r_min, r_max + 1):
			result.append(center + Vector2i(dq, dr))
	return result


## Centre of a pointy-top hex in world units, for the presentation layer.
static func to_world(hex: Vector2i, size: float) -> Vector2:
	var x := size * sqrt(3.0) * (hex.x + hex.y / 2.0)
	var y := size * 1.5 * hex.y
	return Vector2(x, y)
