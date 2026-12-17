extends Node3D
## The campaign map in semi-3D: terrain, rivers, settlements, cities and
## stacks, seen through a tilted camera. Reads the game state and never
## changes it; clicks are reported through signals.

signal hex_clicked(hex: Vector2i, button: MouseButton)
signal hex_hovered(hex: Vector2i)

const Hex := preload("res://src/sim/hex.gd")
const Content := preload("res://src/sim/content.gd")
const Fog := preload("res://src/sim/fog.gd")
const MeshKit := preload("res://src/ui/mesh_kit.gd")

const HEX_SIZE := 1.0
const NO_HEX := Vector2i(-9999, -9999)
const BASE_Y := -0.5
const PITCH := deg_to_rad(52.0)
const MIN_DISTANCE := 5.0
const MAX_DISTANCE := 90.0
## The terrain is drawn in square blocks of this many hexes a side, so that
## only the blocks whose fog changed are rebuilt.
const CHUNK := 16
## Height of the blank ground that stands for unexplored land.
const GROUND_Y := -0.22

## How each terrain looks: colour of the top and height of the tile.
const LOOK := {
	"plains": {"color": Color("8fc45a"), "height": 0.10},
	"hills": {"color": Color("a8b560"), "height": 0.26},
	"mountains": {"color": Color("a39686"), "height": 0.40},
	"forest": {"color": Color("6fae52"), "height": 0.12},
	"marsh": {"color": Color("6fa88a"), "height": 0.04},
	"desert": {"color": Color("ecd98f"), "height": 0.10},
	"coast": {"color": Color("58bfe0"), "height": -0.10},
	"sea": {"color": Color("2f86c8"), "height": -0.16},
}
const UNEXPLORED_COLOR := Color("b9ad92")
const RIVER_COLOR := Color("3f9fe0")
## The whole terrain is tinted by season: warm at harvest, pale in winter.
const SEASON_TINT := {
	"spring": Color(1.0, 1.0, 1.0),
	"summer": Color(1.04, 1.0, 0.9),
	"autumn": Color(1.06, 0.93, 0.78),
	"winter": Color(0.86, 0.9, 0.98),
}

var _state: RefCounted
var _terrain := Node3D.new()
var _ground := MeshInstance3D.new()
var _terrain_material := MeshKit.vertex_color_material()
var _chunks: Dictionary = {}  # Vector2i chunk -> MeshInstance3D
var _chunk_rivers: Dictionary = {}  # Vector2i chunk -> Array of river edges
var _objects := Node3D.new()
var _highlights := Node3D.new()
var _camera := Camera3D.new()
var _focus := Vector3.ZERO
var _yaw := 0.0
var _distance := 22.0
var _dragging := false
var _hovered := NO_HEX
var _fog_drawn := PackedByteArray()
var _borders_drawn: Dictionary = {}  # region id -> [owner, number of hexes]


func _ready() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-55.0), deg_to_rad(-35.0), 0.0)
	sun.light_energy = 0.95
	add_child(sun)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("cfe7f5")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.42
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var ground_material := StandardMaterial3D.new()
	ground_material.albedo_color = UNEXPLORED_COLOR
	ground_material.roughness = 1.0
	_ground.material_override = ground_material
	_ground.mesh = PlaneMesh.new()
	add_child(_ground)
	add_child(_terrain)
	add_child(_objects)
	add_child(_highlights)
	_camera.fov = 40.0
	add_child(_camera)
	_place_camera()


## Shows a campaign. Call again after loading a different one.
func setup(state: RefCounted) -> void:
	_state = state
	for key in _chunks:
		_chunks[key].queue_free()
	_chunks.clear()
	_chunk_rivers.clear()
	for edge in _state.map.river_edges():
		var key := _chunk_of(Vector2i(edge.x, edge.y))
		if not _chunk_rivers.has(key):
			_chunk_rivers[key] = []
		_chunk_rivers[key].append(edge)
	var far := Hex.to_world(Hex.offset_to_axial(_state.map.width - 1, _state.map.height - 1), HEX_SIZE)
	_ground.mesh.size = Vector2(far.x + 80.0, far.y + 80.0)
	_ground.position = Vector3(far.x * 0.5, GROUND_Y, far.y * 0.5)
	_fog_drawn = PackedByteArray()
	_borders_drawn.clear()
	refresh()


