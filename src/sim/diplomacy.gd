extends RefCounted
## Relations between factions: peace, war and alliance.
##
## `GameState.relations` holds one entry per pair of factions that is not
## simply at peace: "a|b" (names in order) -> {status, since}, where `since`
## is the turn the status began.

const Content := preload("res://src/sim/content.gd")
const Trees := preload("res://src/sim/trees.gd")

const PEACE := "peace"
const WAR := "war"
const ALLIANCE := "alliance"


static func status(state: RefCounted, a: String, b: String) -> String:
	return state.relations.get(_key(a, b), {}).get("status", PEACE)


static func at_war(state: RefCounted, a: String, b: String) -> bool:
	return a != b and status(state, a, b) == WAR


## Turn on which the current status between two factions began.
static func since(state: RefCounted, a: String, b: String) -> int:
	return int(state.relations.get(_key(a, b), {}).get("since", 1))


static func enemies_of(state: RefCounted, faction: String) -> Array[String]:
	return _others_with(state, faction, WAR)


static func allies_of(state: RefCounted, faction: String) -> Array[String]:
	return _others_with(state, faction, ALLIANCE)


## Every faction that holds a city, a region or a stack.
static func factions(state: RefCounted) -> Array[String]:
	var found := {}
	for id in state.cities:
		found[state.cities[id]["owner"]] = true
	for id in state.stacks:
		found[state.stacks[id]["owner"]] = true
	for id in state.map.regions:
		found[state.map.regions[id]["owner"]] = true
	found.erase("")
	var result: Array[String] = []
	result.assign(found.keys())
	result.sort()
	return result


## Total fighting strength of a faction's units.
static func strength(state: RefCounted, faction: String) -> int:
	var total := 0
	for id in state.stacks:
		var stack: Dictionary = state.stacks[id]
		if stack["owner"] == faction:
			for unit in stack["units"]:
				@warning_ignore("integer_division")
				total += int(Content.units()[unit["type"]]["strength"]) * int(unit["health"]) / 100
	return total


## Starts a war. The allies of the attacked faction join it, unless they are
## also allies of the attacker. Returns {ok, error}.
static func declare_war(state: RefCounted, attacker: String, target: String) -> Dictionary:
	if attacker == target:
		return {"ok": false, "error": "cannot fight yourself"}
	match status(state, attacker, target):
		WAR:
			return {"ok": false, "error": "already at war"}
		ALLIANCE:
			return {"ok": false, "error": "end the alliance first"}
	_set_status(state, attacker, target, WAR)
	state.add_log("%s declared war on %s." % [name_of(attacker), name_of(target)])
	for ally in allies_of(state, target):
		if ally != attacker and status(state, ally, attacker) == PEACE:
			_set_status(state, ally, attacker, WAR)
			state.add_log("%s joined the war against %s." % [name_of(ally), name_of(attacker)])
	return {"ok": true, "error": ""}


## Ends a war by agreement.
static func make_peace(state: RefCounted, a: String, b: String) -> Dictionary:
	if status(state, a, b) != WAR:
		return {"ok": false, "error": "not at war"}
	_set_status(state, a, b, PEACE)
	state.sieges = _sieges_without(state, a, b)
	state.add_log("%s and %s made peace." % [name_of(a), name_of(b)])
	return {"ok": true, "error": ""}


static func form_alliance(state: RefCounted, a: String, b: String) -> Dictionary:
	if a == b or status(state, a, b) != PEACE:
		return {"ok": false, "error": "only factions at peace can ally"}
	_set_status(state, a, b, ALLIANCE)
	state.add_log("%s and %s are now allies." % [name_of(a), name_of(b)])
	Trees.record(state, a, "alliance_formed")
	Trees.record(state, b, "alliance_formed")
	return {"ok": true, "error": ""}


static func end_alliance(state: RefCounted, a: String, b: String) -> Dictionary:
	if status(state, a, b) != ALLIANCE:
		return {"ok": false, "error": "not allies"}
	_set_status(state, a, b, PEACE)
	state.add_log("%s ended its alliance with %s." % [name_of(a), name_of(b)])
	return {"ok": true, "error": ""}


## Whether a computer faction agrees to peace when `asker` offers it: only
## once the war has lasted a while, and only if it is not clearly winning.
static func accepts_peace(state: RefCounted, faction: String, asker: String) -> bool:
	if status(state, faction, asker) != WAR:
		return false
	if state.turn - since(state, faction, asker) < Content.rule("peace_min_war_turns"):
		return false
	return strength(state, faction) * 100 <= strength(state, asker) * 120


## Whether a computer faction agrees to an alliance with `asker`: when they
## share an enemy, or when the asker is the stronger of the two.
static func accepts_alliance(state: RefCounted, faction: String, asker: String) -> bool:
	if status(state, faction, asker) != PEACE:
		return false
	for enemy in enemies_of(state, faction):
		if at_war(state, asker, enemy):
			return true
	return strength(state, asker) > strength(state, faction)


static func name_of(faction: String) -> String:
	return Content.factions().get(faction, {}).get("name", faction.capitalize())


static func _others_with(state: RefCounted, faction: String, wanted: String) -> Array[String]:
	var result: Array[String] = []
	for key in state.relations:
		if state.relations[key]["status"] != wanted:
			continue
		var pair: PackedStringArray = key.split("|")
		if pair[0] == faction:
			result.append(pair[1])
		elif pair[1] == faction:
			result.append(pair[0])
	result.sort()
	return result


static func _set_status(state: RefCounted, a: String, b: String, new_status: String) -> void:
	if new_status == PEACE:
		state.relations.erase(_key(a, b))
	else:
		state.relations[_key(a, b)] = {"status": new_status, "since": state.turn}


static func _sieges_without(state: RefCounted, a: String, b: String) -> Dictionary:
	var kept := {}
	for region in state.sieges:
		var owner: String = state.map.regions[region]["owner"]
		var by: String = state.sieges[region]["by"]
		if not ((owner == a and by == b) or (owner == b and by == a)):
			kept[region] = state.sieges[region]
	return kept


static func _key(a: String, b: String) -> String:
	return "%s|%s" % [a, b] if a < b else "%s|%s" % [b, a]
