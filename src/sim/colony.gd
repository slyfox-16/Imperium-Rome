extends RefCounted
## The colony clock, households and local inventories. No rendering or frame time.

const Content := preload("res://src/sim/content.gd")
const Logistics := preload("res://src/sim/logistics.gd")
const Frontier := preload("res://src/sim/frontier.gd")
const Vicus := preload("res://src/sim/vicus.gd")
const Levy := preload("res://src/sim/levy.gd")
const Roads := preload("res://src/sim/roads.gd")
const Civitas := preload("res://src/sim/civitas.gd")
var civic := Civitas.new()
const TICKS := 96
const YEAR := 48
const SPEED := 2.5 # meters traveled per tick
const SAVE := "user://civitas.json"
const FRONTIER := "user://frontier.json"
const ORIGINAL_SAVE := "user://colony.json"
const SEASONS := ["Spring", "Summer", "Autumn", "Winter"]

var rules: Dictionary = Content.load_json("res://data/colony.json").duplicate(true)
var definitions: Dictionary = rules.buildings
var network := Roads.new()
var sites: Array = []
var roads: Array = []
var carts: Array = []
# A slot identity, independent of the simulation seed and the colony title.
var settlement := "%d-%d" % [int(Time.get_unix_time_from_system()*1000000),Time.get_ticks_usec()]
var recovered := false
var migrated := false
var veins := {}
var porters := []
var frontier := Frontier.new()
var tick := 0
var hungry := 0
var shortage := 0
var delivered := 0
var send_grain := false
var priority := -1
var logbook: Array = []
var version := 0


const GOODS := ["bread","grain","flour","wood","logs","fish","stone","copper","tin","gold","tools"]
const WORKS := ["port","guild","capitol"]
const SURVEY_RADIUS := 92.0

var level := "Legacy"
var year := 1
var charters := 0
var landed := 0
var surveys: Array = []
var expedition := {}
var planted := true
var earned_timber := 0


func ready_to_found() -> bool:
	return sites.is_empty()


static func camp_error(p: Vector2) -> String:
	if not inside(p,0) or absf(p.x) > 240 or p.y < -20 or p.y > 240:
		return "Move inland and leave space for the supply track."
	return ""


func found(p: Vector2, difficulty: String) -> String:
	p = p.round()
	if not ready_to_found() or not rules.difficulties.has(difficulty):
		return "Select a difficulty before founding."
	if camp_error(p) != "":
		return camp_error(p)
	level = difficulty
	rules.merge(rules.difficulties[level],true)
	rules.sites = [["yard",p.x,p.y],["exit",p.x+10,p.y+46]]
	rules.roads = [[[p.x-52,p.y+10],[p.x+52,p.y+10]],[[p.x+10,p.y-20],[p.x+10,p.y+46]]]
	_register_sites()
	civic.configure(self)
	surveys.append(Roads.pair(p))
	_note("Plan a field, granary, mill and oven. Harvest on days 13–18.")
	return ""


func pantry() -> String:
	return "forum" if level == "Legacy" else "yard"


func provisions() -> int:
	var food := 0
	for i in civic.ids(pantry())+civic.ids("granary")+civic.ids("market"):
		var lot: Dictionary = sites[i]
		if civic.distance(self,index_of("yard"),i)==INF or lot.kind=="market" and not lot.visits:
			continue
		for good in civic.book.food:
			if lot[good] and lot.exclude!=good and (good!="oats" or civic.d.eat_oats):
				food += at_site(i,good)
	return food


func owns(kind: String) -> bool:
	var i := index_of(kind)
	return i >= 0 and sites[i].built


func cart_speed() -> float:
	return SPEED * (4.0/3.0 if owns("guild") else 1.0) * (1.15 if "Caravans" in civic.d.research else 1.0)


func surveyed(p: Vector2) -> bool:
	for center in surveys:
		if p.distance_to(Roads.point(center)) <= SURVEY_RADIUS:
			return true
	return false


func deposit(p: Vector2) -> int:
	for i in rules.deposits.size():
		var rock: Array = rules.deposits[i]
		if p.distance_to(Vector2(rock[1],rock[2])) <= 12.0:
			return i
	return -1


func scout_error(p: Vector2) -> String:
	if not inside(p,0):
		return "Choose dry land."
	if not expedition.is_empty():
		return "Your survey party is still in the field."
	if free_workers() < 1:
		return "Release one household to explore."
	return ""


func explore(p: Vector2) -> String:
	var problem := scout_error(p)
	if problem != "":
		return problem
	var distance := p.distance_to(Roads.point(sites[index_of("yard")].pos))
	expedition = {"target":Roads.pair(p), "left":TICKS+ceili(distance*0.55)}
	_note("Surveyors have left camp.")
	return ""


func _scout() -> void:
	if expedition.is_empty():
		return
	expedition.left -= 1
	if expedition.left > 0:
		return
	var found_ore := PackedStringArray()
	for rock in rules.deposits:
		var p := Vector2(rock[1],rock[2])
		if not surveyed(p) and p.distance_to(Roads.point(expedition.target)) <= SURVEY_RADIUS:
			found_ore.append(rock[0])
	civic.survey(self,Roads.point(expedition.target))
	surveys.append(expedition.target)
	expedition = {}
	_note("Survey found " + ", ".join(found_ore) + "." if not found_ore.is_empty() else "Survey complete. No new veins.")


