extends "res://tests/test_case.gd"

const Hex := preload("res://src/sim/hex.gd")
const Content := preload("res://src/sim/content.gd")
const GameState := preload("res://src/sim/game_state.gd")
const MapLoader := preload("res://src/sim/map_loader.gd")
const Campaign := preload("res://src/sim/campaign.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Cities := preload("res://src/sim/cities.gd")
const Pathfinder := preload("res://src/sim/pathfinder.gd")
const Population := preload("res://src/sim/population.gd")
const Rosters := preload("res://src/sim/rosters.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const AI := preload("res://src/sim/ai.gd")

const PEOPLES := ["italic", "greek", "punic", "african", "celtic", "germanic", "iberian", "balkan", "steppe", "persian", "eastern", "egyptian", "arab"]


# Two islands of plains with a strip of sea between them. A city of Rome
# stands on the western one, in a region of Celts.
func _state() -> GameState:
	var state := GameState.new()
	state.player = "rome"
	var rows: Array = []
	for row in 7:
		rows.append("pppppppsspppppp")
	state.map = MapLoader.from_authored({"terrain_rows": rows})
	var hex := Hex.offset_to_axial(3, 3)
	state.map.add_region("gaul", {"name": "Gaul", "owner": "rome", "settlement_name": "Lutetia", "settlement": hex, "people": "celtic"})
	state.map.set_region(hex, "gaul")
	Cities.found(state, "rome", "Lutetia", hex, 3)
	return state


func test_every_people_has_a_roster() -> void:
	var units: Dictionary = Content.units()
	for people in PEOPLES:
		var lines := {}
		var auxiliaries := 0
		for id in units:
			if str(units[id].get("roster", "")) == people:
				lines[units[id]["line"]] = true
				auxiliaries += 1 if bool(units[id].get("auxiliary", false)) else 0
		expect_true(lines.size() >= 2, "%s units come in at least two kinds" % people)
		if people != "italic" and people != "punic":
			expect_true(auxiliaries >= 1, "%s offers an auxiliary" % people)
	for id in units:
		expect_true(not units[id].has("roster") or PEOPLES.has(units[id]["roster"]) or ["roman", "hellenistic", "elephants", "parthian"].has(units[id]["roster"]), "%s names a known roster" % id)


func test_every_faction_can_raise_an_army() -> void:
	var factions: Dictionary = Content.factions()
	expect_true(factions.size() > 120, "well over a hundred peoples")
	for id in factions:
		expect_true(str(factions[id]["name"]) != "" and str(factions[id]["color"]).begins_with("#"), "%s has a name and a color" % id)
		expect_true(Rosters.units_of(null, id).size() >= 2, "%s has units to raise" % id)
		expect_eq(Rosters.garrison(null, id, 3).size(), 3, "%s can garrison a city" % id)
	expect_true(Rosters.units_of(null, "rome").has("hoplites"), "Rome raises the Italic levy")
	expect_true(not Rosters.units_of(null, "rome").has("legionaries"), "reform units are not in the first roster")
	expect_true(Rosters.units_of(null, "carthage").has("numidian_cavalry") and Rosters.units_of(null, "carthage").has("sacred_band"), "Carthage has Punic and African units")
	expect_true(not Rosters.garrison(null, "carthage", 4).has("sacred_band"), "garrisons are not the costly units")


func test_a_people_raises_only_its_own_units() -> void:
	var state := _state()
	var city: Dictionary = state.cities[1]
	expect_eq(Cities.queue_error(state, city, {"kind": "unit", "id": "hoplites"}), "", "Rome raises hoplites")
	expect_eq(Cities.queue_error(state, city, {"kind": "unit", "id": "impedimenta"}), "", "anyone builds a baggage train")
	expect_eq(Cities.queue_error(state, city, {"kind": "unit", "id": "greek_hoplites"}), "not raised here", "no Greek hoplites in Gaul")
	expect_eq(Cities.queue_error(state, city, {"kind": "unit", "id": "gaesatae"}), "not raised here", "Gaesatae are no auxiliaries")
	city["owner"] = "arverni"
	expect_eq(Cities.queue_error(state, city, {"kind": "unit", "id": "gaesatae"}), "", "the Arverni raise them")
	expect_eq(Cities.queue_error(state, city, {"kind": "unit", "id": "hoplites"}), "not raised here", "and no Roman hoplites")


func test_auxiliaries_come_from_the_foreigners_of_their_homeland() -> void:
	var state := _state()
	var city: Dictionary = state.cities[1]
	expect_eq(Rosters.people_of(state, city), "celtic", "a city among Celts")
	expect_eq(Rosters.class_of(null, "rome", "noble_cavalry"), "foreigners", "auxiliaries are foreigners to Rome")
	expect_eq(Rosters.class_of(null, "arverni", "noble_cavalry"), "patricians", "and nobles at home")
	expect_eq(Cities.queue_error(state, city, {"kind": "unit", "id": "noble_cavalry"}), "not enough foreigners", "none while the city is all Roman")
	Population.settle(city, 60)
	var before: int = city["manpower"]["foreigners"]
	var nobles: int = city["manpower"]["patricians"]
	expect_true(Cities.enqueue(state, 1, {"kind": "unit", "id": "noble_cavalry"})["ok"], "Celtic cavalry for Rome")
	city["production_stored"] = 100
	state.end_turn()
	var stack: int = Stacks.at(state, city["hex"])
	expect_eq(state.stacks[stack]["units"][0]["type"], "noble_cavalry", "the auxiliaries are raised")
	expect_true(city["manpower"]["foreigners"] < before, "from the foreigners")
	expect_true(city["manpower"]["patricians"] >= nobles, "not from the patricians")
	expect_eq(Cities.queue_error(state, city, {"kind": "unit", "id": "numidian_cavalry"}), "not raised here", "Numidians are raised in Numidia")


func test_the_campaign_fills_the_whole_map() -> void:
	var state := Campaign.new_campaign(5)
	expect_eq(state.cities.size(), state.map.regions.size(), "a city on every settlement")
	var owners := {}
	for id in state.cities:
		var city: Dictionary = state.cities[id]
		owners[city["owner"]] = int(owners.get(city["owner"], 0)) + 1
		var stack: int = Stacks.at(state, city["hex"])
		expect_true(stack != -1 and state.stacks[stack]["owner"] == city["owner"], "%s has a garrison" % city["name"])
		if stack != -1:
			expect_true(state.stacks[stack]["general"] != "", "%s has a commander" % city["name"])
	expect_true(owners["persia"] >= 40, "Persia rules from the Nile to Bactria")
	expect_true(owners["carthage"] >= 5, "Carthage holds Africa and the islands")
	expect_eq(owners["rome"], 1, "Rome is one city")
	for people in ["athens", "sparta", "macedon", "massalia", "tyre", "scythians", "arverni", "cherusci", "catuvellauni"]:
		expect_true(owners.has(people), "%s is on the map" % people)
	var babylon: int = Cities.at(state, state.map.regions["babylon"]["settlement"])
	expect_eq(state.cities[babylon]["population"], 6, "Babylon is the largest city")
	expect_eq(Rosters.people_of(state, state.cities[babylon]), "eastern", "of the eastern peoples")
	var copy: GameState = GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	expect_eq(copy.to_dict(), state.to_dict(), "the whole world survives saving")


func test_landmasses_tell_islands_apart() -> void:
	var state := _state()
	var west := Hex.offset_to_axial(1, 1)
	var east := Hex.offset_to_axial(12, 5)
	expect_eq(state.map.landmass_at(west), state.map.landmass_at(Hex.offset_to_axial(5, 6)), "one island, one number")
	expect_true(state.map.landmass_at(west) != state.map.landmass_at(east), "another island, another number")
	expect_eq(state.map.landmass_at(Hex.offset_to_axial(7, 3)), -1, "water has none")
	expect_true(Pathfinder.find_path(state.map, west, east)["path"].is_empty(), "no route across the sea")
	state.map.set_terrain(Hex.offset_to_axial(7, 3), "plains")
	state.map.set_terrain(Hex.offset_to_axial(8, 3), "plains")
	expect_eq(state.map.landmass_at(west), state.map.landmass_at(east), "a land bridge joins them")
	expect_true(not Pathfinder.find_path(state.map, west, east)["path"].is_empty(), "and opens a route")


func test_a_route_search_can_be_capped() -> void:
	var state := _state()
	var from := Hex.offset_to_axial(0, 0)
	var to := Hex.offset_to_axial(6, 6)
	expect_true(not Pathfinder.find_path(state.map, from, to)["path"].is_empty(), "a route without a cap")
	expect_true(Pathfinder.find_path(state.map, from, to, {}, 3)["path"].is_empty(), "none after looking at three hexes")
	expect_true(not Pathfinder.find_path(state.map, from, to, {}, 500)["path"].is_empty(), "a generous cap changes nothing")


func test_the_stack_index_follows_moves_and_losses() -> void:
	var state := _state()
	var a: int = Stacks.create(state, "rome", Hex.offset_to_axial(1, 1), ["hoplites"])
	expect_eq(Stacks.at(state, Hex.offset_to_axial(1, 1)), a, "found where it was made")
	Stacks.move(state, a, Hex.offset_to_axial(2, 1))
	expect_eq(Stacks.at(state, Hex.offset_to_axial(1, 1)), -1, "gone from the old hex")
	expect_eq(Stacks.at(state, Hex.offset_to_axial(2, 1)), a, "found on the new hex")
	state.stacks.erase(a)
	expect_eq(Stacks.at(state, Hex.offset_to_axial(2, 1)), -1, "gone when the stack is gone")


func test_computer_players_do_not_war_across_the_sea() -> void:
	var state := _state()
	var east := Hex.offset_to_axial(12, 3)
	state.map.add_region("isle", {"name": "Isle", "owner": "taras", "settlement_name": "Isle", "settlement": east, "people": "greek"})
	state.map.set_region(east, "isle")
	Cities.found(state, "taras", "Isle", east, 2)
	Stacks.create(state, "taras", east, ["greek_hoplites", "greek_hoplites", "greek_hoplites"])
	state.player = ""
	for turn in 300:
		AI.run_faction(state, "taras")
	expect_true(not Diplomacy.at_war(state, "taras", "rome"), "no war on a people it cannot reach")
	state.map.set_terrain(Hex.offset_to_axial(7, 3), "plains")
	state.map.set_terrain(Hex.offset_to_axial(8, 3), "plains")
	for turn in 600:
		AI.run_faction(state, "taras")
	expect_true(Diplomacy.at_war(state, "taras", "rome"), "with a land bridge it comes in time")


func test_computer_players_raise_their_own_units_and_more_with_more_cities() -> void:
	var state := Campaign.new_campaign(8)
	for turn in 6:
		state.end_turn()
	var types := {}
	var persian_units := 0
	for id in state.stacks:
		var stack: Dictionary = state.stacks[id]
		if stack["owner"] == "persia":
			persian_units += stack["units"].size()
		for unit in stack["units"]:
			if stack["owner"] == "arverni":
				types[unit["type"]] = true
				expect_eq(str(Content.units()[unit["type"]]["roster"]), "celtic", "the Arverni field Celtic units")
	expect_true(not types.is_empty(), "the Arverni have an army")
	expect_true(persian_units > 100, "Persia keeps an army for its size")
