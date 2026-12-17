extends "res://tests/test_case.gd"

const Hex := preload("res://src/sim/hex.gd")
const Content := preload("res://src/sim/content.gd")
const GameState := preload("res://src/sim/game_state.gd")
const MapLoader := preload("res://src/sim/map_loader.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Cities := preload("res://src/sim/cities.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Population := preload("res://src/sim/population.gd")
const Incorporation := preload("res://src/sim/incorporation.gd")


# Rome with Veii eight hexes east in Italy and Syracuse eight hexes west,
# outside Italy. Rome holds an army on each and is at war with both.
func _state() -> GameState:
	var state := GameState.new()
	state.player = "rome"
	var rows: Array = []
	for row in 7:
		rows.append("p".repeat(32))
	state.map = MapLoader.from_authored({"terrain_rows": rows})
	Cities.found(state, "rome", "Roma", _hex(12), 3)
	Cities.found(state, "clusium", "Veii", _hex(20), 4)
	Cities.found(state, "syracuse", "Syracuse", _hex(4), 4)
	state.map.regions[state.map.region_at(_hex(4))]["italy"] = false
	Diplomacy.declare_war(state, "rome", "clusium")
	Diplomacy.declare_war(state, "rome", "syracuse")
	return state


func _hex(col: int) -> Vector2i:
	return Hex.offset_to_axial(col, 3)


func _take(state: GameState, col: int) -> Dictionary:
	Stacks.create(state, "rome", _hex(col), ["hoplites"], "Brutus")
	state.end_turn()
	return state.cities[Cities.at(state, _hex(col))]


func test_a_city_its_owner_founded_has_no_rung() -> void:
	var state := _state()
	var rome: Dictionary = state.cities[1]
	expect_eq(rome["status"], "", "Rome is simply Rome")
	expect_eq(Incorporation.tax_percent(rome), 100, "full taxes")
	expect_eq(Incorporation.promote(state, 1)["error"], "already part of Rome", "nothing to raise")


func test_conquests_in_italy_become_allies_and_abroad_provinces() -> void:
	var state := _state()
	var veii := _take(state, 20)
	expect_eq(veii["status"], "ally", "an Italian town becomes an ally")
	expect_eq(Cities.yields(state, veii)["wealth"], 0, "allies pay no taxes")
	veii["foreign_percent"] = 0
	expect_eq(Population.capacity(veii)["plebeians"], 300, "and give half their manpower: 15% of 4,000, halved")
	var syracuse := _take(state, 4)
	expect_eq(syracuse["status"], "province", "a town outside Italy becomes a province")
	expect_true(Cities.yields(state, syracuse)["wealth"] > 0, "provinces pay taxes")
	expect_eq(Population.capacity(syracuse)["plebeians"], 0, "but give no citizen troops")
	var with_garrison: int = Cities.yields(state, syracuse)["public_order"]
	state.stacks.erase(Stacks.at(state, _hex(4)))
	expect_eq(Cities.yields(state, syracuse)["public_order"], with_garrison - 2, "a province with no garrison is restless")
	var copy = GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	expect_eq(copy.to_dict(), state.to_dict(), "rungs survive saving")


func test_a_city_climbs_the_ladder_for_culture_once_it_is_roman_enough() -> void:
	var state := _state()
	var veii := _take(state, 20)
	var id: int = veii["id"]
	expect_true(Incorporation.promote(state, id)["error"].begins_with("its people are still 100% foreign"), "too foreign for Latin rights")
	veii["foreign_percent"] = 60
	state.stockpiles["rome"]["culture"] = 0
	expect_eq(Incorporation.promote(state, id)["error"], "needs 20 culture", "culture is the price")
	state.stockpiles["rome"]["culture"] = 200
	expect_true(Incorporation.promote(state, id)["ok"], "Latin rights")
	expect_eq(veii["status"], "latin", "one rung up")
	expect_eq(state.stockpiles["rome"]["culture"], 180, "paid")
	veii["foreign_percent"] = 0
	expect_true(Incorporation.promote(state, id)["ok"], "citizenship without the vote")
	expect_true(Cities.yields(state, veii)["wealth"] > 0, "which pays taxes")
	expect_true(Incorporation.promote(state, id)["ok"], "full citizenship")
	expect_eq(veii["status"], "citizen", "top of the ladder")
	expect_eq(Population.capacity(veii)["plebeians"], 600, "full manpower")
	expect_eq(Incorporation.promote(state, id)["error"], "already part of Rome", "no further")


func test_allies_denied_citizenship_grow_restless() -> void:
	var state := _state()
	var veii := _take(state, 20)
	veii["foreign_percent"] = 0
	var calm: int = Cities.yields(state, veii)["public_order"]
	state.turn += 41
	expect_eq(Cities.yields(state, veii)["public_order"], calm - 1, "after 40 turns as an ally")
	state.turn += 200
	expect_eq(Cities.yields(state, veii)["public_order"], calm - 4, "and worse with time, up to a limit")


func test_latin_rights_speed_romanization() -> void:
	var state := _state()
	var veii := _take(state, 20)
	veii["foreign_percent"] = 60
	veii["status"] = "latin"
	Population.end_turn(veii)
	expect_eq(veii["foreign_percent"], 57, "3 points a turn in place of 2")


func test_a_beaten_kingdom_outside_italy_becomes_a_client_and_pays_tribute() -> void:
	var state := _state()
	Stacks.create(state, "rome", _hex(12), ["hoplites", "hoplites", "hoplites", "hoplites"], "Brutus")
	Stacks.create(state, "syracuse", _hex(4), ["leves"], "Strategos")
	Stacks.create(state, "clusium", _hex(20), ["leves"], "King")
	expect_eq(Incorporation.make_client(state, "rome", "clusium")["error"], "Clusium refuses", "Italian peoples do not become client kingdoms")
	expect_true(Incorporation.make_client(state, "rome", "syracuse")["ok"], "Syracuse submits")
	expect_eq(Diplomacy.status(state, "rome", "syracuse"), "alliance", "the war ends in an alliance")
	expect_eq(Incorporation.patron_of(state, "syracuse"), "rome", "Rome is its patron")
	state.stockpiles["syracuse"]["wealth"] = 10
	state.stockpiles["rome"]["wealth"] = 0
	Incorporation.pay_tribute(state)
	expect_eq(state.stockpiles["rome"]["wealth"], 2, "2 wealth a city each turn")
	expect_eq(state.stockpiles["syracuse"]["wealth"], 8, "paid by the client")
	Diplomacy.end_alliance(state, "syracuse", "rome")
	Incorporation.pay_tribute(state)
	expect_eq(Incorporation.patron_of(state, "syracuse"), "", "no alliance, no client")
