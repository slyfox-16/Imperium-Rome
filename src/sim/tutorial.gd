extends RefCounted
## The advisor: a short list of first steps for the player, each with a
## condition that shows it has been taken.
##
## `state.world["tutorial"]` holds {"done": [step ids], "off": bool}. A game
## without that entry has no advisor.

const Content := preload("res://src/sim/content.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Trees := preload("res://src/sim/trees.gd")

const FILE := "res://data/tutorial.json"


static func steps() -> Array:
	return Content.load_json(FILE)


static func start(state: RefCounted) -> void:
	state.world["tutorial"] = {"done": [], "off": false}


static func is_on(state: RefCounted) -> bool:
	return state.world.has("tutorial") and not bool(state.world["tutorial"].get("off", false))


## Hides the advisor for the rest of the game, or brings it back.
static func set_off(state: RefCounted, off: bool) -> void:
	if state.world.has("tutorial"):
		state.world["tutorial"]["off"] = off


## The first step the player has not taken yet, or {} when the advisor is
## off or has nothing left to say.
static func current(state: RefCounted) -> Dictionary:
	if not is_on(state):
		return {}
	for step in steps():
		if not state.world["tutorial"]["done"].has(step["id"]) and not is_met(state, step["when"]):
			return step
	return {}


## How many steps are behind the player, for "step 3 of 10".
static func taken(state: RefCounted) -> int:
	var step := current(state)
	if step.is_empty():
		return steps().size()
	for index in steps().size():
		if steps()[index]["id"] == step["id"]:
			return index
	return 0


## Remembers the steps already taken, so that one does not come back when
## its condition stops holding (an emptied build queue, a peace).
static func end_turn(state: RefCounted) -> void:
	if not state.world.has("tutorial"):
		return
	var done: Array = state.world["tutorial"]["done"]
	for step in steps():
		if done.has(step["id"]):
			continue
		if not is_met(state, step["when"]):
			break
		done.append(step["id"])


static func is_met(state: RefCounted, when: Dictionary) -> bool:
	var me: String = state.player
	var value := int(when.get("value", 0))
	match str(when["type"]):
		"research_chosen":
			for tree in Trees.TREES:
				var mine := Trees.progress(state, me, tree)
				if mine["current"] == "" and mine["done"].is_empty():
					return false
			return true
		"queue_used":
			for id in state.cities:
				var city: Dictionary = state.cities[id]
				if city["owner"] == me and (not city["queue"].is_empty() or not city["districts"].is_empty()):
					return true
			return state.turn > 1 and _units(state, me) > 4
		"turn_at_least":
			return state.turn >= value
		"districts_at_least":
			var districts := 0
			for id in state.cities:
				if state.cities[id]["owner"] == me:
					districts += state.cities[id]["districts"].size()
			return districts >= value
		"patron_chosen":
			return not state.realm.get(me, {}).get("patrons", []).is_empty()
		"units_at_least":
			return _units(state, me) >= value
		"any_agreement":
			if not Diplomacy.allies_of(state, me).is_empty() or not Diplomacy.enemies_of(state, me).is_empty():
				return true
			for key in state.world.get("treaties", {}):
				if str(key).split("|").has(me) and state.world["treaties"][key].has("trade"):
					return true
			for faction in state.world.get("guarantees", {}):
				if state.world["guarantees"][faction].has(me):
					return true
			return false
		"been_at_war":
			return not Diplomacy.enemies_of(state, me).is_empty()
		"cities_at_least":
			var cities := 0
			for id in state.cities:
				if state.cities[id]["owner"] == me:
					cities += 1
			return cities >= value
	return false


static func _units(state: RefCounted, faction: String) -> int:
	var units := 0
	for id in state.stacks:
		if state.stacks[id]["owner"] == faction:
			units += state.stacks[id]["units"].size()
	return units
