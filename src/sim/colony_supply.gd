extends RefCounted
## Local stocks, daily hand porters and production orders. Cart freight remains
## on Colony's tick clock. Every withdrawal excludes loads promised to wagons.
const Logistics := preload("res://src/sim/logistics.gd")
const Levy := preload("res://src/sim/levy.gd")
const Content := preload("res://src/sim/content.gd")
const Roads := preload("res://src/sim/roads.gd")
var book: Dictionary = Content.load_json("res://data/civitas.json")
var d := {
	"options":{}, "wealth":42, "purse":16, "influence":4, "knowledge":0,
	"approval":65, "hope":60, "favor":50, "peace":70, "culture":0, "prosperity":0,
	"refuse":0, "sick":0, "restriction":"None", "schooling":"Study", "crisis":0, "wounds":0, "dead":0, "growth":0,
	"educated":1, "families":[], "serial":0, "children":[], "promised":0,
	"water":0, "taint":0, "weather":"Fair", "stress":0, "danger":0,
	"research":[], "blessing":"None", "festival":0, "relics":0, "cache":0,
	"ox":2, "horses":0, "mules":0, "orders":[], "machinery":0, "post":-1,
	"rally":-1, "arrive":0, "standard":"Red", "patron":"None", "rank":1, "edict":"None",
	"accessibility":false, "shortcut":"C", "honors":[], "guilds":[], "snap":true, "channels":[], "map_seed":0,
	"tax":0, "wages":"Roman", "rations":"Normal", "treatment":"Rest", "heat":"Normal",
	"priority":"Food", "draft":"Haul", "seed":"Autumn", "eat_oats":false,
	"ledger":{}, "last":{}, "prices":{}, "trade":{}, "routes":[], "districts":[],
	"patience":0, "reputation":0, "order":0, "fulfilled":false, "petition":false,
	"camps":1, "raid":25, "enemy":"Horse", "stance":"Brace", "line":"Deep",
	"facing":"East", "fire":"Safe", "march":"Walk", "fatigue":0, "morale":70,
	"militia":[], "guard":0, "mercs":false, "expedition":0, "captives":0,
	"fleet":0, "escort":false, "shelter":false, "trophy":"Civic", "held":0,
	"victory":"", "score":0, "bees":false,"voyage":false, "campaign":0, "title":"Portus Aureus"
}
var by_kind := {}
var distances := {}
var ready := []
var ox_left := 0
var appeal_cache := {}
var roster_key := -1
var store_routes := {}


func _init() -> void:
	for key in book.options:
		if key in ["camps","grace"]:
			book.options[key] = book.options[key].map(func(n):return int(n))
		d.options[key] = book.options[key][0]


func init_lot(lot: Dictionary) -> void:
	for key in book.prices:
		if not lot.has(key):
			lot[key] = 0
	lot.merge({"labor":0,"door":[],"tier":1, "extra":false, "yard_type":"Courtyard", "since":0,
		"specialty":"", "rotation":["Wheat","Wheat","Wheat"], "soil":100, "sand":50,
		"weeds":0, "sown":true, "fertilized":0, "blight":0, "sheaves":0, "strain":0,
		"mode":0, "limit":0, "reserve":0, "batch":-1, "radius":200, "destination":"Local",
		"shift":"Normal", "schedule":[-1,-1,-1,-1], "filter":"All", "exclude":"None", "link":-1,
		"buffer":0, "damage":0, "stock":96, "floor":12, "herd":0, "young":0,
		"closed":false, "automatic":false, "powered":false, "machine":false, "busy":0,
		"occupants":0, "reach":[], "groups":[], "missing":[], "reason":"", "appeal":0,
		"output_today":0, "visits":0, "queue":0, "dispatch_day":0, "patrol":-1, "deep":false, "use":0,
		"offline":0, "beds":2, "workforce":0, "trace":"", "paid":false,"vendor":-1,"ox":false})
	if lot.kind == "hostel":
		lot.beds = 4


