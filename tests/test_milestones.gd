extends "res://tests/test_case.gd"

const GameState := preload("res://src/sim/game_state.gd")
const Campaign := preload("res://src/sim/campaign.gd")
const Cities := preload("res://src/sim/cities.gd")
const Milestones := preload("res://src/sim/milestones.gd")
const Emergence := preload("res://src/sim/emergence.gd")

const CONDITIONS := ["cities_min", "regions_min", "italy", "province", "regions", "empire"]


func _give(state: GameState, region: String) -> void:
	Emergence.transfer(state, region, "rome")


func test_milestone_content_is_sound() -> void:
	var state := Campaign.new_campaign(1)
	var all: Dictionary = Milestones.all()
	expect_true(all.size() >= 12, "a dozen milestones or more")
	for id in all:
		expect_true(str(all[id]["name"]) != "" and str(all[id]["note"]) != "", "%s is described" % id)
		expect_true(int(all[id]["year"]) != 0, "%s has a year of history" % id)
		for key in all[id]["when"]:
			expect_true(CONDITIONS.has(key), "%s: condition %s is known" % [id, key])
		for region in all[id]["when"].get("regions", []):
			expect_true(state.map.regions.has(region), "%s: region %s is on the map" % [id, region])
		expect_true(not Milestones.is_met(state, id), "%s is not met at the start" % id)


func test_years_are_compared_across_the_missing_year_zero() -> void:
	expect_eq(Milestones.year_label(-272), "272 BC", "BC")
	expect_eq(Milestones.year_label(43), "AD 43", "AD")
	expect_eq(Milestones.years_between(-300, -272), 28, "within BC")
	expect_eq(Milestones.years_between(-1, 1), 1, "1 BC to AD 1 is one year")
	expect_eq(Milestones.years_between(-10, 43), 52, "across the era")
	expect_eq(Milestones.compared("master_of_italy", -300), "28 years ahead of history", "early")
	expect_eq(Milestones.compared("master_of_italy", -250), "22 years behind history", "late")
	expect_eq(Milestones.compared("master_of_italy", -272), "in the very year of history", "on time")


func test_a_milestone_is_recorded_once_with_its_date() -> void:
	var state := Campaign.new_campaign(1)
	state.year = -420
	_give(state, "clusium")
	state.end_turn()
	expect_true(Milestones.reached(state).has("first_conquest"), "a second city is the first conquest")
	expect_eq(Milestones.reached(state)["first_conquest"]["year"], -420, "dated 420 BC")
	var told := false
	for entry in state.log:
		told = told or entry["text"] == "First conquest, 420 BC: 24 years ahead of history. Rome did it in 396 BC."
	expect_true(told, "the player is told how it compares")
	state.year = -400
	state.end_turn()
	expect_eq(Milestones.reached(state)["first_conquest"]["year"], -420, "the first date stands")
	var copy: GameState = GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	expect_eq(copy.to_dict(), state.to_dict(), "the chronicle survives saving")


func test_italy_provinces_and_named_regions() -> void:
	var state := Campaign.new_campaign(1)
	expect_true(not Milestones.is_met(state, "master_of_italy"), "not with one city")
	for id in state.map.regions:
		if bool(state.map.regions[id]["italy"]) and state.map.regions[id]["owner"] != "rome":
			_give(state, id)
	expect_true(Milestones.is_met(state, "master_of_italy"), "all of Italy held")
	expect_true(not Milestones.is_met(state, "first_province"), "Italy is no province")
	_give(state, "syracuse")
	expect_true(Milestones.is_met(state, "first_province"), "Sicily is")
	expect_true(not Milestones.is_met(state, "master_of_greece"), "Greece needs all three")
	_give(state, "athens")
	_give(state, "sparta")
	expect_true(not Milestones.is_met(state, "master_of_greece"), "two are not enough")
	_give(state, "macedon")
	expect_true(Milestones.is_met(state, "master_of_greece"), "with Macedon it is done")


func test_a_client_kingdom_counts_as_held() -> void:
	var state := Campaign.new_campaign(1)
	expect_true(not Milestones.is_met(state, "fall_of_carthage"), "Carthage stands")
	state.realm_of("carthage")["client_of"] = "rome"
	expect_true(Milestones.is_met(state, "fall_of_carthage"), "a client Carthage counts")
