extends RefCounted
## The colony clock, households and local inventories. No rendering or frame time.

const Content := preload("res://src/sim/content.gd")
const Roads := preload("res://src/sim/roads.gd")
const TICKS := 96
const YEAR := 48
const SPEED := 2.5 # meters traveled per tick
const SAVE := "user://colony.json"
const SEASONS := ["Spring", "Summer", "Autumn", "Winter"]

var rules: Dictionary = Content.load_json("res://data/colony.json")
var definitions: Dictionary = rules.buildings
var network := Roads.new()
var sites: Array = []
var roads: Array = []
var carts: Array = []
var tick := 0
var hungry := 0
var delivered := 0
var send_grain := false
var priority := -1
var logbook: Array = []
var version := 0


func _init() -> void:
	roads = rules.roads.duplicate(true)
	for start in rules.sites:
		var site := _site(start[0], Vector2(start[1], start[2]))
		site.built = true
		match site.kind:
			"forum":
				site.bread = int(rules.provisions)
			"yard":
				site.wood = int(rules.timber)
				site.staff = 2
			"farm":
				site.staff = 4
		sites.append(site)
	for i in int(definitions.yard.staff):
		carts.append({"at": index_of("yard"), "job": {}})
	_rebuild()
	_note("Lay out a granary, mill and oven before the summer harvest.")


func _site(kind: String, pos: Vector2) -> Dictionary:
	return {"kind": kind, "pos": Roads.pair(pos), "staff": 0, "built": false,
		"work": 0, "wood": 0, "grain": 0, "flour": 0, "bread": 0, "harvest": 0}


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


func finished() -> bool:
	return tick >= YEAR * TICKS


func succeeded() -> bool:
	return finished() and hungry == 0 and housing() >= rules.households \
			and delivered >= rules.requisition and total("grain","granary") >= rules.seed


func free_workers() -> int:
	var free := int(rules.households)
	for site in sites:
		free -= int(site.staff)
	return free


func housing() -> int:
	var spaces := 0
	for site in sites:
		if site.built and site.kind == "house":
			spaces += 2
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
	return ""


func toggle_shipping() -> void:
	send_grain = not send_grain


func prioritize(id: int) -> void:
	priority = id if id != priority else -1


func _rebuild() -> void:
	network.rebuild(roads, sites, definitions)
	version += 1


func _reroute() -> void:
	# A changed road may move an entrance. Keep progress on unchanged routes
	# and re-dispatch from the last stop only when a route actually changes.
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
			job.path = path
			job.distance = 0


static func inside(pos: Vector2, margin: float) -> bool:
	return absf(pos.x) + margin < 75 and pos.y - margin >= -21 and pos.y + margin <= 70


func plan_error(kind: String, pos: Vector2) -> String:
	var spec: Dictionary = definitions[kind]
	if not inside(pos, spec.radius):
		return "Choose level ground inside the colony."
	for site in sites:
		if pos.distance_to(Roads.point(site.pos)) < spec.radius + definitions[site.kind].radius:
			return "Overlaps an existing plot."
	if Roads.nearest(pos, roads, spec.radius - 0.3).is_finite():
		return "Keep the road clear."
	if not Roads.nearest(pos, roads, spec.radius + 5.5).is_finite():
		return "Move closer to a road."
	if timber_left() < spec.wood:
		return "Insufficient uncommitted timber."
	return ""


func timber_left() -> int:
	var remaining := int(rules.timber)
	for i in range(rules.sites.size(), sites.size()):
		remaining -= int(definitions[sites[i].kind].wood)
	return remaining


func place(kind: String, pos: Vector2) -> String:
	if not definitions.has(kind) or not definitions[kind].has("wood"):
		return "Unknown plan."
	var problem := plan_error(kind, pos)
	if problem != "":
		return problem
	sites.append(_site(kind, pos))
	_rebuild()
	return ""


func undo_plan() -> String:
	var id := sites.size()-1
	if id < rules.sites.size() or sites[id].built:
		return "There is no new plan to undo."
	if sites[id].wood or reserved(id,"wood",true):
		return "Timber is already committed to the last plan."
	if priority == id:
		priority = -1
	sites.pop_back()
	_rebuild()
	return ""


func snap(pos: Vector2) -> Vector2:
	var hit := Roads.nearest(pos, roads, 3.5)
	return hit if hit.is_finite() else pos.round()


func road_error(a: Vector2, b: Vector2) -> String:
	if not a.is_finite() or not b.is_finite() or not inside(a, 0) or not inside(b, 0):
		return "Build within the surveyed land."
	if a.distance_to(b) < 3:
		return "Extend the road at least three meters."
	for site in sites:
		var p := Roads.point(site.pos)
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < definitions[site.kind].radius - 0.3:
			return "Road crosses a building plot."
	for road in roads:
		if a.distance_to(Roads.projection(a, road)) < 0.1 and b.distance_to(Roads.projection(b, road)) < 0.1:
			return "This road already exists."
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
		"loaded": false, "distance": 0, "path": network.route(cart.at, source)}
	return true


