extends RefCounted
## The whole state of one campaign. The single source of truth for the rules.
##
## Rules read and change this object and nothing else. The presentation layer
## reads it and sends commands; it never changes state directly. Everything in
## here must survive to_dict() / from_dict() so that saving and loading work.

const HexMap := preload("res://src/sim/hex_map.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Fog := preload("res://src/sim/fog.gd")

const SEASONS: Array[String] = ["spring", "summer", "autumn", "winter"]
const SAVE_VERSION := 2

## Years are negative for BC, so -509 is 509 BC. There is no year 0.
var year: int = -509
var season_index: int = 0
var turn: int = 1

## The faction the human plays.
var player: String = "rome"
var map := HexMap.new()
## Stacks by id. See stacks.gd for the shape of a stack.
var stacks: Dictionary = {}
var next_stack_id: int = 1
## Fog of war values per tracked faction. See fog.gd.
var fog: Dictionary = {}

var _rng := RandomNumberGenerator.new()


func _init() -> void:
	set_seed(0)


func season() -> String:
	return SEASONS[season_index]


## Restarts the random sequence. The same seed and the same commands always
## give the same campaign.
func set_seed(value: int) -> void:
	_rng.seed = value
	_rng.state = value


## A whole number from `low` to `high` inclusive. Every random choice in the
## rules comes from here, so that it is saved with the campaign.
func random_int(low: int, high: int) -> int:
	return _rng.randi_range(low, high)


## Advance one turn. One turn is one season, so four turns make a year.
func end_turn() -> void:
	turn += 1
	season_index += 1
	if season_index >= SEASONS.size():
		season_index = 0
		year += 1
		if year == 0:
			year = 1
	Stacks.refresh_moves(self)
	for faction in fog:
		Fog.update(self, faction)


func date_label() -> String:
	var era := "BC" if year < 0 else "AD"
	return "%s, %d %s" % [season().capitalize(), absi(year), era]


func to_dict() -> Dictionary:
	var stack_list: Array = []
	var ids := stacks.keys()
	ids.sort()
	for id in ids:
		var stack: Dictionary = stacks[id]
		stack_list.append({
			"id": id,
			"owner": stack["owner"],
			"hex": [stack["hex"].x, stack["hex"].y],
			"general": stack["general"],
			"units": stack["units"].duplicate(true),
		})
	var fog_rows := {}
	for faction in fog:
		var digits := PackedStringArray()
		for value in fog[faction]:
			digits.append(str(value))
		fog_rows[faction] = "".join(digits)
	return {
		"save_version": SAVE_VERSION,
		"year": year,
		"season_index": season_index,
		"turn": turn,
		"player": player,
		# Kept as text: a save file is JSON, which cannot hold a 64-bit number.
		"rng_state": str(_rng.state),
		"map": map.to_dict(),
		"stacks": stack_list,
		"next_stack_id": next_stack_id,
		"fog": fog_rows,
	}


static func from_dict(data: Dictionary) -> RefCounted:
	var state: RefCounted = load("res://src/sim/game_state.gd").new()
	state.year = int(data.get("year", state.year))
	state.season_index = int(data.get("season_index", state.season_index))
	state.turn = int(data.get("turn", state.turn))
	state.player = str(data.get("player", state.player))
	state._rng.state = str(data.get("rng_state", "0")).to_int()
	state.map = HexMap.from_dict(data.get("map", {}))
	for entry in data.get("stacks", []):
		var units: Array = []
		for unit in entry["units"]:
			units.append({
				"type": str(unit["type"]),
				"health": int(unit["health"]),
				"moves_left": int(unit["moves_left"]),
			})
		var id := int(entry["id"])
		state.stacks[id] = {
			"id": id,
			"owner": str(entry["owner"]),
			"hex": Vector2i(int(entry["hex"][0]), int(entry["hex"][1])),
			"general": str(entry["general"]),
			"units": units,
		}
	state.next_stack_id = int(data.get("next_stack_id", 1))
	var fog_rows: Dictionary = data.get("fog", {})
	for faction in fog_rows:
		var text := str(fog_rows[faction])
		var values := PackedByteArray()
		values.resize(text.length())
		for i in text.length():
			values[i] = text.unicode_at(i) - 48
		state.fog[faction] = values
	return state
