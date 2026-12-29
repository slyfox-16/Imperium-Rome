extends "res://tests/test_case.gd"
const Town := preload("res://src/sim/colony.gd")
const Vicus := preload("res://src/sim/vicus.gd")
const Roads := preload("res://src/sim/roads.gd")
const Frontier := preload("res://src/sim/frontier.gd")
const Logistics := preload("res://src/sim/logistics.gd")


func start() -> Town:
	var t := Town.new(true)
	t.civic.d.options.raids = "Off"
	expect_eq(t.found(Vector2.ZERO,"Settler"),"")
	return t


func step(t: Town, n: int) -> void:
	for k in n:
		t.step()


func replay(t: Town) -> Town:
	return Town.from_dict(JSON.parse_string(JSON.stringify(t.to_dict(),"",true,true)))


func test_scope_recovery_and_schema() -> void:
	var path := "user://checkpoint-test-%d.json" % Time.get_ticks_usec()
	var t := start()
	step(t,24*96)
	expect_true(t.save(path))
	expect_true(t.checkpoint(path)!=null)
	var b := start()
	b.tick = 36*96
	expect_true(b.checkpoint(path)==null,"different session")
	t.year += 1
	expect_true(t.checkpoint(path)==null,"different year")
	expect_true(t.save(path))
	var broken := FileAccess.open(path,FileAccess.WRITE)
	broken.store_string("{")
	broken.close()
	var recovered: Town = Town.restore(path)
	expect_true(recovered!=null and recovered.recovered and recovered.year==1,"previous valid slot")
	for name in [path,path+".bak"]:
		DirAccess.remove_absolute(name)
	var bad := t.to_dict()
	bad.civic.priority = "None"
	expect_true(Town.from_dict(bad)==null)
	bad = t.to_dict()
	bad.civic.families[0].members = []
	expect_true(Town.from_dict(bad)==null)
	bad = t.to_dict()
	bad.civic.families[1].id = 0
	expect_true(Town.from_dict(bad)==null)
	bad = t.to_dict()
	bad.porters = [{"source":1}]
	expect_true(Town.from_dict(bad)==null)
	bad = t.to_dict()
	bad.sites[0].schedule[0] = "unknown"
	expect_true(Town.from_dict(bad)==null)
	var old := t.to_dict()
	old.format = "colony-3"
	for family in old.civic.families:
		family.erase("members")
		family.erase("id")
	for lot in old.sites:
		lot.erase("labor")
		lot.erase("door")
	expect_true(Town.from_dict(old)!=null,"migrate v0.5 families")


func test_depletion_and_demolition() -> void:
	var t := start()
	var a := Vector2(87,10)
	var b := Vector2(87,130)
	expect_eq(t.build_road(Vector2(52,10),a),"")
	expect_eq(t.build_road(a,b),"")
	expect_eq(t.explore(Vector2(78,53)),"")
	step(t,192)
	expect_eq(t.place("mine",Vector2(78,53)),"")
	step(t,288)
	for x in [-25,-41]:
		expect_eq(t.place("house",Vector2(x,1)),"")
	step(t,288)
	expect_eq(t.assign(2,-1),"")
	var remaining: int = t.sites[2].stock
	var cargo := t.total("copper")
	expect_true(remaining<96 and cargo>0)
	expect_eq(t.remove_road(3),"")
	expect_true(t.civic.command(t,"demolish","",2)!="")
	expect_eq(t.sites[0].copper,0)
	expect_eq(t.build_road(a,b),"")
	expect_eq(t.civic.command(t,"demolish","",2),"")
	expect_eq(t.sites[0].copper,0)
	expect_eq(Logistics.inbound(t,0,"copper"),cargo)
	t = replay(t)
	step(t,96)
	expect_eq(t.sites[0].copper,cargo)
	expect_eq(t.place("mine",Vector2(78,53)),"")
	expect_eq(t.sites.back().stock,remaining)
	expect_eq(t.total("copper"),cargo)


func test_exchange_targets() -> void:
	for x in [28,92]:
		var t := start()
		expect_eq(t.build_road(Vector2(52,10),Vector2(120,10)),"")
		expect_eq(t.place("exchange",Vector2(x,1)),"")
		step(t,384)
		t.civic.command(t,"radius","",2)
		t.civic.command(t,"radius","",2)
		t.civic.command(t,"trade","salt")
		step(t,96*14)
		expect_eq(t.total("salt"),6 if x==28 else 0)
		expect_eq(int(t.civic.d.wealth),6 if x==28 else 42,"unreachable purchase blocked")
		expect_true(t.porters.is_empty())


