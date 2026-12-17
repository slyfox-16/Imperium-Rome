extends RefCounted
## The computer players. Each faction that is not the human player takes its
## turn here: it decides on war and peace, fills its build queues, and moves
## its armies to defend, attack and besiege.
##
## Everything goes through the same commands a human uses, and every random
## choice comes from the game state, so whole games can be replayed in tests.

const Hex := preload("res://src/sim/hex.gd")
const Content := preload("res://src/sim/content.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Cities := preload("res://src/sim/cities.gd")
const Combat := preload("res://src/sim/combat.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Trees := preload("res://src/sim/trees.gd")

const UNIT_CHOICES: Array[String] = ["hoplites", "leves", "hoplites", "equites", "funditores"]


## Takes the turn of every faction except the human player.
static func run(state: RefCounted) -> void:
	for faction in Diplomacy.factions(state):
		if faction != state.player:
			run_faction(state, faction)


static func run_faction(state: RefCounted, faction: String) -> void:
	_decide_war_and_peace(state, faction)
	_choose_research(state, faction)
	_fill_queues(state, faction)
	_move_armies(state, faction)


static func _decide_war_and_peace(state: RefCounted, faction: String) -> void:
	var own := Diplomacy.strength(state, faction)
	var enemies := Diplomacy.enemies_of(state, faction)
	for enemy in enemies:
		# Computer factions settle among themselves; the human has to ask.
		var long_enough: bool = state.turn - Diplomacy.since(state, faction, enemy) >= Content.rule("ai_min_war_turns")
		if enemy != state.player and long_enough and own < Diplomacy.strength(state, enemy):
			Diplomacy.make_peace(state, faction, enemy)
	if not Diplomacy.enemies_of(state, faction).is_empty() or _settlements(state, faction).is_empty():
		return
	for neighbor in _neighbors(state, faction):
		if Diplomacy.status(state, faction, neighbor) != Diplomacy.PEACE:
			continue
		if own * 100 < Diplomacy.strength(state, neighbor) * Content.rule("ai_war_strength_percent"):
			continue
		if neighbor == state.player and state.turn <= Content.rule("ai_player_grace_turns"):
			continue
		if state.random_int(1, 100) <= Content.rule("ai_war_chance_percent"):
			Diplomacy.declare_war(state, faction, neighbor)
			return


# Works on the cheapest node open to it in each tree.
static func _choose_research(state: RefCounted, faction: String) -> void:
	for tree in Trees.TREES:
		if Trees.progress(state, faction, tree)["current"] != "":
			continue
		var options: Array = []
		for node in Trees.available(state, faction, tree):
			options.append([Trees.cost(state, faction, tree, node), node])
		options.sort()
		if not options.is_empty():
			Trees.choose(state, faction, tree, options[0][1])


static func _fill_queues(state: RefCounted, faction: String) -> void:
	var at_war := not Diplomacy.enemies_of(state, faction).is_empty()
	var wanted := Content.rule("ai_units_at_war") if at_war else Content.rule("ai_units_at_peace")
	var units := 0
	for id in state.stacks:
		if state.stacks[id]["owner"] == faction:
			units += state.stacks[id]["units"].size()
	var city_ids: Array = state.cities.keys()
	city_ids.sort()
	for city_id in city_ids:
		var city: Dictionary = state.cities[city_id]
		if city["owner"] != faction or not city["queue"].is_empty():
			continue
		if units < wanted:
			# Starts at a random unit type and takes the first one it may build.
			var first: int = state.random_int(0, UNIT_CHOICES.size() - 1)
			for step in UNIT_CHOICES.size():
				var pick: String = UNIT_CHOICES[(first + step) % UNIT_CHOICES.size()]
				if Cities.enqueue(state, city_id, {"kind": "unit", "id": pick})["ok"]:
					units += 1
					break
		elif not _queue_improvement(state, city_id, city):
			pass


# Queues the first district or building the city can still take.
static func _queue_improvement(state: RefCounted, city_id: int, city: Dictionary) -> bool:
	for district in Content.districts():
		if city["districts"].has(district):
			continue
		for hex in Hex.in_range(city["hex"], Content.rule("city_reach")):
			if Cities.enqueue(state, city_id, {"kind": "district", "id": district, "hex": hex})["ok"]:
				return true
	for building in Content.buildings():
		if Cities.enqueue(state, city_id, {"kind": "building", "id": building})["ok"]:
			return true
	return false


static func _move_armies(state: RefCounted, faction: String) -> void:
	var homes := _settlements(state, faction)
	var enemies := Diplomacy.enemies_of(state, faction)
	var stack_ids: Array = []
	var largest := -1
	for id in state.stacks:
		if state.stacks[id]["owner"] == faction:
			stack_ids.append(id)
	stack_ids.sort()
	for id in stack_ids:
		if largest == -1 or state.stacks[id]["units"].size() > state.stacks[largest]["units"].size():
			largest = id
	for id in stack_ids:
		if not state.stacks.has(id):
			continue
		var stack: Dictionary = state.stacks[id]
		var target := _target_for(state, stack, id == largest, homes, enemies)
		if target == stack["hex"]:
			continue
		var enemy_id := Stacks.at(state, target)
		if enemy_id != -1 and Diplomacy.at_war(state, faction, state.stacks[enemy_id]["owner"]):
			Combat.attack(state, id, target)
		else:
			Stacks.move(state, id, target)


# Where a stack should head this turn: at an enemy near home, at the nearest
# enemy it can beat or the nearest enemy settlement if it is the field army,
# and otherwise back to the nearest settlement of its own.
static func _target_for(state: RefCounted, stack: Dictionary, is_field_army: bool, homes: Array[Vector2i], enemies: Array[String]) -> Vector2i:
	var here: Vector2i = stack["hex"]
	var best := here
	var best_distance := 1 << 30
	for id in state.stacks:
		var other: Dictionary = state.stacks[id]
		if not enemies.has(other["owner"]):
			continue
		var near_home := false
		for home in homes:
			near_home = near_home or Hex.distance(home, other["hex"]) <= Content.rule("ai_threat_range")
		if not near_home and not is_field_army:
			continue
		var odds := Combat.modifiers(state, stack, other)
		if Combat.power(stack, "attacker", odds) < Combat.power(other, "defender", odds):
			continue
		var distance := Hex.distance(here, other["hex"])
		if distance < best_distance:
			best = other["hex"]
			best_distance = distance
	if best != here:
		return best
	if is_field_army and stack["units"].size() >= Content.rule("ai_field_army_min_units"):
		var region_ids: Array = state.map.regions.keys()
		region_ids.sort()
		for region_id in region_ids:
			var region: Dictionary = state.map.regions[region_id]
			if not enemies.has(region["owner"]):
				continue
			var holder := Stacks.at(state, region["settlement"])
			if holder != -1 and state.stacks[holder]["owner"] != stack["owner"]:
				continue
			var distance := Hex.distance(here, region["settlement"])
			if distance < best_distance:
				best = region["settlement"]
				best_distance = distance
		if best_distance < 1 << 30:
			return best
	for home in homes:
		var holder := Stacks.at(state, home)
		if holder != -1 and state.stacks[holder]["owner"] != stack["owner"]:
			continue
		var distance := Hex.distance(here, home)
		if distance < best_distance:
			best = home
			best_distance = distance
	return best


static func _settlements(state: RefCounted, faction: String) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var region_ids: Array = state.map.regions.keys()
	region_ids.sort()
	for region_id in region_ids:
		if state.map.regions[region_id]["owner"] == faction:
			result.append(state.map.regions[region_id]["settlement"])
	return result


# Owners of the regions that touch this faction's regions.
static func _neighbors(state: RefCounted, faction: String) -> Array[String]:
	var found := {}
	for region_id in state.map.regions:
		if state.map.regions[region_id]["owner"] != faction:
			continue
		for hex in state.map.hexes_of_region(region_id):
			for next in Hex.neighbors(hex):
				var owner: String = state.map.owner_at(next)
				if owner != "" and owner != faction:
					found[owner] = true
	var result: Array[String] = []
	result.assign(found.keys())
	result.sort()
	return result
