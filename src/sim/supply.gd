extends RefCounted
## Supply: what an army eats away from home.
##
## Every unit carries supplies for `supply_turns` turns, and a baggage train
## carries more for the whole stack. A stack near land its
## faction holds is fed from there and refills. Elsewhere it lives off the
## hex it stands on, which feeds only so many units, and fewer in winter; a
## stack too large for the land eats its supplies. Units with none left lose
## health every turn and do not recover.

const Hex := preload("res://src/sim/hex.gd")
const Content := preload("res://src/sim/content.gd")


## Supplies a fresh unit of this type holds: `supply_turns`, or what a
## baggage train carries.
static func full(type: String) -> int:
	return int(Content.units()[type].get("carries", Content.rule("supply_turns")))


static func is_train(unit: Dictionary) -> bool:
	return Content.units()[unit["type"]].has("carries")


## Turns a stack can go on eating its supplies: what its baggage trains
## carry, plus the lowest among its other units.
static func supplies_of(stack: Dictionary) -> int:
	var lowest := -1
	var carried := 0
	for unit in stack["units"]:
		var left := int(unit.get("supplies", full(unit["type"])))
		if is_train(unit):
			carried += left
		elif lowest == -1 or left < lowest:
			lowest = left
	return carried + maxi(lowest, 0)


## True when a hex its faction holds lies within `supply_range` of the stack.
static func in_supply(state: RefCounted, stack: Dictionary) -> bool:
	for hex in Hex.in_range(stack["hex"], Content.rule("supply_range")):
		if state.map.owner_at(hex) == stack["owner"]:
			return true
	return false


## Units a hex can feed by foraging this season.
static func forage_capacity(state: RefCounted, hex: Vector2i) -> int:
	var terrain: String = state.map.terrain_at(hex)
	# Nothing to forage aboard ship.
	if terrain == "" or not state.map.is_land(hex):
		return 0
	var food := int(Content.terrain()[terrain]["yields"].get("food", 0))
	var units: int = food * Content.rule("forage_units_per_food")
	if state.season() == "winter":
		@warning_ignore("integer_division")
		units = units * Content.rule("winter_forage_percent") / 100
	return units


## What a stack lives on this turn: "home", "forage" or "supplies".
static func source(state: RefCounted, stack: Dictionary) -> String:
	if in_supply(state, stack):
		return "home"
	if stack["units"].size() <= forage_capacity(state, stack["hex"]):
		return "forage"
	return "supplies"


## One turn of eating for every stack.
static func end_turn(state: RefCounted) -> void:
	var ids: Array = state.stacks.keys()
	ids.sort()
	for id in ids:
		var stack: Dictionary = state.stacks[id]
		match source(state, stack):
			"home":
				for unit in stack["units"]:
					unit["supplies"] = full(unit["type"])
			"supplies":
				var before := supplies_of(stack)
				# A baggage train feeds the whole stack for a turn.
				var fed_by_train := false
				for unit in stack["units"]:
					if not fed_by_train and is_train(unit) and int(unit.get("supplies", 0)) > 0:
						unit["supplies"] = int(unit["supplies"]) - 1
						fed_by_train = true
				if fed_by_train:
					continue
				var survivors: Array = []
				for unit in stack["units"]:
					var left := int(unit.get("supplies", full(unit["type"])))
					if is_train(unit):
						pass
					elif left > 0:
						unit["supplies"] = left - 1
					else:
						unit["supplies"] = 0
						unit["health"] = int(unit["health"]) - Content.rule("supply_attrition")
					if unit["health"] > 0:
						survivors.append(unit)
				stack["units"] = survivors
				if survivors.is_empty():
					state.stacks.erase(id)
					state.stack_index_ok = false
					state.add_log("An army of %s starved." % str(Content.factions().get(stack["owner"], {}).get("name", stack["owner"])))
				elif before == 1 and stack["owner"] == state.player:
					state.add_log("One of your armies has run out of supplies.")
