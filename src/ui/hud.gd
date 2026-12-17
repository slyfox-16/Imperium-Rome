extends CanvasLayer
## The interface drawn over the map: top bar, selection panel, city panel
## and the end turn button. It shows the game state and reports what the
## player asks for through signals; it never changes the state.

signal end_turn_pressed
signal build_requested(item: Dictionary)
signal cancel_requested(index: int)
signal units_chosen(indices: Array)
## `action` is "war", "peace", "alliance" or "end_alliance".
signal diplomacy_requested(action: String, faction: String)
signal research_requested(tree: String, node: String)
## Everything else the player can order: "tax", "patron", "festival",
## "dictator", "triumph", "assign_general", "promote", "event_choice",
## "empire".
signal command_requested(action: String, argument: Variant)
signal save_pressed
signal load_pressed

const Hex := preload("res://src/sim/hex.gd")
const Content := preload("res://src/sim/content.gd")
const Cities := preload("res://src/sim/cities.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Fog := preload("res://src/sim/fog.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Treaties := preload("res://src/sim/treaties.gd")
const Trees := preload("res://src/sim/trees.gd")
const Supply := preload("res://src/sim/supply.gd")
const Population := preload("res://src/sim/population.gd")
const Incorporation := preload("res://src/sim/incorporation.gd")
const Senate := preload("res://src/sim/senate.gd")
const Reforms := preload("res://src/sim/reforms.gd")
const Rosters := preload("res://src/sim/rosters.gd")
const Events := preload("res://src/sim/events.gd")
const Milestones := preload("res://src/sim/milestones.gd")
const Government := preload("res://src/sim/government.gd")
const RepublicPanel := preload("res://src/ui/republic_panel.gd")
const EncyclopediaPanel := preload("res://src/ui/encyclopedia_panel.gd")
const Tutorial := preload("res://src/sim/tutorial.gd")

const TREE_TITLES := {"tech": "Technology", "culture": "Culture"}

const YIELD_NAMES := {
	"food": "Food", "production": "Production", "wealth": "Wealth", "science": "Science",
	"culture": "Culture", "favor": "Favor", "public_order": "Public order",
}

var _date := Label.new()
var _stockpiles := HBoxContainer.new()
var _message := Label.new()
var _selection := VBoxContainer.new()
var _selection_panel := PanelContainer.new()
var _city := VBoxContainer.new()
var _city_panel := PanelContainer.new()
var _log := Label.new()
var _tree_buttons := {}
var _tree := VBoxContainer.new()
var _tree_panel := PanelContainer.new()
## The tree whose screen is open, or "".
var _open_tree := ""
# Turn on which each tree last opened by itself to ask for a choice.
var _asked_on := {}
var _state: RefCounted
var _battle := VBoxContainer.new()
var _battle_panel := PanelContainer.new()
var _republic := RepublicPanel.new()
var _encyclopedia := EncyclopediaPanel.new()
var _advisor := VBoxContainer.new()
var _advisor_panel := PanelContainer.new()
var _republic_button: Button
var _chronicle := VBoxContainer.new()
var _chronicle_panel := PanelContainer.new()
var _event := VBoxContainer.new()
var _event_panel := PanelContainer.new()


func _ready() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.11, 0.1, 0.12, 0.9)
	box.set_corner_radius_all(6)
	box.set_content_margin_all(10)
	var theme := Theme.new()
	theme.set_stylebox("panel", "PanelContainer", box)
	var top := PanelContainer.new()
	top.theme = theme
	_selection_panel.theme = theme
	_city_panel.theme = theme
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	add_child(top)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 20)
	top.add_child(bar)
	bar.add_child(_date)
	_stockpiles.add_theme_constant_override("separation", 18)
	bar.add_child(_stockpiles)
	for tree in Trees.TREES:
		var button := _button("", func() -> void: _toggle_tree(tree))
		_tree_buttons[tree] = button
		bar.add_child(button)
	_republic_button = _button("Republic", _toggle_republic)
	_republic_button.tooltip_text = "Taxes, the Senate, the gods, great people and reforms."
	bar.add_child(_republic_button)
	var chronicle_button := _button("Chronicle", _toggle_chronicle)
	chronicle_button.tooltip_text = "The deeds of the Roman people, and when Rome did them in history."
	bar.add_child(chronicle_button)
	var encyclopedia_button := _button("Encyclopedia", _toggle_encyclopedia)
	encyclopedia_button.tooltip_text = "Every unit, building, god, great person and kind of terrain."
	bar.add_child(encyclopedia_button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	bar.add_child(_button("Save", func() -> void: save_pressed.emit()))
	bar.add_child(_button("Load", func() -> void: load_pressed.emit()))

	_selection_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_selection_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_selection_panel.position += Vector2(12, -12)
	_selection_panel.custom_minimum_size = Vector2(380, 0)
	_selection_panel.add_child(_selection)
	add_child(_selection_panel)

	_city_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_city_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_city_panel.position += Vector2(-12, 52)
	_city_panel.custom_minimum_size = Vector2(360, 0)
	_city_panel.add_child(_city)
	add_child(_city_panel)

	_log.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_log.position += Vector2(14, 56)
	_log.add_theme_color_override("font_outline_color", Color.BLACK)
	_log.add_theme_constant_override("outline_size", 6)
	add_child(_log)

	_battle_panel.theme = theme
	_battle_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_battle_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_battle_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_battle_panel.custom_minimum_size = Vector2(520, 0)
	_battle_panel.add_child(_battle)
	_battle_panel.visible = false
	add_child(_battle_panel)

	_tree_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_tree_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_tree_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_tree_panel.add_child(_tree)
	_tree_panel.visible = false
	add_child(_tree_panel)

	# Screens that open over the map and the side panels are not see-through.
	var solid := box.duplicate()
	solid.bg_color = Color(0.11, 0.1, 0.12, 1.0)
	solid.set_content_margin_all(16)
	var screen_theme := Theme.new()
	screen_theme.set_stylebox("panel", "PanelContainer", solid)
	_republic.theme = screen_theme
	_tree_panel.theme = screen_theme
	_republic.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_republic.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_republic.grow_vertical = Control.GROW_DIRECTION_BOTH
	_republic.visible = false
	_republic.command.connect(func(action: String, argument: Variant) -> void: command_requested.emit(action, argument))
	add_child(_republic)
	_encyclopedia.theme = screen_theme
	_encyclopedia.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_encyclopedia.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_encyclopedia.grow_vertical = Control.GROW_DIRECTION_BOTH
	_encyclopedia.visible = false
	_encyclopedia.command.connect(func(action: String, argument: Variant) -> void: command_requested.emit(action, argument))
	add_child(_encyclopedia)
	# The advisor sits under the top bar, in the middle.
	_advisor_panel.theme = theme
	_advisor_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_advisor_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_advisor_panel.position += Vector2(0, 58)
	_advisor_panel.custom_minimum_size = Vector2(520, 0)
	_advisor_panel.add_child(_advisor)
	_advisor_panel.visible = false
	add_child(_advisor_panel)

	_chronicle_panel.theme = screen_theme
	_chronicle_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_chronicle_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_chronicle_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_chronicle_panel.add_child(_chronicle)
	_chronicle_panel.visible = false
	add_child(_chronicle_panel)

	_event_panel.theme = screen_theme
	_event_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_event_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_event_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_event_panel.custom_minimum_size = Vector2(560, 0)
	_event_panel.add_child(_event)
	_event_panel.visible = false
	add_child(_event_panel)

	var end_turn := _button("End turn (Enter)", func() -> void: end_turn_pressed.emit())
	end_turn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	end_turn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	end_turn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	end_turn.position += Vector2(-12, -12)
	end_turn.custom_minimum_size = Vector2(220, 56)
	add_child(end_turn)

	# The windows that open over everything else are drawn last.
	move_child(_tree_panel, -1)
	move_child(_republic, -1)
	move_child(_encyclopedia, -1)
	move_child(_chronicle_panel, -1)
	move_child(_event_panel, -1)
	move_child(_battle_panel, -1)

	_message.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_message.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_message.position += Vector2(0, -24)
	_message.add_theme_font_size_override("font_size", 20)
	_message.add_theme_color_override("font_outline_color", Color.BLACK)
	_message.add_theme_constant_override("outline_size", 6)
	add_child(_message)


## A line of feedback at the bottom of the screen, such as why a move failed.
func show_message(text: String) -> void:
	_message.text = text


## Shows the reports of battles one after another; closing one shows the
## next.
func show_battles(reports: Array) -> void:
	_clear(_battle)
	_battle_panel.visible = not reports.is_empty()
	if reports.is_empty():
		# With the reports read, a tree that waits for a choice may ask.
		if _state != null:
			_ask_for_research(_state)
			_fill_tree(_state)
		return
	var report: Dictionary = reports[0]
	var winner: String = report[report["winner"]]
	_battle.add_child(_heading("Battle %s: %s wins" % [report["place"], Diplomacy.name_of(winner)]))
	for side in ["attacker", "defender"]:
		_battle.add_child(HSeparator.new())
		var general: String = report[side + "_general"]
		var title := "%s %s   power %d" % [Diplomacy.name_of(report[side]), "attacks" if side == "attacker" else "defends", report[side + "_power"]]
		_battle.add_child(_line(title if general == "" else "%s   (%s)" % [title, general]))
		var notes := PackedStringArray()
		for modifier in report["modifiers"]:
			if modifier["side"] == side:
				notes.append("%s %s%%" % [modifier["label"], _signed(modifier["percent"])])
		if not notes.is_empty():
			var note := _line(", ".join(notes))
			note.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
			_battle.add_child(note)
		for unit in report[side + "_units"]:
			var fate := "destroyed" if unit["after"] <= 0 else "health %d to %d" % [unit["before"], unit["after"]]
			_battle.add_child(_line("    %s: %s" % [Content.units()[unit["type"]]["name"], fate]))
	_battle.add_child(HSeparator.new())
	var loser: String = Diplomacy.name_of(report["defender" if report["winner"] == "attacker" else "attacker"])
	var endings := {
		"retreat": "%s retreats." % loser,
		"rout": "%s is routed." % loser,
		"repulsed": "%s is thrown back." % loser,
		"destroyed": "The army of %s is destroyed." % loser,
	}
	_battle.add_child(_line(endings.get(report["outcome"], "")))
	var rest := reports.slice(1)
	_battle.add_child(_button("Close" if rest.is_empty() else "Next battle (%d more)" % rest.size(), func() -> void: show_battles(rest)))


## Redraws every panel. `selected` is the chosen hex, `stack_id` and
## `city_id` what stands on it (-1 for none), `chosen_units` the units of the
## stack that will move, and `placing` the district waiting for a tile.
func refresh(state: RefCounted, selected: Vector2i, has_selection: bool, stack_id: int, city_id: int, chosen_units: Array, placing: String) -> void:
	_state = state
	_date.text = "Turn %d   %s" % [state.turn, state.date_label()]
	_date.tooltip_text = "Food from the land this season: %d%%.%s" % [int(Content.rules()["season_food_percent"][state.season()]), "\nWinter: armies march %d slower and forage half as much." % Content.rule("winter_move_penalty") if state.season() == "winter" else ""]
	_date.mouse_filter = Control.MOUSE_FILTER_STOP
	_fill_tree_buttons(state)
	_ask_for_research(state)
	_fill_tree(state)
	_republic_button.text = "Empire" if Government.is_empire(state, state.player) else "Republic"
	_fill_chronicle(state)
	_republic.fill(state, stack_id if stack_id != -1 and state.stacks[stack_id]["owner"] == state.player else -1)
	_encyclopedia.fill(state)
	_fill_advisor(state)
	_fill_event(state)
	var news := PackedStringArray()
	for entry in state.log:
		if entry["turn"] >= state.turn - 1:
			news.append(entry["text"])
	_log.text = "\n".join(news.slice(maxi(0, news.size() - 8)))
	_fill_stockpiles(state)
	_clear(_selection)
	_selection_panel.visible = has_selection
	if has_selection:
		_fill_hex(state, selected)
		if stack_id != -1:
			_fill_stack(state, state.stacks[stack_id], chosen_units)
		var other: String = state.stacks[stack_id]["owner"] if stack_id != -1 else state.map.owner_at(selected)
		if other != "" and other != state.player and Fog.at(state, state.player, selected) != Fog.UNEXPLORED:
			_fill_diplomacy(state, other)
	_clear(_city)
	_city_panel.visible = city_id != -1
	if city_id != -1:
		_fill_city(state, state.cities[city_id], placing)


## Closes the tree and Republic screens. Returns whether one was open.
func close_screens() -> bool:
	var was_open := _open_tree != "" or _republic.visible or _chronicle_panel.visible or _encyclopedia.visible
	_open_tree = ""
	_republic.visible = false
	_encyclopedia.visible = false
	_chronicle_panel.visible = false
	_tree_panel.visible = false
	return was_open


func _toggle_encyclopedia() -> void:
	var opening := not _encyclopedia.visible
	close_screens()
	if opening:
		_encyclopedia.open()


# The advisor's current step, while the player still has first steps to take.
func _fill_advisor(state: RefCounted) -> void:
	_clear(_advisor)
	var step := Tutorial.current(state)
	_advisor_panel.visible = not step.is_empty()
	if step.is_empty():
		return
	_advisor.add_child(_heading("Advisor (%d of %d): %s" % [Tutorial.taken(state) + 1, Tutorial.steps().size(), step["title"]]))
	var text := _line(step["text"])
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(500, 0)
	_advisor.add_child(text)
	var hide_button := _button("Hide the advisor", func() -> void: command_requested.emit("advisor", false))
	hide_button.tooltip_text = "Bring it back from the Encyclopedia."
	hide_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	_advisor.add_child(hide_button)


func _toggle_republic() -> void:
	_republic.visible = not _republic.visible
	_encyclopedia.visible = false
	_chronicle_panel.visible = false
	_open_tree = ""
	_tree_panel.visible = false


func _toggle_chronicle() -> void:
	_chronicle_panel.visible = not _chronicle_panel.visible
	_encyclopedia.visible = false
	_republic.visible = false
	_open_tree = ""
	_tree_panel.visible = false


# The chronicle: every milestone with the year Rome reached it in history,
# and the player's own date once it is reached.
func _fill_chronicle(state: RefCounted) -> void:
	_clear(_chronicle)
	_chronicle.add_child(_heading("Chronicle of the Roman people"))
	_chronicle.add_child(_line("There is no victory to win. These are the deeds history remembers, and when Rome did them."))
	var reached: Dictionary = Milestones.reached(state)
	var all: Dictionary = Milestones.all()
	var order: Array = []
	for id in all:
		order.append([int(all[id]["year"]), id])
	order.sort()
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 28)
	for entry in order:
		var id: String = entry[1]
		var done: bool = reached.has(id)
		var cells := [
			str(all[id]["name"]),
			"history: %s" % Milestones.year_label(int(all[id]["year"])),
			"%s, %s" % [Milestones.year_label(int(reached[id]["year"])), Milestones.compared(id, int(reached[id]["year"]))] if done else "not yet",
		]
		for text in cells:
			var cell := _line(text)
			cell.tooltip_text = str(all[id]["note"])
			cell.mouse_filter = Control.MOUSE_FILTER_STOP
			if not done:
				cell.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
			grid.add_child(cell)
	_chronicle.add_child(grid)
	var close := _button("Close (Esc)", func() -> void: _chronicle_panel.visible = false)
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	_chronicle.add_child(close)


