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
	state.world["great_people"] = {}
	Senate.found(state, state.player)
	Events.start(state)
	Fog.track(state, state.player)
	return state
