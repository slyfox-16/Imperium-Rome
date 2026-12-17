extends "res://tests/test_case.gd"

const GameState := preload("res://src/sim/game_state.gd")
const Campaign := preload("res://src/sim/campaign.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const AI := preload("res://src/sim/ai.gd")


func test_everyone_starts_at_peace() -> void:
	var state := Campaign.new_campaign(1)
	expect_eq(Diplomacy.status(state, "rome", "veii"), "peace", "peace")
	expect_true(not Diplomacy.at_war(state, "rome", "veii"), "not at war")
	expect_true(not Diplomacy.at_war(state, "rome", "rome"), "never with yourself")
	expect_eq(Diplomacy.factions(state).size(), 14, "fourteen peoples on the map")
	expect_true(Diplomacy.strength(state, "rome") > Diplomacy.strength(state, "hernici"), "Rome starts stronger than the Hernici")


func test_war_and_peace() -> void:
	var state := Campaign.new_campaign(1)
	expect_true(Diplomacy.declare_war(state, "rome", "veii")["ok"], "declare war")
	expect_true(Diplomacy.at_war(state, "veii", "rome"), "war runs both ways")
	expect_eq(Diplomacy.enemies_of(state, "rome"), ["veii"] as Array[String], "enemies")
	expect_eq(Diplomacy.declare_war(state, "veii", "rome")["error"], "already at war", "twice")
	expect_eq(Diplomacy.declare_war(state, "rome", "rome")["error"], "cannot fight yourself", "self")
	expect_eq(Diplomacy.make_peace(state, "rome", "latins")["error"], "not at war", "no war to end")
	expect_true(Diplomacy.make_peace(state, "veii", "rome")["ok"], "peace")
	expect_eq(Diplomacy.status(state, "rome", "veii"), "peace", "at peace again")
	expect_eq(state.log.size(), 2, "both events logged")


func test_allies_join_a_defensive_war() -> void:
	var state := Campaign.new_campaign(1)
	expect_true(Diplomacy.form_alliance(state, "rome", "latins")["ok"], "alliance")
	expect_eq(Diplomacy.allies_of(state, "latins"), ["rome"] as Array[String], "allies")
	expect_eq(Diplomacy.declare_war(state, "rome", "latins")["error"], "end the alliance first", "no war on an ally")
	expect_eq(Diplomacy.form_alliance(state, "rome", "latins")["error"], "only factions at peace can ally", "twice")
	Diplomacy.declare_war(state, "volsci", "latins")
	expect_true(Diplomacy.at_war(state, "rome", "volsci"), "Rome joins the war on its ally's side")
	expect_true(Diplomacy.end_alliance(state, "latins", "rome")["ok"], "alliance ended")
	expect_eq(Diplomacy.status(state, "rome", "latins"), "peace", "back to peace")
	expect_true(Diplomacy.at_war(state, "rome", "volsci"), "the war goes on")


func test_computer_answers_to_peace_and_alliance_offers() -> void:
	var state := Campaign.new_campaign(1)
	Diplomacy.declare_war(state, "rome", "hernici")
	expect_true(not Diplomacy.accepts_peace(state, "hernici", "rome"), "too early")
	state.turn += 4
	expect_true(Diplomacy.accepts_peace(state, "hernici", "rome"), "the weaker side takes peace after four turns")
	expect_true(not Diplomacy.accepts_peace(state, "rome", "hernici"), "the stronger side does not")
	expect_true(not Diplomacy.accepts_peace(state, "latins", "rome"), "no war, no peace")
	expect_true(Diplomacy.accepts_alliance(state, "aequi", "rome"), "a weaker people allies with a stronger one")
	expect_true(not Diplomacy.accepts_alliance(state, "rome", "aequi"), "but not the other way round")
	Diplomacy.declare_war(state, "aequi", "hernici")
	expect_true(Diplomacy.accepts_alliance(state, "rome", "aequi"), "unless they share an enemy")
	expect_true(not Diplomacy.accepts_alliance(state, "hernici", "rome"), "never with an enemy")


func test_relations_survive_saving() -> void:
	var state := Campaign.new_campaign(1)
	Diplomacy.declare_war(state, "rome", "veii")
	Diplomacy.form_alliance(state, "rome", "latins")
	var copy = GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	expect_eq(copy.to_dict(), state.to_dict(), "round trip")
	expect_true(Diplomacy.at_war(copy, "rome", "veii"), "war kept")
	expect_eq(Diplomacy.status(copy, "latins", "rome"), "alliance", "alliance kept")
