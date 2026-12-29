extends "res://src/sim/colony_supply.gd"
## Households live at an address. A seller has a finite stall, a particular
## supplier and a walking route. Direct meals do not count as stall coverage.
const SERVICES := {"well":70,"fountain":100,"temple":100,"school":90,"clinic":75,
	"baths":70,"theatre":100,"watch":90,"curia":125,"tavern":90,"market":100}
const NAMES := ["Aelia","Flavia","Vibia","Sergia","Livia","Claudia","Atilia","Cornelia","Tullia","Junia","Valeria","Aurelia"]
const SKILLS := ["Farmer","Mason","Sailor","Healer","Weaver","Smith"]
const FAVORITES := ["grain","garden","fish","forage","fruit","meat"]
const STOCK := ["tunics","cloaks","shoes","firewood"]
const DRINKS := ["ale","cider","mead","wine"]


# Each family contributes one main shift. The second adult chooses home
# production or field help. Apprentices can help after their education.
func members(n: int) -> Array:
	var people := [{"role":"Worker","age":19+n%28,"duty":"Reserve"},
		{"role":"Partner","age":20+(n+3)%24,"duty":"Home"}]
	if n%3==0:
		people.append({"role":"Apprentice","age":10+n%6,"duty":"Study"})
	return people


func duties(t) -> void:
	for f in d.families:
		var main: Dictionary = f.members[0]
		main.duty = "Levy" if f.job==Levy.SERVICE else ("Reserve" if f.job<0 else t.definitions[t.sites[f.job].kind].name)
		if f.id in t.frontier.convoy():
			main.duty = "Driver" if f.id==t.frontier.convoy()[0] else "Quay"
		if f.members.size()>2:
			f.members[2].duty = "Help" if d.schooling=="Apprentice" and f.members[2].age>=12 else "Study"


func locked(t) -> int:
	var count: int = d.militia.size()+int(d.expedition>0)+int(d.shelter)*2
	for lot in t.sites:
		if lot.kind == "house" and (lot.specialty != "" or lot.tier == 4):
			count += int(lot.beds)
	return count


func census(t) -> void:
	# A family assignment stays valid until the roads, jobs, homes or
	# population change. Daily mood and illness do not move the address.
	var key := hash([t.rules.households,d.post,d.militia,t.frontier.convoy()])
	for i in ready:
		var site: Dictionary = t.sites[i]
		key = hash([key,site.staff,site.beds,site.specialty,site.tier])
	if key==roster_key:
		return
	roster_key = key
	while d.families.size() < int(t.rules.households):
		var n := int(d.serial)
		d.families.append({"id":n,"members":members(n),"name":"%s %d" % [NAMES[n%12],1+n/12],"age":19+n%28,
			"skill":SKILLS[n%6], "likes":FAVORITES[n%6], "home":-1, "job":-1, "mood":65})
		d.serial += 1
	var mobilized := {}
	for id in t.frontier.convoy():
		mobilized[id] = true
	for u in d.militia:
		mobilized[u.id] = true
	while d.families.size() > int(t.rules.households):
		# Emigration may only take an available household.
		var leaving := -1
		for k in range(d.families.size()-1,-1,-1):
			var f: Dictionary = d.families[k]
			if not mobilized.has(f.id):
				leaving = k
				if f.job == -1:
					break
		if leaving == -1:
			return
		d.families.remove_at(leaving)
	var homes := ids("house")+ids("hostel")
	for i in homes:
		t.sites[i].occupants = 0
	var waiting := []
	# Preserve occupied addresses on road edits, call-ups and deaths.
	for f in d.families:
		f.job = Levy.SERVICE if mobilized.has(f.id) else -1
		if f.home in homes and t.sites[f.home].occupants < t.sites[f.home].beds:
			t.sites[f.home].occupants += 1
		else:
			f.home = -1
			waiting.append(f)
	for i in homes:
		var lot: Dictionary = t.sites[i]
		for f in waiting:
			if lot.occupants >= lot.beds:
				break
			if f.home >= 0 or f.job==Levy.SERVICE and (lot.tier==4 or lot.specialty!=""):
				continue
			f.home = i
			lot.occupants += 1
	for f in d.families:
		if f.home>=0 and f.job==-1:
			var home: Dictionary = t.sites[f.home]
			if home.tier==4 or home.specialty!="":
				f.job = f.home
	var jobs := ready.duplicate()
	if d.post in jobs:
		jobs.erase(d.post)
		jobs.push_front(d.post)
	for i in jobs:
		var site: Dictionary = t.sites[i]
		for j in int(site.staff):
			var best := INF
			var chosen := -1
			for k in d.families.size():
				var f: Dictionary = d.families[k]
				if f.job != -1:
					continue
				var score := 5000.0 if f.home == -1 else minf(distance(t,i,f.home),5000)
				if {"farm":"Farmer","forge":"Smith","fishery":"Sailor","loom":"Weaver","clinic":"Healer","quarry":"Mason"}.get(site.kind,"") == f.skill:
					score -= 100
				if score < best:
					best = score
					chosen = k
			if chosen >= 0:
				d.families[chosen].job = i

	duties(t)
	t.frontier.recount(t)


