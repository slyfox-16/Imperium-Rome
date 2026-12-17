extends "res://tests/test_case.gd"

const Hex := preload("res://src/sim/hex.gd")
const GameState := preload("res://src/sim/game_state.gd")
const MapLoader := preload("res://src/sim/map_loader.gd")
const Campaign := preload("res://src/sim/campaign.gd")
const Cities := preload("res://src/sim/cities.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Combat := preload("res://src/sim/combat.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Economy := preload("res://src/sim/economy.gd")
const Trees := preload("res://src/sim/trees.gd")
const Content := preload("res://src/sim/content.gd")
const AI := preload("res://src/sim/ai.gd")


# One Roman city of two citizens on open plains: 3 science and 1 culture a
# turn, and 4 science once it grows to three citizens after five turns.
func _state() -> GameState:
	var state := GameState.new()
	state.map = MapLoader.from_authored({"terrain_rows": ["ppppp", "ppppp", "ppppp", "ppppp", "ppppp"]})
	Cities.found(state, "rome", "Roma", Hex.offset_to_axial(2, 2), 2)
	return state


func test_tree_content_is_sound() -> void:
	for tree in Trees.TREES:
		var all := Trees.nodes(tree)
		expect_true(all.size() >= 25, "%s tree runs from the early Republic to the high Empire" % tree)
		for id in all:
			var node: Dictionary = all[id]
			expect_true(int(node["cost"]) > 0, "%s has a cost" % id)
			expect_true(node["boost"]["text"] != "", "%s has a boost" % id)
			for needed in node["requires"]:
				expect_true(all.has(needed), "%s requires a node that exists" % id)
				expect_true(int(all.get(needed, node)["cost"]) <= int(node["cost"]), "%s costs no less than what it builds on" % id)
			expect_true(node.has("unlocks") or node.has("city_yields") or node.has("bonus"), "%s gives something concrete" % id)
			for key in node.get("bonus", {}):
				expect_true(["moves_at_home", "sea_moves", "siege_attrition", "heal", "upkeep_percent"].has(key), "%s gives a bonus the rules know" % id)
			var tables := {"unit": Content.units(), "building": Content.buildings(), "district": Content.districts()}
			for kind in node.get("unlocks", {}):
				for item in node["unlocks"][kind]:
					expect_true(tables[kind].has(item), "%s unlocks a real %s" % [id, kind])


func test_only_nodes_with_their_requirements_are_available() -> void:
	var state := _state()
	var open := Trees.available(state, "rome", "tech")
	expect_true(open.has("sling_drill"), "a root node is open")
	expect_true(not open.has("iron_working"), "a node behind another is not")
	expect_eq(Trees.choose(state, "rome", "tech", "iron_working")["error"], "requirements not met", "cannot start it")
	expect_eq(Trees.choose(state, "rome", "tech", "alchemy")["error"], "unknown node", "unknown")
	Trees.progress(state, "rome", "tech")["done"].append("sling_drill")
	expect_true(Trees.available(state, "rome", "tech").has("iron_working"), "open once sling drill is known")
	expect_eq(Trees.choose(state, "rome", "tech", "sling_drill")["error"], "already known", "cannot repeat")


func test_science_and_culture_advance_their_own_tree() -> void:
	var state := _state()
	expect_true(Trees.choose(state, "rome", "tech", "sling_drill")["ok"], "choose a tech")
	expect_true(Trees.choose(state, "rome", "culture", "sacred_law")["ok"], "choose a culture node")
	for i in 6:
		state.end_turn()
	expect_true(not Trees.is_done(state, "rome", "tech", "sling_drill"), "19 science is not 20")
	state.end_turn()
	expect_true(Trees.is_done(state, "rome", "tech", "sling_drill"), "23 science pays for it")
	expect_eq(state.stockpiles["rome"]["science"], 2, "the cost is spent, the rest kept")
	expect_eq(Trees.progress(state, "rome", "tech")["current"], "", "nothing in hand afterwards")
	expect_true(not Trees.is_done(state, "rome", "culture", "sacred_law"), "culture is slower")
	expect_eq(state.stockpiles["rome"]["culture"], 7, "culture is not spent on technology")
	for i in 13:
		state.end_turn()
	expect_true(Trees.is_done(state, "rome", "culture", "sacred_law"), "20 culture pays for sacred law")


func test_nodes_unlock_units_and_buildings() -> void:
	var state := _state()
	var city: Dictionary = state.cities[1]
	city["districts"]["forum"] = Hex.offset_to_axial(1, 2)
	expect_eq(Cities.enqueue(state, 1, {"kind": "unit", "id": "equites"})["error"], "needs Horse breeding", "cavalry is locked")
	expect_eq(Cities.enqueue(state, 1, {"kind": "building", "id": "market"})["error"], "needs Weights and measures", "market is locked")
	expect_true(Cities.enqueue(state, 1, {"kind": "unit", "id": "hoplites"})["ok"], "hoplites need nothing")
	expect_true(not Trees.is_unlocked(state, "rome", "unit", "equites"), "locked")
	Trees.progress(state, "rome", "tech")["done"].append("horse_breeding")
	expect_true(Trees.is_unlocked(state, "rome", "unit", "equites"), "unlocked")
	expect_true(Cities.enqueue(state, 1, {"kind": "unit", "id": "equites"})["ok"], "cavalry can be raised")
	expect_true(not Trees.is_unlocked(state, "clusium", "unit", "equites"), "each faction learns for itself")


func test_nodes_can_add_yields_to_every_city() -> void:
	var state := _state()
	var before: int = Cities.yields(state, state.cities[1])["wealth"]
	Trees.progress(state, "rome", "culture")["done"].append("census")
	expect_eq(Cities.yields(state, state.cities[1])["wealth"], before + 2, "census adds 2 wealth")
	var labels: Array = []
	for source in Cities.yield_sources(state, state.cities[1]):
		labels.append(source["label"])
	expect_true(labels.has("Census"), "and shows up as a source")


func test_a_boost_halves_the_cost() -> void:
	var state := _state()
	expect_eq(Trees.cost(state, "rome", "tech", "horse_breeding"), 25, "full price")
	Trees.record(state, "rome", "battle_won")
	expect_eq(Trees.cost(state, "rome", "tech", "horse_breeding"), 12, "half price after a won battle")
	expect_eq(Trees.cost(state, "clusium", "tech", "horse_breeding"), 25, "only for the faction that earned it")
	expect_eq(state.log[-1]["text"], "Horse breeding now costs half: win a battle.", "the player is told")
	expect_eq(Trees.cost(state, "rome", "tech", "grain_storage"), 30, "population 2 is not enough")
	Trees.record_level(state, "rome", "population", 4)
	expect_eq(Trees.cost(state, "rome", "tech", "grain_storage"), 15, "four citizens boost grain storage")
	Trees.record_level(state, "rome", "population", 3)
	expect_eq(Trees.cost(state, "rome", "tech", "grain_storage"), 15, "a boost is never lost")


func test_deeds_in_play_earn_boosts() -> void:
	var state := Campaign.new_campaign(2)
	Diplomacy.declare_war(state, "rome", "elea")
	var legion := Stacks.create(state, "rome", state.map.regions["elea"]["settlement"] + Vector2i(1, 0), ["hoplites", "hoplites", "hoplites", "hoplites", "hoplites", "hoplites"], "Collatinus")
	var report: Dictionary = Combat.attack(state, legion, state.map.regions["elea"]["settlement"])["report"]
	expect_eq(report["winner"], "attacker", "six hoplites beat the garrison of Elea")
	expect_true(Trees.progress(state, "rome", "tech")["boosted"].has("horse_breeding"), "winning a battle")
	state.stacks.erase(legion)
	Diplomacy.make_peace(state, "rome", "elea")
	Cities.enqueue(state, 1, {"kind": "district", "id": "military_camp", "hex": _district_site(state, 1, "military_camp")})
	for i in 8:
		state.end_turn()
	expect_true(Trees.progress(state, "rome", "tech")["boosted"].has("sling_drill"), "building a military camp")
	Diplomacy.form_alliance(state, "rome", "samnites")
	expect_true(Trees.progress(state, "rome", "culture")["boosted"].has("senate_procedure"), "forming an alliance")
	expect_true(Trees.progress(state, "samnites", "culture")["boosted"].has("senate_procedure"), "for both allies")


func test_computer_players_research_and_progress_survives_saving() -> void:
	var state := Campaign.new_campaign(9, "res://data/scenarios/509bc_italy.json")
	for i in 40:
		AI.run_faction(state, "rome")
		state.end_turn()
	expect_true(not Trees.progress(state, "clusium", "tech")["done"].is_empty(), "Veii has learned a technology in 40 turns")
	expect_true(not Trees.progress(state, "rome", "tech")["done"].is_empty(), "so has a computer-run Rome")
	var copy = GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	expect_eq(copy.to_dict(), state.to_dict(), "round trip")
	expect_eq(Trees.progress(copy, "clusium", "tech")["done"], Trees.progress(state, "clusium", "tech")["done"], "progress kept")


# The first tile around a city that can take the district.
func _district_site(state: GameState, city_id: int, district: String) -> Vector2i:
	for hex in Hex.in_range(state.cities[city_id]["hex"], 2):
		if Cities.queue_error(state, state.cities[city_id], {"kind": "district", "id": district, "hex": hex}) == "":
			return hex
	return state.cities[city_id]["hex"]


func test_every_building_can_be_reached() -> void:
	var districts := Content.districts()
	for id in Content.buildings():
		expect_true(districts.has(Content.buildings()[id]["district"]), "%s stands in a real district" % id)
	var state := _state()
	for tree in Trees.TREES:
		for id in Trees.nodes(tree):
			Trees.progress(state, "rome", tree)["done"].append(id)
	for kind in ["building", "district"]:
		var table: Dictionary = Content.buildings() if kind == "building" else districts
		for id in table:
			expect_eq(Trees.locked_by(state, "rome", kind, id), "", "%s is open once everything is known" % id)
	expect_eq(Trees.locked_by(_state(), "rome", "district", "aqueduct"), "Aqueducts", "the aqueduct waits for its node")


func test_a_tree_can_be_finished_in_order() -> void:
	var state := _state()
	for tree in Trees.TREES:
		var guard := 0
		while not Trees.available(state, "rome", tree).is_empty() and guard < 100:
			Trees.progress(state, "rome", tree)["done"].append(Trees.available(state, "rome", tree)[0])
			guard += 1
		expect_eq(Trees.progress(state, "rome", tree)["done"].size(), Trees.nodes(tree).size(), "every %s node can be reached" % tree)


func test_nodes_change_other_rules() -> void:
	var state := _state()
	expect_eq(Trees.bonus(state, "rome", "sea_moves"), 0, "nothing learned, nothing gained")
	var army: int = Stacks.create(state, "rome", Hex.offset_to_axial(2, 2), ["hoplites"])
	Stacks.refresh_moves(state)
	expect_eq(int(state.stacks[army]["units"][0]["moves_left"]), 4, "four moves without roads")
	var upkeep_before: int = Economy.upkeep(state, "rome")
	Trees.progress(state, "rome", "tech")["done"].append_array(["road_building", "shipbuilding", "harbor_works", "military_logistics"])
	expect_eq(Trees.bonus(state, "rome", "sea_moves"), 4, "two nodes add up")
	Stacks.refresh_moves(state)
	expect_eq(int(state.stacks[army]["units"][0]["moves_left"]), 5, "roads add a move at home")
	for i in 12:
		state.stacks[army]["units"].append(state.stacks[army]["units"][0].duplicate(true))
	upkeep_before = Economy.upkeep(state, "rome")
	Trees.progress(state, "rome", "tech")["done"].erase("military_logistics")
	expect_true(Economy.upkeep(state, "rome") > upkeep_before, "logistics makes an army cheaper to keep")


func test_new_deeds_count_toward_boosts() -> void:
	var state := _state()
	Trees.record(state, "rome", "trade_agreed")
	expect_true(Trees.cost(state, "rome", "tech", "shipbuilding") < int(Trees.nodes("tech")["shipbuilding"]["cost"]), "a trade agreement boosts shipbuilding")
	Trees.record(state, "rome", "triumph_held")
	expect_true(Trees.cost(state, "rome", "culture", "pontifical_college") < int(Trees.nodes("culture")["pontifical_college"]["cost"]), "a triumph boosts the pontifical college")
