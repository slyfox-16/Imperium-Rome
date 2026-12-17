extends RefCounted
## The whole state of one campaign. The single source of truth for the rules.
##
## Rules read and change this object and nothing else. The presentation layer
## reads it and sends commands; it never changes state directly. Everything in
## here must survive to_dict() / from_dict() so that saving and loading work.

const HexMap := preload("res://src/sim/hex_map.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Fog := preload("res://src/sim/fog.gd")
const Cities := preload("res://src/sim/cities.gd")
const Combat := preload("res://src/sim/combat.gd")
const AI := preload("res://src/sim/ai.gd")
const Trees := preload("res://src/sim/trees.gd")
const Supply := preload("res://src/sim/supply.gd")
const Economy := preload("res://src/sim/economy.gd")
const Incorporation := preload("res://src/sim/incorporation.gd")
const Religion := preload("res://src/sim/religion.gd")
const Reforms := preload("res://src/sim/reforms.gd")
const GreatPeople := preload("res://src/sim/great_people.gd")
const Senate := preload("res://src/sim/senate.gd")
const Events := preload("res://src/sim/events.gd")
const Emergence := preload("res://src/sim/emergence.gd")
const Government := preload("res://src/sim/government.gd")
const Milestones := preload("res://src/sim/milestones.gd")
const Treaties := preload("res://src/sim/treaties.gd")
const Tutorial := preload("res://src/sim/tutorial.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Content := preload("res://src/sim/content.gd")

const SEASONS: Array[String] = ["spring", "summer", "autumn", "winter"]
const SAVE_VERSION := 8
const MAX_LOG := 60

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
## Cities by id. See cities.gd for the shape of a city.
var cities: Dictionary = {}
var next_city_id: int = 1
## Wealth, science, culture and favor held by each faction that has a city.
var stockpiles: Dictionary = {}
## Progress in the tech and culture trees per faction. See trees.gd.
var research: Dictionary = {}
## Wars and alliances between factions. See diplomacy.gd.
var relations: Dictionary = {}
## Everything else a faction has decided or earned, by faction: tax level,
## patron gods, the Senate and so on. Plain values only; each rule module
## documents the keys it keeps here. Use `realm_of()`.
var realm: Dictionary = {}
## The same for things that belong to no faction, such as events that have
## happened.
var world: Dictionary = {}
## Sieges under way by region id: {by, turns}. See combat.gd.
## Which stack stands on which hex. A cache that `Stacks.at` keeps; it is
## not saved. Code that moves a stack by hand sets `stack_index_ok` false.
var stack_index: Dictionary = {}
var stack_index_ok := false
var sieges: Dictionary = {}
## Reports of the most recent battles, oldest first. See combat.gd.
var battles: Array = []
## Recent events as {turn, text}, oldest first.
var log: Array = []
## Fog of war values per tracked faction. See fog.gd.
var fog: Dictionary = {}
## Working list of the hexes each tracked faction sees now. Not saved.
var fog_in_sight: Dictionary = {}

var _rng := RandomNumberGenerator.new()


func _init() -> void:
	set_seed(0)


## A faction's realm data, made empty on first use.
func realm_of(faction: String) -> Dictionary:
	if not realm.has(faction):
		realm[faction] = {}
	return realm[faction]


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


## Records an event for the player to read.
func add_log(text: String) -> void:
	log.append({"turn": turn, "text": text})
	while log.size() > MAX_LOG:
		log.remove_at(0)


## Advance one turn. One turn is one season, so four turns make a year. The
## computer players move first, then cities produce and sieges advance.
func end_turn() -> void:
	AI.run(self)
	Cities.end_turn(self)
	Trees.end_turn(self)
	Combat.advance_sieges(self)
	Supply.end_turn(self)
	Reforms.end_turn(self, not Diplomacy.enemies_of(self, str(Content.rules()["reform_faction"])).is_empty())
	Senate.end_turn(self)
	Events.end_turn(self)
	Emergence.end_turn(self)
	Government.end_turn(self)
	Milestones.end_turn(self)
	GreatPeople.end_turn(self)
	Religion.end_turn(self)
	Incorporation.pay_tribute(self)
	Treaties.end_turn(self)
	Tutorial.end_turn(self)
	Economy.end_turn(self)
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
	var city_list: Array = []
	ids = cities.keys()
	ids.sort()
	for id in ids:
		var city: Dictionary = cities[id].duplicate(true)
		city["hex"] = [city["hex"].x, city["hex"].y]
		for district in city["districts"]:
			var hex: Vector2i = city["districts"][district]
			city["districts"][district] = [hex.x, hex.y]
		for item in city["queue"]:
			item["hex"] = [item["hex"].x, item["hex"].y]
		city_list.append(city)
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
		"cities": city_list,
		"next_city_id": next_city_id,
		"stockpiles": stockpiles.duplicate(true),
		"research": research.duplicate(true),
		"relations": relations.duplicate(true),
		"realm": realm.duplicate(true),
		"world": world.duplicate(true),
		"sieges": sieges.duplicate(true),
		"battles": battles.duplicate(true),
		"log": log.duplicate(true),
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
				"supplies": int(unit.get("supplies", Supply.full(str(unit["type"])))),
				"home": int(unit.get("home", -1)),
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
	for entry in data.get("cities", []):
		var districts := {}
		for district in entry["districts"]:
			districts[str(district)] = _hex(entry["districts"][district])
		var queue: Array = []
		for item in entry["queue"]:
			queue.append({"kind": str(item["kind"]), "id": str(item["id"]), "hex": _hex(item["hex"])})
		var buildings: Array = []
		for building in entry["buildings"]:
			buildings.append(str(building))
		var city_id := int(entry["id"])
		state.cities[city_id] = {
			"id": city_id,
			"name": str(entry["name"]),
			"owner": str(entry["owner"]),
			"hex": _hex(entry["hex"]),
			"population": int(entry["population"]),
			"food_stored": int(entry["food_stored"]),
			"production_stored": int(entry["production_stored"]),
			"districts": districts,
			"buildings": buildings,
			"queue": queue,
			"foreign_percent": int(entry.get("foreign_percent", 0)),
			"status": str(entry.get("status", "")),
			"status_since": int(entry.get("status_since", 1)),
			"manpower": _whole_numbers(entry.get("manpower", {})),
		}
	state.next_city_id = int(data.get("next_city_id", 1))
	var saved_stockpiles: Dictionary = data.get("stockpiles", {})
	for faction in saved_stockpiles:
		state.stockpiles[faction] = {}
		for key in saved_stockpiles[faction]:
			state.stockpiles[faction][key] = int(saved_stockpiles[faction][key])
	state.research = _whole_numbers(data.get("research", {}))
	var saved_relations: Dictionary = data.get("relations", {})
	for key in saved_relations:
		state.relations[key] = _whole_numbers(saved_relations[key])
	var saved_sieges: Dictionary = data.get("sieges", {})
	for key in saved_sieges:
		state.sieges[key] = {"by": str(saved_sieges[key]["by"]), "turns": int(saved_sieges[key]["turns"])}
	state.realm = _whole_numbers(data.get("realm", {}))
	state.world = _whole_numbers(data.get("world", {}))
	state.battles = _whole_numbers(data.get("battles", []))
	state.log = _whole_numbers(data.get("log", []))
	var fog_rows: Dictionary = data.get("fog", {})
	for faction in fog_rows:
		var text := str(fog_rows[faction])
		var values := PackedByteArray()
		values.resize(text.length())
		for i in text.length():
			values[i] = text.unicode_at(i) - 48
		state.fog[faction] = values
	return state


static func _hex(pair: Array) -> Vector2i:
	return Vector2i(int(pair[0]), int(pair[1]))


# JSON turns every number into a float. The numbers in reports and the log
# are all whole, so this turns them back.
static func _whole_numbers(value: Variant) -> Variant:
	if value is float:
		return int(value)
	if value is Array:
		var list: Array = []
		for item in value:
			list.append(_whole_numbers(item))
		return list
	if value is Dictionary:
		var result := {}
		for key in value:
			result[key] = _whole_numbers(value[key])
		return result
	return value
