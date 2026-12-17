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
const Rosters := preload("res://src/sim/rosters.gd")

## Takes the turn of every faction except the human player.
static func run(state: RefCounted) -> void:
	var survey := _survey(state)
	for faction in Diplomacy.factions(state):
		if faction != state.player:
			run_faction(state, faction, survey)


## One faction's turn. `survey` is the count `_survey` takes of the world;
## left out, it is taken afresh.
static func run_faction(state: RefCounted, faction: String, survey: Dictionary = {}) -> void:
	if survey.is_empty():
		survey = _survey(state)
	_decide_war_and_peace(state, faction, survey)
	_choose_research(state, faction)
	_fill_queues(state, faction, survey)
	_move_armies(state, faction, survey)


# Who holds what, counted once for all factions at the start of the
# computer players' turn: {strength, units, stacks, cities, homes}, each by
# faction. Stacks lost and strength spent later in the same turn are not
# recounted.
static func _survey(state: RefCounted) -> Dictionary:
	var survey := {"strength": {}, "units": {}, "stacks": {}, "cities": {}, "homes": {}}
	var stack_ids: Array = state.stacks.keys()
	stack_ids.sort()
	for id in stack_ids:
		var stack: Dictionary = state.stacks[id]
		var owner: String = stack["owner"]
		if not survey["stacks"].has(owner):
			survey["stacks"][owner] = []
			survey["strength"][owner] = 0
			survey["units"][owner] = 0
		survey["stacks"][owner].append(id)
		survey["units"][owner] += stack["units"].size()
		for unit in stack["units"]:
			@warning_ignore("integer_division")
			survey["strength"][owner] += int(Content.units()[unit["type"]]["strength"]) * int(unit["health"]) / 100
	var city_ids: Array = state.cities.keys()
	city_ids.sort()
	for id in city_ids:
		var owner: String = state.cities[id]["owner"]
		if not survey["cities"].has(owner):
			survey["cities"][owner] = []
		survey["cities"][owner].append(id)
	var region_ids: Array = state.map.regions.keys()
	region_ids.sort()
	for id in region_ids:
		var owner: String = state.map.regions[id]["owner"]
		if not survey["homes"].has(owner):
			var list: Array[Vector2i] = []
			survey["homes"][owner] = list
		survey["homes"][owner].append(state.map.regions[id]["settlement"])
	return survey


static func _homes(survey: Dictionary, faction: String) -> Array[Vector2i]:
	var none: Array[Vector2i] = []
	return survey["homes"].get(faction, none)


static func _decide_war_and_peace(state: RefCounted, faction: String, survey: Dictionary) -> void:
	var strength: Dictionary = survey["strength"]
	var own := int(strength.get(faction, 0))
	var enemies := Diplomacy.enemies_of(state, faction)
	for enemy in enemies:
		# Computer factions settle among themselves; the human has to ask.
		var long_enough: bool = state.turn - Diplomacy.since(state, faction, enemy) >= Content.rule("ai_min_war_turns")
		if enemy != state.player and long_enough and own < int(strength.get(enemy, 0)):
			Diplomacy.make_peace(state, faction, enemy)
	var homes := _homes(survey, faction)
	if not Diplomacy.enemies_of(state, faction).is_empty() or homes.is_empty():
		return
	# Each people has its own appetite for war. One roll a turn decides
	# whether it looks for a war at all; then it picks the weakest neighbor
	# it is a match for.
	var aggression := int(state.realm.get(faction, {}).get("aggression", Content.factions().get(faction, {}).get("aggression", 100)))
	if state.random_int(1, 10000) > Content.rule("ai_war_chance_percent") * aggression:
		return
	var prey := ""
	for neighbor in _neighbors(state, faction, homes):
		if Diplomacy.status(state, faction, neighbor) != Diplomacy.PEACE:
			continue
		# It keeps its truces, and counts those who stand behind its prey.
		if Diplomacy.truce_left(state, faction, neighbor) > 0:
			continue
		var facing := int(strength.get(neighbor, 0))
		for guarantor in Diplomacy.guarantors_of(state, neighbor):
			facing += int(strength.get(guarantor, 0))
		if own * 100 < facing * Content.rule("ai_war_strength_percent"):
			continue
		if neighbor == state.player and state.turn <= Content.rule("ai_player_grace_turns"):
			continue
		if prey == "" or int(strength.get(neighbor, 0)) < int(strength.get(prey, 0)):
			prey = neighbor
	if prey != "":
		Diplomacy.declare_war(state, faction, prey)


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


