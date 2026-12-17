extends "res://tests/test_case.gd"

const Hex := preload("res://src/sim/hex.gd")
const GameState := preload("res://src/sim/game_state.gd")
const MapLoader := preload("res://src/sim/map_loader.gd")
const Campaign := preload("res://src/sim/campaign.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Cities := preload("res://src/sim/cities.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Population := preload("res://src/sim/population.gd")
const Senate := preload("res://src/sim/senate.gd")
const Events := preload("res://src/sim/events.gd")

const CONDITIONS := ["year_from", "year_to", "season", "at_war", "tax", "cities_min", "wealth_min", "support_below", "support_from", "populares_from", "plebeians_missing_from", "subject_cities_min"]
const EFFECTS := ["wealth", "science", "culture", "favor", "support", "populares", "mood", "manpower_percent", "units"]


func _state() -> GameState:
	var state := GameState.new()
	state.player = "rome"
	var rows: Array = []
	for row in 7:
		rows.append("p".repeat(14))
	state.map = MapLoader.from_authored({"terrain_rows": rows})
	Cities.found(state, "rome", "Roma", Hex.offset_to_axial(3, 3), 3)
	Senate.found(state, "rome")
	Events.start(state)
	return state


func _pend(state: GameState, id: String) -> void:
	state.world["events"]["pending"] = id


func test_event_content_is_sound() -> void:
	var events: Dictionary = Events.events()
	expect_true(events.size() >= 10, "at least ten events")
	for id in events:
		var event: Dictionary = events[id]
		expect_true(str(event["name"]) != "" and str(event["text"]) != "", "%s has a name and a text" % id)
		expect_true(int(event["chance"]) >= 1 and int(event["chance"]) <= 100, "%s has a chance" % id)
		for key in event["when"]:
			expect_true(CONDITIONS.has(key), "%s: condition %s is known" % [id, key])
		expect_true(event["choices"].size() >= 2, "%s offers a choice" % id)
		for choice in event["choices"]:
			expect_true(str(choice["label"]) != "" and str(choice["text"]) != "", "%s: choices are described" % id)
			for key in choice["effects"]:
				expect_true(EFFECTS.has(key), "%s: effect %s is known" % [id, key])
			for type in choice["effects"].get("units", []):
				expect_true(Stacks.new_unit(type)["health"] == 100, "%s: unit %s exists" % [id, type])


func test_a_campaign_has_events_and_other_games_do_not() -> void:
	expect_true(Events.is_active(Campaign.new_campaign(2)), "a campaign has events")
	var state := GameState.new()
	state.end_turn()
	expect_true(not Events.is_active(state), "a bare state has none")
	expect_eq(Events.pending(state), "", "and nothing waits")


func test_dated_events_wait_for_their_year_and_come_once() -> void:
	var state := _state()
	state.year = -495
	expect_true(not Events.is_due(state, "secession_of_the_plebs"), "not before 494 BC")
	state.year = -494
	expect_true(Events.is_due(state, "secession_of_the_plebs"), "from 494 BC")
	state.world["events"]["fired"]["secession_of_the_plebs"] = 3
	expect_true(not Events.is_due(state, "secession_of_the_plebs"), "only once")


func test_repeating_events_keep_a_cooldown() -> void:
	var state := _state()
	state.season_index = 3
	expect_true(Events.is_due(state, "grain_shortage"), "a winter event in winter")
	state.season_index = 1
	expect_true(not Events.is_due(state, "grain_shortage"), "not in summer")
	state.season_index = 3
	state.turn = 30
	state.world["events"]["fired"]["grain_shortage"] = 10
	expect_true(not Events.is_due(state, "grain_shortage"), "20 turns later is too soon")
	state.turn = 34
	expect_true(Events.is_due(state, "grain_shortage"), "24 turns later it can return")


func test_state_driven_events_follow_the_state() -> void:
	var state := _state()
	expect_true(not Events.is_due(state, "land_for_the_plebs"), "no land crisis while the farms are full")
	state.cities[1]["manpower"]["plebeians"] = 0
	state.realm["rome"]["senate"]["populares"] = 50
	expect_true(Events.is_due(state, "land_for_the_plebs"), "plebeians gone and the people's party strong")
	expect_true(not Events.is_due(state, "war_weariness"), "no weariness at peace")
	Stacks.create(state, "samnites", Hex.offset_to_axial(12, 3), ["leves"])
	Diplomacy.declare_war(state, "rome", "samnites")
	state.realm["rome"]["senate"]["support"] = 30
	expect_true(Events.is_due(state, "war_weariness"), "war with a hostile Senate")


func test_a_choice_applies_its_effects() -> void:
	var state := _state()
	_pend(state, "secession_of_the_plebs")
	var order: int = Cities.yields(state, state.cities[1])["public_order"]
	expect_true(Events.choose(state, 0)["ok"], "grant the tribunes")
	expect_eq(Events.pending(state), "", "the event is answered")
	expect_eq(Senate.support(state, "rome"), 55, "support -5")
	expect_eq(state.realm["rome"]["senate"]["populares"], 50, "populares +10")
	expect_eq(Cities.yields(state, state.cities[1])["public_order"], order + 1, "the mood calms the city")
	state.turn += 8
	expect_eq(Cities.yields(state, state.cities[1])["public_order"], order, "for eight turns")
	expect_eq(Events.choose(state, 0)["error"], "no event is waiting", "nothing left to answer")


func test_a_choice_can_cost_people_and_raise_troops() -> void:
	var state := _state()
	var full: int = Population.capacity(state.cities[1])["plebeians"]
	_pend(state, "gauls_beyond_the_apennines")
	expect_true(Events.choose(state, 1)["ok"], "not gold but iron")
	@warning_ignore("integer_division")
	expect_eq(state.cities[1]["manpower"]["plebeians"], full - full * 20 / 100, "a fifth of the plebeians called up")
	var stack: int = Stacks.at(state, state.cities[1]["hex"])
	expect_eq(state.stacks[stack]["units"].size(), 2, "two units stand in the capital")
	expect_eq(state.stacks[stack]["units"][0]["type"], "hoplites", "hoplites")


func test_a_choice_that_costs_wealth_needs_it() -> void:
	var state := _state()
	_pend(state, "gauls_beyond_the_apennines")
	state.stockpiles["rome"]["wealth"] = 39
	expect_eq(Events.choice_error(state, 0), "needs 40 wealth", "too poor to pay")
	expect_eq(Events.choice_error(state, 5), "no such choice", "bad index")
	state.stockpiles["rome"]["wealth"] = 45
	expect_true(Events.choose(state, 0)["ok"], "pays")
	expect_eq(state.stockpiles["rome"]["wealth"], 5, "40 wealth gone")
	expect_eq(Senate.support(state, "rome"), 50, "support -10")


func test_an_unanswered_event_takes_the_first_choice_it_can() -> void:
	var state := _state()
	state.year = -480
	_pend(state, "gauls_beyond_the_apennines")
	state.stockpiles["rome"]["wealth"] = 0
	Events.end_turn(state)
	expect_true(Events.pending(state) != "gauls_beyond_the_apennines", "answered at the end of the turn")
	expect_true(Stacks.at(state, state.cities[1]["hex"]) > 0, "too poor to pay, so the levy was raised")


func test_events_come_up_in_play_and_survive_a_save() -> void:
	var state := _state()
	state.year = -494
	for turn in 40:
		state.end_turn()
		if Events.pending(state) != "":
			break
	expect_eq(Events.pending(state), "secession_of_the_plebs", "the dated event comes within ten years")
	var copy: GameState = GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	expect_eq(copy.to_dict(), state.to_dict(), "round trip")
	expect_eq(Events.pending(copy), "secession_of_the_plebs", "still waiting after loading")
	expect_true(Events.choose(copy, 1)["ok"], "and it can be answered")
