extends RefCounted
## One indexed surface per batch. UV2.x selects an atlas tile on solid meshes.
const TILE := 0
const PLASTER := 1
const STONE := 2
const OAK := 3
const STRAW := 4
const DIRT := 5
const PAVING := 6
const GRASS := 7
const MEADOW := 8
const SOLID := 9
const ROAD := 10
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK

var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var uvs := PackedVector2Array()
var extra := PackedVector2Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, surface: int, color := Color.WHITE, scale := 2.5) -> void:
	var n := vertices.size()
	var normal := (b - a).cross(d - a).normalized()
	var width := a.distance_to(b) / scale
	var height := a.distance_to(d) / scale
	vertices.append_array(PackedVector3Array([a, b, c, d]))
	uvs.append_array(PackedVector2Array([Vector2(0,height), Vector2(width,height), Vector2(width,0), Vector2.ZERO]))
	indices.append_array(PackedInt32Array([n, n+2, n+1, n, n+3, n+2]))
	for i in 4:
		normals.append(normal)
		extra.append(Vector2(surface, 0))
		colors.append(color)


func plane(p: Vector3, width: float, depth: float, surface: int, tint := Color.WHITE, scale := 3.0) -> void:
	var x := X * width * 0.5
	var z := Z * depth * 0.5
	quad(p-x+z, p+x+z, p+x-z, p-x-z, surface, tint, scale)


func box(base: Vector3, size: Vector3, surface: int, tint := Color.WHITE, scale := 2.5) -> void:
	var x := X * size.x * 0.5
	var z := Z * size.z * 0.5
	var h := Y * size.y
	var edges := [base-x+z, base+x+z, base+x-z, base-x-z]
	for i in 4:
		var a: Vector3 = edges[i]
		var b: Vector3 = edges[(i+1)%4]
		quad(a, b, b+h, a+h, surface, tint, scale)
	plane(base+h, size.x, size.z, surface, tint, scale)


func cylinder(base: Vector3, radius: float, top: float, height: float, tint: Color, sides := 12, surface := SOLID) -> void:
	var end := base + Y * height
	for i in sides:
		var a := X.rotated(Y, i*TAU/sides)
		var b := X.rotated(Y, (i+1)*TAU/sides)
		quad(base + b*radius, base + a*radius, end + a*top, end + b*top, surface, tint)
		if top > 0:
			quad(end+a*top, end+b*top, end, end, SOLID, tint)


func beam(a: Vector3, b: Vector3, thickness: float, tint: Color) -> void:
	var dir := (b-a).normalized()
	var x := dir.cross(Y if absf(dir.y) < 0.99 else Z).normalized() * thickness * 0.5
	var z := dir.cross(x)
	var corners := [x+z, z-x, -x-z, x-z]
	for i in 4:
		var p: Vector3 = corners[i]
		var q: Vector3 = corners[(i+1)%4]
		quad(a+p, a+q, b+q, b+p, OAK, tint)


func plant(p: Vector3, width: float, height: float, kind: int, tint: Color) -> void:
	var n := vertices.size()
	var offset := Vector2(kind % 2, floorf(kind * 0.5))
	for corner in [Vector2(0,1), Vector2(1,1), Vector2(1,0), Vector2(0,0)]:
		vertices.append(p)
		normals.append(Y)
		uvs.append((offset + Vector2(0.009,0.009) + corner * 0.982) * 0.5)
		extra.append(Vector2((corner.x - 0.5) * width, (0.969 - corner.y) * height))
		colors.append(tint)
	indices.append_array(PackedInt32Array([n,n+2,n+1,n,n+3,n+2]))


func mesh(material: Material) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = extra
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	result.surface_set_material(0, material)
	return result
