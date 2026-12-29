extends "res://src/sim/districts.gd"
## Merchant visits, supply lines, military expeditions and the imperial mandate.
const ARMS := Levy.ARMS
const REQUESTS := [["bread",16],["tools",3],["cohort",1],["wine",6],["tiles",6]]
const ENEMIES := ["Horse","Spears","Archers","Siege"]


func configure(t) -> void:
	var opts: Dictionary = d.options
	apply_map(t)
	var yard: Dictionary = t.sites[t.index_of("yard")]
	if opts.supplies != "Normal":
		var factor := 1.5 if opts.supplies == "Abundant" else 0.75
		t.rules.timber = roundi(t.rules.timber*factor)
		yard.wood = t.rules.timber
		yard.bread = roundi(yard.bread*factor)
	if opts.arms == "Issued":
		yard.spears = 3
		yard.shields = 3
	d.camps = opts.camps
	t.tick = t.SEASONS.find(opts.start)*12*t.TICKS
	d.raid = date(t)+int(opts.grace)
	for n in book.districts.size():
		var node: Array = book.districts[n]
		var rival: bool = n < int({"One":1,"Three":3,"None":0}[opts.rivals])
		d.districts.append({"name":node[0],"resource":node[1],"pos":[node[2],node[3]],
			"owner":"Rival" if rival else "Free","stock":0,"food":0,"route":"Idle",
			"trust":0,"ally":false,"wage":false,"progress":0,"relic":true})
	index(t)
	census(t)


func apply_map(t) -> void:
	if d.map_seed:
		var rng := RandomNumberGenerator.new()
		rng.seed = int(d.map_seed)
		var origins: Array = Content.load_json("res://data/colony.json").deposits.duplicate(true)+book.ores.duplicate(true)
		for i in range(origins.size()-1,0,-1):
			var j := rng.randi_range(0,i)
			var temp: String = origins[i][0]
			origins[i][0] = origins[j][0]
			origins[j][0] = temp
			origins[i][1] += rng.randi_range(-9,9)
			origins[i][2] += rng.randi_range(-9,9)
		t.rules.deposits = origins
		t.version += 1


func price(key: String, buying := false) -> int:
	var base := int(book.prices[key])
	var quote := base+2-int(d.prices.get(key,0))
	return maxi(1,quote)+ (ceili(base*0.5)+1-int("Caravans" in d.research) if buying else 0)


func merchant(t) -> void:
	for key in d.prices.keys():
		if date(t)%6 == 0:
			d.prices[key] = maxi(0,d.prices[key]-1)
	for i in ids("exchange"):
		var shop: Dictionary = t.sites[i]
		if shop.workforce == 0 or distance(t,i,t.index_of("exit")) == INF:
			continue
		var slots := int(shop.workforce*shop.tier)+int(d.horses)
		for key in d.trade:
			var rule: Dictionary = d.trade[key]
			if not slots or rule.mode == "Off" or shop.filter not in ["All",key]:
				continue
			var route: bool = key in d.routes
			var due := date(t)%(2 if route else 6) == 0
			var load := 4+2*int(d.horses)+int(d.fleet>0 and t.owns("port"))*4
			var left := available(t,key,i,shop.radius)-int(rule.target)
			var dest: int = t.index_of(t.pantry()) if book.food.has(key) else t.index_of("yard")
			if key=="grain":
				var choices := near(t,i,ids("granary"),shop.radius)
				dest = -1 if choices.is_empty() else choices.front()
			if left<0 and rule.mode in ["Import","Balance"]:
				if dest<0 or distance(t,i,dest)>shop.radius:
					shop.reason = "No receiving store in range for "+key
					continue
				if key=="grain":
					left = int(t.sites[dest].grain)-int(rule.target)
				left += Logistics.inbound(t,dest,key)
				left = mini(0,left)
			if left > 0 and rule.mode in ["Export","Balance"] and key not in book.raw:
				if book.prices[key] >= 5 and not route:
					shop.reason = "Buy a route for "+key
					continue
				if due:
					var amount := mini(left,mini(shop[key],load))
					if amount and int(d.prices.get(key,0)) < int(book.prices[key])+2:
						var earnings := price(key)*amount+int(d.edict=="Markets")*2
						shop[key] -= amount
						d.wealth += earnings
						d.prices[key] = int(d.prices.get(key,0))+ceili(amount/3.0)
						record("sales",earnings)
						shop.trace = "Sold %d %s for %d" % [amount,key,earnings]
						slots -= 1
			elif left < 0 and rule.mode in ["Import","Balance"] and due:
				var unit := price(key,true)
				var quantity := mini(load,mini(-left,floori(float(d.wealth)/unit)))
				if quantity>0:
					shop[key] += quantity
					var sent := Logistics.send(t,i,dest,key,quantity,"Merchant")
					if sent!=quantity:
						shop[key] -= quantity-sent
						continue
					d.wealth -= unit*quantity
					d.prices[key] = maxi(-3,int(d.prices.get(key,0))-1)
					record("imports",quantity*unit)
					shop.trace = "Bought %d %s for %d" % [quantity,key,quantity*unit]
					slots -= 1