# The event waiting for an answer, with a button for each choice.
func _fill_event(state: RefCounted) -> void:
	_clear(_event)
	var id: String = Events.pending(state)
	_event_panel.visible = id != ""
	if id == "":
		return
	var event: Dictionary = Events.events()[id]
	_event.add_child(_heading(event["name"]))
	var text := _line(event["text"])
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(540, 0)
	_event.add_child(text)
	for index in event["choices"].size():
		var choice: Dictionary = event["choices"][index]
		_event.add_child(HSeparator.new())
		var button := _button(choice["label"], func() -> void: command_requested.emit("event_choice", index))
		var why: String = Events.choice_error(state, index)
		button.disabled = why != ""
		_event.add_child(button)
		var note := _line(choice["text"] if why == "" else "%s (%s)" % [choice["text"], why])
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.custom_minimum_size = Vector2(540, 0)
		note.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
		_event.add_child(note)
	var hint := _line("If you end the turn without choosing, the first choice you can afford is taken.")
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.45))
	_event.add_child(hint)


# Opens a tree by itself when nothing is being worked on in it: on the first
# turn and whenever a node has just been completed. It asks once a turn for
# each tree, and waits while another window is open.
func _ask_for_research(state: RefCounted) -> void:
	if _open_tree != "" or _republic.visible or _chronicle_panel.visible or _encyclopedia.visible or _battle_panel.visible or Events.pending(state) != "":
		return
	for tree in Trees.TREES:
		if int(_asked_on.get(tree, -1)) == state.turn:
			continue
		if Trees.progress(state, state.player, tree)["current"] == "" and not Trees.available(state, state.player, tree).is_empty():
			_asked_on[tree] = state.turn
			_open_tree = tree
			return