## Redraws everything that can change during play.
func refresh() -> void:
	var map: RefCounted = _state.map
	var fog: PackedByteArray = _state.fog.get(_state.player, PackedByteArray())
	_terrain_material.albedo_color = SEASON_TINT[_state.season()]
	var dirty := {}
	# Borders are part of the terrain blocks, so a region that grew or changed
	# hands has its blocks drawn again.
	for id in map.regions:
		var mark := [map.regions[id]["owner"], map.hexes_of_region(id).size()]
		if _borders_drawn.get(id, []) != mark:
			_borders_drawn[id] = mark
			for hex in map.hexes_of_region(id):
				dirty[_chunk_of(hex)] = true
	if fog != _fog_drawn:
		@warning_ignore("integer_division")
		var chunk_columns: int = (map.width + CHUNK - 1) / CHUNK
		var redraw_all := fog.size() != _fog_drawn.size()
		for row in map.height:
			for chunk_column in chunk_columns:
				@warning_ignore("integer_division")
				var key := Vector2i(chunk_column, row / CHUNK)
				if dirty.has(key):
					continue
				var from: int = row * map.width + chunk_column * CHUNK
				var to: int = mini(from + CHUNK, (row + 1) * map.width)
				if redraw_all or fog.slice(from, to) != _fog_drawn.slice(from, to):
					dirty[key] = true
		_fog_drawn = fog.duplicate()
	if not _fog_drawn.is_empty():
		for key in dirty:
			_build_chunk(key)
	_build_objects()


func focus_on(hex: Vector2i) -> void:
	_focus = world_position(hex)
	_focus.y = 0.0
	_place_camera()


## Centre of the top of a hex in world space.
func world_position(hex: Vector2i) -> Vector3:
	var flat := Hex.to_world(hex, HEX_SIZE)
	return Vector3(flat.x, _height(hex), flat.y)


## Marks the selected hex and the hexes its stack can reach this turn.
func show_selection(selected: Vector2i, reachable: Array) -> void:
	for child in _highlights.get_children():
		child.queue_free()
	if selected != NO_HEX:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.72
		torus.outer_radius = 0.84
		torus.rings = 6
		torus.ring_segments = 4
		ring.mesh = torus
		ring.scale = Vector3(1.0, 0.25, 1.0)
		ring.material_override = _flat_material(Color("ffe45c"))
		ring.position = world_position(selected) + Vector3(0.0, 0.04, 0.0)
		_highlights.add_child(ring)
	var dot_material := _flat_material(Color(1.0, 1.0, 1.0, 0.75))
	for hex in reachable:
		var dot := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 0.22
		disc.bottom_radius = 0.22
		disc.height = 0.03
		disc.radial_segments = 12
		dot.mesh = disc
		dot.material_override = dot_material
		dot.position = world_position(hex) + Vector3(0.0, 0.04, 0.0)
		_highlights.add_child(dot)