func next_spring() -> void:
	if not finished() or abandoned():
		return
	var seeds := int(rules.seed)
	planted = total("grain","granary") >= seeds
	for i in sites.size():
		var site: Dictionary = sites[i]
		if site.kind == "farm":
			site.sheaves = 0
			site.harvest = 0
			site.work = 0
		elif site.kind == "exit":
			site.grain = 0
		elif planted and site.kind == "granary":
			var amount := mini(seeds,at_site(i,"grain"))
			seeds -= amount
			site.grain -= amount
	civic.d.last = civic.d.ledger
	civic.d.ledger = {}
	civic.d.weather = "Fair"
	year += 1
	tick = 0
	hungry = 0
	delivered = 0
	send_grain = false
	rules.requisition = mini(64,int(rules.requisition)+4)
	version += 1
	_note("Spring sowing complete. Rome asks for %d sacks." % rules.requisition if planted else "Poor seed. Expect a half harvest this year.")


func project_error(kind: String) -> String:
	if index_of(kind) >= 0:
		return "Already commissioned."
	if charters == 0:
		return "Deliver Rome’s levy to earn a charter."
	if kind == "capitol" and (not owns("port") or not owns("guild")):
		return "Finish the trading harbor and smiths’ guild."
	var store: Dictionary = sites[index_of("yard")]
	for item in definitions[kind].cost:
		var have: int = landed if item == "catch" else store[item]
		if have < definitions[kind].cost[item]:
			return "Requires %d more %s." % [definitions[kind].cost[item]-have,item]
	return ""


func _pay(kind: String, sign_value: int) -> void:
	charters -= sign_value
	var store: Dictionary = sites[index_of("yard")]
	for item in definitions[kind].cost:
		if item != "catch":
			store[item] -= int(definitions[kind].cost[item])*sign_value


func _init(empty := false) -> void:
	rules.households = int(rules.households)
	rules.timber = int(rules.timber)
	definitions.merge(civic.book.buildings)
	definitions.granary.staff = 2
	definitions.ruin = {"name":"Cleared land","wood":0,"radius":0,"description":"Ready for construction."}
	rules.deposits.append_array(civic.book.ores)
	if empty:
		return
	_register_sites()
	civic.configure(self)
	_note("Lay out a granary, mill and oven before the summer harvest.")


func _register_sites() -> void:
	roads = rules.roads.duplicate(true)
	for start in rules.sites:
		var site := _site(start[0], Vector2(start[1], start[2]))
		site.built = true
		match site.kind:
			"forum":
				site.bread = int(rules.provisions)
			"yard":
				site.wood = int(rules.timber)
				if pantry() == "yard":
					site.bread = int(rules.provisions)
				site.staff = 2
			"farm":
				site.staff = 4
		sites.append(site)
	for i in int(definitions.yard.staff):
		carts.append({"at": index_of("yard"), "job": {}})
	_rebuild()


func _site(kind: String, pos: Vector2) -> Dictionary:
	var site := {"kind": kind, "pos": Roads.pair(pos), "staff": 0, "built": false,
		"work": 0, "wood": 0, "grain": 0, "flour": 0, "bread": 0, "harvest": 0,
		"fish":0, "stone":0, "tin":0, "gold":0, "copper":0, "tools":0, "logs":0, "vein":-1}
	civic.init_lot(site)
	var ground := civic.terrain(pos)
	site.sand = ground.sand
	if kind == "forester":
		site.stock = ground.wood*2
	if kind == "pit":
		site.stock = 150-ground.sand
	return site


func index_of(kind: String) -> int:
	for i in sites.size():
		if sites[i].kind == kind:
			return i
	return -1


func _note(message: String) -> void:
	logbook.push_front("Day %d   %s" % [day(), message])
	if logbook.size() > 24:
		logbook.pop_back()


func day() -> int:
	return mini(YEAR, 1 + floori(float(tick) / TICKS))


func season() -> String:
	return SEASONS[floori(float(day() - 1) / 12)]


func abandoned() -> bool:
	var limit := int(rules.get("hunger_limit",0))
	return limit > 0 and shortage >= limit


func finished() -> bool:
	return tick >= YEAR * TICKS or abandoned()


func succeeded() -> bool:
	return finished() and hungry == 0 and housing() >= rules.households \
			and delivered >= rules.requisition and total("grain","granary") >= rules.seed


func free_workers() -> int:
	var free := int(rules.households) - int(not expedition.is_empty()) - civic.locked(self) - frontier.committed()
	for site in sites:
		free -= int(site.staff)
	return free


func housing() -> int:
	var spaces := 0
	for site in sites:
		if site.built and site.kind in ["house","hostel"]:
			spaces += int(site.beds)
	return spaces


func total(item: String, kind := "") -> int:
	var count := 0
	for site in sites:
		if kind.is_empty() or site.kind == kind:
			count += int(site[item])
	return count


func assign(id: int, change: int) -> String:
	var site: Dictionary = sites[id]
	if not site.built or not definitions[site.kind].has("staff"):
		return "This site cannot employ workers."
	if change > free_workers():
		return "Free a household from another workplace first."
	if site.staff + change < 0 or site.staff + change > definitions[site.kind].staff:
		return "Outside the staffing limit."
	if site.kind == "yard" and change < 0:
		for i in range(int(site.staff) + change, int(site.staff)):
			if not carts[i].job.is_empty():
				return "This driver has a delivery. Wait for unloading."
	site.staff += change
	# Released families cannot also complete a full daily shift at dusk.
	site.workforce = maxi(0,int(site.workforce)+change)
	civic.census(self)
	return ""


