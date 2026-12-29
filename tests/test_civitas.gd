extends "res://tests/test_case.gd"

const Colony := preload("res://src/sim/colony.gd")
const Kit := preload("res://src/ui/roman_kit.gd")


func start() -> Colony:
	var t := Colony.new(true)
	t.civic.d.options.raids = "Off"
	t.found(Vector2.ZERO,"Settler")
	return t


# Tests use finished lots with doors on the founding road. Construction itself
# is exercised through the scene playthrough and the normal cart queue.
func add(t: Colony, kind: String, x: int, staff := 1) -> int:
	var lot := t._site(kind,Vector2(x,16))
	lot.built = true
	if t.definitions[kind].has("staff"):
		lot.staff = staff
	if kind=="mine":
		lot.vein = 20
	t.sites.append(lot)
	t._rebuild()
	return t.sites.size()-1


func days(t: Colony, count: int) -> void:
	for i in count*t.TICKS:
		t.step()


func supply_shift(t: Colony) -> void:
	t.civic.dawn(t)
	for k in Colony.TICKS:
		Colony.Logistics.move(t)


func test_every_building_and_recipe() -> void:
	var t := start()
	for kind in t.civic.book.buildings:
		var lot := t._site(kind,Vector2.ZERO)
		var kit := Kit.new()
		lot.built = true
		kit.building(lot,t.definitions[kind].radius,Color.WHITE)
		expect_true(kit.vertices.size()>8,kind)
	for kind in t.civic.book.recipes:
		var shop := add(t,kind,20)
		var lot: Dictionary = t.sites[shop]
		for n in t.civic.book.recipes[kind].size():
			var recipe: Dictionary = t.civic.book.recipes[kind][n]
			lot.mode = n
			lot.batch = 1
			t.civic.ox_left = 1
			for key in recipe.inputs:
				lot[key] += recipe.inputs[key]
			var amount := int(lot[recipe.good])
			t.civic.run_shop(t,shop,1)
			expect_eq(int(lot[recipe.good])-amount,int(recipe.count),kind+" "+recipe.good)
			expect_eq(lot.batch,0,"batch exhausted")


func test_access_capacity_filters_and_promotion() -> void:
	var t := start()
	var c := t.civic
	var market := add(t,"market",16)
	var well := add(t,"well",13)
	var first := add(t,"house",20)
	for x in [27,35,47]:
		add(t,"house",x)
	t.sites[0].apples = 24
	t.sites[0].planks = 8
	c.command(t,"exclude","apples",market)
	days(t,1)
	expect_eq(t.hungry,0,"direct collection")
	expect_eq(t.sites[market].visits,6)
	expect_eq(t.sites[well].visits,6)
	expect_true("market" in t.sites.back().missing)
	expect_true("water" in t.sites.back().missing)
	expect_true(c.command(t,"upgrade","",first).contains("food groups"))
	c.command(t,"exclude","None",market)
	days(t,1)
	expect_eq(c.command(t,"upgrade","",first),"")
	expect_eq(c.command(t,"upgrade","",well),"")
	expect_eq(c.command(t,"upgrade","",market),"")
	days(t,1)
	expect_true("well" in t.sites.back().reach)
	expect_eq(t.sites[market].visits,8)
	var workers := t.free_workers()
	expect_eq(c.command(t,"convert","forge",first),"")
	expect_eq(t.free_workers(),workers-2)
	c.command(t,"batch","",first)
	days(t,1)
	expect_eq(t.free_workers(),workers-2,"paused artisans stay in trade")
	expect_true(c.command(t,"convert","joiner",first)!="")
	var saved: Colony = Colony.from_dict(JSON.parse_string(JSON.stringify(t.to_dict())))
	expect_true(saved!=null)
	days(t,2)
	days(saved,2)
	expect_eq(t.to_dict(),saved.to_dict(),"council save")


func test_market_owner_and_street_break() -> void:
	var t := start()
	var c := t.civic
	var barn := add(t,"granary",20,0)
	var market := add(t,"market",28)
	t.sites[barn].eggs = 6
	t.sites[0].bread = 120
	t.build_road(Vector2(52,10),Vector2(92,10))
	var home := add(t,"house",76)
	t.sites[market].link = barn
	days(t,1)
	expect_eq(t.sites[market].reason,"Supplier needs staff")
	expect_eq(t.hungry,0)
	t.assign(barn,1)
	days(t,1)
	expect_true("dairy" in t.sites[home].groups)
	t.remove_road(2)
	days(t,1)
	expect_true("market" in t.sites[home].missing)
	expect_eq(t.hungry,2,"disconnected residents missed supper")


