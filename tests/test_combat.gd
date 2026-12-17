extends "res://tests/test_case.gd"

const Hex := preload("res://src/sim/hex.gd")
const GameState := preload("res://src/sim/game_state.gd")
const MapLoader := preload("res://src/sim/map_loader.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Cities := preload("res://src/sim/cities.gd")
const Combat := preload("res://src/sim/combat.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")

const SIX_HOPLITES := ["hoplites", "hoplites", "hoplites", "hoplites", "hoplites", "hoplites"]


# Plains with a hill at column 4 and a town of Veii at column 6, a river
# between columns 1 and 2, and Rome at war with Veii.
func _state(random_seed: int = 1) -> GameState:
	var state := GameState.new()
	state.set_seed(random_seed)
	state.map = MapLoader.from_authored({
		"terrain_rows": ["pppphpppp", "ppppppppp"],
		"region_rows": ["A...BBBBB", "A..BBBBBB"],
		"regions": {
			"A": {"id": "home", "owner": "rome", "settlement_name": "Roma", "settlement": [0, 0]},
			"B": {"id": "etruria", "name": "Etruria", "owner": "clusium", "settlement_name": "Veii", "settlement": [6, 0]},
		},
		"rivers": [{"name": "Test", "edges": [[[1, 0], [2, 0]]]}],
	})
	Diplomacy.declare_war(state, "rome", "clusium")
	return state


func _hex(col: int, row: int = 0) -> Vector2i:
	return Hex.offset_to_axial(col, row)


func _logged(state: GameState, text: String) -> bool:
	for entry in state.log:
		if entry["text"] == text:
			return true
	return false


func _percent(list: Array, side: String) -> int:
	var total := 0
	for modifier in list:
		if modifier["side"] == side:
			total += modifier["percent"]
	return total


func test_attack_needs_a_war_and_a_target() -> void:
	var state := _state()
	var rome := Stacks.create(state, "rome", _hex(2), ["hoplites"], "Brutus")
	var latins := Stacks.create(state, "samnites", _hex(3), ["hoplites"], "Dictator")
	expect_eq(Combat.attack(state, rome, _hex(3))["error"], "not at war with Samnites", "peace")
	expect_eq(Combat.attack(state, rome, _hex(3, 1))["error"], "no one to attack", "empty hex")
	expect_true(state.stacks.has(latins), "untouched")
	expect_true(state.battles.is_empty(), "no battle fought")


func test_modifiers_cover_general_terrain_river_settlement_and_missiles() -> void:
	var state := _state()
	var rome := Stacks.create(state, "rome", _hex(3), ["hoplites", "funditores"])
	var hill := Stacks.create(state, "clusium", _hex(4), ["hoplites"], "King")
	var list := Combat.modifiers(state, state.stacks[rome], state.stacks[hill])
	expect_eq(_percent(list, "attacker"), -25 + 10, "no general, missiles against none")
	expect_eq(_percent(list, "defender"), 25, "hills")

	var west := Stacks.create(state, "rome", _hex(1), ["hoplites"], "Brutus")
	var east := Stacks.create(state, "clusium", _hex(2), ["hoplites"], "King")
	list = Combat.modifiers(state, state.stacks[west], state.stacks[east])
	expect_eq(_percent(list, "attacker"), 0, "nothing for the attacker")
	expect_eq(_percent(list, "defender"), 25, "river")

	var besieger := Stacks.create(state, "rome", _hex(5), ["hoplites"], "Brutus")
	var garrison := Stacks.create(state, "clusium", _hex(6), ["hoplites"], "King")
	list = Combat.modifiers(state, state.stacks[besieger], state.stacks[garrison])
	expect_eq(_percent(list, "defender"), 50, "defending its settlement")
	expect_eq(Combat.power(state.stacks[garrison], "defender", list), 45, "30 strength plus half")
	state.stacks[garrison]["units"][0]["health"] = 50
	expect_eq(Combat.power(state.stacks[garrison], "defender", list), 22, "half health halves it")


func test_a_much_stronger_attacker_wins_routs_and_advances() -> void:
	var state := _state()
	var rome := Stacks.create(state, "rome", _hex(2, 1), SIX_HOPLITES, "Brutus")
	var veii := Stacks.create(state, "clusium", _hex(3, 1), ["leves"], "King")
	var result := Combat.attack(state, rome, _hex(3, 1))
	expect_true(result["ok"] and result["fought"], "battle fought")
	var report: Dictionary = result["report"]
	expect_eq(report["winner"], "attacker", "winner")
	expect_true(report["outcome"] in ["rout", "destroyed"], "routed or destroyed")
	expect_true(report["attacker_power"] > report["defender_power"] * 2, "overwhelming power")
	expect_eq(report["attacker_units"].size(), 6, "a line per attacking unit")
	expect_true(report["attacker_units"][0]["after"] < 100, "the winner bleeds too")
	expect_true(report["attacker_units"][0]["after"] >= 90, "but lightly")
	expect_true(report["defender_units"][0]["after"] < 30, "the loser is shattered")
	expect_eq(state.stacks[rome]["hex"], _hex(3, 1), "attacker takes the field")
	expect_true(report["advanced"], "reported")
	expect_eq(Stacks.moves_left(state.stacks[rome]["units"]), 0, "attacking ends the stack's movement")
	if state.stacks.has(veii):
		expect_eq(Hex.distance(state.stacks[veii]["hex"], _hex(2, 1)), 2, "the beaten stack fell back away from the attacker")
	expect_eq(state.battles.size(), 1, "report kept")
	expect_true(_logged(state, "Rome defeated Clusium in Etruria."), "logged")


func test_a_weak_attacker_is_repulsed() -> void:
	var state := _state()
	var rome := Stacks.create(state, "rome", _hex(5), ["leves"])
	var veii := Stacks.create(state, "clusium", _hex(6), SIX_HOPLITES, "King")
	var report: Dictionary = Combat.attack(state, rome, _hex(6))["report"]
	expect_eq(report["winner"], "defender", "winner")
	expect_true(not report["advanced"], "no advance")
	expect_eq(state.stacks[veii]["hex"], _hex(6), "defender holds")
	if state.stacks.has(rome):
		expect_eq(state.stacks[rome]["hex"], _hex(5), "attacker stays where it stood")
	else:
		expect_eq(report["outcome"], "destroyed", "or is wiped out")


func test_stack_marches_up_and_attacks_in_one_order() -> void:
	var state := _state()
	var rome := Stacks.create(state, "rome", _hex(4, 1), SIX_HOPLITES, "Brutus")
	Stacks.create(state, "clusium", _hex(7, 1), ["leves"], "King")
	var result := Combat.attack(state, rome, _hex(7, 1))
	expect_true(result["fought"], "two steps then a fight")
	state.end_turn()
	var far := Stacks.create(state, "clusium", _hex(8), ["leves"])
	var legion := Stacks.create(state, "rome", _hex(0, 1), ["hoplites", "hoplites"], "Collatinus")
	result = Combat.attack(state, legion, _hex(8))
	expect_true(result["ok"], "order accepted")
	expect_true(not result["fought"], "too far to fight this turn")
	expect_true(state.stacks[legion]["hex"] != _hex(0, 1), "but it marched closer")
	expect_true(state.stacks.has(far), "target untouched")


func test_a_surrounded_loser_is_destroyed() -> void:
	var state := GameState.new()
	state.map = MapLoader.from_authored({"terrain_rows": ["sssss", "sppss", "sssss"]})
	Diplomacy.declare_war(state, "rome", "clusium")
	var rome := Stacks.create(state, "rome", _hex(1, 1), SIX_HOPLITES, "Brutus")
	var veii := Stacks.create(state, "clusium", _hex(2, 1), ["hoplites", "hoplites"], "King")
	var report: Dictionary = Combat.attack(state, rome, _hex(2, 1))["report"]
	expect_eq(report["winner"], "attacker", "winner")
	expect_eq(report["outcome"], "destroyed", "nowhere to retreat")
	expect_true(not state.stacks.has(veii), "stack removed")


func test_the_same_seed_gives_the_same_battle() -> void:
	var reports: Array = []
	for random_seed in [7, 7, 8]:
		var state := _state(random_seed)
		var rome := Stacks.create(state, "rome", _hex(2, 1), ["hoplites", "hoplites", "equites"], "Brutus")
		Stacks.create(state, "clusium", _hex(3, 1), ["hoplites", "hoplites", "leves"], "King")
		reports.append(Combat.attack(state, rome, _hex(3, 1))["report"])
	expect_eq(reports[1], reports[0], "same seed")
	expect_true(reports[2] != reports[0], "different seed")


func test_cavalry_adds_pursuit_losses() -> void:
	var with_cavalry := _state(3)
	var a := Stacks.create(with_cavalry, "rome", _hex(2, 1), ["hoplites", "hoplites", "hoplites", "equites", "equites"], "Brutus")
	Stacks.create(with_cavalry, "clusium", _hex(3, 1), ["hoplites", "hoplites"], "King")
	var without := _state(3)
	var b := Stacks.create(without, "rome", _hex(2, 1), ["hoplites", "hoplites", "hoplites", "hoplites", "hoplites"], "Brutus")
	Stacks.create(without, "clusium", _hex(3, 1), ["hoplites", "hoplites"], "King")
	# The infantry army is a little stronger, but only the other can pursue.
	var chased: Dictionary = Combat.attack(with_cavalry, a, _hex(3, 1))["report"]
	var spared: Dictionary = Combat.attack(without, b, _hex(3, 1))["report"]
	expect_eq(chased["winner"], "attacker", "cavalry army wins")
	expect_eq(spared["winner"], "attacker", "infantry army wins")
	expect_true(chased["defender_units"][0]["after"] < spared["defender_units"][0]["after"], "pursuit costs the loser more")


func test_standing_on_a_settlement_takes_the_region_and_city() -> void:
	var state := _state()
	var city := Cities.found(state, "clusium", "Veii", _hex(6), 2)
	Cities.enqueue(state, city, {"kind": "unit", "id": "equites"})
	var rome := Stacks.create(state, "rome", _hex(5), ["hoplites", "hoplites"], "Brutus")
	Stacks.move(state, rome, _hex(6))
	expect_eq(state.map.regions["etruria"]["owner"], "clusium", "not taken until the turn ends")
	state.end_turn()
	expect_eq(state.map.regions["etruria"]["owner"], "rome", "taken at the end of the turn")
	expect_eq(state.cities[city]["owner"], "rome", "the city changes hands")
	expect_true(state.cities[city]["queue"].is_empty(), "its queue is dropped")
	expect_true(not state.sieges.has("etruria"), "no siege left")
	expect_true(_logged(state, "Rome took Veii from Clusium."), "logged")


func test_a_siege_wears_the_garrison_down() -> void:
	var state := _state()
	var city := Cities.found(state, "clusium", "Veii", _hex(6), 2)
	Cities.enqueue(state, city, {"kind": "unit", "id": "leves"})
	var garrison := Stacks.create(state, "clusium", _hex(6), ["leves", "leves"], "King")
	var rome := Stacks.create(state, "rome", _hex(5), ["hoplites"], "Brutus")
	expect_eq(Combat.besieger_of(state, "etruria"), "", "one unit cannot besiege two")
	state.stacks[rome]["units"].append(Stacks.new_unit("hoplites"))
	expect_eq(Combat.besieger_of(state, "etruria"), "rome", "two can")
	for i in 3:
		state.end_turn()
	expect_eq(state.sieges["etruria"]["turns"], 3, "three turns of siege")
	expect_eq(state.stacks[garrison]["units"][0]["health"], 85, "the garrison loses 5 health a turn and does not heal")
	expect_eq(state.stacks[rome]["units"][0]["health"], 94, "the besiegers lose 2 a turn and do not heal either")
	expect_eq(state.cities[city]["production_stored"], 9, "a besieged city builds at half speed")
	for i in 2:
		state.stacks[rome]["units"].append(Stacks.new_unit("hoplites"))
	for i in 12:
		state.end_turn()
	expect_eq(state.stacks[garrison]["units"][0]["health"], 50, "hunger stops at half health: the town must be stormed")
	expect_eq(state.map.regions["etruria"]["owner"], "clusium", "a siege alone takes nothing")


func test_a_siege_ends_when_the_besieger_leaves_or_peace_is_made() -> void:
	var state := _state()
	var garrison := Stacks.create(state, "clusium", _hex(6), ["leves"], "King")
	var rome := Stacks.create(state, "rome", _hex(5), ["hoplites"], "Brutus")
	state.end_turn()
	expect_true(state.sieges.has("etruria"), "siege begun")
	Stacks.move(state, rome, _hex(3))
	state.end_turn()
	expect_true(not state.sieges.has("etruria"), "lifted when the stack leaves")
	state.end_turn()
	expect_eq(state.stacks[garrison]["units"][0]["health"], 100, "the garrison recovers")
	Stacks.move(state, rome, _hex(5))
	state.end_turn()
	Diplomacy.make_peace(state, "rome", "clusium")
	expect_true(not state.sieges.has("etruria"), "lifted by peace")
	for i in 4:
		state.end_turn()
	expect_eq(state.map.regions["etruria"]["owner"], "clusium", "a stack at peace takes nothing")