static func _fill_queues(state: RefCounted, faction: String, survey: Dictionary) -> void:
	var at_war := not Diplomacy.enemies_of(state, faction).is_empty()
	var wanted := Content.rule("ai_units_at_war") if at_war else Content.rule("ai_units_at_peace")
	var mine: Array = survey["cities"].get(faction, [])
	var held := mine.size()
	wanted += maxi(0, held - 1) * (Content.rule("ai_units_per_city_at_war") if at_war else Content.rule("ai_units_per_city_at_peace"))
	var choices := Rosters.units_of(state, faction)
	if choices.is_empty():
		return
	var units := int(survey["units"].get(faction, 0))
	for city_id in mine:
		var city: Dictionary = state.cities[city_id]
		if city["owner"] != faction or not city["queue"].is_empty():
			continue
		if units < wanted:
			# Starts at a random unit type and takes the first one it may build.
			var first: int = state.random_int(0, choices.size() - 1)
			for step in choices.size():
				var pick: String = choices[(first + step) % choices.size()]
				if Cities.enqueue(state, city_id, {"kind": "unit", "id": pick})["ok"]:
					units += 1
					break
		elif not _queue_improvement(state, city_id, city):
			pass


# Queues the first district or building the city can still take.
static func _queue_improvement(state: RefCounted, city_id: int, city: Dictionary) -> bool:
	for district in Content.districts():
		if city["districts"].has(district) or Trees.locked_by(state, city["owner"], "district", district) != "":
			continue
		for hex in Cities.Territory.hexes(state, city):
			if Cities.enqueue(state, city_id, {"kind": "district", "id": district, "hex": hex})["ok"]:
				return true
	for building in Content.buildings():
		if Cities.enqueue(state, city_id, {"kind": "building", "id": building})["ok"]:
			return true
	return false


static func _move_armies(state: RefCounted, faction: String, survey: Dictionary) -> void:
	var homes := _homes(survey, faction)
	var enemies := Diplomacy.enemies_of(state, faction)
	var stack_ids: Array = []
	var largest := -1
	for id in survey["stacks"].get(faction, []):
		if state.stacks.has(id) and state.stacks[id]["owner"] == faction:
			stack_ids.append(id)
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
			Stacks.move(state, id, target, [], true, Content.rule("ai_path_search_limit"))
			continue
		var odds := Combat.modifiers(state, stack, state.stacks[enemy_id])
		if Combat.power(stack, "attacker", odds) >= Combat.power(state.stacks[enemy_id], "defender", odds):
			Combat.attack(state, id, target, [], Content.rule("ai_path_search_limit"))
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
		Stacks.move(state, stack_id, options[0][2], [], true, Content.rule("ai_path_search_limit"))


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
	var march: int = Content.rule("ai_march_range")
	var land: int = state.map.landmass_at(here)
	if Supply.supplies_of(stack) == 0:
		# A starving army goes home to eat.
		for home in homes:
			if Hex.distance(here, home) < best_distance:
				best = home
				best_distance = Hex.distance(here, home)
		return best
	# At peace there is nobody to look for.
	for id in ([] if enemies.is_empty() else state.stacks.keys()):
		var other: Dictionary = state.stacks[id]
		if not enemies.has(other["owner"]) or Hex.distance(here, other["hex"]) > march or state.map.landmass_at(other["hex"]) != land:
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
	if is_field_army and not threatened and not enemies.is_empty() and stack["units"].size() >= Content.rule("ai_field_army_min_units"):
		var region_ids: Array = state.map.regions.keys()
		region_ids.sort()
		for region_id in region_ids:
			var region: Dictionary = state.map.regions[region_id]
			if not enemies.has(region["owner"]):
				continue
			var distance := Hex.distance(here, region["settlement"])
			if distance > march or state.map.landmass_at(region["settlement"]) != land:
				continue
			if distance < best_distance:
				best = region["settlement"]
				best_distance = distance
		if best_distance < 1 << 30:
			return best
	for home in homes:
		var distance := Hex.distance(here, home)
		if distance >= best_distance:
			continue
		var holder := Stacks.at(state, home)
		if holder != -1 and state.stacks[holder]["owner"] != stack["owner"]:
			continue
		best = home
		best_distance = distance
	return best


# Factions with a settlement within `ai_neighbor_range` of one of this
# faction's settlements.
static func _neighbors(state: RefCounted, faction: String, homes: Array[Vector2i]) -> Array[String]:
	var found := {}
	var reach: int = Content.rule("ai_neighbor_range")
	for region_id in state.map.regions:
		var region: Dictionary = state.map.regions[region_id]
		if region["owner"] == faction or region["owner"] == "" or found.has(region["owner"]):
			continue
		for home in homes:
			# Only peoples who can be reached over land: there are no fleets.
			if Hex.distance(home, region["settlement"]) <= reach and state.map.landmass_at(home) == state.map.landmass_at(region["settlement"]):
				found[region["owner"]] = true
				break
	var result: Array[String] = []
	result.assign(found.keys())
	result.sort()
	return result
