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
const Supply := preload("res://src/sim/supply.gd")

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
		for hex in Cities.Territory.hexes(state, city):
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
		if enemy_id == -1 or not Diplomacy.at_war(state, faction, state.stacks[enemy_id]["owner"]):
			Stacks.move(state, id, target)
			continue
		var odds := Combat.modifiers(state, stack, state.stacks[enemy_id])
		if Combat.power(stack, "attacker", odds) >= Combat.power(state.stacks[enemy_id], "defender", odds):
			Combat.attack(state, id, target)
		else:
			_besiege(state, id, target)


# Camps next to a settlement whose garrison is too strong to storm: stays
# put when it is already there, and otherwise walks to the nearest free hex
# beside the settlement.
static func _besiege(state: RefCounted, stack_id: int, settlement: Vector2i) -> void:
	var here: Vector2i = state.stacks[stack_id]["hex"]
	if Hex.distance(here, settlement) == 1:
		return
	var options: Array = []
	for hex in Hex.neighbors(settlement):
		if state.map.is_land(hex) and Stacks.at(state, hex) == -1:
			options.append([Hex.distance(here, hex), state.map.index_of(hex), hex])
	options.sort()
	if not options.is_empty():
		Stacks.move(state, stack_id, options[0][2])


# Where a stack should head this turn: at an enemy near home, at the nearest
# enemy it can beat or the nearest enemy settlement if it is the field army,
# and otherwise back to the nearest settlement of its own. A settlement held
# by a garrison it cannot beat is besieged. No army marches abroad while an
# enemy it cannot beat stands near home.
static func _target_for(state: RefCounted, stack: Dictionary, is_field_army: bool, homes: Array[Vector2i], enemies: Array[String]) -> Vector2i:
	var here: Vector2i = stack["hex"]
	var best := here
	var best_distance := 1 << 30
	var threatened := false
	if Supply.supplies_of(stack) == 0:
		# A starving army goes home to eat.
		for home in homes:
			if Hex.distance(here, home) < best_distance:
				best = home
				best_distance = Hex.distance(here, home)
		return best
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
			threatened = threatened or near_home
			continue
		var distance := Hex.distance(here, other["hex"])
		if distance < best_distance:
			best = other["hex"]
			best_distance = distance
	if best != here:
		return best
	if is_field_army and not threatened and stack["units"].size() >= Content.rule("ai_field_army_min_units"):
		var region_ids: Array = state.map.regions.keys()
		region_ids.sort()
		for region_id in region_ids:
			var region: Dictionary = state.map.regions[region_id]
			if not enemies.has(region["owner"]):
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


# Factions with a settlement within `ai_neighbor_range` of one of this
# faction's settlements.
static func _neighbors(state: RefCounted, faction: String) -> Array[String]:
	var homes := _settlements(state, faction)
	var found := {}
	for region_id in state.map.regions:
		var region: Dictionary = state.map.regions[region_id]
		if region["owner"] == faction or region["owner"] == "":
			continue
		for home in homes:
			if Hex.distance(home, region["settlement"]) <= Content.rule("ai_neighbor_range"):
				found[region["owner"]] = true
	var result: Array[String] = []
	result.assign(found.keys())
	result.sort()
	return result
