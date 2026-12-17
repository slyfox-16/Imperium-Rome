extends "res://tests/test_case.gd"

const Hex := preload("res://src/sim/hex.gd")
const Content := preload("res://src/sim/content.gd")
const GameState := preload("res://src/sim/game_state.gd")
const MapLoader := preload("res://src/sim/map_loader.gd")
const SaveFile := preload("res://src/sim/save_file.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Cities := preload("res://src/sim/cities.gd")
const Supply := preload("res://src/sim/supply.gd")

const SIX := ["hoplites", "hoplites", "hoplites", "hoplites", "leves", "leves"]


# One row: Rome's land at columns 0 and 1, then plains, a mountain at
# column 8 and desert at column 10.
func _state() -> GameState:
	var state := GameState.new()
	state.player = "rome"
	state.map = MapLoader.from_authored({
		"terrain_rows": ["ppppppppmpdp"],
		"region_rows": ["AA.........."],
		"regions": {"A": {"id": "home", "owner": "rome", "settlement_name": "Roma", "settlement": [0, 0]}},
	})
	return state


func _hex(col: int) -> Vector2i:
	return Hex.offset_to_axial(col, 0)


func test_armies_near_home_are_fed_from_home() -> void:
	var state := _state()
	var army := Stacks.create(state, "rome", _hex(3), SIX, "Brutus")
	expect_eq(Supply.supplies_of(state.stacks[army]), 4, "units start with supplies for four turns")
	expect_eq(Supply.source(state, state.stacks[army]), "home", "two hexes from Roman land")
	state.stacks[army]["units"][0]["supplies"] = 1
	state.end_turn()
	expect_eq(Supply.supplies_of(state.stacks[army]), 4, "refilled")


func test_small_armies_live_off_the_land() -> void:
	var state := _state()
	var army := Stacks.create(state, "rome", _hex(6), ["hoplites", "hoplites", "leves", "equites"], "Brutus")
	expect_eq(Supply.forage_capacity(state, _hex(6)), 4, "plains feed four units")
	expect_eq(Supply.forage_capacity(state, _hex(8)), 0, "mountains feed none")
	expect_eq(Supply.source(state, state.stacks[army]), "forage", "four units forage on plains")
	state.end_turn()
	state.end_turn()
	expect_eq(Supply.supplies_of(state.stacks[army]), 4, "supplies untouched through summer and autumn")
	state.end_turn()
	expect_eq(state.season(), "winter", "winter comes")
	expect_eq(Supply.forage_capacity(state, _hex(6)), 2, "winter halves foraging")
	state.end_turn()
	expect_eq(Supply.supplies_of(state.stacks[army]), 3, "so the army eats its supplies in winter")


func test_large_armies_eat_their_supplies_and_then_starve() -> void:
	var state := _state()
	var army := Stacks.create(state, "rome", _hex(6), SIX, "Brutus")
	expect_eq(Supply.source(state, state.stacks[army]), "supplies", "six units are too many for plains")
	for i in 4:
		state.end_turn()
	expect_eq(Supply.supplies_of(state.stacks[army]), 0, "four turns of supplies")
	expect_eq(state.stacks[army]["units"][0]["health"], 100, "no harm yet")
	expect_eq(state.log[-1]["text"], "One of your armies has run out of supplies.", "the player is told")
	state.end_turn()
	expect_eq(state.stacks[army]["units"][0]["health"], 90, "a starving unit loses 10 health and does not recover")
	var copy = GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	expect_eq(copy.to_dict(), state.to_dict(), "supplies survive saving")
	for i in 9:
		state.end_turn()
	expect_true(not state.stacks.has(army), "the army starves to death")
	expect_eq(state.log[-1]["text"], "An army of Rome starved.", "logged")


func test_a_starving_army_recovers_at_home() -> void:
	var state := _state()
	var army := Stacks.create(state, "rome", _hex(6), SIX, "Brutus")
	for i in 6:
		state.end_turn()
	expect_eq(state.stacks[army]["units"][0]["health"], 80, "two turns of hunger")
	state.stacks[army]["hex"] = _hex(1)
	state.stack_index_ok = false
	state.end_turn()
	expect_eq(Supply.supplies_of(state.stacks[army]), 4, "fed again")
	expect_eq(state.stacks[army]["units"][0]["health"], 95, "and healing")


func test_winter_slows_marches() -> void:
	var state := _state()
	var army := Stacks.create(state, "rome", _hex(0), ["hoplites", "equites"], "Brutus")
	for i in 3:
		state.end_turn()
	expect_eq(state.season(), "winter", "winter")
	expect_eq(state.stacks[army]["units"][0]["moves_left"], 3, "infantry has 3 of its 4 moves")
	expect_eq(state.stacks[army]["units"][1]["moves_left"], 5, "cavalry 5 of 6")
	state.end_turn()
	expect_eq(state.stacks[army]["units"][0]["moves_left"], 4, "full again in spring")


func test_food_follows_the_seasons() -> void:
	var state := _state()
	var id := Cities.found(state, "rome", "Roma", _hex(0), 2)
	var city: Dictionary = state.cities[id]
	var by_season := {}
	for i in 4:
		by_season[state.season()] = Cities.yields(state, city)["food"]
		state.season_index = (state.season_index + 1) % 4
	expect_true(by_season["autumn"] > by_season["summer"], "the harvest is the best season")
	expect_true(by_season["summer"] >= by_season["spring"], "summer is no worse than spring")
	expect_true(by_season["winter"] < by_season["spring"], "winter is lean")


func test_saves_from_before_supplies_get_full_supplies() -> void:
	var state := _state()
	Stacks.create(state, "rome", _hex(6), ["hoplites"], "Brutus")
	var old: Dictionary = state.to_dict()
	old["save_version"] = 5
	old["stacks"][0]["units"][0].erase("supplies")
	var migrated: Dictionary = SaveFile.migrate(old)
	expect_eq(int(migrated["save_version"]), GameState.SAVE_VERSION, "brought up to date")
	expect_eq(int(migrated["stacks"][0]["units"][0]["supplies"]), 4, "full supplies")


func test_a_baggage_train_feeds_the_army_for_longer() -> void:
	var state := _state()
	var army := Stacks.create(state, "rome", _hex(6), ["hoplites", "hoplites", "hoplites", "hoplites", "leves", "impedimenta"], "Brutus")
	var stack: Dictionary = state.stacks[army]
	expect_eq(Supply.supplies_of(stack), 12, "8 turns in the train and 4 of their own")
	for i in 8:
		state.end_turn()
	expect_eq(stack["units"][0]["supplies"], 4, "the train is eaten first")
	expect_eq(stack["units"][5]["supplies"], 0, "and is now empty")
	for i in 4:
		state.end_turn()
	expect_eq(Supply.supplies_of(stack), 0, "twelve turns in all")
	expect_eq(stack["units"][0]["health"], 100, "no one has starved yet")
	state.end_turn()
	expect_eq(stack["units"][0]["health"], 90, "then hunger sets in")
	stack["hex"] = _hex(1)
	state.stack_index_ok = false
	state.end_turn()
	expect_eq(Supply.supplies_of(stack), 12, "at home the train is loaded again")