func index(t) -> void:
	by_kind.clear()
	distances.clear()
	appeal_cache.clear()
	store_routes.clear()
	roster_key = -1
	ready.clear()
	for i in t.sites.size():
		var lot: Dictionary = t.sites[i]
		if lot.built and lot.kind != "ruin":
			ready.append(i)
			if not by_kind.has(lot.kind):
				by_kind[lot.kind] = []
			by_kind[lot.kind].append(i)


func ids(kind: String) -> Array:
	return by_kind.get(kind,[])


func distance(t, a: int, b: int) -> float:
	var key := Vector2i(a,b)
	if not distances.has(key):
		distances[key] = t.network.distance(a,b)
	return distances[key]


func near(t, origin: int, choices: Array, radius := 10000) -> Array:
	var result := []
	for i in choices:
		if distance(t,origin,i) <= radius:
			result.append(i)
	result.sort_custom(func(a,b): return distance(t,origin,a) < distance(t,origin,b))
	return result


func date(t) -> int:
	return int(t.year-1)*48+t.day()


func record(key: String, n := 1) -> void:
	d.ledger[key] = int(d.ledger.get(key,0))+n


func grant(site: Dictionary, good: String, n: int) -> void:
	site[good] += n
	site.output_today += n
	record(good,n)


func supply(t, i: int, key: String) -> int:
	var site: Dictionary = t.sites[i]
	if not site.built or site.kind in ["exit","ruin"]:
		return 0
	var free: int = t.at_site(i,key)
	if key == "grain" and site.kind == "granary":
		free = mini(free, t.total(key,"granary")-int(t.rules.seed)-grain_promised(t))
	if key == "wood":
		if site.kind != "yard":
			return 0
		free = mini(free,t.timber_left())
	return maxi(0,free)


func grain_promised(t) -> int:
	var amount := 0
	for j in ids("granary"):
		amount += t.reserved(j,"grain",false)
	return amount


func available(t, key: String, origin := -1, radius := 10000) -> int:
	var count := 0
	for i in ready:
		if t.sites[i].get(key,0) > 0 and (origin < 0 or distance(t,origin,i) <= radius):
			count += supply(t,i,key)
	if key == "grain":
		count = mini(count,maxi(0,t.total(key,"granary")-int(t.rules.seed)-grain_promised(t)))
	return count


func take(t, key: String, n: int, origin := -1, radius := 10000) -> bool:
	if origin < 0:
		origin = t.index_of("yard")
	if available(t,key,origin,radius) < n:
		return false
	for i in near(t,origin,ready,radius):
		var amount := mini(n,supply(t,i,key))
		if amount:
			t.sites[i][key] -= amount
			if key == "wood":
				t.earned_timber -= amount
			n -= amount
			if n == 0:
				break
	return n == 0


func spend(t, bill: Dictionary, origin := -1, radius := 10000, reserve := 0) -> String:
	if origin == -1:
		origin = t.index_of("yard")
	for good in bill:
		if available(t,good,origin,radius) < int(bill[good])+reserve:
			return "Need %d %s within reach" % [int(bill[good])+reserve,good]
	for good in bill:
		take(t,good,int(bill[good]),origin,radius)
	return ""


func terrain(p: Vector2) -> Dictionary:
	var hills := int(d.options.terrain == "Highlands")
	var value := int(absf(sin(p.x*0.027+p.y*0.008))*40)
	return {"sand":clampi(20+value+int(p.y<30)*25+10*hills,10,90),
		"wood":clampi(value+int(p.x<0)*35+10*hills,10,90),
		"wet":p.y < 95 or value < 20 or d.options.terrain == "Valley"}


func crop(t, lot: Dictionary) -> String:
	return lot.rotation[(t.year-1)%3]


func fertility(t, lot: Dictionary) -> int:
	var optimal: int = [40,75,55,55,30,30,50,50][book.crops.find(crop(t,lot))]
	var grade := int(lot.soil)-int(lot.weeds)-absi(int(lot.sand)-optimal)/2.0
	grade += 10*int(lot.fertilized>0) + 10*int("Tillage" in d.research)
	grade += 8*int(d.patron=="Ceres")+5*int(d.options.origin == "Sabines") + 5*int(d.get("bees",false))
	if d.weather == "Drought" and not lot.powered and "Tillage" not in d.research:
		grade -= 25
	return clampi(int(grade)-int(lot.blight)*10,25,115)