## Forgets which trees have asked this turn, for a new or loaded game.
func reset_reminders() -> void:
	_asked_on.clear()
	_open_tree = ""


func _toggle_tree(tree: String) -> void:
	_open_tree = "" if _open_tree == tree else tree
	_republic.visible = false
	_chronicle_panel.visible = false
	if _state != null:
		_fill_tree(_state)


func _turns_for(state: RefCounted, tree: String, node: String) -> int:
	var pool: String = Trees.YIELD_OF[tree]
	var income := 0
	for id in state.cities:
		if state.cities[id]["owner"] == state.player:
			income += Cities.yields(state, state.cities[id])[pool]
	var missing: int = Trees.cost(state, state.player, tree, node) - int(state.stockpiles.get(state.player, {}).get(pool, 0))
	return maxi(1, ceili(float(missing) / maxf(income, 1.0)))


func _fill_tree_buttons(state: RefCounted) -> void:
	for tree in Trees.TREES:
		var button: Button = _tree_buttons[tree]
		var current: String = Trees.progress(state, state.player, tree)["current"]
		button.remove_theme_color_override("font_color")
		if current != "":
			button.text = "%s: %s (%d turns)" % [TREE_TITLES[tree], Trees.nodes(tree)[current]["name"], _turns_for(state, tree, current)]
		elif Trees.available(state, state.player, tree).is_empty():
			button.text = "%s: all known" % TREE_TITLES[tree]
		else:
			button.text = "%s: choose" % TREE_TITLES[tree]
			button.add_theme_color_override("font_color", Color("ffe45c"))


