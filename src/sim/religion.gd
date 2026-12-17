extends RefCounted
## Religion: patron gods, their favor and what it grants.
##
## A faction's realm data holds "patrons" (ids from `data/deities.json`, at
## most `patron_slots`), "favor" (deity id -> 0..favor_max) and "omen_until"
## (the turn an ill omen ends). The favor its cities yield each turn is
## shared among the patrons. A god who is no longer a patron loses favor,
## and losing a god's first tier brings an ill omen.

const Content := preload("res://src/sim/content.gd")

const FILE := "res://data/deities.json"


static func deities() -> Dictionary:
	return Content.load_json(FILE)


static func patrons_of(state: RefCounted, faction: String) -> Array:
	return state.realm.get(faction, {}).get("patrons", [])


static func favor_of(state: RefCounted, faction: String, deity: String) -> int:
	return int(state.realm.get(faction, {}).get("favor", {}).get(deity, 0))


## Tiers of a god's favor a faction has reached: 0, 1 or 2.
static func tier_of(state: RefCounted, faction: String, deity: String) -> int:
	var reached := 0
	for tier in deities()[deity]["tiers"]:
		if favor_of(state, faction, deity) >= int(tier["favor"]):
			reached += 1
	return reached


## Makes a god a patron, or stops. Returns {ok, error}.
static func set_patron(state: RefCounted, faction: String, deity: String, on: bool) -> Dictionary:
	if not deities().has(deity):
		return {"ok": false, "error": "no such god"}
	var realm: Dictionary = state.realm_of(faction)
	var patrons: Array = realm.get("patrons", [])
	if on and patrons.has(deity):
		return {"ok": false, "error": "already a patron"}
	if on and patrons.size() >= Content.rule("patron_slots"):
		return {"ok": false, "error": "only %d patron gods at a time" % Content.rule("patron_slots")}
	if on:
		patrons.append(deity)
	else:
		patrons.erase(deity)
	realm["patrons"] = patrons
	return {"ok": true, "error": ""}


## Spends wealth on games and sacrifices: favor with every patron.
## Returns {ok, error}.
static func hold_festival(state: RefCounted, faction: String) -> Dictionary:
	var patrons := patrons_of(state, faction)
	if patrons.is_empty():
		return {"ok": false, "error": "choose a patron god first"}
	if int(state.stockpiles.get(faction, {}).get("wealth", 0)) < Content.rule("festival_cost"):
		return {"ok": false, "error": "needs %d wealth" % Content.rule("festival_cost")}
	state.stockpiles[faction]["wealth"] -= Content.rule("festival_cost")
	for deity in patrons:
		_add_favor(state, faction, deity, Content.rule("festival_favor"))
	state.add_log("%s held a festival for its gods." % str(Content.factions().get(faction, {}).get("name", faction)))
	return {"ok": true, "error": ""}


## What the gods grant every city of a faction: [{label, yields}], with the
## ill omen if one hangs over it.
static func city_bonuses(state: RefCounted, faction: String) -> Array:
	var result: Array = []
	var favor: Dictionary = state.realm.get(faction, {}).get("favor", {})
	var ids: Array = favor.keys()
	ids.sort()
	for deity in ids:
		var tier := tier_of(state, faction, deity)
		if tier > 0 and not deities()[deity]["tiers"][tier - 1]["yields"].is_empty():
			result.append({"label": "Favor of %s" % deities()[deity]["name"], "yields": deities()[deity]["tiers"][tier - 1]["yields"]})
	if int(state.realm.get(faction, {}).get("omen_until", 0)) > state.turn:
		result.append({"label": "Ill omens", "yields": {"public_order": Content.rule("omen_public_order")}})
	return result


## Percent the gods add to a faction's strength in battle.
static func strength_percent(state: RefCounted, faction: String) -> int:
	var total := 0
	var favor: Dictionary = state.realm.get(faction, {}).get("favor", {})
	for deity in favor:
		var tier := tier_of(state, faction, deity)
		if tier > 0:
			total += int(deities()[deity]["tiers"][tier - 1].get("strength_percent", 0))
	return total


## One turn: the favor piled up by the cities goes to the patrons, and gods
## who are patrons no longer are neglected.
static func end_turn(state: RefCounted) -> void:
	var factions: Array = state.realm.keys()
	factions.sort()
	for faction in factions:
		var realm: Dictionary = state.realm[faction]
		var patrons: Array = realm.get("patrons", [])
		if not patrons.is_empty() and state.stockpiles.has(faction):
			var pool: int = int(state.stockpiles[faction]["favor"])
			@warning_ignore("integer_division")
			var each: int = pool / patrons.size()
			if each > 0:
				for deity in patrons:
					_add_favor(state, faction, deity, each)
				state.stockpiles[faction]["favor"] = pool - each * patrons.size()
		var favor: Dictionary = realm.get("favor", {})
		var ids: Array = favor.keys()
		ids.sort()
		for deity in ids:
			if patrons.has(deity) or int(favor[deity]) <= 0:
				continue
			var before := tier_of(state, faction, deity)
			favor[deity] = maxi(0, int(favor[deity]) - Content.rule("favor_neglect"))
			if before > 0 and tier_of(state, faction, deity) == 0:
				realm["omen_until"] = state.turn + Content.rule("omen_turns")
				if faction == state.player:
					state.add_log("%s is neglected. Ill omens trouble the people." % deities()[deity]["name"])


static func _add_favor(state: RefCounted, faction: String, deity: String, amount: int) -> void:
	var realm: Dictionary = state.realm_of(faction)
	var favor: Dictionary = realm.get("favor", {})
	favor[deity] = mini(Content.rule("favor_max"), int(favor.get(deity, 0)) + amount)
	realm["favor"] = favor