func harvest_limit(t, lot: Dictionary) -> int:
	var kind := crop(t,lot)
	if kind in ["Fallow","Clover"]:
		return 0
	var potential := 144 if t.planted else 72
	if lot.has("parcel"):
		potential = roundi(potential*t.Vicus.area(lot.parcel)/400.0)
	if t.year == 1 and kind == "Wheat" and d.options.weather != "Severe":
		return potential
	return roundi(potential*fertility(t,lot)*0.01*(1.0 if lot.sown else 0.75))


func reap(t, site: Dictionary, hands: int) -> void:
	var day: int = t.day()
	if day < 13 or day > 27:
		return
	var kind := crop(t,site)
	var cap := harvest_limit(t,site)
	var salvage := day > 18
	if salvage:
		if site.mode == 0:
			return
		cap = maxi(0,cap-12*(day-18))
	if site.harvest >= cap:
		return
	site.work += hands + int(d.draft == "Plow" and site.get("ox",false))
	if site.work >= (32 if salvage else 16):
		site.work -= 32 if salvage else 16
		site.harvest += 1
		if kind in ["Wheat","Rye"]:
			site.sheaves += 1
		else:
			grant(site,kind.to_lower(),1)


func finish_fields(t) -> void:
	for i in ids("farm"):
		var field: Dictionary = t.sites[i]
		if field.sheaves > 0 and field.workforce > 0:
			var threshed := mini(field.sheaves,8*field.workforce)
			field.sheaves -= threshed
			grant(field,"grain",threshed)
		if t.day() == 20 and crop(t,field) in ["Fallow","Clover"] and field.workforce:
			if take(t,"compost",1,i):
				field.fertilized = 3
				field.soil = 110
		if t.day() == 28:
			field.sown = d.seed == "Autumn" and field.workforce > 0 and field.mode == 0
		if t.day() != 48:
			continue
		var rests := crop(t,field) in ["Fallow","Clover"]
		field.soil = clampi(field.soil+(35 if rests else -12),40,110)
		field.weeds = 0 if rests else mini(24,field.weeds+4)
		field.blight = mini(3,field.blight+1) if not rests and crop(t,field) == field.rotation[t.year%3] else 0
		field.fertilized = maxi(0,field.fertilized-1)


func recipes(site: Dictionary) -> Array:
	return book.recipes.get(site.specialty if site.kind == "house" else site.kind,[])


func run_shop(t, i: int, hands: int) -> void:
	var lot: Dictionary = t.sites[i]
	var order: Dictionary = recipes(lot)[lot.mode]
	lot.reason = ""
	if lot.batch == 0:
		lot.reason = "Order paused"
		return
	var work := hands + int(lot.powered) + int(lot.shift == "Extended")
	if lot.kind in d.guilds:
		work += 1
	if d.options.origin == "Etruscans" and lot.kind in ["forge","joiner"]:
		work += 1
	if d.edict=="Crafts" and t.owns("guild"):
		work += 1
	if lot.shift == "Maintain" and hands>0 and take(t,"tools",1,i):
		work += 2
		lot.strain = 0
	if lot.machine and lot.powered and take(t,"charcoal",1,i):
		work += 1
	elif hands == 0:
		lot.reason = "Needs a crew or powered gears"
		return
	var dest := i
	if lot.destination != "Local" and order.good not in Levy.FREIGHT:
		var choices := near(t,i,ids(lot.destination),lot.radius)
		choices = choices.filter(func(n): return t.sites[n].filter in ["All",order.good])
		if choices.is_empty():
			lot.reason = "No accepting store in range"
			return
		dest = choices.front()
	for j in work:
		if lot.limit and t.total(order.good) >= lot.limit:
			lot.reason = "Target reached"
			break
		if dest==i and lot[order.good]+order.count>24*lot.tier:
			lot.reason = "Output full. Assign a store or arrange pickup."
			break
		if order.inputs.has("logs") and ox_left == 0:
			lot.reason = "Ox committed elsewhere"
			break
		for key in order.inputs:
			if t.at_site(i,key)<order.inputs[key]:
				lot.reason = "Waiting for %s at the door" % key
				return
		for key in order.inputs:
			lot[key] -= int(order.inputs[key])
		if order.inputs.has("logs"):
			ox_left -= 1
		grant(lot,order.good,int(order.count))
		if dest!=i:
			Logistics.send(t,i,dest,order.good,int(order.count),"Finished goods")
		if lot.batch > 0:
			lot.batch -= 1
			if lot.batch == 0:
				break
		lot.strain += 1 if lot.shift == "Extended" else 0
	if lot.strain >= 8:
		lot.damage = 1
		lot.strain = 0
		d.wounds += 1
		t._note("An overworked crew suffered an injury. Repair the shop.")