# The tree screen: one column per step of depth, a button per node.
func _fill_tree(state: RefCounted) -> void:
	_clear(_tree)
	_tree_panel.visible = _open_tree != ""
	if _open_tree == "":
		return
	var tree := _open_tree
	var all := Trees.nodes(tree)
	var mine := Trees.progress(state, state.player, tree)
	var open := Trees.available(state, state.player, tree)
	var pool: String = Trees.YIELD_OF[tree]
	_tree.add_child(_heading("%s   (%d %s in hand)" % [TREE_TITLES[tree], state.stockpiles.get(state.player, {}).get(pool, 0), pool]))
	if mine["current"] == "" and not open.is_empty():
		var last: String = "" if mine["done"].is_empty() else "%s is complete. " % all[mine["done"][-1]]["name"]
		var notice := _line("%sNothing is being worked on: pick the next node." % last)
		notice.add_theme_color_override("font_color", Color("ffe45c"))
		_tree.add_child(notice)
	_tree.add_child(_line("A node is paid for from your %s once you hold enough. Close to decide later." % pool))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 18)
	var by_depth := {}
	for id in all:
		var depth := _depth(all, id)
		if not by_depth.has(depth):
			by_depth[depth] = []
		by_depth[depth].append(id)
	var depths := by_depth.keys()
	depths.sort()
	for depth in depths:
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 10)
		for id in by_depth[depth]:
			var node: Dictionary = all[id]
			var status := "locked"
			if mine["done"].has(id):
				status = "known"
			elif mine["current"] == id:
				status = "working on it, %d turns" % _turns_for(state, tree, id)
			elif open.has(id):
				status = "%d turns" % _turns_for(state, tree, id)
			var boosted: bool = mine["boosted"].has(id)
			var price := "%d %s" % [Trees.cost(state, state.player, tree, id), pool]
			var button := _button("%s\n%s%s\n%s" % [node["name"], price, " (halved)" if boosted else "", status], func() -> void: research_requested.emit(tree, id))
			button.custom_minimum_size = Vector2(196, 0)
			button.disabled = not open.has(id)
			button.tooltip_text = _node_tooltip(all, node, boosted)
			if mine["current"] == id:
				button.add_theme_color_override("font_color", Color("ffe45c"))
			column.add_child(button)
		columns.add_child(column)
	# The full trees are wider and taller than a small window: they scroll.
	var room: Vector2 = Vector2(get_viewport().get_visible_rect().size) - Vector2(80, 260)
	var wanted := Vector2(depths.size() * 214, 0)
	for depth in depths:
		wanted.y = maxf(wanted.y, by_depth[depth].size() * 92)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(minf(wanted.x, room.x), minf(wanted.y, room.y))
	scroll.add_child(columns)
	_tree.add_child(scroll)
	_tree.add_child(_button("Close", func() -> void: _toggle_tree(tree)))


