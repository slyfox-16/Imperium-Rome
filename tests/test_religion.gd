extends "res://tests/test_case.gd"

const Hex := preload("res://src/sim/hex.gd")
const GameState := preload("res://src/sim/game_state.gd")
const MapLoader := preload("res://src/sim/map_loader.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Cities := preload("res://src/sim/cities.gd")
const Combat := preload("res://src/sim/combat.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Religion := preload("res://src/sim/religion.gd")


func _state() -> GameState:
	var state := GameState.new()
	state.player = "rome"
	var rows: Array = []
	for row in 7:
		rows.append("p".repeat(12))
	state.map = MapLoader.from_authored({"terrain_rows": rows})
	Cities.found(state, "rome", "Roma", Hex.offset_to_axial(5, 3), 3)
	return state


func test_at_most_three_patron_gods() -> void:
	var state := _state()
	expect_eq(Religion.deities().size(), 10, "ten gods to choose from")
	for deity in ["jupiter", "mars", "ceres"]:
		expect_true(Religion.set_patron(state, "rome", deity, true)["ok"], "choose %s" % deity)
	expect_eq(Religion.set_patron(state, "rome", "venus", true)["error"], "only 3 patron gods at a time", "a fourth is refused")
	expect_eq(Religion.set_patron(state, "rome", "mars", true)["error"], "already a patron", "twice")
	expect_eq(Religion.set_patron(state, "rome", "odin", true)["error"], "no such god", "unknown god")
	expect_true(Religion.set_patron(state, "rome", "mars", false)["ok"], "drop Mars")
	expect_true(Religion.set_patron(state, "rome", "venus", true)["ok"], "now Venus fits")
	expect_eq(Religion.patrons_of(state, "rome"), ["jupiter", "ceres", "venus"], "patrons")


func test_favor_from_the_cities_is_shared_among_the_patrons() -> void:
	var state := _state()
	Religion.set_patron(state, "rome", "ceres", true)
	Religion.set_patron(state, "rome", "mars", true)
	state.cities[1]["buildings"].append("altar")
	var income: int = Cities.yields(state, state.cities[1])["favor"]
	expect_true(income >= 2, "an altar yields favor")
	state.end_turn()
	@warning_ignore("integer_division")
	expect_eq(Religion.favor_of(state, "rome", "ceres"), income / 2, "half to Ceres")
	@warning_ignore("integer_division")
	expect_eq(Religion.favor_of(state, "rome", "mars"), income / 2, "half to Mars")
	expect_eq(state.stockpiles["rome"]["favor"], income % 2, "the pile is handed over")


func test_favor_unlocks_tiers_of_gifts() -> void:
	var state := _state()
	var rome: Dictionary = state.cities[1]
	Religion.set_patron(state, "rome", "ceres", true)
	var food: int = Cities.yields(state, rome)["food"]
	state.realm_of("rome")["favor"] = {"ceres": 24}
	expect_eq(Religion.tier_of(state, "rome", "ceres"), 0, "24 favor is not enough")
	state.realm_of("rome")["favor"]["ceres"] = 25
	expect_eq(Cities.yields(state, rome)["food"], food + 1, "first tier of Ceres: 1 food in every city")
	state.realm_of("rome")["favor"]["ceres"] = 70
	expect_eq(Cities.yields(state, rome)["food"], food + 3, "second tier: 3 food")
	state.realm_of("rome")["favor"]["mars"] = 70
	Diplomacy.declare_war(state, "rome", "clusium")
	var army := Stacks.create(state, "rome", Hex.offset_to_axial(8, 3), ["hoplites"], "Brutus")
	var enemy := Stacks.create(state, "clusium", Hex.offset_to_axial(9, 3), ["hoplites"], "King")
	var list := Combat.modifiers(state, state.stacks[army], state.stacks[enemy])
	expect_eq(list[0], {"side": "attacker", "label": "Favor of the gods", "percent": 10}, "Mars adds 10% in battle")


func test_festivals_buy_favor() -> void:
	var state := _state()
	expect_eq(Religion.hold_festival(state, "rome")["error"], "choose a patron god first", "no patrons")
	Religion.set_patron(state, "rome", "jupiter", true)
	state.stockpiles["rome"]["wealth"] = 10
	expect_eq(Religion.hold_festival(state, "rome")["error"], "needs 30 wealth", "too poor")
	state.stockpiles["rome"]["wealth"] = 40
	expect_true(Religion.hold_festival(state, "rome")["ok"], "festival held")
	expect_eq(state.stockpiles["rome"]["wealth"], 10, "30 wealth spent")
	expect_eq(Religion.favor_of(state, "rome", "jupiter"), 10, "10 favor with each patron")
	state.realm_of("rome")["favor"]["jupiter"] = 98
	state.stockpiles["rome"]["wealth"] = 40
	Religion.hold_festival(state, "rome")
	expect_eq(Religion.favor_of(state, "rome", "jupiter"), 100, "favor stops at 100")


func test_a_neglected_god_sends_ill_omens() -> void:
	var state := _state()
	var rome: Dictionary = state.cities[1]
	Religion.set_patron(state, "rome", "jupiter", true)
	state.realm_of("rome")["favor"] = {"jupiter": 26}
	var blessed: int = Cities.yields(state, rome)["public_order"]
	Religion.set_patron(state, "rome", "jupiter", false)
	state.end_turn()
	expect_eq(Religion.favor_of(state, "rome", "jupiter"), 24, "a god who is no patron loses 2 favor a turn")
	expect_eq(Cities.yields(state, rome)["public_order"], blessed - 2, "his gift is gone and ill omens cost 1 order more")
	expect_eq(state.log[-1]["text"], "Jupiter is neglected. Ill omens trouble the people.", "the player is told")
	for i in 8:
		state.end_turn()
	var labels := Cities.yield_sources(state, rome).map(func(source: Dictionary) -> String: return source["label"])
	expect_true(not labels.has("Ill omens"), "the omens pass after 8 turns")
	var copy = GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	expect_eq(copy.to_dict(), state.to_dict(), "religion survives saving")