func test_convoy_and_pacts() -> void:
	var t := Town.new(true)
	for key in ["grace","camps","rivals","mission","raids"]:
		var before = t.civic.d.options[key]
		for i in 2:
			t.civic.command(t,"option",key)
			if i==0:
				expect_true(before!=t.civic.d.options[key],key)
	t.found(Vector2.ZERO,"Settler")
	step(t,96)
	expect_eq(t.civic.d.victory,"")
	for n in [0,1]:
		t.surveys.append(t.civic.d.districts[n].pos)
		expect_eq(t.civic.command(t,"pact",str(n)),"")
		expect_true(t.civic.command(t,"pact",str(n))!="")
	step(t,96)
	expect_true(t.civic.d.victory!="")
	var model := Frontier.new()
	for plan in [[24,true,false,8,0],[24,true,true,12,4],[32,true,true,12,0],[48,false,true,12,0]]:
		var s := model.manifest(plan[0],plan[1],plan[2])
		for day in 4:
			Frontier.sail_day(s,true)
		expect_eq(s.shipped,plan[3],"sailing "+str(plan))
		expect_eq(s.missed,plan[4],"supper "+str(plan))
		expect_eq(s.dry,0,"water")


func test_field_undo_and_entrances() -> void:
	var t := start()
	var corners := [[-47,15],[-21,16],[-20,32],[-35,37],[-47,33]]
	expect_eq(Vicus.field(t,corners),"")
	expect_eq(t.sites.size(),2)
	expect_eq(Vicus.field(t,corners,true),"")
	expect_true(Vicus.field(t,corners,true)!="")
	expect_true(Vicus.field(t,[[-47,15],[-20,32],[-21,16],[-47,33]])!="")
	expect_true(t.road_error(Vector2(-49,27),Vector2(-20,27))!="")
	var copy := replay(t)
	expect_true(copy!=null and copy.network.route(0,2).size()>0)
	expect_eq(copy.sites[2].parcel,corners)
	expect_true(copy.civic.harvest_limit(copy,copy.sites[2])>144)
	var plan := Vicus.survey(t,Vector2(52,10),Vector2(122,10),Vector2(85,33),true)
	expect_eq(plan.error,"")
	t = replay(t)
	expect_eq(t.undo_plan(),"")
	expect_eq(t.sites.size(),3)
	expect_eq(t.roads.size(),2)


func test_travel_splits_and_work() -> void:
	var t := start()
	expect_eq(t.build_road(Vector2(52,10),Vector2(125,10)),"")
	expect_eq(t.place("kiln",Vector2(105,1)),"")
	step(t,288)
	t.sites[0].clay = 3
	expect_eq(Logistics.send(t,0,2,"clay",3,"Test"),3)
	step(t,20)
	expect_eq(t.total("clay"),0)
	var position := Roads.position(t.porters[0].path,t.porters[0].distance)
	expect_eq(t.build_road(Vector2(75,10),Vector2(75,34)),"")
	expect_true(position.distance_to(Roads.position(t.porters[0].path,t.porters[0].distance))<0.01)
	t.remove_road(2)
	step(t,96)
	t = replay(t)
	expect_eq(t.porters.size(),1)
	expect_eq(t.build_road(Vector2(52,10),Vector2(125,10)),"")
	step(t,75)
	expect_eq(t.sites[2].clay,3)
	expect_true(t.porters.is_empty())
	var pit := start()
	pit.place("pit",Vector2(-22,1))
	step(pit,192)
	pit.sites[2].labor = 0 # Start at the beginning of a shift after construction.
	var initial := pit.total("clay")
	step(pit,48)
	pit.assign(2,-1)
	step(pit,48)
	expect_eq(pit.total("clay"),initial)
	pit.assign(2,1)
	step(pit,48)
	pit.assign(2,-1)
	step(pit,48)
	expect_eq(pit.total("clay"),initial+2,"two half shifts make one full shift")


