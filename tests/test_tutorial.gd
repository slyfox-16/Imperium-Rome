extends "res://tests/test_case.gd"

const Campaign := preload("res://src/sim/campaign.gd")
const Cities := preload("res://src/sim/cities.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const GameState := preload("res://src/sim/game_state.gd")
const Trees := preload("res://src/sim/trees.gd")
const Tutorial := preload("res://src/sim/tutorial.gd")

const ITALY := "res://data/scenarios/509bc_italy.json"
const KNOWN := ["research_chosen", "queue_used", "turn_at_least", "districts_at_least", "patron_chosen", "units_at_least", "any_agreement", "been_at_war", "cities_at_least"]


func test_the_steps_are_sound() -> void:
	var seen := {}
	expect_true(Tutorial.steps().size() >= 8, "a guided start")
	for step in Tutorial.steps():
		expect_true(not seen.has(step["id"]), "%s is listed once" % step["id"])
		seen[step["id"]] = true
		expect_true(step["title"] != "" and step["text"] != "", "%s has words" % step["id"])
		expect_true(KNOWN.has(step["when"]["type"]), "%s has a condition the rules know" % step["id"])


func test_a_new_game_starts_with_the_first_step() -> void:
	var state := Campaign.new_campaign(1, ITALY)
	expect_true(Tutorial.is_on(state), "the advisor is on")
	expect_eq(Tutorial.current(state)["id"], "research", "first: choose what to learn")
	expect_eq(Tutorial.taken(state), 0, "nothing behind us")


func test_taking_a_step_moves_to_the_next() -> void:
	var state := Campaign.new_campaign(1, ITALY)
	Trees.choose(state, "rome", "tech", "sling_drill")
	expect_eq(Tutorial.current(state)["id"], "research", "one tree is not both")
	Trees.choose(state, "rome", "culture", "sacred_law")
	expect_eq(Tutorial.current(state)["id"], "build", "next: the build queue")
	for id in state.cities:
		if state.cities[id]["owner"] == "rome":
			Cities.enqueue(state, id, {"kind": "unit", "id": "leves"})
	expect_eq(Tutorial.current(state)["id"], "end_turn", "next: end the turn")
	state.end_turn()
	expect_eq(Tutorial.current(state)["id"], "district", "next: a district")
	expect_eq(Tutorial.taken(state), 3, "three steps behind us")
	expect_true(state.world["tutorial"]["done"].has("build"), "taken steps are remembered")


func test_a_taken_step_does_not_come_back() -> void:
	var state := Campaign.new_campaign(1, ITALY)
	state.world["tutorial"]["done"] = ["research", "build", "end_turn", "district", "patron", "army", "neighbor"]
	expect_eq(Tutorial.current(state)["id"], "war", "waiting for a war")
	Diplomacy.declare_war(state, "rome", "clusium")
	expect_eq(Tutorial.current(state)["id"], "conquer", "at war")
	Tutorial.end_turn(state)
	Diplomacy.make_peace(state, "rome", "clusium")
	expect_eq(Tutorial.current(state)["id"], "conquer", "peace does not bring the step back")


func test_the_advisor_can_be_sent_away_and_survives_a_save() -> void:
	var state := Campaign.new_campaign(1, ITALY)
	Tutorial.set_off(state, true)
	expect_true(Tutorial.current(state).is_empty(), "silent")
	var copy: RefCounted = GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	expect_true(not Tutorial.is_on(copy), "still off after loading")
	Tutorial.set_off(copy, false)
	expect_eq(Tutorial.current(copy)["id"], "research", "and back again")
	var old := GameState.new()
	expect_true(Tutorial.current(old).is_empty(), "a game without the entry has no advisor")
