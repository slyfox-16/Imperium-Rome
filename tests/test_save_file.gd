extends "res://tests/test_case.gd"

const GameState := preload("res://src/sim/game_state.gd")
const Campaign := preload("res://src/sim/campaign.gd")
const SaveFile := preload("res://src/sim/save_file.gd")
const Stacks := preload("res://src/sim/stacks.gd")

const PATH := "user://test_save.json"


# Plays a few turns: marches the army around, splits it and draws random
# numbers, the same way every time for the same state.
func _play(state: GameState, turns: int) -> Array:
	var rolls: Array = []
	var targets := ["samnites", "clusium", "picentes", "roma", "felsina"]
	for i in turns:
		var ids := state.stacks.keys()
		ids.sort()
		var region: String = targets[(state.turn + i) % targets.size()]
		Stacks.move(state, ids[0], state.map.regions[region]["settlement"])
		if state.turn == 3:
			Stacks.move(state, ids[0], state.map.regions["roma"]["settlement"], [0], false)
		rolls.append(state.random_int(1, 1000))
		state.end_turn()
	return rolls


func test_round_trip_over_a_played_game() -> void:
	var state := Campaign.new_campaign(42)
	_play(state, 9)
	expect_eq(SaveFile.save(state, PATH), OK, "save")
	var loaded := SaveFile.load_state(PATH)
	expect_true(loaded != null, "load")
	expect_eq(loaded.to_dict(), state.to_dict(), "loaded game equals the saved one")
	expect_true(state.stacks.size() >= 2, "the played game has a split army")
	# Both copies must go on identically, random numbers included.
	var rolls_original := _play(state, 6)
	var rolls_loaded := _play(loaded, 6)
	expect_eq(rolls_loaded, rolls_original, "same random numbers after loading")
	expect_eq(loaded.to_dict(), state.to_dict(), "same game after playing on")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_same_seed_gives_the_same_campaign() -> void:
	var a := Campaign.new_campaign(5)
	var b := Campaign.new_campaign(5)
	var c := Campaign.new_campaign(6)
	var rolls_a := _play(a, 5)
	expect_eq(_play(b, 5), rolls_a, "same seed")
	expect_true(_play(c, 5) != rolls_a, "different seed")


func test_missing_or_broken_file_gives_null() -> void:
	expect_true(SaveFile.load_state("user://no_such_save.json") == null, "missing file")
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string("not json")
	file.close()
	expect_true(SaveFile.load_state(PATH) == null, "broken file")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_old_saves_are_migrated() -> void:
	var old := {"save_version": 1, "year": -390, "season_index": 2, "turn": 479}
	var migrated := SaveFile.migrate(old)
	expect_eq(int(migrated["save_version"]), GameState.SAVE_VERSION, "brought up to date")
	var state = GameState.from_dict(migrated)
	expect_eq(state.date_label(), "Autumn, 390 BC", "calendar kept")
	expect_eq(state.turn, 479, "turn kept")
	expect_true(state.map.regions.has("roma"), "map filled in")


func test_saves_from_a_newer_game_are_refused() -> void:
	expect_true(SaveFile.migrate({"save_version": GameState.SAVE_VERSION + 1}).is_empty(), "newer version")
	expect_true(SaveFile.migrate({"year": -509}).is_empty(), "no version at all")
