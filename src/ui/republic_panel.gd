extends PanelContainer
## The Republic screen: treasury and taxes, the Senate, the gods, great
## people and the army reforms. It only reads the state; every button sends
## a command for the game screen to carry out.

signal command(action: String, argument: Variant)

const Content := preload("res://src/sim/content.gd")
const Cities := preload("res://src/sim/cities.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Economy := preload("res://src/sim/economy.gd")
const Senate := preload("res://src/sim/senate.gd")
const Religion := preload("res://src/sim/religion.gd")
const GreatPeople := preload("res://src/sim/great_people.gd")
const Reforms := preload("res://src/sim/reforms.gd")
const Incorporation := preload("res://src/sim/incorporation.gd")
const Government := preload("res://src/sim/government.gd")

const TAX_NAMES := {"low": "Low", "normal": "Normal", "high": "High"}
const KIND_NAMES := {"general": "General", "statesman": "Statesman", "engineer": "Engineer", "poet": "Poet", "philosopher": "Philosopher", "historian": "Historian"}

var _columns := HBoxContainer.new()


func _ready() -> void:
	_columns.add_theme_constant_override("separation", 28)
	var rows := VBoxContainer.new()
	rows.add_child(_columns)
	var close := _button("Close (Esc)", func() -> void: visible = false)
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	rows.add_child(close)
	add_child(rows)


## Redraws the screen. `stack_id` is the player's selected army, or -1.
func fill(state: RefCounted, stack_id: int) -> void:
	for child in _columns.get_children():
		_columns.remove_child(child)
		child.queue_free()
	var left := _column()
	_fill_treasury(state, left)
	left.add_child(HSeparator.new())
	_fill_senate(state, left)
	left.add_child(HSeparator.new())
	_fill_reforms(state, left)
	_fill_gods(state, _column())
	_fill_people(state, _column(), stack_id)


func _column() -> VBoxContainer:
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(330, 0)
	_columns.add_child(column)
	return column


func _fill_treasury(state: RefCounted, box: VBoxContainer) -> void:
	var me: String = state.player
	box.add_child(_heading("Treasury"))
	var income := 0
	var units := 0
	for id in state.cities:
		if state.cities[id]["owner"] == me:
			income += Cities.yields(state, state.cities[id])["wealth"]
	for id in state.stacks:
		if state.stacks[id]["owner"] == me:
			units += state.stacks[id]["units"].size()
	var upkeep: int = Economy.upkeep(state, me)
	box.add_child(_line("Wealth %d.   Cities %s, armies -%d a turn." % [state.stockpiles.get(me, {}).get("wealth", 0), _signed(income), upkeep]))
	box.add_child(_line("%d units, %d of them serve at their own cost." % [units, mini(units, Economy.free_units(state, me))]))
	if bool(state.realm.get(me, {}).get("unpaid", false)):
		box.add_child(_warning("The troops are unpaid: they lose health and do not heal."))
	var row := HBoxContainer.new()
	row.add_child(_line("Taxes: "))
	var levels: Dictionary = Content.rules()["tax_levels"]
	for level in ["low", "normal", "high"]:
		var button := _button(TAX_NAMES[level], func() -> void: command.emit("tax", level))
		button.toggle_mode = true
		button.button_pressed = Economy.tax_of(state, me) == level
		button.tooltip_text = "Wealth of every city %s%%, food %s, public order %s." % [_signed(int(levels[level]["wealth_percent"])), _signed(int(levels[level]["food"])), _signed(int(levels[level]["public_order"]))]
		row.add_child(button)
	box.add_child(row)


func _fill_senate(state: RefCounted, box: VBoxContainer) -> void:
	var me: String = state.player
	if Government.is_empire(state, me):
		var emperor: Dictionary = state.realm[me]["emperor"]
		box.add_child(_heading("Emperor"))
		box.add_child(_line("%s, %d" % [emperor["name"], emperor["age"]]))
		var rule := _line("Rules alone since turn %d. War needs no vote." % int(emperor["since"]))
		rule.tooltip_text = "Imperial peace: %s public order in every city.\nWhen an emperor dies his heir owes the legions %d wealth. Unpaid, they are restless for %d turns. One succession in four a general rises as a usurper." % [_signed(Content.rule("empire_public_order")), Content.rule("emperor_donative"), Content.rule("emperor_unpaid_turns")]
		rule.mouse_filter = Control.MOUSE_FILTER_STOP
		box.add_child(rule)
		return
	box.add_child(_heading("Senate"))
	if not Senate.has_senate(state, me):
		box.add_child(_line("There is no Senate."))
		return
	var realm: Dictionary = state.realm[me]
	var support := _line("Support %d of 100.   Populares %d." % [Senate.support(state, me), int(realm["senate"]["populares"])])
	var changes: Dictionary = Content.rules()["senate_changes"]
	support.tooltip_text = "War needs support of %d or more.\nBattle won %s, battle lost %s, city taken %s, city lost %s.\nEach year: -1 at war, +2 at peace below %d, -1 under high taxes, +1 under low taxes." % [Content.rule("senate_war_support"), _signed(int(changes["battle_won"])), _signed(int(changes["battle_lost"])), _signed(int(changes["city_taken"])), _signed(int(changes["city_lost"])), Content.rule("senate_start_support")]
	support.mouse_filter = Control.MOUSE_FILTER_STOP
	if Senate.war_error(state, me) != "":
		support.add_theme_color_override("font_color", Color("ffb38a"))
	box.add_child(support)
	for character in realm["characters"]:
		var consul: bool = realm["consuls"].has(character["name"])
		var line := _line("%s%s, %d   skill %d, ambition %d" % ["Consul " if consul else "", character["name"], character["age"], character["skill"], character["ambition"]])
		if not consul:
			line.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
		line.tooltip_text = "Consul %d times. A consul leads one of the two largest armies and adds %d%% strength for each point of skill." % [int(character["consulships"]), Content.rule("consul_skill_percent")]
		line.mouse_filter = Control.MOUSE_FILTER_STOP
		box.add_child(line)
	var row := HBoxContainer.new()
	var dictator := _button("Name a dictator", func() -> void: command.emit("dictator", null))
	var why: String = Senate.dictator_error(state, me)
	dictator.disabled = why != ""
	dictator.tooltip_text = "For %d turns every army fights %d%% better and war needs no vote. Needs an enemy army within %d hexes of one of your cities.%s" % [Content.rule("dictator_turns"), Content.rule("dictator_strength_percent"), Content.rule("dictator_threat_range"), "" if why == "" else "\nNot now: %s." % why]
	row.add_child(dictator)
	var earned := int(realm.get("triumphs_earned", 0))
	var triumph := _button("Hold a triumph (%d)" % earned, func() -> void: command.emit("triumph", null))
	triumph.disabled = earned <= 0 or int(state.stockpiles[me]["wealth"]) < Content.rule("triumph_cost")
	triumph.tooltip_text = "One for each city you take. Costs %d wealth; gives %d culture, %d favor and %d support." % [Content.rule("triumph_cost"), Content.rule("triumph_culture"), Content.rule("triumph_favor"), Content.rule("triumph_support")]
	row.add_child(triumph)
	box.add_child(row)
	if Senate.is_dictator_in_office(state, me):
		box.add_child(_warning("A dictator is in office for %d more turns." % (int(realm["dictator_until"]) - state.turn)))
	var blocked: String = Government.empire_error(state, me)
	var against: int = Government.opposition(state, me)
	var seize := _button("Seize sole power", func() -> void: command.emit("empire", null))
	seize.disabled = blocked != ""
	var risk := "Opposition stands at %d. At %d or more it means civil war: about that share of your cities and armies would side with the Senate." % [against, Content.rule("empire_civil_war_from")]
	seize.tooltip_text = "Ends the Republic. An emperor needs no vote for war, keeps order better, and reforms the army; but every succession is a risk.\n%s\nA weak Senate, a strong people's party and a dictator in office lower the opposition.%s" % [risk, "" if blocked == "" else "\nNot yet: %s." % blocked]
	box.add_child(seize)


func _fill_reforms(state: RefCounted, box: VBoxContainer) -> void:
	box.add_child(_heading("Army reforms"))
	var all: Dictionary = Reforms.reforms()
	for id in all:
		var reform: Dictionary = all[id]
		var done: bool = Reforms.has(state, state.player, id)
		var waiting: bool = reform.has("after") and not Reforms.has(state, state.player, str(reform["after"]))
		var progress := "passed" if done else ("after the %s" % str(all[reform["after"]]["name"]).to_lower() if waiting else "%d of %d" % [mini(Reforms.pressure(state, state.player, str(reform["trigger"])), int(reform["needed"])), int(reform["needed"])])
		var line := _line("%s: %s" % [reform["name"], progress])
		line.tooltip_text = "%s\nComes from: %s." % [reform["note"], str(reform["trigger"]).replace("_", " ")]
		line.mouse_filter = Control.MOUSE_FILTER_STOP
		if not done:
			line.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
		box.add_child(line)


func _fill_gods(state: RefCounted, box: VBoxContainer) -> void:
	var me: String = state.player
	box.add_child(_heading("Gods"))
	var patrons: Array = Religion.patrons_of(state, me)
	box.add_child(_line("Patrons %d of %d. The favor your cities earn is shared among them." % [patrons.size(), Content.rule("patron_slots")]))
	var all: Dictionary = Religion.deities()
	for id in all:
		var deity: Dictionary = all[id]
		var row := HBoxContainer.new()
		var is_patron: bool = patrons.has(id)
		var label := _line("%s   favor %d   %s" % [deity["name"], Religion.favor_of(state, me, id), ["no gift yet", "first gift", "both gifts"][Religion.tier_of(state, me, id)]])
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tips := PackedStringArray([str(deity["domain"])])
		for tier in deity["tiers"]:
			var gifts := PackedStringArray()
			for key in tier.get("yields", {}):
				gifts.append("%s %s in every city" % [_signed(int(tier["yields"][key])), str(key).replace("_", " ")])
			if tier.has("strength_percent"):
				gifts.append("armies fight %d%% better" % int(tier["strength_percent"]))
			tips.append("At %d favor: %s." % [int(tier["favor"]), ", ".join(gifts)])
		label.tooltip_text = "\n".join(tips)
		label.mouse_filter = Control.MOUSE_FILTER_STOP
		if not is_patron:
			label.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
		row.add_child(label)
		var button := _button("Drop" if is_patron else "Honor", func() -> void: command.emit("patron", [id, not is_patron]))
		button.disabled = not is_patron and patrons.size() >= Content.rule("patron_slots")
		button.tooltip_text = "A god who is dropped loses %d favor a turn, and losing a gift brings ill omens." % Content.rule("favor_neglect") if is_patron else "Make this god a patron of Rome."
		row.add_child(button)
		box.add_child(row)
	var festival := _button("Hold a festival (%d wealth)" % Content.rule("festival_cost"), func() -> void: command.emit("festival", null))
	festival.disabled = patrons.is_empty() or int(state.stockpiles.get(me, {}).get("wealth", 0)) < Content.rule("festival_cost")
	festival.tooltip_text = "Games and sacrifices: %d favor with every patron god." % Content.rule("festival_favor")
	box.add_child(festival)
	if int(state.realm.get(me, {}).get("omen_until", 0)) > state.turn:
		box.add_child(_warning("Ill omens trouble the cities for %d more turns." % (int(state.realm[me]["omen_until"]) - state.turn)))


func _fill_people(state: RefCounted, box: VBoxContainer, stack_id: int) -> void:
	box.add_child(_heading("Great people"))
	var living: Array = GreatPeople.living(state, state.player)
	if living.is_empty():
		box.add_child(_line("None yet. The great figures of Roman\nhistory appear in their own time."))
	for id in living:
		var person: Dictionary = GreatPeople.people()[id]
		var gifts := PackedStringArray()
		for key in person.get("yields", {}):
			gifts.append("%s %s in every city" % [_signed(int(person["yields"][key])), str(key).replace("_", " ")])
		if person.has("strength_percent"):
			gifts.append("his army fights %d%% better" % int(person["strength_percent"]))
		var label := _line("%s\n    %s: %s" % [person["name"], KIND_NAMES.get(person["kind"], str(person["kind"]).capitalize()), ", ".join(gifts)])
		label.tooltip_text = str(person.get("note", ""))
		label.mouse_filter = Control.MOUSE_FILTER_STOP
		box.add_child(label)
		if person["kind"] == "general":
			var leads := -1
			for other in state.stacks:
				if state.stacks[other]["general"] == person["name"]:
					leads = other
			var button := _button("Lead the selected army", func() -> void: command.emit("assign_general", id))
			button.disabled = stack_id == -1 or leads == stack_id
			button.tooltip_text = "Leads this army now." if leads == stack_id and stack_id != -1 else ("Select one of your armies on the map first." if stack_id == -1 else "He takes over the selected army and leaves the one he led.")
			box.add_child(button)
	box.add_child(HSeparator.new())
	box.add_child(_heading("Cities"))
	var ids: Array = state.cities.keys()
	ids.sort()
	for id in ids:
		var city: Dictionary = state.cities[id]
		if city["owner"] != state.player:
			continue
		var rung: Dictionary = Incorporation.rung_of(city)
		box.add_child(_line("%s: %s" % [city["name"], "Roman" if rung.is_empty() else rung["name"]]))
	for faction in Diplomacy.factions(state):
		if Incorporation.patron_of(state, faction) == state.player:
			box.add_child(_line("%s: client kingdom, pays tribute" % Diplomacy.name_of(faction)))


func _signed(value: int) -> String:
	return "+%d" % value if value >= 0 else str(value)


func _heading(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 20)
	return label


func _line(text: String) -> Label:
	var label := Label.new()
	label.text = text
	return label


func _warning(text: String) -> Label:
	var label := _line(text)
	label.add_theme_color_override("font_color", Color("ffb38a"))
	return label


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	return button
