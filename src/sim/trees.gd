extends RefCounted
## The tech tree, advanced by science, and the culture tree, advanced by
## culture. Their nodes are content in `data/tech_tree.json` and
## `data/culture_tree.json`.
##
## `GameState.research` holds each faction's progress:
##   {faction: {"tech": {current, done, boosted}, "culture": {...},
##              "counters": {event: count}}}
## Science and culture pile up in the faction's stockpile; at the end of a
## turn a faction that can pay for the node it is working on completes it.

const Content := preload("res://src/sim/content.gd")

const TREES: Array[String] = ["tech", "culture"]
const YIELD_OF := {"tech": "science", "culture": "culture"}
const FILES := {"tech": "res://data/tech_tree.json", "culture": "res://data/culture_tree.json"}


## The nodes of a tree by id.
static func nodes(tree: String) -> Dictionary:
	return Content.load_json(FILES[tree])


## A faction's progress in one tree: {current, done, boosted}.
static func progress(state: RefCounted, faction: String, tree: String) -> Dictionary:
	return _research(state, faction)[tree]


static func is_done(state: RefCounted, faction: String, tree: String, node: String) -> bool:
	return progress(state, faction, tree)["done"].has(node)


## Nodes a faction could start now: not done, with every requirement done.
static func available(state: RefCounted, faction: String, tree: String) -> Array[String]:
	var done: Array = progress(state, faction, tree)["done"]
	var result: Array[String] = []
	var all := nodes(tree)
	for id in all:
		if done.has(id):
			continue
		var ready := true
		for needed in all[id]["requires"]:
			ready = ready and done.has(needed)
		if ready:
			result.append(id)
	return result


## What a node costs a faction: half once its boost has been earned.
static func cost(state: RefCounted, faction: String, tree: String, node: String) -> int:
	var full := int(nodes(tree)[node]["cost"])
	@warning_ignore("integer_division")
	return full / 2 if progress(state, faction, tree)["boosted"].has(node) else full


## Sets the node a faction works on. Returns {ok, error}.
static func choose(state: RefCounted, faction: String, tree: String, node: String) -> Dictionary:
	if not TREES.has(tree) or not nodes(tree).has(node):
		return {"ok": false, "error": "unknown node"}
	if is_done(state, faction, tree, node):
		return {"ok": false, "error": "already known"}
	if not available(state, faction, tree).has(node):
		return {"ok": false, "error": "requirements not met"}
	progress(state, faction, tree)["current"] = node
	return {"ok": true, "error": ""}


## Whether a faction may build a unit, building or district. Anything that
## no node unlocks is open from the start.
static func is_unlocked(state: RefCounted, faction: String, kind: String, id: String) -> bool:
	return locked_by(state, faction, kind, id) == ""


## Name of the node a faction still needs for an item, or "".
static func locked_by(state: RefCounted, faction: String, kind: String, id: String) -> String:
	for tree in TREES:
		var all := nodes(tree)
		for node in all:
			if all[node].get("unlocks", {}).get(kind, []).has(id) and not is_done(state, faction, tree, node):
				return all[node]["name"]
	return ""


## Yields that a faction's finished nodes add to each of its cities, as a
## list of {label, yields} with partial yield dictionaries.
static func city_bonuses(state: RefCounted, faction: String) -> Array:
	var result: Array = []
	if not state.research.has(faction):
		return result
	for tree in TREES:
		var all := nodes(tree)
		for node in progress(state, faction, tree)["done"]:
			if all[node].has("city_yields"):
				result.append({"label": all[node]["name"], "yields": all[node]["city_yields"]})
	return result


## Sum of a named bonus over a faction's finished nodes, such as "sea_moves".
## A node's "bonus" dictionary holds these; other rules ask for them here.
static func bonus(state: RefCounted, faction: String, key: String) -> int:
	if not state.research.has(faction):
		return 0
	var total := 0
	for tree in TREES:
		var all := nodes(tree)
		for node in state.research[faction][tree]["done"]:
			total += int(all.get(node, {}).get("bonus", {}).get(key, 0))
	return total


## Counts a deed toward boosts, such as "battle_won". A node whose boost
## asks for that deed that many times becomes half price.
static func record(state: RefCounted, faction: String, event: String, amount: int = 1) -> void:
	var counters: Dictionary = _research(state, faction)["counters"]
	_update_boosts(state, faction, event, int(counters.get(event, 0)) + amount)


## Like record(), for deeds that are a level reached rather than a count,
## such as "population".
static func record_level(state: RefCounted, faction: String, event: String, level: int) -> void:
	var counters: Dictionary = _research(state, faction)["counters"]
	_update_boosts(state, faction, event, maxi(level, int(counters.get(event, 0))))


## End of turn for every faction with a stockpile: completes the node each
## is working on if it can pay for it.
static func end_turn(state: RefCounted) -> void:
	var factions: Array = state.stockpiles.keys()
	factions.sort()
	for faction in factions:
		for tree in TREES:
			var mine := progress(state, faction, tree)
			var node: String = mine["current"]
			if node == "":
				continue
			var price := cost(state, faction, tree, node)
			var pool: String = YIELD_OF[tree]
			if state.stockpiles[faction][pool] < price:
				continue
			state.stockpiles[faction][pool] -= price
			mine["done"].append(node)
			mine["current"] = ""
			if faction == state.player:
				state.add_log("%s: %s is complete." % ["Technology" if tree == "tech" else "Culture", nodes(tree)[node]["name"]])


static func _update_boosts(state: RefCounted, faction: String, event: String, value: int) -> void:
	var research := _research(state, faction)
	research["counters"][event] = value
	for tree in TREES:
		var all := nodes(tree)
		var mine: Dictionary = research[tree]
		for node in all:
			var boost: Dictionary = all[node]["boost"]
			if boost["event"] != event or value < int(boost["count"]):
				continue
			if mine["done"].has(node) or mine["boosted"].has(node):
				continue
			mine["boosted"].append(node)
			if faction == state.player:
				state.add_log("%s now costs half: %s." % [all[node]["name"], str(boost["text"]).to_lower()])


static func _research(state: RefCounted, faction: String) -> Dictionary:
	if not state.research.has(faction):
		state.research[faction] = {
			"tech": {"current": "", "done": [], "boosted": []},
			"culture": {"current": "", "done": [], "boosted": []},
			"counters": {},
		}
	return state.research[faction]
