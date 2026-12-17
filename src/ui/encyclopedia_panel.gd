extends PanelContainer
## The Encyclopedia: every unit, building, district, god, great person and
## kind of terrain, read from the data files. It only shows content; the one
## button that changes anything sends a command to bring the advisor back.

signal command(action: String, argument: Variant)

const Content := preload("res://src/sim/content.gd")
const Reforms := preload("res://src/sim/reforms.gd")
const Trees := preload("res://src/sim/trees.gd")
const Tutorial := preload("res://src/sim/tutorial.gd")

const TOPICS := ["Units", "Buildings", "Gods", "Great people", "Terrain"]
const YIELD_NAMES := {"food": "food", "production": "production", "wealth": "wealth", "science": "science", "culture": "culture", "favor": "favor", "public_order": "public order"}
const LINE_NAMES := {"heavy_infantry": "heavy infantry", "light_infantry": "light infantry", "cavalry": "cavalry", "missile": "missile troops", "support": "support"}

var _topic := "Units"
var _tabs := HBoxContainer.new()
var _list := VBoxContainer.new()
var _advisor := Button.new()
var _state: RefCounted


func _ready() -> void:
	var rows := VBoxContainer.new()
	var title := Label.new()
	title.text = "Encyclopedia"
	title.add_theme_font_size_override("font_size", 20)
	rows.add_child(title)
	rows.add_child(_tabs)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(980, 520)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	rows.add_child(scroll)
	var foot := HBoxContainer.new()
	_advisor.focus_mode = Control.FOCUS_NONE
	_advisor.pressed.connect(func() -> void: command.emit("advisor", _state != null and not Tutorial.is_on(_state)))
	foot.add_child(_advisor)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(spacer)
	foot.add_child(_button("Close (Esc)", func() -> void: visible = false))
	rows.add_child(foot)
	add_child(rows)


func fill(state: RefCounted) -> void:
	_state = state
	_advisor.text = "Hide the advisor" if Tutorial.is_on(state) else "Show the advisor"
	_advisor.visible = state.world.has("tutorial")
	if visible:
		_show()


func open() -> void:
	visible = true
	_show()


func _show() -> void:
	for box in [_tabs, _list]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	for topic in TOPICS:
		var tab := _button(topic, func() -> void:
			_topic = topic
			_show())
		tab.disabled = topic == _topic
		_tabs.add_child(tab)
	match _topic:
		"Units":
			_units()
		"Buildings":
			_buildings()
		"Gods":
			_gods()
		"Great people":
			_people()
		"Terrain":
			_terrain()


func _units() -> void:
	var units := Content.units()
	var player: String = _state.player if _state != null else "rome"
	var own: Array = Content.factions().get(player, {}).get("rosters", ["italic", "roman"])
	var rosters: Array = own.duplicate()
	for id in units:
		if not rosters.has(units[id].get("roster", "")):
			rosters.append(units[id].get("roster", ""))
	for roster in rosters:
		_entry(("Our own units: %s" if own.has(roster) else "Units of other peoples: %s") % str(roster).capitalize(), "", true)
		for id in units:
			var unit: Dictionary = units[id]
			if unit.get("roster", "") != roster:
				continue
			var facts := PackedStringArray(["%s, strength %d, moves %d, costs %d production" % [LINE_NAMES.get(unit["line"], unit["line"]), int(unit["strength"]), int(unit["moves"]), int(unit["cost"])]])
			if unit.has("class"):
				facts.append("%d men drawn from the %s" % [int(unit.get("headcount", 0)), unit["class"]])
			if unit.has("carries"):
				facts.append("carries %d turns of supplies for its army" % int(unit["carries"]))
			if unit.has("needs_reform"):
				facts.append("needs the %s" % str(Reforms.reforms()[unit["needs_reform"]]["name"]).to_lower())
			if unit.has("until_reform"):
				facts.append("replaced by the %s" % str(Reforms.reforms()[unit["until_reform"]]["name"]).to_lower())
			var node := _unlocked_by("unit", id)
			if node != "":
				facts.append("unlocked by %s" % node)
			_entry(unit["name"], _sentences(facts))


