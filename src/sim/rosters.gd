extends RefCounted
## Which people raises which units.
##
## A unit in `data/units.json` may name a `roster`, the people it belongs to,
## such as "celtic". A faction in `data/factions.json` lists the rosters it
## raises as its own. A unit with no roster is open to everyone.
##
## A region of the map names the `people` who live there. A unit marked
## `auxiliary` can also be raised by a foreign owner in a city of that
## people: Rome raises Numidian cavalry in Numidia. Auxiliaries are drawn
## from the city's foreigners.

const Content := preload("res://src/sim/content.gd")

const DEFAULT: Array = ["italic"]


## The rosters a faction raises as its own: those of `data/factions.json`
## and any it has gained in play, kept in its realm data under "rosters".
static func of_faction(state: RefCounted, faction: String) -> Array:
	var own: Array = Content.factions().get(faction, {}).get("rosters", DEFAULT)
	var gained: Array = state.realm.get(faction, {}).get("rosters", []) if state != null else []
	return own if gained.is_empty() else own + gained


## Gives a faction another roster for the rest of the game.
static func add(state: RefCounted, faction: String, roster: String) -> void:
	var realm: Dictionary = state.realm_of(faction)
	if not realm.has("rosters"):
		realm["rosters"] = []
	if not of_faction(state, faction).has(roster):
		realm["rosters"].append(roster)


## The people of the region a city stands in, or "".
static func people_of(state: RefCounted, city: Dictionary) -> String:
	var region: String = state.map.region_at(city["hex"])
	return "" if region == "" else str(state.map.regions[region].get("people", ""))


static func is_own(state: RefCounted, faction: String, unit: String) -> bool:
	var roster := str(Content.units()[unit].get("roster", ""))
	return roster == "" or of_faction(state, faction).has(roster)


## Why a city cannot raise a unit type for its owner, or "".
static func unit_error(state: RefCounted, city: Dictionary, unit: String) -> String:
	if is_own(state, city["owner"], unit):
		return ""
	var def: Dictionary = Content.units()[unit]
	if bool(def.get("auxiliary", false)) and str(def["roster"]) == people_of(state, city):
		return ""
	return "not raised here"


## The class a unit is drawn from when a faction raises it: its own class,
## or the foreigners when it is an auxiliary of another people.
static func class_of(state: RefCounted, faction: String, unit: String) -> String:
	return str(Content.units()[unit].get("class", "")) if is_own(state, faction, unit) else "foreigners"


## The fighting units of a faction's own rosters, in the order of the data
## file. Support units are left out.
static func units_of(state: RefCounted, faction: String) -> Array:
	var result: Array = []
	var all: Dictionary = Content.units()
	var own := of_faction(state, faction)
	for id in all:
		# Roman units are raised under the reforms; a faction that also has
		# an older roster starts from that one.
		if all[id].has("needs_reform") or str(all[id].get("line", "")) == "support":
			continue
		if own.has(str(all[id].get("roster", ""))) and str(all[id].get("class", "")) != "foreigners":
			result.append(id)
	return result


## Units for the first garrison of a city of a faction: the cheaper units of
## its first roster, in turn.
static func garrison(state: RefCounted, faction: String, size: int) -> Array:
	var pool: Array = []
	var all: Dictionary = Content.units()
	var first: String = str(of_faction(state, faction)[0])
	for id in units_of(state, faction):
		if str(all[id].get("roster", "")) == first and int(all[id]["cost"]) < 50:
			pool.append(id)
	var result: Array = []
	for index in size:
		if not pool.is_empty():
			result.append(pool[index % pool.size()])
	return result
