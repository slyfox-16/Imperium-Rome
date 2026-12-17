extends "res://tests/test_case.gd"

const Hex := preload("res://src/sim/hex.gd")
const Content := preload("res://src/sim/content.gd")
const GameState := preload("res://src/sim/game_state.gd")
const MapLoader := preload("res://src/sim/map_loader.gd")
const SaveFile := preload("res://src/sim/save_file.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Cities := preload("res://src/sim/cities.gd")
const Combat := preload("res://src/sim/combat.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Population := preload("res://src/sim/population.gd")


# Open plains with Rome, three citizens, in the west and Veii, two citizens,
# eight hexes to the east.
func _state() -> GameState:
	var state := GameState.new()
	state.player = "rome"
	var rows: Array = []
	for row in 7:
		rows.append("p".repeat(16))
	state.map = MapLoader.from_authored({"terrain_rows": rows})
	Cities.found(state, "rome", "Roma", _hex(3, 3), 3)
	Cities.found(state, "clusium", "Veii", _hex(11, 3), 2)
	return state


func _hex(col: int, row: int) -> Vector2i:
	return Hex.offset_to_axial(col, row)


func test_a_city_has_four_classes_sized_by_its_citizens() -> void:
	var state := _state()
	var rome: Dictionary = state.cities[1]
	expect_eq(Population.capacity(rome), {"foreigners": 0, "patricians": 150, "plebeians": 450, "proletarii": 2400}, "3,000 people: 5%, 15% and 80%")
	expect_eq(rome["manpower"], Population.capacity(rome), "a new city has all its men")
	rome["foreign_percent"] = 50
	expect_eq(Population.capacity(rome)["foreigners"], 1500, "half foreign")
	expect_eq(Population.capacity(rome)["plebeians"], 225, "half as many plebeians")


func test_units_are_raised_from_their_class() -> void:
	var state := _state()
	var rome: Dictionary = state.cities[1]
	for i in 3:
		expect_true(Cities.enqueue(state, 1, {"kind": "unit", "id": "hoplites"})["ok"], "450 plebeians give three units of 150")
	expect_eq(Cities.enqueue(state, 1, {"kind": "unit", "id": "hoplites"})["error"], "not enough plebeians", "but not a fourth")
	expect_true(Cities.enqueue(state, 1, {"kind": "unit", "id": "leves"})["ok"], "the proletarii are another pool")
	rome["production_stored"] = 30
	state.end_turn()
	var stack: Dictionary = state.stacks[Stacks.at(state, rome["hex"])]
	expect_eq(stack["units"][0]["home"], 1, "the unit remembers the city that raised it")
	expect_true(rome["manpower"]["plebeians"] < 450 - 150 + 30, "150 plebeians left with it")
	rome["manpower"]["plebeians"] = 0
	rome["production_stored"] = 60
	state.end_turn()
	expect_eq(stack["units"].size(), 1, "a unit waits in the queue while its class has no men")


func test_manpower_recovers_over_time() -> void:
	var state := _state()
	var rome: Dictionary = state.cities[1]
	rome["manpower"]["plebeians"] = 400
	state.end_turn()
	expect_eq(rome["manpower"]["plebeians"], 422, "5% of 450 a turn")
	for i in 5:
		state.end_turn()
	expect_eq(rome["manpower"]["plebeians"], Population.capacity(rome)["plebeians"], "up to the capacity and no further")


func test_losses_are_replaced_from_the_same_class() -> void:
	var state := _state()
	var rome: Dictionary = state.cities[1]
	var army := Stacks.create(state, "rome", rome["hex"], ["hoplites", "equites"], "Brutus")
	var units: Array = state.stacks[army]["units"]
	units[0]["health"] = 40
	units[1]["health"] = 40
	rome["manpower"]["plebeians"] = 0
	state.end_turn()
	expect_eq(units[1]["health"], 55, "the cavalry recovers 15 from the patricians")
	expect_true(rome["manpower"]["patricians"] < 150, "who pay for it")
	expect_true(units[0]["health"] > 40 and units[0]["health"] < 55, "the hoplites recover only what the plebeians can give")
	rome["manpower"]["plebeians"] = 0
	var before: int = units[0]["health"]
	Stacks.refresh_moves(state)
	expect_eq(units[0]["health"], before, "and nothing with no plebeians left")
	var raiders := Stacks.create(state, "ligures", _hex(0, 0), ["leves"])
	state.stacks[raiders]["units"][0]["health"] = 50
	Stacks.refresh_moves(state)
	expect_eq(state.stacks[raiders]["units"][0]["health"], 55, "a people with no city recovers freely")


func test_missing_men_cost_the_city_income() -> void:
	var state := _state()
	var rome: Dictionary = state.cities[1]
	var full := Cities.yields(state, rome)
	rome["manpower"]["plebeians"] = 0
	var short := Cities.yields(state, rome)
	expect_true(short["wealth"] < full["wealth"], "no plebeians, less wealth")
	expect_true(short["production"] < full["production"], "and less production")
	expect_eq(short["food"], full["food"], "food is the work of the proletarii")
	rome["manpower"]["proletarii"] = 0
	expect_true(Cities.yields(state, rome)["food"] < full["food"], "no proletarii, less food")
	expect_eq(Population.missing_percent(rome, "plebeians"), 100, "all missing")


func test_a_conquered_city_is_foreign_and_romanizes() -> void:
	var state := _state()
	var veii: Dictionary = state.cities[2]
	Diplomacy.declare_war(state, "rome", "clusium")
	Stacks.create(state, "rome", veii["hex"], ["hoplites", "hoplites"], "Brutus")
	var order_before: int = Cities.yields(state, veii)["public_order"]
	state.end_turn()
	expect_eq(veii["owner"], "rome", "taken")
	expect_eq(veii["foreign_percent"], 100, "everyone is a foreigner")
	expect_eq(veii["manpower"]["plebeians"] < 20, true, "almost no plebeians to recruit")
	expect_true(Cities.yields(state, veii)["public_order"] < order_before, "foreigners are restless")
	expect_eq(Cities.enqueue(state, 2, {"kind": "unit", "id": "hoplites"})["error"], "not enough plebeians", "no legions from a fresh conquest")
	for i in 50:
		state.end_turn()
	expect_eq(veii["foreign_percent"], 0, "Roman in fifty turns")
	var copy = GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	expect_eq(copy.to_dict(), state.to_dict(), "classes survive saving")


func test_saves_from_before_classes_get_full_manpower() -> void:
	var state := _state()
	var old: Dictionary = JSON.parse_string(JSON.stringify(state.to_dict()))
	old["save_version"] = 6
	for city in old["cities"]:
		city.erase("manpower")
		city.erase("foreign_percent")
	var loaded = GameState.from_dict(SaveFile.migrate(old))
	expect_eq(loaded.cities[1]["manpower"]["plebeians"], 450, "full pools")
	expect_eq(loaded.cities[1]["foreign_percent"], 0, "no foreigners")
