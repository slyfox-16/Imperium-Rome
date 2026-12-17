extends "res://tests/test_case.gd"

const Hex := preload("res://src/sim/hex.gd")


func test_distance() -> void:
	expect_eq(Hex.distance(Vector2i(0, 0), Vector2i(0, 0)), 0, "same hex")
	expect_eq(Hex.distance(Vector2i(0, 0), Vector2i(3, 0)), 3, "along q")
	expect_eq(Hex.distance(Vector2i(0, 0), Vector2i(2, -2)), 2, "diagonal")
	expect_eq(Hex.distance(Vector2i(-1, 3), Vector2i(2, -1)), 4, "mixed")
	expect_eq(Hex.distance(Vector2i(2, -1), Vector2i(-1, 3)), 4, "symmetric")


func test_neighbors_are_six_hexes_at_distance_one() -> void:
	var origin := Vector2i(4, -2)
	var around := Hex.neighbors(origin)
	expect_eq(around.size(), 6, "neighbor count")
	for hex in around:
		expect_eq(Hex.distance(origin, hex), 1, "neighbor distance")


func test_in_range_counts() -> void:
	expect_eq(Hex.in_range(Vector2i(0, 0), 0).size(), 1, "radius 0")
	expect_eq(Hex.in_range(Vector2i(0, 0), 1).size(), 7, "radius 1")
	expect_eq(Hex.in_range(Vector2i(5, 5), 3).size(), 37, "radius 3")
	for hex in Hex.in_range(Vector2i(5, 5), 3):
		expect_true(Hex.distance(Vector2i(5, 5), hex) <= 3, "inside radius")
