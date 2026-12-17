extends RefCounted
## Offers between factions beyond war, peace and alliance: trade agreements,
## guarantees, demands for money and the terms of a peace. What is agreed is
## stored through `diplomacy.gd`; this script decides who accepts what.

const Content := preload("res://src/sim/content.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Emergence := preload("res://src/sim/emergence.gd")
const Hex := preload("res://src/sim/hex.gd")

## Peace terms the winner can ask for, with the advantage each one needs.
const TERMS := ["white", "indemnity", "tribute", "cede"]


static func city_count(state: RefCounted, faction: String) -> int:
	var count := 0
	for id in state.cities:
		if state.cities[id]["owner"] == faction:
			count += 1
	return count


static func wealth_of(state: RefCounted, faction: String) -> int:
	return int(state.stockpiles.get(faction, {}).get("wealth", 0))


## Fewest hexes between a city of one faction and a city of the other, or -1
## when either has none.
static func distance_between(state: RefCounted, a: String, b: String) -> int:
	var best := -1
	for id in state.cities:
		if state.cities[id]["owner"] != a:
			continue
		for other in state.cities:
			if state.cities[other]["owner"] != b:
				continue
			var distance := Hex.distance(state.cities[id]["hex"], state.cities[other]["hex"])
			if best == -1 or distance < best:
				best = distance
	return best


static func in_reach(state: RefCounted, a: String, b: String) -> bool:
	var distance := distance_between(state, a, b)
	return distance != -1 and distance <= Content.rule("diplomacy_reach")


# --- Trade agreements ---------------------------------------------------

## Why `asker` cannot have a trade agreement with `faction`, or "".
static func trade_error(state: RefCounted, faction: String, asker: String) -> String:
	if faction == asker:
		return "no partner"
	if Diplomacy.at_war(state, faction, asker):
		return "at war"
	if Diplomacy.has_trade(state, faction, asker):
		return "already agreed"
	if not in_reach(state, faction, asker):
		return "too far away to trade"
	if Diplomacy.reputation(state, asker) < Content.rule("reputation_needed_for_treaties"):
		return "they do not trust our word"
	return ""


## Wealth a trade agreement brings each side every turn: `trade_agreement_income`
## for each city of the smaller partner, up to `trade_agreement_max_cities`.
static func trade_income(state: RefCounted, a: String, b: String) -> int:
	var cities := mini(city_count(state, a), city_count(state, b))
	return mini(cities, Content.rule("trade_agreement_max_cities")) * Content.rule("trade_agreement_income")


static func agree_trade(state: RefCounted, asker: String, faction: String) -> Dictionary:
	var error := trade_error(state, faction, asker)
	if error != "":
		return {"ok": false, "error": error}
	Diplomacy.treaty_for(state, asker, faction)["trade"] = state.turn
	Diplomacy.Trees.record(state, asker, "trade_agreed")
	Diplomacy.Trees.record(state, faction, "trade_agreed")
	state.add_log("%s and %s agreed to trade." % [Diplomacy.name_of(asker), Diplomacy.name_of(faction)])
	return {"ok": true, "error": ""}


## Ends a trade agreement by notice. This breaks no promise.
static func end_trade(state: RefCounted, a: String, b: String) -> Dictionary:
	if not Diplomacy.has_trade(state, a, b):
		return {"ok": false, "error": "no agreement"}
	Diplomacy.treaty_for(state, a, b).erase("trade")
	state.add_log("%s ended its trade agreement with %s." % [Diplomacy.name_of(a), Diplomacy.name_of(b)])
	return {"ok": true, "error": ""}


# --- Guarantees ---------------------------------------------------------

static func guarantee_error(state: RefCounted, guarantor: String, faction: String) -> String:
	if guarantor == faction:
		return "no one to protect"
	if Diplomacy.at_war(state, guarantor, faction):
		return "at war"
	if Diplomacy.guarantors_of(state, faction).has(guarantor):
		return "already guaranteed"
	if not in_reach(state, guarantor, faction):
		return "too far away to protect"
	return ""


## `guarantor` promises to go to war with whoever attacks `faction`.
static func guarantee(state: RefCounted, guarantor: String, faction: String) -> Dictionary:
	var error := guarantee_error(state, guarantor, faction)
	if error != "":
		return {"ok": false, "error": error}
	if not state.world.has("guarantees"):
		state.world["guarantees"] = {}
	if not state.world["guarantees"].has(faction):
		state.world["guarantees"][faction] = []
	state.world["guarantees"][faction].append(guarantor)
	state.add_log("%s guaranteed the freedom of %s." % [Diplomacy.name_of(guarantor), Diplomacy.name_of(faction)])
	return {"ok": true, "error": ""}


## Withdraws a guarantee by notice. This breaks no promise.
static func end_guarantee(state: RefCounted, guarantor: String, faction: String) -> Dictionary:
	if not Diplomacy.guarantors_of(state, faction).has(guarantor):
		return {"ok": false, "error": "no guarantee"}
	state.world["guarantees"][faction].erase(guarantor)
	state.add_log("%s withdrew its guarantee of %s." % [Diplomacy.name_of(guarantor), Diplomacy.name_of(faction)])
	return {"ok": true, "error": ""}


# --- Demands ------------------------------------------------------------

## Wealth `asker` would get from a demand on `faction`: `demand_per_city`
## for each of its cities, as far as its treasury goes.
static func demand_amount(state: RefCounted, faction: String) -> int:
	return mini(city_count(state, faction) * Content.rule("demand_per_city"), wealth_of(state, faction))


## Why `asker` cannot make a demand of `faction` now, or "".
static func demand_error(state: RefCounted, faction: String, asker: String) -> String:
	if Diplomacy.status(state, faction, asker) != Diplomacy.PEACE:
		return "only of a people at peace with us"
	if not in_reach(state, faction, asker):
		return "too far away to threaten"
	var last := int(Diplomacy.treaty(state, faction, asker).get("demanded", -1000))
	if state.turn - last < Content.rule("demand_cooldown_turns"):
		return "they were pressed only lately"
	return ""


## A faction pays when the one demanding is at least `demand_strength_percent`
## of its own strength and it has something to pay with.
static func accepts_demand(state: RefCounted, faction: String, asker: String) -> bool:
	if demand_error(state, faction, asker) != "" or demand_amount(state, faction) <= 0:
		return false
	return Diplomacy.strength(state, asker) * 100 >= Diplomacy.strength(state, faction) * Content.rule("demand_strength_percent")


## Makes the demand. Returns {ok, error, paid}: `ok` is false when the demand
## could not be made, `paid` is 0 when it was refused. Either way the
## demand costs the asker a little reputation.
static func demand(state: RefCounted, asker: String, faction: String) -> Dictionary:
	var error := demand_error(state, faction, asker)
	if error != "":
		return {"ok": false, "error": error, "paid": 0}
	var paid := demand_amount(state, faction) if accepts_demand(state, faction, asker) else 0
	Diplomacy.treaty_for(state, asker, faction)["demanded"] = state.turn
	Diplomacy.change_reputation(state, asker, -Content.rule("reputation_demand"))
	if paid > 0:
		_pay(state, faction, asker, paid)
		state.add_log("%s paid %d wealth on the demand of %s." % [Diplomacy.name_of(faction), paid, Diplomacy.name_of(asker)])
	else:
		state.add_log("%s refused the demand of %s." % [Diplomacy.name_of(faction), Diplomacy.name_of(asker)])
	return {"ok": true, "error": "", "paid": paid}


# --- Peace terms --------------------------------------------------------

## How far `asker` is ahead in its war with `faction`: 2 for each city taken
## (less those lost), 1 to 3 for greater strength (or the same against it),
## and 1 once the war has lasted `long_war_turns`.
static func advantage(state: RefCounted, asker: String, faction: String) -> int:
	var total := 2 * Diplomacy.war_score(state, asker, faction)
	var mine := Diplomacy.strength(state, asker)
	var theirs := Diplomacy.strength(state, faction)
	if mine >= theirs * 3:
		total += 3
	elif mine * 2 >= theirs * 3:
		total += 1
	elif theirs >= mine * 3:
		total -= 3
	elif theirs * 2 >= mine * 3:
		total -= 1
	if state.turn - Diplomacy.since(state, asker, faction) >= Content.rule("long_war_turns"):
		total += 1
	return total


## What `faction` would give under a term: {gold, turns, region, text}.
static func term_details(state: RefCounted, asker: String, faction: String, term: String) -> Dictionary:
	var cities := city_count(state, faction)
	match term:
		"indemnity":
			var gold := mini(cities * Content.rule("indemnity_per_city"), wealth_of(state, faction))
			return {"gold": gold, "text": "%d wealth at once" % gold}
		"tribute":
			var each: int = cities * Content.rule("tribute_per_city")
			return {"gold": each, "turns": Content.rule("peace_tribute_turns"), "text": "%d wealth a turn for %d turns" % [each, Content.rule("peace_tribute_turns")]}
		"cede":
			var region := _region_to_cede(state, asker, faction)
			if region == "":
				return {"region": "", "text": "nothing to cede"}
			return {"region": region, "text": "the city of %s" % state.map.regions[region]["settlement_name"]}
	return {"text": "nothing"}


## Why `faction` will not make peace with `asker` on this term, or "".
static func term_error(state: RefCounted, asker: String, faction: String, term: String) -> String:
	if not Diplomacy.at_war(state, asker, faction):
		return "not at war"
	if not TERMS.has(term):
		return "no such term"
	if state.turn - Diplomacy.since(state, asker, faction) < Content.rule("peace_min_war_turns"):
		return "the war has only begun"
	if term == "white":
		return "" if Diplomacy.accepts_peace(state, faction, asker) else "they think they are winning"
	var details := term_details(state, asker, faction, term)
	if term == "cede" and details["region"] == "":
		return "they have no city to spare"
	if term == "indemnity" and int(details["gold"]) <= 0:
		return "their treasury is empty"
	if advantage(state, asker, faction) < Content.rule("peace_weight_" + term):
		return "we are not far enough ahead"
	return ""


## Ends the war between the two on the given term. Returns {ok, error}.
static func make_peace(state: RefCounted, asker: String, faction: String, term: String) -> Dictionary:
	var error := term_error(state, asker, faction, term)
	if error != "":
		return {"ok": false, "error": error}
	var details := term_details(state, asker, faction, term)
	Diplomacy.make_peace(state, asker, faction)
	match term:
		"indemnity":
			_pay(state, faction, asker, int(details["gold"]))
			state.add_log("%s paid %s an indemnity of %d wealth." % [Diplomacy.name_of(faction), Diplomacy.name_of(asker), int(details["gold"])])
		"tribute":
			Diplomacy.treaty_for(state, asker, faction)["tribute"] = {"from": faction, "to": asker, "until": state.turn + int(details["turns"])}
			state.add_log("%s will pay tribute to %s for %d turns." % [Diplomacy.name_of(faction), Diplomacy.name_of(asker), int(details["turns"])])
		"cede":
			Emergence.transfer(state, details["region"], asker)
			state.add_log("%s ceded %s to %s." % [Diplomacy.name_of(faction), state.map.regions[details["region"]]["settlement_name"], Diplomacy.name_of(asker)])
	return {"ok": true, "error": ""}


# --- Every turn ---------------------------------------------------------

## Pays out trade agreements and tribute owed under a peace. At the end of
## winter reputations move one step back toward 0 and spent truces are
## forgotten.
static func end_turn(state: RefCounted) -> void:
	var treaties: Dictionary = state.world.get("treaties", {})
	var keys: Array = treaties.keys()
	keys.sort()
	var new_year: bool = state.season() == "winter"
	for key in keys:
		var entry: Dictionary = treaties[key]
		var pair: PackedStringArray = str(key).split("|")
		if entry.has("trade"):
			if city_count(state, pair[0]) == 0 or city_count(state, pair[1]) == 0:
				entry.erase("trade")
			else:
				var income := trade_income(state, pair[0], pair[1])
				for faction in pair:
					if state.stockpiles.has(faction):
						state.stockpiles[faction]["wealth"] += income
		if entry.has("tribute"):
			var tribute: Dictionary = entry["tribute"]
			if state.turn >= int(tribute["until"]) or Diplomacy.at_war(state, pair[0], pair[1]):
				entry.erase("tribute")
			else:
				_pay(state, str(tribute["from"]), str(tribute["to"]), city_count(state, str(tribute["from"])) * Content.rule("tribute_per_city"))
		if new_year and entry.has("truce_until") and int(entry["truce_until"]) <= state.turn:
			entry.erase("truce_until")
		if entry.is_empty():
			treaties.erase(key)
	if new_year:
		for faction in state.realm:
			var standing := Diplomacy.reputation(state, faction)
			if standing != 0:
				state.realm[faction]["reputation"] = standing + (1 if standing < 0 else -1)


# The city of `faction` nearest to a city of `asker`, never its last one.
static func _region_to_cede(state: RefCounted, asker: String, faction: String) -> String:
	if city_count(state, faction) < 2:
		return ""
	var best := ""
	var best_distance := 1 << 30
	var ids: Array = state.map.regions.keys()
	ids.sort()
	for id in ids:
		var region: Dictionary = state.map.regions[id]
		if region["owner"] != faction:
			continue
		for city_id in state.cities:
			if state.cities[city_id]["owner"] != asker:
				continue
			var distance := Hex.distance(state.cities[city_id]["hex"], region["settlement"])
			if distance < best_distance:
				best_distance = distance
				best = id
	return best


static func _pay(state: RefCounted, from: String, to: String, amount: int) -> void:
	var paid := mini(amount, wealth_of(state, from))
	if paid <= 0 or not state.stockpiles.has(to):
		return
	state.stockpiles[from]["wealth"] -= paid
	state.stockpiles[to]["wealth"] += paid
