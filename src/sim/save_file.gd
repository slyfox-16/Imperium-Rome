extends RefCounted
## Writes a campaign to a file and reads it back.
##
## A save is the dictionary from GameState.to_dict() as JSON. It carries a
## `save_version`; older saves are brought up to date one version at a time
## by the functions listed in MIGRATIONS before they are loaded.

const GameState := preload("res://src/sim/game_state.gd")
const Campaign := preload("res://src/sim/campaign.gd")
const Content := preload("res://src/sim/content.gd")
const Population := preload("res://src/sim/population.gd")

## Version a save is at -> name of the function that lifts it one version.
const MIGRATIONS := {
	1: "_from_1",
	2: "_from_2",
	3: "_from_3",
	4: "_from_4",
	5: "_from_5",
	6: "_from_6",
	7: "_from_7",
}


static func save(state: GameState, path: String) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(state.to_dict()))
	file.close()
	return OK


## The saved campaign, or null when the file is missing, unreadable or from a
## newer version of the game.
static func load_state(path: String) -> GameState:
	if not FileAccess.file_exists(path):
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return null
	var current: Dictionary = migrate(json.data)
	if current.is_empty():
		return null
	return GameState.from_dict(current)


## Brings save data up to the current version. Returns an empty dictionary
## when that is not possible.
static func migrate(data: Dictionary) -> Dictionary:
	var version := int(data.get("save_version", 0))
	while version < GameState.SAVE_VERSION:
		if not MIGRATIONS.has(version):
			return {}
		data = Callable(load("res://src/sim/save_file.gd"), MIGRATIONS[version]).call(data)
		version += 1
		data["save_version"] = version
	if version != GameState.SAVE_VERSION:
		return {}
	return data


# Version 1 held only the calendar. Version 2 added the map, stacks, fog and
# the random sequence; a version 1 save gets those from a fresh campaign.
static func _from_1(data: Dictionary) -> Dictionary:
	var fresh: Dictionary = Campaign.new_campaign().to_dict()
	for key in ["year", "season_index", "turn"]:
		if data.has(key):
			fresh[key] = data[key]
	return fresh


# Version 3 added cities and stockpiles; a version 2 save gets the starting
# cities of a fresh campaign.
static func _from_2(data: Dictionary) -> Dictionary:
	var fresh: Dictionary = Campaign.new_campaign().to_dict()
	for key in ["cities", "next_city_id", "stockpiles"]:
		data[key] = fresh[key]
	return data


# Version 4 added wars, sieges, battle reports and the event log, which all
# start empty. The neighbors' cities and armies only exist in new campaigns.
static func _from_3(data: Dictionary) -> Dictionary:
	for key in ["relations", "sieges"]:
		data[key] = data.get(key, {})
	for key in ["battles", "log"]:
		data[key] = data.get(key, [])
	return data


# Version 5 added the tech and culture trees. Nobody has learned anything
# yet, so units and buildings that now need a node stay locked until then.
static func _from_4(data: Dictionary) -> Dictionary:
	data["research"] = data.get("research", {})
	return data


# Version 6 added supplies. Every unit starts with full supplies.
static func _from_5(data: Dictionary) -> Dictionary:
	for stack in data.get("stacks", []):
		for unit in stack.get("units", []):
			unit["supplies"] = Content.rule("supply_turns")
	return data


# Version 7 added population classes. Every city gets full manpower for its
# size and no foreigners; units find a home city when they first need one.
static func _from_6(data: Dictionary) -> Dictionary:
	for city in data.get("cities", []):
		city["population"] = int(city["population"])
		Population.settle(city)
	return data


# Version 8 added realm and world data (taxes and later the gods, the Senate
# and events), which start empty.
static func _from_7(data: Dictionary) -> Dictionary:
	data["realm"] = data.get("realm", {})
	data["world"] = data.get("world", {})
	return data
