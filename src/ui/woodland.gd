extends "res://src/ui/colony_mesh.gd"
## Mesh prototypes for umbrella pines, olives and cypress. All positions are
## in tree space and remain fixed as the player orbits the crown.
const LEAVES := 11
const SPRIG := 12
var rng := RandomNumberGenerator.new()


func limb(a: Vector3, b: Vector3, base: float, tip: float) -> void:
	var axis := (b-a).normalized()
	var first := axis.cross(X if absf(axis.x) < 0.9 else Z).normalized()
	for i in 7:
		var p := first.rotated(axis,i*TAU/7)
		var q := first.rotated(axis,(i+1)*TAU/7)
		quad(a+p*base,a+q*base,b+q*tip,b+p*tip,OAK,Color("a28771"),1.3)


func crown(p: Vector3, extent: Vector3, tint: Color) -> void:
	var previous := PackedVector3Array()
	for ring in 5:
		var phi := PI*(0.25*ring-0.5)
		var points := PackedVector3Array()
		for i in 7:
			var axis := X.rotated(Y,TAU*i/7)
			var offset := axis*cos(phi)*rng.randf_range(0.78,1.2) + Y*sin(phi)
			points.append(p+extent*offset)
		if ring > 0:
			for i in 7:
				var j := (i+1)%7
				var n := vertices.size()
				quad(previous[i],previous[j],points[j],points[i],LEAVES,tint)
				for k in range(n,n+4):
					normals[k] = ((vertices[k]-p)/extent).normalized()
		previous = points
	# Small leaf sprays break the silhouette, each oriented along its branch.
	for i in 62:
		var radial := X.rotated(Y,i*2.4)
		var axis := radial.cross(Y).normalized()
		var lift := rng.randf_range(-0.88,1.0)
		var outer := p + (radial*sqrt(1-lift*lift)+Y*lift)*extent
		var half := axis*extent.x*rng.randf_range(0.24,0.49)
		var rise := (Y*0.5+radial*rng.randf_range(-0.35,0.35))*extent.y
		var n := vertices.size()
		quad(outer-half-rise,outer+half-rise,outer+half+rise,outer-half+rise,SPRIG,tint)
		for k in range(n,n+4):
			normals[k] = ((vertices[k]-p)/extent+Y*0.38).normalized()
		uvs[n] = Vector2(0.006,0.994)
		uvs[n+1] = Vector2(0.494,0.994)
		uvs[n+2] = Vector2(0.494,0.506)
		uvs[n+3] = Vector2(0.006,0.506)


func tree(variant: int, material: Material) -> ArrayMesh:
	rng.seed = variant*133+263
	var olive := variant%3 == 1
	var cypress := variant%3 == 2
	var trunk := Vector3(0.4 if olive else 0.16,1.46 if olive else 3.9,-0.26)
	limb(-Y*0.3,trunk,0.36 if olive else 0.3,0.24)
	for i in 6:
		limb(Y*0.45,X.rotated(Y,i*TAU/6)*0.95-Y*0.1,0.22,0.07)
	if cypress:
		for i in 6:
			var size := 1.24-i*0.14
			crown(Y*(2+i*1.35),Vector3(size,1.9,size),Color("556736"))
		return mesh(material)
	var tint := Color("899568") if olive else Color("627234")
	for i in 9:
		var dir := X.rotated(Y,i*2.4+rng.randf_range(-0.22,0.22))
		var wide := rng.randf_range(1.6,2.85) if olive else rng.randf_range(2.8,4.4)
		if i == 8:
			wide = 0.35
		var lift := (3.3 if olive else 5.9)-wide*0.54+rng.randf_range(-0.4,0.4)
		var fork := trunk + dir*wide*0.57 + Y*lift*0.36
		var top := trunk + dir*wide + Y*lift
		limb(trunk,fork,0.16,0.108)
		limb(fork,top,0.11,0.036)
		var spur := top - dir*1.25 + dir.cross(Y)*0.69
		limb(fork,spur,0.076,0.024)
		var radius := rng.randf_range(1.65,2.25) if not olive else rng.randf_range(1.05,1.62)
		crown(top,Vector3(radius,1.11 if olive else 0.94,radius),tint*rng.randf_range(0.8,1.14))
		crown(spur,Vector3(1.1,0.82,1.14),tint*0.84)
	return mesh(material)
