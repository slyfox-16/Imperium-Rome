extends RefCounted
## The incorporation ladder: how far a conquered city has been taken into the
## Roman system.
##
## `city["status"]` is a rung from `data/incorporation.json`, or "" for a
## city its owner founded, which has no rung. `city["status_since"]` is the
## turn the rung began. A rung sets the share of taxes and of citizen
## manpower the owner gets, how fast the people romanize, and public order.

const Content := preload("res://src/sim/content.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")

const FILE := "res://data/incorporation.json"


static func rungs() -> Dictionary:
	return Content.load_json(FILE)


## The rung of a city as its data, or {} for a city with none.
static func rung_of(city: Dictionary) -> Dictionary:
	return rungs().get(str(city.get("status", "")), {})


static func tax_percent(city: Dictionary) -> int:
	return int(rung_of(city).get("tax_percent", 100))


static func manpower_percent(city: Dictionary) -> int:
	return int(rung_of(city).get("manpower_percent", 100))


static func romanize_bonus(city: Dictionary) -> int:
	return int(rung_of(city).get("romanize", 0))


## Public order from the rung itself, from being held on a low rung too long,
## and from a province with no garrison: [{label, public_order}].
static func order_effects(state: RefCounted, city: Dictionary) -> Array:
	var rung := rung_of(city)
	var effects: Array = []
	if rung.is_empty():
		return effects
	if int(rung["public_order"]) != 0:
		effects.append({"label": str(rung["name"]), "public_order": int(rung["public_order"])})
	var held: int = state.turn - int(city.get("status_since", state.turn))
	var patience: int = Content.rule("incorporation_patience")
	if bool(rung.get("restless", false)) and held > patience:
		@warning_ignore("integer_division")
		var anger: int = mini(Content.rule("incorporation_max_unrest"), 1 + (held - patience) / Content.rule("incorporation_unrest_every"))
		effects.append({"label": "Denied citizenship for %d turns" % held, "public_order": -anger})
	if bool(rung.get("needs_garrison", false)):
		var garrisoned := false
		for id in state.stacks:
			garrisoned = garrisoned or (state.stacks[id]["hex"] == city["hex"] and state.stacks[id]["owner"] == city["owner"])
		if not garrisoned:
			effects.append({"label": "No garrison in the province", "public_order": -Content.rule("province_ungarrisoned_unrest")})
	return effects


## Puts a freshly conquered city on its first rung: ally in Italy, province
## outside it.
static func conquer(state: RefCounted, city: Dictionary) -> void:
	var region: String = state.map.region_at(city["hex"])
	var in_italy := true
	if region != "":
		in_italy = bool(state.map.regions[region].get("italy", true))
	city["status"] = "ally" if in_italy else "province"
	city["status_since"] = state.turn


## Why a city cannot be raised to its next rung, or "".
static func promote_error(state: RefCounted, city: Dictionary) -> String:
	var rung := rung_of(city)
	if rung.is_empty() or str(rung["next"]) == "":
		return "already part of Rome"
	if int(city.get("foreign_percent", 0)) > int(rung["max_foreign_percent"]):
		return "its people are still %d%% foreign; %d%% or less is needed" % [int(city["foreign_percent"]), int(rung["max_foreign_percent"])]
	if int(state.stockpiles.get(city["owner"], {}).get("culture", 0)) < int(rung["cost"]):
		return "needs %d culture" % int(rung["cost"])
	return ""


## Raises a city one rung, paid for in culture. Returns {ok, error}.
static func promote(state: RefCounted, city_id: int) -> Dictionary:
	if not state.cities.has(city_id):
		return {"ok": false, "error": "no such city"}
	var city: Dictionary = state.cities[city_id]
	var error := promote_error(state, city)
	if error != "":
		return {"ok": false, "error": error}
	var rung := rung_of(city)
	state.stockpiles[city["owner"]]["culture"] -= int(rung["cost"])
	city["status"] = str(rung["next"])
	city["status_since"] = state.turn
	state.add_log("%s now holds %s." % [city["name"], str(rungs()[city["status"]]["name"]).to_lower()])
	return {"ok": true, "error": ""}


## The patron a faction is a client of, or "".
static func patron_of(state: RefCounted, faction: String) -> String:
	return str(state.realm.get(faction, {}).get("client_of", ""))


## Whether a faction at war with `patron` would become its client kingdom:
## its home lies outside Italy and it has half the patron's strength or less.
static func accepts_client(state: RefCounted, faction: String, patron: String) -> bool:
	if not Diplomacy.at_war(state, faction, patron) or patron_of(state, faction) != "":
		return false
	var outside_italy := false
	for id in state.map.regions:
		var region: Dictionary = state.map.regions[id]
		if region["owner"] == faction and not bool(region.get("italy", true)):
			outside_italy = true
	return outside_italy and Diplomacy.strength(state, faction) * 2 <= Diplomacy.strength(state, patron)


## Ends the war and makes `faction` a client kingdom of `patron`: an ally that
## pays tribute every turn. Returns {ok, error}.
static func make_client(state: RefCounted, patron: String, faction: String) -> Dictionary:
	if not accepts_client(state, faction, patron):
		return {"ok": false, "error": "%s refuses" % Diplomacy.name_of(faction)}
	Diplomacy.make_peace(state, patron, faction)
	Diplomacy.form_alliance(state, patron, faction)
	state.realm_of(faction)["client_of"] = patron
	state.add_log("%s became a client kingdom of %s." % [Diplomacy.name_of(faction), Diplomacy.name_of(patron)])
	return {"ok": true, "error": ""}


## Each client pays its patron `tribute_per_city` wealth for every city it
## holds, as far as its treasury allows. A client whose alliance has ended
## is a client no longer.
static func pay_tribute(state: RefCounted) -> void:
	var factions: Array = state.realm.keys()
	factions.sort()
	for faction in factions:
		var patron := patron_of(state, faction)
		if patron == "":
			continue
		if Diplomacy.status(state, faction, patron) != Diplomacy.ALLIANCE or not state.stockpiles.has(patron):
			state.realm[faction].erase("client_of")
			continue
		var cities := 0
		for id in state.cities:
			if state.cities[id]["owner"] == faction:
				cities += 1
		var tribute: int = mini(cities * Content.rule("tribute_per_city"), int(state.stockpiles.get(faction, {}).get("wealth", 0)))
		if tribute > 0:
			state.stockpiles[faction]["wealth"] -= tribute
			state.stockpiles[patron]["wealth"] += tribute