func animal(t, i: int, kind: String) -> String:
	var pen: Dictionary = t.sites[i]
	var herd := kind == "herd"
	var count := int(pen.herd+pen.young) if herd else int(d.ox+d.horses+d.mules)
	var slots := 4*int(pen.tier) if herd else 2+4*staffed(t,"stable")
	for order in d.orders:
		if order.site == i and herd or not herd and order.kind != "herd":
			count += 1
	if count >= slots:
		return "No room. Staff stables or expand the pasture."
	if d.wealth < 6:
		return "Need 6 town wealth"
	d.wealth -= 6
	d.orders.append({"site":i,"kind":kind,"due":date(t)+2})
	return ""


func regional(t) -> void:
	for order in d.orders.duplicate():
		if order.due <= date(t) and distance(t,order.site,t.index_of("exit")) < INF:
			if order.kind == "herd":
				t.sites[order.site].herd += 1
				t.version += 1
			else:
				d[order.kind] += 1
			d.orders.erase(order)
			t._note("A livestock order arrived.")
	var ships := int(d.fleet)-int(d.escort)-int(d.expedition>0 and d.get("voyage",false))
	var packs := mini(d.mules,staffed(t,"station"))
	for region in d.districts:
		if region.ally and date(t)%8 == 0 and staffed(t,"exchange")>0:
			d.wealth += 1+floori(Roads.point(region.pos).distance_to(Roads.point(t.sites[t.index_of("yard")].pos))/100.0)
		if region.owner != "Settled":
			continue
		if region.food > 0 and (not region.wage or d.purse>0):
			region.food -= 1
			region.stock += (3 if region.wage else 2)+int(region.progress)
			if region.wage:
				d.purse -= 1
		if date(t)%3 or region.route == "Idle":
			continue
		match region.route:
			"Mule":
				if packs<=0:
					continue
				packs -= 1
			"Ship":
				if ships<=0 or not t.owns("port"):
					continue
				ships -= 1
			"Charter":
				if d.wealth<3:
					continue
				d.wealth -= 3
		var cargo := mini(region.stock,10 if region.route=="Ship" else 6)
		if region.food <= 6 and take(t,"bread",3):
			region.food += 3
		region.stock -= cargo
		t.sites[t.index_of("yard")][region.resource] += cargo
		record("barter",cargo)


func survey(t, p: Vector2) -> void:
	for region in d.districts:
		if region.relic and Roads.point(region.pos).distance_to(p) <= t.SURVEY_RADIUS:
			region.relic = false
			d.cache += 1
			d.machinery += 1
			d.danger += 3
			if d.danger>=8 and not d.crisis:
				d.crisis = date(t)+6
			t._note("Ruins in "+region.name+". Open the cache or send it to Rome.")


func district_action(t, n: int, key: String) -> String:
	if n < 0 or n >= d.districts.size():
		return "Choose a district"
	var region: Dictionary = d.districts[n]
	if not t.surveyed(Roads.point(region.pos)):
		return "Survey this district on the regional map first"
	match key:
		"ally":
			if region.owner != "Rival" or region.ally or d.wealth<5:
				return "A gift to a rival costs 5 wealth"
			d.wealth -= 5
			region.trust += 1
			region.ally = region.trust >= 2
		"claim":
			if region.ally or region.owner not in ["Rival","Free"] or d.influence<6:
				return "Need 6 influence and an unallied district"
			if region.owner == "Rival" and strength(t,true)<7:
				return "Contested claim. Bring 7 attack strength."
			d.influence -= 6
			region.owner = "Claimed"
		"settle","demesne":
			var cost := 8 if key == "demesne" else 12
			if region.owner != "Claimed" or d.purse < cost:
				return "Claim first. Need %d treasury." % cost
			d.purse -= cost
			region.owner = "Settled"
			region.wage = key == "demesne"
			region.food = 6
			region.route = "Charter"
		"improve":
			if region.owner!="Settled" or region.progress or d.wealth<8 or not take(t,"tools",2):
				return "Specialize once with two tools and eight wealth"
			d.wealth -= 8
			region.progress = 1
		"route":
			if region.owner != "Settled":
				return "Fund a camp first"
			cycle(region,"route",["Idle","Charter","Mule","Ship"])
	return ""


func cycle(dict: Dictionary, key: String, choices: Array) -> void:
	dict[key] = choices[(choices.find(dict[key])+1)%choices.size()]


