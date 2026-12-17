extends RefCounted
## Historical events: moments that put a choice before the player.
##
## Events are content in `data/events.json`. Each has conditions (`when`),
## a chance per turn, and two or three choices with effects. Only the player
## gets events, and only in a campaign: `state.world["events"]` must exist.
## It holds:
##   "fired": event id -> the turn it last came up
##   "pending": the id of the event waiting for an answer, or ""
##
## One event at most waits at a time. If the player ends the turn without
## answering, the first choice he can afford is taken for him.
##
## A choice can leave a mood on the realm for some turns. Moods are kept in
## the faction's realm data under "moods": [{label, public_order, until}].

const Content := preload("res://src/sim/content.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Economy := preload("res://src/sim/economy.gd")
const Population := preload("res://src/sim/population.gd")
const Incorporation := preload("res://src/sim/incorporation.gd")
const Senate := preload("res://src/sim/senate.gd")
const Stacks := preload("res://src/sim/stacks.gd")

const EVENTS := "res://data/events.json"
const STOCKPILED: Array[String] = ["wealth", "science", "culture", "favor"]


## Every event by id.
static func events() -> Dictionary:
	return Content.load_json(EVENTS)


static func is_active(state: RefCounted) -> bool:
	return state.world.has("events")


## Turns events on for a campaign.
static func start(state: RefCounted) -> void:
	state.world["events"] = {"fired": {}, "pending": ""}


## The id of the event waiting for the player's answer, or "".
static func pending(state: RefCounted) -> String:
	return str(state.world.get("events", {}).get("pending", ""))


## Whether an event's conditions hold for the player now.
static func is_due(state: RefCounted, id: String) -> bool:
	var event: Dictionary = events()[id]
	var fired: Dictionary = state.world["events"]["fired"]
	if fired.has(id):
		if event.get("once", true):
			return false
		if state.turn - int(fired[id]) < int(event.get("cooldown", 40)):
			return false
	return _holds(state, state.player, event.get("when", {}))


## Why the player cannot take a choice of the pending event, or "".
static func choice_error(state: RefCounted, index: int) -> String:
	var id := pending(state)
	if id == "":
		return "no event is waiting"
	var choices: Array = events()[id]["choices"]
	if index < 0 or index >= choices.size():
		return "no such choice"
	var effects: Dictionary = choices[index].get("effects", {})
	for key in STOCKPILED:
		var change := int(effects.get(key, 0))
		if change < 0 and int(state.stockpiles.get(state.player, {}).get(key, 0)) < -change:
			return "needs %d %s" % [-change, key]
	return ""


## Answers the pending event. Returns {ok, error}.
static func choose(state: RefCounted, index: int) -> Dictionary:
	var error := choice_error(state, index)
	if error != "":
		return {"ok": false, "error": error}
	var id := pending(state)
	var event: Dictionary = events()[id]
	var choice: Dictionary = event["choices"][index]
	state.world["events"]["pending"] = ""
	_apply(state, state.player, event, choice.get("effects", {}))
	state.add_log("%s: %s" % [event["name"], choice["label"]])
	return {"ok": true, "error": ""}


## Yields every city of a faction gets from the moods events have left.
static func city_bonuses(state: RefCounted, faction: String) -> Array:
	var result: Array = []
	for mood in state.realm.get(faction, {}).get("moods", []):
		if int(mood["until"]) > state.turn:
			result.append({"label": mood["label"], "yields": {"public_order": int(mood["public_order"])}})
	return result


## One turn: an unanswered event answers itself, old moods end, and a new
## event may come up.
static func end_turn(state: RefCounted) -> void:
	if not is_active(state):
		return
	if pending(state) != "":
		var count: int = events()[pending(state)]["choices"].size()
		var taken := false
		for index in count:
			if choice_error(state, index) == "":
				choose(state, index)
				taken = true
				break
		if not taken:
			state.world["events"]["pending"] = ""
	for faction in state.realm:
		if state.realm[faction].has("moods"):
			var kept: Array = []
			for mood in state.realm[faction]["moods"]:
				if int(mood["until"]) > state.turn + 1:
					kept.append(mood)
			state.realm[faction]["moods"] = kept
	var ids: Array = events().keys()
	ids.sort()
	var due: Array = []
	for id in ids:
		if is_due(state, id) and state.random_int(1, 100) <= int(events()[id].get("chance", 100)):
			due.append([int(events()[id].get("when", {}).get("year_from", 9999)), id])
	if due.is_empty():
		return
	# Dated events come first, the oldest before the rest.
	due.sort()
	var chosen: String = due[0][1]
	state.world["events"]["pending"] = chosen
	state.world["events"]["fired"][chosen] = state.turn + 1
	state.add_log("%s." % events()[chosen]["name"])


static func _holds(state: RefCounted, faction: String, when: Dictionary) -> bool:
	var at_war := not Diplomacy.enemies_of(state, faction).is_empty()
	var cities: Array = _cities_of(state, faction)
	for key in when:
		var value: Variant = when[key]
		var holds := true
		match key:
			"year_from":
				holds = state.year >= int(value)
			"year_to":
				holds = state.year <= int(value)
			"season":
				holds = state.season() == str(value)
			"at_war":
				holds = at_war == bool(value)
			"tax":
				holds = Economy.tax_of(state, faction) == str(value)
			"cities_min":
				holds = cities.size() >= int(value)
			"wealth_min":
				holds = int(state.stockpiles.get(faction, {}).get("wealth", 0)) >= int(value)
			"support_below":
				holds = Senate.support(state, faction) < int(value)
			"support_from":
				holds = Senate.support(state, faction) >= int(value)
			"populares_from":
				holds = int(state.realm.get(faction, {}).get("senate", {}).get("populares", 0)) >= int(value)
			"plebeians_missing_from":
				holds = not cities.is_empty() and Population.missing_percent(cities[0], "plebeians") >= int(value)
			"subject_cities_min":
				var subjects := 0
				for city in cities:
					if not ["", "citizen"].has(str(city.get("status", ""))):
						subjects += 1
				holds = subjects >= int(value)
			_:
				push_error("Unknown event condition: %s" % key)
				holds = false
		if not holds:
			return false
	return true


static func _apply(state: RefCounted, faction: String, event: Dictionary, effects: Dictionary) -> void:
	var cities: Array = _cities_of(state, faction)
	for key in effects:
		var value: Variant = effects[key]
		match key:
			"wealth", "science", "culture", "favor":
				if state.stockpiles.has(faction):
					state.stockpiles[faction][key] = maxi(0, int(state.stockpiles[faction][key]) + int(value))
			"support":
				Senate.change_support(state, faction, int(value))
			"populares":
				if Senate.has_senate(state, faction):
					var senate: Dictionary = state.realm[faction]["senate"]
					senate["populares"] = clampi(int(senate["populares"]) + int(value), 0, 100)
			"mood":
				var realm: Dictionary = state.realm_of(faction)
				if not realm.has("moods"):
					realm["moods"] = []
				realm["moods"].append({
					"label": str(value.get("label", event["name"])),
					"public_order": int(value["public_order"]),
					"until": state.turn + int(value["turns"]),
				})
			"manpower_percent":
				# Percent of each class's capacity, added or lost in every city.
				for city in cities:
					var full: Dictionary = Population.capacity(city)
					for id in value:
						@warning_ignore("integer_division")
						var change: int = int(full.get(id, 0)) * int(value[id]) / 100
						city["manpower"][id] = clampi(int(city["manpower"].get(id, 0)) + change, 0, int(full.get(id, 0)))
			"units":
				# Raised at once in the capital, without drawing on its people.
				if cities.is_empty():
					continue
				var capital: Dictionary = cities[0]
				var stack_id: int = Stacks.at(state, capital["hex"])
				for type in value:
					if stack_id > 0 and state.stacks[stack_id]["owner"] == faction and state.stacks[stack_id]["units"].size() < Content.rule("stack_cap"):
						state.stacks[stack_id]["units"].append(Stacks.new_unit(str(type)))
					elif stack_id <= 0:
						stack_id = Stacks.create(state, faction, capital["hex"], [str(type)])
			_:
				push_error("Unknown event effect: %s" % key)


# A faction's cities, oldest first; the first is its capital.
static func _cities_of(state: RefCounted, faction: String) -> Array:
	var ids: Array = state.cities.keys()
	ids.sort()
	var result: Array = []
	for id in ids:
		if state.cities[id]["owner"] == faction:
			result.append(state.cities[id])
	return result
