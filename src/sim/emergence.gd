extends RefCounted
## The later powers of history, which arrive on schedule.
##
## `data/emergences.json` lists moments at which the map changes hands
## without the player's doing: Macedon rises, Alexander takes the Persian
## empire, his successors divide it, Parthia breaks away. Each entry has a
## year and can
##   hand `regions` to a `faction` ("*" for every region of the `from`
##   factions), only from the owners listed in `from` if that is given,
##   give a faction `units`, a new `aggression` and new `rosters`.
## Nothing is ever taken from the player, and nothing happens in a game
## without `state.world["emerged"]`, which a campaign of the whole map sets.

const Content := preload("res://src/sim/content.gd")
const Hex := preload("res://src/sim/hex.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Rosters := preload("res://src/sim/rosters.gd")
const Fog := preload("res://src/sim/fog.gd")

const FILE := "res://data/emergences.json"


static func entries() -> Dictionary:
	return Content.load_json(FILE)


## Turns the schedule on for a campaign.
static func start(state: RefCounted) -> void:
	state.world["emerged"] = {}


## One turn: every entry whose year has come, and has not happened yet,
## happens now, the earliest first.
static func end_turn(state: RefCounted) -> void:
	if not state.world.has("emerged"):
		return
	var due: Array = []
	var all: Dictionary = entries()
	for id in all:
		if not state.world["emerged"].has(id) and state.year >= int(all[id]["year"]):
			due.append([int(all[id]["year"]), id])
	due.sort()
	for entry in due:
		apply(state, entry[1])


## Carries out one entry. Returns the number of regions that changed hands.
static func apply(state: RefCounted, id: String) -> int:
	var entry: Dictionary = entries()[id]
	state.world["emerged"][id] = state.turn
	var faction := str(entry["faction"])
	var from: Array = entry.get("from", [])
	var region_ids: Array = []
	for region_id in entry.get("regions", []):
		if str(region_id) == "*":
			for other in state.map.regions:
				if from.has(state.map.regions[other]["owner"]):
					region_ids.append(other)
		elif state.map.regions.has(region_id):
			region_ids.append(region_id)
	region_ids.sort()
	var moved := 0
	for region_id in region_ids:
		var owner := str(state.map.regions[region_id]["owner"])
		if owner == state.player or owner == faction or owner == "":
			continue
		if not from.is_empty() and not from.has(owner):
			continue
		transfer(state, region_id, faction)
		moved += 1
	for roster in entry.get("rosters", []):
		Rosters.add(state, faction, str(roster))
	if entry.has("aggression"):
		state.realm_of(faction)["aggression"] = int(entry["aggression"])
	_raise(state, faction, entry.get("units", []))
	if moved > 0 or not entry.has("regions"):
		state.add_log(str(entry["text"]))
	for tracked in state.fog:
		Fog.update(state, tracked)
	return moved


## Hands a region, its city and the armies standing in it to a faction.
static func transfer(state: RefCounted, region_id: String, faction: String) -> void:
	var region: Dictionary = state.map.regions[region_id]
	var old := str(region["owner"])
	region["owner"] = faction
	state.sieges.erase(region_id)
	if not state.stockpiles.has(faction):
		state.stockpiles[faction] = {"wealth": 0, "science": 0, "culture": 0, "favor": 0}
	var population := 2
	for id in state.cities:
		var city: Dictionary = state.cities[id]
		if city["hex"] == region["settlement"]:
			city["owner"] = faction
			city["status"] = ""
			city["status_since"] = state.turn
			city["queue"].clear()
			population = int(city["population"])
	var leader := "%s of %s" % [str(Content.factions().get(faction, {}).get("leader", "Governor")), region["settlement_name"]]
	for hex in state.map.hexes_of_region(region_id):
		var stack_id := Stacks.at(state, hex)
		if stack_id != -1 and state.stacks[stack_id]["owner"] == old:
			state.stacks[stack_id]["owner"] = faction
			state.stacks[stack_id]["general"] = leader
	if Stacks.at(state, region["settlement"]) == -1:
		Stacks.create(state, faction, region["settlement"], Rosters.garrison(state, faction, clampi(population + 1, 2, 4)), leader)


# New units for a faction: into the army in its first settlement while there
# is room, then into new armies on the land around it.
static func _raise(state: RefCounted, faction: String, units: Array) -> void:
	if units.is_empty():
		return
	var region_ids: Array = state.map.regions.keys()
	region_ids.sort()
	var home := Vector2i.ZERO
	var found := false
	for region_id in region_ids:
		if state.map.regions[region_id]["owner"] == faction:
			home = state.map.regions[region_id]["settlement"]
			found = true
			break
	if not found:
		return
	var spots: Array[Vector2i] = [home]
	spots.append_array(Hex.neighbors(home))
	var leader := str(Content.factions().get(faction, {}).get("leader", "Governor"))
	for type in units:
		for spot in spots:
			if not state.map.is_land(spot):
				continue
			var stack_id := Stacks.at(state, spot)
			if stack_id == -1:
				Stacks.create(state, faction, spot, [str(type)], "%s of the %s" % [leader, str(Content.factions().get(faction, {}).get("name", faction))])
				break
			if state.stacks[stack_id]["owner"] == faction and state.stacks[stack_id]["units"].size() < Content.rule("stack_cap"):
				state.stacks[stack_id]["units"].append(Stacks.new_unit(str(type)))
				break
