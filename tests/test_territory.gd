extends "res://tests/test_case.gd"

const Hex := preload("res://src/sim/hex.gd")
const Content := preload("res://src/sim/content.gd")
const GameState := preload("res://src/sim/game_state.gd")
const MapLoader := preload("res://src/sim/map_loader.gd")
const Campaign := preload("res://src/sim/campaign.gd")
const Cities := preload("res://src/sim/cities.gd")
const Territory := preload("res://src/sim/territory.gd")
const Combat := preload("res://src/sim/combat.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")


# Open plains, 20 by 12, with sea along the west edge.
func _state() -> GameState:
	var state := GameState.new()
	var rows: Array = []
	for row in 12:
		rows.append("ssc" + "p".repeat(17))
	state.map = MapLoader.from_authored({"terrain_rows": rows})
	return state


func _hex(col: int, row: int) -> Vector2i:
	return Hex.offset_to_axial(col, row)


func test_a_new_city_holds_the_hexes_around_it() -> void:
	var state := _state()
	var id := Cities.found(state, "rome", "Roma", _hex(8, 5))
	var city: Dictionary = state.cities[id]
	var land := Territory.hexes(state, city)
	expect_eq(land.size(), 7, "the centre and the six hexes around it")
	for hex in land:
		expect_true(Hex.distance(hex, city["hex"]) <= 1, "all next to the centre")
		expect_eq(state.map.owner_at(hex), "rome", "held by the founder")
	expect_eq(state.map.regions[Territory.region_of(state, city)]["settlement"], city["hex"], "the city is the settlement")


func test_territory_grows_with_population() -> void:
	var state := _state()
	var id := Cities.found(state, "rome", "Roma", _hex(8, 5))
	var city: Dictionary = state.cities[id]
	expect_eq(Territory.target_size(1), 7, "one citizen")
	expect_eq(Territory.target_size(4), 13, "two more hexes for each citizen after the first")
	city["food_stored"] = Cities.growth_threshold(city)
	state.end_turn()
	expect_eq(city["population"], 2, "the city grew")
	var land := Territory.hexes(state, city)
	expect_eq(land.size(), 9, "and took two more hexes")
	for hex in land:
		expect_true(Hex.distance(hex, city["hex"]) <= 2, "the nearest free hexes go first")
	city["population"] = 60
	Territory.grow(state, city)
	land = Territory.hexes(state, city)
	expect_eq(land.size(), 37, "never further than three hexes from the centre")
	city["population"] = 1
	Territory.grow(state, city)
	expect_eq(Territory.hexes(state, city).size(), 37, "territory is not given back")
	var copy = GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	expect_eq(copy.to_dict(), state.to_dict(), "territory survives saving")


func test_territory_stops_at_deep_sea_and_at_other_cities() -> void:
	var state := _state()
	var west := Cities.found(state, "rome", "Ostia", _hex(3, 5), 60)
	for hex in Territory.hexes(state, state.cities[west]):
		expect_true(state.map.terrain_at(hex) != "sea", "no deep sea")
	var has_coast := false
	for hex in Territory.hexes(state, state.cities[west]):
		has_coast = has_coast or state.map.terrain_at(hex) == "coast"
	expect_true(has_coast, "coastal water is taken")
	expect_eq(Cities.found(state, "clusium", "Too close", _hex(9, 5)), -1, "six hexes away is too close")
	expect_eq(Cities.found(state, "clusium", "In their land", _hex(5, 5)), -1, "nor inside another city's territory")
	var east := Cities.found(state, "clusium", "Veii", _hex(10, 5), 60)
	expect_true(east != -1, "seven hexes away is allowed")
	for hex in Territory.hexes(state, state.cities[east]):
		expect_eq(state.map.owner_at(hex), "clusium", "each hex has one owner")
	expect_eq(Territory.hexes(state, state.cities[east]).size(), 37, "the spacing leaves both cities their full territory")


func test_campaign_cities_start_with_territory() -> void:
	var state := Campaign.new_campaign(1)
	var rome: Dictionary = state.cities[Cities.at(state, state.map.regions["roma"]["settlement"])]
	expect_eq(Territory.hexes(state, rome).size(), Territory.target_size(3), "Rome's three citizens hold eleven hexes")
	expect_eq(Cities.worked_tiles(state, rome).size(), 3, "and work three of them")


# The complaint that started the siege rules: Rome's first army could not
# take the town next door.
func test_rome_can_take_a_neighbour_with_its_first_army() -> void:
	for random_seed in [1, 2, 3]:
		var state := Campaign.new_campaign(random_seed)
		Diplomacy.declare_war(state, "rome", "clusium")
		var army := Stacks.at(state, state.map.regions["roma"]["settlement"])
		var target: Vector2i = state.map.regions["clusium"]["settlement"]
		var turns := 0
		while state.map.regions["clusium"]["owner"] != "rome" and turns < 40 and state.stacks.has(army):
			turns += 1
			var holder := Stacks.at(state, target)
			if holder == -1:
				Stacks.move(state, army, target)
			elif Hex.distance(state.stacks[army]["hex"], target) > 1:
				var camp := target
				for hex in Hex.neighbors(target):
					if state.map.is_land(hex) and Stacks.at(state, hex) == -1 and (camp == target or Hex.distance(hex, state.stacks[army]["hex"]) < Hex.distance(camp, state.stacks[army]["hex"])):
						camp = hex
				Stacks.move(state, army, camp)
			else:
				var odds := Combat.modifiers(state, state.stacks[army], state.stacks[holder])
				if Combat.power(state.stacks[army], "attacker", odds) * 10 >= Combat.power(state.stacks[holder], "defender", odds) * 13:
					Combat.attack(state, army, target)
			state.end_turn()
		expect_eq(state.map.regions["clusium"]["owner"], "rome", "seed %d: Clusium falls" % random_seed)
