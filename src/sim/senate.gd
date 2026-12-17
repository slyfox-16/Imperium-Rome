extends RefCounted
## The Senate of the Republic: its support, the yearly consuls, dictators and
## triumphs.
##
## A faction has a Senate once `found()` has been called for it; a campaign
## does that for Rome. Its realm data then holds:
##   "senate": {support 0..100, populares 0..100}
##   "characters": [{name, age, skill 1..5, ambition 1..5, consulships}]
##   "consuls": [names of this year's two consuls]
##   "dictator_until", "dictator_last": turns
##   "triumphs_earned": victories not yet celebrated
##
## Support rises with victories and falls with defeats, long wars and high
## taxes. The Senate must support a war before it can be declared.

const Hex := preload("res://src/sim/hex.gd")
const Content := preload("res://src/sim/content.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Economy := preload("res://src/sim/economy.gd")

const NAMES := "res://data/roman_names.json"


static func has_senate(state: RefCounted, faction: String) -> bool:
	return state.realm.get(faction, {}).has("senate")


## Gives a faction its Senate, a first set of senators and consuls.
static func found(state: RefCounted, faction: String) -> void:
	var realm: Dictionary = state.realm_of(faction)
	realm["senate"] = {"support": Content.rule("senate_start_support"), "populares": 40}
	realm["characters"] = []
	for i in Content.rule("senate_pool"):
		realm["characters"].append(_new_character(state, realm["characters"], 34 + i * 4))
	realm["consuls"] = []
	realm["triumphs_earned"] = 0
	_elect(state, faction)


static func support(state: RefCounted, faction: String) -> int:
	return int(state.realm.get(faction, {}).get("senate", {}).get("support", 100))


static func change_support(state: RefCounted, faction: String, amount: int) -> void:
	if has_senate(state, faction):
		var senate: Dictionary = state.realm[faction]["senate"]
		senate["support"] = clampi(int(senate["support"]) + amount, 0, 100)


## Something the Senate judges its leaders by: a key of the
## `senate_changes` rule. Victories also earn a triumph.
static func record(state: RefCounted, faction: String, event: String) -> void:
	if not has_senate(state, faction):
		return
	change_support(state, faction, int(Content.rules()["senate_changes"].get(event, 0)))
	if event == "city_taken":
		state.realm[faction]["triumphs_earned"] = int(state.realm[faction].get("triumphs_earned", 0)) + 1


static func is_dictator_in_office(state: RefCounted, faction: String) -> bool:
	return int(state.realm.get(faction, {}).get("dictator_until", 0)) > state.turn


## Why the Senate will not let a faction declare war, or "". A dictator
## needs no vote.
static func war_error(state: RefCounted, faction: String) -> String:
	if not has_senate(state, faction) or is_dictator_in_office(state, faction):
		return ""
	if support(state, faction) < Content.rule("senate_war_support"):
		return "the Senate refuses: its support is %d and %d is needed" % [support(state, faction), Content.rule("senate_war_support")]
	return ""


## Declares war if the Senate allows it. Returns {ok, error}.
static func propose_war(state: RefCounted, faction: String, target: String) -> Dictionary:
	var error := war_error(state, faction)
	if error != "":
		return {"ok": false, "error": error}
	return Diplomacy.declare_war(state, faction, target)


## Percent a stack gains from its commander's office: a consul by his skill,
## and every stack under a dictator.
static func stack_bonus(state: RefCounted, stack: Dictionary) -> Dictionary:
	var realm: Dictionary = state.realm.get(stack["owner"], {})
	if not realm.has("senate"):
		return {}
	if is_dictator_in_office(state, stack["owner"]):
		return {"label": "Dictator in office", "percent": Content.rule("dictator_strength_percent")}
	if stack["general"] != "" and realm.get("consuls", []).has(stack["general"]):
		for character in realm["characters"]:
			if character["name"] == stack["general"]:
				return {"label": "Consul %s" % stack["general"], "percent": int(character["skill"]) * Content.rule("consul_skill_percent")}
	return {}


## Why a dictator cannot be named now, or "". It takes an enemy army within
## `dictator_threat_range` of one of the faction's cities.
static func dictator_error(state: RefCounted, faction: String) -> String:
	if not has_senate(state, faction):
		return "no Senate"
	var realm: Dictionary = state.realm[faction]
	if is_dictator_in_office(state, faction):
		return "a dictator is in office"
	if realm.has("dictator_last") and state.turn - int(realm["dictator_last"]) < Content.rule("dictator_cooldown"):
		return "the last dictator laid down his office too recently"
	for id in state.stacks:
		var stack: Dictionary = state.stacks[id]
		if not Diplomacy.at_war(state, faction, stack["owner"]):
			continue
		for city_id in state.cities:
			var city: Dictionary = state.cities[city_id]
			if city["owner"] == faction and Hex.distance(city["hex"], stack["hex"]) <= Content.rule("dictator_threat_range"):
				return ""
	return "no enemy threatens a city"


## Names a dictator for `dictator_turns` turns. Returns {ok, error}.
static func appoint_dictator(state: RefCounted, faction: String) -> Dictionary:
	var error := dictator_error(state, faction)
	if error != "":
		return {"ok": false, "error": error}
	var realm: Dictionary = state.realm[faction]
	realm["dictator_until"] = state.turn + Content.rule("dictator_turns")
	realm["dictator_last"] = state.turn
	state.add_log("The Senate names a dictator for six months.")
	return {"ok": true, "error": ""}


## Celebrates a victory that has earned a triumph. Returns {ok, error}.
static func hold_triumph(state: RefCounted, faction: String) -> Dictionary:
	if not has_senate(state, faction) or int(state.realm[faction].get("triumphs_earned", 0)) <= 0:
		return {"ok": false, "error": "no victory to celebrate"}
	if int(state.stockpiles[faction]["wealth"]) < Content.rule("triumph_cost"):
		return {"ok": false, "error": "needs %d wealth" % Content.rule("triumph_cost")}
	state.realm[faction]["triumphs_earned"] -= 1
	state.stockpiles[faction]["wealth"] -= Content.rule("triumph_cost")
	state.stockpiles[faction]["culture"] += Content.rule("triumph_culture")
	state.stockpiles[faction]["favor"] += Content.rule("triumph_favor")
	change_support(state, faction, Content.rule("triumph_support"))
	Diplomacy.Trees.record(state, faction, "triumph_held")
	state.add_log("A triumph winds through the streets to the Capitol.")
	return {"ok": true, "error": ""}


## One turn for every Senate: its mood drifts, and at the end of winter the
## senators age and new consuls are chosen.
static func end_turn(state: RefCounted) -> void:
	var factions: Array = state.realm.keys()
	factions.sort()
	for faction in factions:
		if not has_senate(state, faction):
			continue
		var senate: Dictionary = state.realm[faction]["senate"]
		if state.turn % 4 == 0:
			if not Diplomacy.enemies_of(state, faction).is_empty():
				change_support(state, faction, -1)
			elif support(state, faction) < Content.rule("senate_start_support"):
				change_support(state, faction, 2)
			match Economy.tax_of(state, faction):
				"high":
					change_support(state, faction, -1)
					senate["populares"] = mini(100, int(senate["populares"]) + 1)
				"low":
					change_support(state, faction, 1)
					senate["populares"] = maxi(0, int(senate["populares"]) - 1)
		if state.season() == "winter":
			_new_year(state, faction)


static func _new_year(state: RefCounted, faction: String) -> void:
	var realm: Dictionary = state.realm[faction]
	var kept: Array = []
	for character in realm["characters"]:
		character["age"] = int(character["age"]) + 1
		# Past sixty a senator may die in any year.
		if int(character["age"]) < 60 or state.random_int(1, 100) > 20:
			kept.append(character)
	realm["characters"] = kept
	while kept.size() < Content.rule("senate_pool"):
		kept.append(_new_character(state, kept, 30 + state.random_int(0, 8)))
	_elect(state, faction)


# The two senators of consular age who want it most, never the same men two
# years running. They take command of the faction's two largest stacks,
# unless a stack is led by someone who is no senator, such as a great
# general.
static func _elect(state: RefCounted, faction: String) -> void:
	var realm: Dictionary = state.realm[faction]
	var last: Array = realm.get("consuls", [])
	var candidates: Array = []
	for index in realm["characters"].size():
		var character: Dictionary = realm["characters"][index]
		if last.has(character["name"]):
			continue
		var old_enough := 0 if int(character["age"]) >= Content.rule("consul_min_age") else 1
		candidates.append([old_enough, -(int(character["ambition"]) * 10 + state.random_int(0, 9)), index])
	candidates.sort()
	var senators: Array = []
	for character in realm["characters"]:
		senators.append(character["name"])
	var consuls: Array = []
	for entry in candidates.slice(0, 2):
		var character: Dictionary = realm["characters"][entry[2]]
		character["consulships"] = int(character["consulships"]) + 1
		consuls.append(character["name"])
	realm["consuls"] = consuls
	if consuls.size() == 2 and state.turn > 1:
		state.add_log("The new consuls are %s and %s." % consuls)
	var armies: Array = []
	for id in state.stacks:
		var stack: Dictionary = state.stacks[id]
		if stack["owner"] == faction and (stack["general"] == "" or senators.has(stack["general"]) or last.has(stack["general"])):
			armies.append([-stack["units"].size(), id])
	armies.sort()
	for index in armies.size():
		state.stacks[armies[index][1]]["general"] = consuls[index] if index < consuls.size() else ""


static func _new_character(state: RefCounted, taken: Array, age: int) -> Dictionary:
	var names: Dictionary = Content.load_json(NAMES)
	var used := {}
	for character in taken:
		used[character["name"]] = true
	var name := ""
	for attempt in 50:
		name = "%s %s" % [names["praenomina"][state.random_int(0, names["praenomina"].size() - 1)], names["nomina"][state.random_int(0, names["nomina"].size() - 1)]]
		if not used.has(name):
			break
	return {"name": name, "age": age, "skill": state.random_int(1, 5), "ambition": state.random_int(1, 5), "consulships": 0}
