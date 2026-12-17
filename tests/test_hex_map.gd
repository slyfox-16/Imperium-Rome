extends "res://tests/test_case.gd"

const Hex := preload("res://src/sim/hex.gd")
const HexMap := preload("res://src/sim/hex_map.gd")
const MapLoader := preload("res://src/sim/map_loader.gd")
const Content := preload("res://src/sim/content.gd")
const Pathfinder := preload("res://src/sim/pathfinder.gd")

const WORLD := "res://data/maps/mediterranean.json"


func _small_map() -> HexMap:
	return MapLoader.from_authored({
		"terrain_rows": [
			"sppp",
			"phmp",
			"pppp",
		],
		"region_rows": [
			".AAB",
			"AA.B",
			"AABB",
		],
		"regions": {
			"A": {"id": "west", "name": "West", "owner": "rome", "settlement": [0, 1]},
			"B": {"id": "east", "name": "East", "owner": "clusium", "settlement": [3, 1]},
		},
		"rivers": [{"name": "Test", "edges": [[[0, 2], [1, 2]]]}],
	})


func test_terrain_and_bounds() -> void:
	var map := _small_map()
	expect_eq(map.width, 4, "width")
	expect_eq(map.height, 3, "height")
	expect_eq(map.terrain_at(Hex.offset_to_axial(1, 1)), "hills", "hills")
	expect_eq(map.terrain_at(Hex.offset_to_axial(2, 1)), "mountains", "mountains")
	expect_eq(map.terrain_at(Hex.offset_to_axial(0, 0)), "coast", "sea next to land becomes coast")
	expect_true(not map.has(Hex.offset_to_axial(4, 0)), "off the east edge")
	expect_true(not map.has(Hex.offset_to_axial(0, 3)), "off the south edge")
	expect_eq(map.terrain_at(Hex.offset_to_axial(-1, 0)), "", "no terrain off the map")


func test_move_cost_and_defence_by_terrain() -> void:
	var map := _small_map()
	var start := Hex.offset_to_axial(1, 0)
	expect_eq(map.move_cost(start, Hex.offset_to_axial(2, 0)), 1, "plains")
	expect_eq(map.move_cost(start, Hex.offset_to_axial(1, 1)), 2, "hills")
	expect_eq(map.move_cost(Hex.offset_to_axial(2, 0), Hex.offset_to_axial(2, 1)), 3, "mountains")
	expect_eq(map.move_cost(start, Hex.offset_to_axial(0, 0)), HexMap.IMPASSABLE, "water")
	expect_eq(map.move_cost(start, Hex.offset_to_axial(3, 2)), HexMap.IMPASSABLE, "not adjacent")
	expect_eq(map.defence_at(Hex.offset_to_axial(1, 1)), 25, "hills defence")
	expect_eq(map.defence_at(Hex.offset_to_axial(2, 1)), 50, "mountain defence")
	expect_eq(map.defence_at(start), 0, "plains defence")


func test_river_crossing_costs_more() -> void:
	var map := _small_map()
	var west := Hex.offset_to_axial(0, 2)
	var east := Hex.offset_to_axial(1, 2)
	expect_true(map.has_river(west, east), "river one way")
	expect_true(map.has_river(east, west), "river the other way")
	expect_eq(map.move_cost(west, east), 2, "plains across a river")
	expect_eq(map.move_cost(east, Hex.offset_to_axial(2, 2)), 1, "plains with no river")


func test_regions_group_hexes_around_a_settlement() -> void:
	var map := _small_map()
	expect_eq(map.region_at(Hex.offset_to_axial(1, 0)), "west", "region of a hex")
	expect_eq(map.region_at(Hex.offset_to_axial(2, 1)), "", "hex in no region")
	expect_eq(map.hexes_of_region("west").size(), 6, "hexes of west")
	expect_eq(map.hexes_of_region("east").size(), 4, "hexes of east")
	expect_eq(map.owner_at(Hex.offset_to_axial(3, 0)), "clusium", "owner")
	expect_eq(map.regions["west"]["settlement"], Hex.offset_to_axial(0, 1), "settlement")
	expect_eq(map.region_at(map.regions["east"]["settlement"]), "east", "settlement lies in its region")


func test_map_round_trip() -> void:
	var map := _small_map()
	var copy = HexMap.from_dict(JSON.parse_string(JSON.stringify(map.to_dict())))
	expect_eq(copy.to_dict(), map.to_dict(), "round trip through JSON")
	expect_true(copy.has_river(Hex.offset_to_axial(0, 2), Hex.offset_to_axial(1, 2)), "river kept")
	expect_eq(copy.region_at(Hex.offset_to_axial(3, 2)), "east", "region kept")


func test_path_goes_around_mountains() -> void:
	var map := _small_map()
	var from := Hex.offset_to_axial(1, 1)
	var to := Hex.offset_to_axial(3, 1)
	var route := Pathfinder.find_path(map, from, to)
	expect_eq(route["cost"], 3, "three plains steps beat hills to mountains")
	expect_eq(route["path"].size(), 4, "path length")
	expect_eq(route["path"][0], from, "starts at the origin")
	expect_eq(route["path"][-1], to, "ends at the destination")
	expect_true(not route["path"].has(Hex.offset_to_axial(2, 1)), "avoids the mountain")
	var total := 0
	for i in range(1, route["path"].size()):
		total += map.move_cost(route["path"][i - 1], route["path"][i])
	expect_eq(total, route["cost"], "cost matches the steps")