func test_draft_oats_pastures_and_competing_salt() -> void:
	var t := start()
	var c := t.civic
	var farm := add(t,"farm",-20)
	c.d.ox = 1
	c.d.draft = "Plow"
	c.dawn(t)
	expect_eq(c.spare_draft(t),0)
	expect_true(t.sites[farm].ox)
	var saw := add(t,"saw",24)
	t.sites[0].logs = 3
	c.run_shop(t,saw,1)
	expect_eq(t.sites[saw].planks,0)
	c.d.draft = "Saw"
	supply_shift(t)
	c.run_shop(t,saw,1)
	expect_eq(t.sites[saw].planks,3)
	var pen := add(t,"pasture",14)
	expect_eq(c.command(t,"order","herd",pen),"")
	days(t,3)
	expect_eq(t.sites[pen].herd,1)
	var works := add(t,"salter",26)
	var yard: Dictionary = t.sites[0]
	yard.milk = 3
	yard.salt = 1
	yard.fish = 4
	yard.pork = 3
	supply_shift(t)
	c.run_shop(t,works,1)
	expect_eq(t.total("cheese"),3)
	for n in [1,2]:
		t.sites[works].mode = n
		supply_shift(t)
		c.run_shop(t,works,1)
		expect_true(t.sites[works].reason.contains("salt"))
	t.sites[works].mode = 3
	yard.oats = 2
	yard.bread = 0
	yard.fish = 0
	yard.pork = 0
	expect_eq(c.supper(t),12,"protected oats")
	supply_shift(t)
	c.run_shop(t,works,1)
	expect_eq(t.total("feed"),4)
	t.tick = 36*t.TICKS
	c.livestock(t,pen)
	expect_eq(t.total("feed"),3)
	t.sites[works].feed = 0
	c.livestock(t,pen)
	expect_eq(t.sites[pen].herd,0)


func test_bills_rotations_and_alternate_drinks() -> void:
	var t := start()
	var c := t.civic
	var brew := add(t,"brewer",20)
	var shop: Dictionary = t.sites[brew]
	shop.mode = 2
	t.sites[0].apples = 5
	shop.reserve = 3
	supply_shift(t)
	c.run_shop(t,brew,1)
	expect_eq(shop.cider,0)
	shop.reserve = 2
	shop.limit = 4
	supply_shift(t)
	c.run_shop(t,brew,1)
	expect_eq(shop.cider,4)
	expect_eq(t.total("apples"),2)
	t.sites[0].honey = 4
	shop.mode = 3
	shop.reserve = 0
	supply_shift(t)
	c.run_shop(t,brew,1)
	expect_eq(shop.mead,4)
	var farm := add(t,"farm",-26,3)
	t.sites[farm].rotation = ["Oats","Fallow","Wheat"]
	t.tick = 18*t.TICKS
	days(t,1)
	expect_eq(t.total("oats"),0)
	c.command(t,"salvage","",farm)
	days(t,1)
	expect_true(t.total("oats")>0)
	t.year = 2
	t.sites[0].compost = 1
	t.tick = 19*t.TICKS
	days(t,1)
	expect_eq(t.sites[farm].fertilized,3)
	expect_eq(c.harvest_limit(t,t.sites[farm]),0)


