extends "res://tests/test_case.gd"

const GameState := preload("res://src/sim/game_state.gd")


func test_four_turns_make_a_year() -> void:
	var state := GameState.new()
	expect_eq(state.date_label(), "Spring, 509 BC", "start date")
	for i in 4:
		state.end_turn()
	expect_eq(state.turn, 5, "turn counter")
	expect_eq(state.date_label(), "Spring, 508 BC", "one year later")


func test_calendar_skips_year_zero() -> void:
	var state := GameState.new()
	state.year = -1
	state.season_index = 3
	state.end_turn()
	expect_eq(state.date_label(), "Spring, 1 AD", "1 BC is followed by 1 AD")


func test_save_round_trip() -> void:
	var state := GameState.new()
	for i in 6:
		state.end_turn()
	var copy = GameState.from_dict(state.to_dict())
	expect_eq(copy.to_dict(), state.to_dict(), "round trip")