func roster(t) -> void:
	var season := floori((t.day()-1)/12.0)
	if t.day()%12 == 1:
		for opening in [false,true]:
			for i in ready:
				var lot: Dictionary = t.sites[i]
				var goal := int(lot.schedule[season])
				if goal >= 0 and (goal>lot.staff) == opening:
					t.assign(i,mini(t.free_workers(),goal-int(lot.staff)))
	census(t)
	duties(t)
	var absences := int(d.sick+d.wounds)
	for i in ready:
		var lot: Dictionary = t.sites[i]
		lot.offline = 0
		lot.workforce = 0
		lot.output_today = 0
		lot.reason = ""
		lot.visits = 0
		lot.powered = false
		lot.patrol = -1
		lot.use = 0
		lot.reach = []
		lot.groups = []
		lot.missing = []
	var priority: Array = {"Food":["farm","oven","mill","fishery","market"],"Water":["well","fountain","reservoir"],
		"Security":["watch","tower","legion"],"Health":["baths","clinic","school"]}[d.priority]
	for critical in [false,true]:
		for f in d.families:
			if f.job < 0:
				continue
			var lot: Dictionary = t.sites[f.job]
			if (lot.kind in priority) != critical:
				continue
			var busy: bool = f.home >= 0 and t.sites[f.home].busy > 0
			if busy:
				t.sites[f.home].busy -= 1
			if lot.damage or lot.kind != "yard" and (t.frontier.data.wounded.any(func(w):return w.name==f.name) or busy or absences>0 or distance(t,t.index_of("yard"),f.job) == INF):
				lot.offline += 1
				if absences > 0:
					absences -= 1
				continue
			lot.workforce += 1
			if f.members.size()>2 and f.members[2].duty=="Help" and lot.kind in ["school","loom","joiner"]:
				lot.workforce += 1
			if lot.kind == "clinic" and f.skill == "Healer":
				lot.workforce += 1


func staffed(t, kind: String) -> int:
	var count := 0
	for i in ids(kind):
		count += int(t.sites[i].workforce)
	return count