func livestock(t, i: int) -> void:
	var pen: Dictionary = t.sites[i]
	if pen.herd+pen.young <= 0:
		pen.reason = "Order animals in Council"
		return
	var day: int = t.day()
	var sheep: bool = pen.mode == 1
	if day == 1:
		if pen.young:
			t.version += 1
		pen.herd += pen.young
		pen.young = 0
	if day == (14 if sheep else 7) and pen.herd >= 2:
		pen.young = maxi(0,mini(2,4*pen.tier-pen.herd))
		t.version += 1
	if day >= 37 and day%3 == 1 and not take(t,"feed",ceili((pen.herd+pen.young)*0.5),i):
		slaughter(pen,false)
		t.version += 1
		t._note("Winter feed ran out. A pasture animal died.")
	if pen.herd < 1:
		return
	var bonus := int("Husbandry" in d.research)-int(d.options.origin == "Etruscans")
	if sheep and day == 17:
		grant(pen,"wool",pen.herd*3+bonus)
	if not sheep and day < 37 and day%2 == 0:
		grant(pen,"milk",maxi(1,pen.herd+bonus))
	if day%3 == 0:
		grant(pen,"dung",pen.herd)


func slaughter(site: Dictionary, keep := true) -> void:
	var young: bool = site.young > 0
	if young:
		site.young -= 1
	elif site.herd:
		site.herd -= 1
	else:
		return
	if keep:
		grant(site,"meat",3 if young else 8)
		grant(site,"hides",1 if young else 2)


func wild(t, i: int, hands: int) -> void:
	var lot: Dictionary = t.sites[i]
	var p := Roads.point(lot.pos)
	var woods := int(terrain(p).wood)-near(t,i,ready,36).size()*2
	if t.day()%4 == 1 and woods>0:
		lot.stock = mini(96,lot.stock+4+int("Forestry" in d.research)*2)
	match lot.mode:
		0:
			if t.day() < 37 and lot.stock > 2:
				grant(lot,"mushrooms" if t.day()>24 else "berries",hands+int(woods>25))
				if t.day()%3 == 1:
					grant(lot,"herbs",1)
				lot.stock -= 2
		1:
			if lot.stock >= lot.floor+4:
				lot.stock -= 4
				grant(lot,"meat",2*hands)
				grant(lot,"pelts",1)
		2:
			for j in near(t,i,ids("forester"),lot.radius):
				t.sites[j].stock = mini(150,t.sites[j].stock+hands*5)
			lot.stock = mini(96,lot.stock+2*hands)
			d.danger = maxi(0,d.danger-2)


