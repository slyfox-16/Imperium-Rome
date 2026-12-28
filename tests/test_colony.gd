extends "res://tests/test_case.gd"

const Colony := preload("res://src/sim/colony.gd")
const Roads := preload("res://src/sim/roads.gd")


func test_full_year_and_mid_trip_save() -> void:
	var town := Colony.new()
	for plan in [["granary", 25, 14], ["mill", 13, -5], ["oven", -35, -4],
			["house", -37, 14], ["house", -50, 14], ["house", 40, 14], ["house", 54, 14]]:
		expect_eq(town.place(plan[0], Vector2(plan[1], plan[2])), "", plan[0])
	town.toggle_shipping()
	for i in 11:
		town.step()
	var path := "user://colony-test.json"
	expect_true(town.save(path), "save")
	var replay: Colony = Colony.restore(path)
	expect_true(replay != null, "reload")
	DirAccess.remove_absolute(path)
	for i in 48 * Colony.TICKS:
		town.step()
		replay.step()
	expect_eq(town.tick, Colony.YEAR * Colony.TICKS)
	expect_eq(town.to_dict(), replay.to_dict(), "same year after reload")
	expect_eq(town.housing(), 12)
	expect_eq(town.total("grain", "exit"), 12, "levy")
	expect_true(town.total("grain", "granary") >= 12, "seed protected")
	expect_eq(town.hungry, 0, "winter provisions")
	expect_eq(town.total("harvest"), 144, "harvest")
	expect_true(town.succeeded(), "winter account")


func test_survey_and_labor_limits() -> void:
	var town := Colony.new()
	expect_true(town.place("mill", Vector2(2, 9)) != "", "on road")
	expect_true(town.place("mill", Vector2(12, 15)) != "", "overlap")
	expect_true(town.place("mill", Vector2(70, 55)) != "", "out of reach")
	expect_true(town.assign(2, 1) != "", "full farm")
	expect_eq(town.assign(2, -1), "")
	expect_eq(town.free_workers(), 7)
	expect_eq(town.build_road(Vector2(2, 44), Vector2(62, 44)), "")
	expect_eq(town.place("mill", Vector2(44, 54)), "")
	var id := town.index_of("mill")
	town.prioritize(id)
	for i in 100:
		town.step()
		if town.carts[0].job.get("loaded", false):
			break
	expect_eq(town.reserved(id, "wood", true), 4)
	expect_eq(town.remove_road(town.roads.size() - 1), "")
	expect_true(town.blocked(town.carts[0]))
	var saved: Colony = Colony.from_dict(JSON.parse_string(JSON.stringify(town.to_dict())))
	expect_true(saved.blocked(saved.carts[0]), "blocked cart survives reload")
	town = saved
	for i in 100:
		town.step()
	expect_eq(town.sites[id].wood, 0)
	expect_eq(town.build_road(Vector2(2, 44), Vector2(62, 44)), "")
	for i in 100:
		town.step()
	expect_true(town.sites[id].built)
	expect_eq(town.total("wood"), 60, "no cargo loss")
	expect_true(Colony.from_dict({"save_version":8}) == null)


func test_routes_use_crossroads() -> void:
	var graph := Roads.new()
	var sites := [{"kind":"door","pos":[0, 1]}, {"kind":"door","pos":[10, 10]}]
	var spec := {"door":{"radius":1}}
	var roads := [[[0,0],[20,0]], [[10,-5],[10,12]]]
	graph.rebuild(roads, sites, spec)
	expect_eq(Roads.length(graph.route(0, 1)), 20.0)
	expect_eq(Roads.position(graph.route(0, 1), 14.0), Vector2(10,4))


func test_unreserved_timber_and_driver_safety() -> void:
	var town := Colony.new()
	expect_true(town.undo_plan() != "")
	expect_eq(town.place("granary",Vector2(25,14)), "")
	town.prioritize(town.index_of("granary"))
	expect_eq(town.timber_left(),54)
	expect_eq(town.undo_plan(), "")
	expect_eq(town.priority,-1)
	expect_eq(town.timber_left(),60)
	expect_eq(town.place("granary",Vector2(25,14)), "")
	town.step()
	expect_eq(town.reserved(town.index_of("granary"),"wood",true),6)
	expect_true(town.assign(town.index_of("yard"),-1) != "", "active driver")
	expect_true(town.undo_plan() != "", "reserved construction")
	expect_true(town.remove_road(0) != "", "founding road")
	expect_true(town.build_road(Vector2.ZERO,Vector2(1,0)) != "", "short road")


func test_last_supper_and_levy_deadline() -> void:
	for late in [false,true]:
		var town := Colony.new()
		var forum := town.index_of("forum")
		var dest := town.index_of("exit")
		town.tick = 36*Colony.TICKS-1
		town.sites[forum].bread = 0
		# Both loads arrive on the last tick of day 36, except the delayed levy.
		for i in 2:
			var cart: Dictionary = town.carts[i]
			var target := forum if i == 0 else dest
			var path := town.network.route(cart.at,target)
			var remaining := 2.0 if i == 0 or not late else 4.0
			cart.job = {"source":cart.at,"to":target,"loaded":true,
				"item":"bread" if i == 0 else "grain","amount":12 if i == 0 else 4,
				"distance":Roads.length(path)-remaining,"path":path}
		town.step()
		town.step()
		expect_eq(town.hungry,0,"delivery before supper")
		expect_eq(town.total("grain","exit"),4,"physical delivery")
		expect_eq(town.delivered,0 if late else 4,"on-time credit")


func test_hunger_failed_harvest_and_invalid_saves() -> void:
	var town := Colony.new()
	expect_eq(town.assign(town.index_of("farm"),-1),"")
	for i in Colony.TICKS*Colony.YEAR:
		town.step()
	expect_eq(town.total("harvest"),108)
	expect_eq(town.hungry,384)
	expect_true(not town.succeeded())
	var snapshot := town.to_dict()
	snapshot.sites[1].staff = 9
	expect_true(Colony.from_dict(snapshot) == null,"invalid cart index")
	snapshot = town.to_dict()
	snapshot.roads.clear()
	expect_true(Colony.from_dict(snapshot) == null,"missing roads")
	snapshot = town.to_dict()
	snapshot.log.clear()
	expect_true(Colony.from_dict(snapshot) == null,"empty activity log")
