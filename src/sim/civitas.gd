extends "res://src/sim/province.gd"
## Public commands shared by the council, inspector and headless tests.

func valid_lot(site: Dictionary, template: Dictionary) -> bool:
	if not matches_schema(site,template):
		return false
	if site.rotation.size()!=3 or site.schedule.size()!=4 or not site.rotation.all(func(x):return x in book.crops):
		return false
	if site.tier<1 or site.tier>4 or site.specialty not in ["","estate"]+book.recipes.keys():
		return false
	if recipes(site) and site.mode>=recipes(site).size():
		return false
	return site.mode<3 or not recipes(site).is_empty()


func matches_schema(saved: Dictionary, defaults: Dictionary) -> bool:
	for key in defaults:
		var expected := typeof(defaults[key])
		var value := typeof(saved.get(key))
		if expected in [TYPE_INT,TYPE_FLOAT]:
			if value not in [TYPE_INT,TYPE_FLOAT]:
				return false
		elif value!=expected:
			return false
	return true


func valid_record(saved: Dictionary, count: int) -> bool:
	if saved.get("priority") not in ["Food","Water","Health","Security"]:
		return false
	if saved.get("trophy") not in ["Civic","Military","Commerce"] or saved.get("enemy") not in ENEMIES:
		return false
	if saved.get("standard") not in ["Red","Blue","Gold"] or saved.get("draft") not in ["Plow","Haul","Saw"]:
		return false
	if not matches_schema(saved,d) or saved.rally < -1 or saved.post < -1 or saved.post>=count or saved.rally>=count or saved.districts.size()!=book.districts.size():
		return false
	for key in book.options:
		if not book.options[key].any(func(v):return saved.options.get(key)==v):
			return false
	for district in saved.districts:
		if not district is Dictionary or not matches_schema(district,d.districts[0]) or district.resource not in book.prices:
			return false
	for key in saved.trade:
		if key not in book.prices or not saved.trade[key] is Dictionary or saved.trade[key].get("mode") not in ["Off","Import","Export","Balance"] or not matches_schema(saved.trade[key],{"mode":"","target":0}):
			return false
	for order in saved.orders:
		if not order is Dictionary or not matches_schema(order,{"site":0,"due":0,"kind":""}) or order.kind not in ["herd","ox","mules","horses"] or order.site<0 or order.site>=count:
			return false
	for family in saved.families:
		if not family is Dictionary or not matches_schema(family,d.families[0]) or family.home < -1 or family.job < -2 or family.home>=count or family.job>=count:
			return false
	for canal in saved.channels:
		if not canal is Array or canal.size()!=2 or not canal.all(func(p):return p is Array and p.size()==2):
			return false
	return true


func dawn(t) -> void:
	t.frontier.open_day(t)
	roster(t)
	waterworks(t)
	Logistics.prepare(t)
	d.bees = ids("house").any(func(i):return t.sites[i].yard_type=="Apiary" and t.sites[i].occupants>0)
	ox_left = int(d.ox)
	for i in ids("farm"):
		var field: Dictionary = t.sites[i]
		field.ox = d.draft=="Plow" and ox_left>0 and field.workforce>0 and t.day()<=27
		ox_left -= int(field.ox)
	if d.draft=="Saw":
		ox_left = mini(ox_left,staffed(t,"saw")+staffed(t,"kiln"))
	else:
		ox_left = maxi(0,ox_left-1)
	for i in ids("fishery"):
		if t.day()<=36 or "Nets" in d.research:
			t.sites[i].stock = mini(120,t.sites[i].stock+6+int(d.options.origin=="Mariners")*4)
	if not staffed(t,"forester") and t.day()%3==0:
		d.danger = maxi(0,d.danger-1)
	for i in ids("forester"):
		if t.day()%4 == 0:
			d.danger += int(t.sites[i].workforce) if t.sites[i].stock>0 else 0
			t.sites[i].stock += 5 if "Forestry" in d.research else 2


func dusk(t) -> int:
	census(t)
	finish_fields(t)
	produce(t)
	merchant(t)
	regional(t)
	services(t)
	var missed := households(t)
	decay(t)
	hazards(t)
	conflict(t)
	if t.rules.households!=d.families.size():
		census(t)
	t.frontier.close_day(t)
	mandate(t)
	return missed


func spare_draft(t) -> int:
	var animals := int(d.ox)
	if d.draft=="Plow":
		for i in ids("farm"):
			animals -= int(t.sites[i].get("ox",false))
	if d.draft=="Saw":
		animals -= ox_left
	for cart in t.carts:
		if cart.job.get("item","") in ["wood","logs"]:
			animals -= 1
	return animals


