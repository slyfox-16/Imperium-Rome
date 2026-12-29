extends Node3D

const Kit := preload("res://src/ui/roman_kit.gd")
const Colony := preload("res://src/sim/colony.gd")
const Roads := preload("res://src/sim/roads.gd")
const Woodland := preload("res://src/ui/woodland.gd")
var groves := {}
var prototypes: Array[Mesh] = []
var stands := {}
var outcrops: MeshInstance3D
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK

var solid := ShaderMaterial.new()
var foliage := ShaderMaterial.new()
var sun := DirectionalLight3D.new()
var env := Environment.new()
var town := Node3D.new()
var wagons := []
var walkers := []
var distance_walked := 0.0
var last_version := -1
var last_season := ""
var covers := {}
var groundcover := {}
var coverage := {}
var motion := true
var water_material := ShaderMaterial.new()
var loads := {}
var fields: MeshInstance3D
var gardens: MeshInstance3D
var streets_mesh: MeshInstance3D
var roads_drawn := {}
var land_signature := -1
var garden_signature := -1
var lots: Array[MeshInstance3D] = []
var completed: Array[int] = []
var road_count := 0
var channel_count := 0
var troops: Array[MeshInstance3D] = []
var uniforms := {}
var tours := []
var tour_day := -1
var preview := MeshInstance3D.new()
var preview_material := StandardMaterial3D.new()
var halo := TorusMesh.new()
var marker := MeshInstance3D.new()
var ships: Array[Node3D] = []
var skiff_mesh: Mesh
var fishing_boats := {}


static func ground(p: Vector2) -> Vector3:
	return Vector3(p.x, 0, p.y)


func _ready() -> void:
	solid.shader = preload("res://src/ui/stone.gdshader")
	solid.set_shader_parameter("buildings", preload("res://art/colony/masonry.png"))
	solid.set_shader_parameter("land", preload("res://art/colony/land.png"))
	foliage.shader = preload("res://src/ui/grove.gdshader")
	foliage.set_shader_parameter("foliage", preload("res://art/colony/grove.png"))
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color("6398c7")
	sky.sky_horizon_color = Color("e7e8dc")
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("eceeff")
	env.ambient_light_energy = 0.34
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 4.0
	env.fog_enabled = true
	env.fog_light_color = Color("d5deeb")
	env.fog_density = 0.00086
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.13
	env.adjustment_saturation = 1.05
	env.fog_sky_affect = 0.2
	env.ssao_enabled = true
	env.ssao_radius = 1.5
	env.ssao_intensity = 3.2
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	sun.rotation_degrees = Vector3(-37, -52, 0)
	sun.light_color = Color("ffe3b9")
	sun.light_energy = 1.8
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 130
	sun.shadow_bias = 0.032
	add_child(sun)
	add_child(town)
	_landscape()
	_make_movers()
	preview_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	preview_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	preview_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	preview.material_override = preview_material
	add_child(preview)
	halo.inner_radius = 0.959
	halo.outer_radius = 1.0
	marker.mesh = halo
	var gold := StandardMaterial3D.new()
	gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gold.albedo_color = Color("ffe39d")
	marker.material_override = gold
	add_child(marker)
	marker.hide()


func _instance(parent: Node, mesh: Mesh, pos := Vector3.ZERO) -> MeshInstance3D:
	var object := MeshInstance3D.new()
	object.mesh = mesh
	object.position = pos
	parent.add_child(object)
	return object


func sight_range(distance: float) -> void:
	env.fog_density = lerpf(0.00086,0.000075,smoothstep(80,290,distance))


func _height(x: float, z: float) -> float:
	var surf := 45.0 + 2.6*sin(x*0.069) + 1.4*sin(x*0.132)
	var beach := -1.8*smoothstep(40,2*surf-40,-z)-7.0*smoothstep(52,95,-z)
	var foothills := smoothstep(305,490,maxf(absf(x),z))
	var hills := 16+10*sin(x*0.028)+8*cos(z*0.023)+5*sin((x+z)*0.043)
	var headland := smoothstep(285,508,-z)*smoothstep(65,260,absf(x+120))
	return beach + hills*foothills*(1.0-smoothstep(35,185,-z)) + headland*(hills+15)


