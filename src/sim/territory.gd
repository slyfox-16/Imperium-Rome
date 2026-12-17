extends RefCounted
## City territory: the hexes a city controls.
##
## A city's territory is the region whose settlement it stands on. It starts
## as the city hex and the hexes around it, and takes in one more hex at a
## time as the city gains citizens. Territory is never given back.

const Hex := preload("res://src/sim/hex.gd")
const Content := preload("res://src/sim/content.gd")


## Number of hexes a city of this size lays claim to.
static func target_size(population: int) -> int:
	return Content.rule("territory_base") + Content.rule("territory_per_citizen") * (maxi(1, population) - 1)


## Id of the region that is this city's territory, or "" when it has none.
static func region_of(state: RefCounted, city: Dictionary) -> String:
	var region: String = state.map.region_at(city["hex"])
	if region == "" or state.map.regions[region]["settlement"] != city["hex"]:
		return ""
	return region


## The hexes of a city's territory.
static func hexes(state: RefCounted, city: Dictionary) -> Array[Vector2i]:
	var region := region_of(state, city)
	if region == "":
		return [] as Array[Vector2i]
	return state.map.hexes_of_region(region)


## Gives a city on unclaimed land a territory of its own: its hex to begin
## with. Does nothing when the hex already belongs to a region.
static func claim_centre(state: RefCounted, city: Dictionary) -> void:
	if state.map.region_at(city["hex"]) != "":
		return
	var id := "city_%d" % int(city["id"])
	state.map.add_region(id, {
		"name": city["name"], "owner": city["owner"],
		"settlement_name": city["name"], "settlement": city["hex"],
	})
	state.map.set_region(city["hex"], id)


## Claims hexes until the territory matches the city's size. Each new hex
## touches the territory, lies within `city_reach` of the centre, is not deep
## sea and belongs to no one; the nearest goes first, then the richest.
## Returns the hexes claimed.
static func grow(state: RefCounted, city: Dictionary) -> Array[Vector2i]:
	var claimed: Array[Vector2i] = []
	var region := region_of(state, city)
	if region == "":
		return claimed
	var map: RefCounted = state.map
	var size: int = map.hexes_of_region(region).size()
	var target := target_size(int(city["population"]))
	while size < target:
		var options: Array = []
		for hex in Hex.in_range(city["hex"], Content.rule("city_reach")):
			if not map.has(hex) or map.region_at(hex) != "" or map.terrain_at(hex) == "sea":
				continue
			var touches := false
			for next in Hex.neighbors(hex):
				touches = touches or map.region_at(next) == region
			if not touches:
				continue
			var yields: Dictionary = Content.terrain()[map.terrain_at(hex)]["yields"]
			var score := int(yields.get("food", 0)) * 3 + int(yields.get("production", 0)) * 2 + int(yields.get("wealth", 0))
			options.append([Hex.distance(hex, city["hex"]), -score, map.index_of(hex), hex])
		if options.is_empty():
			break
		options.sort()
		map.set_region(options[0][3], region)
		claimed.append(options[0][3])
		size += 1
	return claimed