func toggle_shipping() -> void:
	send_grain = not send_grain


func prioritize(id: int) -> void:
	priority = id if id != priority else -1


func _rebuild() -> void:
	network.rebuild(roads, sites, definitions)
	civic.index(self)
	version += 1


func _reroute() -> void:
	frontier.recount(self)
	# A changed road may move an entrance. Keep progress on unchanged routes
	# and re-dispatch from the last stop only when a route actually changes.
	for cargo in porters:
		var route := network.route(cargo.source,cargo.to)
		if route:
			Roads.redirect(cargo,route)
	for cart in carts:
		if cart.job.is_empty() or blocked(cart):
			continue
		var job: Dictionary = cart.job
		var path := network.route(cart.at, job.to if job.loaded else job.source)
		var same: bool = path.size() == job.path.size()
		if same:
			for i in path.size():
				if not Roads.point(path[i]).is_equal_approx(Roads.point(job.path[i])):
					same = false
					break
		if not same:
			Roads.redirect(job,path)


static func inside(pos: Vector2, margin: float) -> bool:
	return absf(pos.x) + margin <= 300 and pos.y - margin >= -40 and pos.y + margin <= 300


func plan_error(kind: String, pos: Vector2) -> String:
	var spec: Dictionary = definitions[kind]
	if kind in WORKS:
		var problem := project_error(kind)
		if problem != "":
			return problem
	if not inside(pos, spec.radius):
		return "Choose level ground inside the colony."
	if kind=="well" and civic.d.options.wells=="Aquifer" and not civic.terrain(pos).wet:
		return "Dig on wet ground or select a fountain."
	if kind in ["fishery","port","salina"] and pos.y > -25:
		return "Build on the sandy coastal strip, beside a road."
	if kind in ["quarry","mine"]:
		var vein := deposit(pos)
		if vein == -1:
			return "Build within 12 m of a mineral outcrop."
		var rock: Array = rules.deposits[vein]
		if not surveyed(Vector2(rock[1],rock[2])):
			return "Survey this outcrop first."
		if (kind == "quarry") != (rock[0] == "stone"):
			return "Use a quarry for stone and a mine for metal."
		for lot in sites:
			if lot.vein == vein:
				return "This deposit is already worked."
	for site in sites:
		if site.has("parcel") and Vicus.touches(site.parcel,pos,spec.radius):
			return "Inside a surveyed courtyard."
		if not site.has("parcel") and site.kind != "ruin" and pos.distance_to(Roads.point(site.pos)) < spec.radius + definitions[site.kind].radius:
			return "Overlaps an existing plot."
	for canal in civic.d.channels:
		if pos.distance_to(Roads.projection(pos,canal))<spec.radius+1.2:
			return "Keep the water channel clear."
	if Roads.nearest(pos, roads, spec.radius - 0.3).is_finite():
		return "Keep the road clear."
	if not Roads.nearest(pos, roads, spec.radius + 5.5).is_finite():
		return "Move closer to a road."
	if timber_left() < spec.wood:
		return "Insufficient uncommitted timber."
	return ""


func timber_left() -> int:
	var remaining := int(rules.timber) + earned_timber
	for i in range(rules.sites.size(), sites.size()):
		remaining -= int(definitions[sites[i].kind].wood)
	return remaining


func place(kind: String, pos: Vector2) -> String:
	if kind=="ruin" or not definitions.has(kind) or not definitions[kind].has("wood"):
		return "Unknown plan."
	var problem := plan_error(kind, pos)
	if problem != "":
		return problem
	var site := _site(kind,pos)
	if kind in ["quarry","mine"]:
		site.vein = deposit(pos)
		site.stock = int(veins.get(str(site.vein),96))
	if kind in WORKS:
		_pay(kind,1)
	sites.append(site)
	_rebuild()
	return ""


func undo_plan() -> String:
	var id := sites.size()-1
	if id < rules.sites.size() or sites[id].built:
		return "There is no new plan to undo."
	if sites[id].has("survey"):
		var batch: Array = sites[id].survey
		var first := int(batch[0])
		var road := int(batch[1])
		if first+batch[2]!=sites.size() or road+2*batch[2]!=roads.size() or roads.size()-road!=sites[id].survey_lines.size():
			return "This street has changed. Cancel the district before editing roads."
		for r in range(road,roads.size()):
			for end in 2:
				if not Roads.point(roads[r][end]).is_equal_approx(Roads.point(sites[id].survey_lines[r-road][end])):
					return "This street has changed since the survey."
		for n in range(first,sites.size()):
			if sites[n].built or sites[n].wood or reserved(n,"wood",true):
				return "The street already has material or construction."
		sites.resize(first)
		roads.resize(road)
		if priority>=first:
			priority = -1
		_rebuild()
		_reroute()
		return ""
	if sites[id].wood or reserved(id,"wood",true):
		return "Timber is already committed to the last plan."
	if priority == id:
		priority = -1
	if sites[id].kind in WORKS:
		_pay(sites[id].kind,-1)
	sites.pop_back()
	_rebuild()
	return ""


func snap(pos: Vector2) -> Vector2:
	if not civic.d.snap:
		return pos.round()
	var hit := Roads.nearest(pos, roads, 3.5)
	return hit if hit.is_finite() else pos.round()