func muster(t, arm: String, family := "") -> String:
	return Levy.recruit(t,arm,family)


func mobilize(t) -> void:
	d.arrive = date(t)
	if d.rally >= 0:
		var meters := distance(t,t.index_of("yard"),d.rally)
		if meters<INF:
			d.arrive += ceili(meters/(160.0 if d.march=="Run" else 80.0))


func release(t) -> void:
	var yard: Dictionary = t.sites[t.index_of("yard")]
	for soldier in d.militia:
		for item in ARMS[soldier.type]:
			yard[item] += 1
		if soldier.armor != "":
			yard[soldier.armor] += 1
		if soldier.type == "Horse":
			d.horses += 1
	d.militia.clear()
	census(t)


func strength(t, attacking := false) -> int:
	var power := int(d.guard)*4+int(d.mercs)*6
	var army: bool = power>0
	for unit in d.militia:
		if t.frontier.data.wounded.any(func(w):return w.name==unit.family):
			continue
		army = true
		var bonus := 2
		if unit.type in ["Spears","Pikes"] and d.enemy=="Horse" and d.stance=="Brace":
			bonus += 3
		if unit.type in ["Archers","Bolts"]:
			bonus += int(d.enemy=="Spears")*3+int(d.fire=="Volley")-int(d.weather=="Rain")
		if unit.type in ["Horse","Blades"] and d.enemy=="Archers":
			bonus += 3
		power += bonus+int({"":0,"cuirass":3,"mail":2,"helmets":1,"padding":1}[unit.armor])
	if d.rally>=0 and (d.arrive>date(t) or distance(t,t.index_of("yard"),d.rally)==INF):
		army = false
		power = 0
	if attacking and army:
		power += 3*t.total("ballista")+2*int(d.stance=="Press")
	if army:
		power += int(d.line=="Loose" and d.enemy=="Archers")*2+int(d.line=="Deep" and d.enemy=="Horse")
		power += int(d.approval>=70)-int(d.approval<35)-int(d.fatigue/3)-int(d.morale<30)*2
	if not attacking:
		var home: int = t.index_of("yard")
		if d.rally>=0 and army:
			var post: Dictionary = t.sites[d.rally]
			if d.arrive>date(t) or distance(t,home,d.rally)==INF:
				power = 0
			elif (post.pos[0]>=t.sites[home].pos[0]) == (d.facing=="East"):
				power += 2+int(terrain(Roads.point(post.pos)).sand>65)
			if post.kind=="tower":
				power += 1
		for i in near(t,home,ids("tower")+ids("wall")+ids("arch"),120):
			var site: Dictionary = t.sites[i]
			var east: bool = site.pos[0] >= t.sites[home].pos[0]
			if site.damage or east != (d.facing=="East"):
				continue
			if site.kind == "tower":
				power += 2*int(site.workforce)
			elif site.kind=="wall" or site.closed:
				power += int(site.tier) if d.enemy!="Siege" else 0
		if army and d.options.raids!="Off" and d.facing!=t.frontier.data.watch and date(t)>=d.raid-3:
			power = maxi(0,power-2)
		power += int(d.escort)*3+int(d.shelter)*2+int(d.blessing=="Mars")*2
		power += d.districts.filter(func(r):return r.ally).size()*2
	return maxi(0,power)


func threat(t) -> int:
	return 2+int(t.year)+int(d.camps)+int(d.danger/6)+int(t.level=="Frontier")*2