func promote(t, i: int) -> String:
	var lot: Dictionary = t.sites[i]
	if lot.tier >= (4 if lot.kind=="house" else 3):
		return "Already at maximum level"
	var cost := {"planks":2*int(lot.tier)}
	if lot.kind=="house":
		if not lot.occupants:
			return "A family must live here first"
		var needs := requirements(t,i,lot.tier+1)
		if needs:
			return "Missing "+", ".join(needs)
		if lot.tier == 3 and d.families.any(func(f):return f.home==i and f.job==Levy.SERVICE):
			return "Stand down this household before promotion"
		if lot.tier == 3 and (lot.specialty!="" or t.free_workers()<lot.beds):
			return "Villas require an ordinary home and free families"
	if lot.tier>=2:
		cost.tiles = 2
		cost.mortar = 1
	var problem := spend(t,cost,i)
	if problem:
		return problem
	lot.tier += 1
	if lot.kind=="temple":
		d.influence += 3
	t.version += 1
	return ""


func local(t, i: int, action: String, value: String) -> String:
	if i<0 or i>=t.sites.size():
		return "Select a site"
	var lot: Dictionary = t.sites[i]
	if action=="staff":
		return t.assign(i,int(value))
	if action=="priority":
		t.prioritize(i)
		return ""
	if not lot.built:
		return "Finish construction first"
	match action:
		"upgrade": return promote(t,i)
		"repair":
			if lot.damage and (take(t,"tools",1,i) or t.free_workers()>0 and take(t,"wood",3,i)):
				lot.damage = 0
			else:
				return "Need one tool or a free crew with three loose timber"
		"expand":
			if lot.kind!="house" or lot.extra or lot.specialty!="" or lot.tier==4 or not take(t,"planks",2,i):
				return "A plain house and two planks are required"
			lot.extra = true
			lot.beds += 1
			t.version += 1
		"plant":
			var price_tag := 4 if lot.extra else 2
			if value not in book.backyards or lot.specialty!="" or lot.tier==4 or d.wealth<price_tag:
				return "Use an ordinary home with sufficient town wealth"
			d.wealth -= price_tag
			lot.yard_type = value
			lot.since = date(t)
			t.version += 1
		"convert":
			if d.families.any(func(f):return f.home==i and f.job==Levy.SERVICE):
				return "Stand down this household before conversion"
			if lot.tier<2 or lot.tier==4 or lot.specialty!="" or t.free_workers()<lot.beds or lot.occupants!=lot.beds:
				return "Fill a level II or III house and release one worker per bed"
			if value!="estate" and not book.recipes.has(value):
				return "Choose a trade"
			lot.specialty = value
			lot.mode = 0
			t.version += 1
		"rotation":
			var year := int(value)
			if year==(t.year-1)%3 and t.day()>=13:
				return "The current crop has already ripened"
			var old: String = lot.rotation[year]
			lot.rotation[year] = book.crops[(book.crops.find(old)+1)%book.crops.size()]
			t.version += 1
		"mix": cycle(lot,"sand",[25,40,55,75])
		"salvage": cycle(lot,"mode",[0,1])
		"mode":
			if lot.kind=="pasture" and (lot.herd+lot.young or d.orders.any(func(o):return o.site==i)):
				return "Empty the enclosure before changing species"
			var choices := recipes(lot).size()
			if choices == 0:
				choices = 2 if lot.kind=="pasture" else 3
			lot.mode = (int(lot.mode)+1)%choices
			t.version += 1
		"order": return animal(t,i,value)
		"slaughter":
			slaughter(lot)
			t.version += 1
		"floor": cycle(lot,"floor",[0,12,24,48])
		"automatic": lot.automatic = not lot.automatic
		"shift": cycle(lot,"shift",["Normal","Extended","Maintain"])
		"radius": cycle(lot,"radius",[50,100,200,600])
		"batch": cycle(lot,"batch",[-1,0,1,5,10])
		"limit": cycle(lot,"limit",[0,6,12,24,48,96])
		"reserve": cycle(lot,"reserve",[0,2,5,10,20])
		"destination": cycle(lot,"destination",["Local","store","granary","yard"])
		"filter": lot.filter = value
		"exclude": lot.exclude = value
		"buffer": cycle(lot,"buffer",[0,3,6,12])
		"link": cycle(lot,"link",[-1]+ids(t.pantry())+ids("granary"))
		"schedule":
			var season := int(value)
			var goal := int(lot.schedule[season])+1
			lot.schedule[season] = -1 if goal>t.definitions[lot.kind].staff else goal
		"deep","machine":
			if lot[action] or d.machinery<=0 or not take(t,"gears",1,i):
				return "Requires one recovered mechanism and one gear"
			d.machinery -= 1
			lot[action] = true
		"gate":
			lot.closed = not lot.closed
			t._rebuild()
			t._reroute()
		"train":
			if lot.dispatch_day or not lot.staff:
				return "Staff the building and finish existing orders"
			var bill := {"bread":10} if lot.kind=="curia" else {"swords":1,"shields":1,"bread":4}
			var error := spend(t,bill,i)
			if error:
				return error
			lot.dispatch_day = date(t)+3
		"rally":
			if distance(t,t.index_of("yard"),i)==INF:
				return "Connect a road to the yard first"
			d.rally = i if d.rally!=i else -1
			mobilize(t)
		"post": d.post = i if d.post!=i else -1
		"demolish":
			if lot.dispatch_day:
				return "Finish the current order first"
			if i==d.rally:
				return "Move the military rally point first"
			if i<t.rules.sites.size() or lot.kind in t.WORKS or lot.staff or lot.specialty!="" or lot.tier==4 or lot.herd+lot.young:
				return "Protected or occupied. Release staff and livestock first."
			if t.carts.any(func(cart):return cart.at==i or cart.job.get("source")==i or cart.job.get("to")==i) or d.orders.any(func(o):return o.site==i):
				return "Wait for carts or livestock deliveries"
			if distance(t,t.index_of("yard"),i)==INF:
				return "Reconnect this site before salvaging it"
			if t.porters.any(func(job):return job.source==i or job.to==i):
				return "Wait for porter deliveries"
			if lot.vein>=0:
				t.veins[str(lot.vein)] = int(lot.stock)
			# Keep the former entrance until all reclaimed material reaches the yard.
			var yard: int = t.index_of("yard")
			var door: Vector2 = t.network.graph.get_point_position(t.network.entrances[i])
			for key in book.prices.keys()+["logs"]:
				if lot[key]>0:
					Logistics.send(t,i,yard,key,lot[key],"Salvage")
			lot.logs = floori(lot.wood*0.5)
			Logistics.send(t,i,yard,"logs",lot.logs,"Salvage")
			t.earned_timber -= int(t.definitions[lot.kind].wood)
			t.sites[i] = t._site("ruin",Roads.point(lot.pos))
			t.sites[i].door = Roads.pair(door)
			t.sites[i].built = true
			t._rebuild()
			t._reroute()
		_: return "Unknown order"
	census(t)
	return ""