func _depth(all: Dictionary, id: String) -> int:
	var deepest := 0
	for needed in all[id]["requires"]:
		deepest = maxi(deepest, _depth(all, needed) + 1)
	return deepest


func _node_tooltip(all: Dictionary, node: Dictionary, boosted: bool) -> String:
	var lines := PackedStringArray([node["note"]])
	var tables := {"unit": Content.units(), "building": Content.buildings(), "district": Content.districts()}
	for kind in node.get("unlocks", {}):
		for item in node["unlocks"][kind]:
			lines.append("Unlocks the %s %s." % [kind, tables[kind][item]["name"]])
	if node.has("city_yields"):
		var parts := PackedStringArray()
		for key in node["city_yields"]:
			parts.append("%s %s" % [_signed(int(node["city_yields"][key])), YIELD_NAMES[key].to_lower()])
		lines.append("Every city: %s." % ", ".join(parts))
	var bonus_text := {"moves_at_home": "%s movement for armies that start the turn in our own land", "sea_moves": "%s movement at sea", "siege_attrition": "A besieged garrison loses %s more health a turn", "heal": "Armies recover %s more health a turn", "upkeep_percent": "Army upkeep %s%%"}
	for key in node.get("bonus", {}):
		lines.append((bonus_text[key] % _signed(int(node["bonus"][key]))).replace("loses +", "loses ").replace("recover +", "recover ") + ".")
	var needs := PackedStringArray()
	for needed in node["requires"]:
		needs.append(all[needed]["name"])
	if not needs.is_empty():
		lines.append("Needs %s." % " and ".join(needs))
	lines.append("Boost%s: %s to halve the cost." % [" earned" if boosted else "", str(node["boost"]["text"]).to_lower()])
	return "\n".join(lines)


func _fill_stockpiles(state: RefCounted) -> void:
	_clear(_stockpiles)
	var income := {}
	var notes := {}
	for key in Cities.STOCKPILED:
		income[key] = 0
		notes[key] = PackedStringArray()
	for id in state.cities:
		var city: Dictionary = state.cities[id]
		if city["owner"] != state.player:
			continue
		var yields := Cities.yields(state, city)
		for key in Cities.STOCKPILED:
			income[key] += yields[key]
			notes[key].append("%s %s" % [_signed(yields[key]), city["name"]])
	var held: Dictionary = state.stockpiles.get(state.player, {})
	for key in Cities.STOCKPILED:
		var label := Label.new()
		label.text = "%s %d (%s)" % [YIELD_NAMES[key], held.get(key, 0), _signed(income[key])]
		label.tooltip_text = "%s each turn:\n%s" % [YIELD_NAMES[key], "\n".join(notes[key])]
		label.mouse_filter = Control.MOUSE_FILTER_STOP
		_stockpiles.add_child(label)


func _fill_hex(state: RefCounted, hex: Vector2i) -> void:
	if Fog.at(state, state.player, hex) == Fog.UNEXPLORED:
		_selection.add_child(_heading("Unexplored"))
		return
	var terrain: Dictionary = Content.terrain()[state.map.terrain_at(hex)]
	_selection.add_child(_heading(terrain["name"]))
	var region: String = state.map.region_at(hex)
	if region != "":
		var details: Dictionary = state.map.regions[region]
		var owner: String = details["owner"]
		var owner_name: String = Content.factions().get(owner, {}).get("name", owner)
		_selection.add_child(_line("%s, held by %s" % [details["name"], owner_name]))
		if state.sieges.has(region) and details["settlement"] == hex:
			var siege: Dictionary = state.sieges[region]
			var warning := _line("Besieged by %s for %d turns" % [Diplomacy.name_of(siege["by"]), int(siege["turns"])])
			warning.tooltip_text = "The garrison loses %d health a turn, down to %d, and cannot heal. The besiegers lose %d a turn. The town builds at half speed." % [Content.rule("siege_attrition"), Content.rule("siege_health_floor"), Content.rule("siege_besieger_attrition")]
			warning.mouse_filter = Control.MOUSE_FILTER_STOP
			warning.add_theme_color_override("font_color", Color("ffb38a"))
			_selection.add_child(warning)
	if terrain["kind"] == "land":
		var facts := _line("Movement cost %d, defence %s%%" % [terrain["move_cost"], _signed(int(terrain["defence"]))])
		facts.tooltip_text = "Crossing a river costs %d more and gives the defender +%d%%." % [Content.rule("river_crossing_move_cost"), Content.rule("river_crossing_defence")]
		facts.mouse_filter = Control.MOUSE_FILTER_STOP
		_selection.add_child(facts)