func _request(cart: Dictionary, kind: String, source: String, item: String, capacity: int, load_size: int) -> bool:
	for id in sites.size():
		var site: Dictionary = sites[id]
		if site.kind != kind or not site.built:
			continue
		var needed := capacity - int(site[item]) - reserved(id, item, true)
		if _offer(cart, source, id, item, mini(needed, load_size)):
			return true
	return false


func _dispatch(cart: Dictionary) -> void:
	if _request(cart, "forum", "oven", "bread", 240, 12):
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
		var need := int(definitions[sites[id].kind].wood) - int(sites[id].wood) - reserved(id, "wood", true)
		if _offer(cart, "yard", id, "wood", mini(4, need)):
			return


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
	job.distance += SPEED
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
		sites[job.to][job.item] += job.amount
		if sites[job.to].kind == "exit":
			if day() <= 36:
				delivered += job.amount
				_note("%d sacks reached the road to Rome." % job.amount)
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
		site.work += mini(labor, 3)
		if site.work >= spec.work:
			site.built = true
			site.work = 0
			if priority == id:
				priority = -1
			if spec.has("staff") and labor > 1:
				site.staff = 1
			_note(spec.name + " completed.")
			version += 1
		break


func _produce(id: int) -> void:
	var site: Dictionary = sites[id]
	if not site.built or site.staff <= 0:
		return
	match site.kind:
		"farm":
			if day() >= 13 and day() <= 18 and site.harvest < 144:
				site.work += site.staff
				if site.work >= 16:
					site.work -= 16
					site.harvest += 1
					site.grain += 1
		"mill", "oven":
			var input := "grain" if site.kind == "mill" else "flour"
			var output := "flour" if site.kind == "mill" else "bread"
			if at_site(id, input) > 0 and site[output] < 24:
				site.work += site.staff
				if site.work >= 24:
					site.work -= 24
					site[input] -= 1
					site[output] += 1 if output == "flour" else 4


func step() -> void:
	if finished():
		return
	for i in int(sites[index_of("yard")].staff):
		_move(carts[i])
	_build()
	for i in sites.size():
		_produce(i)
	if (tick + 1) % TICKS == 0:
		var forum: Dictionary = sites[index_of("forum")]
		var eaten := mini(int(rules.households), forum.bread)
		forum.bread -= eaten
		hungry += int(rules.households) - eaten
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
			return "Timber in transit" if reserved(id, "wood", true) else "Waiting for a cart of timber"
		if free_workers() == 0:
			return "Needs a free household"
		return "Construction   %d%%" % (100 * float(site.work) / spec.work)
	if spec.has("staff") and not site.staff:
		return "Needs a household"
	match site.kind:
		"farm":
			if day() < 13:
				return "Ripening · cut on days 13–18"
			return "Harvesting" if day() <= 18 else "Harvest closed"
		"mill", "oven":
			var item := "grain" if site.kind == "mill" else "flour"
			if int(site[item]) == 0:
				if reserved(id, item, true):
					return item.capitalize() + " in transit"
				return "Waiting for " + item
			return "Grinding grain" if site.kind == "mill" else "Baking bread"
		"granary":
			return "Holding grain for seed and dispatch"
		"exit":
			if delivered >= rules.requisition:
				return "Obligation met"
			if day() > 36:
				return "Deadline passed"
			return "Dispatch authorized" if send_grain else "Awaiting your orders"
	return spec.name


func to_dict() -> Dictionary:
	return {"format": "colony-1", "tick": tick, "sites": sites, "roads": roads, "carts": carts,
		"hungry": hungry, "delivered": delivered, "shipping": send_grain, "priority": priority, "log": logbook}.duplicate(true)


static func from_dict(data: Dictionary):
	if data.get("format") != "colony-1":
		return null
	for key in ["sites", "carts", "roads", "log"]:
		if not data.get(key) is Array:
			return null
	for key in ["tick", "hungry", "priority", "delivered"]:
		if typeof(data.get(key)) not in [TYPE_INT, TYPE_FLOAT]:
			return null
	var colony = load("res://src/sim/colony.gd").new()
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
		for key in ["wood", "grain", "flour", "bread", "staff", "work", "harvest"]:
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
		if job.get("item") not in ["wood", "grain", "flour", "bread"] or not job.get("loaded") is bool:
			return null
		if not job.get("path") is Array or job.path.is_empty() or not job.path.all(_valid_point):
			return null
		if typeof(job.get("amount")) not in [TYPE_INT, TYPE_FLOAT] or typeof(job.get("distance")) not in [TYPE_INT, TYPE_FLOAT]:
			return null
		job.amount = int(job.amount)
		if job.amount <= 0 or job.distance < 0:
			return null
	colony.sites = data.sites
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
	return colony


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
	if restore(temp) == null:
		return false
	return DirAccess.rename_absolute(temp, path) == OK


static func restore(path := SAVE):
	if not FileAccess.file_exists(path):
		return null
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return from_dict(data) if data is Dictionary else null