func _landscape() -> void:
	var land := Kit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 205
	# Use tight sections at the beach and a broad, open horizon behind it.
	var rows := []
	for z in range(-800,-84,12):
		rows.append(z)
	for z in range(-84,-40,2):
		rows.append(z)
	rows.append_array([-40,0,100,200,300])
	for z in range(306,750,8):
		rows.append(z)
	for x in range(-800,800,5):
		for i in range(1,rows.size()):
			var z: int = rows[i-1]
			var end: int = rows[i]
			var a := Vector3(x,_height(x,z),z)
			var b := Vector3(x+5,_height(x+5,z),z)
			var c := Vector3(x+5,_height(x+5,end),end)
			var d := Vector3(x,_height(x,end),end)
			land.quad(d,c,b,a,Kit.MEADOW,Color.WHITE,5)
	var coast_rng := RandomNumberGenerator.new()
	coast_rng.seed = 50
	for group in 59:
		var x := coast_rng.randf_range(-400,400)
		var z := -48.0-2.6*sin(x*0.069)-1.4*sin(x*0.132)
		var scale_factor := coast_rng.randf_range(0.38,2.1)
		for i in 12:
			var p := Vector3(x+coast_rng.randf_range(-4,4),-2.6,z+coast_rng.randf_range(-4,3))
			var size := scale_factor*coast_rng.randf_range(0.27,1.15)
			var tip := p+Vector3(size*0.31,1.32+size*0.77,size*0.18)
			var previous := p+X*size
			for k in range(1,9):
				var next := p+X.rotated(Y,k*TAU/8)*size*(1.0+0.2*sin(k*7.5))
				var a := previous.lerp(tip,0.36)+Y*(0.39+0.2*sin((k-1)*PI*0.5))
				var b := next.lerp(tip,0.36)+Y*(0.39+0.2*sin(k*PI*0.5))
				land.quad(previous,next,b,a,Kit.STONE,Color("ad9680"))
				land.quad(a,b,tip,tip,Kit.STONE,Color("baa288"))
				previous = next
	_instance(self,land.mesh(solid))
	var sea_mat := water_material
	sea_mat.shader = preload("res://src/ui/sea.gdshader")
	var water := PlaneMesh.new()
	water.size = Vector2(2000,1000)
	water.subdivide_width = 630
	water.subdivide_depth = 319
	water.material = sea_mat
	_instance(self,water,Vector3(0,-0.9,-540)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hull := Kit.new()
	hull.ship()
	var boat := hull.mesh(solid)
	for location in [Vector3(-72,-0.94,-136),Vector3(22,-0.94,-98),Vector3(182,-0.94,-144)]:
		var vessel := _instance(self,boat,location)
		vessel.rotation.y = rng.randf_range(-0.83,-0.52)
		ships.append(vessel)
	var canopy := ShaderMaterial.new()
	canopy.shader = preload("res://src/ui/canopy.gdshader")
	canopy.set_shader_parameter("grove",preload("res://art/colony/grove.png"))
	canopy.set_shader_parameter("bark",preload("res://art/colony/masonry.png"))
	for i in 3:
		prototypes.append(Woodland.new().tree(i,canopy))
	for i in 1350:
		var x := rng.randf_range(-435,435)
		var z := rng.randf_range(-27,435)
		if sin(x*0.061)+sin(z*0.076)+cos((z-x)*0.04) < -0.24:
			continue
		var type := i%3 if i%5 else 0
		var scale_factor := rng.randf_range(0.61,1.25)
		var basis := Basis(Y,rng.randf_range(-PI,PI)).scaled(Vector3.ONE*scale_factor)
		var index := Vector3i(floori(x/78),type,floori(z/78))
		if not groves.has(index):
			groves[index] = []
		groves[index].append(Transform3D(basis,Vector3(x,_height(x,z),z)))


func _forest(state: Colony, changed: Array) -> void:
	for index in groves:
		var tile := Rect2(index.x*78,index.z*78,78,78)
		if changed and not changed.any(func(bounds):return bounds.intersects(tile)):
			continue
		var transforms: Array = []
		for transform in groves[index]:
			var p := Vector2(transform.origin.x,transform.origin.z)
			if Roads.nearest(p,state.roads,3.8).is_finite():
				continue
			var clear := true
			for site in state.sites:
				if p.distance_to(Roads.point(site.pos)) < state.definitions[site.kind].radius+2 or (site.has("parcel") and Colony.Vicus.touches(site.parcel,p,1.3)):
					clear = false
					break
			if clear:
				transforms.append(transform)
		if not stands.has(index):
			var stand := MultiMeshInstance3D.new()
			stand.multimesh = MultiMesh.new()
			stand.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			stand.multimesh.mesh = prototypes[index.y]
			add_child(stand)
			stands[index] = stand
		var mesh: MultiMesh = stands[index].multimesh
		mesh.instance_count = transforms.size()
		for i in transforms.size():
			mesh.set_instance_transform(i,transforms[i])


func _outcrops(state: Colony) -> void:
	var rocks := Kit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 713
	for i in state.rules.deposits.size():
		var node: Array = state.rules.deposits[i]
		var p := Vector2(node[1],node[2])
		var exposed := true
		for site in state.sites:
			if site.vein == i or p.distance_to(Roads.point(site.pos)) < state.definitions[site.kind].radius+2:
				exposed = false
		if not exposed or Roads.nearest(p,state.roads,3.5).is_finite():
			continue
		for j in 18:
			var center := ground(p)+X.rotated(Y,rng.randf_range(0,TAU))*rng.randf_range(0,3.5)
			var radius := rng.randf_range(0.53,1.68)
			rocks.cylinder(center,radius,0.38*radius,radius*1.38,Color("978d77"),6,Kit.STONE)
	if outcrops:
		outcrops.queue_free()
		outcrops = null
	if not rocks.vertices.is_empty():
		outcrops = _instance(self,rocks.mesh(solid))


# Keep plant layout immutable. Only remesh cells touched by an edited
# road or building. A 48 m tile also gives the renderer useful culling.
func _greenery(state: Colony, changed: Array) -> void:
	_forest(state,changed)
	if not changed or state.rules.deposits.any(func(v):return changed.any(func(bounds):return bounds.has_point(Vector2(v[1],v[2])))):
		_outcrops(state)
	if groundcover.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = 501
		for i in 11200:
			var p := Vector2(rng.randf_range(-305,305),rng.randf_range(-29,310))
			if i>5200:
				p.y = rng.randf_range(-32,54)
			var key := Vector2i((p/48.0).floor())
			if not groundcover.has(key):
				groundcover[key] = []
			var size := rng.randf_range(0.9,2.3) if i<1950 else rng.randf_range(0.25,0.86)
			groundcover[key].append([p,size*rng.randf_range(0.8,1.3),size,2 if i<1950 else 3,rng.randf_range(0.66,1.0),i%6==0])
	for key in groundcover:
		var tile := Rect2(Vector2(key)*48.0,Vector2(48,48))
		if changed and not changed.any(func(bounds):return bounds.intersects(tile)):
			continue
		var roads := state.roads.filter(func(edge):return tile.intersects(Rect2(Roads.point(edge[0]),Vector2.ZERO).expand(Roads.point(edge[1])).grow(3)))
		var sites := state.sites.filter(func(lot):return lot.kind!="ruin" and tile.grow(55 if lot.has("parcel") else state.definitions[lot.kind].radius*1.2).has_point(Roads.point(lot.pos)))
		var signature := hash([roads,sites.map(func(s):return [s.kind,s.pos,s.get("parcel")])])
		if coverage.get(key)==signature:
			continue
		coverage[key] = signature
		if covers.has(key):
			covers[key].queue_free()
			covers.erase(key)
		var plants := Kit.new()
		for sample in groundcover[key]:
			var p: Vector2 = sample[0]
			if Roads.nearest(p,roads,2.0+sample[2]*0.15).is_finite():
				continue
			if sites.any(func(s):return Colony.Vicus.touches(s.parcel,p,0.3) if s.has("parcel") else p.distance_to(Roads.point(s.pos))<state.definitions[s.kind].radius*1.13):
				continue
			plants.plant(ground(p),sample[1],sample[2],sample[3],Color.WHITE*sample[4])
			if sample[5]:
				for j in 5:
					var nearby := p+Vector2.RIGHT.rotated(j*2.4)*(0.25+0.29*j)
					plants.plant(ground(nearby),0.9,0.6,3,Color("c4bb8c"))
		if not plants.vertices.is_empty():
			covers[key] = _instance(town,plants.mesh(foliage))
			covers[key].extra_cull_margin = 12


func _gardens(state: Colony) -> void:
	var wheat := Kit.new()
	var plants := Kit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 184
	for site in state.sites:
		var center := ground(Roads.point(site.pos))
		if site.kind=="garden" or site.kind=="house" and site.yard_type!="Courtyard":
			for j in 26:
				var p := Vector3(rng.randf_range(-3.2,3.2),0.1,rng.randf_range(-3.2,3.2)) if site.kind=="garden" else Vector3(rng.randf_range(1.6,4.0),0.1,rng.randf_range(0.25,3.75))
				plants.plant(center+p,1.3,1.05,2,Color("b7c977"))
		if site.kind == "farm" and site.built and state.day() <= 18 and state.civic.crop(state,site)!="Fallow":
			var crop: String = state.civic.crop(state,site)
			if site.has("parcel"):
				var points := Colony.Vicus.polygon(site.parcel)
				var bounds := Rect2(points[0],Vector2.ZERO)
				for point in points:
					bounds = bounds.expand(point)
				for i in ceili(bounds.size.x/0.85):
					for j in ceili(bounds.size.y/1.15):
						var p := bounds.position+Vector2(i*0.85,j*1.15)
						if Geometry2D.is_point_in_polygon(p,points):
							wheat.plant(ground(p)+Y*0.08,1.38,1.27,3 if crop in ["Wheat","Rye","Barley","Oats"] else 2,Color.WHITE)
				continue
			for i in 26:
				for j in 16:
					wheat.plant(center+Vector3(i*0.7-8.75,0.09,j*1.15-8.6),1.45,1.27,3 if crop in ["Wheat","Rye","Barley","Oats"] else 2,Color.WHITE if crop=="Wheat" else Color("bace82"))
		if site.kind == "house" and site.built:
			for i in 8:
				plants.plant(center+Vector3(3.24,2.1,i*0.46),2.13,1.28,2,Color("ddea95"))
		if site.built and site.kind in ["house","mill","oven","yard","granary"]:
			var edge: float = state.definitions[site.kind].radius*0.82
			for i in 25:
				var bias := rng.randf_range(-edge,edge)
				var pos := center+Vector3(edge,0,bias)
				if i % 2 == 0:
					pos = center+Vector3(bias,0,edge)
				if absf(bias) > 1.5:
					plants.plant(pos,1.3,rng.randf_range(0.45,1.08),2 if i%4 else 3,Color("d5ce95"))
	if gardens:
		gardens.queue_free()
		gardens = null
	if not plants.vertices.is_empty():
		gardens = _instance(town,plants.mesh(foliage))
		gardens.extra_cull_margin = 6
	if fields:
		fields.queue_free()
		fields = null
	if not wheat.vertices.is_empty():
		fields = _instance(town,wheat.mesh(foliage))
		fields.extra_cull_margin = 3


func refresh(state: Colony) -> void:
	if fields and state.day() > 18:
		fields.hide()
	if last_season != state.season():
		last_season = state.season()
		var dryness: float = [0.19,0.72,0.48,0.21][Colony.SEASONS.find(last_season)]
		solid.set_shader_parameter("dryness",dryness)
		sun.light_color = Color("fff4df") if last_season == "Winter" else Color("ffe3b9")
	if last_version == state.version:
		return
	tour_day = -1
	var reset := last_version < 0
	solid.set_shader_parameter("region_kind",float(["Coast","Valley","Highlands"].find(state.civic.d.options.terrain)))
	last_version = state.version
	var land := hash([state.civic.d.map_seed,state.sites.map(func(s):return [s.kind,s.pos,s.get("parcel")])])
	var changed := []
	if reset or road_count!=state.roads.size() or channel_count!=state.civic.d.channels.size():
		channel_count = state.civic.d.channels.size()
		changed = _streets(state)
		road_count = state.roads.size()
	if reset or land!=land_signature or changed:
		_greenery(state,[] if reset or land!=land_signature else changed)
		land_signature = land
	while lots.size() > state.sites.size():
		lots.pop_back().queue_free()
		completed.pop_back()
	for i in state.sites.size():
		var site: Dictionary = state.sites[i]
		var signature := hash([site.pos,site.kind,site.built,site.tier,site.extra,site.specialty,site.mode,site.herd,site.young,site.closed,site.get("parcel")])
		if i < lots.size() and not reset and completed[i] == signature:
			continue
		var kit := Kit.new()
		var tint: Color = [Color("f7e7d3"),Color.WHITE,Color("f2d4b7")][i%3]
		var yaw := 0.0
		if site.kind=="farm" and site.has("parcel"):
			var poly := Colony.Vicus.polygon(site.parcel)
			if not Geometry2D.is_polygon_clockwise(poly):
				poly.reverse()
			for k in poly.size():
				var a := ground(poly[k-1]-Roads.point(site.pos))
				var b := ground(poly[k]-Roads.point(site.pos))
				kit.quad(Y*0.04,a+Y*0.04,a.lerp(b,0.5)+Y*0.04,b+Y*0.04,Kit.DIRT,Color("bb9268") if site.built else Color("a0aa86"))
				kit.beam(a+Y*0.29,b+Y*0.29,0.18,Kit.WOOD)
				kit.box(b,Vector3(0.25,0.85,0.25),Kit.OAK)
		else:
			kit.building(site,state.definitions[site.kind].radius,tint)
		if site.kind=="house" and site.has("parcel"):
			var corners := Colony.Vicus.polygon(site.parcel)
			var center := Roads.point(site.pos)
			var front := corners[0].lerp(corners[1],0.5)-center
			yaw = atan2(front.x,front.y)
			for j in [1,2,3]:
				var a := ground(corners[j]-center).rotated(Y,-yaw)
				var b := ground(corners[(j+1)%4]-center).rotated(Y,-yaw)
				kit.beam(a+Y*0.64,b+Y*0.64,0.16,Kit.WOOD)
				var posts := ceili(a.distance_to(b)/3.3)
				for n in posts+1:
					kit.box(a.lerp(b,float(n)/posts),Vector3(0.2,1.05,0.2),Kit.OAK)
		var lot := _instance(town,kit.mesh(solid),ground(Roads.point(site.pos)))
		lot.rotation.y = yaw
		if i == lots.size():
			lots.append(lot)
			completed.append(signature)
		else:
			lots[i].queue_free()
			lots[i] = lot
			completed[i] = signature
	var crops := hash([state.year,land,state.sites.map(func(s):return [s.built,s.rotation,s.yard_type])])
	if not reset and crops==garden_signature:
		return
	garden_signature = crops
	_gardens(state)
	for boat in fishing_boats.values():
		boat.queue_free()
	fishing_boats.clear()
	for i in state.sites.size():
		if state.sites[i].kind == "fishery" and state.sites[i].built:
			fishing_boats[i] = _instance(town,skiff_mesh)


# Retain unedited segments and return only the footprints that need new vegetation.
func _streets(state: Colony) -> Array:
	if streets_mesh:
		streets_mesh.queue_free()
		streets_mesh = null
	var changed := []
	var keep := {}
	var rng := RandomNumberGenerator.new()
	for line in state.roads:
		var start := Roads.point(line[0])
		var end := Roads.point(line[1])
		var key := Rect2(start,end-start)
		keep[key] = true
		if roads_drawn.has(key):
			continue
		changed.append(key.abs().grow(4))
		var streets := Kit.new()
		rng.seed = hash(key)
		var a := ground(start)+Y*0.054
		var b := ground(end)+Y*0.054
		var side := (b-a).normalized().cross(Y)
		var span := side * (2.35 if line == state.roads[0] else 1.62)
		# Overlap the short segments slightly to close seams at bends.
		var lip := (b-a).normalized()*0.73
		streets.quad(a-lip-span,a-lip+span,b+lip+span,b+lip-span,Kit.ROAD,Color.WHITE,span.length()*2)
		for s: int in [-1,1]:
			var offset := side*s*0.83 + Y*0.016
			for i in int(a.distance_to(b)*1.2):
				var edge := a.lerp(b,rng.randf())+span*s*rng.randf_range(0.98,1.09)
				var width := rng.randf_range(0.04,0.24)
				streets.box(edge-Y*0.05,Vector3(width,0.08,width*1.3),Kit.STONE,Color("b5a087"))
				var w := side*rng.randf_range(0.04,0.095)
				var from := a.lerp(b,rng.randf()) + offset
				var to := from.move_toward(b+offset,rng.randf_range(0.2,1.1))
				streets.quad(from-w,from+w,to+w,to-w,Kit.DIRT,Color("e0cdaa"))
		roads_drawn[key] = _instance(town,streets.mesh(solid))
	for key in roads_drawn.keys():
		if not keep.has(key):
			changed.append(key.abs().grow(4))
			roads_drawn[key].queue_free()
			roads_drawn.erase(key)
	if state.civic.d.channels.is_empty():
		return changed
	var streets := Kit.new()
	for canal in state.civic.d.channels:
		var a := ground(Roads.point(canal[0]))+Y*0.093
		var b := ground(Roads.point(canal[1]))+Y*0.093
		var edge := (b-a).normalized().cross(Y)*1.35
		streets.quad(a-edge,a+edge,b+edge,b-edge,Kit.SOLID,Color("548e91"))
		for side: int in [-1,1]:
			streets.beam(a+edge*side,b+edge*side,0.32,Color("938267"))
		for road in state.roads:
			var p: Variant = Geometry2D.segment_intersects_segment(Roads.point(canal[0]),Roads.point(canal[1]),Roads.point(road[0]),Roads.point(road[1]))
			if p==null:
				continue
			var along := (ground(Roads.point(road[1]))-ground(Roads.point(road[0]))).normalized()
			var cross := along.cross(Y)*1.86
			for i in 16:
				var center := ground(p)+along*(i-7.5)*0.4+Y*0.18
				streets.beam(center-cross,center+cross,0.38,Kit.WOOD)
	streets_mesh = _instance(town, streets.mesh(solid))
	return changed


func highlight(state: Colony, id: int) -> void:
	marker.visible = id >= 0
	if id >= 0:
		var site: Dictionary = state.sites[id]
		if site.has("parcel"):
			var corners := Colony.Vicus.polygon(site.parcel)
			var boundary := Kit.new()
			for j in corners.size():
				boundary.beam(ground(corners[j-1])+Y*0.83,ground(corners[j])+Y*0.83,0.27,Color.WHITE)
			marker.transform = Transform3D.IDENTITY
			marker.mesh = boundary.mesh(solid)
			return
		marker.mesh = halo
		marker.position = ground(Roads.point(site.pos))+Y*0.16
		var r: float = state.definitions[site.kind].radius
		marker.scale = Vector3(r,1,r)


func show_plan(p: Vector2, radius: float, start: Vector2, valid: bool, survey := false) -> void:
	preview.visible = true
	preview_material.albedo_color = Color(0.56,0.94,0.61,0.63) if valid else Color(0.98,0.25,0.11,0.65)
	var mesh := Kit.new()
	if survey:
		var origin := ground(p)+Y*0.36
		for i in 60:
			var a := X.rotated(Y,i*TAU/60)
			var b := X.rotated(Y,(i+1)*TAU/60)
			var r := Colony.SURVEY_RADIUS
			mesh.quad(origin+a*r,origin+b*r,origin+b*(r-1.1),origin+a*(r-1.1),Kit.SOLID)
		mesh.plane(origin,5,5,Kit.SOLID)
	elif not start.is_finite() or start == p:
		mesh.plane(ground(p)+Y*0.2,radius*1.8,radius*1.8,Kit.SOLID)
	else:
		var a := ground(start)+Y*0.2
		var b := ground(p)+Y*0.2
		var offset := (b-a).normalized().cross(Y)*1.62
		mesh.quad(a-offset,a+offset,b+offset,b-offset,Kit.SOLID)
	preview.mesh = mesh.mesh(preview_material)


func field_outline(shape: Array, valid: bool) -> void:
	preview.visible = true
	preview_material.albedo_color = Color("85de99") if valid else Color("ff7347")
	var mesh := Kit.new()
	for i in shape.size():
		var p := ground(Roads.point(shape[i]))+Y*0.28
		mesh.beam(ground(Roads.point(shape[i-1]))+Y*0.28,p,0.49,Color.WHITE)
		var size := 3.0 if i==0 else 1.3
		mesh.plane(p,size,size,Kit.SOLID)
	preview.mesh = mesh.mesh(preview_material)


func show_vicus(plan: Dictionary) -> void:
	preview.visible = true
	preview_material.albedo_color = Color(0.49,0.92,0.65,0.62)
	var mesh := Kit.new()
	for edge in plan.lines:
		var a := ground(Roads.point(edge[0]))+Y*0.22
		var b := ground(Roads.point(edge[1]))+Y*0.22
		var offset := (b-a).normalized().cross(Y)*1.62
		mesh.quad(a-offset,a+offset,b+offset,b-offset,Kit.SOLID)
	for home in plan.homes:
		var corners := Colony.Vicus.polygon(home.parcel)
		for i in corners.size():
			var a := ground(corners[i-1])+Y*0.23
			var b := ground(corners[i])+Y*0.23
			mesh.beam(a,b,0.36,Color.WHITE)
		mesh.plane(ground(Roads.point(home.pos))+Y*0.23,7,7,Kit.SOLID)
	preview.mesh = mesh.mesh(preview_material)


func _make_movers() -> void:
	for color in ["Red","Blue","Gold"]:
		var unit := Kit.new()
		unit.legionary({"Red":Kit.RED,"Blue":Color("344e69"),"Gold":Color("b78636")}[color])
		uniforms[color] = unit.mesh(solid)
	var skiff := Kit.new()
	skiff.skiff()
	skiff_mesh = skiff.mesh(solid)
	var cart := Kit.new()
	cart.wagon()
	var wagon := cart.mesh(solid)
	var cargo := Kit.new()
	cargo.sacks(Vector3(-0.72,0.92,-0.8),7)
	var cargo_mesh := cargo.mesh(solid)
	loads.sacks = cargo_mesh
	var timber := Kit.new()
	for k in 5:
		timber.box(Vector3(-0.62+k*0.32,1.1,-0.3),Vector3(0.29,0.38,2.5),Kit.OAK)
	loads.timber = timber.mesh(solid)
	var arms := Kit.new()
	for k in 5:
		var base := Vector3(k*0.22-0.55,0.9,-0.56)
		arms.beam(base,base+Vector3(0.07,1.48,1.4),0.08,Kit.WOOD)
		arms.box(base+Vector3(0.07,1.47,1.39),Vector3(0.12,0.31,0.13),Kit.SOLID,Kit.CREAM)
	arms.box(Vector3(-0.19,0.93,0.25),Vector3(1.1,0.77,0.12),Kit.SOLID,Kit.RED)
	loads.arms = arms.mesh(solid)
	for i in 4:
		var vehicle := _instance(self,wagon)
		_instance(vehicle,cargo_mesh).scale = Vector3(0.68,0.82,0.8)
		wagons.append(vehicle)
	var legs := Kit.new()
	legs.box(Vector3(0,-0.65,0),Vector3(0.13,0.66,0.14),Kit.SOLID,Color("986449"))
	legs.box(Vector3(0,-0.69,0.05),Vector3(0.16,0.09,0.26),Kit.OAK)
	var limb := legs.mesh(solid)
	for i in 26:
		var body := Kit.new()
		body.citizen([Color("dcbd85"),Color("9c3c1b"),Color("f8ebd6"),Color("536b73")][i%4])
		var person := _instance(self,body.mesh(solid))
		for s: int in [-1,1]:
			_instance(person,limb,Vector3(s*0.114,0.71,0))
		walkers.append(person)


func _patrols(state: Colony) -> void:
	if tour_day==state.civic.date(state):
		return
	tour_day = state.civic.date(state)
	tours.clear()
	for i in state.sites.size():
		var lot: Dictionary = state.sites[i]
		if lot.patrol<0 or lot.patrol>=state.sites.size() or not lot.workforce:
			continue
		var path := state.network.route(i,lot.patrol)
		if path.size()>1:
			tours.append({"path":path,"length":Roads.length(path)})


func _formation(state: Colony) -> void:
	var d: Dictionary = state.civic.d
	var count := mini(48,3*(d.militia.size()+int(d.guard)+2*int(d.mercs)))
	while troops.size()<count:
		troops.append(_instance(town,uniforms[d.standard]))
	if count==0:
		for unit in troops:
			unit.hide()
		return
	var home := state.index_of("yard")
	var rally := int(d.rally) if d.rally>=0 else home
	var path := state.network.route(home,rally)
	var pos := Roads.point(state.sites[rally].pos)+Vector2(0,8)
	if path:
		var meters := Roads.length(path)
		var remaining := maxf(0.0,(float(d.arrive)-state.civic.date(state)-float(state.tick%state.TICKS)/state.TICKS)*(160 if d.march=="Run" else 80))
		pos = Roads.position(path,maxf(0,meters-remaining))
	var columns := 3 if d.line=="Deep" else 6
	for i in troops.size():
		var unit := troops[i]
		unit.visible = i<count
		if i>=count:
			continue
		if unit.mesh!=uniforms[d.standard]:
			unit.mesh = uniforms[d.standard]
		unit.rotation.y = PI*0.5 if d.facing=="East" else -PI*0.5
		var offset := Vector2(floorf(float(i)/columns)*1.13,(i%columns-(columns-1)*0.5)*(1.18 if columns==3 else 1.82))
		unit.position = ground(pos+offset)+Y*0.115


func animate(state: Colony, fraction: float, seconds: float) -> void:
	for i in ships.size():
		var phase := Time.get_ticks_msec()*0.001 + i if motion else 0.0
		ships[i].position.y = -0.88+sin(phase*1.2)*0.085
		ships[i].rotation.z = sin(phase*0.92)*0.033
	for i in walkers.size():
		walkers[i].visible = i < state.sites.size()*3
	if state.ready_to_found():
		for unit in troops:
			unit.hide()
		for wagon in wagons:
			wagon.hide()
		return
	_patrols(state)
	_formation(state)
	water_material.set_shader_parameter("movement",float(motion))
	water_material.set_shader_parameter("skiff",Vector2(9999,9999))
	for i in fishing_boats:
		var boat: Node3D = fishing_boats[i]
		var dock: Dictionary = state.sites[i]
		var phase := (state.tick+fraction)*TAU/Colony.TICKS if dock.staff > 0 else 0.0
		boat.position = Vector3(dock.pos[0]+2.6+sin(phase)*5.0,-0.91,-65.0-17*(1-cos(phase)))
		boat.rotation.y = atan2(5*cos(phase),-17*sin(phase))
		boat.rotation.z = sin(Time.get_ticks_msec()*0.0016+i)*0.055 if motion else 0.0
		if dock.staff:
			water_material.set_shader_parameter("skiff",Vector2(boat.position.x,boat.position.z))
	distance_walked += seconds
	for i in wagons.size():
		var wagon: Node3D = wagons[i]
		var cart: Dictionary = state.carts[i]
		wagon.visible = i < state.sites[state.index_of("yard")].staff
		if not wagon.visible:
			continue
		wagon.get_child(0).visible = cart.job.get("loaded", false)
		if cart.job.is_empty():
			var path := state.network.route(cart.at,cart.at)
			if not path.is_empty():
				wagon.position = ground(Roads.point(path[0])) + X*(i-0.5)*5.6 + Y*0.085
				wagon.rotation.y = 1.57
			continue
		var job: Dictionary = cart.job
		var cargo: MeshInstance3D = wagon.get_child(0)
		cargo.mesh = loads.arms if job.item in Colony.Levy.FREIGHT else (loads.timber if job.item in ["wood","logs"] else loads.sacks)
		var progress := float(job.distance)
		if not state.blocked(cart):
			progress += fraction*state.cart_speed()
		var p := Roads.position(job.path,progress)
		var next := Roads.position(job.path,progress+0.3)
		wagon.position = ground(p)+Y*0.08
		if p != next:
			wagon.rotation.y = atan2(next.x-p.x,next.y-p.y)
	for i in walkers.size():
		var person: Node3D = walkers[i]
		if i<state.porters.size():
			var load: Dictionary = state.porters[i]
			var at := Roads.position(load.path,load.distance)
			var next := Roads.position(load.path,load.distance+0.4)
			person.position = ground(at)+Y*0.1-X*0.53
			person.rotation.y = atan2(next.x-at.x,next.y-at.y)
			person.get_child(0).rotation.x = sin(distance_walked*7.2)*0.4
			person.get_child(1).rotation.x = -person.get_child(0).rotation.x
			continue
		if i<tours.size():
			var patrol: Dictionary = tours[i]
			var meters := float(patrol.length)
			var elapsed := fposmod(distance_walked*1.42+i*3.77,2*meters)
			var progress := minf(elapsed,2*meters-elapsed)
			var at := Roads.position(patrol.path,progress)
			var next := Roads.position(patrol.path,progress+0.28)
			person.position = ground(at)+Y*0.102+X*0.47
			person.rotation.y = atan2(next.x-at.x,next.y-at.y)+(PI if elapsed>meters else 0)
			person.get_child(0).rotation.x = sin(distance_walked*6)*0.46
			person.get_child(1).rotation.x = -person.get_child(0).rotation.x
			continue
		var road: Array = state.roads[i % state.roads.size()]
		var a := Roads.point(road[0])
		var b := Roads.point(road[1])
		var length := a.distance_to(b)
		var phase := fposmod(distance_walked*(1.04+0.08*(i%5))+i*13.7,2*length)
		var dir := (b-a).normalized()
		var pos := a + dir*minf(phase,2*length-phase) + dir.orthogonal()*(1.22 if i%2 else -1.14)
		person.position = ground(pos) + Y*0.092
		person.rotation.y = atan2(dir.x,dir.y) + (PI if phase > length else 0.0)
		var stride := sin(distance_walked*6.8+i)*0.46
		person.get_child(0).rotation.x = stride
		person.get_child(1).rotation.x = -stride
