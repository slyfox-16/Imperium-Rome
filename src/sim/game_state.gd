extends RefCounted
## The whole state of one campaign. The single source of truth for the rules.
##
## Rules read and change this object and nothing else. The presentation layer
## reads it and sends commands; it never changes state directly. Everything in
## here must survive to_dict() / from_dict() so that saving and loading work.

const SEASONS: Array[String] = ["spring", "summer", "autumn", "winter"]
const SAVE_VERSION := 1

## Years are negative for BC, so -509 is 509 BC. There is no year 0.
var year: int = -509
var season_index: int = 0
var turn: int = 1


func season() -> String:
	return SEASONS[season_index]


## Advance one turn. One turn is one season, so four turns make a year.
func end_turn() -> void:
	turn += 1
	season_index += 1
	if season_index >= SEASONS.size():
		season_index = 0
		year += 1
		if year == 0:
			year = 1


func date_label() -> String:
	var era := "BC" if year < 0 else "AD"
	return "%s, %d %s" % [season().capitalize(), absi(year), era]


func to_dict() -> Dictionary:
	return {
		"save_version": SAVE_VERSION,
		"year": year,
		"season_index": season_index,
		"turn": turn,
	}


static func from_dict(data: Dictionary) -> RefCounted:
	var state: RefCounted = load("res://src/sim/game_state.gd").new()
	state.year = int(data.get("year", state.year))
	state.season_index = int(data.get("season_index", state.season_index))
	state.turn = int(data.get("turn", state.turn))
	return state
