extends "res://tests/test_case.gd"

const Hex := preload("res://src/sim/hex.gd")
const GameState := preload("res://src/sim/game_state.gd")
const MapLoader := preload("res://src/sim/map_loader.gd")
const Cities := preload("res://src/sim/cities.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Fog := preload("res://src/sim/fog.gd")
const Campaign := preload("res://src/sim/campaign.gd")


# A city at column 3, row 2 on open plains, with a hill, a forest, sea to the
# west and a foreign region to the east.
func _state(population: int = 2) -> GameState:
	var state := GameState.new()
	state.map = MapLoader.from_authored({
		"terrain_rows": [
			"spppppp",
			"spphppp",
			"spppfpp",
			"spppppp",
			"spppppp",
		],
		"region_rows": [
			".....BB",
			".....BB",
			".....BB",
			".....BB",
			".....BB",
		],
		"regions": {"B": {"id": "east", "owner": "clusium", "settlement": [6, 2]}},
	})
	Cities.found(state, "rome", "Roma", _hex(3, 2), population)
	return state


func _hex(col: int, row: int) -> Vector2i:
	return Hex.offset_to_axial(col, row)


func test_found_needs_free_land() -> void:
	var state := _state()
	expect_eq(Cities.found(state, "rome", "Twin", _hex(3, 2)), -1, "hex already has a city")
	expect_eq(Cities.found(state, "rome", "Atlantis", _hex(0, 0)), -1, "water")
	expect_eq(Cities.at(state, _hex(3, 2)), 1, "city lookup")
	expect_eq(Cities.at(state, _hex(1, 1)), -1, "no city")


func test_citizens_work_the_best_tiles_in_reach() -> void:
	var state := _state(2)
	var city: Dictionary = state.cities[1]
	var worked := Cities.worked_tiles(state, city)
	expect_eq(worked.size(), 2, "one tile per citizen")
	for hex in worked:
		expect_eq(state.map.terrain_at(hex), "plains", "plains score best")
		expect_true(Hex.distance(hex, city["hex"]) <= 2, "within reach")
		expect_true(hex != city["hex"], "not the centre")
	city["population"] = 30
	expect_eq(Cities.worked_tiles(state, city).size(), 8, "no more tiles than the territory has")
	Cities.Territory.grow(state, city)
	for hex in Cities.worked_tiles(state, city):
		expect_true(state.map.owner_at(hex) == "rome", "never a foreign tile")


func test_yields_add_up_from_their_sources() -> void:
	var state := _state(2)
	var city: Dictionary = state.cities[1]
	var total := Cities.yields(state, city)
	# Centre 2 food 1 production, two plains 4 food 2 production, the city
	# itself 2 food 2 production 1 science 1 culture 6 order, two citizens
	# 2 wealth 2 science -2 order.
	expect_eq(total["food"], 8, "food")
	expect_eq(total["production"], 5, "production")
	expect_eq(total["wealth"], 2, "wealth")
	expect_eq(total["science"], 3, "science")
	expect_eq(total["culture"], 1, "culture")
	expect_eq(total["favor"], 0, "favor")
	expect_eq(total["public_order"], 4, "public order")
	var summed := 0
	for source in Cities.yield_sources(state, city):
		summed += source["yields"]["food"]
	expect_eq(summed, total["food"], "sources add up to the total")
	city["buildings"].append("temple")
	expect_eq(Cities.yields(state, city)["favor"], 3, "building yields count")


func test_city_grows_from_food_and_shrinks_when_starving() -> void:
	var state := _state(2)
	var city: Dictionary = state.cities[1]
	expect_eq(Cities.food_surplus(state, city), 4, "8 food less 2 a citizen")
	expect_eq(Cities.growth_threshold(city), 24, "10, plus 5 a citizen, plus the square of the citizens")
	for i in 4:
		state.end_turn()
	expect_eq(city["population"], 2, "not yet")
	expect_eq(city["food_stored"], 14, "a year's surplus: 4 in spring and summer, 5 at harvest, 1 in winter")
	state.end_turn()
	state.end_turn()
	expect_eq(city["population"], 2, "22 food is not 24")
	state.end_turn()
	expect_eq(city["population"], 3, "grew at the next harvest")
	expect_eq(city["food_stored"], 3, "store spent")

	for hex in state.map.all_hexes():
		if state.map.is_land(hex):
			state.map.set_terrain(hex, "mountains")
	city["population"] = 5
	expect_true(Cities.food_surplus(state, city) < 0, "mountains cannot feed five")
	state.end_turn()
	expect_eq(city["population"], 4, "starved")


func test_stockpiles_fill_each_turn() -> void:
	var state := _state(2)
	Cities.enqueue(state, 1, {"kind": "unit", "id": "hoplites"})
	state.end_turn()
	state.end_turn()
	expect_eq(state.stockpiles["rome"]["science"], 6, "science")
	expect_eq(state.stockpiles["rome"]["wealth"], 4, "wealth")
	expect_eq(state.stockpiles["rome"]["culture"], 2, "culture")


func test_idle_city_turns_production_into_wealth() -> void:
	var state := _state(2)
	state.end_turn()
	expect_eq(state.stockpiles["rome"]["wealth"], 4, "2 wealth plus half of 5 production")
	expect_eq(state.cities[1]["production_stored"], 0, "nothing stored")


func test_queue_builds_units_onto_the_city_stack() -> void:
	var state := _state(2)
	expect_true(Cities.enqueue(state, 1, {"kind": "unit", "id": "leves"})["ok"], "queue leves")
	expect_true(Cities.enqueue(state, 1, {"kind": "unit", "id": "leves"})["ok"], "queue more leves")
	expect_true(not Cities.enqueue(state, 1, {"kind": "unit", "id": "elephants"})["ok"], "unknown unit")
	for i in 3:
		state.end_turn()
	var stack_id := Stacks.at(state, _hex(3, 2))
	expect_true(stack_id != -1, "15 production in three turns raises the first unit")
	expect_eq(state.stacks[stack_id]["units"].size(), 1, "one unit")
	for i in 3:
		state.end_turn()
	expect_eq(state.stacks[stack_id]["units"].size(), 2, "second unit joins the stack")
	expect_true(state.cities[1]["queue"].is_empty(), "queue done")


func test_unit_waits_while_the_stack_is_full() -> void:
	var state := _state(2)
	Stacks.create(state, "rome", _hex(3, 2), ["leves", "leves", "leves", "leves", "leves", "leves"])
	Cities.enqueue(state, 1, {"kind": "unit", "id": "leves"})
	for i in 4:
		state.end_turn()
	expect_eq(state.cities[1]["queue"].size(), 1, "still waiting")
	Stacks.move(state, Stacks.at(state, _hex(3, 2)), _hex(3, 3), [0, 1])
	state.end_turn()
	expect_true(state.cities[1]["queue"].is_empty(), "raised once there is room")
	expect_eq(state.stacks[Stacks.at(state, _hex(3, 2))]["units"].size(), 5, "four stayed, one joined")


func test_districts_go_on_their_own_tile_within_reach() -> void:
	var state := _state(2)
	var city: Dictionary = state.cities[1]
	var forum := {"kind": "district", "id": "forum", "hex": _hex(2, 2)}
	expect_eq(Cities.enqueue(state, 1, {"kind": "district", "id": "forum", "hex": _hex(3, 2)})["error"], "not in the city's territory", "the centre")
	expect_eq(Cities.enqueue(state, 1, {"kind": "district", "id": "forum", "hex": _hex(6, 4)})["error"], "not in the city's territory", "too far")
	expect_eq(Cities.enqueue(state, 1, {"kind": "district", "id": "forum", "hex": _hex(5, 2)})["error"], "not in the city's territory", "foreign tile")
	expect_eq(Cities.enqueue(state, 1, {"kind": "district", "id": "forum", "hex": _hex(0, 2)}).get("ok"), false, "water")
	expect_true(Cities.enqueue(state, 1, forum)["ok"], "a good tile")
	expect_eq(Cities.enqueue(state, 1, forum)["error"], "already has this district", "only one forum")
	expect_eq(Cities.enqueue(state, 1, {"kind": "district", "id": "military_camp", "hex": _hex(2, 2)})["error"], "tile cannot take a district", "tile is spoken for")
	for i in 6:
		state.end_turn()
	expect_eq(city["districts"]["forum"], _hex(2, 2), "30 production in six turns builds the forum")
	city["population"] = 30
	expect_true(not Cities.worked_tiles(state, city).has(_hex(2, 2)), "a district tile is not worked")
	expect_eq(Cities.enqueue(state, 1, {"kind": "district", "id": "military_camp", "hex": _hex(2, 2)})["error"], "tile cannot take a district", "tile is taken")


func test_buildings_need_their_district() -> void:
	var state := _state(2)
	var city: Dictionary = state.cities[1]
	expect_eq(Cities.enqueue(state, 1, {"kind": "building", "id": "barracks"})["error"], "needs a military camp", "no camp yet")
	Cities.enqueue(state, 1, {"kind": "district", "id": "military_camp", "hex": _hex(2, 2)})
	expect_true(Cities.enqueue(state, 1, {"kind": "building", "id": "barracks"})["ok"], "queued behind its district")
	expect_eq(Cities.enqueue(state, 1, {"kind": "building", "id": "barracks"})["error"], "already has this building", "only one barracks")
	for i in 11:
		state.end_turn()
	expect_true(city["buildings"].has("barracks"), "55 production builds camp and barracks")
	expect_true(city["queue"].is_empty(), "queue done")

	Cities.enqueue(state, 1, {"kind": "district", "id": "temple_precinct", "hex": _hex(3, 3)})
	Cities.enqueue(state, 1, {"kind": "building", "id": "altar"})
	expect_true(Cities.dequeue(state, 1, 0), "cancel the precinct")
	expect_true(city["queue"].is_empty(), "the altar that needed it goes too")
	expect_true(not Cities.dequeue(state, 1, 3), "bad index")


func test_cities_see_and_survive_saving() -> void:
	var state := Campaign.new_campaign(3)
	var rome: Dictionary = state.cities[Cities.at(state, state.map.regions["roma"]["settlement"])]
	expect_eq(rome["name"], "Roma", "Rome is a city")
	expect_eq(rome["population"], 3, "starting citizens")
	expect_eq(Fog.at(state, "rome", rome["hex"] + Vector2i(3, 0)), Fog.VISIBLE, "cities see three hexes")
	expect_true(Cities.food_surplus(state, rome) > 0, "Rome can grow")
	Cities.enqueue(state, rome["id"], {"kind": "district", "id": "forum", "hex": _district_site(state, rome["id"], "forum")})
	Cities.enqueue(state, rome["id"], {"kind": "building", "id": "market"})
	Cities.enqueue(state, rome["id"], {"kind": "unit", "id": "leves"})
	for i in 9:
		state.end_turn()
	var copy = GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	expect_eq(copy.to_dict(), state.to_dict(), "round trip with a district, a queue and stockpiles")
	expect_true(not rome["districts"].is_empty(), "the forum was built before saving")


# The first tile around a city that can take the district.
func _district_site(state: GameState, city_id: int, district: String) -> Vector2i:
	for hex in Cities.Territory.hexes(state, state.cities[city_id]):
		if Cities.queue_error(state, state.cities[city_id], {"kind": "district", "id": district, "hex": hex}) == "":
			return hex
	return state.cities[city_id]["hex"]