func waterworks(t) -> void:
	var day: int = t.day()
	var harsh: bool = d.options.weather == "Severe"
	d.weather = "Fair"
	if d.options.weather != "Mild":
		if day in [8,9,27,28] or harsh and day%6 == 0:
			d.weather = "Rain"
		if day >= (12 if harsh else 19) and day <= (26 if harsh else 22):
			d.weather = "Drought"
		if day > 36:
			d.weather = "Frost"
	if d.weather == "Rain" and d.danger >= 8 and ids("reservoir"):
		d.taint += 2
	elif d.weather=="Fair" and day%4==0:
		d.taint = maxi(0,d.taint-1)
	var flow: bool = d.weather != "Drought"
	var linked := []
	var running := false
	var capacity := 0
	for i in ids("reservoir"):
		var lot: Dictionary = t.sites[i]
		if not lot.workforce:
			continue
		capacity += 30*int(lot.tier)
		if lot.automatic:
			lot.mode = 2 if d.taint else (1 if flow and d.water < 18 else 0)
		if lot.mode == 2:
			d.water = maxi(0,d.water-3)
			d.taint = maxi(0,d.taint-2)
			lot.reason = "Flushing the channel"
			continue
		if flow:
			d.water += 10 if d.weather == "Rain" else 5
		if lot.mode == 1:
			lot.reason = "Sluice closed"
			continue
		if d.water > 0 and d.taint < 3:
			linked.append(i)
			running = true
			d.water -= 1
	d.water = mini(d.water,capacity)
	var j := 0
	while j < linked.size():
		for a in near(t,linked[j],ids("aqueduct"),80):
			if a not in linked:
				linked.append(a)
		j += 1
	for i in ready:
		var lot: Dictionary = t.sites[i]
		if lot.kind in ["fountain","well","millrace","farm"]:
			var on_channel := false
			for canal in d.channels:
				var start := Roads.point(canal[0])
				var point := Roads.point(lot.pos)
				if point.distance_to(Roads.projection(point,canal))<=35 and linked.any(func(a):return Roads.point(t.sites[a].pos).distance_to(start)<30):
					on_channel = true
			lot.powered = (on_channel or not near(t,i,linked,80).is_empty()) and (flow or d.water > 0)
			if lot.powered and not flow:
				d.water -= 1
	for i in ids("millrace"):
		var wheel: Dictionary = t.sites[i]
		if not wheel.workforce or not wheel.powered or not running:
			wheel.reason = "Needs a working channel"
			continue
		for a in near(t,i,ready,100 if "Engineering" in d.research else 60):
			if book.recipes.has(t.sites[a].kind):
				t.sites[a].powered = true
				d.taint += int(day%8 == 0)
	if d.heat == "Boost":
		d.stress += int(staffed(t,"baths") > 0)
	elif d.stress > 0:
		d.stress -= 1
	if d.stress >= 5:
		for i in ids("baths"):
			t.sites[i].damage = 1
			t.sites[i].workforce = 0
		d.heat = "Normal"
		d.stress = 0
		t._note("The hypocaust cracked. Repair the baths.")


func stock_market(t, i: int) -> void:
	var market: Dictionary = t.sites[i]
	var options := near(t,i,ids("granary")+ids(t.pantry()),market.radius)
	if market.link != -1:
		options = [market.link] if market.link in options else []
	if options.is_empty():
		market.reason = "No linked store within reach"
		return
	var owner: int = options.front()
	var source: Dictionary = t.sites[owner]
	market.trace = "%s #%d" % [t.definitions[source.kind].name,owner+1]
	if source.kind in ["granary","store"] and source.workforce == 0:
		market.reason = "Supplier needs staff"
		return
	var slots := int(market.workforce*market.tier*6)
	market.vendor = owner
	var hauling := slots*2+int(market.buffer)
	for pass_number in 2:
		for good in book.food.keys():
			if hauling <= 0 or good == market.exclude or good == "oats" and not d.eat_oats:
				continue
			var target: int = 2 if pass_number == 0 else slots+int(market.buffer)
			var amount := mini(hauling,mini(supply(t,owner,good),target-int(market[good])-Logistics.inbound(t,i,good)))
			if amount > 0:
				hauling -= Logistics.send(t,owner,i,good,amount,"Market")
	# General stalls are supplied independently by warehouse porters.
	for j in near(t,i,ids("store"),market.radius):
		var store: Dictionary = t.sites[j]
		if not store.workforce:
			continue
		var room := int(store.workforce*store.tier*6)
		for good in STOCK:
			var amount := mini(room,mini(supply(t,j,good),slots+market.buffer-market[good]))
			if amount>0:
				room -= Logistics.send(t,j,i,good,amount,"Stall")
		market.trace += " + warehouse #%d" % [j+1]
		break


