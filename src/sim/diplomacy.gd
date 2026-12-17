extends RefCounted
## Relations between factions: peace, war and alliance.
##
## `GameState.relations` holds one entry per pair of factions that is not
## simply at peace: "a|b" (names in order) -> {status, since}, where `since`
## is the turn the status began. A war also keeps `taken`: the cities each
## side has captured from the other.
##
## Agreements that sit on top of the status live in `state.world`:
## "treaties" ("a|b" -> {trade, truce_until, demanded}) and "guarantees"
## (protected faction -> list of guarantors). Each faction's reputation is
## in its realm. The offers themselves are in `treaties.gd`.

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


## Standing of a faction's word, from -100 to 50. It falls when the faction
## breaks a treaty and mends slowly.
static func reputation(state: RefCounted, faction: String) -> int:
	return int(state.realm.get(faction, {}).get("reputation", 0))


static func change_reputation(state: RefCounted, faction: String, amount: int) -> void:
	state.realm_of(faction)["reputation"] = clampi(reputation(state, faction) + amount, -100, 50)


## The agreements between two factions; empty when there are none.
static func treaty(state: RefCounted, a: String, b: String) -> Dictionary:
	return state.world.get("treaties", {}).get(_key(a, b), {})


## The same entry, created when missing, for writing.
static func treaty_for(state: RefCounted, a: String, b: String) -> Dictionary:
	if not state.world.has("treaties"):
		state.world["treaties"] = {}
	if not state.world["treaties"].has(_key(a, b)):
		state.world["treaties"][_key(a, b)] = {}
	return state.world["treaties"][_key(a, b)]


static func has_trade(state: RefCounted, a: String, b: String) -> bool:
	return treaty(state, a, b).has("trade")


## Turns of truce left between two factions after their last peace.
static func truce_left(state: RefCounted, a: String, b: String) -> int:
	return maxi(0, int(treaty(state, a, b).get("truce_until", 0)) - state.turn)


## The factions that have promised to defend `faction`.
static func guarantors_of(state: RefCounted, faction: String) -> Array:
	return state.world.get("guarantees", {}).get(faction, [])


## What declaring war on `target` would break: a list of
## {what, reputation}. Empty when the war breaks no promise.
static func breaches(state: RefCounted, attacker: String, target: String) -> Array:
	var result: Array = []
	if truce_left(state, attacker, target) > 0:
		result.append({"what": "the truce", "reputation": Content.rule("reputation_broken_truce")})
	if has_trade(state, attacker, target):
		result.append({"what": "the trade agreement", "reputation": Content.rule("reputation_broken_trade")})
	if guarantors_of(state, target).has(attacker):
		result.append({"what": "its guarantee", "link": "of", "reputation": Content.rule("reputation_broken_guarantee")})
	return result


## Starts a war. The allies of the attacked faction join it, unless they are
## also allies of the attacker, and so do the factions that guaranteed it.
## A war that breaks a truce, a trade agreement or the attacker's own
## guarantee costs the attacker reputation. Returns {ok, error}.
static func declare_war(state: RefCounted, attacker: String, target: String) -> Dictionary:
	if attacker == target:
		return {"ok": false, "error": "cannot fight yourself"}
	match status(state, attacker, target):
		WAR:
			return {"ok": false, "error": "already at war"}
		ALLIANCE:
			return {"ok": false, "error": "end the alliance first"}
	for breach in breaches(state, attacker, target):
		change_reputation(state, attacker, -int(breach["reputation"]))
		state.add_log("%s broke %s %s %s." % [name_of(attacker), breach["what"], breach.get("link", "with"), name_of(target)])
	_end_agreements(state, attacker, target)
	_set_status(state, attacker, target, WAR)
	state.add_log("%s declared war on %s." % [name_of(attacker), name_of(target)])
	for ally in allies_of(state, target):
		if ally != attacker and status(state, ally, attacker) == PEACE:
			_end_agreements(state, ally, attacker)
			_set_status(state, ally, attacker, WAR)
			state.add_log("%s joined the war against %s." % [name_of(ally), name_of(attacker)])
	for guarantor in guarantors_of(state, target).duplicate():
		if guarantor != attacker and status(state, guarantor, attacker) == PEACE:
			_end_agreements(state, guarantor, attacker)
			_set_status(state, guarantor, attacker, WAR)
			change_reputation(state, guarantor, Content.rule("reputation_kept_guarantee"))
			state.add_log("%s kept its guarantee of %s and went to war with %s." % [name_of(guarantor), name_of(target), name_of(attacker)])
	return {"ok": true, "error": ""}


## Counts a city taken in the war between two factions.
static func record_capture(state: RefCounted, by: String, from: String) -> void:
	if not at_war(state, by, from):
		return
	var war: Dictionary = state.relations[_key(by, from)]
	if not war.has("taken"):
		war["taken"] = {}
	war["taken"][by] = int(war["taken"].get(by, 0)) + 1


## Cities `a` has taken from `b` in their present war, less those it lost.
static func war_score(state: RefCounted, a: String, b: String) -> int:
	var taken: Dictionary = state.relations.get(_key(a, b), {}).get("taken", {})
	return int(taken.get(a, 0)) - int(taken.get(b, 0))


## Ends a war by agreement.
static func make_peace(state: RefCounted, a: String, b: String) -> Dictionary:
	if status(state, a, b) != WAR:
		return {"ok": false, "error": "not at war"}
	_set_status(state, a, b, PEACE)
	treaty_for(state, a, b)["truce_until"] = state.turn + Content.rule("truce_turns")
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
## share an enemy, or when the asker is the stronger of the two. Nobody
## allies with a faction known for breaking its word.
static func accepts_alliance(state: RefCounted, faction: String, asker: String) -> bool:
	if status(state, faction, asker) != PEACE:
		return false
	if reputation(state, asker) < Content.rule("reputation_needed_for_treaties"):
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


# War ends trade between the two and any guarantee one gave the other.
static func _end_agreements(state: RefCounted, a: String, b: String) -> void:
	if state.world.has("treaties") and state.world["treaties"].has(_key(a, b)):
		state.world["treaties"][_key(a, b)].erase("trade")
		state.world["treaties"][_key(a, b)].erase("truce_until")
	for pair in [[a, b], [b, a]]:
		var list: Array = guarantors_of(state, pair[0])
		if list.has(pair[1]):
			list.erase(pair[1])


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
