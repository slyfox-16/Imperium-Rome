extends Node3D

const Kit := preload("res://src/ui/roman_kit.gd")
const Colony := preload("res://src/sim/colony.gd")
const Roads := preload("res://src/sim/roads.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK

var solid := ShaderMaterial.new()
var foliage := ShaderMaterial.new()
var sun := DirectionalLight3D.new()
var town := Node3D.new()
var wagons := []
var walkers := []
var distance_walked := 0.0
var last_version := -1
var last_season := ""
var covers: MeshInstance3D
var fields: MeshInstance3D
var gardens: MeshInstance3D
var streets_mesh: MeshInstance3D
var lots: Array[MeshInstance3D] = []
var completed: Array[bool] = []
var road_count := 0
var preview := MeshInstance3D.new()
var preview_material := StandardMaterial3D.new()
var marker := MeshInstance3D.new()
var ships: Array[Node3D] = []


static func ground(p: Vector2) -> Vector3:
	return Vector3(p.x, 0, p.y)


func _ready() -> void:
	solid.shader = preload("res://src/ui/stone.gdshader")
	solid.set_shader_parameter("buildings", preload("res://art/colony/masonry.png"))
	solid.set_shader_parameter("land", preload("res://art/colony/land.png"))
	foliage.shader = preload("res://src/ui/grove.gdshader")
	foliage.set_shader_parameter("foliage", preload("res://art/colony/grove.png"))
	var env := Environment.new()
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
	env.fog_density = 0.00062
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
	var halo := TorusMesh.new()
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


func _height(x: float, z: float) -> float:
	var coast := smoothstep(26, 86, -z) * -18
	var outside := smoothstep(74, 160, maxf(absf(x), z))
	var hills := 14.0 + 5.0*sin(x*0.082) + 8.0*cos(z*0.056) + 2.4*sin((x+z)*0.187)
	if z < -90:
		outside *= 1.0 - smoothstep(115,215,-z)
	var far_shore := smoothstep(180,335,-z) * (14 + 4*cos(x*0.041) + hills*0.55)
	return coast + hills * outside + far_shore


func _landscape() -> void:
	var land := Kit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 205
	land.plane(Vector3(0,0,25.5), 150, 105, Kit.MEADOW, Color.WHITE, 5.4)
	for x in range(-365,365,5):
		for z in range(-427,253,5):
			if x >= -75 and x < 75 and z >= -27 and z < 78:
				continue
			var a := Vector3(x, _height(x,z),z)
			var b := Vector3(x+5, _height(x+5,z),z)
			var c := Vector3(x+5, _height(x+5,z+5),z+5)
			var d := Vector3(x, _height(x,z+5),z+5)
			var tint := Color("b1bd98") if z < -140 else Color.WHITE
			land.quad(d,c,b,a,Kit.MEADOW,tint,5.0)
	var previous := Vector3(2,0.064,-27)
	for i in range(28,61):
		var x := 2.0+pow((i-27)/33.0,1.4)*16
		var point := Vector3(x,_height(x,-i)+0.12,-i)
		land.quad(previous-X*2.2,previous+X*2.2,point+X*2.2,point-X*2.2,Kit.DIRT)
		previous = point
	for i in range(18):
		land.box(Vector3(18,-10.2,-59-i),Vector3(4,0.47,0.98),Kit.OAK)
		if i % 4 == 0:
			for s: int in [-1,1]:
				land.cylinder(Vector3(18+s*1.9,-10.5,-59-i),0.15,0.15,1.4,Kit.WOOD,8,Kit.OAK)
	_instance(self, land.mesh(solid))
	var sea_mat := ShaderMaterial.new()
	sea_mat.shader = preload("res://src/ui/sea.gdshader")
	sea_mat.set_shader_parameter("ripples", preload("res://art/colony/land.png"))
	var sea := Kit.new()
	sea.plane(Vector3(0,-10.34,-100), 780,630, Kit.SOLID, Color.WHITE,1)
	_instance(self, sea.mesh(sea_mat)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hull := Kit.new()
	hull.ship()
	var boat := hull.mesh(solid)
	for location in [Vector3(-5,-10.28,-157),Vector3(26,-10.28,-128)]:
		var vessel := _instance(self,boat,location)
		vessel.scale *= 1.12
		vessel.rotation.y = rng.randf_range(-0.83,-0.52)
		ships.append(vessel)
	var forest := Kit.new()
	for i in 2700:
		var x := rng.randf_range(-230,230)
		var z := rng.randf_range(-180,168)
		if absf(x)<78 and z>-31 and z<78:
			continue
		if z < -25 and z > -66 and x > -38 and x < 36:
			continue
		var y := _height(x,z)
		if y < -9.8:
			continue
		var size := rng.randf_range(4,13)
		forest.plant(Vector3(x,y-0.34,z),size*1.12,size,i%2,Color("b5c692"))
	for i in 2050:
		var x := rng.randf_range(-296,186)
		var z := rng.randf_range(-345,-226)
		var y := _height(x,z)
		if y > -9.8:
			var size := rng.randf_range(3.5,8.3)
			forest.plant(Vector3(x,y-0.45,z),size*1.2,size,i%2,Color("9babb7"))
	_instance(self,forest.mesh(foliage)).extra_cull_margin = 15


func _greenery(state: Colony) -> void:
	var plants := Kit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 501
	for i in 6100:
		var p := Vector2(rng.randf_range(-76,76),rng.randf_range(-25,76))
		var kind := 3
		var size := rng.randf_range(0.25,0.86)
		if i < 76:
			if p.x > -22 and p.x < 28 and p.y < 35:
				continue
			kind = i % 2
			size = rng.randf_range(3.7,5.9) if kind else rng.randf_range(7.8,11.3)
		elif i < 420:
			kind = 2
			size = rng.randf_range(0.9,2.3)
		var width := size*rng.randf_range(0.8,1.3)
		var color := Color.WHITE*rng.randf_range(0.66,1.0)
		if Roads.nearest(p,state.roads,2.0+size*0.15).is_finite():
			continue
		var clear := true
		for site in state.sites:
			if p.distance_to(Roads.point(site.pos)) < state.definitions[site.kind].radius * 1.13:
				clear = false
				break
		if clear:
			plants.plant(ground(p),width,size,kind,color)
	if covers:
		covers.queue_free()
	covers = _instance(town,plants.mesh(foliage))
	covers.extra_cull_margin = 14


func _gardens(state: Colony) -> void:
	var wheat := Kit.new()
	var plants := Kit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 184
	for site in state.sites:
		var center := ground(Roads.point(site.pos))
		if site.kind == "farm" and site.built and state.day() <= 18:
			for i in 26:
				for j in 16:
					wheat.plant(center+Vector3(i*0.7-8.75,0.09,j*1.15-8.6),1.45,1.27,3,Color.WHITE)
		if site.kind == "house" and site.built:
			for i in 8:
				plants.plant(center+Vector3(3.24,2.1,i*0.46),2.13,1.28,2,Color("ddea95"))
			plants.plant(center+Vector3(-4.9,-0.08,-1.8),4.82,5.27,1,Color.WHITE)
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
	var reset := last_version < 0
	last_version = state.version
	if reset or road_count != state.roads.size() or lots.size() != state.sites.size():
		_greenery(state)
	if reset or road_count != state.roads.size():
		_streets(state)
		road_count = state.roads.size()
	while lots.size() > state.sites.size():
		lots.pop_back().queue_free()
		completed.pop_back()
	for i in state.sites.size():
		var site: Dictionary = state.sites[i]
		if i < lots.size() and not reset and completed[i] == site.built:
			continue
		var kit := Kit.new()
		var tint: Color = [Color("f7e7d3"),Color.WHITE,Color("f2d4b7")][i%3]
		kit.building(site,state.definitions[site.kind].radius,tint)
		var lot := _instance(town,kit.mesh(solid),ground(Roads.point(site.pos)))
		if i == lots.size():
			lots.append(lot)
			completed.append(site.built)
		else:
			lots[i].queue_free()
			lots[i] = lot
			completed[i] = site.built
	_gardens(state)


func _streets(state: Colony) -> void:
	if streets_mesh:
		streets_mesh.queue_free()
	var streets := Kit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 324
	for line in state.roads:
		var a := ground(Roads.point(line[0]))+Y*0.054
		var b := ground(Roads.point(line[1]))+Y*0.054
		var side := (b-a).normalized().cross(Y)
		var span := side * (2.35 if line == state.roads[0] else 1.62)
		streets.quad(a-span,a+span,b+span,b-span,Kit.ROAD,Color.WHITE,span.length()*2)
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
	streets_mesh = _instance(town, streets.mesh(solid))


func highlight(state: Colony, id: int) -> void:
	marker.visible = id >= 0
	if id >= 0:
		var site: Dictionary = state.sites[id]
		marker.position = ground(Roads.point(site.pos))+Y*0.16
		var r: float = state.definitions[site.kind].radius
		marker.scale = Vector3(r,1,r)


func show_plan(p: Vector2, radius: float, start: Vector2, valid: bool) -> void:
	preview.visible = true
	preview_material.albedo_color = Color(0.56,0.94,0.61,0.63) if valid else Color(0.98,0.25,0.11,0.65)
	var mesh := Kit.new()
	if not start.is_finite() or start == p:
		mesh.plane(ground(p)+Y*0.2,radius*1.8,radius*1.8,Kit.SOLID)
	else:
		var a := ground(start)+Y*0.2
		var b := ground(p)+Y*0.2
		var offset := (b-a).normalized().cross(Y)*1.62
		mesh.quad(a-offset,a+offset,b+offset,b-offset,Kit.SOLID)
	preview.mesh = mesh.mesh(preview_material)


func _make_movers() -> void:
	var cart := Kit.new()
	cart.wagon()
	var wagon := cart.mesh(solid)
	var cargo := Kit.new()
	cargo.sacks(Vector3(-0.72,0.92,-0.8),7)
	var cargo_mesh := cargo.mesh(solid)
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


func animate(state: Colony, fraction: float, seconds: float) -> void:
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
		var progress := float(job.distance)
		if not state.blocked(cart):
			progress += fraction*Colony.SPEED
		var p := Roads.position(job.path,progress)
		var next := Roads.position(job.path,progress+0.3)
		wagon.position = ground(p)+Y*0.08
		if p != next:
			wagon.rotation.y = atan2(next.x-p.x,next.y-p.y)
	for i in walkers.size():
		var person: Node3D = walkers[i]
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
	for i in ships.size():
		ships[i].rotation.z = 0.036*sin(distance_walked*0.8+i)