func road_error(a: Vector2, b: Vector2) -> String:
	if not a.is_finite() or not b.is_finite() or not inside(a, 0) or not inside(b, 0):
		return "Build within the surveyed land."
	if a.distance_to(b) < 3:
		return "Extend the road at least three meters."
	for site in sites:
		if site.has("parcel") and Vicus.crosses(site.parcel,a,b):
			return "Road crosses a surveyed courtyard."
		var p := Roads.point(site.pos)
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < definitions[site.kind].radius - 0.3:
			return "Road crosses a building plot."
	for road in roads:
		if a.distance_to(Roads.projection(a, road)) < 0.1 and b.distance_to(Roads.projection(b, road)) < 0.1:
			return "This road already exists."
	return ""


func canal_error(a: Vector2, b: Vector2) -> String:
	if not inside(a,0) or not inside(b,0) or a.distance_to(b)<10:
		return "Draw a channel of at least ten meters on land."
	if not civic.ids("reservoir").any(func(i):return a.distance_to(Roads.point(sites[i].pos))<30):
		return "Start within 30 m of a reservoir."
	for lot in sites:
		if lot.kind=="ruin":
			continue
		if lot.has("parcel") and Vicus.crosses(lot.parcel,a,b):
			return "Channel crosses a surveyed courtyard."
		var p := Roads.point(lot.pos)
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b)) < definitions[lot.kind].radius:
			return "Leave space around existing lots."
	return ""


func dig(a: Vector2,b: Vector2) -> String:
	var issue := canal_error(a,b)
	if issue!="":
		return issue
	issue = civic.spend(self,{"planks":ceili(a.distance_to(b)/40.0),"tools":1})
	if issue=="":
		civic.d.channels.append([Roads.pair(a),Roads.pair(b)])
		version += 1
	return issue


func frontage(a: Vector2,b: Vector2,commit := false) -> String:
	var count := 1+floori(a.distance_to(b)/13.5)
	if count<2 or count>10:
		return "Mark a row of 2–10 house centers, 14–134 m apart."
	if timber_left()<count*int(definitions.house.wood):
		return "Insufficient timber for %d houses." % count
	var plans := []
	for j in count:
		var p := a.lerp(b,float(j)/(count-1)).round()
		var issue := plan_error("house",p)
		if issue!="":
			return "House %d  ·  %s" % [j+1,issue]
		plans.append(_site("house",p))
	if commit:
		sites.append_array(plans)
		_rebuild()
	return ""


func build_road(a: Vector2, b: Vector2) -> String:
	var problem := road_error(a, b)
	if problem == "":
		roads.append([Roads.pair(a), Roads.pair(b)])
		_rebuild()
		_reroute()
	return problem


func remove_road(id: int) -> String:
	if id < rules.roads.size() or id >= roads.size():
		return "Founding roads are protected."
	roads.remove_at(id)
	_rebuild()
	_reroute()
	return ""


func reserved(id: int, item: String, incoming: bool) -> int:
	var count := 0
	for cart in carts:
		var job: Dictionary = cart.job
		if job.is_empty() or job.item != item:
			continue
		if incoming and job.to == id:
			count += int(job.amount)
		elif not incoming and job.source == id and not job.loaded:
			count += int(job.amount)
	return count


func at_site(id: int, item: String) -> int:
	return int(sites[id][item]) - reserved(id, item, false)


func _offer(cart: Dictionary, source_kind: String, dest: int, item: String, limit: int) -> bool:
	if limit <= 0:
		return false
	var source := -1
	var best := INF
	var quantity := 0
	for i in sites.size():
		var site: Dictionary = sites[i]
		if not site.built or site.kind != source_kind:
			continue
		var available := at_site(i, item)
		if available <= 0:
			continue
		var approach := network.route(cart.at, i)
		var path := network.route(i, dest)
		if approach.is_empty() or path.is_empty():
			continue
		var length := Roads.length(approach) + Roads.length(path)
		if length < best:
			best = length
			source = i
			quantity = mini(available, limit)
	if source < 0:
		return false
	cart.job = {"source": source, "to": dest, "item": item, "amount": quantity,
		"loaded": false, "distance": 0, "path": network.route(cart.at, source),"year":year}
	return true


func _request(cart: Dictionary, kind: String, source: String, item: String, capacity: int, load_size: int) -> bool:
	for id in sites.size():
		var site: Dictionary = sites[id]
		if site.kind != kind or not site.built or site.filter not in ["All",item]:
			continue
		var needed := capacity - int(site[item]) - reserved(id, item, true)
		if _offer(cart, source, id, item, mini(needed, load_size)):
			return true
	return false


func _dispatch(cart: Dictionary) -> void:
	if _request(cart, pantry(), "oven", "bread", 240, 12):
		return
	if total("bread",pantry())+total("fish",pantry()) < 36 and _request(cart,pantry(),"fishery","fish",72,12):
		return
	if _request(cart, "oven", "mill", "flour", 8, 4):
		return
	var surplus := total("grain", "granary") - int(rules.seed)
	for i in sites.size():
		if sites[i].kind == "granary":
			surplus -= reserved(i, "grain", false)
	if surplus > 0:
		if send_grain and day() <= 36 and _request(cart, "exit", "granary", "grain", int(rules.requisition), mini(4, surplus)):
			return
		if _request(cart, "mill", "granary", "grain", 8, mini(4, surplus)):
			return
	if _request(cart, "granary", "farm", "grain", 180, 8):
		return
	for id in _plans():
		if civic.spare_draft(self)<=0:
			break
		var need := int(definitions[sites[id].kind].wood) - int(sites[id].wood) - reserved(id, "wood", true)
		if _offer(cart, "yard", id, "wood", mini(4, need)):
			return
	if Levy.dispatch(self,cart):
		return
	# Batch shipments to avoid sending a driver across the province for a single ore.
	if _batch(cart,pantry(),"fishery","fish",96,8):
		return
	if civic.spare_draft(self)>0 and _batch(cart,"yard","forester","logs",24,6):
		return
	if _batch(cart,"yard","quarry","stone",48,6):
		return
	for metal in ["copper","tin"]:
		if _batch(cart,"smith","mine",metal,10,4):
			return
	if _batch(cart,"yard","smith","tools",36,4):
		return
	_batch(cart,"yard","mine","gold",24,4)


