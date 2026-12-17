extends RefCounted
## Rules for cities: yields, growth, districts and the build queue.
##
## Cities are plain dictionaries stored in `GameState.cities` by id:
##   {id, name, owner, hex: Vector2i, population, food_stored,
##    production_stored, districts: {district id: Vector2i}, buildings: [ids],
##    queue: [{kind, id, hex}]}
## A queue item's kind is "district", "building" or "unit"; only districts
## use `hex`.

const Hex := preload("res://src/sim/hex.gd")
const Content := preload("res://src/sim/content.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Fog := preload("res://src/sim/fog.gd")
const Trees := preload("res://src/sim/trees.gd")
const Territory := preload("res://src/sim/territory.gd")
const Population := preload("res://src/sim/population.gd")
const Economy := preload("res://src/sim/economy.gd")
const Incorporation := preload("res://src/sim/incorporation.gd")
const Religion := preload("res://src/sim/religion.gd")
const Events := preload("res://src/sim/events.gd")
const Rosters := preload("res://src/sim/rosters.gd")
const Government := preload("res://src/sim/government.gd")
const Reforms := preload("res://src/sim/reforms.gd")
const GreatPeople := preload("res://src/sim/great_people.gd")

const YIELDS: Array[String] = ["food", "production", "wealth", "science", "culture", "favor", "public_order"]
## Yields that pile up in the faction's stockpile each turn.
const STOCKPILED: Array[String] = ["wealth", "science", "culture", "favor"]


## Adds a city and returns its id, or -1 when the hex cannot take one: it is
## not land, it lies in another settlement's territory, or another city is
## closer than `city_spacing` hexes. The city starts with its territory.
static func found(state: RefCounted, owner: String, name: String, hex: Vector2i, population: int = 1) -> int:
	if not state.map.is_land(hex):
		return -1
	var region: String = state.map.region_at(hex)
	if region != "" and state.map.regions[region]["settlement"] != hex:
		return -1
	for other in state.cities:
		if Hex.distance(state.cities[other]["hex"], hex) < Content.rule("city_spacing"):
			return -1
	var id: int = state.next_city_id
	state.next_city_id += 1
	state.cities[id] = {
		"id": id, "name": name, "owner": owner, "hex": hex,
		"population": maxi(1, population), "food_stored": 0, "production_stored": 0,
		"districts": {}, "buildings": [], "queue": [],
		"status": "", "status_since": state.turn,
	}
	Population.settle(state.cities[id])
	if not state.stockpiles.has(owner):
		state.stockpiles[owner] = _zero(STOCKPILED)
	Territory.claim_centre(state, state.cities[id])
	Territory.grow(state, state.cities[id])
	Trees.record_level(state, owner, "population", maxi(1, population))
	Fog.update(state, owner)
	return id


## Id of the city whose centre is on a hex, or -1.
static func at(state: RefCounted, hex: Vector2i) -> int:
	for id in state.cities:
		if state.cities[id]["hex"] == hex:
			return id
	return -1


## The tiles the citizens work: the best tiles of the city's territory, one
## per citizen, but not its own centre or a district.
static func worked_tiles(state: RefCounted, city: Dictionary) -> Array[Vector2i]:
	var candidates: Array = []
	for hex in Territory.hexes(state, city):
		if hex == city["hex"] or not _is_workable(state, city, hex):
			continue
		var yields := _terrain_yields(state, hex)
		var score: int = yields["food"] * 3 + yields["production"] * 2 + yields["wealth"]
		candidates.append([-score, state.map.index_of(hex), hex])
	candidates.sort()
	var result: Array[Vector2i] = []
	for entry in candidates.slice(0, int(city["population"])):
		result.append(entry[2])
	return result


## Where a city's yields come from, as a list of {label, yields}. The
## interface shows this list; `yields()` adds it up.
static func yield_sources(state: RefCounted, city: Dictionary) -> Array:
	var sources: Array = []
	var centre := _terrain_yields(state, city["hex"])
	var minimum: Dictionary = Content.rules()["city_centre_min_yields"]
	for key in minimum:
		centre[key] = maxi(centre[key], int(minimum[key]))
	var season_percent := int(Content.rules()["season_food_percent"][state.season()])
	@warning_ignore("integer_division")
	centre["food"] = centre["food"] * season_percent / 100
	sources.append({"label": "City centre", "yields": centre})

	var tiles := worked_tiles(state, city)
	var land := _zero(YIELDS)
	for hex in tiles:
		_add(land, _terrain_yields(state, hex))
	@warning_ignore("integer_division")
	land["food"] = land["food"] * season_percent / 100
	sources.append({"label": "Worked tiles (%d), %s harvest %d%%" % [tiles.size(), state.season(), season_percent], "yields": land})

	sources.append({"label": "The city itself", "yields": _filled(Content.rules()["city_base_yields"], 1)})
	sources.append({
		"label": "Citizens (%d)" % city["population"],
		"yields": _filled(Content.rules()["city_yields_per_citizen"], int(city["population"])),
	})
	for building in city["buildings"]:
		var def: Dictionary = Content.buildings()[building]
		sources.append({"label": def["name"], "yields": _filled(def["yields"], 1)})
	for bonus in Trees.city_bonuses(state, city["owner"]):
		sources.append({"label": bonus["label"], "yields": _filled(bonus["yields"], 1)})
	for bonus in GreatPeople.city_bonuses(state, city["owner"]):
		sources.append({"label": bonus["label"], "yields": _filled(bonus["yields"], 1)})
	for bonus in Religion.city_bonuses(state, city["owner"]):
		sources.append({"label": bonus["label"], "yields": _filled(bonus["yields"], 1)})
	for bonus in Events.city_bonuses(state, city["owner"]):
		sources.append({"label": bonus["label"], "yields": _filled(bonus["yields"], 1)})
	for bonus in Government.city_bonuses(state, city["owner"]):
		sources.append({"label": bonus["label"], "yields": _filled(bonus["yields"], 1)})
	var routes := Economy.trade_routes(state, city)
	if not routes.is_empty():
		var trade := _zero(YIELDS)
		var names := PackedStringArray()
		for route in routes:
			trade["wealth"] += int(route["wealth"])
			names.append(str(route["name"]))
		sources.append({"label": "Trade with %s" % ", ".join(names), "yields": trade})
	var before_tax := _zero(YIELDS)
	for source in sources:
		_add(before_tax, source["yields"])
	if Incorporation.tax_percent(city) < 100:
		var kept := _zero(YIELDS)
		@warning_ignore("integer_division")
		kept["wealth"] = -(maxi(0, before_tax["wealth"]) * (100 - Incorporation.tax_percent(city)) / 100)
		sources.append({"label": "%s: pays no taxes" % Incorporation.rung_of(city)["name"], "yields": kept})
		before_tax["wealth"] += kept["wealth"]
	for effect in Incorporation.order_effects(state, city):
		var order := _zero(YIELDS)
		order["public_order"] = int(effect["public_order"])
		sources.append({"label": effect["label"], "yields": order})
	var tax := Economy.tax_effect(state, city["owner"], before_tax["wealth"])
	if tax["wealth"] != 0 or tax["food"] != 0 or tax["public_order"] != 0:
		sources.append({"label": "Taxes: %s" % Economy.tax_of(state, city["owner"]), "yields": _filled(tax, 1)})
	sources.append_array(_class_sources(city, sources))
	return sources


# What the state of the classes costs a city. A class with men missing does
# its work worse: patricians science and culture, plebeians wealth and
# production, proletarii food. Foreigners lower public order.
static func _class_sources(city: Dictionary, sources: Array) -> Array:
	var total := _zero(YIELDS)
	for source in sources:
		_add(total, source["yields"])
	var result: Array = []
	var effects := {
		"patricians": {"science": 2, "culture": 2},
		"plebeians": {"wealth": 2, "production": 4},
		"proletarii": {"food": 4},
	}
	for id in effects:
		var missing := Population.missing_percent(city, id)
		var loss := _zero(YIELDS)
		var any := false
		for key in effects[id]:
			@warning_ignore("integer_division")
			loss[key] = -(maxi(0, total[key]) * missing / 100 / int(effects[id][key]))
			any = any or loss[key] != 0
		if any:
			result.append({"label": "%s away or lost (%d%%)" % [id.capitalize(), missing], "yields": loss})
	@warning_ignore("integer_division")
	var unrest: int = int(city.get("foreign_percent", 0)) / Content.rule("foreign_percent_per_order")
	if unrest > 0:
		var order := _zero(YIELDS)
		order["public_order"] = -unrest
		result.append({"label": "Foreigners (%d%% of the people)" % int(city["foreign_percent"]), "yields": order})
	return result


## Total yields of a city per turn. Public order is a level, not an income.
static func yields(state: RefCounted, city: Dictionary) -> Dictionary:
	var total := _zero(YIELDS)
	for source in yield_sources(state, city):
		_add(total, source["yields"])
	return total


## Food left each turn after the citizens have eaten.
static func food_surplus(state: RefCounted, city: Dictionary) -> int:
	return yields(state, city)["food"] - int(city["population"]) * Content.rule("food_per_citizen")


## Food a city must store to gain a citizen.
static func growth_threshold(city: Dictionary) -> int:
	var citizens := int(city["population"])
	return Content.rule("growth_base") + Content.rule("growth_per_citizen") * citizens + Content.rule("growth_per_citizen_squared") * citizens * citizens


## Production needed for a queue item, or -1 when it is unknown.
static func cost_of(item: Dictionary) -> int:
	var table := _table(str(item.get("kind", "")))
	if not table.has(item.get("id", "")):
		return -1
	return int(table[item["id"]]["cost"])


## Why an item cannot be added to a city's queue, or "" when it can.
static func queue_error(state: RefCounted, city: Dictionary, item: Dictionary) -> String:
	if cost_of(item) < 0:
		return "unknown item"
	var id: String = item["id"]
	var locked := Trees.locked_by(state, city["owner"], item["kind"], id)
	if locked != "":
		return "needs %s" % locked
	match item["kind"]:
		"district":
			if city["districts"].has(id) or _queued(city, "district", id):
				return "already has this district"
			var hex: Vector2i = item.get("hex", city["hex"])
			if hex == city["hex"] or state.map.region_at(hex) != Territory.region_of(state, city) or state.map.region_at(hex) == "":
				return "not in the city's territory"
			if not state.map.is_land(hex) or not _is_workable(state, city, hex):
				return "tile cannot take a district"
			for queued in city["queue"]:
				if queued["kind"] == "district" and queued["hex"] == hex:
					return "tile cannot take a district"
		"unit":
			var def: Dictionary = Content.units()[id]
			var roster_error := Rosters.unit_error(state, city, id)
			if roster_error != "":
				return roster_error
			var reform_error := Reforms.unit_error(state, city["owner"], id)
			if reform_error != "":
				return reform_error
			var drawn_from := Rosters.class_of(state, city["owner"], id)
			var needed := int(def.get("headcount", 0))
			for queued in city["queue"]:
				if queued["kind"] == "unit" and Rosters.class_of(state, city["owner"], queued["id"]) == drawn_from:
					needed += int(Content.units()[queued["id"]].get("headcount", 0))
			if needed > int(city["manpower"].get(drawn_from, 0)):
				return "not enough %s" % drawn_from
		"building":
			if city["buildings"].has(id) or _queued(city, "building", id):
				return "already has this building"
			var district: String = Content.buildings()[id]["district"]
			if not city["districts"].has(district) and not _queued(city, "district", district):
				return "needs a %s" % str(Content.districts()[district]["name"]).to_lower()
	return ""


## Adds an item to the end of a city's build queue.
## Returns {ok, error}.
static func enqueue(state: RefCounted, city_id: int, item: Dictionary) -> Dictionary:
	if not state.cities.has(city_id):
		return {"ok": false, "error": "no such city"}
	var city: Dictionary = state.cities[city_id]
	var error := queue_error(state, city, item)
	if error != "":
		return {"ok": false, "error": error}
	var entry := {"kind": item["kind"], "id": item["id"], "hex": item.get("hex", city["hex"])}
	city["queue"].append(entry)
	return {"ok": true, "error": ""}


## Removes the item at `index` from a city's queue, along with any building
## that was waiting for a district removed this way.
static func dequeue(state: RefCounted, city_id: int, index: int) -> bool:
	if not state.cities.has(city_id):
		return false
	var city: Dictionary = state.cities[city_id]
	if index < 0 or index >= city["queue"].size():
		return false
	var removed: Dictionary = city["queue"][index]
	city["queue"].remove_at(index)
	if removed["kind"] == "district":
		city["queue"] = city["queue"].filter(func(item: Dictionary) -> bool:
			return item["kind"] != "building" or Content.buildings()[item["id"]]["district"] != removed["id"])
	return true


## True while an enemy army lays siege to the city. A besieged city builds
## at `siege_production_percent` of its usual speed.
static func is_besieged(state: RefCounted, city: Dictionary) -> bool:
	var region := Territory.region_of(state, city)
	return region != "" and state.sieges.has(region)


## One turn for every city: stockpiles, growth and the build queue.
static func end_turn(state: RefCounted) -> void:
	var ids: Array = state.cities.keys()
	ids.sort()
	for id in ids:
		var city: Dictionary = state.cities[id]
		var income := yields(state, city)
		var stockpile: Dictionary = state.stockpiles[city["owner"]]
		for key in STOCKPILED:
			stockpile[key] += income[key]
		_grow(state, city, income)
		Population.end_turn(city)
		var production: int = income["production"]
		if income["public_order"] < 0:
			# Unrest: riots and strikes slow all work.
			@warning_ignore("integer_division")
			production = production * Content.rule("unrest_production_percent") / 100
		if is_besieged(state, city):
			@warning_ignore("integer_division")
			production = production * Content.rule("siege_production_percent") / 100
		_build(state, city, production, stockpile)
	for faction in state.fog:
		Fog.update(state, faction)


static func _grow(state: RefCounted, city: Dictionary, income: Dictionary) -> void:
	city["food_stored"] += income["food"] - int(city["population"]) * Content.rule("food_per_citizen")
	if city["food_stored"] >= growth_threshold(city):
		city["food_stored"] -= growth_threshold(city)
		city["population"] += 1
		Territory.grow(state, city)
		Trees.record_level(state, city["owner"], "population", int(city["population"]))
	elif city["food_stored"] < 0:
		city["food_stored"] = 0
		city["population"] = maxi(1, int(city["population"]) - 1)


static func _build(state: RefCounted, city: Dictionary, production: int, stockpile: Dictionary) -> void:
	var queue: Array = city["queue"]
	if queue.is_empty():
		@warning_ignore("integer_division")
		stockpile["wealth"] += production * Content.rule("idle_production_to_wealth_percent") / 100
		return
	city["production_stored"] += production
	while not queue.is_empty():
		var item: Dictionary = queue[0]
		var cost := cost_of(item)
		if city["production_stored"] < cost or not _complete(state, city, item):
			break
		city["production_stored"] -= cost
		queue.remove_at(0)


# Puts a finished item into the world. False when it has to wait, as a unit
# does while the stack on the city is full.
static func _complete(state: RefCounted, city: Dictionary, item: Dictionary) -> bool:
	match item["kind"]:
		"district":
			city["districts"][item["id"]] = item["hex"]
			Trees.record(state, city["owner"], "district_built:%s" % item["id"])
		"building":
			city["buildings"].append(item["id"])
			Trees.record(state, city["owner"], "building_built:%s" % item["id"])
		"unit":
			var def: Dictionary = Content.units()[item["id"]]
			var stack_id := Stacks.at(state, city["hex"])
			if stack_id != -1:
				var holder: Dictionary = state.stacks[stack_id]
				if holder["owner"] != city["owner"] or holder["units"].size() >= Content.rule("stack_cap"):
					return false
			# The men come from the unit's class; it waits while they are lacking.
			if not Population.draw(city, Rosters.class_of(state, city["owner"], str(item["id"])), int(def.get("headcount", 0))):
				return false
			var unit := Stacks.new_unit(item["id"])
			unit["home"] = int(city["id"])
			if stack_id == -1:
				stack_id = Stacks.create(state, city["owner"], city["hex"], [item["id"]])
				state.stacks[stack_id]["units"] = [unit]
			else:
				state.stacks[stack_id]["units"].append(unit)
	return true


static func _is_workable(state: RefCounted, city: Dictionary, hex: Vector2i) -> bool:
	if not state.map.has(hex) or city["districts"].values().has(hex):
		return false
	return state.map.region_at(hex) == Territory.region_of(state, city)


static func _queued(city: Dictionary, kind: String, id: String) -> bool:
	for item in city["queue"]:
		if item["kind"] == kind and item["id"] == id:
			return true
	return false


static func _table(kind: String) -> Dictionary:
	match kind:
		"district":
			return Content.districts()
		"building":
			return Content.buildings()
		"unit":
			return Content.units()
	return {}


static func _terrain_yields(state: RefCounted, hex: Vector2i) -> Dictionary:
	return _filled(Content.terrain()[state.map.terrain_at(hex)]["yields"], 1)


static func _zero(keys: Array[String]) -> Dictionary:
	var result := {}
	for key in keys:
		result[key] = 0
	return result


static func _filled(partial: Dictionary, times: int) -> Dictionary:
	var result := _zero(YIELDS)
	for key in partial:
		result[key] = int(partial[key]) * times
	return result


static func _add(total: Dictionary, extra: Dictionary) -> void:
	for key in extra:
		total[key] += extra[key]