func _fill_stack(state: RefCounted, stack: Dictionary, chosen_units: Array) -> void:
	_selection.add_child(HSeparator.new())
	var owner_name: String = Content.factions().get(stack["owner"], {}).get("name", stack["owner"])
	var mine: bool = stack["owner"] == state.player
	var leader := _heading("%s army" % owner_name)
	_selection.add_child(leader)
	if stack["general"] != "":
		_selection.add_child(_line("Led by %s" % stack["general"]))
	else:
		var warning := _line("No general: %d%% strength" % Stacks.strength_modifier(stack))
		warning.add_theme_color_override("font_color", Color("ffb38a"))
		_selection.add_child(warning)
	if mine:
		var words := {
			"home": "Supplied from Roman land",
			"forage": "Living off the land",
			"supplies": "Eating its supplies: %d of %d turns left" % [Supply.supplies_of(stack), Content.rule("supply_turns")],
		}
		var fed: String = Supply.source(state, stack)
		var supply := _line(words[fed] if fed != "supplies" or Supply.supplies_of(stack) > 0 else "Starving: units lose %d health a turn" % Content.rule("supply_attrition"))
		supply.tooltip_text = "An army within %d hexes of your land is fed from home. Elsewhere this tile feeds %d units this season; a larger army eats its supplies, and starves when they run out." % [Content.rule("supply_range"), Supply.forage_capacity(state, stack["hex"])]
		supply.mouse_filter = Control.MOUSE_FILTER_STOP
		if fed == "supplies":
			supply.add_theme_color_override("font_color", Color("ffb38a"))
		_selection.add_child(supply)
	for index in stack["units"].size():
		var unit: Dictionary = stack["units"][index]
		var def: Dictionary = Content.units()[unit["type"]]
		var text := "%s   strength %d   health %d   moves %d/%d" % [def["name"], def["strength"], unit["health"], unit["moves_left"], def["moves"]]
		if not mine:
			_selection.add_child(_line(text))
			continue
		var box := CheckBox.new()
		box.text = text
		box.button_pressed = chosen_units.has(index)
		box.toggled.connect(func(_on: bool) -> void: _emit_units(stack["units"].size()))
		box.set_meta("unit_index", index)
		_selection.add_child(box)
	if mine and Stacks.is_at_sea(state, stack):
		var afloat := _line("Aboard ship. Right-click water to sail, or the shore\nnext to the fleet to land. Landing ends the turn's movement.\nThere is nothing to forage at sea.")
		afloat.add_theme_color_override("font_color", Color("9fd3ff"))
		_selection.add_child(afloat)
	elif mine:
		var hint := _line("Right-click a tile to move the ticked units there,\nor an enemy army to attack it.\nRight-click the water next to the army to embark%s.\n%d of %d units fit in one army." % ["" if state.season() != "winter" else " (not in winter)", stack["units"].size(), Content.rule("stack_cap")])
		hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
		_selection.add_child(hint)


func _fill_diplomacy(state: RefCounted, faction: String) -> void:
	_selection.add_child(HSeparator.new())
	var me: String = state.player
	var status := Diplomacy.status(state, me, faction)
	var words := {"peace": "At peace with", "war": "At war with", "alliance": "Allied with"}
	_selection.add_child(_line("%s %s   (their strength %d, ours %d)" % [words[status], Diplomacy.name_of(faction), Diplomacy.strength(state, faction), Diplomacy.strength(state, me)]))
	var notes: Array = []
	if Diplomacy.has_trade(state, me, faction):
		notes.append("trade agreement (+%d wealth a turn)" % Treaties.trade_income(state, me, faction))
	if Diplomacy.guarantors_of(state, faction).has(me):
		notes.append("under our guarantee")
	if Diplomacy.truce_left(state, me, faction) > 0:
		notes.append("truce for %d more turns" % Diplomacy.truce_left(state, me, faction))
	if status == "war":
		notes.append("cities taken %+d" % Diplomacy.war_score(state, me, faction))
	notes.append("our reputation %d" % Diplomacy.reputation(state, me))
	var summary := ", ".join(notes)
	_selection.add_child(_line(summary.left(1).to_upper() + summary.substr(1)))
	var row := HBoxContainer.new()
	var second := HBoxContainer.new()
	match status:
		"peace":
			var broken: Array = []
			for breach in Diplomacy.breaches(state, me, faction):
				broken.append("%s (reputation -%d)" % [breach["what"], int(breach["reputation"])])
			var warning := "" if broken.is_empty() else " This war would break %s." % " and ".join(broken)
			var war := _diplomacy_button("Declare war", "war", faction, "Their allies and guarantors will join them.%s Right-click their armies to attack. Keep an army next to their town to besiege it: the garrison weakens by %d health a turn, but your camp suffers too. Beat the garrison and end a turn on the town to take it. Bring a full army." % [warning, Content.rule("siege_attrition")])
			var refused: String = Senate.war_error(state, me)
			if refused != "":
				war.disabled = true
				war.tooltip_text = "Not now: %s. Victories, triumphs, peace and low taxes raise its support." % refused
			row.add_child(war)
			row.add_child(_diplomacy_button("Offer alliance", "alliance", faction, "They accept if you share an enemy or you are the stronger, and your reputation is %d or better. Allies join when the other is attacked." % Content.rule("reputation_needed_for_treaties")))
			_add_treaty_buttons(state, faction, second)
			var demand := _diplomacy_button("Demand wealth", "demand", faction, "They pay %d wealth if you have twice their strength. Costs %d reputation whether they pay or not." % [Treaties.demand_amount(state, faction), Content.rule("reputation_demand")])
			_disable_for(demand, Treaties.demand_error(state, faction, me))
			second.add_child(demand)
		"war":
			row.add_child(_diplomacy_button("Offer peace", "peace", faction, "Peace with nothing owed. They accept after %d turns of war, unless they are clearly the stronger." % Content.rule("peace_min_war_turns")))
			row.add_child(_diplomacy_button("Demand submission", "client", faction, "They become a client kingdom: an ally that pays %d wealth a turn for each of its cities. Only a people outside Italy with half your strength or less will accept." % Content.rule("tribute_per_city")))
			var labels := {"indemnity": "Peace for an indemnity", "tribute": "Peace for tribute", "cede": "Peace for a city"}
			for term in ["indemnity", "tribute", "cede"]:
				var details: Dictionary = Treaties.term_details(state, me, faction, term)
				var button := _diplomacy_button(labels[term], "peace_" + term, faction, "They give %s. Needs an advantage of %d; yours is %d (2 for each city taken, up to 3 for greater strength, 1 for a long war)." % [details["text"], Content.rule("peace_weight_" + term), Treaties.advantage(state, me, faction)])
				_disable_for(button, Treaties.term_error(state, me, faction, term))
				second.add_child(button)
		"alliance":
			row.add_child(_diplomacy_button("End alliance", "end_alliance", faction, "Returns to plain peace."))
			_add_treaty_buttons(state, faction, second)
	_selection.add_child(row)
	_selection.add_child(second)


