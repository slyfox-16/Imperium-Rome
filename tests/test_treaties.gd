extends "res://tests/test_case.gd"

const Campaign := preload("res://src/sim/campaign.gd")
const Content := preload("res://src/sim/content.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Treaties := preload("res://src/sim/treaties.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const GameState := preload("res://src/sim/game_state.gd")

const ITALY := "res://data/scenarios/509bc_italy.json"


func _state() -> RefCounted:
	return Campaign.new_campaign(1, ITALY)


func _wealth(state: RefCounted, faction: String, amount: int) -> void:
	if not state.stockpiles.has(faction):
		state.stockpiles[faction] = {"wealth": 0, "science": 0, "culture": 0, "favor": 0}
	state.stockpiles[faction]["wealth"] = amount


func _strengthen(state: RefCounted, faction: String, units: int) -> void:
	for id in state.stacks:
		if state.stacks[id]["owner"] == faction:
			for i in units:
				state.stacks[id]["units"].append(state.stacks[id]["units"][0].duplicate(true))
			return


func test_a_trade_agreement_pays_both_sides() -> void:
	var state := _state()
	expect_eq(Treaties.trade_error(state, "clusium", "rome"), "", "neighbors at peace can trade")
	expect_true(Treaties.agree_trade(state, "rome", "clusium")["ok"], "agreed")
	expect_true(Diplomacy.has_trade(state, "clusium", "rome"), "it runs both ways")
	expect_eq(Treaties.agree_trade(state, "rome", "clusium")["error"], "already agreed", "not twice")
	var income := Treaties.trade_income(state, "rome", "clusium")
	expect_eq(income, Content.rule("trade_agreement_income"), "one city each")
	_wealth(state, "rome", 100)
	_wealth(state, "clusium", 100)
	Treaties.end_turn(state)
	expect_eq(Treaties.wealth_of(state, "rome"), 100 + income, "Rome earns")
	expect_eq(Treaties.wealth_of(state, "clusium"), 100 + income, "so does Clusium")
	expect_true(Treaties.end_trade(state, "rome", "clusium")["ok"], "ended by notice")
	expect_eq(Diplomacy.reputation(state, "rome"), 0, "notice breaks no promise")


func test_no_trade_at_war_or_far_away() -> void:
	var state := Campaign.new_campaign(1)
	expect_eq(Treaties.trade_error(state, "persia", "rome"), "too far away to trade", "Persia is out of reach in 509 BC")
	Diplomacy.declare_war(state, "rome", "clusium")
	expect_eq(Treaties.trade_error(state, "clusium", "rome"), "at war", "no trade with an enemy")


func test_breaking_a_trade_agreement_costs_reputation() -> void:
	var state := _state()
	Treaties.agree_trade(state, "rome", "clusium")
	expect_eq(Diplomacy.breaches(state, "rome", "clusium").size(), 1, "war would break the agreement")
	Diplomacy.declare_war(state, "rome", "clusium")
	expect_eq(Diplomacy.reputation(state, "rome"), -Content.rule("reputation_broken_trade"), "reputation falls")
	expect_true(not Diplomacy.has_trade(state, "rome", "clusium"), "the agreement is gone")
	expect_eq(Diplomacy.reputation(state, "clusium"), 0, "the victim keeps its name")


func test_breaking_a_truce_costs_reputation_and_trust() -> void:
	var state := _state()
	Diplomacy.declare_war(state, "rome", "clusium")
	Diplomacy.make_peace(state, "rome", "clusium")
	expect_eq(Diplomacy.truce_left(state, "rome", "clusium"), Content.rule("truce_turns"), "a truce follows peace")
	Diplomacy.declare_war(state, "rome", "clusium")
	expect_eq(Diplomacy.reputation(state, "rome"), -Content.rule("reputation_broken_truce"), "a broken truce is remembered")
	expect_eq(Treaties.trade_error(state, "samnites", "rome"), "they do not trust our word", "nobody trades with an oath breaker")
	expect_true(not Diplomacy.accepts_alliance(state, "samnites", "rome"), "nor allies with one")


func test_reputation_mends_a_step_each_year() -> void:
	var state := _state()
	Diplomacy.change_reputation(state, "rome", -10)
	state.season_index = 0
	Treaties.end_turn(state)
	expect_eq(Diplomacy.reputation(state, "rome"), -10, "not during the year")
	state.season_index = 3
	Treaties.end_turn(state)
	expect_eq(Diplomacy.reputation(state, "rome"), -9, "one step at the end of winter")
	Diplomacy.change_reputation(state, "rome", -500)
	expect_eq(Diplomacy.reputation(state, "rome"), -100, "it has a floor")


func test_a_truce_runs_out() -> void:
	var state := _state()
	Diplomacy.declare_war(state, "rome", "clusium")
	Diplomacy.make_peace(state, "rome", "clusium")
	state.turn += Content.rule("truce_turns")
	expect_eq(Diplomacy.truce_left(state, "rome", "clusium"), 0, "over")
	expect_eq(Diplomacy.breaches(state, "rome", "clusium").size(), 0, "war breaks nothing now")
	state.season_index = 3
	Treaties.end_turn(state)
	expect_true(not state.world["treaties"].has("clusium|rome"), "and the entry is forgotten")


func test_a_guarantor_joins_the_war() -> void:
	var state := _state()
	expect_true(Treaties.guarantee(state, "rome", "clusium")["ok"], "Rome guarantees Clusium")
	expect_eq(Treaties.guarantee(state, "rome", "clusium")["error"], "already guaranteed", "not twice")
	Diplomacy.declare_war(state, "samnites", "clusium")
	expect_true(Diplomacy.at_war(state, "rome", "samnites"), "Rome goes to war with the attacker")
	expect_eq(Diplomacy.reputation(state, "rome"), Content.rule("reputation_kept_guarantee"), "keeping its word raises its name")


func test_attacking_the_one_you_guaranteed_is_a_breach() -> void:
	var state := _state()
	Treaties.guarantee(state, "rome", "clusium")
	Diplomacy.declare_war(state, "rome", "clusium")
	expect_eq(Diplomacy.reputation(state, "rome"), -Content.rule("reputation_broken_guarantee"), "reputation falls")
	expect_true(not Diplomacy.guarantors_of(state, "clusium").has("rome"), "the guarantee is void")


func test_a_guarantee_can_be_withdrawn() -> void:
	var state := _state()
	Treaties.guarantee(state, "rome", "clusium")
	expect_true(Treaties.end_guarantee(state, "rome", "clusium")["ok"], "withdrawn")
	Diplomacy.declare_war(state, "samnites", "clusium")
	expect_true(not Diplomacy.at_war(state, "rome", "samnites"), "Rome stays out")
	expect_eq(Treaties.end_guarantee(state, "rome", "clusium")["error"], "no guarantee", "nothing left to withdraw")


func test_a_weak_neighbor_pays_a_demand() -> void:
	var state := _state()
	_wealth(state, "rome", 0)
	_wealth(state, "clusium", 500)
	_strengthen(state, "rome", 6)
	expect_true(Treaties.accepts_demand(state, "clusium", "rome"), "Rome is far stronger")
	var result := Treaties.demand(state, "rome", "clusium")
	expect_eq(result["paid"], Content.rule("demand_per_city"), "one city's worth")
	expect_eq(Treaties.wealth_of(state, "rome"), Content.rule("demand_per_city"), "into Rome's treasury")
	expect_eq(Diplomacy.reputation(state, "rome"), -Content.rule("reputation_demand"), "bullying costs a little")
	expect_eq(Treaties.demand(state, "rome", "clusium")["error"], "they were pressed only lately", "not again so soon")


func test_an_equal_refuses_a_demand() -> void:
	var state := _state()
	_wealth(state, "clusium", 500)
	_strengthen(state, "clusium", 6)
	var result := Treaties.demand(state, "rome", "clusium")
	expect_true(result["ok"], "the demand is made")
	expect_eq(result["paid"], 0, "and refused")
	expect_eq(Treaties.wealth_of(state, "clusium"), 500, "nothing changes hands")


func test_peace_terms_need_an_advantage() -> void:
	var state := _state()
	Diplomacy.declare_war(state, "rome", "clusium")
	_wealth(state, "clusium", 500)
	expect_eq(Treaties.term_error(state, "rome", "clusium", "indemnity"), "the war has only begun", "too early")
	state.turn += Content.rule("peace_min_war_turns")
	_strengthen(state, "clusium", 2)
	expect_eq(Treaties.term_error(state, "rome", "clusium", "indemnity"), "we are not far enough ahead", "no advantage, no terms")
	_strengthen(state, "rome", 12)
	expect_eq(Treaties.advantage(state, "rome", "clusium"), 3, "three times their strength")
	expect_eq(Treaties.term_error(state, "rome", "clusium", "indemnity"), "", "now they pay")
	expect_eq(Treaties.term_error(state, "rome", "clusium", "cede"), "they have no city to spare", "never their last city")
	_wealth(state, "rome", 0)
	expect_true(Treaties.make_peace(state, "rome", "clusium", "indemnity")["ok"], "peace")
	expect_eq(Treaties.wealth_of(state, "rome"), Content.rule("indemnity_per_city"), "the indemnity is paid")
	expect_eq(Diplomacy.status(state, "rome", "clusium"), "peace", "and the war is over")
	expect_true(Diplomacy.truce_left(state, "rome", "clusium") > 0, "with a truce")


func test_tribute_under_a_peace_is_paid_for_a_time() -> void:
	var state := _state()
	Diplomacy.declare_war(state, "rome", "clusium")
	state.turn += Content.rule("peace_min_war_turns")
	_strengthen(state, "rome", 12)
	expect_true(Treaties.make_peace(state, "rome", "clusium", "tribute")["ok"], "peace for tribute")
	_wealth(state, "rome", 0)
	_wealth(state, "clusium", 100)
	Treaties.end_turn(state)
	expect_eq(Treaties.wealth_of(state, "rome"), Content.rule("tribute_per_city"), "paid each turn")
	state.turn += Content.rule("peace_tribute_turns")
	Treaties.end_turn(state)
	Treaties.end_turn(state)
	expect_eq(Treaties.wealth_of(state, "rome"), Content.rule("tribute_per_city"), "and then no more")


func test_captured_cities_count_and_a_city_can_be_ceded() -> void:
	var state := Campaign.new_campaign(1)
	Diplomacy.declare_war(state, "rome", "carthage")
	Diplomacy.record_capture(state, "rome", "carthage")
	Diplomacy.record_capture(state, "rome", "carthage")
	Diplomacy.record_capture(state, "carthage", "rome")
	expect_eq(Diplomacy.war_score(state, "rome", "carthage"), 1, "two taken, one lost")
	expect_eq(Diplomacy.war_score(state, "carthage", "rome"), -1, "seen from the other side")
	Diplomacy.record_capture(state, "rome", "carthage")
	Diplomacy.record_capture(state, "rome", "carthage")
	_strengthen(state, "rome", 30)
	state.turn += Content.rule("peace_min_war_turns")
	var before := Treaties.city_count(state, "rome")
	var details := Treaties.term_details(state, "rome", "carthage", "cede")
	expect_true(details["region"] != "", "Carthage has a city to give")
	var result := Treaties.make_peace(state, "rome", "carthage", "cede")
	expect_true(result["ok"], "peace: %s" % result["error"])
	expect_eq(Treaties.city_count(state, "rome"), before + 1, "Rome gains the city")
	expect_eq(state.map.regions[details["region"]]["owner"], "rome", "and its region")


func test_treaties_survive_a_save() -> void:
	var state := _state()
	Treaties.agree_trade(state, "rome", "clusium")
	Treaties.guarantee(state, "rome", "samnites")
	Diplomacy.change_reputation(state, "rome", -7)
	var copy: RefCounted = GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	expect_true(Diplomacy.has_trade(copy, "rome", "clusium"), "trade")
	expect_true(Diplomacy.guarantors_of(copy, "samnites").has("rome"), "guarantee")
	expect_eq(Diplomacy.reputation(copy, "rome"), -7, "reputation")
