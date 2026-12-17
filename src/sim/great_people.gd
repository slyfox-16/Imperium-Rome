extends RefCounted
## Great people: named figures of history who serve their faction for a time.
##
## `data/great_people.json` gives each one a faction, a kind, the years he
## lived as a public figure, and what he does. A figure may appear in any
## turn between `from_year` and `to_year` and serves until `to_year`.
## `GameState.world["great_people"]` holds those who have appeared:
## id -> {owner, arrived, alive}. A campaign starts with that list empty;
## without the list no one appears.
##
## Statesmen, engineers and writers add yields to every city of the faction.
## A general is put at the head of a stack and adds his `strength_percent`
## to it, and his `defence_percent` when it is attacked.

const Content := preload("res://src/sim/content.gd")

const FILE := "res://data/great_people.json"


static func people() -> Dictionary:
	return Content.load_json(FILE)


## Ids of the living great people of a faction, in the order they arrived.
static func living(state: RefCounted, faction: String) -> Array:
	var result: Array = []
	var seen: Dictionary = state.world.get("great_people", {})
	for id in seen:
		if seen[id]["owner"] == faction and bool(seen[id]["alive"]):
			result.append(id)
	return result


## Yields the great people of a faction add to each of its cities:
## [{label, yields}].
static func city_bonuses(state: RefCounted, faction: String) -> Array:
	var result: Array = []
	for id in living(state, faction):
		var person: Dictionary = people()[id]
		if person.has("yields"):
			result.append({"label": person["name"], "yields": person["yields"]})
	return result


## The living great general who leads a stack, as his id, or "".
static func general_of(state: RefCounted, stack: Dictionary) -> String:
	for id in living(state, stack["owner"]):
		if people()[id]["kind"] == "general" and people()[id]["name"] == stack["general"]:
			return id
	return ""


## Puts a great general at the head of a stack of his faction. He leaves any
## stack he led before. Returns {ok, error}.
static func assign(state: RefCounted, id: String, stack_id: int) -> Dictionary:
	if not state.stacks.has(stack_id):
		return {"ok": false, "error": "no such army"}
	var stack: Dictionary = state.stacks[stack_id]
	if not living(state, stack["owner"]).has(id) or people()[id]["kind"] != "general":
		return {"ok": false, "error": "no such general"}
	var name: String = people()[id]["name"]
	for other in state.stacks:
		if state.stacks[other]["general"] == name:
			state.stacks[other]["general"] = ""
	stack["general"] = name
	return {"ok": true, "error": ""}


## One turn: figures whose time has come may appear, and those whose time is
## over die.
static func end_turn(state: RefCounted) -> void:
	if not state.world.has("great_people"):
		return
	var seen: Dictionary = state.world["great_people"]
	var ids: Array = people().keys()
	ids.sort()
	for id in ids:
		var person: Dictionary = people()[id]
		var owner: String = person["faction"]
		if seen.has(id):
			if bool(seen[id]["alive"]) and state.year > int(person["to_year"]):
				seen[id]["alive"] = false
				state.add_log("%s has died." % person["name"])
				for stack_id in state.stacks:
					if state.stacks[stack_id]["general"] == person["name"]:
						state.stacks[stack_id]["general"] = ""
			continue
		if state.year < int(person["from_year"]) or state.year > int(person["to_year"]) or not state.stockpiles.has(owner):
			continue
		if state.random_int(1, 100) > Content.rule("great_person_chance_percent"):
			continue
		seen[id] = {"owner": owner, "arrived": state.turn, "alive": true}
		state.add_log("%s comes to the fore: %s" % [person["name"], person["note"]])
		for key in person.get("arrival", {}):
			state.stockpiles[owner][key] += int(person["arrival"][key])