func command(t, action: String, value := "", i := -1) -> String:
	if not t.ready_to_found() and not t.finished() and action in ["oath","partner","relief","sailing","companion","pact"]:
		return t.frontier.command(t,action,value,i)
	if action=="name":
		if value.strip_edges().is_empty():
			return "Enter a colony name"
		d.title = value.strip_edges().left(18)
		t.rules.name = d.title
		return ""
	if t.ready_to_found():
		if action=="shuffle":
			d.map_seed = int(value) if value else randi_range(1,99999)
			apply_map(t)
			return ""
		if action=="option" and book.options.has(value):
			cycle(d.options,value,book.options[value])
			return ""
		return "Found a colony first"
	if t.finished():
		return "Start spring first"
	if i>=0:
		return local(t,i,action,value)
	match action:
		"shortcut": cycle(d,"shortcut",["C","B","I"])
		"accessibility": d.accessibility = not d.accessibility
		"guild":
			if d.reputation<=d.guilds.size() or value in d.guilds or value not in book.recipes:
				return "Each completed request earns one new workshop privilege"
			d.guilds.append(value)
		"snap": d.snap = not d.snap
		"edict":
			if d.rank<2 or d.reputation<1 or d.edict!="None":
				return "Requires rank II and one reputation. Choose only once."
			d.edict = value
		"patron":
			if not staffed(t,"temple") or (d.relics<=0 and d.patron=="None"):
				return "Recover a relic and staff a temple"
			if d.patron=="None":
				d.relics -= 1
			d.patron = value
		"ruins":
			if d.crisis<=0 or t.free_workers()<1 or not take(t,"tools",1):
				return "Release a family and supply one tool"
			d.crisis = 0
			d.danger = maxi(0,d.danger-6)
			d.knowledge += 3
		"policy":
			var rules := {"standard":["Red","Blue","Gold"], "schooling":["Study","Apprentice"],
				"restriction":["None","dairy","fish","meat","fruit","garden"],"priority":["Food","Water","Security","Health"],"draft":["Haul","Saw","Plow"],
				"seed":["Autumn","Spring"],"wages":["Roman","High"],"tax":[0,1,2,3],"rations":["Normal","Soup"],
				"heat":["Normal","Boost"],"treatment":["Rest","Crowded"],"trophy":["Civic","Military","Commerce"],
				"stance":["Brace","Press"],"line":["Deep","Loose"],"fire":["Safe","Volley"],
				"facing":["East","West"],"march":["Walk","Run"]}
			if value=="tax" and not t.owns("curia"):
				return "Build a curia to levy tax"
			cycle(d,value,rules[value])
		"oats": d.eat_oats = not d.eat_oats
		"tithe":
			if not t.owns("curia") or not take(t,"bread",6):
				return "A curia and six bread are required"
			d.influence += 3
		"festival":
			if not staffed(t,"temple") or d.wealth<6:
				return "Staff a temple and save 6 wealth"
			d.wealth -= 6
			d.festival = 6
			d.favor = mini(100,d.favor+4)
			d.blessing = value
		"petition":
			if not d.petition:
				return "No petition yet"
			if value=="Accept":
				t.rules.households += 2
			d.petition = false
		"promise":
			if d.promised:
				return "A promise is pending"
			d.promised = date(t)+5
		"research":
			if value in d.research or d.knowledge<8 or d.prosperity<8:
				return "Need eight knowledge and eight occupied beds"
			d.knowledge -= 8
			d.research.append(value)
		"request": return dispatch(t)
		"expedition":
			if d.expedition or t.free_workers()<1 or not take(t,"bread",4):
				return "Needs one free family, four bread and no active expedition"
			d.voyage = d.fleet>int(d.escort)
			d.expedition = date(t)+(3 if d.voyage else 6)
		"cache":
			if d.cache<=0:
				return "Survey ruins or send scouts first"
			if value=="Rome":
				if not take(t,"tools",1):
					return "Need a tool to seal the cache"
				d.reputation += 1
				d.favor = mini(100,d.favor+6)
			else:
				t.sites[t.index_of("yard")].iron += 3
				d.relics += 1
			d.cache -= 1
		"route":
			var fee := mini(20,5+2*d.routes.size())
			if value in d.routes or d.wealth<fee or not t.owns("exchange"):
				return "Build an emporium and fund a new route"
			d.wealth -= fee
			d.routes.append(value)
		"trade","target":
			if not d.trade.has(value):
				d.trade[value] = {"mode":"Off","target":6}
			if action=="target":
				cycle(d.trade[value],"target",[0,3,6,12,24,48,96])
			else:
				cycle(d.trade[value],"mode",["Off","Import"] if value in book.raw else ["Off","Import","Export","Balance"])
		"ally","claim","settle","demesne","shipping","improve":
			return district_action(t,int(value),"route" if action=="shipping" else action)
		"muster": return muster(t,value)
		"enlist": return muster(t,"Spears",value)
		"release": release(t)
		"guard":
			if not t.owns("curia") or d.guard>=1+2*ids("tower").size()+staffed(t,"legion") or d.purse<6:
				return "Need a curia, guard space and 6 treasury"
			d.purse -= 6
			d.guard += 1
		"mercs":
			if not d.mercs and d.purse<4:
				return "Need 4 treasury"
			if not d.mercs:
				d.purse -= 4
			d.mercs = not d.mercs
		"shelter":
			if not d.shelter and (not t.owns("tower") or t.free_workers()<2):
				return "Build a tower and release two workers"
			d.shelter = not d.shelter
		"clear":
			if not d.camps or strength(t,true)<(4 if d.march=="Run" else 6):
				return "Need a bandit camp and 6 attack, or 4 running"
			d.camps -= 1
			d.influence += 3
			d[value] += 6
			d.fatigue += 3
		"recruit":
			if not d.captives or t.housing()<=t.rules.households or not take(t,"bread",3):
				return "Need one captive, a vacancy and three bread"
			d.captives -= 1
			t.rules.households += 1
		"fleet":
			if not t.owns("port") or not take(t,"planks",4):
				return "Build a harbor and supply four planks"
			d.fleet += 1
		"escort":
			if d.fleet<=int(d.expedition>0 and d.get("voyage",false)):
				return "Build a free ship"
			d.escort = not d.escort
		_: return "Unknown council action"
	census(t)
	return ""
