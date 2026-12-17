extends RefCounted
## Helpers that add simple low-poly shapes to a SurfaceTool. All of the
## game's models are built from these in code.
##
## Triangles are wound clockwise seen from outside, which is Godot's front.


## Corner `index` (0 to 5) of a pointy-top hex of radius `size`, on the
## ground plane. Corner 0 is the upper right one; they go clockwise seen
## from above.
static func hex_corner(index: int, size: float) -> Vector3:
	var angle := deg_to_rad(60.0 * index - 30.0)
	return Vector3(cos(angle) * size, 0.0, sin(angle) * size)


## A hexagonal column from `bottom` up to `top`, centred on (x, z).
static func add_hex_prism(st: SurfaceTool, centre: Vector3, size: float, top: float, bottom: float, top_color: Color, side_color: Color) -> void:
	var up := Vector3(centre.x, top, centre.z)
	for i in 6:
		var a := hex_corner(i, size)
		var b := hex_corner((i + 1) % 6, size)
		var a_top := up + a
		var b_top := up + b
		_triangle(st, up, a_top, b_top, top_color)
		var a_low := Vector3(a_top.x, bottom, a_top.z)
		var b_low := Vector3(b_top.x, bottom, b_top.z)
		_triangle(st, b_top, a_top, a_low, side_color)
		_triangle(st, b_top, a_low, b_low, side_color)


## A cone or pyramid standing on `base`, with no floor.
static func add_cone(st: SurfaceTool, base: Vector3, radius: float, height: float, sides: int, base_color: Color, tip_color: Color, turn: float = 0.0) -> void:
	var apex := base + Vector3(0.0, height, 0.0)
	for i in sides:
		var a := base + _ring(i, sides, radius, turn)
		var b := base + _ring(i + 1, sides, radius, turn)
		st.set_color(tip_color)
		st.add_vertex(apex)
		st.set_color(base_color)
		st.add_vertex(a)
		st.add_vertex(b)


## An upright box standing on `base`, with no floor. `turn` is in radians.
static func add_box(st: SurfaceTool, base: Vector3, half_width: float, half_depth: float, height: float, color: Color, turn: float = 0.0) -> void:
	var corners: Array[Vector3] = []
	for offset in [Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]:
		var point := Vector2(offset.x * half_width, offset.y * half_depth).rotated(turn)
		corners.append(base + Vector3(point.x, 0.0, point.y))
	var lift := Vector3(0.0, height, 0.0)
	for i in 4:
		var a := corners[i]
		var b := corners[(i + 1) % 4]
		_triangle(st, b + lift, a + lift, a, color.darkened(0.12 * (i % 2)))
		_triangle(st, b + lift, a, b, color.darkened(0.12 * (i % 2)))
	_triangle(st, corners[0] + lift, corners[1] + lift, corners[2] + lift, color)
	_triangle(st, corners[0] + lift, corners[2] + lift, corners[3] + lift, color)


## A flat strip lying on the ground from `from` to `to`.
static func add_strip(st: SurfaceTool, from: Vector3, to: Vector3, width: float, color: Color) -> void:
	var side := (to - from).cross(Vector3.UP).normalized() * width * 0.5
	_triangle(st, from + side, from - side, to - side, color)
	_triangle(st, from + side, to - side, to + side, color)


## The material every generated mesh uses: colours come from the vertices.
static func vertex_color_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	return material


static func _ring(index: int, sides: int, radius: float, turn: float) -> Vector3:
	var angle := TAU * index / sides + turn
	return Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)


static func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	st.set_color(color)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
