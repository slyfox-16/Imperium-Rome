extends RefCounted
## The campaign map: terrain per hex, rivers on hex edges, and regions.
##
## The map is a rectangle of `width` by `height` hexes in odd-r offset layout.
## Callers use axial coordinates everywhere; offset coordinates are only the
## storage order.

const Hex := preload("res://src/sim/hex.gd")
const Content := preload("res://src/sim/content.gd")

const IMPASSABLE := -1
const NO_REGION := -1

var width: int = 0
var height: int = 0

## Region details by id: name, owner, settlement_name, settlement (Vector2i),
## and italy, false for land outside Italy, where conquests become provinces.
var regions: Dictionary = {}

var _terrain := PackedByteArray()  # one-letter terrain code per hex
var _region := PackedInt32Array()  # index into _region_ids, or NO_REGION
var _region_ids: Array[String] = []
var _rivers: Dictionary = {}  # Hex.edge_key -> true
var _region_hexes: Dictionary = {}  # region id -> its hexes; rebuilt when empty
var _landmass := PackedInt32Array()  # landmass number per hex; rebuilt when empty


func resize(new_width: int, new_height: int, terrain_id: String = "sea") -> void:
	width = new_width
	height = new_height
	_terrain.resize(width * height)
	_terrain.fill(_code_of(terrain_id))
	_region.resize(width * height)
	_region.fill(NO_REGION)
	_rivers.clear()
	regions.clear()
	_region_ids.clear()
	_region_hexes.clear()


func has(hex: Vector2i) -> bool:
	var offset := Hex.axial_to_offset(hex)
	return offset.x >= 0 and offset.x < width and offset.y >= 0 and offset.y < height


## Position of a hex in the per-hex arrays, or -1 when it is off the map.
func index_of(hex: Vector2i) -> int:
	var offset := Hex.axial_to_offset(hex)
	if offset.x < 0 or offset.x >= width or offset.y < 0 or offset.y >= height:
		return -1
	return offset.y * width + offset.x


func hex_at_index(index: int) -> Vector2i:
	@warning_ignore("integer_division")
	return Hex.offset_to_axial(index % width, index / width)


func all_hexes() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for index in width * height:
		result.append(hex_at_index(index))
	return result


## Terrain id of a hex, such as "hills". Empty when the hex is off the map.
func terrain_at(hex: Vector2i) -> String:
	var index := index_of(hex)
	if index < 0:
		return ""
	return Content.terrain_ids_by_code()[char(_terrain[index])]


func set_terrain(hex: Vector2i, terrain_id: String) -> void:
	var index := index_of(hex)
	if index >= 0:
		_terrain[index] = _code_of(terrain_id)
		_landmass.clear()


## A number shared by all land hexes that connect over land, or -1 for
## water. Two hexes with different numbers have no land route between them.
func landmass_at(hex: Vector2i) -> int:
	if not has(hex):
		return -1
	if _landmass.size() != _terrain.size():
		_find_landmasses()
	return _landmass[index_of(hex)]


func _find_landmasses() -> void:
	_landmass.resize(_terrain.size())
	_landmass.fill(-1)
	var closed := {}
	var all: Dictionary = Content.terrain()
	for id in all:
		if str(all[id]["kind"]) != "land":
			closed[str(all[id]["code"]).unicode_at(0)] = true
	var next_number := 0
	for start in _terrain.size():
		if _landmass[start] != -1 or closed.has(_terrain[start]):
			continue
		_landmass[start] = next_number
		var open: Array[int] = [start]
		while not open.is_empty():
			var hex := hex_at_index(open.pop_back())
			for neighbor in Hex.neighbors(hex):
				if not has(neighbor):
					continue
				var index := index_of(neighbor)
				if _landmass[index] == -1 and not closed.has(_terrain[index]):
					_landmass[index] = next_number
					open.append(index)
		next_number += 1


func is_land(hex: Vector2i) -> bool:
	var id := terrain_at(hex)
	return id != "" and Content.terrain()[id]["kind"] == "land"


## Defence bonus of the terrain in percent.
func defence_at(hex: Vector2i) -> int:
	var id := terrain_at(hex)
	return 0 if id == "" else int(Content.terrain()[id]["defence"])


func set_river(a: Vector2i, b: Vector2i, present: bool = true) -> void:
	var key := Hex.edge_key(a, b)
	if key.z < 0:
		return
	if present:
		_rivers[key] = true
	else:
		_rivers.erase(key)


## True when a river runs along the edge between two adjacent hexes.
func has_river(a: Vector2i, b: Vector2i) -> bool:
	return _rivers.has(Hex.edge_key(a, b))