func _batch(cart: Dictionary, dest: String, source: String, item: String, limit: int, load_size: int) -> bool:
	for i in sites.size():
		var site: Dictionary = sites[i]
		if site.kind == source and at_site(i,item) >= load_size:
			return _request(cart,dest,source,item,limit,load_size)
	return false


func _plans() -> Array[int]:
	var order: Array[int] = []
	for i in sites.size():
		if not sites[i].built:
			if i == priority:
				order.push_front(i)
			else:
				order.append(i)
	return order


func blocked(cart: Dictionary) -> bool:
	if cart.job.is_empty():
		return false
	var job: Dictionary = cart.job
	var dest: int = job.to if job.loaded else job.source
	return network.route(cart.at, dest).is_empty() or network.route(job.source, job.to).is_empty()


func _move(cart: Dictionary) -> void:
	if cart.job.is_empty():
		_dispatch(cart)
		return
	if blocked(cart):
		return
	var job: Dictionary = cart.job
	job.distance += cart_speed()
	if job.distance < Roads.length(job.path):
		return
	if not job.loaded:
		cart.at = job.source
		sites[job.source][job.item] -= job.amount
		job.loaded = true
		job.distance = 0
		job.path = network.route(job.source, job.to)
	else:
		cart.at = job.to
		var store: Dictionary = sites[job.to]
		if job.item == "logs" and store.kind=="yard":
			earned_timber += int(job.amount)
			store.wood += job.amount
		elif job.item == "fish":
			landed += int(job.amount)
			var sold := floori(job.amount/4.0) if owns("port") else 0
			sites[index_of("yard")].gold += sold
			store.fish += job.amount-sold
		else:
			if store.kind != "exit" or job.get("year",year) == year:
				store[job.item] += job.amount
		if store.kind == "exit":
			if day() <= 36 and job.get("year",year) == year:
				delivered += job.amount
				_note("%d sacks reached the road to Rome." % job.amount)
				if delivered >= rules.requisition and delivered-job.amount < rules.requisition:
					charters += 1
					_note("Rome granted a charter. Choose a public work.")
			else:
				_note("%d sacks arrived after the levy closed." % job.amount)
		cart.job = {}


func _build() -> void:
	var labor := free_workers()
	if labor == 0:
		return
	for id in _plans():
		var site: Dictionary = sites[id]
		var spec: Dictionary = definitions[site.kind]
		if site.wood < spec.wood or network.route(index_of("yard"), id).is_empty():
			continue
		if site.kind=="monument" and (sites[index_of("yard")].staff<2 or not site.get("paid",false) and civic.spend(self,{"blocks":4,"mortar":2},id)!=""):
			continue
		if site.kind=="monument":
			site.paid = true
		site.work += mini(labor, 3)
		if site.work >= spec.work:
			site.built = true
			site.work = 0
			if priority == id:
				priority = -1
			if spec.has("staff") and labor > 1 and site.kind != "granary":
				site.staff = mini(4,labor-1) if site.kind == "farm" else 1
			if site.kind == "capitol":
				rules.households += 4
			site.workforce = site.staff
			civic.index(self)
			civic.census(self)
			_note(spec.name + " completed.")
			version += 1
		break


func _produce(id: int) -> void:
	var site: Dictionary = sites[id]
	var hands := maxi(0,int(site.staff)-int(site.offline))
	if not site.built or hands <= 0 or site.damage:
		return
	if civic.book.recipes.has(site.kind) or site.kind in ["salina","pit","grove","compost","pasture"]:
		if civic.distance(self,index_of("yard"),id)<INF:
			site.labor += int(site.workforce)
		return
	if site.kind in ["mine","quarry","forester"] and year>1 and site.strain>=12:
		if civic.take(self,"tools",1,id):
			site.strain = 0
		elif tick%2 == 0:
			return
	match site.kind:
		"quarry","mine","forester","fishery":
			var spec: Dictionary = definitions[site.kind]
			var item: String = rules.deposits[site.vein][0] if site.kind == "mine" else spec.output
			if site.stock<=0 and not site.deep or item=="fish" and day()>36 and not "Nets" in civic.d.research and level!="Legacy":
				return
			if site.limit and total(item)>=site.limit:
				return
			if site[item] < 24:
				site.work += hands
				if site.work >= spec.rate:
					site.work -= int(spec.rate)
					civic.grant(site,item,2 if item == "fish" and owns("port") else 1)
					site.strain += 1
					if not site.deep:
						site.stock -= 1
						if site.vein>=0:
							veins[str(site.vein)] = site.stock
		"smith":
			if site.copper > 0 and site.tin > 0 and site.tools < 16:
				site.work += hands
				if site.work >= 48:
					site.work -= 48
					site.copper -= 1
					site.tin -= 1
					civic.grant(site,"tools",2 if owns("guild") else 1)
		"farm":
			civic.reap(self,site,hands+frontier.helpers(self,id))
		"mill", "oven":
			var input := "grain" if site.kind == "mill" else "flour"
			var output := "flour" if site.kind == "mill" else "bread"
			if at_site(id, input) > 0 and site[output] < 24:
				site.work += hands
				if site.work >= (18 if site.kind=="mill" and civic.d.edict=="Milling" else 24):
					site.work -= 18 if site.kind=="mill" and civic.d.edict=="Milling" else 24
					site[input] -= 1
					civic.grant(site,output,1 if output == "flour" else 4)