func _process(delta: float) -> void:
	var move := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		move.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		move.y += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		move.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		move.x += 1.0
	var turn := 0.0
	if Input.is_physical_key_pressed(KEY_Q):
		turn += 1.0
	if Input.is_physical_key_pressed(KEY_E):
		turn -= 1.0
	if move != Vector2.ZERO or turn != 0.0:
		_yaw += turn * 1.6 * delta
		_pan(move.normalized() * _distance * 0.9 * delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom(0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom(1.1)
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = event.pressed
		elif event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			var hex := hex_under(event.position)
			if hex != NO_HEX:
				hex_clicked.emit(hex, event.button_index)
	elif event is InputEventMagnifyGesture:
		_zoom(1.0 / event.factor)
	elif event is InputEventPanGesture:
		_pan(event.delta * _distance * 0.02)
	elif event is InputEventMouseMotion:
		if _dragging:
			_pan(-event.relative * _distance * 0.0016)
		var hex := hex_under(event.position)
		if hex != _hovered:
			_hovered = hex
			hex_hovered.emit(hex)


## The map hex under a point of the screen, or NO_HEX.
func hex_under(screen_point: Vector2) -> Vector2i:
	if _state == null:
		return NO_HEX
	var origin := _camera.project_ray_origin(screen_point)
	var direction := _camera.project_ray_normal(screen_point)
	var hit: Variant = Plane(Vector3.UP, 0.1).intersects_ray(origin, direction)
	if hit == null:
		return NO_HEX
	var hex := Hex.from_world(Vector2(hit.x, hit.z), HEX_SIZE)
	return hex if _state.map.has(hex) else NO_HEX


func _zoom(factor: float) -> void:
	_distance = clampf(_distance * factor, MIN_DISTANCE, MAX_DISTANCE)
	_place_camera()


func _pan(amount: Vector2) -> void:
	_focus += Vector3(amount.x, 0.0, amount.y).rotated(Vector3.UP, _yaw)
	if _state != null:
		var far := Hex.to_world(Hex.offset_to_axial(_state.map.width - 1, _state.map.height - 1), HEX_SIZE)
		_focus.x = clampf(_focus.x, 0.0, far.x)
		_focus.z = clampf(_focus.z, 0.0, far.y)
	_place_camera()


func _place_camera() -> void:
	var offset := Vector3(0.0, sin(PITCH), cos(PITCH)) * _distance
	_camera.position = _focus + offset.rotated(Vector3.UP, _yaw)
	_camera.look_at(_focus, Vector3.UP)


func _fog_at(hex: Vector2i) -> int:
	return Fog.at(_state, _state.player, hex)


func _height(hex: Vector2i) -> float:
	if _state == null or not _state.map.has(hex) or _fog_at(hex) == Fog.UNEXPLORED:
		return GROUND_Y
	return LOOK[_state.map.terrain_at(hex)]["height"]


func _chunk_of(hex: Vector2i) -> Vector2i:
	var offset := Hex.axial_to_offset(hex)
	@warning_ignore("integer_division")
	return Vector2i(offset.x / CHUNK, offset.y / CHUNK)


# Builds the mesh of one block of terrain: the explored hexes in it and the
# rivers that start in it.
func _build_chunk(key: Vector2i) -> void:
	var map: RefCounted = _state.map
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var drawn := false
	for row in range(key.y * CHUNK, mini((key.y + 1) * CHUNK, map.height)):
		for col in range(key.x * CHUNK, mini((key.x + 1) * CHUNK, map.width)):
			var fog: int = _fog_drawn[row * map.width + col]
			if fog == Fog.UNEXPLORED:
				continue
			drawn = true
			var hex := Hex.offset_to_axial(col, row)
			var flat := Hex.to_world(hex, HEX_SIZE)
			var centre := Vector3(flat.x, 0.0, flat.y)
			var seed_value := hash(hex)
			var jitter := 0.94 + 0.08 * float(seed_value % 100) / 100.0
			var terrain: String = map.terrain_at(hex)
			var dim := 1.0 if fog == Fog.VISIBLE else 0.62
			var color: Color = LOOK[terrain]["color"] * jitter * dim
			color.a = 1.0
			var top: float = LOOK[terrain]["height"]
			MeshKit.add_hex_prism(st, centre, HEX_SIZE, top, BASE_Y, color, color.darkened(0.25))
			_decorate(st, terrain, centre + Vector3(0.0, top, 0.0), seed_value, dim)
			var owner: String = map.owner_at(hex)
			if owner == "":
				continue
			# A band in the owner's colour along every edge where the
			# territory ends.
			var band := _faction_color(owner).lerp(Color.WHITE, 0.15) * dim
			band.a = 1.0
			for direction in 6:
				var next: Vector2i = hex + Hex.DIRECTIONS[direction]
				if map.region_at(next) == map.region_at(hex):
					continue
				var toward := Hex.to_world(next, HEX_SIZE) - flat
				var middle := flat + toward * 0.44
				var along := toward.orthogonal().normalized() * HEX_SIZE * 0.5
				MeshKit.add_strip(st, Vector3(middle.x - along.x, top + 0.03, middle.y - along.y), Vector3(middle.x + along.x, top + 0.03, middle.y + along.y), 0.14, band)
	for edge in _chunk_rivers.get(key, []):
		var a := Vector2i(edge.x, edge.y)
		var b: Vector2i = a + Hex.DIRECTIONS[edge.z]
		if _fog_at(a) == Fog.UNEXPLORED or _fog_at(b) == Fog.UNEXPLORED:
			continue
		drawn = true
		var from := Hex.to_world(a, HEX_SIZE)
		var to := Hex.to_world(b, HEX_SIZE)
		var middle := (from + to) * 0.5
		var along := (to - from).orthogonal().normalized() * HEX_SIZE * 0.5
		var y := maxf(_height(a), _height(b)) + 0.02
		MeshKit.add_strip(st, Vector3(middle.x - along.x, y, middle.y - along.y), Vector3(middle.x + along.x, y, middle.y + along.y), 0.2, RIVER_COLOR)
	if _chunks.has(key):
		_chunks[key].queue_free()
		_chunks.erase(key)
	if not drawn:
		return
	st.generate_normals()
	var block := MeshInstance3D.new()
	block.mesh = st.commit()
	block.material_override = _terrain_material
	_terrain.add_child(block)
	_chunks[key] = block


# Trees, hilltops and peaks, placed the same way every time for a hex.
func _decorate(st: SurfaceTool, terrain: String, top: Vector3, seed_value: int, dim: float) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	match terrain:
		"forest":
			for i in 5:
				var spot := top + Vector3(random.randf_range(-0.55, 0.55), 0.0, random.randf_range(-0.55, 0.55))
				var green := Color("2f7a3a").lightened(random.randf_range(0.0, 0.15)) * dim
				MeshKit.add_cone(st, spot, 0.2, random.randf_range(0.4, 0.6), 5, green, green.lightened(0.15), random.randf())
		"hills":
			for i in 2:
				var spot := top + Vector3(random.randf_range(-0.35, 0.35), 0.0, random.randf_range(-0.35, 0.35))
				var olive := Color("93a050") * dim
				MeshKit.add_cone(st, spot, random.randf_range(0.38, 0.5), random.randf_range(0.18, 0.26), 6, olive, olive.lightened(0.2), random.randf())
		"mountains":
			for i in 2:
				var spot := top + Vector3(random.randf_range(-0.3, 0.3), 0.0, random.randf_range(-0.3, 0.3))
				var rock := Color("8d8274") * dim
				MeshKit.add_cone(st, spot, random.randf_range(0.42, 0.55), random.randf_range(0.7, 1.05), 5, rock, Color.WHITE * dim, random.randf())
		"marsh":
			for i in 4:
				var spot := top + Vector3(random.randf_range(-0.55, 0.55), 0.005, random.randf_range(-0.55, 0.55))
				MeshKit.add_cone(st, spot, 0.16, 0.01, 6, Color("4f9fc4") * dim, Color("4f9fc4") * dim)


func _build_objects() -> void:
	for child in _objects.get_children():
		child.queue_free()
	var map: RefCounted = _state.map
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var any := false
	for id in map.regions:
		var region: Dictionary = map.regions[id]
		var hex: Vector2i = region["settlement"]
		if _fog_at(hex) == Fog.UNEXPLORED:
			continue
		any = true
		var is_city := false
		for city_id in _state.cities:
			is_city = is_city or _state.cities[city_id]["hex"] == hex
		_add_town(st, world_position(hex), _faction_color(region["owner"]), 7 if is_city else 3, hash(hex))
		_add_label(str(region["settlement_name"]), world_position(hex) + Vector3(0.0, 1.0, 0.0), 44 if is_city else 30)
	for city_id in _state.cities:
		var city: Dictionary = _state.cities[city_id]
		for district in city["districts"]:
			var hex: Vector2i = city["districts"][district]
			any = true
			_add_district(st, world_position(hex), district, _faction_color(city["owner"]))
			_add_label(str(Content.districts()[district]["name"]), world_position(hex) + Vector3(0.0, 0.75, 0.0), 24)
	if any:
		st.generate_normals()
		var towns := MeshInstance3D.new()
		towns.mesh = st.commit()
		towns.material_override = MeshKit.vertex_color_material()
		_objects.add_child(towns)
	for id in _state.stacks:
		var stack: Dictionary = _state.stacks[id]
		if _fog_at(stack["hex"]) == Fog.VISIBLE:
			_add_stack(stack)


func _add_town(st: SurfaceTool, at: Vector3, roof: Color, houses: int, seed_value: int) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var wall := Color("efe3c8")
	for i in houses:
		var angle := TAU * i / houses + random.randf()
		var reach := 0.0 if i == 0 else random.randf_range(0.28, 0.5)
		var base := at + Vector3(cos(angle) * reach, 0.0, sin(angle) * reach)
		var half := random.randf_range(0.1, 0.15) * (1.5 if i == 0 else 1.0)
		var tall := random.randf_range(0.14, 0.22) * (1.5 if i == 0 else 1.0)
		var turn := random.randf() * TAU
		MeshKit.add_box(st, base, half, half, tall, wall, turn)
		MeshKit.add_cone(st, base + Vector3(0.0, tall, 0.0), half * 1.6, half * 1.1, 4, roof, roof.lightened(0.2), turn + PI / 4.0)


func _add_district(st: SurfaceTool, at: Vector3, district: String, color: Color) -> void:
	var stone := Color("e9e2d2")
	match district:
		"forum":
			MeshKit.add_box(st, at, 0.5, 0.36, 0.05, stone)
			for x in [-0.36, -0.12, 0.12, 0.36]:
				MeshKit.add_box(st, at + Vector3(x, 0.05, -0.24), 0.04, 0.04, 0.3, stone)
			MeshKit.add_box(st, at + Vector3(0.0, 0.35, -0.24), 0.45, 0.07, 0.06, color)
		"temple_precinct":
			MeshKit.add_box(st, at, 0.34, 0.44, 0.1, stone)
			MeshKit.add_box(st, at + Vector3(0.0, 0.1, 0.0), 0.24, 0.34, 0.26, stone.darkened(0.05))
			MeshKit.add_cone(st, at + Vector3(0.0, 0.36, 0.0), 0.44, 0.18, 4, color, color.lightened(0.2), PI / 4.0)
		"aqueduct":
			for x in [-0.42, -0.14, 0.14, 0.42]:
				MeshKit.add_box(st, at + Vector3(x, 0.0, 0.0), 0.05, 0.08, 0.36, stone)
			MeshKit.add_box(st, at + Vector3(0.0, 0.36, 0.0), 0.5, 0.09, 0.07, stone.darkened(0.05))
			MeshKit.add_box(st, at + Vector3(0.0, 0.43, 0.0), 0.5, 0.04, 0.02, Color("5fb6e0"))
		"theatre_quarter":
			MeshKit.add_cone(st, at, 0.46, 0.2, 12, stone, stone.darkened(0.1), 0.0)
			MeshKit.add_box(st, at + Vector3(0.0, 0.0, 0.36), 0.4, 0.06, 0.3, color)
		_:
			for corner in [Vector2(-0.4, -0.4), Vector2(0.4, -0.4), Vector2(0.4, 0.4), Vector2(-0.4, 0.4)]:
				MeshKit.add_box(st, at + Vector3(corner.x, 0.0, corner.y), 0.07, 0.07, 0.3, Color("8a6a45"))
			MeshKit.add_box(st, at + Vector3(0.0, 0.0, -0.4), 0.4, 0.03, 0.16, Color("a8845a"))
			MeshKit.add_box(st, at + Vector3(0.0, 0.0, 0.4), 0.4, 0.03, 0.16, Color("a8845a"))
			MeshKit.add_box(st, at + Vector3(-0.4, 0.0, 0.0), 0.03, 0.4, 0.16, Color("a8845a"))
			MeshKit.add_box(st, at + Vector3(0.4, 0.0, 0.0), 0.03, 0.4, 0.16, Color("a8845a"))
			MeshKit.add_cone(st, at, 0.2, 0.26, 4, color, color.lightened(0.2), PI / 4.0)


func _add_stack(stack: Dictionary) -> void:
	var color := _faction_color(stack["owner"])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	# Stands beside the settlement when it shares a hex with one.
	var at := world_position(stack["hex"]) + Vector3(0.45, 0.0, 0.35)
	MeshKit.add_cone(st, at, 0.3, 0.0, 10, color.darkened(0.3), color.darkened(0.3))
	MeshKit.add_box(st, at, 0.2, 0.2, 0.1, color.darkened(0.2), PI / 4.0)
	MeshKit.add_box(st, at + Vector3(0.0, 0.1, 0.0), 0.025, 0.025, 0.75, Color("6b4a2a"))
	MeshKit.add_box(st, at + Vector3(0.16, 0.55, 0.0), 0.16, 0.02, 0.28, color)
	if stack["general"] != "":
		MeshKit.add_cone(st, at + Vector3(0.0, 0.85, 0.0), 0.07, 0.12, 4, Color("ffd54a"), Color("fff2b0"))
	st.generate_normals()
	var token := MeshInstance3D.new()
	token.mesh = st.commit()
	token.material_override = MeshKit.vertex_color_material()
	_objects.add_child(token)
	_add_label(str(stack["units"].size()), at + Vector3(0.16, 0.69, 0.0), 30)


func _add_label(text: String, at: Vector3, font_size: int) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.outline_size = 10
	label.pixel_size = 0.008
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = at
	_objects.add_child(label)


func _faction_color(faction: String) -> Color:
	var factions := Content.factions()
	return Color(factions[faction]["color"]) if factions.has(faction) else Color.GRAY


func _flat_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if color.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material
