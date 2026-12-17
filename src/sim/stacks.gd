extends RefCounted
## Rules for stacks: groups of units that share a hex under one general.
##
## A hex holds at most one stack, and a stack holds at most `stack_cap` units
## plus an optional general. Splitting a stack means moving some of its units
## to another hex; merging means moving onto a friendly stack.
##
## Stacks are plain dictionaries stored in `GameState.stacks` by id:
##   {id, owner, hex: Vector2i, general: String,
##    units: [{type, health, moves_left, supplies, home}]}
## `home` is the id of the city that raised the unit, or -1.
## An empty `general` means the stack has none.

const Hex := preload("res://src/sim/hex.gd")
const Content := preload("res://src/sim/content.gd")
const Pathfinder := preload("res://src/sim/pathfinder.gd")
const Fog := preload("res://src/sim/fog.gd")
const Population := preload("res://src/sim/population.gd")
const Trees := preload("res://src/sim/trees.gd")


## Adds a stack and returns its id, or -1 when the hex cannot take it.
static func create(state: RefCounted, owner: String, hex: Vector2i, unit_types: Array, general: String = "") -> int:
	if not state.map.is_land(hex) or at(state, hex) != -1:
		return -1
	if unit_types.is_empty() or unit_types.size() > Content.rule("stack_cap"):
		return -1
	var units: Array = []
	for type in unit_types:
		if not Content.units().has(type):
			return -1
		units.append(new_unit(type))
	var id: int = state.next_stack_id
	state.next_stack_id += 1
	state.stacks[id] = {"id": id, "owner": owner, "hex": hex, "general": general, "units": units}
	state.stack_index_ok = false
	Fog.update(state, owner)
	return id


## A fresh unit of a type from `data/units.json`.
static func new_unit(type: String) -> Dictionary:
	return {"type": type, "health": 100, "moves_left": int(Content.units()[type]["moves"]), "supplies": int(Content.units()[type].get("carries", Content.rule("supply_turns"))), "home": -1}


## Id of the stack on a hex, or -1.
static func at(state: RefCounted, hex: Vector2i) -> int:
	if not state.stack_index_ok or state.stack_index.size() != state.stacks.size():
		_index(state)
	var id: int = state.stack_index.get(hex, -1)
	if id != -1 and (not state.stacks.has(id) or state.stacks[id]["hex"] != hex):
		_index(state)
		id = state.stack_index.get(hex, -1)
	return id


static func _index(state: RefCounted) -> void:
	state.stack_index.clear()
	for id in state.stacks:
		state.stack_index[state.stacks[id]["hex"]] = id
	state.stack_index_ok = true


## Movement points the listed units can still spend together: the lowest
## among them.
static func moves_left(units: Array) -> int:
	if units.is_empty():
		return 0
	var lowest := 1 << 30
	for unit in units:
		lowest = mini(lowest, int(unit["moves_left"]))
	return lowest


## Percent added to the strength of every unit in the stack. A stack with no
## general fights at a penalty.
static func strength_modifier(stack: Dictionary) -> int:
	return 0 if stack["general"] != "" else Content.rule("no_general_strength_percent")


