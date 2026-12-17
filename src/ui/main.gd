extends Control
## Placeholder main screen. Shows the campaign date and advances turns, to
## prove the presentation layer can drive the simulation.

const GameState := preload("res://src/sim/game_state.gd")
const Campaign := preload("res://src/sim/campaign.gd")

var _state: GameState = Campaign.new_campaign()

@onready var _date_label: Label = %DateLabel
@onready var _end_turn_button: Button = %EndTurnButton


func _ready() -> void:
	_end_turn_button.pressed.connect(_on_end_turn_pressed)
	_refresh()


func _on_end_turn_pressed() -> void:
	_state.end_turn()
	_refresh()


func _refresh() -> void:
	_date_label.text = "Turn %d: %s" % [_state.turn, _state.date_label()]
