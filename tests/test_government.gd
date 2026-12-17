extends "res://tests/test_case.gd"

const Hex := preload("res://src/sim/hex.gd")
const GameState := preload("res://src/sim/game_state.gd")
const MapLoader := preload("res://src/sim/map_loader.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Cities := preload("res://src/sim/cities.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Senate := preload("res://src/sim/senate.gd")
const Reforms := preload("res://src/sim/reforms.gd")
const Government := preload("res://src/sim/government.gd")

const TOWNS := [[3, 3], [11, 3], [19, 3], [27, 3], [35, 3], [3, 11], [11, 11], [19, 11], [27, 11]]


# Rome with nine cities in a row, each in a region of its own, the Marian
# reform passed and one senator fit to rule.
func _state(cities: int = 9) -> GameState:
	var state := GameState.new()
	state.player = "rome"
	var rows: Array = []
	for row in 15:
		rows.append("p".repeat(40))
	state.map = MapLoader.from_authored({"terrain_rows": rows})
	for index in cities:
		var hex := Hex.offset_to_axial(TOWNS[index][0], TOWNS[index][1])
		state.map.add_region("r%d" % index, {"name": "Region %d" % index, "owner": "rome", "settlement_name": "Town %d" % index, "settlement": hex})
		state.map.set_region(hex, "r%d" % index)
		Cities.found(state, "rome", "Town %d" % index, hex, 2)
	Senate.found(state, "rome")
	state.realm["rome"]["reforms"] = ["manipular", "polybian", "marian"]
	for character in state.realm["rome"]["characters"]:
		character["skill"] = 2
		character["ambition"] = 2
	state.realm["rome"]["characters"][0]["skill"] = 5
	state.realm["rome"]["characters"][0]["ambition"] = 5
	return state


func test_the_change_has_conditions() -> void:
	var state := _state(7)
	expect_eq(Government.empire_error(state, "rome"), "Rome must hold 8 cities", "seven cities are too few")
	state = _state()
	expect_eq(Government.empire_error(state, "rome"), "", "nine cities, the reform and a strong man")
	state.realm["rome"]["reforms"] = ["manipular"]
	expect_eq(Government.empire_error(state, "rome"), "the legions still answer to the Senate: it takes the marian reform", "no Marian reform")
	state.realm["rome"]["reforms"] = ["manipular", "polybian", "marian"]
	state.realm["rome"]["characters"][0]["ambition"] = 3
	expect_eq(Government.empire_error(state, "rome"), "no general or senator has the stature", "nobody dares")
	state.world["great_people"] = {"caesar": {"owner": "rome", "alive": true}}
	expect_eq(Government.strongman(state, "rome")["name"], "Gaius Julius Caesar", "a great general has the stature")
	expect_eq(Government.empire_error(state, "samnites"), "no Republic to overthrow", "others have no Senate")


func test_opposition_follows_the_senate_the_rivals_and_the_people() -> void:
	var state := _state()
	state.realm["rome"]["senate"]["support"] = 60
	state.realm["rome"]["senate"]["populares"] = 40
	expect_eq(Government.opposition(state, "rome"), 10, "half of 60, less half of 40")
	state.realm["rome"]["characters"][3]["ambition"] = 5
	expect_eq(Government.opposition(state, "rome"), 20, "an ambitious rival adds 10")
	state.realm["rome"]["senate"]["populares"] = 80
	expect_eq(Government.opposition(state, "rome"), 0, "the people's party outweighs them")
	state.realm["rome"]["senate"]["populares"] = 0
	state.realm["rome"]["senate"]["support"] = 100
	expect_eq(Government.opposition(state, "rome"), 60, "a strong Senate with no popular party")
	state.realm["rome"]["dictator_until"] = state.turn + 2
	expect_eq(Government.opposition(state, "rome"), 45, "a dictator has cowed them")


func test_low_opposition_gives_a_peaceful_change() -> void:
	var state := _state()
	state.realm["rome"]["senate"]["support"] = 40
	state.realm["rome"]["senate"]["populares"] = 60
	var leader: String = state.realm["rome"]["characters"][0]["name"]
	var order: int = Cities.yields(state, state.cities[1])["public_order"]
	var result: Dictionary = Government.proclaim_empire(state, "rome")
	expect_true(result["ok"] and not result["civil_war"], "no civil war")
	expect_true(Government.is_empire(state, "rome"), "Rome is an Empire")
	expect_eq(state.realm["rome"]["emperor"]["name"], leader, "the strong man is emperor")
	expect_true(not Senate.has_senate(state, "rome"), "the Senate no longer counts")
	expect_eq(Senate.war_error(state, "rome"), "", "war needs no vote")
	expect_true(Reforms.has(state, "rome", "imperial"), "the Imperial reform follows")
	expect_eq(Cities.yields(state, state.cities[1])["public_order"], order + 1, "imperial peace: +1 public order")
	for id in state.cities:
		expect_eq(state.cities[id]["owner"], "rome", "every city stays")
	expect_eq(Government.proclaim_empire(state, "rome")["error"], "already an Empire", "only once")
	var copy: GameState = GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	expect_eq(copy.to_dict(), state.to_dict(), "an Empire survives saving")


func test_high_opposition_splits_the_state() -> void:
	var state := _state()
	state.set_seed(7)
	state.realm["rome"]["senate"]["support"] = 100
	state.realm["rome"]["senate"]["populares"] = 0
	for index in 6:
		Stacks.create(state, "rome", Hex.offset_to_axial(5 + index * 5, 7), ["hoplites", "hoplites"])
	var result: Dictionary = Government.proclaim_empire(state, "rome")
	expect_true(result["ok"] and result["civil_war"], "civil war")
	expect_true(Government.is_empire(state, "rome"), "Rome is an Empire all the same")
	expect_true(result["cities_lost"] >= 1 and result["cities_lost"] <= 8, "some cities go over")
	expect_true(result["armies_lost"] >= 1, "some armies go over")
	expect_eq(state.cities[1]["owner"], "rome", "the capital never does")
	var rebel_cities := 0
	for id in state.cities:
		if state.cities[id]["owner"] == "optimates":
			rebel_cities += 1
			expect_eq(state.map.owner_at(state.cities[id]["hex"]), "optimates", "the region goes with the city")
			var garrison: int = Stacks.at(state, state.cities[id]["hex"])
			expect_true(garrison != -1 and state.stacks[garrison]["owner"] == "optimates", "and it is garrisoned")
	expect_eq(rebel_cities, result["cities_lost"], "as many as reported")
	expect_true(Diplomacy.at_war(state, "rome", "optimates"), "the two sides are at war")


func test_a_great_generals_army_stays_loyal() -> void:
	var state := _state()
	state.world["great_people"] = {"caesar": {"owner": "rome", "alive": true}}
	state.realm["rome"]["senate"]["support"] = 100
	state.realm["rome"]["senate"]["populares"] = 0
	var legion: int = Stacks.create(state, "rome", Hex.offset_to_axial(7, 7), ["hoplites"], "Gaius Julius Caesar")
	for attempt in 5:
		var copy: GameState = GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
		copy.set_seed(attempt)
		Government.proclaim_empire(copy, "rome")
		expect_eq(copy.stacks[legion]["owner"], "rome", "his army stays with him")


func test_emperors_die_and_the_legions_want_their_donative() -> void:
	var state := _state()
	state.realm["rome"]["senate"]["populares"] = 100
	Government.proclaim_empire(state, "rome")
	var first: String = state.realm["rome"]["emperor"]["name"]
	state.realm["rome"]["emperor"]["age"] = 30
	state.season_index = 3
	Government.end_turn(state)
	expect_true(int(state.realm["rome"]["emperor"]["age"]) == 31 or state.realm["rome"]["emperor"]["name"] != first, "a year older, or dead")
	state.stockpiles["rome"]["wealth"] = 100
	Government._succession(state, "rome")
	expect_true(state.realm["rome"]["emperor"]["name"] != first, "a new emperor")
	expect_eq(state.stockpiles["rome"]["wealth"], 70, "the donative is paid")
	state.stockpiles["rome"]["wealth"] = 10
	Government._succession(state, "rome")
	expect_eq(state.stockpiles["rome"]["wealth"], 10, "an empty treasury pays nothing")
	var restless := false
	for mood in state.realm["rome"]["moods"]:
		restless = restless or mood["label"] == "No donative for the legions"
	expect_true(restless, "and the legions are restless")
	state.season_index = 1
	var age: int = state.realm["rome"]["emperor"]["age"]
	Government.end_turn(state)
	expect_eq(state.realm["rome"]["emperor"]["age"], age, "nobody ages in summer")