## Start of a turn: every unit gets its full movement back and recovers some
## health, more on land its faction owns than anywhere else. The garrison of
## a besieged settlement recovers nothing, and neither do its besiegers or
## units that have run out of supplies or of pay. In winter every unit has
## `winter_move_penalty` fewer movement points. Recovered health is men
## drawn from the unit's class in its home city, and stops when that runs dry.
static func refresh_moves(state: RefCounted) -> void:
	var slowed: int = Content.rule("winter_move_penalty") if state.season() == "winter" else 0
	var ids: Array = state.stacks.keys()
	ids.sort()
	var learned := {}
	for id in ids:
		var stack: Dictionary = state.stacks[id]
		if not learned.has(stack["owner"]):
			learned[stack["owner"]] = {"heal": Trees.bonus(state, stack["owner"], "heal"), "sea_moves": Trees.bonus(state, stack["owner"], "sea_moves"), "moves_at_home": Trees.bonus(state, stack["owner"], "moves_at_home")}
		var known: Dictionary = learned[stack["owner"]]
		var at_home: bool = state.map.owner_at(stack["hex"]) == stack["owner"]
		var heal := Content.rule("heal_at_home") if at_home else Content.rule("heal_abroad")
		var region: String = state.map.region_at(stack["hex"])
		if state.sieges.has(region) and state.map.regions[region]["settlement"] == stack["hex"] and state.sieges[region]["by"] != stack["owner"]:
			heal = 0
		if bool(state.realm.get(stack["owner"], {}).get("unpaid", false)):
			heal = 0
		for id_of_region in state.sieges:
			if state.sieges[id_of_region]["by"] == stack["owner"] and Hex.distance(stack["hex"], state.map.regions[id_of_region]["settlement"]) == 1:
				heal = 0
		var afloat: bool = not state.map.is_land(stack["hex"])
		if afloat:
			heal = 0
		elif heal > 0:
			heal += int(known["heal"])
		# What its owner has learned: faster ships, and roads at home.
		var sea_moves: int = Content.rule("sea_moves") + int(known["sea_moves"]) if afloat else 0
		var road := int(known["moves_at_home"]) if at_home and not afloat else 0
		for unit in stack["units"]:
			unit["moves_left"] = sea_moves if afloat else maxi(1, int(Content.units()[unit["type"]]["moves"]) - slowed + road)
			if int(unit.get("supplies", 1)) > 0 or Content.units()[unit["type"]].has("carries"):
				unit["health"] = int(unit["health"]) + Population.replace_losses(state, stack["owner"], unit, heal)