func test_wealth_tithe_trade_and_settlement() -> void:
	var t := start()
	var c := t.civic
	var d: Dictionary = c.d
	var yard: Dictionary = t.sites[0]
	add(t,"exchange",22)
	add(t,"curia",15)
	add(t,"house",34)
	t.sites[0].tunics = 48
	expect_eq(c.command(t,"route","tunics"),"")
	c.command(t,"trade","tunics")
	c.command(t,"trade","tunics")
	var price := c.price("tunics")
	var wealth := int(d.wealth)
	var treasury := int(d.purse)
	days(t,2)
	expect_true(c.price("tunics")<price)
	expect_true(d.wealth>wealth)
	expect_eq(d.purse,treasury)
	c.command(t,"policy","tax")
	days(t,2)
	expect_true(d.purse>treasury,"taxed resident income")
	var food := int(yard.bread)
	expect_eq(c.command(t,"tithe"),"")
	expect_eq(yard.bread,food-6)
	expect_true(c.command(t,"claim","1")!="","survey first")
	t.surveys.append(d.districts[1].pos)
	expect_eq(c.command(t,"claim","1"),"")
	expect_eq(d.districts[1].owner,"Claimed")
	expect_eq(c.command(t,"settle","1"),"")
	days(t,3)
	expect_true(t.total("salt")>0)
	d.districts[1].route = "Idle"
	days(t,10)
	var count := int(d.districts[1].stock)
	days(t,2)
	expect_eq(d.districts[1].stock,count,"unprovisioned outpost stops")


func test_defense_health_water_and_victory() -> void:
	var t := start()
	var c := t.civic
	var d: Dictionary = c.d
	var free := t.free_workers()
	expect_eq(c.command(t,"muster","Spears"),"")
	expect_eq(t.free_workers(),free-1)
	expect_true(c.strength(t)>3)
	c.command(t,"release")
	expect_eq(t.free_workers(),free)
	c.command(t,"mercs")
	expect_eq(t.free_workers(),free)
	expect_true(d.purse<16)
	var source := add(t,"reservoir",22)
	var fountain := add(t,"fountain",32)
	var home := add(t,"house",44)
	add(t,"grove",-35)
	add(t,"clinic",12,2)
	d.priority = "Water"
	d.sick = 1
	t.sites[0].herbs = 2
	days(t,1)
	expect_true(t.sites[fountain].powered,"water powered")
	expect_true("fountain" in t.sites[home].reach,"fountain reached")
	expect_eq(d.sick,0)
	t.sites[source].mode = 1
	days(t,1)
	expect_true("fountain" not in t.sites[home].reach)
	d.taint = 2
	c.command(t,"automatic","",source)
	days(t,1)
	expect_eq(d.taint,0)
	add(t,"monument",-22)
	d.options.mission = "Monument"
	d.trophy = "Commerce"
	d.wealth = 120
	days(t,12)
	expect_true(d.victory!="","victory with continued play")
	expect_true(not t.finished())


func test_layout_water_and_gates() -> void:
	var t := start()
	var c := t.civic
	var before := t.sites.size()
	expect_true(t.frontage(Vector2(-40,20),Vector2(20,20),true)!="","blocked by crossing")
	expect_eq(t.sites.size(),before,"reject entire row")
	expect_eq(t.frontage(Vector2(-46,20),Vector2(-16,20),true),"")
	expect_eq(t.sites.size(),before+3)
	var tank := add(t,"reservoir",40)
	expect_eq(t.build_road(Vector2(52,10),Vector2(204,10)),"")
	var fountain := add(t,"fountain",186)
	c.dawn(t)
	expect_true(not t.sites[fountain].powered,"outside reservoir service")
	t.sites[0].planks = 4
	t.sites[0].tools = 1
	expect_eq(t.dig(Vector2(58,0),Vector2(190,30)),"")
	expect_eq(t.total("planks"),0)
	c.dawn(t)
	expect_true(t.sites[fountain].powered,"channel extension")
	expect_eq(c.command(t,"mode","",tank),"")
	c.dawn(t)
	expect_true(not t.sites[fountain].powered,"closed sluice")
	var arch := add(t,"arch",80)
	expect_true(not t.network.route(0,fountain).is_empty())
	c.command(t,"gate","",arch)
	expect_true(t.network.route(0,fountain).is_empty(),"closed gate interrupts traffic")
	c.command(t,"gate","",arch)
	expect_true(not t.network.route(0,fountain).is_empty())
	expect_true(Colony.from_dict(JSON.parse_string(JSON.stringify(t.to_dict())))!=null)


