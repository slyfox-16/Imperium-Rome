extends "res://tests/test_case.gd"

const Colony := preload("res://src/sim/colony.gd")
const Vicus := preload("res://src/sim/vicus.gd")
const Roads := preload("res://src/sim/roads.gd")


func start() -> Colony:
	var t := Colony.new(true)
	t.civic.d.options.raids = "Off"
	expect_eq(t.found(Vector2.ZERO,"Settler"),"")
	return t


func advance(t: Colony, n: int) -> void:
	for i in n:
		t.step()


func restore(t: Colony) -> Colony:
	return Colony.from_dict(JSON.parse_string(JSON.stringify(t.to_dict(),"",true,true)))


func test_vicus() -> void:
	var t := start()
	var a := Vector2(52,10)
	var b := Vector2(120,10)
	var p := Vector2(80,34)
	var snapshot := t.to_dict()
	var plan := Vicus.survey(t,a,b,p)
	var deep := Vicus.survey(t,a,b,p,false,25.5)
	expect_eq(deep.error,"")
	expect_true(Vicus.area(deep.homes[0].parcel)>Vicus.area(plan.homes[0].parcel))
	expect_eq(plan.error,"","survey")
	expect_eq(t.to_dict(),snapshot,"preview is read only")
	expect_true(Vicus.survey(t,a,Vector2(53,10),p,true).error!="")
	expect_eq(t.to_dict(),snapshot,"failed planning is atomic")
	if plan.error:
		return
	expect_eq(Vicus.survey(t,a,b,p,true),plan,"the preview becomes the district")
	expect_eq(t.timber_left(),94)
	expect_eq(t.sites.size(),6)
	for i in range(2,6):
		expect_true(t.network.route(0,i).size()>0,"reachable door")
		expect_true(Vicus.valid(t.sites[i].parcel,Roads.point(t.sites[i].pos)))
	var edge: Array = t.sites[2].parcel
	expect_eq(edge[2],t.sites[3].parcel[3],"shared boundary")
	expect_true(t.road_error(Roads.point(edge[2]),Roads.point(edge[3]))!="","protect rear plot")
	expect_true(Vicus.survey(t,a,b,p,true).error!="","no duplicates")
	var bad := t.to_dict()
	bad.sites[2].parcel = [1,2,3,4]
	expect_true(Colony.from_dict(bad)==null)
	var reloaded := restore(t)
	expect_true(reloaded!=null,"save curved rows")
	if reloaded:
		advance(reloaded,96*6)
		expect_eq(reloaded.housing(),8,"households built the street")
		expect_eq(reloaded.sites[2].occupants,2)


func test_arms_on_cut_road() -> void:
	var t := start()
	var a := Vector2(52,10)
	var b := Vector2(125,10)
	expect_eq(t.build_road(a,b),"")
	expect_eq(t.place("forge",Vector2(108,1)),"")
	advance(t,288)
	expect_true(t.sites[2].built)
	t.sites[0].spears = 0
	t.sites[0].iron = 1
	t.sites[0].planks = 1
	t.sites[2].mode = 4
	t.sites[2].batch = 1
	t.civic.dawn(t)
	for k in 96:
		Colony.Logistics.move(t)
	t.civic.run_shop(t,2,1)
	expect_eq(t.sites[2].spears,3,"finished weapons wait at the forge")
	expect_true(t.civic.command(t,"enlist",t.civic.d.families[5].name)!="","missing arms leave smith on shift")
	expect_eq(t.sites[2].staff,1)
	var name: String = t.civic.d.families[4].name
	expect_true(t.civic.command(t,"enlist",name)!="")
	expect_eq(t.sites[0].shields,3,"atomic enlistment")
	for i in 100:
		t.step()
		if t.carts.any(func(c):return c.job.get("loaded",false) and c.job.item=="spears"):
			break
	expect_eq(t.total("spears"),0,"spear is cargo")
	expect_eq(t.reserved(0,"spears",true),3)
	expect_eq(t.remove_road(2),"")
	advance(t,120)
	expect_eq(t.sites[0].spears,0)
	var replay := restore(t)
	expect_true(replay!=null,"save loaded arms")
	if not replay:
		return
	expect_eq(replay.build_road(a,b),"")
	advance(replay,96)
	expect_eq(replay.sites[0].spears,3)
	var before := replay.free_workers()
	expect_eq(replay.civic.command(replay,"enlist",name),"")
	expect_eq(replay.free_workers(),before-1)
	expect_eq(replay.civic.d.families[4].job,-2)
	expect_eq(replay.civic.d.militia[0].family,name)
	expect_true(replay.civic.command(replay,"enlist",name)!="")
	replay = restore(replay)
	expect_eq(replay.civic.command(replay,"release"),"")
	expect_eq(replay.free_workers(),before)
	expect_eq(replay.total("spears"),3)
	expect_eq(replay.total("shields"),3)


func test_specific_loss_and_old_levy() -> void:
	var t := start()
	var d: Dictionary = t.civic.d
	var name: String = d.families[4].name
	var survivor: String = d.families.back().name
	expect_eq(t.civic.command(t,"enlist",name),"")
	var bad := t.to_dict()
	bad.civic.militia = [{}]
	expect_true(Colony.from_dict(bad)==null)
	var old := t.to_dict()
	old.civic.militia[0].erase("family")
	old.civic.families[4].job = -1
	var migrated: Colony = Colony.from_dict(old)
	expect_true(migrated!=null)
	if migrated:
		expect_true(migrated.civic.d.militia[0].has("family"))
	d.options.raids = "Frequent"
	d.enemy = "Archers"
	d.raid = 1
	d.camps = 3
	advance(t,96)
	expect_true(not d.families.any(func(f):return f.name==name))
	expect_eq(d.families.back().name,survivor)
	expect_eq(d.families.size(),11)
	expect_true(d.militia.is_empty())


func test_release_cancels_dusk_output() -> void:
	var t := start()
	expect_eq(t.place("pit",Vector2(-20,2)),"")
	expect_eq(t.place("forester",Vector2(24,2)),"")
	advance(t,192)
	t.assign(3,-1)
	t.step()
	var clay := t.total("clay")
	t.assign(2,-1)
	t.assign(3,1)
	advance(t,95)
	expect_eq(t.total("clay"),clay)
	expect_eq(t.sites[2].workforce,0)


func test_call_up_costs_work() -> void:
	var t := start()
	expect_eq(t.place("pit",Vector2(-20,2)),"")
	advance(t,193)
	var staff: Array = t.civic.d.families.filter(func(f):return f.job==2)
	expect_eq(staff.size(),1)
	var family: String = staff[0].name
	var clay := t.total("clay")
	var free := t.free_workers()
	expect_eq(t.civic.command(t,"enlist",family),"")
	expect_eq(t.sites[2].staff,0)
	expect_eq(t.free_workers(),free)
	advance(t,95)
	expect_eq(t.total("clay"),clay)
	expect_eq(t.civic.d.militia[0].family,family)
	t.civic.command(t,"release")
	expect_eq(t.free_workers(),free+1)


func test_legacy_raid_clock() -> void:
	var t := start()
	var old := t.to_dict()
	old.format = "colony-2"
	old.year = 5
	old.erase("civic")
	var revived: Colony = Colony.from_dict(old)
	expect_true(revived!=null)
	if revived:
		expect_eq(int(revived.civic.d.raid),217)