func capacity(t, i: int) -> int:
	var lot: Dictionary = t.sites[i]
	var amount := 6*int(lot.workforce)*int(lot.tier)
	match lot.kind:
		"well":
			if d.weather == "Drought" and not lot.powered:
				amount = 0
				lot.reason = "Dry well"
		"fountain":
			amount = amount*2 if lot.powered else 0
			if not amount:
				lot.reason = "Needs a flowing aqueduct"
		"baths":
			if not take(t,"firewood",2 if d.heat == "Boost" else 1,i):
				lot.reason = "Needs firewood"
				return 0
			if d.heat == "Boost":
				amount *= 2
		"market":
			if lot.reason!="" or not book.food.keys().any(func(g):return lot[g]>0 and g!=lot.exclude and (g!="oats" or d.eat_oats)):
				if not lot.reason:
					lot.reason = "Waiting for a food delivery"
				return 0
		"tavern":
			var drinks := 0
			for drink in DRINKS:
				drinks += int(lot[drink])
			amount = mini(amount,drinks*3)
			if amount == 0:
				lot.reason = "Needs a drink delivery"
	return amount


func services(t) -> void:
	# Dispatch any spare porter after the backyard harvest, before spoilage.
	for i in ids("granary")+ids("store"):
		collect(t,i,t.sites[i].kind=="granary")
	for kind in SERVICES:
		for i in ids(kind):
			var site: Dictionary = t.sites[i]
			if not site.workforce:
				continue
			var slots := capacity(t,i)
			site.use = slots
			var portions_left := {}
			if kind=="market":
				for key in book.food:
					portions_left[key] = site[key]
			var street := near(t,i,ids("house")+ids("hostel"),SERVICES[kind]+20*(site.tier-1))
			for j in street:
				var house: Dictionary = t.sites[j]
				if slots < house.occupants or not house.occupants or kind in house.reach:
					continue
				# Each patrol traverses one branch at a time. A second officer
				# can cover a different street on the same round.
				if kind in ["watch","curia"] and site.patrol>=0 and site.workforce==1:
					var before := distance(t,i,site.patrol)
					if distance(t,site.patrol,j)+before>distance(t,i,j)+1:
						continue
				if kind == "market":
					for good in book.food:
						if portions_left[good]>0 and good != site.exclude and (good != "oats" or d.eat_oats) and (house.tier>=3 or d.restriction!=book.food[good]):
							if book.food[good] not in house.groups:
								house.groups.append(book.food[good])
								portions_left[good] -= 1
					if house.groups.is_empty():
						continue
					house.vendor = i
				house.reach.append(kind)
				slots -= house.occupants
				site.visits += house.occupants
				site.patrol = j
			if kind == "tavern" and t.day()%3 == 0:
				var portions := ceili(site.visits/3.0)
				for drink in DRINKS:
					var served := mini(portions,site[drink])
					site[drink] -= served
					portions -= served


func requirements(t, i: int, tier: int, consume := false) -> Array:
	var lot: Dictionary = t.sites[i]
	var needs := []
	if not ("well" in lot.reach or "fountain" in lot.reach):
		needs.append("water")
	if "market" not in lot.reach:
		needs.append("market")
	var target: int = tier+int(d.options.expectations == "Strict")
	if lot.groups.size() < target:
		needs.append("%d food groups" % target)
	for kind in ["temple","tavern","school"] if tier >= 3 else []:
		if kind not in lot.reach:
			needs.append(kind)
	if tier == 4:
		for kind in ["baths","theatre","fountain"]:
			if kind not in lot.reach:
				needs.append(kind)
		if lot.appeal < 2:
			needs.append("appeal")
	for item in STOCK:
		var required: int = {"tunics":3,"shoes":3,"cloaks":4,"firewood":2}[item]
		if tier < required or item == "firewood" and ("baths" in lot.reach or t.day()<=36):
			continue
		var period: int = {"tunics":12,"shoes":16,"cloaks":24,"firewood":2}[item]
		var n := int(lot.occupants)
		if available(t,item,i,100) < n:
			needs.append(item)
		elif consume and t.day()%period == 0:
			take(t,item,n,i,100)
	return needs


