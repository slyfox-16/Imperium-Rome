extends "res://tests/test_case.gd"

const Hex := preload("res://src/sim/hex.gd")
const GameState := preload("res://src/sim/game_state.gd")
const Campaign := preload("res://src/sim/campaign.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Cities := preload("res://src/sim/cities.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Combat := preload("res://src/sim/combat.gd")
const AI := preload("res://src/sim/ai.gd")


# A whole game with no human: the computer plays Rome as well.
# Long games are played on Italy alone, which takes a fraction of the time
# of the whole map.
func _play(random_seed: int, turns: int, scenario: String = "res://data/scenarios/509bc_italy.json") -> GameState:
	var state := Campaign.new_campaign(random_seed, scenario)
	for i in turns:
		AI.run_faction(state, "rome")
		state.end_turn()
	return state


func test_neighbors_start_on_the_map() -> void:
	var state := Campaign.new_campaign(1)
	for faction in ["samnites", "clusium", "pisae", "picentes"]:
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
	var veii: Dictionary = state.cities[Cities.at(state, state.map.regions["clusium"]["settlement"])]
	AI.run_faction(state, "clusium")
	expect_eq(veii["queue"].size(), 1, "an idle city gets something to build")
	expect_true(veii["queue"][0]["kind"] != "unit", "at peace with three units it improves the city")
	Diplomacy.declare_war(state, "clusium", "felsina")
	veii["queue"].clear()
	AI.run_faction(state, "clusium")
	expect_eq(veii["queue"][0]["kind"], "unit", "at war it raises troops")


func test_computer_defends_its_settlement() -> void:
	var state := Campaign.new_campaign(1)
	var home: Vector2i = state.map.regions["samnites"]["settlement"]
	Diplomacy.declare_war(state, "rome", "samnites")
	var raiders := -1
	for hex in Hex.neighbors(home):
		if raiders == -1 and state.map.is_land(hex):
			raiders = Stacks.create(state, "rome", hex, ["leves"])
	expect_true(raiders != -1, "raiders placed next to Bovianum")
	AI.run_faction(state, "samnites")
	expect_eq(state.battles.size(), 1, "the garrison attacks a weaker enemy at its gates")
	expect_eq(state.battles[0]["attacker"], "samnites", "attacker")


func test_computer_field_army_besieges_then_storms() -> void:
	var state := Campaign.new_campaign(1)
	Diplomacy.declare_war(state, "clusium", "picentes")
	var army := Stacks.at(state, state.map.regions["clusium"]["settlement"])
	var target: Vector2i = state.map.regions["picentes"]["settlement"]
	var garrison := Stacks.at(state, target)
	for i in 4:
		state.stacks[garrison]["units"].append(Stacks.new_unit("hoplites"))
	for i in 12:
		AI.run_faction(state, "clusium")
		Stacks.refresh_moves(state)
	expect_true(state.battles.is_empty(), "it does not storm a garrison it cannot beat")
	expect_eq(Hex.distance(state.stacks[army]["hex"], target), 1, "it camps next to the town")
	expect_eq(Combat.besieger_of(state, "picentes"), "", "three units cannot besiege six")
	state.stacks[garrison]["units"].resize(1)
	expect_eq(Combat.besieger_of(state, "picentes"), "clusium", "but they can besiege one")
	AI.run_faction(state, "clusium")
	expect_eq(state.battles.size(), 1, "it storms a garrison it can beat")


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
	for entry in first.log:
		wars += 1 if " declared war on " in entry["text"] else 0
	expect_true(wars > 0, "wars were declared")
	for id in first.stacks:
		expect_true(first.stacks[id]["units"].size() <= 6, "no stack over the cap")
		expect_true(not first.stacks[id]["units"].is_empty(), "no empty stacks")
	var copy = GameState.from_dict(JSON.parse_string(JSON.stringify(first.to_dict())))
	expect_eq(copy.to_dict(), first.to_dict(), "a long game survives saving")
