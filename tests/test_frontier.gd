extends "res://tests/test_case.gd"

const Colony := preload("res://src/sim/colony.gd")


func test_free_founding_and_difficulty() -> void:
	for level in ["Settler","Magistrate","Frontier"]:
		var town := Colony.new(true)
		expect_true(town.sites.is_empty() and town.roads.is_empty())
		expect_true(town.found(Vector2(0,-200),level) != "","sea")
		expect_eq(town.found(Vector2(146,131),level),"")
		expect_eq(town.sites.size(),2)
		expect_eq(town.housing(),0)
		expect_eq(town.sites[0].pos,[146.0,131.0])
		expect_true(town.found(Vector2.ZERO,level) != "")
		for i in 48*Colony.TICKS:
			town.step()
		expect_eq(town.abandoned(),level != "Settler")
		if level == "Frontier":
			expect_eq(town.tick,16*Colony.TICKS)
			town.next_spring()
			expect_eq(town.year,1)


func test_survey_industry_and_saved_freight() -> void:
	var town := Colony.new(true)
	town.found(Vector2.ZERO,"Settler")
	expect_true(town.plan_error("fishery",Vector2(-24,0)) != "")
	expect_true(town.plan_error("mine",Vector2(97,104)).contains("Survey"))
	for road in [[-52,10,-100,10],[52,10,87,10],[87,10,87,130],[-100,10,-100,124],[-100,124,-163,124]]:
		expect_eq(town.build_road(Vector2(road[0],road[1]),Vector2(road[2],road[3])),"")
	expect_eq(town.explore(Vector2(-125,113)),"")
	expect_eq(town.free_workers(),9)
	expect_true(town.explore(Vector2.ZERO) != "")
	town = Colony.from_dict(JSON.parse_string(JSON.stringify(town.to_dict())))
	for i in 220:
		town.step()
	expect_true(town.surveyed(Vector2(-125,113)))
	expect_eq(town.free_workers(),10)
	expect_eq(town.explore(Vector2(103,104)),"")
	for i in 220:
		town.step()
	expect_true(town.plan_error("quarry",Vector2(78,53)).contains("mine"),"wrong extraction method")
	expect_eq(town.assign(0,2),"")
	for plan in [["quarry",-65,20],["mine",78,53],["mine",97,104],["mine",-125,115],
			["smith",22,2],["fishery",10,-29],["forester",-20,0]]:
		expect_eq(town.place(plan[0],Vector2(plan[1],plan[2])),"",plan[0])
	for i in 840:
		town.step()
	var replay: Colony = Colony.from_dict(JSON.parse_string(JSON.stringify(town.to_dict(),"",true,true)))
	for i in 360:
		town.step()
		replay.step()
	expect_eq(replay.to_dict(),town.to_dict(),"industry after load")
	expect_true(town.total("tools","yard") >= 4)
	expect_true(town.total("stone","yard") >= 8)
	expect_true(town.total("gold","yard") >= 4)
	expect_true(town.earned_timber > 0)
	expect_true(town.landed >= 24)
	expect_true(town.project_error("guild") != "","levy first")


func test_charters_consumption_and_new_year() -> void:
	var town := Colony.new(true)
	town.found(Vector2.ZERO,"Frontier")
	town.assign(0,1)
	for plan in [["fishery",10,-29],["farm",-26,-4],["granary",-16,20],["mill",0,19],
			["oven",20,0],["house",-30,20],["house",-44,20],["house",22,20],
			["house",35,20],["house",48,20],["house",-48,0]]:
		expect_eq(town.place(plan[0],Vector2(plan[1],plan[2])),"")
	town.toggle_shipping()
	for i in 48*Colony.TICKS:
		town.step()
	expect_true(town.succeeded())
	expect_eq(town.charters,1)
	var seed := town.total("grain","granary")
	town.next_spring()
	expect_eq(town.year,2)
	expect_eq(town.tick,0)
	expect_eq(town.total("harvest"),0)
	expect_eq(town.total("grain","granary"),seed-12)
	expect_eq(town.delivered,0)
	expect_eq(town.rules.requisition,32)
	expect_eq(town.housing(),12)
	expect_true(town.project_error("port").contains("stone"))
	town.sites[0].stone = 8
	expect_eq(town.build_road(Vector2(10,-20),Vector2(-32,-20)),"")
	expect_eq(town.place("port",Vector2(-10,-30)),"")
	expect_eq(town.charters,0)
	expect_eq(town.total("stone"),0)
	expect_eq(town.undo_plan(),"")
	expect_eq(town.charters,1)
	expect_eq(town.total("stone"),8)
	expect_eq(town.place("port",Vector2(-10,-30)),"")
	var replay: Colony = Colony.from_dict(JSON.parse_string(JSON.stringify(town.to_dict())))
	for i in 1200:
		replay.step()
	expect_true(replay.owns("port"),"trading harbor completed")
	expect_true(replay.total("gold","yard") > 0,"exports")
	expect_eq(replay.year,2)
	expect_eq(replay.rules.requisition,32)


func test_legacy_save_and_civic_projects() -> void:
	var original := Colony.new().to_dict()
	original.format = "colony-1"
	original.delivered = 12
	for site in original.sites:
		for key in ["logs","fish","stone","copper","tin","gold","tools","vein"]:
			site.erase(key)
	var town: Colony = Colony.from_dict(original)
	expect_eq(town.charters,1,"old levy gives credit")
	expect_eq(town.provisions(),192)
	town.sites[1].stone = 36
	town.sites[1].tools = 18
	town.sites[1].gold = 12
	expect_true(town.project_error("capitol") != "")
	expect_eq(town.place("guild",Vector2(27,15)),"")
	for i in 180:
		town.step()
	expect_true(town.owns("guild"))
	expect_true(town.cart_speed() > Colony.SPEED)
	town.charters = 2
	town.landed = 32
	expect_eq(town.build_road(Vector2(-26,-20),Vector2(-26,-38)),"")
	expect_eq(town.place("port",Vector2(-36,-31)),"")
	for i in 180:
		town.step()
	expect_true(town.owns("port"))
	expect_eq(town.place("capitol",Vector2(-42,15)),"")
	for i in 180:
		town.step()
	expect_true(town.owns("capitol"))
	expect_eq(int(town.rules.households),16)
	expect_eq(int(Colony.new().rules.households),12,"isolated rule sets")