func test_ridge_convoy_and_return() -> void:
	var town := start()
	town.delivered = town.rules.requisition
	town.charters = 1
	town.landed = 24
	town.sites[0].stone = 8
	town.sites[0].wine = 12
	expect_eq(town.place("port",Vector2(10,-29)),"")
	expect_eq(town.civic.command(town,"oath","Port"),"")
	expect_true(town.civic.command(town,"oath","Road")!="")
	step(town,288)
	var port := town.index_of("port")
	expect_eq(town.sites[port].wine,12)
	expect_eq(town.sites[port].bread,48)
	town.civic.d.water = 0
	var before := town.free_workers()
	expect_eq(town.civic.command(town,"sailing","Bread + Crew"),"")
	expect_eq(town.free_workers(),before-2)
	var team := town.frontier.convoy().duplicate()
	expect_true(town.civic.command(town,"enlist",str(team[0]))!="")
	step(town,192)
	town = replay(town)
	expect_true(town!=null,"save after the closed day")
	if town==null:
		return
	expect_eq(town.frontier.convoy(),team)
	expect_eq(town.frontier.data.sailing.day,2)
	step(town,192)
	expect_true(town.frontier.data.won)
	expect_eq(town.free_workers(),before)
	expect_eq(town.sites[port].wine,4)
	expect_eq(town.frontier.data.sailing.missed,0)
	expect_true(town.frontier.convoy().is_empty())
	expect_true(town.civic.command(town,"sailing","Wine")!="")
	expect_true(replay(town)!=null)


func test_partner_and_disconnect() -> void:
	var town := start()
	expect_eq(town.place("house",Vector2(-25,1)),"")
	expect_eq(town.build_road(Vector2(52,10),Vector2(122,10)),"")
	expect_eq(town.place("farm",Vector2(80,25)),"")
	step(town,288)
	var id: String = str(town.civic.d.families[0].id)
	expect_eq(town.civic.command(town,"partner",id),"")
	expect_eq(town.frontier.away(town,2),1)
	town = replay(town)
	expect_eq(town.frontier.helpers(town,3),1)
	expect_eq(town.remove_road(2),"")
	expect_eq(town.frontier.helpers(town,3),0)
	expect_eq(town.frontier.away(town,2),0)


func test_legacy_midseason_and_winter() -> void:
	for level in ["Settler","Magistrate","Frontier"]:
		for day in [17,37,48]:
			var town := Town.new(true)
			town.found(Vector2.ZERO,level)
			var old := town.to_dict()
			old.format = "colony-2"
			old.erase("civic")
			old.year = 5
			old.tick = (day-1)*96
			var loaded: Town = Town.from_dict(old)
			expect_true(loaded!=null)
			if loaded:
				expect_eq(loaded.civic.d.raid,192+day+24)
				expect_true(replay(loaded)!=null)


func test_forecast_relief_and_repayment() -> void:
	var t := start()
	t.sites[0].bread = 5
	var snapshot := t.to_dict()
	expect_eq(t.civic.supper(t,false),7)
	expect_eq(t.to_dict(),snapshot,"forecast leaves meals and moods untouched")
	expect_eq(t.civic.command(t,"relief"),"")
	expect_eq(t.civic.supper(t,false),0)
	expect_true(t.civic.command(t,"relief")!="")
	t.tick = t.YEAR*t.TICKS
	t.next_spring()
	var wealth: int = t.civic.d.wealth
	t.step()
	expect_eq(t.civic.d.wealth,wealth-12)
	expect_eq(t.frontier.data.debt,0)


func test_road_and_civic_obligations() -> void:
	for goal in ["Road","Civic"]:
		var town := start()
		town.delivered = town.rules.requisition
		var c = town.civic
		expect_eq(c.command(town,"oath",goal),"")
		if goal=="Road":
			town.surveys.append(c.d.districts[0].pos)
			expect_true(c.command(town,"pact","0")!="","a rival controls this road")
			town.surveys.append(c.d.districts[1].pos)
			expect_eq(c.command(town,"pact","1"),"")
			expect_eq(c.command(town,"rally","",0),"")
			expect_eq(c.command(town,"enlist","1"),"")
			expect_eq(c.command(town,"enlist","2"),"")
		else:
			for kind in ["house","house","house","house","house","house","well","well"]:
				var lot := town._site(kind,Vector2(-43+town.sites.size()*9,16))
				lot.built = true
				if kind=="well":
					lot.staff = 1
				town.sites.append(lot)
			town._rebuild()
		step(town,5*96)
		expect_eq(town.frontier.data.progress,5,goal)
		expect_true(not town.frontier.data.won)
		town = replay(town)
		step(town,96)
		expect_true(town.frontier.data.won,goal)
		if goal=="Road":
			expect_eq(town.sites[0].copper,12)
		else:
			expect_true(town.civic.d.petition)
