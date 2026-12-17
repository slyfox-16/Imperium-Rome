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


## Index into DIRECTIONS of the step from `a` to the adjacent hex `b`, or -1
## when the two are not neighbors.
static func direction_to(a: Vector2i, b: Vector2i) -> int:
	return DIRECTIONS.find(b - a)


## Offset coordinates ("odd-r": odd rows sit half a hex to the right) are used
## to store rectangular maps and to write map files by hand. Everything else
## uses axial coordinates.
static func offset_to_axial(col: int, row: int) -> Vector2i:
	@warning_ignore("integer_division")
	return Vector2i(col - (row - (row & 1)) / 2, row)


static func axial_to_offset(hex: Vector2i) -> Vector2i:
	@warning_ignore("integer_division")
	return Vector2i(hex.x + (hex.y - (hex.y & 1)) / 2, hex.y)


## One key for the edge shared by two adjacent hexes, the same whichever hex
## comes first. Returns Vector3i(q, r, direction) with direction 0, 1 or 2, or
## Vector3i(0, 0, -1) when the hexes are not neighbors.
static func edge_key(a: Vector2i, b: Vector2i) -> Vector3i:
	var direction := direction_to(a, b)
	if direction < 0:
		return Vector3i(0, 0, -1)
	if direction >= 3:
		return Vector3i(b.x, b.y, direction - 3)
	return Vector3i(a.x, a.y, direction)


## The hex that contains a point in world units; the inverse of to_world().
static func from_world(point: Vector2, size: float) -> Vector2i:
	var q := (sqrt(3.0) / 3.0 * point.x - point.y / 3.0) / size
	var r := (2.0 / 3.0 * point.y) / size
	var s := -q - r
	var rq := roundf(q)
	var rr := roundf(r)
	var rs := roundf(s)
	var dq := absf(rq - q)
	var dr := absf(rr - r)
	var ds := absf(rs - s)
	if dq > dr and dq > ds:
		rq = -rr - rs
	elif dr > ds:
		rr = -rq - rs
	return Vector2i(int(rq), int(rr))
