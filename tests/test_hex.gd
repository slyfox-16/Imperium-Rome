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


func test_offset_and_axial_round_trip() -> void:
	for row in range(-3, 4):
		for col in range(-3, 4):
			var hex := Hex.offset_to_axial(col, row)
			expect_eq(Hex.axial_to_offset(hex), Vector2i(col, row), "offset %d,%d" % [col, row])
	expect_eq(Hex.distance(Hex.offset_to_axial(2, 1), Hex.offset_to_axial(3, 0)), 1, "odd rows sit to the right")
	expect_eq(Hex.distance(Hex.offset_to_axial(2, 2), Hex.offset_to_axial(1, 1)), 1, "even rows sit to the left")


func test_edge_key_is_the_same_from_both_sides() -> void:
	var a := Vector2i(2, 3)
	for b in Hex.neighbors(a):
		expect_eq(Hex.edge_key(a, b), Hex.edge_key(b, a), "edge to %s" % b)
	expect_eq(Hex.edge_key(a, Vector2i(5, 5)).z, -1, "not neighbors")


func test_from_world_finds_the_hex_under_a_point() -> void:
	for hex in Hex.in_range(Vector2i(2, -1), 3):
		var centre := Hex.to_world(hex, 2.0)
		expect_eq(Hex.from_world(centre, 2.0), hex, "centre of %s" % hex)
		expect_eq(Hex.from_world(centre + Vector2(0.9, 0.7), 2.0), hex, "off centre in %s" % hex)
		expect_eq(Hex.from_world(centre + Vector2(-1.5, -0.4), 2.0), hex, "near the west edge of %s" % hex)
