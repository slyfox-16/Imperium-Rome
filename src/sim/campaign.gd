extends RefCounted
## Sets up a new campaign from a scenario file in `data/scenarios/`.

const GameState := preload("res://src/sim/game_state.gd")
const MapLoader := preload("res://src/sim/map_loader.gd")
const Content := preload("res://src/sim/content.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Cities := preload("res://src/sim/cities.gd")
const Fog := preload("res://src/sim/fog.gd")
const Senate := preload("res://src/sim/senate.gd")
const Events := preload("res://src/sim/events.gd")
const Rosters := preload("res://src/sim/rosters.gd")
const Emergence := preload("res://src/sim/emergence.gd")
const Milestones := preload("res://src/sim/milestones.gd")
const Tutorial := preload("res://src/sim/tutorial.gd")

const DEFAULT_SCENARIO := "res://data/scenarios/509bc.json"


## A fresh campaign, or null when the scenario cannot be read.
static func new_campaign(random_seed: int = 0, scenario_path: String = DEFAULT_SCENARIO) -> GameState:
	var scenario: Variant = Content.load_json(scenario_path)
	if scenario == null:
		return null
	var state := GameState.new()
	state.set_seed(random_seed)
	state.year = int(scenario["year"])
	state.player = str(scenario["player"])
	state.map = MapLoader.load_map(str(scenario["map"]))
	if state.map == null:
		return null
	for entry in scenario.get("stacks", []):
		var hex: Vector2i = state.map.regions[str(entry["settlement_of"])]["settlement"]
		Stacks.create(state, str(entry["owner"]), hex, entry["units"], str(entry.get("general", "")))
	for entry in scenario.get("cities", []):
		var hex: Vector2i = state.map.regions[str(entry["settlement_of"])]["settlement"]
		Cities.found(state, str(entry["owner"]), str(entry["name"]), hex, int(entry.get("population", 1)))
	if bool(scenario.get("populate_regions", false)):
		_populate(state)
		Emergence.start(state)
	else:
		# A scenario that sets up only part of the map leaves the rest
		# without owners.
		for id in state.map.regions:
			if Cities.at(state, state.map.regions[id]["settlement"]) == -1:
				state.map.regions[id]["owner"] = ""
	state.world["great_people"] = {}
	Milestones.start(state)
	Tutorial.start(state)
	Senate.found(state, state.player)
	Events.start(state)
	Fog.track(state, state.player)
	return state


# Founds a city with a garrison on every settlement of the map the scenario
# did not set up itself. The region says who holds it and how large it is;
# the owner's roster says who guards it.
static func _populate(state: GameState) -> void:
	var ids: Array = state.map.regions.keys()
	ids.sort()
	for id in ids:
		var region: Dictionary = state.map.regions[id]
		var owner := str(region["owner"])
		var hex: Vector2i = region["settlement"]
		if owner == "" or Cities.at(state, hex) != -1:
			continue
		var population := int(region.get("population", 2))
		if Cities.found(state, owner, str(region["settlement_name"]), hex, population) == -1:
			continue
		if Stacks.at(state, hex) == -1:
			var leader := str(Content.factions().get(owner, {}).get("leader", "Chieftain"))
			Stacks.create(state, owner, hex, Rosters.garrison(state, owner, clampi(population + 1, 2, 4)), "%s of %s" % [leader, region["settlement_name"]])
