extends RefCounted
## Builds a HexMap from a hand-written map file in `data/maps/`.
##
## The file holds one string per row of hexes, north first, in odd-r offset
## layout: `terrain_rows` with one terrain code per hex, and `region_rows` with
## one region key per hex or "." for none. Coordinates in the file are
## [column, row]. Sea next to land becomes coast.

const Hex := preload("res://src/sim/hex.gd")
const HexMap := preload("res://src/sim/hex_map.gd")
const Content := preload("res://src/sim/content.gd")


static func load_map(path: String) -> HexMap:
	var data: Variant = Content.load_json(path)
	if data == null:
		return null
	return from_authored(data)


static func from_authored(data: Dictionary) -> HexMap:
	var terrain_rows: Array = data["terrain_rows"]
	var by_code := Content.terrain_ids_by_code()
	var map := HexMap.new()
	map.resize(str(terrain_rows[0]).length(), terrain_rows.size())
	for row in map.height:
		var codes := str(terrain_rows[row])
		for col in mini(codes.length(), map.width):
			map.set_terrain(Hex.offset_to_axial(col, row), by_code[codes[col]])
	for hex in map.all_hexes():
		if map.terrain_at(hex) != "sea":
			continue
		for neighbor in Hex.neighbors(hex):
			if map.is_land(neighbor):
				map.set_terrain(hex, "coast")
				break

	var region_keys: Dictionary = data.get("regions", {})
	for key in region_keys:
		var entry: Dictionary = region_keys[key]
		var settlement: Array = entry["settlement"]
		map.add_region(str(entry["id"]), {
			"name": str(entry.get("name", entry["id"])),
			"owner": str(entry.get("owner", "")),
			"settlement_name": str(entry.get("settlement_name", "")),
			"settlement": Hex.offset_to_axial(int(settlement[0]), int(settlement[1])),
		})
	var region_rows: Array = data.get("region_rows", [])
	for row in mini(region_rows.size(), map.height):
		var keys := str(region_rows[row])
		for col in mini(keys.length(), map.width):
			if region_keys.has(keys[col]):
				map.set_region(Hex.offset_to_axial(col, row), str(region_keys[keys[col]]["id"]))

	for river in data.get("rivers", []):
		for edge in river["edges"]:
			var a := Hex.offset_to_axial(int(edge[0][0]), int(edge[0][1]))
			var b := Hex.offset_to_axial(int(edge[1][0]), int(edge[1][1]))
			if Hex.direction_to(a, b) < 0:
				push_error("River %s: %s and %s are not neighbors" % [river.get("name", "?"), edge[0], edge[1]])
			map.set_river(a, b)
	return map