func _buildings() -> void:
	var buildings := Content.buildings()
	for district in Content.districts():
		var node := _unlocked_by("district", district)
		_entry("%s (district, costs %d production)" % [Content.districts()[district]["name"], int(Content.districts()[district]["cost"])], "Stands on its own tile next to the city.%s" % (" Unlocked by %s." % node if node != "" else ""), true)
		for id in buildings:
			var building: Dictionary = buildings[id]
			if building["district"] != district:
				continue
			var facts := PackedStringArray(["costs %d production" % int(building["cost"]), _yields(building.get("yields", {}))])
			var needed := _unlocked_by("building", id)
			if needed != "":
				facts.append("unlocked by %s" % needed)
			_entry(building["name"], _sentences(facts))


func _gods() -> void:
	var gods: Dictionary = Content.load_json("res://data/deities.json")
	_entry("Choose up to three patron gods in the Republic screen. Favor earned by altars and temples is shared among them.", "", false)
	for id in gods:
		var god: Dictionary = gods[id]
		var tiers := PackedStringArray()
		for tier in god.get("tiers", []):
			var gifts := PackedStringArray()
			if not tier.get("yields", {}).is_empty():
				gifts.append("%s in every city" % _yields(tier["yields"]))
			if tier.has("strength_percent"):
				gifts.append("armies fight %d%% better" % int(tier["strength_percent"]))
			tiers.append("at %d favor: %s" % [int(tier["favor"]), ", ".join(gifts)])
		_entry("%s (%s)" % [god["name"], god.get("domain", "")], _sentences(tiers))


func _people() -> void:
	var people: Dictionary = Content.load_json("res://data/great_people.json")
	for id in people:
		var person: Dictionary = people[id]
		var facts := PackedStringArray([str(person.get("note", "")).trim_suffix(".")])
		if person.has("yields"):
			facts.append("%s in every city while he lives" % _yields(person["yields"]))
		_entry("%s (%s, %s to %s)" % [person["name"], person.get("kind", ""), _year(int(person["from_year"])), _year(int(person["to_year"]))], _sentences(facts))


func _terrain() -> void:
	var terrain := Content.terrain()
	for id in terrain:
		var kind: Dictionary = terrain[id]
		var facts := PackedStringArray()
		if kind.get("kind", "land") == "land":
			facts.append("movement cost %d" % int(kind.get("move_cost", 1)))
			facts.append("defence %+d%%" % int(kind.get("defence", 0)))
		else:
			facts.append("crossed only by ship")
		if not kind.get("yields", {}).is_empty():
			facts.append("a worked tile gives %s" % _yields(kind["yields"]))
		_entry(kind["name"], _sentences(facts))


func _unlocked_by(kind: String, id: String) -> String:
	for tree in Trees.TREES:
		var all := Trees.nodes(tree)
		for node in all:
			if all[node].get("unlocks", {}).get(kind, []).has(id):
				return "%s (%s)" % [all[node]["name"], "technology" if tree == "tech" else "culture"]
	return ""


func _yields(yields: Dictionary) -> String:
	var parts := PackedStringArray()
	for key in yields:
		parts.append("%+d %s" % [int(yields[key]), YIELD_NAMES.get(key, key)])
	return ", ".join(parts) if not parts.is_empty() else "no yields"


func _sentences(facts: PackedStringArray) -> String:
	var result := PackedStringArray()
	for fact in facts:
		if fact != "":
			result.append(fact.left(1).to_upper() + fact.substr(1) + ".")
	return " ".join(result)


func _year(year: int) -> String:
	return "%d BC" % -year if year < 0 else "AD %d" % year


func _entry(title: String, text: String, heading: bool = false) -> void:
	var name_label := Label.new()
	name_label.text = title
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if heading:
		name_label.add_theme_color_override("font_color", Color("ffe45c"))
	elif text != "":
		name_label.add_theme_color_override("font_color", Color("ffffff"))
	_list.add_child(name_label)
	if text != "":
		var body := Label.new()
		body.text = "    " + text
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_theme_color_override("font_color", Color("c9c4bb"))
		_list.add_child(body)


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	return button