## Moves a stack, or part of it, toward `destination` along the cheapest
## route, as far as its movement points allow.
##
## `unit_indices` picks the units that go; empty means all of them. Moving
## only some units splits the stack. `take_general` decides whether the
## general goes with a partial move; when every unit moves, the general always
## goes. Ending on a friendly stack merges into it.
##
## A step is allowed when the units can pay for it. Units that have not moved
## this turn may always take one step, whatever it costs.
##
## Returns {ok, error, stack_id, hex, arrived}: the id and hex of the stack
## the units are in afterwards, and whether they reached the destination.
##
## `search_limit` caps how many hexes the route search may look at; the
## computer players use it so that a hopeless march costs little time.
static func move(state: RefCounted, stack_id: int, destination: Vector2i, unit_indices: Array = [], take_general: bool = true, search_limit: int = 0) -> Dictionary:
	if not state.stacks.has(stack_id):
		return _fail("no such stack")
	var stack: Dictionary = state.stacks[stack_id]
	var origin: Vector2i = stack["hex"]
	var all_units: Array = stack["units"]

	var indices: Array = []
	for value in unit_indices:
		var index := int(value)
		if index < 0 or index >= all_units.size() or indices.has(index):
			return _fail("bad unit selection")
		indices.append(index)
	if indices.is_empty():
		indices = range(all_units.size())
	var whole := indices.size() == all_units.size()
	var with_general: bool = stack["general"] != "" and (whole or take_general)
	var moving: Array = []
	for index in indices:
		moving.append(all_units[index])
	if moving.is_empty():
		return _fail("nothing to move")
	if destination == origin:
		return _fail("already there")

	var blocked := {}
	for id in state.stacks:
		if state.stacks[id]["owner"] != stack["owner"]:
			blocked[state.stacks[id]["hex"]] = true
	if blocked.has(destination):
		return _fail("enemy stack in the way")
	var budget := moves_left(moving)
	var path: Array[Vector2i] = []
	var from_water: bool = not state.map.is_land(origin)
	var to_water: bool = state.map.has(destination) and not state.map.is_land(destination)
	if from_water and to_water:
		path = Pathfinder.find_sea_path(state.map, origin, destination, blocked)
	elif from_water or to_water:
		# Going aboard and going ashore are one step each, and take the
		# rest of the turn.
		if Hex.distance(origin, destination) != 1:
			return _fail("sail next to the shore first" if from_water else "march to the shore and embark onto the water next to the army")
		if to_water and state.season() == "winter":
			return _fail("no fleet puts to sea in winter")
		if budget <= 0:
			return _fail("not enough movement")
		path = [origin, destination]
	else:
		path = Pathfinder.find_path(state.map, origin, destination, blocked, search_limit)["path"]
	if path.is_empty():
		return _fail("no route")

	# How far along the path the units can pay to go.
	var fresh := _is_fresh(moving)
	var spent := 0
	var reach := 0
	for i in range(1, path.size()):
		var cost: int = _step_cost(state, path[i - 1], path[i], budget)
		if spent + cost > budget:
			if i == 1 and fresh:
				spent = budget
				reach = 1
			break
		spent += cost
		reach = i
	# The units cannot stop on a friendly stack they may not merge with.
	while reach > 0 and not _can_stop(state, path[reach], moving.size(), with_general):
		reach -= 1
		spent = _path_cost(state, path, reach)
	if reach == 0:
		var stuck := path.size() > 1 and at(state, path[1]) != -1
		return _fail("stack would be too large" if stuck else "not enough movement")

	for unit in moving:
		unit["moves_left"] = maxi(0, int(unit["moves_left"]) - spent)
	var general: String = stack["general"] if with_general else ""
	if whole:
		state.stacks.erase(stack_id)
		state.stack_index_ok = false
	else:
		indices.sort()
		indices.reverse()
		for index in indices:
			all_units.remove_at(index)
		if with_general:
			stack["general"] = ""

	var stop: Vector2i = path[reach]
	var target_id := at(state, stop)
	if target_id != -1:
		var target: Dictionary = state.stacks[target_id]
		target["units"].append_array(moving)
		if general != "":
			target["general"] = general
	elif whole:
		target_id = stack_id
		stack["hex"] = stop
		state.stacks[stack_id] = stack
		state.stack_index_ok = false
	else:
		target_id = state.next_stack_id
		state.next_stack_id += 1
		state.stack_index_ok = false
		state.stacks[target_id] = {
			"id": target_id, "owner": stack["owner"], "hex": stop,
			"general": general, "units": moving,
		}
	Fog.update(state, stack["owner"])
	return {"ok": true, "error": "", "stack_id": target_id, "hex": stop, "arrived": stop == destination}


static func _fail(error: String) -> Dictionary:
	return {"ok": false, "error": error, "stack_id": -1, "hex": Vector2i.ZERO, "arrived": false}


static func _is_fresh(moving: Array) -> bool:
	for unit in moving:
		if int(unit["moves_left"]) < int(Content.units()[unit["type"]]["moves"]) - Content.rule("winter_move_penalty"):
			return false
	return true


static func _path_cost(state: RefCounted, path: Array[Vector2i], steps: int) -> int:
	var total := 0
	for i in range(1, steps + 1):
		total += _step_cost(state, path[i - 1], path[i], 0)
	return total


## Whether a stack is aboard ship: it stands on water.
static func is_at_sea(state: RefCounted, stack: Dictionary) -> bool:
	return not state.map.is_land(stack["hex"])


# What a step costs: the terrain's cost on land, 1 from water to water, and
# everything the units have left (`all_moves`) to go aboard or ashore.
static func _step_cost(state: RefCounted, from: Vector2i, to: Vector2i, all_moves: int) -> int:
	var from_land: bool = state.map.is_land(from)
	var to_land: bool = state.map.is_land(to)
	if from_land and to_land:
		return state.map.move_cost(from, to)
	if not from_land and not to_land:
		return 1
	return maxi(1, all_moves)


static func _can_stop(state: RefCounted, hex: Vector2i, unit_count: int, with_general: bool) -> bool:
	var other := at(state, hex)
	if other == -1:
		return true
	var target: Dictionary = state.stacks[other]
	if target["units"].size() + unit_count > Content.rule("stack_cap"):
		return false
	return not (with_general and target["general"] != "")
