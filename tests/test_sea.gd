extends "res://tests/test_case.gd"

const Hex := preload("res://src/sim/hex.gd")
const Content := preload("res://src/sim/content.gd")
const GameState := preload("res://src/sim/game_state.gd")
const MapLoader := preload("res://src/sim/map_loader.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Cities := preload("res://src/sim/cities.gd")
const Combat := preload("res://src/sim/combat.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Supply := preload("res://src/sim/supply.gd")
const Pathfinder := preload("res://src/sim/pathfinder.gd")


# Two shores of plains, columns 0-3 and 14-17, with ten columns of water
# between them.
func _state() -> GameState:
	var state := GameState.new()
	state.player = "rome"
	var rows: Array = []
	for row in 7:
		rows.append("pppp" + "s".repeat(10) + "pppp")
	state.map = MapLoader.from_authored({"terrain_rows": rows})
	return state


func _at(col: int, row: int = 3) -> Vector2i:
	return Hex.offset_to_axial(col, row)


func test_an_army_embarks_from_the_shore() -> void:
	var state := _state()
	var army: int = Stacks.create(state, "rome", _at(2), ["hoplites", "leves"])
	expect_eq(Stacks.move(state, army, _at(8))["error"], "march to the shore and embark onto the water next to the army", "the sea is not next to it")
	Stacks.move(state, army, _at(3))
	expect_true(not Stacks.is_at_sea(state, state.stacks[army]), "on the shore")
	var result: Dictionary = Stacks.move(state, army, _at(4))
	expect_true(result["ok"], "it goes aboard")
	expect_true(Stacks.is_at_sea(state, state.stacks[army]), "at sea")
	expect_eq(Stacks.moves_left(state.stacks[army]["units"]), 0, "embarking takes the rest of the turn")
	expect_eq(Stacks.move(state, army, _at(5))["error"], "not enough movement", "no sailing the same turn")


func test_no_fleet_sails_in_winter() -> void:
	var state := _state()
	var army: int = Stacks.create(state, "rome", _at(3), ["hoplites"])
	state.season_index = 3
	expect_eq(Stacks.move(state, army, _at(4))["error"], "no fleet puts to sea in winter", "winter")
	state.season_index = 0
	expect_true(Stacks.move(state, army, _at(4))["ok"], "spring")


func test_a_fleet_sails_eight_hexes_a_turn_and_lands() -> void:
	var state := _state()
	var army: int = Stacks.create(state, "rome", _at(3), ["hoplites", "equites"])
	Stacks.move(state, army, _at(4))
	state.end_turn()
	expect_eq(Stacks.moves_left(state.stacks[army]["units"]), 8, "eight moves at sea for every unit")
	expect_eq(Stacks.move(state, army, _at(15))["error"], "sail next to the shore first", "the far shore is not next to it")
	var sailed: Dictionary = Stacks.move(state, army, _at(13))
	expect_true(sailed["ok"], "it sails")
	expect_eq(Hex.distance(_at(4), state.stacks[army]["hex"]), 8, "eight hexes in a turn")
	expect_true(not sailed["arrived"], "not there yet")
	state.end_turn()
	Stacks.move(state, army, _at(13))
	expect_eq(state.stacks[army]["hex"], _at(13), "next turn it reaches the far coast")
	var landed: Dictionary = Stacks.move(state, army, _at(14))
	expect_true(landed["ok"], "it lands")
	expect_true(not Stacks.is_at_sea(state, state.stacks[army]), "ashore")
	expect_eq(Stacks.moves_left(state.stacks[army]["units"]), 0, "landing ends the movement")
	state.season_index = 0
	Stacks.refresh_moves(state)
	expect_eq(Stacks.moves_left(state.stacks[army]["units"]), 4, "on land it marches as before")


func test_fleets_do_not_fight_or_besiege() -> void:
	var state := _state()
	var town := _at(14)
	state.map.add_region("isle", {"name": "Isle", "owner": "taras", "settlement_name": "Isle", "settlement": town})
	state.map.set_region(town, "isle")
	Cities.found(state, "taras", "Isle", town, 1)
	Stacks.create(state, "taras", town, ["leves"])
	Diplomacy.declare_war(state, "rome", "taras")
	var army: int = Stacks.create(state, "rome", _at(3), ["hoplites", "hoplites", "hoplites"])
	Stacks.move(state, army, _at(4))
	state.stacks[army]["hex"] = _at(13)
	state.stack_index_ok = false
	expect_eq(Combat.attack(state, army, town)["error"], "armies aboard ship cannot fight", "no attack from the sea")
	expect_eq(Stacks.move(state, army, town)["error"], "enemy stack in the way", "no landing on a held town")
	expect_eq(Combat.besieger_of(state, "isle"), "", "a fleet offshore is no siege")
	state.end_turn()
	expect_true(Stacks.move(state, army, _at(14, 2))["ok"], "it lands beside the town")
	expect_eq(Combat.besieger_of(state, "isle"), "rome", "ashore it lays siege")


func test_an_army_at_sea_eats_its_supplies() -> void:
	var state := _state()
	var army: int = Stacks.create(state, "rome", _at(3), ["hoplites"])
	Stacks.move(state, army, _at(4))
	state.stacks[army]["hex"] = _at(8)
	state.stack_index_ok = false
	expect_eq(Supply.forage_capacity(state, _at(8)), 0, "nothing to forage at sea")
	var before: int = Supply.supplies_of(state.stacks[army])
	state.end_turn()
	expect_eq(Supply.supplies_of(state.stacks[army]), before - 1, "a turn of supplies eaten")
	state.stacks[army]["units"][0]["health"] = 60
	state.end_turn()
	expect_eq(state.stacks[army]["units"][0]["health"], 60, "and nobody heals aboard")


func test_sea_routes_go_around_land() -> void:
	var state := _state()
	for row in 7:
		if row != 6:
			state.map.set_terrain(_at(8, row), "plains")
	var route := Pathfinder.find_sea_path(state.map, _at(5, 0), _at(11, 0))
	expect_true(not route.is_empty(), "a way around the headland")
	for hex in route:
		expect_true(not state.map.is_land(hex), "all of it over water")
	expect_true(route.size() > 7, "longer than the straight line")
	state.map.set_terrain(_at(8, 6), "plains")
	expect_true(Pathfinder.find_sea_path(state.map, _at(5, 0), _at(11, 0)).is_empty(), "none when the land closes the sea")
