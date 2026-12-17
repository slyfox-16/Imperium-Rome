extends "res://tests/test_case.gd"

const Hex := preload("res://src/sim/hex.gd")
const GameState := preload("res://src/sim/game_state.gd")
const MapLoader := preload("res://src/sim/map_loader.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Fog := preload("res://src/sim/fog.gd")
const Campaign := preload("res://src/sim/campaign.gd")


# A strip of plains ten hexes wide with hills and mountains at the east end.
func _state() -> GameState:
	var state := GameState.new()
	state.map = MapLoader.from_authored({
		"terrain_rows": [
			"pppppppphm",
			"pppppppppp",
		],
	})
	return state


func _hex(col: int, row: int = 0) -> Vector2i:
	return Hex.offset_to_axial(col, row)


func test_create_respects_the_cap_and_the_hex() -> void:
	var state := _state()
	var six := ["hoplites", "hoplites", "hoplites", "leves", "leves", "equites"]
	expect_true(Stacks.create(state, "rome", _hex(0), six, "Brutus") != -1, "six units fit")
	expect_eq(Stacks.create(state, "rome", _hex(1), six + ["leves"]), -1, "seven do not")
	expect_eq(Stacks.create(state, "rome", _hex(0), ["leves"]), -1, "hex already holds a stack")
	expect_eq(Stacks.create(state, "rome", _hex(2), ["elephants"]), -1, "unknown unit type")
	expect_eq(Stacks.create(state, "rome", _hex(2), []), -1, "no units")


func test_move_spends_movement_of_the_slowest_unit() -> void:
	var state := _state()
	var id := Stacks.create(state, "rome", _hex(0), ["hoplites", "equites"], "Brutus")
	var result := Stacks.move(state, id, _hex(3))
	expect_true(result["ok"], "move")
	expect_true(result["arrived"], "arrived")
	expect_eq(state.stacks[id]["hex"], _hex(3), "position")
	expect_eq(state.stacks[id]["units"][0]["moves_left"], 1, "hoplites spent 3 of 4")
	expect_eq(state.stacks[id]["units"][1]["moves_left"], 3, "equites spent 3 of 6")
	result = Stacks.move(state, id, _hex(6))
	expect_true(result["ok"], "partial move")
	expect_true(not result["arrived"], "stopped short")
	expect_eq(state.stacks[id]["hex"], _hex(4), "one more step")
	expect_true(not Stacks.move(state, id, _hex(6))["ok"], "no movement left")
	state.end_turn()
	expect_eq(state.stacks[id]["units"][0]["moves_left"], 4, "movement returns next turn")


func test_fresh_units_can_always_take_one_step() -> void:
	var state := _state()
	var id := Stacks.create(state, "rome", _hex(7), ["hoplites"])
	Stacks.move(state, id, _hex(8))
	expect_eq(state.stacks[id]["units"][0]["moves_left"], 2, "hills cost 2")
	expect_true(not Stacks.move(state, id, _hex(9))["ok"], "mountains cost 3, 2 left")
	state.end_turn()
	state.stacks[id]["units"][0]["moves_left"] = 4
	state.map.set_terrain(_hex(9), "mountains")
	expect_true(Stacks.move(state, id, _hex(9))["ok"], "full movement pays for mountains")


func test_split_and_merge() -> void:
	var state := _state()
	var id := Stacks.create(state, "rome", _hex(0), ["hoplites", "hoplites", "leves", "equites"], "Brutus")
	var result := Stacks.move(state, id, _hex(1), [2, 3], false)
	expect_true(result["ok"], "split")
	var detachment: int = result["stack_id"]
	expect_true(detachment != id, "a new stack")
	expect_eq(state.stacks[id]["units"].size(), 2, "two stay")
	expect_eq(state.stacks[detachment]["units"].size(), 2, "two go")
	expect_eq(state.stacks[detachment]["units"][0]["type"], "leves", "the chosen units went")
	expect_eq(state.stacks[id]["general"], "Brutus", "general stays")
	expect_eq(state.stacks[detachment]["general"], "", "detachment has no general")

	result = Stacks.move(state, id, _hex(1))
	expect_true(result["ok"], "merge")
	expect_eq(result["stack_id"], detachment, "merged into the stack that was there")
	expect_true(not state.stacks.has(id), "the moving stack is gone")
	expect_eq(state.stacks[detachment]["units"].size(), 4, "all four together")
	expect_eq(state.stacks[detachment]["general"], "Brutus", "general came along")
	expect_eq(state.stacks.size(), 1, "one stack left")


func test_split_can_take_the_general() -> void:
	var state := _state()
	var id := Stacks.create(state, "rome", _hex(0), ["hoplites", "leves"], "Brutus")
	var result := Stacks.move(state, id, _hex(1), [0])
	expect_eq(state.stacks[result["stack_id"]]["general"], "Brutus", "general went")
	expect_eq(state.stacks[id]["general"], "", "none left behind")
	expect_true(not Stacks.move(state, id, _hex(2), [5])["ok"], "bad unit index")
	expect_true(not Stacks.move(state, id, _hex(2), [0, 0])["ok"], "same unit twice")


func test_merge_is_refused_over_the_cap_or_with_two_generals() -> void:
	var state := _state()
	var big := Stacks.create(state, "rome", _hex(1), ["hoplites", "hoplites", "hoplites", "hoplites", "hoplites"])
	var pair := Stacks.create(state, "rome", _hex(0), ["leves", "leves"])
	var result := Stacks.move(state, pair, _hex(1))
	expect_true(not result["ok"], "five and two is over the cap")
	expect_eq(result["error"], "stack would be too large", "reason")
	expect_eq(state.stacks[pair]["units"][0]["moves_left"], 4, "nothing spent")
	expect_true(Stacks.move(state, pair, _hex(1), [0])["ok"], "five and one fits")
	expect_eq(state.stacks[big]["units"].size(), 6, "six now")

	var first := Stacks.create(state, "rome", _hex(4), ["leves"], "Brutus")
	var second := Stacks.create(state, "rome", _hex(5), ["leves"], "Collatinus")
	expect_true(not Stacks.move(state, second, _hex(4))["ok"], "two generals cannot share a stack")
	expect_eq(state.stacks[first]["general"], "Brutus", "unchanged")


func test_units_pass_through_friends_but_not_enemies() -> void:
	var state := GameState.new()
	state.map = MapLoader.from_authored({"terrain_rows": ["sssss", "ppppp", "sssss"]})
	var mover := Stacks.create(state, "rome", _hex(0, 1), ["equites"])
	var friend := Stacks.create(state, "rome", _hex(1, 1), ["hoplites", "hoplites", "hoplites", "hoplites", "hoplites", "hoplites"])
	expect_true(Stacks.move(state, mover, _hex(2, 1))["ok"], "passes through a full friendly stack")
	Stacks.create(state, "clusium", _hex(3, 1), ["hoplites"])
	expect_eq(Stacks.move(state, mover, _hex(3, 1))["error"], "enemy stack in the way", "cannot enter an enemy hex")
	expect_eq(Stacks.move(state, mover, _hex(4, 1))["error"], "no route", "cannot pass an enemy")
	expect_true(state.stacks.has(friend), "friend untouched")


func test_a_stack_without_a_general_fights_at_a_penalty() -> void:
	var state := _state()
	var led := Stacks.create(state, "rome", _hex(0), ["hoplites"], "Brutus")
	var leaderless := Stacks.create(state, "rome", _hex(1), ["hoplites"])
	expect_eq(Stacks.strength_modifier(state.stacks[led]), 0, "with a general")
	expect_eq(Stacks.strength_modifier(state.stacks[leaderless]), -25, "without one")


func test_fog_follows_stacks_and_settlements() -> void:
	var state := GameState.new()
	state.map = MapLoader.from_authored({
		"terrain_rows": ["pppppppppppp"],
		"region_rows": ["A..........."],
		"regions": {"A": {"id": "home", "owner": "rome", "settlement": [0, 0]}},
	})
	var id := Stacks.create(state, "rome", _hex(5), ["equites"])
	expect_eq(Fog.at(state, "rome", _hex(5)), Fog.UNEXPLORED, "nothing seen until the faction is tracked")
	Fog.track(state, "rome")
	expect_eq(Fog.at(state, "rome", _hex(0)), Fog.VISIBLE, "settlement")
	expect_eq(Fog.at(state, "rome", _hex(2)), Fog.VISIBLE, "edge of settlement sight")
	expect_eq(Fog.at(state, "rome", _hex(7)), Fog.VISIBLE, "edge of stack sight")
	expect_eq(Fog.at(state, "rome", _hex(8)), Fog.UNEXPLORED, "beyond sight")
	Stacks.move(state, id, _hex(9))
	expect_eq(Fog.at(state, "rome", _hex(11)), Fog.VISIBLE, "sight moved with the stack")
	expect_eq(Fog.at(state, "rome", _hex(4)), Fog.EXPLORED, "left behind but remembered")
	expect_eq(Fog.at(state, "rome", _hex(0)), Fog.VISIBLE, "settlement still watches")
	expect_eq(Fog.at(state, "clusium", _hex(0)), Fog.UNEXPLORED, "other factions are not tracked")
	expect_eq(Fog.at(state, "rome", _hex(40)), Fog.UNEXPLORED, "off the map")


func test_new_campaign_starts_at_rome() -> void:
	var state := Campaign.new_campaign(7)
	expect_eq(state.date_label(), "Spring, 509 BC", "date")
	var rome: Vector2i = state.map.regions["roma"]["settlement"]
	var id := Stacks.at(state, rome)
	expect_true(id != -1, "a stack stands at Rome")
	expect_eq(state.stacks[id]["owner"], "rome", "owner")
	expect_eq(state.stacks[id]["general"], "Lucius Junius Brutus", "general")
	expect_eq(Fog.at(state, "rome", rome), Fog.VISIBLE, "Rome is visible")
	expect_eq(Fog.at(state, "rome", state.map.regions["syracuse"]["settlement"]), Fog.UNEXPLORED, "Syracuse is not")


func test_units_recover_health_faster_at_home() -> void:
	var state := GameState.new()
	state.map = MapLoader.from_authored({
		"terrain_rows": ["pppp"],
		"region_rows": ["AA.."],
		"regions": {"A": {"id": "home", "owner": "rome", "settlement": [0, 0]}},
	})
	var home := Stacks.create(state, "rome", _hex(1), ["hoplites"])
	var abroad := Stacks.create(state, "rome", _hex(3), ["hoplites"])
	state.stacks[home]["units"][0]["health"] = 50
	state.stacks[abroad]["units"][0]["health"] = 50
	state.end_turn()
	expect_eq(state.stacks[home]["units"][0]["health"], 65, "15 a turn on its own land")
	expect_eq(state.stacks[abroad]["units"][0]["health"], 55, "5 a turn elsewhere")
	for i in 5:
		state.end_turn()
	expect_eq(state.stacks[home]["units"][0]["health"], 100, "never above full health")
