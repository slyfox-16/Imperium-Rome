extends "res://tests/test_case.gd"

const Hex := preload("res://src/sim/hex.gd")
const GameState := preload("res://src/sim/game_state.gd")
const Campaign := preload("res://src/sim/campaign.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Cities := preload("res://src/sim/cities.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const AI := preload("res://src/sim/ai.gd")


# A whole game with no human: the computer plays Rome as well.
func _play(random_seed: int, turns: int) -> GameState:
	var state := Campaign.new_campaign(random_seed)
	for i in turns:
		AI.run_faction(state, "rome")
		state.end_turn()
	return state


func test_neighbors_start_on_the_map() -> void:
	var state := Campaign.new_campaign(1)
	for faction in ["latins", "veii", "sabines", "volsci"]:
		var has_city := false
		var has_stack := false
		for id in state.cities:
			has_city = has_city or state.cities[id]["owner"] == faction
		for id in state.stacks:
			has_stack = has_stack or state.stacks[id]["owner"] == faction
		expect_true(has_city, "%s has a city" % faction)
		expect_true(has_stack, "%s has an army" % faction)


func test_computer_builds_units_and_improvements() -> void:
	var state := Campaign.new_campaign(1)
	var veii: Dictionary = state.cities[Cities.at(state, state.map.regions["veii"]["settlement"])]
	AI.run_faction(state, "veii")
	expect_eq(veii["queue"].size(), 1, "an idle city gets something to build")
	expect_true(veii["queue"][0]["kind"] != "unit", "at peace with three units it improves the city")
	Diplomacy.declare_war(state, "veii", "caere")
	veii["queue"].clear()
	AI.run_faction(state, "veii")
	expect_eq(veii["queue"][0]["kind"], "unit", "at war it raises troops")


func test_computer_defends_its_settlement() -> void:
	var state := Campaign.new_campaign(1)
	var home: Vector2i = state.map.regions["hernici"]["settlement"]
	Diplomacy.declare_war(state, "rome", "hernici")
	var raiders := Stacks.create(state, "rome", home + Vector2i(1, 0), ["leves"])
	expect_true(raiders != -1, "raiders placed next to Anagnia")
	AI.run_faction(state, "hernici")
	expect_eq(state.battles.size(), 1, "the garrison attacks a weaker enemy at its gates")
	expect_eq(state.battles[0]["attacker"], "hernici", "attacker")


func test_computer_field_army_marches_on_an_enemy_settlement() -> void:
	var state := Campaign.new_campaign(1)
	Diplomacy.declare_war(state, "latins", "hernici")
	var army := Stacks.at(state, state.map.regions["latium"]["settlement"])
	var target: Vector2i = state.map.regions["hernici"]["settlement"]
	var before := Hex.distance(state.stacks[army]["hex"], target)
	state.stacks[Stacks.at(state, target)]["units"].append(Stacks.new_unit("hoplites"))
	state.stacks[Stacks.at(state, target)]["units"].append(Stacks.new_unit("hoplites"))
	AI.run_faction(state, "latins")
	expect_eq(state.stacks[army]["hex"], state.map.regions["latium"]["settlement"], "it does not attack a stronger army")
	state.stacks[Stacks.at(state, target)]["units"].resize(1)
	AI.run_faction(state, "latins")
	var fought := not state.battles.is_empty()
	var closer := state.stacks.has(army) and Hex.distance(state.stacks[army]["hex"], target) < before
	expect_true(fought or closer, "it goes after a weaker one")


func test_computer_leaves_the_player_alone_at_first() -> void:
	var state := Campaign.new_campaign(4)
	for i in 12:
		state.end_turn()
	expect_true(Diplomacy.enemies_of(state, "rome").is_empty(), "no war on the player in the first twelve turns")


func test_whole_games_run_headless_and_repeat_exactly() -> void:
	var first := _play(11, 120)
	var second := _play(11, 120)
	var other := _play(12, 120)
	expect_eq(first.turn, 121, "120 turns played")
	expect_eq(second.to_dict(), first.to_dict(), "the same seed gives the same game")
	expect_true(other.to_dict() != first.to_dict(), "another seed gives another game")
	expect_true(not first.battles.is_empty(), "battles were fought")
	var wars := 0
	var captures := 0
	for entry in first.log:
		wars += 1 if " declared war on " in entry["text"] else 0
	for id in first.map.regions:
		captures += 1 if first.map.regions[id]["owner"] != Campaign.new_campaign(11).map.regions[id]["owner"] else 0
	expect_true(captures > 0, "at least one settlement changed hands")
	for id in first.stacks:
		expect_true(first.stacks[id]["units"].size() <= 6, "no stack over the cap")
		expect_true(not first.stacks[id]["units"].is_empty(), "no empty stacks")
	var copy = GameState.from_dict(JSON.parse_string(JSON.stringify(first.to_dict())))
	expect_eq(copy.to_dict(), first.to_dict(), "a long game survives saving")
