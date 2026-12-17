extends RefCounted
## Army reforms: changes to who can be recruited, set off by pressure in the
## game and not by the calendar.
##
## Only the faction named by the `reform_faction` rule reforms. Its realm
## data holds "reforms" (ids from `data/reforms.json` already passed) and
## "reform_pressure" (trigger name -> count). A reform fires when the
## pressure for its trigger reaches what it needs and the reform before it
## has passed.

const Content := preload("res://src/sim/content.gd")

const FILE := "res://data/reforms.json"


static func reforms() -> Dictionary:
	return Content.load_json(FILE)


static func has(state: RefCounted, faction: String, reform: String) -> bool:
	return state.realm.get(faction, {}).get("reforms", []).has(reform)


static func pressure(state: RefCounted, faction: String, trigger: String) -> int:
	return int(state.realm.get(faction, {}).get("reform_pressure", {}).get(trigger, 0))


## Adds to the pressure for a trigger and passes any reform that is now due.
static func record(state: RefCounted, faction: String, trigger: String, amount: int = 1) -> void:
	if faction != str(Content.rules()["reform_faction"]):
		return
	var realm: Dictionary = state.realm_of(faction)
	var counts: Dictionary = realm.get("reform_pressure", {})
	counts[trigger] = int(counts.get(trigger, 0)) + amount
	realm["reform_pressure"] = counts
	var passed: Array = realm.get("reforms", [])
	for id in reforms():
		var reform: Dictionary = reforms()[id]
		if passed.has(id) or int(counts.get(reform["trigger"], 0)) < int(reform["needed"]):
			continue
		if reform.has("after") and not passed.has(reform["after"]):
			continue
		passed.append(id)
		realm["reforms"] = passed
		state.add_log("%s. %s" % [reform["name"], reform["note"]])


## Why a faction cannot raise a unit type under its reforms, or "".
static func unit_error(state: RefCounted, faction: String, unit: String) -> String:
	var def: Dictionary = Content.units()[unit]
	if def.has("needs_reform") and not has(state, faction, def["needs_reform"]):
		return "needs the %s" % str(reforms()[def["needs_reform"]]["name"]).to_lower()
	if def.has("until_reform") and has(state, faction, def["until_reform"]):
		return "replaced by the %s" % str(reforms()[def["until_reform"]]["name"]).to_lower()
	return ""


## Percent a faction's reforms add to the strength of a unit type.
static func strength_percent(state: RefCounted, faction: String, unit: String) -> int:
	var total := 0
	for id in state.realm.get(faction, {}).get("reforms", []):
		var reform: Dictionary = reforms()[id]
		if int(reform["strength_percent"]) != 0 and str(reform.get("line", "")) == str(Content.units()[unit]["line"]):
			total += int(reform["strength_percent"])
	return total


## Percent a faction's reforms add to a whole stack: the average over its
## units.
static func stack_percent(state: RefCounted, stack: Dictionary) -> int:
	if stack["units"].is_empty() or state.realm.get(stack["owner"], {}).get("reforms", []).is_empty():
		return 0
	var total := 0
	for unit in stack["units"]:
		total += strength_percent(state, stack["owner"], unit["type"])
	@warning_ignore("integer_division")
	return total / stack["units"].size()


## One turn of pressure: a turn at war, and a turn with the plebeians of the
## faction's oldest city mostly under arms or dead.
static func end_turn(state: RefCounted, at_war: bool) -> void:
	var faction := str(Content.rules()["reform_faction"])
	if at_war:
		record(state, faction, "war_turns")
	var ids: Array = state.cities.keys()
	ids.sort()
	for id in ids:
		var city: Dictionary = state.cities[id]
		if city["owner"] != faction:
			continue
		@warning_ignore("integer_division")
		var full := int(city["population"]) * Content.rule("heads_per_citizen") * int(Content.rules()["class_share_percent"]["plebeians"]) / 100
		if full > 0 and int(city["manpower"].get("plebeians", 0)) * 100 <= full * (100 - Content.rule("reform_exhausted_percent")):
			record(state, faction, "plebeians_exhausted_turns")
		break
