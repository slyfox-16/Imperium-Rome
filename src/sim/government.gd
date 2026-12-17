extends RefCounted
## Republic or Empire.
##
## A faction with a Senate is a Republic. Its leader can seize sole power
## and make it an Empire. How much the Senate and the ambitious resist
## decides whether that passes in peace or splits the state in a civil war,
## in which cities and armies go over to the Senate's party.
##
## An Empire has no Senate: no vote on war, no consuls. It has an emperor,
## kept in the realm data under "emperor": {name, age, since}. When he dies
## the legions expect a donative, and a general may rise as a usurper.

const Content := preload("res://src/sim/content.gd")
const Hex := preload("res://src/sim/hex.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Senate := preload("res://src/sim/senate.gd")
const Reforms := preload("res://src/sim/reforms.gd")
const GreatPeople := preload("res://src/sim/great_people.gd")
const Emergence := preload("res://src/sim/emergence.gd")
const Stacks := preload("res://src/sim/stacks.gd")

const REBELS := "optimates"
const USURPER := "usurper"


static func is_empire(state: RefCounted, faction: String) -> bool:
	return str(state.realm.get(faction, {}).get("government", "")) == "empire"


## The man who would rule alone: a living great general if there is one,
## otherwise the ablest and most ambitious senator. Returns {name, age} or
## {} when nobody has the stature.
static func strongman(state: RefCounted, faction: String) -> Dictionary:
	for id in GreatPeople.living(state, faction):
		var person: Dictionary = GreatPeople.people()[id]
		if person["kind"] == "general":
			return {"name": person["name"], "age": 40}
	var best := {}
	for character in state.realm.get(faction, {}).get("characters", []):
		if int(character["skill"]) >= Content.rule("empire_leader_skill") and int(character["ambition"]) >= Content.rule("empire_leader_ambition"):
			if best.is_empty() or int(character["skill"]) + int(character["ambition"]) > int(best["skill"]) + int(best["ambition"]):
				best = character
	return {} if best.is_empty() else {"name": best["name"], "age": int(best["age"])}


## Why a faction cannot attempt the change now, or "".
static func empire_error(state: RefCounted, faction: String) -> String:
	if is_empire(state, faction):
		return "already an Empire"
	if not Senate.has_senate(state, faction):
		return "no Republic to overthrow"
	if _cities_of(state, faction).size() < Content.rule("empire_min_cities"):
		return "Rome must hold %d cities" % Content.rule("empire_min_cities")
	if not Reforms.has(state, faction, str(Content.rules()["empire_reform"])):
		return "the legions still answer to the Senate: it takes the %s" % str(Reforms.reforms()[Content.rules()["empire_reform"]]["name"]).to_lower()
	if strongman(state, faction).is_empty():
		return "no general or senator has the stature"
	return ""


## How strongly the Republic would resist, 0 to 100: the Senate's standing
## and the ambitious men who want the prize for themselves, less the weight
## of the people's party. A dictator in office has already cowed them.
static func opposition(state: RefCounted, faction: String) -> int:
	if not Senate.has_senate(state, faction):
		return 0
	var realm: Dictionary = state.realm[faction]
	var leader: String = strongman(state, faction).get("name", "")
	var rivals := 0
	for character in realm["characters"]:
		if character["name"] != leader and int(character["ambition"]) >= Content.rule("empire_leader_ambition"):
			rivals += 1
	@warning_ignore("integer_division")
	var total: int = Senate.support(state, faction) / 2 + rivals * Content.rule("empire_rival_opposition") - int(realm["senate"]["populares"]) / 2
	if Senate.is_dictator_in_office(state, faction):
		total -= Content.rule("empire_dictator_relief")
	return clampi(total, 0, 100)


## Makes the faction an Empire. With opposition at `empire_civil_war_from`
## or more, part of the state goes over to the Senate's party first.
## Returns {ok, error, civil_war, cities_lost, armies_lost}.
static func proclaim_empire(state: RefCounted, faction: String) -> Dictionary:
	var error := empire_error(state, faction)
	if error != "":
		return {"ok": false, "error": error, "civil_war": false, "cities_lost": 0, "armies_lost": 0}
	var leader := strongman(state, faction)
	var against := opposition(state, faction)
	var result := {"ok": true, "error": "", "civil_war": false, "cities_lost": 0, "armies_lost": 0}
	if against >= Content.rule("empire_civil_war_from"):
		result = _civil_war(state, faction, against, REBELS)
		state.add_log("The Senate declares %s a public enemy. It is civil war: %d cities and %d armies stand with the Senate." % [leader["name"], result["cities_lost"], result["armies_lost"]])
	var realm: Dictionary = state.realm_of(faction)
	realm["government"] = "empire"
	realm["emperor"] = {"name": leader["name"], "age": int(leader["age"]), "since": state.turn}
	realm.erase("senate")
	realm.erase("consuls")
	realm.erase("dictator_until")
	Reforms.record(state, faction, "empire")
	state.add_log("%s rules alone. The Republic is at an end." % leader["name"])
	return result


## Yields every city of an Empire gets from firm rule: [{label, yields}].
static func city_bonuses(state: RefCounted, faction: String) -> Array:
	if not is_empire(state, faction):
		return []
	return [{"label": "Imperial peace", "yields": {"public_order": Content.rule("empire_public_order")}}]


## One turn: at the end of each winter the emperor ages and may die. His
## heir pays the legions a donative, or faces their anger, and a general may
## rise against him.
static func end_turn(state: RefCounted) -> void:
	if state.season() != "winter":
		return
	var factions: Array = state.realm.keys()
	factions.sort()
	for faction in factions:
		if not is_empire(state, faction):
			continue
		var emperor: Dictionary = state.realm[faction]["emperor"]
		emperor["age"] = int(emperor["age"]) + 1
		var risk: int = Content.rule("emperor_death_percent") + (Content.rule("emperor_old_death_percent") if int(emperor["age"]) >= 60 else 0)
		if state.random_int(1, 100) <= risk:
			_succession(state, faction)


static func _succession(state: RefCounted, faction: String) -> void:
	var realm: Dictionary = state.realm[faction]
	var old: String = realm["emperor"]["name"]
	var names: Dictionary = Content.load_json(Senate.NAMES)
	var heir := "%s %s" % [names["praenomina"][state.random_int(0, names["praenomina"].size() - 1)], names["nomina"][state.random_int(0, names["nomina"].size() - 1)]]
	realm["emperor"] = {"name": heir, "age": 25 + state.random_int(0, 20), "since": state.turn}
	state.add_log("%s is dead. %s is hailed as emperor." % [old, heir])
	var donative: int = Content.rule("emperor_donative")
	var wealth := int(state.stockpiles.get(faction, {}).get("wealth", 0))
	if wealth >= donative:
		state.stockpiles[faction]["wealth"] = wealth - donative
		state.add_log("The legions take their donative of %d wealth." % donative)
	else:
		if not realm.has("moods"):
			realm["moods"] = []
		realm["moods"].append({"label": "No donative for the legions", "public_order": Content.rule("emperor_unpaid_order"), "until": state.turn + Content.rule("emperor_unpaid_turns")})
		state.add_log("The treasury cannot pay the donative. The legions are restless.")
	if state.random_int(1, 100) <= Content.rule("usurper_percent"):
		var lost := _civil_war(state, faction, Content.rule("usurper_share_percent"), USURPER)
		if int(lost["cities_lost"]) + int(lost["armies_lost"]) > 0:
			state.add_log("A general has been hailed emperor by his own troops: %d cities and %d armies follow the usurper." % [lost["cities_lost"], lost["armies_lost"]])


# Splits a faction. Each city but the capital, and each army outside the
# cities, goes over with a chance of `share` percent; a city takes the army
# inside it along. The rebels are at war with the faction at once.
static func _civil_war(state: RefCounted, faction: String, share: int, rebels: String) -> Dictionary:
	var result := {"ok": true, "error": "", "civil_war": false, "cities_lost": 0, "armies_lost": 0}
	var cities := _cities_of(state, faction)
	for index in range(1, cities.size()):
		if state.random_int(1, 100) <= share:
			var region: String = state.map.region_at(cities[index]["hex"])
			if region != "":
				Emergence.transfer(state, region, rebels)
				result["cities_lost"] += 1
	var stack_ids: Array = state.stacks.keys()
	stack_ids.sort()
	var capital: Vector2i = cities[0]["hex"]
	for id in stack_ids:
		var stack: Dictionary = state.stacks[id]
		if stack["owner"] != faction or stack["hex"] == capital:
			continue
		if GreatPeople.general_of(state, stack) != "":
			# A great general's army stays with him.
			continue
		if state.random_int(1, 100) <= share:
			stack["owner"] = rebels
			stack["general"] = "Legate of the %s" % Diplomacy.name_of(rebels)
			result["armies_lost"] += 1
	if int(result["cities_lost"]) + int(result["armies_lost"]) > 0:
		result["civil_war"] = true
		Diplomacy.declare_war(state, rebels, faction)
	return result


# A faction's cities, oldest first; the first is its capital.
static func _cities_of(state: RefCounted, faction: String) -> Array:
	var ids: Array = state.cities.keys()
	ids.sort()
	var result: Array = []
	for id in ids:
		if state.cities[id]["owner"] == faction:
			result.append(state.cities[id])
	return result
