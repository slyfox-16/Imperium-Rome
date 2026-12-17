extends Node3D
## The game screen. Owns the campaign, shows it through the map view and the
## interface, and turns what the player does into commands for the rules.

const GameState := preload("res://src/sim/game_state.gd")
const Hex := preload("res://src/sim/hex.gd")
const Content := preload("res://src/sim/content.gd")
const Campaign := preload("res://src/sim/campaign.gd")
const Stacks := preload("res://src/sim/stacks.gd")
const Cities := preload("res://src/sim/cities.gd")
const Combat := preload("res://src/sim/combat.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Treaties := preload("res://src/sim/treaties.gd")
const Tutorial := preload("res://src/sim/tutorial.gd")
const Trees := preload("res://src/sim/trees.gd")
const Economy := preload("res://src/sim/economy.gd")
const Senate := preload("res://src/sim/senate.gd")
const Religion := preload("res://src/sim/religion.gd")
const GreatPeople := preload("res://src/sim/great_people.gd")
const Incorporation := preload("res://src/sim/incorporation.gd")
const Events := preload("res://src/sim/events.gd")
const Government := preload("res://src/sim/government.gd")
const Pathfinder := preload("res://src/sim/pathfinder.gd")
const SaveFile := preload("res://src/sim/save_file.gd")
const MapView := preload("res://src/ui/map_view.gd")
const Hud := preload("res://src/ui/hud.gd")

const QUICKSAVE := "user://quicksave.json"

var _state: GameState
var _map_view := MapView.new()
var _hud := Hud.new()
var _selected := MapView.NO_HEX
var _chosen_units: Array = []
## The district waiting for the player to pick its tile, or "".
var _placing := ""
var _placing_city := -1


func _ready() -> void:
	add_child(_map_view)
	add_child(_hud)
	_map_view.hex_clicked.connect(_on_hex_clicked)
	_hud.end_turn_pressed.connect(_end_turn)
	_hud.build_requested.connect(_on_build_requested)
	_hud.cancel_requested.connect(_on_cancel_requested)
	_hud.units_chosen.connect(_on_units_chosen)
	_hud.diplomacy_requested.connect(_on_diplomacy_requested)
	_hud.research_requested.connect(_on_research_requested)
	_hud.command_requested.connect(_on_command_requested)
	_hud.save_pressed.connect(_save)
	_hud.load_pressed.connect(_load)
	_start(Campaign.new_campaign(randi()))
	_select(_state.map.regions["roma"]["settlement"])
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--screenshot="):
			_take_screenshot(argument.trim_prefix("--screenshot="))


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_ENTER, KEY_KP_ENTER:
			_end_turn()
		KEY_F5:
			_save()
		KEY_F9:
			_load()
		KEY_ESCAPE:
			_placing = ""
			if not _hud.close_screens():
				_select(MapView.NO_HEX)


func _start(state: GameState) -> void:
	_state = state
	_hud.reset_reminders()
	_selected = MapView.NO_HEX
	_placing = ""
	_map_view.setup(_state)
	_map_view.focus_on(_state.map.regions["roma"]["settlement"])
	_refresh()


func _select(hex: Vector2i) -> void:
	_selected = hex
	var stack_id := _stack_here()
	_chosen_units = range(_state.stacks[stack_id]["units"].size()) if stack_id != -1 else []
	_refresh()


func _stack_here() -> int:
	return Stacks.at(_state, _selected) if _selected != MapView.NO_HEX else -1


func _my_stack_here() -> int:
	var id := _stack_here()
	return id if id != -1 and _state.stacks[id]["owner"] == _state.player else -1


func _on_hex_clicked(hex: Vector2i, button: MouseButton) -> void:
	_hud.show_message("")
	if _placing != "":
		if button == MOUSE_BUTTON_LEFT:
			var result := Cities.enqueue(_state, _placing_city, {"kind": "district", "id": _placing, "hex": hex})
			if not result["ok"]:
				_hud.show_message("Cannot build there: %s." % result["error"])
				return
		_placing = ""
		_refresh()
	elif button == MOUSE_BUTTON_LEFT:
		_select(hex)
	elif _my_stack_here() != -1:
		var target := Stacks.at(_state, hex)
		if target != -1 and _state.stacks[target]["owner"] != _state.player:
			_attack(hex)
			return
		var result := Stacks.move(_state, _my_stack_here(), hex, _chosen_units)
		if result["ok"]:
			_map_view.refresh()
			_select(result["hex"])
		else:
			_hud.show_message("Cannot move there: %s." % result["error"])


func _attack(hex: Vector2i) -> void:
	var units: Array = _chosen_unit_refs()
	var result := Combat.attack(_state, _my_stack_here(), hex, _chosen_units)
	if not result["ok"]:
		_hud.show_message("Cannot attack: %s." % result["error"])
		return
	if result["fought"]:
		_hud.show_battles([result["report"]])
	else:
		_hud.show_message("The army marched closer but cannot attack this turn.")
	# Follow the units wherever the march or the battle left them.
	var follow := MapView.NO_HEX
	for id in _state.stacks:
		for unit in _state.stacks[id]["units"]:
			if not units.is_empty() and is_same(unit, units[0]):
				follow = _state.stacks[id]["hex"]
	_select(follow)


func _chosen_unit_refs() -> Array:
	var units: Array = []
	var stack: Dictionary = _state.stacks[_my_stack_here()]
	for index in _chosen_units:
		units.append(stack["units"][index])
	return units


func _on_diplomacy_requested(action: String, faction: String) -> void:
	var who := Diplomacy.name_of(faction)
	match action:
		"war":
			var result := Senate.propose_war(_state, _state.player, faction)
			if not result["ok"]:
				_hud.show_message("No war: %s." % result["error"])
		"client":
			if Incorporation.accepts_client(_state, faction, _state.player):
				Incorporation.make_client(_state, _state.player, faction)
			else:
				_hud.show_message("%s will not submit." % who)
		"peace":
			if Diplomacy.accepts_peace(_state, faction, _state.player):
				Diplomacy.make_peace(_state, _state.player, faction)
			else:
				_hud.show_message("%s refuses to make peace." % who)
		"alliance":
			if Diplomacy.accepts_alliance(_state, faction, _state.player):
				Diplomacy.form_alliance(_state, _state.player, faction)
			else:
				_hud.show_message("%s declines an alliance." % who)
		"end_alliance":
			Diplomacy.end_alliance(_state, _state.player, faction)
		"trade":
			_report(Treaties.agree_trade(_state, _state.player, faction), "No agreement")
		"end_trade":
			Treaties.end_trade(_state, _state.player, faction)
		"guarantee":
			_report(Treaties.guarantee(_state, _state.player, faction), "No guarantee")
		"end_guarantee":
			Treaties.end_guarantee(_state, _state.player, faction)
		"demand":
			var answer := Treaties.demand(_state, _state.player, faction)
			if not answer["ok"]:
				_hud.show_message("No demand: %s." % answer["error"])
			elif int(answer["paid"]) == 0:
				_hud.show_message("%s refuses to pay." % who)
		"peace_indemnity", "peace_tribute", "peace_cede":
			_report(Treaties.make_peace(_state, _state.player, faction, action.trim_prefix("peace_")), "No peace")
	_refresh()


func _report(result: Dictionary, prefix: String) -> void:
	if not result["ok"]:
		_hud.show_message("%s: %s." % [prefix, result["error"]])


# The orders of the Republic screen, the city panel and the event window.
func _on_command_requested(action: String, argument: Variant) -> void:
	var me: String = _state.player
	var result := {"ok": true, "error": ""}
	match action:
		"tax":
			result = Economy.set_tax(_state, me, str(argument))
		"patron":
			result = Religion.set_patron(_state, me, str(argument[0]), bool(argument[1]))
		"festival":
			result = Religion.hold_festival(_state, me)
		"dictator":
			result = Senate.appoint_dictator(_state, me)
		"triumph":
			result = Senate.hold_triumph(_state, me)
		"assign_general":
			result = GreatPeople.assign(_state, str(argument), _my_stack_here())
		"promote":
			result = Incorporation.promote(_state, int(argument))
		"event_choice":
			result = Events.choose(_state, int(argument))
		"advisor":
			Tutorial.set_off(_state, not bool(argument))
		"empire":
			result = Government.proclaim_empire(_state, me)
			_map_view.refresh()
	_hud.show_message("" if result["ok"] else "Cannot do that: %s." % result["error"])
	_refresh()


func _on_units_chosen(indices: Array) -> void:
	_chosen_units = indices
	_refresh()


func _on_build_requested(item: Dictionary) -> void:
	var city_id := Cities.at(_state, _selected)
	if item["kind"] == "district":
		_placing = item["id"]
		_placing_city = city_id
	else:
		var result := Cities.enqueue(_state, city_id, item)
		if not result["ok"]:
			_hud.show_message("Cannot build that: %s." % result["error"])
	_refresh()


func _on_research_requested(tree: String, node: String) -> void:
	var result := Trees.choose(_state, _state.player, tree, node)
	if not result["ok"]:
		_hud.show_message("Cannot work on that: %s." % result["error"])
	else:
		# The choice is made: close the window, and the other tree may ask next.
		_hud.close_screens()
	_refresh()


func _on_cancel_requested(index: int) -> void:
	Cities.dequeue(_state, Cities.at(_state, _selected), index)
	_refresh()


func _end_turn() -> void:
	_placing = ""
	var turn_ended: int = _state.turn
	_state.end_turn()
	_hud.show_message("")
	_map_view.refresh()
	_select(_selected)
	# Battles the computer players fought against the player this turn.
	var reports: Array = []
	for report in _state.battles:
		if report["turn"] == turn_ended and report["attacker"] != _state.player and report["defender"] == _state.player:
			reports.append(report)
	_hud.show_battles(reports)


func _save() -> void:
	var error := SaveFile.save(_state, QUICKSAVE)
	_hud.show_message("Game saved." if error == OK else "Could not save the game.")


func _load() -> void:
	var loaded := SaveFile.load_state(QUICKSAVE)
	if loaded == null:
		_hud.show_message("There is no saved game to load.")
		return
	_start(loaded)
	_hud.show_message("Game loaded.")


# Redraws the interface and the selection marks for the current selection.
func _refresh() -> void:
	var stack_id := _stack_here()
	var city_id := Cities.at(_state, _selected) if _selected != MapView.NO_HEX else -1
	var reachable: Array = []
	if _my_stack_here() != -1 and not _chosen_units.is_empty():
		var units: Array = []
		for index in _chosen_units:
			units.append(_state.stacks[stack_id]["units"][index])
		var blocked := {}
		for id in _state.stacks:
			if _state.stacks[id]["owner"] != _state.player:
				blocked[_state.stacks[id]["hex"]] = true
		reachable = Pathfinder.reachable(_state.map, _selected, Stacks.moves_left(units), blocked).keys()
		reachable.erase(_selected)
	elif _placing != "":
		var city: Dictionary = _state.cities[_placing_city]
		for hex in Hex.in_range(city["hex"], Content.rule("city_reach")):
			if Cities.queue_error(_state, city, {"kind": "district", "id": _placing, "hex": hex}) == "":
				reachable.append(hex)
	_map_view.refresh()
	_map_view.show_selection(_selected, reachable)
	_hud.refresh(_state, _selected, _selected != MapView.NO_HEX, stack_id, city_id, _chosen_units, _placing)


# For checking the view without a person at the screen:
#   godot --path . -- --screenshot=/tmp/shot.png
func _take_screenshot(path: String) -> void:
	for i in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	get_tree().quit()