func step() -> void:
	if ready_to_found() or finished():
		return
	if tick%TICKS == 0:
		civic.dawn(self)
	Logistics.move(self)
	_scout()
	for i in int(sites[index_of("yard")].staff):
		_move(carts[i])
	_build()
	for i in sites.size():
		_produce(i)
	if (tick + 1) % TICKS == 0:
		var missed := civic.dusk(self)
		var eaten := int(rules.households)-missed
		hungry += int(rules.households) - eaten
		shortage = shortage+1 if eaten < rules.households else 0
		if eaten < rules.households:
			_note("%d households missed supper." % (int(rules.households) - eaten))
		match day():
			12: _note("Harvest begins tomorrow. Staff the fields.")
			18: _note("Harvest complete. Store the grain and send the levy.")
			36: _note("Winter begins tomorrow. The levy is closed.")
	tick += 1


func status(id: int) -> String:
	var site: Dictionary = sites[id]
	var spec: Dictionary = definitions[site.kind]
	if network.route(index_of("yard"), id).is_empty():
		return "No route to the yard"
	if not site.built:
		if site.wood < spec.wood:
			if not reserved(id,"wood",true) and civic.spare_draft(self)<=0:
				return "Waiting for a free ox"
			return "Timber in transit" if reserved(id, "wood", true) else "Waiting for a cart of timber"
		if site.kind=="monument" and not site.paid:
			return "Needs 2 drivers, 4 blocks, 2 mortar"
		if free_workers() == 0:
			return "Needs a free household"
		return "Construction   %d%%" % (100 * float(site.work) / spec.work)
	if site.damage:
		return "Damaged · repair in Council"
	if site.reason:
		return site.reason
	if site.kind in ["mine","pit","quarry","forester","fishery"] and not site.deep and site.stock<=0:
		return "Resource depleted"
	if site.kind=="house":
		return "Level %d   ·   %d / %d   ·   %s" % [site.tier,site.occupants,site.beds,site.specialty if site.specialty else site.yard_type]
	if site.kind in ["quarry","mine","forester"] and year>1 and site.strain>=12:
		return "No tools · half speed"
	if spec.has("staff") and not site.staff:
		return "Needs a household"
	match site.kind:
		"farm":
			if day() < 13:
				return civic.crop(self,site)+" · cut on days 13–18"
			return civic.crop(self,site)+" · "+("Harvesting" if day() <= 18 else ("Salvage" if site.mode and day()<=27 else "Harvest closed"))
		"mill", "oven":
			var item := "grain" if site.kind == "mill" else "flour"
			if int(site[item]) == 0:
				if reserved(id, item, true):
					return item.capitalize() + " in transit"
				return "Waiting for " + item
			return "Grinding grain" if site.kind == "mill" else "Baking bread"
		"granary":
			return "Holding grain for seed and dispatch"
		"mine":
			return "Mining " + rules.deposits[site.vein][0]
		"smith":
			return "Forging bronze tools" if site.copper and site.tin else "Needs copper and tin"
		"fishery": return "Fishing offshore"
		"quarry": return "Cutting stone"
		"forester": return "Cutting timber"
		"exit":
			if delivered >= rules.requisition:
				return "Obligation met"
			if day() > 36:
				return "Deadline passed"
			return "Dispatch authorized" if send_grain else "Awaiting your orders"
	return spec.name


func to_dict() -> Dictionary:
	return {"format":"colony-4", "settlement":settlement,"porters":porters,"veins":veins,"frontier":frontier.data, "civic":civic.d, "draft_left":civic.ox_left, "population":int(rules.households), "timber":int(rules.timber), "year":year, "level":level, "surveys":surveys, "expedition":expedition,
		"planted":planted, "landed":landed, "charters":charters, "earned_timber":earned_timber, "tick": tick, "sites": sites, "roads": roads, "carts": carts,
		"hungry": hungry, "shortage": shortage, "delivered": delivered, "shipping": send_grain, "priority": priority, "log": logbook}.duplicate(true)


