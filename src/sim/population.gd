extends RefCounted
## Population classes: who lives in a city and who can be called to arms.
##
## A city's people are patricians, plebeians, proletarii and foreigners. Each
## class has a pool of manpower, stored in `city["manpower"]`, that fills up
## toward a capacity set by the city's size. Raising a unit and replacing its
## losses draws on the pool of the unit's class in its home city.
## `city["foreign_percent"]` is the share of the people who are not yet
## Roman in their ways: it is 100 after a conquest and falls over time.

const Content := preload("res://src/sim/content.gd")
const Incorporation := preload("res://src/sim/incorporation.gd")
const Rosters := preload("res://src/sim/rosters.gd")

const CLASSES: Array[String] = ["patricians", "plebeians", "proletarii", "foreigners"]


## Manpower each class of a city can hold. The city's rung on the
## incorporation ladder sets how much of its citizen manpower its owner gets.
static func capacity(city: Dictionary) -> Dictionary:
	var heads: int = int(city["population"]) * Content.rule("heads_per_citizen")
	var foreign := clampi(int(city.get("foreign_percent", 0)), 0, 100)
	var shares: Dictionary = Content.rules()["class_share_percent"]
	@warning_ignore("integer_division")
	var result := {"foreigners": heads * foreign / 100}
	for id in shares:
		@warning_ignore("integer_division")
		result[id] = heads * (100 - foreign) / 100 * int(shares[id]) / 100 * Incorporation.manpower_percent(city) / 100
	return result


## Gives a city its people: full pools for its size.
static func settle(city: Dictionary, foreign_percent: int = 0) -> void:
	city["foreign_percent"] = foreign_percent
	city["manpower"] = capacity(city)


## Percent of a class's capacity that is missing from its pool, 0 to 100.
static func missing_percent(city: Dictionary, id: String) -> int:
	var full := int(capacity(city)[id])
	if full <= 0:
		return 0
	@warning_ignore("integer_division")
	return clampi(100 - int(city["manpower"].get(id, 0)) * 100 / full, 0, 100)


## One turn: the foreigners take up Roman ways a little, and every pool moves
## toward its capacity by `manpower_growth_percent` of it.
static func end_turn(city: Dictionary) -> void:
	city["foreign_percent"] = maxi(0, int(city.get("foreign_percent", 0)) - Content.rule("romanize_percent_per_turn") - Incorporation.romanize_bonus(city))
	var full := capacity(city)
	for id in CLASSES:
		var now := int(city["manpower"].get(id, 0))
		@warning_ignore("integer_division")
		var step: int = maxi(1, int(full[id]) * Content.rule("manpower_growth_percent") / 100)
		city["manpower"][id] = mini(now + step, int(full[id])) if now <= int(full[id]) else maxi(now - step, int(full[id]))


## A conquered city: everyone in it is a foreigner to the new owner.
static func conquer(city: Dictionary) -> void:
	var total := 0
	for id in CLASSES:
		total += int(city["manpower"].get(id, 0))
		city["manpower"][id] = 0
	city["manpower"]["foreigners"] = total
	city["foreign_percent"] = 100


## Takes `heads` from a class of a city. False, and nothing taken, when the
## pool is too small.
static func draw(city: Dictionary, id: String, heads: int) -> bool:
	if int(city["manpower"].get(id, 0)) < heads:
		return false
	city["manpower"][id] = int(city["manpower"][id]) - heads
	return true


## The city a unit draws its replacements from: the one that raised it while
## its faction still holds it, and otherwise the faction's oldest city.
## -1 when the faction has no city.
static func home_of(state: RefCounted, owner: String, unit: Dictionary) -> int:
	var home := int(unit.get("home", -1))
	if state.cities.has(home) and state.cities[home]["owner"] == owner:
		return home
	var ids: Array = state.cities.keys()
	ids.sort()
	for id in ids:
		if state.cities[id]["owner"] == owner:
			return id
	return -1


## Health a unit can recover this turn, up to `wanted`, paid for from its
## class in its home city: a unit of `headcount` men needs that many for 100
## health. Units of a faction with no city recover freely.
static func replace_losses(state: RefCounted, owner: String, unit: Dictionary, wanted: int) -> int:
	wanted = mini(wanted, 100 - int(unit["health"]))
	if wanted <= 0:
		return 0
	var home := home_of(state, owner, unit)
	if home == -1:
		return wanted
	var def: Dictionary = Content.units()[unit["type"]]
	var headcount := int(def.get("headcount", 0))
	if headcount <= 0:
		return wanted
	var city: Dictionary = state.cities[home]
	var drawn_from := Rosters.class_of(state, owner, unit["type"])
	var pool := int(city["manpower"].get(drawn_from, 0))
	@warning_ignore("integer_division")
	var affordable: int = mini(wanted, pool * 100 / headcount)
	@warning_ignore("integer_division")
	city["manpower"][drawn_from] = pool - (affordable * headcount + 99) / 100
	return affordable