func test_options_orders_and_save_safety() -> void:
	var t := Colony.new(true)
	var c := t.civic
	c.command(t,"shuffle","712")
	c.command(t,"name","Nova Cosa")
	c.command(t,"option","start")
	c.command(t,"option","supplies")
	c.command(t,"option","rivals")
	t.found(Vector2.ZERO,"Settler")
	expect_eq(t.day(),13)
	expect_eq(t.sites[0].bread,198)
	var tower := add(t,"tower",-20)
	var yard: Dictionary = t.sites[0]
	yard.swords = 2
	add(t,"house",30)
	var legion := add(t,"legion",26)
	expect_eq(c.command(t,"train","",legion),"")
	expect_eq(c.command(t,"rally","",tower),"")
	expect_eq(c.command(t,"muster","Spears"),"")
	expect_true(c.d.arrive>c.date(t))
	t.step()
	var save: Dictionary = JSON.parse_string(JSON.stringify(t.to_dict(),"",true,true))
	var restored: Colony = Colony.from_dict(save.duplicate(true))
	expect_true(restored!=null)
	expect_eq(restored.rules.name,"Nova Cosa")
	expect_eq(restored.rules.deposits,t.rules.deposits)
	days(t,4)
	days(restored,4)
	expect_eq(t.to_dict(),restored.to_dict(),"army, seed and building queues")
	expect_eq(t.civic.d.guard,1)
	save.civic.rally = 999
	expect_true(Colony.from_dict(save)==null)
	save.civic.rally = -1
	save.sites[tower].rotation = []
	expect_true(Colony.from_dict(save)==null)
	var classic := start().to_dict()
	classic.format = "colony-2"
	classic.erase("civic")
	for lot in classic.sites:
		lot.erase("rotation")
	var old: Colony = Colony.from_dict(classic)
	expect_true(old!=null)
	days(old,1)
	expect_eq(old.civic.d.families.size(),12)


func test_village_growth_and_recovery() -> void:
	var t := start()
	for x in [-45,-35,-25,-15,15,25,35]:
		add(t,"house",x)
	var office := add(t,"curia",8)
	expect_eq(t.civic.command(t,"train","",office),"")
	days(t,7)
	expect_eq(int(t.rules.households),14,"one sponsored and one migrant household")
	var repair := add(t,"oven",-22,0)
	t.sites[repair].damage = 1
	var wood := t.timber_left()
	expect_eq(t.civic.command(t,"repair","",repair),"")
	expect_eq(t.timber_left(),wood-3)
	expect_true(Colony.from_dict(t.to_dict())!=null,"wood repairs survive reload")
	var d: Dictionary = t.civic.d
	d.options.raids = "Frequent"
	d.raid = t.civic.date(t)
	d.camps = 3
	d.enemy = "Archers"
	expect_eq(t.civic.command(t,"muster","Spears"),"")
	days(t,1)
	expect_eq(d.dead,1,"militia loss")
	expect_eq(int(t.rules.households),13)
	expect_true(t.free_workers()>=0)


func test_three_year_career_without_granted_resources() -> void:
	var t := Colony.new(true)
	t.found(Vector2.ZERO,"Magistrate")
	t.assign(0,1)
	for plan in [["fishery",10,-29],["farm",-26,-4],["granary",-16,20],["mill",0,19],
			["oven",20,0],["house",-30,20],["house",-44,20],["house",22,20],
			["house",35,20],["house",48,20],["house",-48,0],["forester",36,0],
			["market",49,0],["well",-40,6]]:
		expect_eq(t.place(plan[0],Vector2(plan[1],plan[2])),"",plan[0])
	var farm := t.index_of("farm")
	for y in 3:
		t.toggle_shipping()
		days(t,11)
		if y==0:
			expect_eq(t.civic.command(t,"rotation","1",farm),"")
		var watch := t.index_of("watch")
		if watch>=0 and t.sites[watch].staff<1:
			t.assign(watch,1)
		for kind in ["market","well","granary"]:
			var i := t.index_of(kind)
			if t.sites[i].staff>0:
				t.assign(i,-1)
		t.assign(farm,4-int(t.sites[farm].staff))
		days(t,8)
		if y==0:
			expect_eq(t.place("watch",Vector2(2,-15)),"")
		t.assign(farm,-4)
		for kind in ["market","well","granary"]:
			var i := t.index_of(kind)
			if not t.sites[i].staff:
				t.assign(i,1)
		if y==0:
			expect_eq(t.civic.command(t,"plant","Hens",7),"")
			expect_eq(t.civic.command(t,"plant","Carrots",8),"")
		days(t,29)
		expect_true(t.succeeded(),"career year %d" % t.year)
		expect_eq(t.hungry,0)
		t.next_spring()
	expect_eq(t.charters,3)
