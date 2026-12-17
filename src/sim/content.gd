extends RefCounted
## Reads game content from `data/`. Content is fixed for a campaign and is not
## part of the saved state.

const TERRAIN_PATH := "res://data/terrain.json"
const UNITS_PATH := "res://data/units.json"
const RULES_PATH := "res://data/rules.json"

static var _cache: Dictionary = {}


## Parsed JSON of a data file, or null when it is missing or malformed.
static func load_json(path: String) -> Variant:
	if _cache.has(path):
		return _cache[path]
	var text := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(text) if text != "" else null
	if data == null:
		push_error("Could not read data file %s" % path)
	_cache[path] = data
	return data


## Terrain definitions by id, such as "hills".
static func terrain() -> Dictionary:
	return load_json(TERRAIN_PATH)


## Terrain ids by their one-letter map code.
static func terrain_ids_by_code() -> Dictionary:
	var key := "terrain_ids_by_code"
	if not _cache.has(key):
		var by_code := {}
		var defs := terrain()
		for id in defs:
			by_code[defs[id]["code"]] = id
		_cache[key] = by_code
	return _cache[key]


static func units() -> Dictionary:
	return load_json(UNITS_PATH)


static func buildings() -> Dictionary:
	return load_json("res://data/buildings.json")


static func districts() -> Dictionary:
	return load_json("res://data/districts.json")


static func factions() -> Dictionary:
	return load_json("res://data/factions.json")


static func rules() -> Dictionary:
	return load_json(RULES_PATH)


## A whole-number rule from `data/rules.json`.
static func rule(name: String) -> int:
	return int(rules()[name])