static func from_dict(data: Dictionary):
	if data.get("format") not in ["colony-1","colony-2","colony-3","colony-4"]:
		return null
	var modern: bool = data.format in ["colony-3","colony-4"]
	var current: bool = data.format=="colony-4"
	for key in ["sites", "carts", "roads", "log"]:
		if not data.get(key) is Array:
			return null
	for key in ["tick", "hungry", "priority", "delivered"]:
		if typeof(data.get(key)) not in [TYPE_INT, TYPE_FLOAT]:
			return null
	data = data.duplicate(true)
	var level_name = data.get("level","Legacy")
	var colony = load("res://src/sim/colony.gd").new(level_name != "Legacy")
	colony.migrated = not current
	if level_name != "Legacy":
		if data.sites.is_empty() or not data.sites[0] is Dictionary or not _valid_point(data.sites[0].get("pos")):
			return null
		if not level_name is String or colony.found(Roads.point(data.sites[0].pos),level_name) != "":
			return null
	if data.format != "colony-1":
		for field in ["year","landed","charters","earned_timber","shortage"]:
			if typeof(data.get(field)) not in [TYPE_INT,TYPE_FLOAT] or (data[field]<0 and field!="earned_timber"):
				return null
			colony.set(field,int(data[field]))
		if colony.year<1:
			return null
		if not data.get("surveys") is Array or not data.surveys.all(_valid_point):
			return null
		colony.surveys = data.surveys
		if not data.get("expedition") is Dictionary or not data.get("planted") is bool:
			return null
		colony.expedition = data.expedition
		colony.planted = data.planted
		if not data.expedition.is_empty():
			if not _valid_point(data.expedition.get("target")) or typeof(data.expedition.get("left")) not in [TYPE_INT,TYPE_FLOAT]:
				return null
			colony.expedition.left = int(colony.expedition.left)
		colony.rules.requisition = mini(64,int(colony.rules.requisition)+4*(colony.year-1))
	elif data.delivered >= colony.rules.requisition:
		colony.charters = 1
	if data.sites.size() < colony.rules.sites.size() or data.carts.size() != colony.carts.size():
		return null
	for i in data.sites.size():
		var site = data.sites[i]
		if not site is Dictionary or not colony.definitions.has(site.get("kind")) or not _valid_point(site.get("pos")):
			return null
		if i < colony.rules.sites.size() and site.kind != colony.rules.sites[i][0]:
			return null
		if not site.get("built") is bool:
			return null
		if data.format == "colony-1":
			site.merge(colony._site(site.kind,Roads.point(site.pos)))
		if not modern:
			colony.civic.init_lot(site)
		if typeof(site.get("vein")) not in [TYPE_INT,TYPE_FLOAT]:
			return null
		_normalize(site)
		if not current:
			site.merge({"labor":0,"door":[]})
		if not site.get("door") is Array or (site.door.size() and not _valid_point(site.door)):
			return null
		if site.has("curve") and (not site.curve is Array or site.curve.size()!=3 or not site.curve.all(_valid_point)):
			return null
		if site.has("parcel") and not Vicus.valid(site.parcel,Roads.point(site.pos),site.kind):
			return null
		if not colony.civic.valid_lot(site,colony._site(site.kind,Roads.point(site.pos))):
			return null
		site.vein = int(site.vein)
		if site.kind in ["mine","quarry"] and not _valid_id(site.vein,colony.rules.deposits.size()):
			return null
		for key in GOODS + colony.civic.book.prices.keys() + ["staff","work","harvest","tier","beds","stock","mode","occupants","offline"]:
			if typeof(site.get(key)) not in [TYPE_INT, TYPE_FLOAT] or site[key] < 0:
				return null
			site[key] = int(site[key])
		if i >= colony.rules.sites.size() and not colony.definitions[site.kind].has("wood"):
			return null
		if i < colony.rules.sites.size() and not site.built:
			return null
		if site.staff > colony.definitions[site.kind].get("staff", 0):
			return null
	if data.roads.size() < colony.rules.roads.size():
		return null
	for road in data.roads:
		if not road is Array or road.size() != 2 or not _valid_point(road[0]) or not _valid_point(road[1]):
			return null
		if Roads.point(road[0]).distance_to(Roads.point(road[1])) < 3.0:
			return null
	for cart in data.carts:
		if not cart is Dictionary or not cart.get("job") is Dictionary:
			return null
		if not _valid_id(cart.get("at"), data.sites.size()):
			return null
		cart.at = int(cart.at)
		var job: Dictionary = cart.job
		if job.is_empty():
			continue
		for key in ["source", "to"]:
			if not _valid_id(job.get(key), data.sites.size()):
				return null
			job[key] = int(job[key])
		if job.get("item") not in GOODS + Levy.FREIGHT or not job.get("loaded") is bool:
			return null
		if not job.get("path") is Array or job.path.is_empty() or not job.path.all(_valid_point):
			return null
		if typeof(job.get("amount")) not in [TYPE_INT, TYPE_FLOAT] or typeof(job.get("distance")) not in [TYPE_INT, TYPE_FLOAT]:
			return null
		job.amount = int(job.amount)
		job.year = int(job.get("year",colony.year))
		if job.amount <= 0 or job.distance < 0:
			return null
	colony.sites = data.sites
	if colony.owns("capitol"):
		colony.rules.households += 4
	if modern:
		if not data.get("civic") is Dictionary or not data.civic.get("families") is Array:
			return null
		if not current:
			for k in data.civic.families.size():
				var old = data.civic.families[k]
				if not old is Dictionary:
					return null
				old.merge({"id":k,"members":colony.civic.members(k)})
		if not colony.civic.valid_record(data.civic,data.sites.size()):
			return null
		if typeof(data.get("draft_left")) not in [TYPE_INT,TYPE_FLOAT]:
			return null
		if typeof(data.get("population")) not in [TYPE_INT,TYPE_FLOAT] or typeof(data.get("timber")) not in [TYPE_INT,TYPE_FLOAT]:
			return null
		if int(data.population)<=0 or int(data.timber)<=0:
			return null
		colony.civic.d = _normalize(data.civic)
		colony.civic.apply_map(colony)
		colony.civic.ox_left = int(data.draft_left)
		colony.rules.households = int(data.population)
		colony.rules.timber = int(data.timber)
		colony.rules.name = data.civic.title
	colony.carts = data.carts
	colony.roads = data.roads
	colony.tick = int(data.tick)
	colony.hungry = int(data.hungry)
	colony.delivered = int(data.delivered)
	if colony.free_workers() < 0 or colony.tick < 0 or colony.tick > YEAR * TICKS:
		return null
	if data.log.is_empty() or not data.log.all(func(entry): return entry is String):
		return null
	colony.send_grain = data.get("shipping") == true
	colony.priority = int(data.priority)
	colony.logbook = data.log
	colony._rebuild()
	if not modern:
		colony.civic.census(colony)
		colony.civic.d.raid = colony.civic.date(colony)+int(colony.civic.d.options.grace)
	if current:
		if not data.get("settlement") is String or data.settlement.is_empty() or not data.get("veins") is Dictionary:
			return null
		colony.settlement = data.settlement
		for k in data.veins:
			if not k is String or not k.is_valid_int() or not _valid_id(int(k),colony.rules.deposits.size()) or not _valid_id(data.veins[k],97):
				return null
		colony.veins = _normalize(data.veins)
		if not data.get("porters") is Array or not Logistics.restore(colony,data.porters):
			return null
		for family in colony.civic.d.families:
			if family.members.size() not in [2,3] or not family.members[1] is Dictionary or not family.members[1].has("duty"):
				return null
			var partner: Dictionary = family.members[1]
			if partner.duty not in ["Home","Harvest"] or (partner.duty=="Harvest" and not _valid_id(partner.get("field"),colony.sites.size())):
				return null
		if not colony.frontier.restore(colony,data.get("frontier")):
			return null
	for i in colony.sites.size():
		var lot: Dictionary = colony.sites[i]
		if lot.vein>=0:
			var key := str(lot.vein)
			if current and colony.veins.has(key) and lot.stock!=colony.veins[key]:
				return null
			if lot.stock!=96:
				colony.veins[key] = lot.stock
		if lot.has("survey"):
			if not lot.survey is Array or lot.survey.size()!=3 or not lot.get("survey_lines") is Array:
				return null
			for line in lot.survey_lines:
				if not line is Array or line.size()!=2 or not line.all(_valid_point):
					return null
			if not lot.survey.all(func(n):return typeof(n)==TYPE_INT and n>=2) or lot.survey[0]<colony.rules.sites.size() or lot.survey[1]<colony.rules.roads.size() or lot.survey[2]>8:
				return null
		if lot.vendor < -1 or lot.vendor>=colony.sites.size() or lot.link < -1 or lot.link>=colony.sites.size() or lot.mode<0 or lot.labor<0:
			return null
		if not lot.schedule.all(func(n):return _valid_id(n+1,6) if typeof(n) in [TYPE_FLOAT,TYPE_INT] else false):
			return null
	for cart in colony.carts:
		if not cart.job.is_empty():
			var job: Dictionary = cart.job
			if job.source==job.to or colony.at_site(job.source,job.item)<0 or job.distance>Roads.length(job.path)+0.01:
				return null
	if colony.free_workers()<0 or colony.priority < -1 or colony.priority>=colony.sites.size() or not Levy.restore(colony):
		return null
	return colony