# A Council forecast uses the same serving order with a temporary tally.
func supper(t, serve := true) -> int:
	var claimed := {}
	var missed := 0
	var perishable: Array = book.food.keys()
	perishable.sort_custom(func(a,b):return book.life.get(a,999)<book.life.get(b,999))
	var first_missed := -1
	var stores := ids(t.pantry())+ids("granary")
	var pantry: int = t.index_of(t.pantry())
	for k in d.families.size():
		var f: Dictionary = d.families[k]
		var home := int(f.home)
		if not store_routes.has(home):
			store_routes[home] = [pantry] if home == -1 else near(t,home,stores,160)
		var choices: Array = store_routes[home].duplicate()
		if home >= 0 and "market" in t.sites[home].reach:
			var vendor: int = t.sites[home].vendor
			if vendor in ids("market") and distance(t,home,vendor)<=SERVICES.market+20*(t.sites[vendor].tier-1):
				choices.push_front(vendor)
		if home>=0 and t.sites[home].kind=="house" and t.sites[home].yard_type!="Courtyard":
			choices.push_front(home)
		var ate: bool = d.rations == "Soup" and (k+t.day())%4 == 0 and k>0 and missed == 0
		# Eat the shortest-lived accessible food first. A loaf keeps when
		# the fruit at the neighboring stall would spoil tonight.
		for key in perishable:
			if ate:
				break
			if d.restriction==book.food[key] and home>=0 and t.sites[home].tier<3:
				continue
			for i in choices:
				var source: Dictionary = t.sites[i]
				if source[key] and key!=source.exclude and (key!="oats" or d.eat_oats) and supply(t,i,key)>claimed.get([i,key],0):
					if serve:
						source[key] -= 1
						record("suppers")
					else:
						claimed[[i,key]] = int(claimed.get([i,key],0))+1
					ate = true
					break
		if not ate:
			if missed==0:
				first_missed = home
			missed += 1
		if not serve:
			continue
		var favorite: bool = home >= 0 and f.likes in t.sites[home].groups
		f.mood = clampi(int(f.mood)+int(ate)+int(favorite)*2-4*int(not ate)-int(home<0),0,100)
	if serve:
		t.frontier.data.missed = missed
		t.frontier.data.first_missed = first_missed
	return missed


func appeal(t, i: int) -> int:
	if not appeal_cache.has(i):
		var score := 0
		for kind in ["garden","temple","theatre","baths","monument","mine","forge","kiln","compost","pit"]:
			for j in ids(kind):
				if distance(t,i,j)<=48:
					score += 1 if kind in ["garden","temple","theatre","baths","monument"] else -1
		appeal_cache[i] = score
	return appeal_cache[i]


