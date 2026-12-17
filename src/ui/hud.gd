extends CanvasLayer
## The interface drawn over the map: top bar, selection panel, city panel
## and the end turn button. It shows the game state and reports what the
## player asks for through signals; it never changes the state.

signal end_turn_pressed
signal build_requested(item: Dictionary)
signal cancel_requested(index: int)
signal units_chosen(indices: Array)
signal save_pressed
signal load_pressed

const Hex := preload("res://src/sim/hex.gd")
const Content := preload("res://src/sim/content.gd")
const Cities := preload("res://src/sim/cities.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Fog := preload("res://src/sim/fog.gd")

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
	bar.add_theme_constant_override("separation", 28)
	top.add_child(bar)
	var title := Label.new()
	title.text = "  IMPERIUM: ROME"
	bar.add_child(title)
	bar.add_child(_date)
	_stockpiles.add_theme_constant_override("separation", 22)
	bar.add_child(_stockpiles)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	bar.add_child(_button("Save (F5)", func() -> void: save_pressed.emit()))
	bar.add_child(_button("Load (F9)", func() -> void: load_pressed.emit()))

	_selection_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_selection_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_selection_panel.position += Vector2(12, -12)
	_selection_panel.custom_minimum_size = Vector2(340, 0)
	_selection_panel.add_child(_selection)
	add_child(_selection_panel)

	_city_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_city_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_city_panel.position += Vector2(-12, 52)
	_city_panel.custom_minimum_size = Vector2(360, 0)
	_city_panel.add_child(_city)
	add_child(_city_panel)

	var end_turn := _button("End turn (Enter)", func() -> void: end_turn_pressed.emit())
	end_turn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	end_turn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	end_turn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	end_turn.position += Vector2(-12, -12)
	end_turn.custom_minimum_size = Vector2(220, 56)
	add_child(end_turn)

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


## Redraws every panel. `selected` is the chosen hex, `stack_id` and
## `city_id` what stands on it (-1 for none), `chosen_units` the units of the
## stack that will move, and `placing` the district waiting for a tile.
func refresh(state: RefCounted, selected: Vector2i, has_selection: bool, stack_id: int, city_id: int, chosen_units: Array, placing: String) -> void:
	_date.text = "Turn %d   %s" % [state.turn, state.date_label()]
	_fill_stockpiles(state)
	_clear(_selection)
	_selection_panel.visible = has_selection
	if has_selection:
		_fill_hex(state, selected)
		if stack_id != -1:
			_fill_stack(state, state.stacks[stack_id], chosen_units)
	_clear(_city)
	_city_panel.visible = city_id != -1
	if city_id != -1:
		_fill_city(state, state.cities[city_id], placing)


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
	for index in stack["units"].size():
		var unit: Dictionary = stack["units"][index]
		var def: Dictionary = Content.units()[unit["type"]]
		var text := "%s   strength %d   moves %d/%d" % [def["name"], def["strength"], unit["moves_left"], def["moves"]]
		if not mine:
			_selection.add_child(_line(text))
			continue
		var box := CheckBox.new()
		box.text = text
		box.button_pressed = chosen_units.has(index)
		box.toggled.connect(func(_on: bool) -> void: _emit_units(stack["units"].size()))
		box.set_meta("unit_index", index)
		_selection.add_child(box)
	if mine:
		var hint := _line("Right-click a tile to move the ticked units there.\n%d of %d units fit in one army." % [stack["units"].size(), Content.rule("stack_cap")])
		hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
		_selection.add_child(hint)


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
			if blocked.begins_with("already"):
				continue
			var button := _button("%s (%d)" % [table[id]["name"], table[id]["cost"]], func() -> void: build_requested.emit(item))
			button.disabled = blocked != ""
			button.tooltip_text = _item_tooltip(kind, table[id], blocked)
			choices.add_child(button)
	_city.add_child(choices)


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