func tend(t, i: int) -> void:
	var lot: Dictionary = t.sites[i]
	var n := int(lot.occupants)
	if lot.specialty=="":
		n -= t.frontier.away(t,i)
	var day: int = t.day()
	if n <= 0 or lot.tier == 4:
		return
	if lot.specialty != "" and lot.specialty != "estate":
		run_shop(t,i,mini(n,int(lot.workforce)))
		return
	var amount := (2 if lot.extra else 1)*(2 if lot.specialty == "estate" else 1)
	if lot.has("parcel") and t.Vicus.area(lot.parcel)>=345:
		amount += 1
	var age := date(t)-int(lot.since)
	match lot.yard_type:
		"Carrots","Cabbage","Beets":
			var period: int = {"Carrots":3,"Cabbage":4,"Beets":5}[lot.yard_type]
			if day <= 36 and age > 0 and age%period == 0:
				grant(lot,"vegetables",(period-1)*amount)
				lot.busy = 1
		"Apples","Pears","Quince","Vines":
			var maturity: int = {"Apples":36,"Pears":48,"Quince":60,"Vines":20}[lot.yard_type]
			if day in [25,30,35]:
				grant(lot,"grapes" if lot.yard_type == "Vines" else "apples",amount*((5 if age>=maturity else 1)+int(d.bees)))
		"Hens":
			if day%2 == 0:
				grant(lot,"eggs",amount)
			if day%12 == 0:
				grant(lot,"meat",1)
		"Goats","Pigs":
			if day%3 == 0:
				var bonus := int(lot.yard_type == "Pigs" and terrain(Roads.point(lot.pos)).wood >= 35)
				grant(lot,"milk" if lot.yard_type == "Goats" else "pork",amount+bonus)
			if day%8 == 0:
				grant(lot,"hides",1)
		"Apiary":
			if day <= 24 and day%3 == 0:
				grant(lot,"honey",amount+int(near(t,i,ready,30).size() < 6))
				grant(lot,"wax",1)


func produce(t) -> void:
	for i in ready:
		var lot: Dictionary = t.sites[i]
		if lot.damage or distance(t,i,t.index_of("yard")) == INF:
			continue
		var hands := int(lot.labor/t.TICKS)
		lot.labor = int(lot.labor)%t.TICKS
		if lot.kind == "house":
			tend(t,i)
		elif book.recipes.has(lot.kind):
			run_shop(t,i,hands)
		elif hands > 0:
			match lot.kind:
				"grove": wild(t,i,hands)
				"pasture": livestock(t,i)
				"salina": grant(lot,"salt",hands*(1 if d.weather == "Rain" else 3))
				"pit":
					if lot.stock > 0:
						var cut := mini(lot.stock,hands*2)
						lot.stock -= cut
						grant(lot,"clay",cut)
				"compost":
					if take(t,"dung",1,i):
						grant(lot,"compost",2)
					elif d.refuse > 1:
						d.refuse -= 2
						grant(lot,"compost",1)


func collect(t, i: int, food: bool) -> void:
	var lot: Dictionary = t.sites[i]
	var slots := int(lot.tier*lot.workforce)-int(lot.visits)
	lot.queue = 0
	if slots <= 0:
		return
	# Pick up backyard produce before freight already served by cart.
	var suppliers := near(t,i,ready,lot.radius)
	suppliers.sort_custom(func(a,b):return t.sites[a].kind=="house" and t.sites[b].kind!="house")
	for j in suppliers:
		var source: Dictionary = t.sites[j]
		if source.kind in ["yard","forum","granary","store","exchange","market","tavern","port"]:
			continue
		var room := 4*int(lot.tier)
		var picked := false
		for key in book.prices:
			if not source[key] or key in Levy.FREIGHT or lot.filter not in ["All",key] or book.food.has(key) != food:
				continue
			var amount := mini(room,supply(t,j,key))
			if amount == 0:
				continue
			if slots <= 0:
				lot.queue += 1
				continue
			if recipes(source) and recipes(source)[source.mode].inputs.has(key):
				continue
			Logistics.send(t,j,i,key,amount,"Storage")
			room -= amount
			picked = true
		if picked:
			slots -= 1
			lot.visits += 1


func decay(t) -> void:
	if d.options.spoilage == "Off":
		return
	for i in ready:
		var site: Dictionary = t.sites[i]
		var covered: bool = site.kind in ["granary","store","yard","forum"]
		if covered and site.casks > 0 and t.day()%12 == 0:
			site.casks -= 1
		for key in book.life:
			if not site[key]:
				continue
			var life := int(book.life[key])*(2 if covered else 1)*(2 if site.casks else 1)
			if d.options.spoilage == "Rapid" or d.weather == "Rain" and not covered:
				life = maxi(1,life/2)
			if date(t)%life == 0:
				var n := ceili(supply(t,i,key)*0.2)
				site[key] -= n
				record("spoilage",n)
