extends "res://tests/test_case.gd"

const Content := preload("res://src/sim/content.gd")
const GameState := preload("res://src/sim/game_state.gd")
const Campaign := preload("res://src/sim/campaign.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Cities := preload("res://src/sim/cities.gd")
const Rosters := preload("res://src/sim/rosters.gd")
const Emergence := preload("res://src/sim/emergence.gd")


func _owned(state: GameState, faction: String) -> int:
	var count := 0
	for id in state.map.regions:
		count += 1 if state.map.regions[id]["owner"] == faction else 0
	return count


func test_the_schedule_is_sound() -> void:
	var state := Campaign.new_campaign(1)
	var all: Dictionary = Emergence.entries()
	expect_true(all.size() >= 12, "a dozen moments or more")
	for id in all:
		var entry: Dictionary = all[id]
		expect_true(int(entry["year"]) < 0, "%s has a year BC" % id)
		expect_true(str(entry["text"]) != "", "%s tells the player" % id)
		expect_true(Content.factions().has(entry["faction"]), "%s names a known faction" % id)
		for region in entry.get("regions", []):
			expect_true(region == "*" or state.map.regions.has(region), "%s: region %s is on the map" % [id, region])
		for owner in entry.get("from", []):
			expect_true(Content.factions().has(owner), "%s: %s is a known faction" % [id, owner])
		for unit in entry.get("units", []):
			expect_true(Content.units().has(unit), "%s: unit %s exists" % [id, unit])


func test_only_a_campaign_of_the_whole_map_has_a_schedule() -> void:
	var state := Campaign.new_campaign(1, "res://data/scenarios/509bc_italy.json")
	state.year = -200
	state.end_turn()
	expect_true(not state.world.has("emerged"), "Italy alone has none")
	expect_eq(state.map.regions["felsina"]["owner"], "felsina", "and Felsina stays Etruscan")


func test_a_region_changes_hands_with_its_city_and_garrison() -> void:
	var state := Campaign.new_campaign(1)
	var place: Vector2i = state.map.regions["felsina"]["settlement"]
	var city: int = Cities.at(state, place)
	state.cities[city]["queue"].append({"kind": "unit", "id": "leves"})
	var stacks_before := state.stacks.size()
	expect_eq(Emergence.apply(state, "gauls_cross_the_alps"), 1, "one region moves")
	expect_eq(state.map.regions["felsina"]["owner"], "boii_cisalpine", "the region")
	expect_eq(state.cities[city]["owner"], "boii_cisalpine", "its city")
	expect_true(state.cities[city]["queue"].is_empty(), "the old queue is dropped")
	var garrison: Dictionary = state.stacks[Stacks.at(state, place)]
	expect_eq(garrison["owner"], "boii_cisalpine", "its garrison")
	expect_eq(garrison["general"], "Chieftain of Felsina", "under a new commander")
	expect_true(state.stacks.size() >= stacks_before, "no army vanishes")
	var boii_units := 0
	for id in state.stacks:
		if state.stacks[id]["owner"] == "boii_cisalpine":
			boii_units += state.stacks[id]["units"].size()
			expect_true(state.stacks[id]["units"].size() <= Content.rule("stack_cap"), "no stack over the cap")
	expect_true(boii_units >= 7, "three garrison units and four of the warband")
	expect_eq(state.log[-1]["text"], "Gauls have crossed the Alps and taken Felsina. The Boii now hold the valley of the Po.", "the player hears of it")
	expect_true(state.world["emerged"].has("gauls_cross_the_alps"), "it is remembered")


func test_nothing_is_taken_from_the_player() -> void:
	var state := Campaign.new_campaign(1)
	state.map.regions["felsina"]["owner"] = "rome"
	state.cities[Cities.at(state, state.map.regions["felsina"]["settlement"])]["owner"] = "rome"
	var news := state.log.size()
	expect_eq(Emergence.apply(state, "gauls_cross_the_alps"), 0, "no region moves")
	expect_eq(state.map.regions["felsina"]["owner"], "rome", "Rome keeps Felsina")
	expect_eq(state.log.size(), news, "and nothing is announced")


func test_alexander_takes_persia_and_the_successors_divide_it() -> void:
	var state := Campaign.new_campaign(1)
	var persian := _owned(state, "persia")
	expect_true(persian >= 40, "Persia is vast")
	Emergence.apply(state, "macedon_rises")
	expect_true(Rosters.units_of(state, "macedon").has("phalangites"), "Macedon learns the phalanx")
	expect_true(not Rosters.units_of(state, "athens").has("phalangites"), "Athens does not")
	expect_eq(state.realm["macedon"]["aggression"], 250, "and turns to war")
	expect_eq(state.map.regions["thessaly"]["owner"], "macedon", "Thessaly falls to Philip")
	Emergence.apply(state, "alexander")
	expect_eq(_owned(state, "persia"), 0, "nothing is left of Persia")
	expect_eq(_owned(state, "macedon"), persian + 2, "Macedon holds it all")
	Emergence.apply(state, "successors_egypt")
	Emergence.apply(state, "successors_asia")
	expect_eq(state.map.regions["memphis"]["owner"], "ptolemies", "Egypt to Ptolemy")
	expect_eq(state.map.regions["babylon"]["owner"], "seleucids", "Babylon to Seleucus")
	expect_eq(state.map.regions["sardis"]["owner"], "macedon", "the west stays with the kings of Macedon for now")
	Emergence.apply(state, "parthia")
	expect_eq(state.map.regions["parthia"]["owner"], "parthians", "Parthia breaks away")
	expect_true(Rosters.units_of(state, "parthians").has("cataphracts"), "with its cataphracts")
	var copy: GameState = GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	expect_eq(copy.to_dict(), state.to_dict(), "the changed world survives saving")
	expect_true(Rosters.units_of(copy, "macedon").has("phalangites"), "and so does what Macedon learned")


func test_a_successor_takes_only_what_its_forerunner_still_holds() -> void:
	var state := Campaign.new_campaign(1)
	# Without Alexander, Egypt is still Persian and Ptolemy gets nothing.
	expect_eq(Emergence.apply(state, "successors_egypt"), 0, "nothing to inherit")
	expect_eq(state.map.regions["memphis"]["owner"], "persia", "Egypt stays Persian")


func test_the_year_brings_each_moment_once() -> void:
	var state := Campaign.new_campaign(1)
	state.year = -401
	state.end_turn()
	expect_eq(state.map.regions["felsina"]["owner"], "felsina", "not before 400 BC")
	state.year = -400
	state.end_turn()
	expect_eq(state.map.regions["felsina"]["owner"], "boii_cisalpine", "in 400 BC")
	state.map.regions["felsina"]["owner"] = "clusium"
	state.end_turn()
	expect_eq(state.map.regions["felsina"]["owner"], "clusium", "and only once")