func test_path_respects_water_and_blocked_hexes() -> void:
	var map := _small_map()
	var from := Hex.offset_to_axial(1, 0)
	expect_true(Pathfinder.find_path(map, from, Hex.offset_to_axial(0, 0))["path"].is_empty(), "no path into water")
	var blocked := {}
	for col in 4:
		blocked[Hex.offset_to_axial(col, 1)] = true
	expect_true(Pathfinder.find_path(map, from, Hex.offset_to_axial(1, 2), blocked)["path"].is_empty(), "wall of blocked hexes")
	expect_true(not Pathfinder.find_path(map, from, Hex.offset_to_axial(1, 2))["path"].is_empty(), "open without the wall")


func test_reachable_within_budget() -> void:
	var map := _small_map()
	var from := Hex.offset_to_axial(1, 0)
	var costs := Pathfinder.reachable(map, from, 2)
	expect_eq(costs[from], 0, "origin")
	expect_eq(costs[Hex.offset_to_axial(3, 0)], 2, "two plains")
	expect_eq(costs[Hex.offset_to_axial(1, 1)], 2, "one hill")
	expect_true(not costs.has(Hex.offset_to_axial(0, 0)), "water")
	expect_eq(costs[Hex.offset_to_axial(1, 2)], 2, "two plains going round the hill")
	expect_true(not costs.has(Hex.offset_to_axial(3, 2)), "too far")


func test_campaign_map_is_sound() -> void:
	var map := MapLoader.load_map(WORLD)
	expect_true(map.width > 300 and map.height > 250, "about 350 by 280 hexes")
	var counts := {}
	for hex in map.all_hexes():
		var terrain := map.terrain_at(hex)
		counts[terrain] = counts.get(terrain, 0) + 1
	for terrain in ["plains", "hills", "mountains", "forest", "marsh", "desert", "coast", "sea"]:
		expect_true(counts.get(terrain, 0) > 0, "the map has %s" % terrain)
	expect_true(map.river_edges().size() > 1000, "the map has rivers")
	for edge in map.river_edges():
		var a := Vector2i(edge.x, edge.y)
		var b: Vector2i = a + Hex.DIRECTIONS[edge.z]
		if not (map.is_land(a) and map.is_land(b)):
			expect_true(false, "river edge %s runs between two land hexes" % edge)

	expect_true(map.regions.size() > 180, "settlements from Britain to Bactria")
	var rome: Vector2i = map.regions["roma"]["settlement"]
	expect_eq(map.owner_at(rome), "rome", "Rome holds Roma")
	for id in map.regions:
		var settlement: Vector2i = map.regions[id]["settlement"]
		expect_eq(map.region_at(settlement), id, "%s settlement lies in its region" % id)
		expect_true(map.is_land(settlement), "%s settlement is on land" % id)
		expect_true(map.landmass_at(settlement) >= 0, "%s stands on a landmass" % id)
		expect_true(str(map.regions[id]["people"]) != "", "%s has a people" % id)
		expect_true(int(map.regions[id]["population"]) >= 1, "%s has a population" % id)
		if bool(map.regions[id]["italy"]):
			expect_eq(map.landmass_at(settlement), map.landmass_at(rome), "%s can be reached from Rome by land" % id)
		for hex in map.hexes_of_region(id):
			expect_true(map.is_land(hex), "region hex %s is land" % hex)
			expect_true(Hex.distance(hex, settlement) <= 1, "region hex %s is near its settlement" % hex)
		for other in map.regions:
			if other != id:
				expect_true(Hex.distance(settlement, map.regions[other]["settlement"]) >= Content.rule("city_spacing"), "%s and %s keep their distance" % [id, other])
	# Real geography, as far as 20 km hexes can show it.
	var clusium: Vector2i = map.regions["clusium"]["settlement"]
	expect_true(Hex.axial_to_offset(clusium).y < Hex.axial_to_offset(rome).y, "Clusium is north of Rome")
	expect_true(Hex.distance(rome, clusium) <= 9, "and about 130 km away")
	expect_true(Hex.distance(rome, map.regions["syracuse"]["settlement"]) >= 25, "Syracuse is far to the south")
	var sea_next_to_rome := false
	var tiber_at_rome := false
	for next in Hex.neighbors(rome):
		sea_next_to_rome = sea_next_to_rome or map.terrain_at(next) == "coast"
		tiber_at_rome = tiber_at_rome or map.has_river(rome, next)
	expect_true(sea_next_to_rome, "the sea is next to Rome")
	expect_true(tiber_at_rome, "the Tiber runs past Rome")
	var apennines := false
	for hex in Hex.in_range(map.regions["samnites"]["settlement"], 2):
		apennines = apennines or map.terrain_at(hex) == "mountains"
	expect_true(apennines, "the Apennines rise around the Samnites")


func test_campaign_map_round_trip() -> void:
	var map := MapLoader.load_map(WORLD)
	var copy = HexMap.from_dict(JSON.parse_string(JSON.stringify(map.to_dict())))
	expect_eq(copy.to_dict(), map.to_dict(), "round trip through JSON")
