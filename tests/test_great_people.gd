extends "res://tests/test_case.gd"

const Hex := preload("res://src/sim/hex.gd")
const GameState := preload("res://src/sim/game_state.gd")
const MapLoader := preload("res://src/sim/map_loader.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Cities := preload("res://src/sim/cities.gd")
const Combat := preload("res://src/sim/combat.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const GreatPeople := preload("res://src/sim/great_people.gd")


func _state() -> GameState:
	var state := GameState.new()
	state.set_seed(7)
	state.player = "rome"
	state.world["great_people"] = {}
	var rows: Array = []
	for row in 7:
		rows.append("p".repeat(12))
	state.map = MapLoader.from_authored({"terrain_rows": rows})
	Cities.found(state, "rome", "Roma", _hex(5), 3)
	return state


func _hex(col: int) -> Vector2i:
	return Hex.offset_to_axial(col, 3)


func test_the_first_set_has_every_kind() -> void:
	var kinds := {}
	for id in GreatPeople.people():
		var person: Dictionary = GreatPeople.people()[id]
		kinds[person["kind"]] = int(kinds.get(person["kind"], 0)) + 1
		expect_true(int(person["from_year"]) <= int(person["to_year"]), "%s has his years in order" % id)
		expect_true(person.has("yields") or person.has("strength_percent"), "%s does something" % id)
	expect_true(GreatPeople.people().size() >= 12, "at least twelve figures")
	for kind in ["general", "statesman", "engineer", "writer"]:
		expect_true(int(kinds.get(kind, 0)) >= 2, "several of kind %s" % kind)


func test_figures_appear_in_their_own_time_and_die_after_it() -> void:
	var state := _state()
	var order: int = Cities.yields(state, state.cities[1])["public_order"]
	for i in 24:
		state.end_turn()
	expect_eq(GreatPeople.living(state, "rome"), ["publicola"], "Publicola appears in the first years of the Republic, and no one from later ages")
	expect_true(Cities.yield_sources(state, state.cities[1]).any(func(source: Dictionary) -> bool: return source["label"] == "Publius Valerius Publicola"), "his gift shows among the city's yields")
	expect_true(order > -99, "order was read")
	state.year = -502
	state.end_turn()
	expect_true(GreatPeople.living(state, "rome").is_empty(), "he dies when his years are over")
	var died := false
	for entry in state.log:
		died = died or entry["text"] == "Publius Valerius Publicola has died."
	expect_true(died, "logged")
	var copy = GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	expect_eq(copy.to_dict(), state.to_dict(), "great people survive saving")


func test_a_great_general_leads_one_army() -> void:
	var state := _state()
	state.world["great_people"] = {"camillus": {"owner": "rome", "arrived": 1, "alive": true}, "virgil": {"owner": "rome", "arrived": 1, "alive": true}}
	Diplomacy.declare_war(state, "rome", "clusium")
	var first := Stacks.create(state, "rome", _hex(8), ["hoplites"], "Brutus")
	var second := Stacks.create(state, "rome", _hex(7), ["hoplites"])
	var enemy := Stacks.create(state, "clusium", _hex(9), ["hoplites"], "King")
	expect_eq(GreatPeople.assign(state, "virgil", first)["error"], "no such general", "a poet leads no army")
	expect_eq(GreatPeople.assign(state, "scipio", first)["error"], "no such general", "nor does a man not yet born")
	expect_true(GreatPeople.assign(state, "camillus", first)["ok"], "Camillus takes command")
	var list := Combat.modifiers(state, state.stacks[first], state.stacks[enemy])
	expect_eq(list[0], {"side": "attacker", "label": "Led by Marcus Furius Camillus", "percent": 20}, "his army fights 20% better")
	expect_true(GreatPeople.assign(state, "camillus", second)["ok"], "he moves to another army")
	expect_eq(state.stacks[first]["general"], "", "and leaves the first without a general")
	state.year = -300
	state.end_turn()
	expect_eq(state.stacks[second]["general"], "", "when he dies his army has no general")


func test_writers_bring_culture_when_they_arrive() -> void:
	var state := _state()
	state.year = -204
	state.season_index = 0
	var before: int = state.stockpiles["rome"]["culture"]
	for i in 40:
		if not GreatPeople.living(state, "rome").has("ennius"):
			before = state.stockpiles["rome"]["culture"]
			GreatPeople.end_turn(state)
	expect_true(GreatPeople.living(state, "rome").has("ennius"), "Ennius appears")
	expect_eq(state.stockpiles["rome"]["culture"], before + 20, "with 20 culture at once")