# Trade and guarantee buttons, shown for peoples at peace or allied with us.
func _add_treaty_buttons(state: RefCounted, faction: String, row: HBoxContainer) -> void:
	var me: String = state.player
	if Diplomacy.has_trade(state, me, faction):
		row.add_child(_diplomacy_button("End trade", "end_trade", faction, "Ends the agreement by notice. This breaks no promise."))
	else:
		var trade := _diplomacy_button("Trade agreement", "trade", faction, "Both sides earn %d wealth a turn. Declaring war on a trade partner costs %d reputation." % [Treaties.trade_income(state, me, faction), Content.rule("reputation_broken_trade")])
		_disable_for(trade, Treaties.trade_error(state, faction, me))
		row.add_child(trade)
	if Diplomacy.guarantors_of(state, faction).has(me):
		row.add_child(_diplomacy_button("Withdraw guarantee", "end_guarantee", faction, "Ends the promise by notice. This breaks no promise."))
	else:
		var promise := _diplomacy_button("Guarantee", "guarantee", faction, "Rome goes to war with whoever attacks them. Computer players count your strength before they attack. Keeping the promise raises your reputation by %d." % Content.rule("reputation_kept_guarantee"))
		_disable_for(promise, Treaties.guarantee_error(state, me, faction))
		row.add_child(promise)


func _disable_for(button: Button, error: String) -> void:
	if error != "":
		button.disabled = true
		button.tooltip_text = "Not now: %s." % error


func _diplomacy_button(text: String, action: String, faction: String, tip: String) -> Button:
	var button := _button(text, func() -> void: diplomacy_requested.emit(action, faction))
	button.tooltip_text = tip
	return button


func _emit_units(_count: int) -> void:
	var indices: Array = []
	for child in _selection.get_children():
		if child is CheckBox and child.button_pressed:
			indices.append(child.get_meta("unit_index"))
	units_chosen.emit(indices)


