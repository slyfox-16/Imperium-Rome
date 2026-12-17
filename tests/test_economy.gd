extends "res://tests/test_case.gd"

const Hex := preload("res://src/sim/hex.gd")
const Content := preload("res://src/sim/content.gd")
const GameState := preload("res://src/sim/game_state.gd")
const MapLoader := preload("res://src/sim/map_loader.gd")
const SaveFile := preload("res://src/sim/save_file.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Cities := preload("res://src/sim/cities.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Economy := preload("res://src/sim/economy.gd")


# Open plains with Rome in the middle and Veii eight hexes to the east.
func _state() -> GameState:
	var state := GameState.new()
	state.player = "rome"
	var rows: Array = []
	for row in 7:
		rows.append("p".repeat(32))
	state.map = MapLoader.from_authored({"terrain_rows": rows})
	Cities.found(state, "rome", "Roma", _hex(12, 3), 3)
	Cities.found(state, "clusium", "Veii", _hex(20, 3), 2)
	return state


func _hex(col: int, row: int) -> Vector2i:
	return Hex.offset_to_axial(col, row)


func test_tax_level_trades_wealth_against_food_and_order() -> void:
	var state := _state()
	var rome: Dictionary = state.cities[1]
	expect_eq(Economy.tax_of(state, "rome"), "normal", "taxes start normal")
	var normal := Cities.yields(state, rome)
	expect_true(Economy.set_tax(state, "rome", "high")["ok"], "raise taxes")
	var high := Cities.yields(state, rome)
	expect_true(high["wealth"] > normal["wealth"], "more wealth")
	expect_eq(high["public_order"], normal["public_order"] - 2, "less order")
	expect_eq(high["food"], normal["food"] - 1, "less food")
	Economy.set_tax(state, "rome", "low")
	var low := Cities.yields(state, rome)
	expect_true(low["wealth"] < normal["wealth"], "less wealth")
	expect_eq(low["public_order"], normal["public_order"] + 1, "more order")
	expect_eq(Economy.set_tax(state, "rome", "ruinous")["error"], "no such tax level", "unknown level")
	expect_eq(Cities.yields(state, state.cities[2])["public_order"], 4, "Veii's taxes are its own")


func test_cities_trade_with_cities_in_range_unless_at_war() -> void:
	var state := _state()
	var rome: Dictionary = state.cities[1]
	var routes := Economy.trade_routes(state, rome)
	expect_eq(routes.size(), 1, "one route for a city with no forum")
	expect_eq(routes[0], {"name": "Veii", "wealth": 2}, "foreign trade pays 2")
	var with_trade: int = Cities.yields(state, rome)["wealth"]
	Diplomacy.declare_war(state, "rome", "clusium")
	expect_true(Economy.trade_routes(state, rome).is_empty(), "war cuts the route")
	expect_eq(Cities.yields(state, rome)["wealth"], with_trade - 2, "and its wealth")
	Diplomacy.make_peace(state, "rome", "clusium")
	Cities.found(state, "rome", "Ostia", _hex(4, 3), 1)
	Cities.found(state, "taras", "Taras", _hex(29, 3), 1)
	rome["districts"]["forum"] = _hex(11, 3)
	rome["buildings"].append("market")
	routes = Economy.trade_routes(state, rome)
	expect_eq(routes.size(), 2, "a forum and a market give three routes, but only two cities are within 12 hexes")
	expect_eq(routes[1], {"name": "Ostia", "wealth": 1}, "trade between one's own cities pays 1")


func test_armies_beyond_the_citizen_levy_cost_upkeep() -> void:
	var state := _state()
	Stacks.create(state, "rome", _hex(12, 3), ["hoplites", "hoplites", "leves", "leves"], "Brutus")
	expect_eq(Economy.upkeep(state, "rome"), 0, "four units a city serve at their own cost")
	var second := Stacks.create(state, "rome", _hex(13, 3), ["hoplites", "leves", "leves"])
	expect_eq(Economy.upkeep(state, "rome"), 3, "1 wealth for each unit beyond that")
	state.stockpiles["rome"]["wealth"] = 10
	var income: int = Cities.yields(state, state.cities[1])["wealth"]
	state.end_turn()
	@warning_ignore("integer_division")
	var idle: int = Cities.yields(state, state.cities[1])["production"] / 2
	expect_true(state.stockpiles["rome"]["wealth"] <= 10 + income + idle + 2 - 3, "upkeep is paid each turn")
	state.stockpiles["rome"]["wealth"] = -50
	state.end_turn()
	expect_eq(state.stockpiles["rome"]["wealth"], 0, "an empty treasury stays at nothing")
	expect_eq(state.stacks[second]["units"][0]["health"], 95, "and unpaid men desert")
	expect_eq(state.log[-1]["text"], "The treasury is empty. Unpaid troops are deserting.", "the player is told")
	var copy = GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	expect_eq(copy.to_dict(), state.to_dict(), "taxes and arrears survive saving")


func test_a_captured_city_is_plundered() -> void:
	var state := _state()
	Diplomacy.declare_war(state, "rome", "clusium")
	Stacks.create(state, "rome", _hex(20, 3), ["hoplites"], "Brutus")
	var before: int = state.stockpiles["rome"]["wealth"]
	state.end_turn()
	expect_true(state.stockpiles["rome"]["wealth"] >= before + 20, "10 wealth a citizen")
	var found := false
	for entry in state.log:
		found = found or entry["text"] == "Rome plundered 20 wealth from Veii."
	expect_true(found, "logged")


func test_unrest_halves_production() -> void:
	var state := _state()
	var rome: Dictionary = state.cities[1]
	Cities.enqueue(state, 1, {"kind": "district", "id": "forum", "hex": _hex(11, 3)})
	state.end_turn()
	var calm: int = rome["production_stored"]
	rome["production_stored"] = 0
	rome["foreign_percent"] = 100
	rome["population"] = 8
	expect_true(Cities.yields(state, rome)["public_order"] < 0, "a large foreign city is restless")
	var production: int = Cities.yields(state, rome)["production"]
	state.end_turn()
	@warning_ignore("integer_division")
	expect_eq(rome["production_stored"], production / 2, "half its production is lost to unrest")
	expect_true(calm > 0, "a calm city builds at full speed")


func test_saves_from_before_realms_load() -> void:
	var state := _state()
	var old: Dictionary = JSON.parse_string(JSON.stringify(state.to_dict()))
	old["save_version"] = 7
	old.erase("realm")
	old.erase("world")
	var loaded = GameState.from_dict(SaveFile.migrate(old))
	expect_eq(Economy.tax_of(loaded, "rome"), "normal", "normal taxes")