# JSON parses all numbers as floats. Keep discrete counters and schedule keys
# integral without rounding road coordinates or a wagon's partial distance.
static func _normalize(value: Variant) -> Variant:
	if value is Array:
		for i in value.size():
			value[i] = _normalize(value[i])
	elif value is Dictionary:
		for key in value:
			if key != "pos":
				value[key] = _normalize(value[key])
	elif value is float and value == int(value):
		return int(value)
	return value


static func _valid_id(value: Variant, count: int) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= 0 and value < count and value == int(value)


static func _valid_point(p: Variant) -> bool:
	return p is Array and p.size() == 2 and typeof(p[0]) in [TYPE_INT, TYPE_FLOAT] and typeof(p[1]) in [TYPE_INT, TYPE_FLOAT]


func save(path := SAVE) -> bool:
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if not file:
		return false
	file.store_string(JSON.stringify(to_dict(), "", true, true))
	file.close()
	if _read(temp) == null:
		return false
	# Never overwrite a valid backup with a corrupt primary.
	if _read(path) != null:
		if DirAccess.copy_absolute(path,path+".bak.tmp")!=OK or _read(path+".bak.tmp")==null:
			return false
		if DirAccess.rename_absolute(path+".bak.tmp",path+".bak")!=OK:
			return false
	return DirAccess.rename_absolute(temp, path) == OK


func checkpoint(path: String):
	if ready_to_found() or tick<24*TICKS:
		return null
	var previous = restore(path)
	if previous==null or previous.settlement!=settlement or previous.year!=year or previous.tick!=24*TICKS:
		return null
	return previous


static func has_save() -> bool:
	return FileAccess.file_exists(SAVE) or FileAccess.file_exists(SAVE+".bak") or FileAccess.file_exists(FRONTIER) or FileAccess.file_exists(ORIGINAL_SAVE)


static func restore(path := SAVE):
	if path == SAVE and not FileAccess.file_exists(SAVE) and not FileAccess.file_exists(SAVE+".bak"):
		path = FRONTIER if FileAccess.file_exists(FRONTIER) else ORIGINAL_SAVE
	var primary = _read(path)
	if primary!=null:
		return primary
	var backup = _read(path+".bak")
	if backup!=null:
		backup.recovered = true
	return backup


static func _read(path: String):
	if not FileAccess.file_exists(path):
		return null
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path))!=OK or not parser.data is Dictionary:
		return null
	return from_dict(parser.data)
