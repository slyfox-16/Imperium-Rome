extends "res://tests/test_case.gd"

const GameState := preload("res://src/sim/game_state.gd")
const Campaign := preload("res://src/sim/campaign.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const AI := preload("res://src/sim/ai.gd")


func test_everyone_starts_at_peace() -> void:
	var state := Campaign.new_campaign(1)
	expect_eq(Diplomacy.status(state, "rome", "clusium"), "peace", "peace")
	expect_true(not Diplomacy.at_war(state, "rome", "clusium"), "not at war")
	expect_true(not Diplomacy.at_war(state, "rome", "rome"), "never with yourself")
	expect_true(Diplomacy.factions(state).size() > 120, "well over a hundred peoples on the map")
	expect_eq(Diplomacy.factions(Campaign.new_campaign(1, "res://data/scenarios/509bc_italy.json")).size(), 11, "eleven in the Italy scenario")
	expect_true(Diplomacy.strength(state, "rome") > Diplomacy.strength(state, "elea"), "Rome starts stronger than Elea")


func test_war_and_peace() -> void:
	var state := Campaign.new_campaign(1)
	expect_true(Diplomacy.declare_war(state, "rome", "clusium")["ok"], "declare war")
	expect_true(Diplomacy.at_war(state, "clusium", "rome"), "war runs both ways")
	expect_eq(Diplomacy.enemies_of(state, "rome"), ["clusium"] as Array[String], "enemies")
	expect_eq(Diplomacy.declare_war(state, "clusium", "rome")["error"], "already at war", "twice")
	expect_eq(Diplomacy.declare_war(state, "rome", "rome")["error"], "cannot fight yourself", "self")
	expect_eq(Diplomacy.make_peace(state, "rome", "samnites")["error"], "not at war", "no war to end")
	expect_true(Diplomacy.make_peace(state, "clusium", "rome")["ok"], "peace")
	expect_eq(Diplomacy.status(state, "rome", "clusium"), "peace", "at peace again")
	expect_eq(state.log.size(), 2, "both events logged")


func test_allies_join_a_defensive_war() -> void:
	var state := Campaign.new_campaign(1)
	expect_true(Diplomacy.form_alliance(state, "rome", "samnites")["ok"], "alliance")
	expect_eq(Diplomacy.allies_of(state, "samnites"), ["rome"] as Array[String], "allies")
	expect_eq(Diplomacy.declare_war(state, "rome", "samnites")["error"], "end the alliance first", "no war on an ally")
	expect_eq(Diplomacy.form_alliance(state, "rome", "samnites")["error"], "only factions at peace can ally", "twice")
	Diplomacy.declare_war(state, "picentes", "samnites")
	expect_true(Diplomacy.at_war(state, "rome", "picentes"), "Rome joins the war on its ally's side")
	expect_true(Diplomacy.end_alliance(state, "samnites", "rome")["ok"], "alliance ended")
	expect_eq(Diplomacy.status(state, "rome", "samnites"), "peace", "back to peace")
	expect_true(Diplomacy.at_war(state, "rome", "picentes"), "the war goes on")


func test_computer_answers_to_peace_and_alliance_offers() -> void:
	var state := Campaign.new_campaign(1)
	Diplomacy.declare_war(state, "rome", "elea")
	expect_true(not Diplomacy.accepts_peace(state, "elea", "rome"), "too early")
	state.turn += 4
	expect_true(Diplomacy.accepts_peace(state, "elea", "rome"), "the weaker side takes peace after four turns")
	expect_true(not Diplomacy.accepts_peace(state, "rome", "elea"), "the stronger side does not")
	expect_true(not Diplomacy.accepts_peace(state, "samnites", "rome"), "no war, no peace")
	expect_true(Diplomacy.accepts_alliance(state, "aequi", "rome"), "a weaker people allies with a stronger one")
	expect_true(not Diplomacy.accepts_alliance(state, "rome", "aequi"), "but not the other way round")
	Diplomacy.declare_war(state, "aequi", "elea")
	expect_true(Diplomacy.accepts_alliance(state, "rome", "aequi"), "unless they share an enemy")
	expect_true(not Diplomacy.accepts_alliance(state, "elea", "rome"), "never with an enemy")


func test_relations_survive_saving() -> void:
	var state := Campaign.new_campaign(1)
	Diplomacy.declare_war(state, "rome", "clusium")
	Diplomacy.form_alliance(state, "rome", "samnites")
	var copy = GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	expect_eq(copy.to_dict(), state.to_dict(), "round trip")
	expect_true(Diplomacy.at_war(copy, "rome", "clusium"), "war kept")
	expect_eq(Diplomacy.status(copy, "samnites", "rome"), "alliance", "alliance kept")