func _fill_city(state: RefCounted, city: Dictionary, placing: String) -> void:
	_city.add_child(_heading("%s   (%d citizens)" % [city["name"], city["population"]]))
	var surplus := Cities.food_surplus(state, city)
	var growth := "Not growing"
	if surplus > 0:
		var left := Cities.growth_threshold(city) - int(city["food_stored"])
		growth = "Grows in %d turns" % ceili(float(left) / surplus)
	elif surplus < 0:
		growth = "Starving"
	_city.add_child(_line("%s   (food %s a turn, %d of %d stored)" % [growth, _signed(surplus), city["food_stored"], Cities.growth_threshold(city)]))

	var totals := Cities.yields(state, city)
	var sources := Cities.yield_sources(state, city)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	for key in Cities.YIELDS:
		var label := Label.new()
		label.text = "%s %s" % [YIELD_NAMES[key], _signed(totals[key])]
		var lines := PackedStringArray()
		for source in sources:
			if source["yields"][key] != 0:
				lines.append("%s %s" % [_signed(source["yields"][key]), source["label"]])
		if key == "food":
			lines.append("%s Eaten by citizens" % _signed(-int(city["population"]) * Content.rule("food_per_citizen")))
		label.tooltip_text = "\n".join(lines)
		label.mouse_filter = Control.MOUSE_FILTER_STOP
		grid.add_child(label)
	_city.add_child(grid)
	var people := PackedStringArray()
	var full := Population.capacity(city)
	for id in Population.CLASSES:
		if int(full[id]) > 0 or int(city["manpower"].get(id, 0)) > 0:
			people.append("%s %d of %d" % [id.capitalize(), city["manpower"].get(id, 0), full[id]])
	var classes := _line("\n".join(people))
	classes.tooltip_text = "Men available in each class. Units are raised and healed from their class, and each pool refills by %d%% a turn. A class with men missing does its work worse. Foreigners become Roman by %d%% a turn." % [Content.rule("manpower_growth_percent"), Content.rule("romanize_percent_per_turn")]
	classes.mouse_filter = Control.MOUSE_FILTER_STOP
	_city.add_child(classes)
	var rung: Dictionary = Incorporation.rung_of(city)
	if not rung.is_empty():
		var standing := _line("Standing: %s   (taxes %d%%, levy %d%%)" % [rung["name"], Incorporation.tax_percent(city), Incorporation.manpower_percent(city)])
		standing.tooltip_text = "Conquered cities climb a ladder toward full citizenship. Held on a low rung for more than %d turns they grow restless." % Content.rule("incorporation_patience")
		standing.mouse_filter = Control.MOUSE_FILTER_STOP
		_city.add_child(standing)
		if city["owner"] == state.player and str(rung["next"]) != "":
			var city_id: int = Cities.at(state, city["hex"])
			var promote := _button("Raise to %s (%d culture)" % [str(Incorporation.rungs()[rung["next"]]["name"]).to_lower(), int(rung["cost"])], func() -> void: command_requested.emit("promote", city_id))
			var why: String = Incorporation.promote_error(state, city)
			promote.disabled = why != ""
			promote.tooltip_text = "" if why == "" else "Not yet: %s." % why
			_city.add_child(promote)
	if city["owner"] != state.player:
		return

	_city.add_child(HSeparator.new())
	_city.add_child(_heading("Building"))
	if city["queue"].is_empty():
		_city.add_child(_line("Nothing. Idle production becomes wealth."))
	var ahead := -int(city["production_stored"])
	for index in city["queue"].size():
		var item: Dictionary = city["queue"][index]
		ahead += Cities.cost_of(item)
		var turns := ceili(maxf(ahead, 0.0) / maxf(totals["production"], 1.0))
		var row := HBoxContainer.new()
		var label := _line("%s   %d turns" % [_item_name(item), maxi(turns, 1)])
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		row.add_child(_button("Cancel", func() -> void: cancel_requested.emit(index)))
		_city.add_child(row)

	_city.add_child(HSeparator.new())
	if placing != "":
		var prompt := _line("Click a tile next to the city for the %s.\nRight-click to cancel." % str(Content.districts()[placing]["name"]).to_lower())
		prompt.add_theme_color_override("font_color", Color("ffe45c"))
		_city.add_child(prompt)
		return
	_city.add_child(_heading("Add to the queue"))
	var choices := GridContainer.new()
	choices.columns = 2
	for kind in ["unit", "district", "building"]:
		var table: Dictionary = {"unit": Content.units(), "district": Content.districts(), "building": Content.buildings()}[kind]
		for id in table:
			var item := {"kind": kind, "id": id}
			var blocked := ""
			if kind == "district":
				blocked = "already has this district" if city["districts"].has(id) or _is_queued(city, kind, id) else ""
			else:
				blocked = Cities.queue_error(state, city, item)
			if blocked.begins_with("already") or (kind == "unit" and (Reforms.unit_error(state, city["owner"], id) != "" or Rosters.unit_error(state, city, id) != "")):
				continue
			var button := _button("%s (%d)" % [table[id]["name"], table[id]["cost"]], func() -> void: build_requested.emit(item))
			button.disabled = blocked != ""
			button.tooltip_text = _item_tooltip(kind, table[id], blocked)
			if kind == "unit" and not Rosters.is_own(state, city["owner"], id):
				button.tooltip_text = button.tooltip_text.replace("Raised from %d %s." % [int(table[id].get("headcount", 0)), table[id].get("class", "")], "Auxiliaries of this land, raised from %d foreigners." % int(table[id].get("headcount", 0)))
			choices.add_child(button)
	# The list can be long: it scrolls instead of running off the screen.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, minf(choices.get_child_count() / 2.0 * 36.0 + 8.0, 250.0))
	scroll.add_child(choices)
	_city.add_child(scroll)


func _is_queued(city: Dictionary, kind: String, id: String) -> bool:
	for item in city["queue"]:
		if item["kind"] == kind and item["id"] == id:
			return true
	return false


func _item_name(item: Dictionary) -> String:
	var table: Dictionary = {"unit": Content.units(), "district": Content.districts(), "building": Content.buildings()}[item["kind"]]
	return table[item["id"]]["name"]


func _item_tooltip(kind: String, def: Dictionary, blocked: String) -> String:
	var lines := PackedStringArray()
	match kind:
		"unit":
			lines.append("%s. Strength %d, moves %d." % [str(def["line"]).replace("_", " ").capitalize(), def["strength"], def["moves"]])
			lines.append("Raised from %d %s." % [int(def.get("headcount", 0)), def.get("class", "")])
			if def.has("carries"):
				lines.append("Carries %d turns of supplies for its whole army." % int(def["carries"]))
		"district":
			lines.append("Takes a tile of its own within %d tiles of the city. Its buildings need it." % Content.rule("city_reach"))
		"building":
			var parts := PackedStringArray()
			for key in def["yields"]:
				parts.append("%s %s" % [_signed(int(def["yields"][key])), YIELD_NAMES[key].to_lower()])
			lines.append("%s. Stands in the %s." % [", ".join(parts), str(Content.districts()[def["district"]]["name"]).to_lower()])
	lines.append("Costs %d production." % def["cost"])
	if blocked != "":
		lines.append("Not available: %s." % blocked)
	return "\n".join(lines)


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


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	return button


func _clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
