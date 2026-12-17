extends "res://tests/test_case.gd"

const Hex := preload("res://src/sim/hex.gd")
const GameState := preload("res://src/sim/game_state.gd")
const MapLoader := preload("res://src/sim/map_loader.gd")
const Campaign := preload("res://src/sim/campaign.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Cities := preload("res://src/sim/cities.gd")
const Combat := preload("res://src/sim/combat.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Economy := preload("res://src/sim/economy.gd")
const Senate := preload("res://src/sim/senate.gd")
const SaveFile := preload("res://src/sim/save_file.gd")


func _state() -> GameState:
	var state := GameState.new()
	state.player = "rome"
	var rows: Array = []
	for row in 7:
		rows.append("p".repeat(14))
	state.map = MapLoader.from_authored({"terrain_rows": rows})
	Cities.found(state, "rome", "Roma", Hex.offset_to_axial(3, 3), 3)
	Senate.found(state, "rome")
	return state


func test_a_campaign_starts_with_a_senate_and_two_consuls() -> void:
	var state := Campaign.new_campaign(4)
	expect_true(Senate.has_senate(state, "rome"), "Rome has a Senate")
	expect_true(not Senate.has_senate(state, "clusium"), "Clusium has none")
	expect_eq(Senate.support(state, "rome"), 60, "starting support")
	expect_eq(state.realm["rome"]["characters"].size(), 8, "eight leading senators")
	expect_eq(state.realm["rome"]["consuls"].size(), 2, "two consuls")
	expect_true(state.realm["rome"]["consuls"][0] != state.realm["rome"]["consuls"][1], "two different men")
	var names := {}
	for character in state.realm["rome"]["characters"]:
		names[character["name"]] = true
	expect_eq(names.size(), 8, "no two senators share a name")


func test_the_senate_survives_a_save() -> void:
	var state := _state()
	Senate.record(state, "rome", "city_taken")
	var copy: GameState = GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	expect_eq(copy.to_dict(), state.to_dict(), "round trip")
	expect_eq(Senate.support(copy, "rome"), 68, "support kept")


func test_victories_and_defeats_move_support() -> void:
	var state := _state()
	Senate.record(state, "rome", "battle_won")
	expect_eq(Senate.support(state, "rome"), 63, "a victory: +3")
	Senate.record(state, "rome", "battle_lost")
	expect_eq(Senate.support(state, "rome"), 58, "a defeat: -5")
	Senate.record(state, "rome", "city_lost")
	expect_eq(Senate.support(state, "rome"), 43, "a city lost: -15")
	Senate.record(state, "rome", "city_taken")
	expect_eq(Senate.support(state, "rome"), 51, "a city taken: +8")
	Senate.change_support(state, "rome", 500)
	expect_eq(Senate.support(state, "rome"), 100, "never above 100")
	Senate.record(state, "samnites", "battle_won")
	expect_true(not state.realm.has("samnites"), "factions without a Senate are untouched")


func test_a_battle_is_reported_to_the_senate() -> void:
	var state := _state()
	var ours: int = Stacks.create(state, "rome", Hex.offset_to_axial(7, 3), ["hoplites", "hoplites", "hoplites"])
	var theirs: int = Stacks.create(state, "samnites", Hex.offset_to_axial(8, 3), ["leves"])
	Diplomacy.declare_war(state, "rome", "samnites")
	var result: Dictionary = Combat.attack(state, ours, state.stacks[theirs]["hex"])
	expect_true(result["ok"], "the attack happens")
	expect_true(Senate.support(state, "rome") != 60, "the Senate hears of it")


func test_the_senate_can_refuse_a_war() -> void:
	var state := _state()
	Stacks.create(state, "samnites", Hex.offset_to_axial(12, 3), ["leves"])
	Stacks.create(state, "taras", Hex.offset_to_axial(12, 5), ["leves"])
	state.realm["rome"]["senate"]["support"] = 39
	var refused: Dictionary = Senate.propose_war(state, "rome", "samnites")
	expect_true(not refused["ok"], "refused below 40")
	expect_eq(refused["error"], "the Senate refuses: its support is 39 and 40 is needed", "the reason")
	expect_true(not Diplomacy.at_war(state, "rome", "samnites"), "still at peace")
	state.realm["rome"]["senate"]["support"] = 40
	expect_true(Senate.propose_war(state, "rome", "samnites")["ok"], "allowed at 40")
	expect_true(Diplomacy.at_war(state, "rome", "samnites"), "now at war")
	state.realm["rome"]["senate"]["support"] = 10
	state.realm["rome"]["dictator_until"] = state.turn + 2
	expect_eq(Senate.war_error(state, "rome"), "", "a dictator needs no vote")
	expect_eq(Senate.war_error(state, "taras"), "", "no Senate, no vote")


func test_long_wars_and_high_taxes_wear_support_down() -> void:
	var state := _state()
	Stacks.create(state, "samnites", Hex.offset_to_axial(12, 3), ["leves"])
	state.turn = 4
	Senate.end_turn(state)
	expect_eq(Senate.support(state, "rome"), 60, "peace at normal taxes: steady")
	Economy.set_tax(state, "rome", "high")
	Senate.end_turn(state)
	expect_eq(Senate.support(state, "rome"), 59, "high taxes: -1 a year")
	expect_eq(state.realm["rome"]["senate"]["populares"], 41, "and the people's party grows")
	Economy.set_tax(state, "rome", "normal")
	Senate.end_turn(state)
	expect_eq(Senate.support(state, "rome"), 61, "peace mends it: +2")
	Diplomacy.declare_war(state, "rome", "samnites")
	Senate.end_turn(state)
	expect_eq(Senate.support(state, "rome"), 60, "war: -1 a year")
	state.turn = 5
	Senate.end_turn(state)
	expect_eq(Senate.support(state, "rome"), 60, "only once a year")


func test_new_consuls_every_year() -> void:
	var state := _state()
	var first: Array = state.realm["rome"]["consuls"].duplicate()
	var army: int = Stacks.create(state, "rome", Hex.offset_to_axial(4, 3), ["hoplites", "hoplites"])
	var patrol: int = Stacks.create(state, "rome", Hex.offset_to_axial(5, 3), ["leves"])
	var ages := {}
	for character in state.realm["rome"]["characters"]:
		ages[character["name"]] = int(character["age"])
	while state.season() != "winter":
		state.end_turn()
	expect_eq(state.realm["rome"]["consuls"], first, "the same consuls all year")
	state.end_turn()
	var second: Array = state.realm["rome"]["consuls"]
	expect_eq(second.size(), 2, "two new consuls")
	expect_true(not second.has(first[0]) and not second.has(first[1]), "never the same men two years running")
	expect_eq(state.stacks[army]["general"], second[0], "the first consul leads the largest army")
	expect_eq(state.stacks[patrol]["general"], second[1], "his colleague the next")
	for character in state.realm["rome"]["characters"]:
		if ages.has(character["name"]):
			expect_eq(int(character["age"]), ages[character["name"]] + 1, "%s is a year older" % character["name"])
	expect_eq(state.realm["rome"]["characters"].size(), 8, "the dead are replaced")


func test_a_great_general_keeps_his_command() -> void:
	var state := _state()
	var army: int = Stacks.create(state, "rome", Hex.offset_to_axial(4, 3), ["hoplites"], "Marcus Furius Camillus")
	while state.season() != "winter":
		state.end_turn()
	state.end_turn()
	expect_eq(state.stacks[army]["general"], "Marcus Furius Camillus", "no consul replaces him")


func test_a_consul_adds_his_skill_in_battle() -> void:
	var state := _state()
	var consul: String = state.realm["rome"]["consuls"][0]
	var skill := 0
	for character in state.realm["rome"]["characters"]:
		if character["name"] == consul:
			skill = int(character["skill"])
	var army: int = Stacks.create(state, "rome", Hex.offset_to_axial(7, 3), ["hoplites"], consul)
	var bonus: Dictionary = Senate.stack_bonus(state, state.stacks[army])
	expect_eq(bonus["percent"], skill * 2, "2% for each point of skill")
	expect_eq(bonus["label"], "Consul %s" % consul, "named in the battle report")
	state.stacks[army]["general"] = "Nobody"
	expect_eq(Senate.stack_bonus(state, state.stacks[army]), {}, "other generals get none")


func test_a_dictator_needs_a_threat_and_serves_six_months() -> void:
	var state := _state()
	expect_eq(Senate.dictator_error(state, "rome"), "no enemy threatens a city", "peace")
	var enemy: int = Stacks.create(state, "samnites", Hex.offset_to_axial(12, 3), ["leves"])
	Diplomacy.declare_war(state, "rome", "samnites")
	expect_eq(Senate.dictator_error(state, "rome"), "no enemy threatens a city", "the enemy is far away")
	state.stacks.erase(enemy)
	Stacks.create(state, "samnites", Hex.offset_to_axial(6, 3), ["leves"])
	expect_true(Senate.appoint_dictator(state, "rome")["ok"], "an enemy three hexes from Roma")
	expect_true(Senate.is_dictator_in_office(state, "rome"), "in office")
	var army: int = Stacks.create(state, "rome", Hex.offset_to_axial(3, 4), ["hoplites"])
	expect_eq(Senate.stack_bonus(state, state.stacks[army])["percent"], 15, "every army fights 15% better")
	expect_eq(Senate.dictator_error(state, "rome"), "a dictator is in office", "only one")
	state.turn += 2
	expect_true(not Senate.is_dictator_in_office(state, "rome"), "he lays the office down after two turns")
	expect_eq(Senate.dictator_error(state, "rome"), "the last dictator laid down his office too recently", "not again so soon")
	state.turn += 18
	expect_eq(Senate.dictator_error(state, "rome"), "", "after twenty turns")


func test_a_triumph_turns_a_conquest_into_support() -> void:
	var state := _state()
	expect_eq(Senate.hold_triumph(state, "rome")["error"], "no victory to celebrate", "nothing won")
	Senate.record(state, "rome", "city_taken")
	state.stockpiles["rome"]["wealth"] = 19
	expect_eq(Senate.hold_triumph(state, "rome")["error"], "needs 20 wealth", "too poor")
	state.stockpiles["rome"]["wealth"] = 25
	var culture: int = state.stockpiles["rome"]["culture"]
	var favor: int = state.stockpiles["rome"]["favor"]
	expect_true(Senate.hold_triumph(state, "rome")["ok"], "the triumph is held")
	expect_eq(state.stockpiles["rome"]["wealth"], 5, "20 wealth spent")
	expect_eq(state.stockpiles["rome"]["culture"], culture + 15, "15 culture")
	expect_eq(state.stockpiles["rome"]["favor"], favor + 5, "5 favor")
	expect_eq(Senate.support(state, "rome"), 78, "8 for the city and 10 for the triumph")
	expect_eq(Senate.hold_triumph(state, "rome")["error"], "no victory to celebrate", "one triumph per conquest")
