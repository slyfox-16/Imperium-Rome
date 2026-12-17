extends RefCounted
## Battles between stacks, resolved on the map, and sieges of settlements.
##
## A battle compares the power of the two stacks: the strength of their units
## scaled by health, changed by the modifiers listed in the report, and by a
## die roll for each side. Every random number comes from the game state, so
## the same battle in the same state always ends the same way.

const Hex := preload("res://src/sim/hex.gd")
const Content := preload("res://src/sim/content.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Pathfinder := preload("res://src/sim/pathfinder.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Fog := preload("res://src/sim/fog.gd")
const Trees := preload("res://src/sim/trees.gd")
const Population := preload("res://src/sim/population.gd")
const Economy := preload("res://src/sim/economy.gd")
const Incorporation := preload("res://src/sim/incorporation.gd")
const Religion := preload("res://src/sim/religion.gd")
const Reforms := preload("res://src/sim/reforms.gd")
const GreatPeople := preload("res://src/sim/great_people.gd")
const Senate := preload("res://src/sim/senate.gd")

const MAX_REPORTS := 20


## Orders a stack to attack the enemy stack on `target`. The stack first
## marches next to it if it has to (moving only `unit_indices` when given);
## the battle is then fought by everything on the hex it attacks from.
## Attacking needs at least one movement point left and uses up the rest.
##
## Returns {ok, error, fought, report}. `fought` is false when the stack
## moved closer but could not reach the enemy this turn.
static func attack(state: RefCounted, stack_id: int, target: Vector2i, unit_indices: Array = [], search_limit: int = 0) -> Dictionary:
	if not state.stacks.has(stack_id):
		return _fail("no such stack")
	var stack: Dictionary = state.stacks[stack_id]
	var defender_id := Stacks.at(state, target)
	if defender_id == -1:
		return _fail("no one to attack")
	var defender: Dictionary = state.stacks[defender_id]
	if not Diplomacy.at_war(state, stack["owner"], defender["owner"]):
		return _fail("not at war with %s" % Diplomacy.name_of(defender["owner"]))

	var origin: Vector2i = stack["hex"]
	if not state.map.is_land(origin) or not state.map.is_land(target):
		return _fail("armies aboard ship cannot fight")
	if Hex.distance(origin, target) > 1:
		var blocked := {}
		for id in state.stacks:
			if state.stacks[id]["owner"] != stack["owner"] and id != defender_id:
				blocked[state.stacks[id]["hex"]] = true
		var path: Array[Vector2i] = Pathfinder.find_path(state.map, origin, target, blocked, search_limit)["path"]
		if path.is_empty():
			return _fail("no route")
		var moved := Stacks.move(state, stack_id, path[-2], unit_indices, true, search_limit)
		if not moved["ok"]:
			return _fail(moved["error"])
		stack_id = moved["stack_id"]
		stack = state.stacks[stack_id]
		if not moved["arrived"]:
			return {"ok": true, "error": "", "fought": false, "report": {}}
	elif state.map.move_cost(origin, target) < 0:
		return _fail("no route")
	if Stacks.moves_left(stack["units"]) <= 0:
		if stack["hex"] == origin:
			return _fail("not enough movement")
		return {"ok": true, "error": "", "fought": false, "report": {}}
	var report := resolve(state, stack_id, defender_id)
	return {"ok": true, "error": "", "fought": true, "report": report}


## The modifiers that apply to a battle, as a list of {side, label, percent}.
static func modifiers(state: RefCounted, attacker: Dictionary, defender: Dictionary) -> Array:
	var list: Array = []
	var place: Vector2i = defender["hex"]
	for pair in [["attacker", attacker, defender], ["defender", defender, attacker]]:
		var own: Dictionary = pair[1]
		if Religion.strength_percent(state, own["owner"]) != 0:
			list.append({"side": pair[0], "label": "Favor of the gods", "percent": Religion.strength_percent(state, own["owner"])})
		var leader := GreatPeople.general_of(state, own)
		if leader != "":
			var person: Dictionary = GreatPeople.people()[leader]
			var bonus := int(person.get("strength_percent", 0)) + (int(person.get("defence_percent", 0)) if pair[0] == "defender" else 0)
			list.append({"side": pair[0], "label": "Led by %s" % person["name"], "percent": bonus})
		var office := Senate.stack_bonus(state, own)
		if not office.is_empty():
			list.append({"side": pair[0], "label": office["label"], "percent": office["percent"]})
		if Reforms.stack_percent(state, own) != 0:
			list.append({"side": pair[0], "label": "Reformed legions", "percent": Reforms.stack_percent(state, own)})
		if Stacks.strength_modifier(own) != 0:
			list.append({"side": pair[0], "label": "No general", "percent": Stacks.strength_modifier(own)})
		if _count(own, "missile") > 0 and _count(pair[2], "missile") == 0:
			list.append({"side": pair[0], "label": "Missile troops against none", "percent": Content.rule("missile_advantage")})
	if state.map.defence_at(place) != 0:
		var terrain: String = Content.terrain()[state.map.terrain_at(place)]["name"]
		list.append({"side": "defender", "label": terrain, "percent": state.map.defence_at(place)})
	if state.map.has_river(attacker["hex"], place):
		list.append({"side": "defender", "label": "Attacked across a river", "percent": Content.rule("river_crossing_defence")})
	var region: String = state.map.region_at(place)
	if region != "" and state.map.regions[region]["settlement"] == place and state.map.regions[region]["owner"] == defender["owner"]:
		list.append({"side": "defender", "label": "Defending %s" % state.map.regions[region]["settlement_name"], "percent": Content.rule("settlement_defence")})
	return list


## Power of a stack before the die roll: unit strength scaled by health,
## changed by the modifiers for its side.
static func power(stack: Dictionary, side: String, modifier_list: Array) -> int:
	var total := 0
	for unit in stack["units"]:
		total += int(Content.units()[unit["type"]]["strength"]) * int(unit["health"])
	var percent := 100
	for modifier in modifier_list:
		if modifier["side"] == side:
			percent += int(modifier["percent"])
	@warning_ignore("integer_division")
	return maxi(1, total * maxi(percent, 10) / 10000)


## Fights the battle between two stacks that stand on neighboring hexes and
## returns the report, which is also added to `GameState.battles`.
static func resolve(state: RefCounted, attacker_id: int, defender_id: int) -> Dictionary:
	var attacker: Dictionary = state.stacks[attacker_id]
	var defender: Dictionary = state.stacks[defender_id]
	var place: Vector2i = defender["hex"]
	var from: Vector2i = attacker["hex"]
	var modifier_list := modifiers(state, attacker, defender)
	var spread := Content.rule("combat_roll_spread")
	var attack_power := maxi(1, power(attacker, "attacker", modifier_list) * state.random_int(100 - spread, 100 + spread))
	var defence_power := maxi(1, power(defender, "defender", modifier_list) * state.random_int(100 - spread, 100 + spread))
	var attacker_won := attack_power > defence_power
	var winner: Dictionary = attacker if attacker_won else defender
	var loser: Dictionary = defender if attacker_won else attacker

	var base := Content.rule("combat_base_loss")
	var low := Content.rule("combat_min_loss")
	var high := Content.rule("combat_max_loss")
	@warning_ignore("integer_division")
	var losses := {
		"attacker": clampi(base * defence_power / attack_power, low, high),
		"defender": clampi(base * attack_power / defence_power, low, high),
	}
	# Storming a defended settlement costs the attacker extra, win or lose.
	for modifier in modifier_list:
		if str(modifier["label"]).begins_with("Defending "):
			losses["attacker"] += Content.rule("storm_extra_loss")
	var loser_side := "defender" if attacker_won else "attacker"
	var routed: bool = maxi(attack_power, defence_power) * 100 >= mini(attack_power, defence_power) * Content.rule("rout_ratio_percent")
	losses[loser_side] += _count(winner, "cavalry") * Content.rule("pursuit_loss_per_cavalry")
	if routed:
		losses[loser_side] += Content.rule("rout_extra_loss")

	var report := {
		"turn": state.turn,
		"hex": [place.x, place.y],
		"place": _place_name(state, place),
		"attacker": attacker["owner"],
		"defender": defender["owner"],
		"attacker_general": attacker["general"],
		"defender_general": defender["general"],
		"attacker_power": attack_power / 100,
		"defender_power": defence_power / 100,
		"modifiers": modifier_list,
		"winner": "attacker" if attacker_won else "defender",
		"attacker_units": _take_losses(state, attacker, losses["attacker"]),
		"defender_units": _take_losses(state, defender, losses["defender"]),
		"outcome": "",
		"advanced": false,
	}
	for unit in attacker["units"]:
		unit["moves_left"] = 0

	if loser["units"].is_empty():
		report["outcome"] = "destroyed"
		state.stacks.erase(loser["id"])
		state.stack_index_ok = false
	elif attacker_won:
		report["outcome"] = "rout" if routed else "retreat"
		if not _retreat(state, defender, from):
			report["outcome"] = "destroyed"
			state.stacks.erase(defender_id)
			state.stack_index_ok = false
	else:
		report["outcome"] = "rout" if routed else "repulsed"
	if winner["units"].is_empty():
		state.stacks.erase(winner["id"])
		state.stack_index_ok = false
	if attacker_won and state.stacks.has(attacker_id) and Stacks.at(state, place) == -1:
		attacker["hex"] = place
		state.stack_index_ok = false
		report["advanced"] = true

	state.battles.append(report)
	while state.battles.size() > MAX_REPORTS:
		state.battles.remove_at(0)
	var victor: String = Diplomacy.name_of(report[report["winner"]])
	var beaten: String = Diplomacy.name_of(report["defender" if attacker_won else "attacker"])
	state.add_log("%s defeated %s %s." % [victor, beaten, report["place"]])
	Trees.record(state, report[report["winner"]], "battle_won")
	Reforms.record(state, report["defender" if attacker_won else "attacker"], "battles_lost")
	Senate.record(state, report[report["winner"]], "battle_won")
	Senate.record(state, report["defender" if attacker_won else "attacker"], "battle_lost")
	for faction in state.fog:
		Fog.update(state, faction)
	return report


## One turn of sieges, for every settlement.
##
## An enemy stack that stands on a settlement takes it, along with the region
## and any city there. Enemy stacks next to a settlement lay siege to it when
## they have at least as many units as the garrison: the garrison then loses
## `siege_attrition` health a turn, down to `siege_health_floor` and no
## further, and does not heal, and the city builds nothing. The besiegers
## lose `siege_besieger_attrition` a turn and do not heal either. A siege
## weakens a town but never takes it: it has to be stormed. The siege ends
## when the besiegers leave, are outnumbered or make peace.
static func advance_sieges(state: RefCounted) -> void:
	var region_ids: Array = state.map.regions.keys()
	region_ids.sort()
	for region_id in region_ids:
		var region: Dictionary = state.map.regions[region_id]
		var place: Vector2i = region["settlement"]
		var holder := Stacks.at(state, place)
		if holder != -1 and Diplomacy.at_war(state, state.stacks[holder]["owner"], region["owner"]):
			_capture(state, region_id, state.stacks[holder]["owner"])
			continue
		var besieger := besieger_of(state, region_id)
		if besieger == "":
			state.sieges.erase(region_id)
			continue
		var siege: Dictionary = state.sieges.get(region_id, {"by": besieger, "turns": 0})
		if siege["by"] != besieger:
			siege = {"by": besieger, "turns": 0}
		siege["turns"] += 1
		state.sieges[region_id] = siege
		if holder != -1:
			var garrison: Dictionary = state.stacks[holder]
			for unit in garrison["units"]:
				var worn := int(unit["health"]) - Content.rule("siege_attrition") - Trees.bonus(state, besieger, "siege_attrition")
				unit["health"] = mini(int(unit["health"]), maxi(worn, Content.rule("siege_health_floor")))
		# The camp suffers too: hunger and disease in the siege lines.
		for hex in Hex.neighbors(place):
			var id := Stacks.at(state, hex)
			if id == -1 or state.stacks[id]["owner"] != besieger or not state.map.is_land(hex):
				continue
			for unit in state.stacks[id]["units"]:
				unit["health"] = maxi(1, int(unit["health"]) - Content.rule("siege_besieger_attrition"))


## The faction laying siege to a region's settlement, or "": the enemy of the
## region's owner with the most units next to the settlement, if those are
## at least as many as the garrison.
static func besieger_of(state: RefCounted, region_id: String) -> String:
	var region: Dictionary = state.map.regions[region_id]
	var place: Vector2i = region["settlement"]
	var holder := Stacks.at(state, place)
	var garrison: int = 0 if holder == -1 else state.stacks[holder]["units"].size()
	var around := {}
	for hex in Hex.neighbors(place):
		var id := Stacks.at(state, hex)
		# An army aboard ship besieges nobody.
		if id == -1 or not state.map.is_land(hex):
			continue
		var stack: Dictionary = state.stacks[id]
		if Diplomacy.at_war(state, stack["owner"], region["owner"]):
			around[stack["owner"]] = int(around.get(stack["owner"], 0)) + stack["units"].size()
	var factions: Array = around.keys()
	factions.sort()
	var best := ""
	for faction in factions:
		if around[faction] >= maxi(1, garrison) and (best == "" or around[faction] > around[best]):
			best = faction
	return best


static func _capture(state: RefCounted, region_id: String, by: String) -> void:
	var region: Dictionary = state.map.regions[region_id]
	state.add_log("%s took %s from %s." % [Diplomacy.name_of(by), region["settlement_name"], Diplomacy.name_of(region["owner"])])
	Senate.record(state, by, "city_taken")
	Senate.record(state, region["owner"], "city_lost")
	Diplomacy.record_capture(state, by, str(region["owner"]))
	region["owner"] = by
	state.sieges.erase(region_id)
	Trees.record(state, by, "settlement_captured")
	for id in state.cities:
		var city: Dictionary = state.cities[id]
		if city["hex"] == region["settlement"]:
			city["owner"] = by
			if not state.stockpiles.has(by):
				state.stockpiles[by] = {"wealth": 0, "science": 0, "culture": 0, "favor": 0}
			var loot := Economy.plunder(state, city, by)
			state.add_log("%s plundered %d wealth from %s." % [Diplomacy.name_of(by), loot, city["name"]])
			Incorporation.conquer(state, city)
			Population.conquer(city)
			city["queue"].clear()
			city["production_stored"] = 0
	for faction in state.fog:
		Fog.update(state, faction)


# Takes `percent` of health, give or take a little, from every unit. Units
# with no health left are removed. Returns [{type, before, after}].
static func _take_losses(state: RefCounted, stack: Dictionary, percent: int) -> Array:
	var spread := Content.rule("combat_loss_spread")
	var lines: Array = []
	var survivors: Array = []
	for unit in stack["units"]:
		var before := int(unit["health"])
		var after := maxi(0, before - maxi(1, percent + state.random_int(-spread, spread)))
		unit["health"] = after
		lines.append({"type": unit["type"], "before": before, "after": after})
		if after > 0:
			survivors.append(unit)
	stack["units"] = survivors
	return lines


# Moves a beaten stack one hex away from the enemy: as far from the attacker
# as it can get, onto its own land if possible. It may join a friendly stack
# that has room. False when there is nowhere to go.
static func _retreat(state: RefCounted, stack: Dictionary, away_from: Vector2i) -> bool:
	var options: Array = []
	for hex in Hex.neighbors(stack["hex"]):
		if hex == away_from or state.map.move_cost(stack["hex"], hex) < 0:
			continue
		var other := Stacks.at(state, hex)
		if other != -1:
			var friend: Dictionary = state.stacks[other]
			if friend["owner"] != stack["owner"]:
				continue
			if friend["units"].size() + stack["units"].size() > Content.rule("stack_cap"):
				continue
			if friend["general"] != "" and stack["general"] != "":
				continue
		var home := 0 if state.map.owner_at(hex) == stack["owner"] else 1
		options.append([-Hex.distance(hex, away_from), home, state.map.index_of(hex), hex])
	if options.is_empty():
		return false
	options.sort()
	var to: Vector2i = options[0][3]
	var other := Stacks.at(state, to)
	if other == -1:
		stack["hex"] = to
		state.stack_index_ok = false
	else:
		var friend: Dictionary = state.stacks[other]
		friend["units"].append_array(stack["units"])
		if stack["general"] != "":
			friend["general"] = stack["general"]
		state.stacks.erase(stack["id"])
		state.stack_index_ok = false
	return true


static func _count(stack: Dictionary, line: String) -> int:
	var total := 0
	for unit in stack["units"]:
		if Content.units()[unit["type"]]["line"] == line:
			total += 1
	return total


static func _place_name(state: RefCounted, hex: Vector2i) -> String:
	var region: String = state.map.region_at(hex)
	if region == "":
		return "in the wilds"
	var details: Dictionary = state.map.regions[region]
	if details["settlement"] == hex:
		return "at %s" % details["settlement_name"]
	return "in %s" % details["name"]


static func _fail(error: String) -> Dictionary:
	return {"ok": false, "error": error, "fought": false, "report": {}}