## Movement points a land unit spends to step from `from` into the adjacent
## hex `to`, or IMPASSABLE. The cost is the terrain entered plus a surcharge
## for crossing a river.
func move_cost(from: Vector2i, to: Vector2i) -> int:
	if Hex.direction_to(from, to) < 0 or not is_land(to):
		return IMPASSABLE
	var cost := int(Content.terrain()[terrain_at(to)]["move_cost"])
	if has_river(from, to):
		cost += Content.rule("river_crossing_move_cost")
	return cost


func add_region(id: String, details: Dictionary) -> void:
	if not regions.has(id):
		_region_ids.append(id)
		_region_hexes.clear()
	regions[id] = details


func set_region(hex: Vector2i, region_id: String) -> void:
	var index := index_of(hex)
	if index < 0:
		return
	var old := _region[index]
	var new := _region_ids.find(region_id)
	_region[index] = new
	if _region_hexes.is_empty() or old == new:
		return
	if old != NO_REGION:
		_region_hexes[_region_ids[old]].erase(hex)
	if new != NO_REGION:
		_region_hexes[region_id].append(hex)


## Id of the region a hex belongs to, or "" for none.
func region_at(hex: Vector2i) -> String:
	var index := index_of(hex)
	if index < 0 or _region[index] == NO_REGION:
		return ""
	return _region_ids[_region[index]]


func hexes_of_region(region_id: String) -> Array[Vector2i]:
	if _region_hexes.is_empty():
		for id in _region_ids:
			_region_hexes[id] = [] as Array[Vector2i]
		for index in _region.size():
			if _region[index] != NO_REGION:
				_region_hexes[_region_ids[_region[index]]].append(hex_at_index(index))
	var result: Array[Vector2i] = []
	result.assign(_region_hexes.get(region_id, []))
	result.sort()
	return result


## Every river edge as Vector3i(q, r, direction): the edge between hex
## (q, r) and its neighbor in Hex.DIRECTIONS[direction].
func river_edges() -> Array:
	return _rivers.keys()


## Owner of the region a hex belongs to, or "" when it has none.
func owner_at(hex: Vector2i) -> String:
	var id := region_at(hex)
	return "" if id == "" else str(regions[id].get("owner", ""))


func to_dict() -> Dictionary:
	var terrain_rows: Array = []
	for row in height:
		terrain_rows.append(_terrain.slice(row * width, (row + 1) * width).get_string_from_ascii())
	var region_list: Array = []
	for id in _region_ids:
		var details: Dictionary = regions[id]
		var hexes: Array = []
		var indexes: Array = []
		for hex in hexes_of_region(id):
			indexes.append(index_of(hex))
		indexes.sort()
		for index in indexes:
			var hex := hex_at_index(index)
			hexes.append([hex.x, hex.y])
		region_list.append({
			"id": id,
			"name": details.get("name", id),
			"owner": details.get("owner", ""),
			"settlement_name": details.get("settlement_name", ""),
			"settlement": [details["settlement"].x, details["settlement"].y],
			"italy": bool(details.get("italy", true)),
			"people": str(details.get("people", "")),
			"population": int(details.get("population", 2)),
			"hexes": hexes,
		})
	var river_list: Array = []
	for key in _rivers:
		river_list.append([key.x, key.y, key.z])
	river_list.sort()
	return {
		"width": width,
		"height": height,
		"terrain_rows": terrain_rows,
		"regions": region_list,
		"rivers": river_list,
	}


static func from_dict(data: Dictionary) -> RefCounted:
	var map: RefCounted = load("res://src/sim/hex_map.gd").new()
	map.resize(int(data.get("width", 0)), int(data.get("height", 0)))
	var rows: Array = data.get("terrain_rows", [])
	var codes := PackedByteArray()
	for row in rows:
		codes.append_array(str(row).to_ascii_buffer())
	if codes.size() == map.width * map.height:
		map._terrain = codes
	for entry in data.get("regions", []):
		var settlement: Array = entry["settlement"]
		map.add_region(str(entry["id"]), {
			"name": str(entry.get("name", entry["id"])),
			"owner": str(entry.get("owner", "")),
			"settlement_name": str(entry.get("settlement_name", "")),
			"settlement": Vector2i(int(settlement[0]), int(settlement[1])),
			"italy": bool(entry.get("italy", true)),
			"people": str(entry.get("people", "")),
			"population": int(entry.get("population", 2)),
		})
		for pair in entry.get("hexes", []):
			map.set_region(Vector2i(int(pair[0]), int(pair[1])), str(entry["id"]))
	for edge in data.get("rivers", []):
		map._rivers[Vector3i(int(edge[0]), int(edge[1]), int(edge[2]))] = true
	return map


func _code_of(terrain_id: String) -> int:
	return str(Content.terrain()[terrain_id]["code"]).unicode_at(0)
