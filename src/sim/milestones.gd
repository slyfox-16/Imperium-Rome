extends RefCounted
## Milestones stand in for victory. Each is a deed of the Roman people with
## the year Rome did it in history; the game records when the player does
## it. They are listed in `data/milestones.json` and judged for the player
## only. Reached milestones are kept in `state.world["milestones"]`:
## id -> {turn, year}.
##
## A milestone's `when` can ask for
##   cities_min: this many cities
##   italy: every region of Italy held, or held by a client
##   province: a city outside Italy
##   regions: all of these regions held, or held by a client
##   regions_min: this many regions held
##   empire: Rome is an Empire

const Content := preload("res://src/sim/content.gd")
const Incorporation := preload("res://src/sim/incorporation.gd")
const Government := preload("res://src/sim/government.gd")

const FILE := "res://data/milestones.json"


static func all() -> Dictionary:
	return Content.load_json(FILE)


static func reached(state: RefCounted) -> Dictionary:
	return state.world.get("milestones", {})


## "301 BC" or "AD 14".
static func year_label(year: int) -> String:
	return "%d BC" % -year if year < 0 else "AD %d" % year


## Years between two years of the calendar without a year 0.
static func years_between(from: int, to: int) -> int:
	var span := to - from
	if from < 0 and to > 0:
		span -= 1
	elif from > 0 and to < 0:
		span += 1
	return span


## How the player's date compares with history, as a phrase.
static func compared(id: String, year: int) -> String:
	var historical := int(all()[id]["year"])
	var ahead := years_between(year, historical)
	if ahead > 0:
		return "%d years ahead of history" % ahead
	if ahead < 0:
		return "%d years behind history" % -ahead
	return "in the very year of history"


static func is_met(state: RefCounted, id: String) -> bool:
	var when: Dictionary = all()[id]["when"]
	var me: String = state.player
	var held := 0
	var cities := 0
	var abroad := false
	var all_italy := true
	for region_id in state.map.regions:
		var region: Dictionary = state.map.regions[region_id]
		var mine := _holds(state, me, str(region["owner"]))
		held += 1 if region["owner"] == me else 0
		if bool(region.get("italy", true)) and not mine and region["owner"] != "":
			all_italy = false
	for city_id in state.cities:
		var city: Dictionary = state.cities[city_id]
		if city["owner"] == me:
			cities += 1
			var region: String = state.map.region_at(city["hex"])
			if region != "" and not bool(state.map.regions[region].get("italy", true)):
				abroad = true
	for key in when:
		var holds := true
		match key:
			"cities_min":
				holds = cities >= int(when[key])
			"regions_min":
				holds = held >= int(when[key])
			"italy":
				holds = all_italy and cities >= 2
			"province":
				holds = abroad
			"empire":
				holds = Government.is_empire(state, me)
			"regions":
				for region_id in when[key]:
					holds = holds and state.map.regions.has(region_id) and _holds(state, me, str(state.map.regions[region_id]["owner"]))
			_:
				push_error("Unknown milestone condition: %s" % key)
				holds = false
		if not holds:
			return false
	return true


## One turn: records every milestone the player has just reached.
static func end_turn(state: RefCounted) -> void:
	if state.player == "" or not state.world.has("milestones"):
		return
	var ids: Array = all().keys()
	ids.sort()
	for id in ids:
		if state.world["milestones"].has(id) or not is_met(state, id):
			continue
		state.world["milestones"][id] = {"turn": state.turn, "year": state.year}
		state.add_log("%s, %s: %s. Rome did it in %s." % [all()[id]["name"], year_label(state.year), compared(id, state.year), year_label(int(all()[id]["year"]))])


## Turns the chronicle on for a campaign.
static func start(state: RefCounted) -> void:
	state.world["milestones"] = {}


static func _holds(state: RefCounted, me: String, owner: String) -> bool:
	return owner == me or (owner != "" and Incorporation.patron_of(state, owner) == me)