func households(t) -> int:
	var missed := supper(t)
	var poor := maxi(0,t.rules.households-t.housing()) if date(t)>12 else 0
	var content := 0
	var rates := 0
	var legacy: bool = t.level == "Legacy"
	d.prosperity = 0
	d.culture = 0
	for i in ids("house"):
		var lot: Dictionary = t.sites[i]
		lot.appeal = appeal(t,i)
		lot.missing = requirements(t,i,lot.tier,true)
		d.culture += lot.reach.size()*lot.occupants
		d.prosperity += lot.tier*lot.occupants
		if lot.missing.is_empty():
			content += lot.occupants
		elif lot.tier > 1:
			poor += lot.occupants
		if "curia" in lot.reach:
			rates += lot.occupants*lot.tier
		if "watch" not in lot.reach and t.day()%12 == 0 and d.refuse >= 12:
			d.wealth = maxi(0,d.wealth-1)
			poor += 1
	var schools := staffed(t,"school")
	if schools:
		d.knowledge += mini(schools,2)+int(d.educated>=3)+int(d.patron=="Minerva")
		if t.day()%6 == 0 and d.schooling=="Study":
			d.educated = mini(d.families.size(),d.educated+schools)
	if t.day()%4 == 0:
		d.wealth += int(content/2)+int(d.culture/20)
		var amount := mini(d.wealth,ceili(rates*d.tax*0.1*(1.0 if d.approval>=40 else 0.5)))
		d.wealth -= amount
		d.purse += amount
		record("taxes",amount)
		if d.wages == "High":
			d.wealth = maxi(0,d.wealth-2)
		if staffed(t,"temple"):
			d.influence += 1
			if d.blessing == "Mercury":
				d.wealth += 2
			if d.patron!="None":
				d.wealth += 1
		d.refuse = maxi(0,d.refuse+ceili(t.rules.households/6.0)-3*staffed(t,"watch"))
	var care := mini(staffed(t,"clinic"),int(d.educated))
	if care and (d.sick or d.wounds):
		if take(t,"herbs",1):
			d.sick = maxi(0,d.sick-care*(2 if d.treatment == "Crowded" else 1))
		if d.wounds and take(t,"splints",1):
			d.wounds -= 1
	if t.day()%5 == 0:
		d.sick = maxi(0,d.sick-1)
		d.wounds = maxi(0,d.wounds-1)
	if t.year > 1 and t.day()%6 == 0 and (poor>3 or d.refuse>15 or d.taint>=3):
		if not d.sick:
			t._note("Disease is spreading. Check refuse, polluted water and housing.")
		d.sick = mini(4,d.sick+2)
	if d.dead and staffed(t,"temple"):
		d.dead -= 1
	var unhappy: int = d.families.filter(func(f):return f.mood<30).size()
	var target: int = 61-unhappy+2*content-3*poor-3*missed-5*d.tax-3*d.sick-4*d.dead
	target += 8*int(d.festival>0)+6*int(d.wages=="High")-7*int(d.rations=="Soup")
	target -= 5*int(d.treatment=="Crowded")+5*int(d.options.expectations=="Strict")
	target -= 2*ready.filter(func(n): return t.sites[n].shift == "Extended").size()
	d.approval = clampi(roundi(d.approval*0.72+target*0.28),0,100)
	d.hope = clampi(d.hope+int(d.approval>60)-2*int(d.approval<30),0,100)
	d.festival = maxi(0,d.festival-1)
	if not d.festival:
		d.blessing = "None"
	if not legacy:
		if t.housing()>d.families.size() and d.approval>=55 and missed == 0:
			d.growth += 2 if d.approval>=75 or date(t)<12 else 1
			if d.growth>=6:
				t.rules.households += 1
				d.growth = 0
				t._note("A family has moved into a vacant house.")
		elif d.approval < 25 and t.day()%6 == 0 and t.rules.households>12 and t.free_workers()>0:
			t.rules.households -= 1
			t._note("A family left the colony.")
	if t.day() == 48:
		for f in d.families:
			f.age += 1
			for person in f.members:
				person.age += 1
			if f.members.size()>2 and f.members[2].age>=18:
				d.educated += 1
				f.members.pop_back()
			if f.age >= 68:
				f.age = 18
				f.members[0].age = 18
				d.dead += 1
				d.educated = maxi(1,d.educated-1)
		if content>=4:
			d.children.append(t.year+3+int(schools>0 and d.schooling=="Study"))
		if d.children and d.children.front()<=t.year and t.housing()>t.rules.households:
			d.children.pop_front()
			t.rules.households += 1
			d.educated += int(schools>0)
	census(t)
	return missed


func hazards(t) -> void:
	if d.weather == "Rain" and (d.danger > 12 and t.day()==28 or d.options.weather == "Severe") and ready.size()>2:
		var target: int = ready[2+date(t)%(ready.size()-2)]
		var protection := near(t,target,ids("watch")+ids("well")+ids("fountain"),65)
		if not protection.any(func(i): return t.sites[i].use>0) and t.sites[target].staff>0:
			t.sites[target].damage = 1
			t._note("Lightning damaged %s. Order repairs in Council." % t.definitions[t.sites[target].kind].name)
	for i in ids("mine"):
		var lot: Dictionary = t.sites[i]
		if lot.workforce and "Engineering" not in d.research and near(t,i,ids("mine"),30).size()>1 and t.day()%12 == 0:
			lot.damage = 1
			d.wounds += 1
			t._note("A crowded mine collapsed.")
