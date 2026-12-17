extends RefCounted
## Money: taxes, trade routes, army upkeep and plunder.
##
## A faction's tax level is kept in its realm data as "tax". Wealth piles up
## in the faction's stockpile; upkeep is paid from it every turn.

const Hex := preload("res://src/sim/hex.gd")
const Content := preload("res://src/sim/content.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Trees := preload("res://src/sim/trees.gd")

const TAX_LEVELS: Array[String] = ["low", "normal", "high"]


static func tax_of(state: RefCounted, faction: String) -> String:
	return str(state.realm_of(faction).get("tax", "normal"))


## Sets a faction's tax level. Returns {ok, error}.
static func set_tax(state: RefCounted, faction: String, level: String) -> Dictionary:
	if not TAX_LEVELS.has(level):
		return {"ok": false, "error": "no such tax level"}
	state.realm_of(faction)["tax"] = level
	return {"ok": true, "error": ""}


## What the tax level does to a city whose other sources give `wealth`:
## {wealth, food, public_order}.
static func tax_effect(state: RefCounted, faction: String, wealth: int) -> Dictionary:
	var level: Dictionary = Content.rules()["tax_levels"][tax_of(state, faction)]
	@warning_ignore("integer_division")
	return {
		"wealth": maxi(0, wealth) * int(level["wealth_percent"]) / 100,
		"food": int(level["food"]),
		"public_order": int(level["public_order"]),
	}


## The cities a city trades with: the nearest cities within `trade_range`
## whose owners are not at war with its owner, one for the city itself and
## one more for a forum and for a market. Returns [{name, wealth}].
static func trade_routes(state: RefCounted, city: Dictionary) -> Array:
	var slots := 1
	if city["districts"].has("forum"):
		slots += 1
	if city["buildings"].has("market"):
		slots += 1
	var options: Array = []
	var reach: int = Content.rule("trade_range")
	var here: Vector2i = city["hex"]
	for id in state.cities:
		var other: Dictionary = state.cities[id]
		var distance := Hex.distance(here, other["hex"])
		if distance > reach or id == city["id"] or Diplomacy.at_war(state, city["owner"], other["owner"]):
			continue
		options.append([distance, id])
	options.sort()
	var routes: Array = []
	for entry in options.slice(0, slots):
		var other: Dictionary = state.cities[entry[1]]
		var wealth: int = Content.rule("trade_route_wealth")
		if other["owner"] != city["owner"]:
			wealth += Content.rule("trade_route_foreign_bonus")
		routes.append({"name": other["name"], "wealth": wealth})
	return routes


## Units a faction keeps for nothing: citizens serve at their own cost.
static func free_units(state: RefCounted, faction: String) -> int:
	var cities := 0
	for id in state.cities:
		if state.cities[id]["owner"] == faction:
			cities += 1
	return cities * Content.rule("free_units_per_city")


## Wealth a faction pays for its armies each turn.
static func upkeep(state: RefCounted, faction: String) -> int:
	var units := 0
	for id in state.stacks:
		if state.stacks[id]["owner"] == faction:
			units += state.stacks[id]["units"].size()
	var cost: int = maxi(0, units - free_units(state, faction)) * Content.rule("upkeep_per_unit")
	@warning_ignore("integer_division")
	return cost * maxi(0, 100 + Trees.bonus(state, faction, "upkeep_percent")) / 100


## Pays every faction's upkeep. A faction that cannot pay is left with
## nothing, and its unpaid troops lose health as men desert.
static func end_turn(state: RefCounted) -> void:
	var factions: Array = state.stockpiles.keys()
	factions.sort()
	for faction in factions:
		var cost := upkeep(state, faction)
		var realm: Dictionary = state.realm_of(faction)
		var was_unpaid := bool(realm.get("unpaid", false))
		if cost <= int(state.stockpiles[faction]["wealth"]):
			state.stockpiles[faction]["wealth"] -= cost
			realm["unpaid"] = false
			continue
		state.stockpiles[faction]["wealth"] = 0
		realm["unpaid"] = true
		if faction == state.player and not was_unpaid:
			state.add_log("The treasury is empty. Unpaid troops are deserting.")
		var ids: Array = state.stacks.keys()
		ids.sort()
		for id in ids:
			var stack: Dictionary = state.stacks[id]
			if stack["owner"] != faction:
				continue
			for unit in stack["units"]:
				unit["health"] = maxi(1, int(unit["health"]) - Content.rule("unpaid_attrition"))


## Wealth taken from a captured city.
static func plunder(state: RefCounted, city: Dictionary, by: String) -> int:
	var loot: int = int(city["population"]) * Content.rule("plunder_per_citizen")
	if state.stockpiles.has(by):
		state.stockpiles[by]["wealth"] += loot
	return loot
