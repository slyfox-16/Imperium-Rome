extends "res://tests/test_case.gd"

const Hex := preload("res://src/sim/hex.gd")
const GameState := preload("res://src/sim/game_state.gd")
const MapLoader := preload("res://src/sim/map_loader.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Cities := preload("res://src/sim/cities.gd")
const Combat := preload("res://src/sim/combat.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Reforms := preload("res://src/sim/reforms.gd")


func _state() -> GameState:
	var state := GameState.new()
	state.player = "rome"
	var rows: Array = []
	for row in 7:
		rows.append("p".repeat(24))
	state.map = MapLoader.from_authored({"terrain_rows": rows})
	Cities.found(state, "rome", "Roma", _hex(5), 3)
	Cities.found(state, "clusium", "Veii", _hex(14), 3)
	return state


func _hex(col: int) -> Vector2i:
	return Hex.offset_to_axial(col, 3)


func test_defeats_bring_the_manipular_reform() -> void:
	var state := _state()
	expect_eq(Cities.queue_error(state, state.cities[1], {"kind": "unit", "id": "hastati"}), "needs the manipular reform", "no hastati yet")
	expect_eq(Cities.queue_error(state, state.cities[1], {"kind": "unit", "id": "hoplites"}), "", "the phalanx still serves")
	Reforms.record(state, "rome", "battles_lost", 2)
	expect_true(not Reforms.has(state, "rome", "manipular"), "two defeats are not enough")
	Diplomacy.declare_war(state, "rome", "clusium")
	var rome := Stacks.create(state, "rome", _hex(9), ["leves"])
	var enemy := Stacks.create(state, "clusium", _hex(10), ["hoplites", "hoplites", "hoplites"], "King")
	Combat.resolve(state, rome, enemy)
	expect_eq(Reforms.pressure(state, "rome", "battles_lost"), 3, "the lost battle counts")
	expect_true(Reforms.has(state, "rome", "manipular"), "the third defeat brings the reform")
	expect_true(state.log[-1]["text"].begins_with("Manipular reform."), "announced")
	expect_eq(Cities.queue_error(state, state.cities[1], {"kind": "unit", "id": "hastati"}), "", "hastati can be raised")
	expect_eq(Cities.queue_error(state, state.cities[1], {"kind": "unit", "id": "hoplites"}), "replaced by the manipular reform", "hoplites no longer")
	Reforms.record(state, "clusium", "battles_lost", 10)
	expect_true(not Reforms.has(state, "clusium", "manipular"), "only Rome reforms")


func test_reforms_come_in_order() -> void:
	var state := _state()
	Reforms.record(state, "rome", "plebeians_exhausted_turns", 8)
	expect_true(not Reforms.has(state, "rome", "marian"), "no Marian reform before the Polybian")
	Reforms.record(state, "rome", "war_turns", 80)
	expect_true(not Reforms.has(state, "rome", "polybian"), "nor the Polybian before the manipular")
	Reforms.record(state, "rome", "battles_lost", 3)
	Reforms.record(state, "rome", "war_turns", 1)
	expect_true(Reforms.has(state, "rome", "polybian"), "now the Polybian passes")
	Reforms.record(state, "rome", "plebeians_exhausted_turns", 1)
	expect_true(Reforms.has(state, "rome", "marian"), "and then the Marian")
	expect_eq(Cities.queue_error(state, state.cities[1], {"kind": "unit", "id": "legionaries"}), "", "legionaries from the proletarii")
	expect_eq(Cities.queue_error(state, state.cities[1], {"kind": "unit", "id": "hastati"}), "replaced by the marian reform", "the maniples are gone")
	var copy = GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	expect_eq(copy.to_dict(), state.to_dict(), "reforms survive saving")


func test_pressure_builds_from_war_and_exhausted_plebeians() -> void:
	var state := _state()
	state.end_turn()
	expect_eq(Reforms.pressure(state, "rome", "war_turns"), 0, "peace")
	Diplomacy.declare_war(state, "rome", "clusium")
	state.cities[1]["manpower"]["plebeians"] = 0
	state.end_turn()
	expect_eq(Reforms.pressure(state, "rome", "war_turns"), 1, "a turn at war")
	expect_eq(Reforms.pressure(state, "rome", "plebeians_exhausted_turns"), 1, "a turn with the plebeians exhausted")


func test_polybian_legions_fight_better() -> void:
	var state := _state()
	Diplomacy.declare_war(state, "rome", "clusium")
	var rome := Stacks.create(state, "rome", _hex(9), ["hoplites", "leves"], "Brutus")
	var enemy := Stacks.create(state, "clusium", _hex(10), ["hoplites"], "King")
	state.realm_of("rome")["reforms"] = ["manipular", "polybian"]
	var list := Combat.modifiers(state, state.stacks[rome], state.stacks[enemy])
	expect_eq(list[0], {"side": "attacker", "label": "Reformed legions", "percent": 5}, "10% for heavy infantry, half the stack")


func test_auxiliaries_are_raised_from_foreigners() -> void:
	var state := _state()
	var rome: Dictionary = state.cities[1]
	expect_eq(Cities.queue_error(state, rome, {"kind": "unit", "id": "auxilia"}), "not enough foreigners", "Rome itself has no foreigners")
	rome["foreign_percent"] = 50
	rome["manpower"]["foreigners"] = 1500
	expect_eq(Cities.queue_error(state, rome, {"kind": "unit", "id": "auxilia"}), "", "a city with foreigners gives auxiliaries")