func conflict(t) -> void:
	var day := date(t)
	for i in ids("curia")+ids("legion"):
		var lot: Dictionary = t.sites[i]
		if lot.dispatch_day and day>=lot.dispatch_day and lot.workforce and not lot.damage:
			if lot.kind=="curia" and t.housing()<=t.rules.households:
				lot.reason = "Waiting for a vacancy"
				continue
			if lot.kind=="curia":
				t.rules.households += 1
				t._note("A sponsored household arrived.")
			else:
				d.guard += 1
				t._note("A trained cohort joined the guard.")
			lot.dispatch_day = 0
	if day%4==0:
		var bill := int(d.guard)+4*int(d.mercs)
		if bill>d.purse:
			d.guard = 0
			d.mercs = false
			t._note("Unpaid soldiers left.")
		else:
			d.purse -= bill
	if d.expedition and day>=d.expedition:
		d.expedition = 0
		d.machinery += 1
		d.petition = true
		d.cache += 1
		t._note("Scouts returned with a cache and refugees.")
	if d.militia:
		d.fatigue = mini(9,d.fatigue+int(d.march=="Run")+int(day%4==0))
	else:
		d.fatigue = maxi(0,d.fatigue-2)
	if d.options.raids=="Off":
		return
	if day==d.raid-3:
		t._note("Raid in three days. Muster in Council or hire auxiliaries.")
	if day < d.raid:
		return
	var won := strength(t)>=threat(t)
	t.frontier.data.battle = "Day %d  ·  %s road  ·  %d defense against %d  ·  %s" % [t.day(),t.frontier.data.watch,strength(t),threat(t),"Held" if won else "Breached"]
	if won:
		d.peace = mini(100,d.peace+5)
		d.influence += 3
		d.captives += 1
		d.morale = mini(100,d.morale+6)
		t._note("The watch held. A captive awaits a decision.")
	else:
		d.wealth = maxi(0,d.wealth-6)
		d.peace = maxi(0,d.peace-10)
		d.morale = maxi(0,d.morale-12)
		if d.militia and t.rules.households>1:
			Levy.casualty(t)
		if d.morale<=20:
			release(t)
			d.morale = 30
		if d.fleet and not d.escort and not d.expedition:
			d.fleet -= 1
		t._note("Raiders broke through. Wealth and peace fell.")
	if d.fire=="Volley" and d.militia.size()>1:
		var wounded: Dictionary = d.militia.back()
		t.frontier.data.wounded.append({"name":wounded.family,"until":day+3})
		t._note(wounded.family+" was wounded by a volley and needs three days of rest.")
	d.raid += 8 if d.options.raids=="Frequent" else 20
	d.enemy = ENEMIES[(ENEMIES.find(d.enemy)+1)%4]
	d.camps = mini(3,d.camps+1)


func request() -> Array:
	return REQUESTS[int(d.order)%REQUESTS.size()]


func dispatch(t) -> String:
	if d.fulfilled:
		return "The order is complete"
	var goods := request()
	if goods[0]=="cohort":
		if d.guard<=0:
			return "Recruit a professional cohort first"
		d.guard -= 1
	elif not take(t,goods[0],goods[1]):
		return "Insufficient free stock"
	d.fulfilled = true
	d.reputation += 1
	d.favor = mini(100,d.favor+8)
	d.patience = maxi(0,d.patience-3)
	d.influence += 3
	d.wealth += 6
	return ""


func mandate(t) -> void:
	var rank := 1+int(d.prosperity>=12)+int(d.prosperity>=20 and d.culture>=24)+int(t.owns("capitol") and d.prosperity>=32)
	if rank>d.rank:
		d.rank = rank
		d.knowledge += 2
		t._note("Settlement rank %d. Review civic privileges." % rank)
	if d.crisis>0 and d.crisis<=date(t):
		d.crisis = 0
		d.refuse += 6
		d.taint += 2
		d.hope = maxi(0,d.hope-8)
		t._note("Uncleared ruins fouled the water.")
	if d.promised and date(t)>=d.promised:
		d.hope = clampi(d.hope+(12 if d.approval>=70 else -20),0,100)
		d.promised = 0
	if t.day()%12 == 0:
		if not d.fulfilled:
			d.favor = maxi(0,d.favor-4)
			d.patience += 1
		d.fulfilled = false
		d.order += 1
		d.petition = true
		if d.patience >= 4 or d.hope<=10:
			d.wealth = maxi(0,d.wealth-6)
			d.hope = maxi(15,d.hope)
			t._note("Rome imposed a fine. Fulfil a request to ease pressure.")
	if t.day() == 48 and d.options.dues != "None":
		var bill := ceili(t.rules.households/4.0)+int(t.year)
		if d.options.dues == "Heavy":
			bill *= 2
		if d.purse<bill:
			d.favor = maxi(0,d.favor-15)
		d.purse = maxi(0,d.purse-bill)
		record("tribute",bill)
	var regions: int = d.districts.filter(func(r): return r.owner=="Settled").size()
	var allies: int = d.districts.filter(func(r): return r.ally or r.owner!="Rival").size()
	var feat: bool = {"Civic":d.culture>=36,"Military":strength(t)>=12,"Commerce":d.wealth>=100}[d.trophy]
	d.held = d.held+1 if t.owns("monument") and feat else 0
	d.score = int(d.culture+d.prosperity+d.peace+d.favor+d.reputation*10+regions*25)
	var goals := {"Prosperity":d.prosperity>=24 and d.culture>=36 and d.favor>=60,
		"Dominion":t.frontier.data.fed>=6,"Pacification":allies==4 and d.camps==0 and (d.options.rivals!="None" or d.options.camps>0 or t.frontier.data.pacts.size()>=2),"Monument":d.held>=12,"Open":false}
	for achievement in goals:
		if goals[achievement] and achievement not in d.honors:
			d.honors.append(achievement)
			d.knowledge += 4
	if d.victory=="" and goals[d.options.mission]:
		d.victory = "%s • year %d, day %d" % [d.options.mission,t.year,t.day()]
		d.campaign += 1
		t._note("Mandate achieved. Continue to govern or found a successor colony.")
