extends RefCounted
## Local carriers take custody at pickup. Goods remain on the road until
## arrival. Cart reservations take precedence over hand-carried freight.
const Roads := preload("res://src/sim/roads.gd")
const SPEED := 1.6


static func send(t, source: int, dest: int, item: String, amount: int, reason: String) -> int:
	if source==dest or amount<=0:
		return 0
	var path: Array = t.network.route(source,dest)
	if path.is_empty():
		return 0
	var available: int = t.at_site(source,item) if reason=="Salvage" else t.civic.supply(t,source,item)
	var n := mini(amount,available)
	if n<=0:
		return 0
	t.sites[source][item] -= n
	t.porters.append({"source":source,"to":dest,"item":item,"amount":n,
		"path":path,"distance":0.0,"reason":reason})
	return n


static func restore(t, saved: Array) -> bool:
	for job in saved:
		if not job is Dictionary or not t.civic.matches_schema(job,{"source":0,"to":0,"item":"","amount":0,"path":[],"distance":0.0,"reason":""}):
			return false
		if not t._valid_id(job.source,t.sites.size()) or not t._valid_id(job.to,t.sites.size()) or job.to==job.source:
			return false
		if not t.sites[job.to].built or not t.sites[job.source].built or t.sites[job.to].kind=="ruin":
			return false
		if t.sites[job.source].kind=="ruin" and (job.reason!="Salvage" or t.sites[job.to].kind!="yard"):
			return false
		if job.item not in t.civic.book.prices and job.item!="logs" or job.amount<=0 or job.amount!=int(job.amount):
			return false
		if job.path.is_empty() or not job.path.all(t._valid_point) or job.distance<0 or job.distance>Roads.length(job.path)+0.01:
			return false
		job.source = int(job.source)
		job.to = int(job.to)
		job.amount = int(job.amount)
	t.porters = saved
	return true


static func move(t) -> void:
	for i in range(t.porters.size()-1,-1,-1):
		var job: Dictionary = t.porters[i]
		if t.network.route(job.source,job.to).is_empty():
			continue
		job.distance += SPEED
		if job.distance < Roads.length(job.path):
			continue
		var store: Dictionary = t.sites[job.to]
		if job.item=="logs" and store.kind=="yard":
			t.earned_timber += int(job.amount)
			store.wood += job.amount
		else:
			store[job.item] += job.amount
		store.trace = "Received %d %s from #%d" % [job.amount,job.item,job.source+1]
		t.porters.remove_at(i)


static func inbound(t, dest: int, item: String) -> int:
	var count := 0
	for job in t.porters:
		if job.to==dest and job.item==item:
			count += int(job.amount)
	return count


static func request(t, i: int, good: String, target: int, radius: int, reserve: int, reason: String) -> void:
	var c = t.civic
	var needed := target-int(t.at_site(i,good))-inbound(t,i,good)
	if needed<=0:
		return
	var sources: Array = c.ready.filter(func(j):return j!=i and t.sites[j][good]>0 and t.sites[j].kind not in ["market","exit","port","exchange"])
	# A staged input belongs to the receiving workshop until its order is paused.
	var nearby: Array = c.near(t,i,sources,radius)
	var stock := 0
	for j in nearby.duplicate():
		var lot: Dictionary = t.sites[j]
		var orders: Array = c.recipes(lot)
		if orders and lot.batch!=0 and orders[lot.mode].inputs.has(good):
			nearby.erase(j)
			continue
		stock += c.supply(t,j,good)
	needed = mini(needed,stock-reserve)
	if needed<=0:
		return
	for j in nearby:
		needed -= send(t,j,i,good,needed,reason)
		if needed<=0:
			break


static func prepare(t) -> void:
	var c = t.civic
	for i in c.ids("market"):
		if t.sites[i].workforce:
			c.stock_market(t,i)
	for i in c.ready:
		var lot: Dictionary = t.sites[i]
		if lot.damage or (not lot.workforce and not (lot.machine and lot.powered)):
			continue
		var recipes: Array = c.recipes(lot)
		if recipes and lot.batch!=0:
			var order: Dictionary = recipes[lot.mode]
			var runs := maxi(1,lot.workforce)+int(lot.powered)+int(lot.shift=="Extended")
			if lot.batch>0:
				runs = mini(runs,lot.batch)
			if lot.limit and t.total(order.good)>=lot.limit:
				continue
			for good in order.inputs:
				request(t,i,good,runs*int(order.inputs[good]),lot.radius,lot.reserve,"Workshop")
		if lot.kind=="tavern":
			for drink in c.DRINKS:
				request(t,i,drink,6*int(lot.workforce)+int(lot.buffer),lot.radius,0,"Tavern")
	# Storage pickups follow production at dusk and travel overnight.
	for i in c.ids("exchange"):
		var shop: Dictionary = t.sites[i]
		if shop.workforce<=0:
			continue
		for good in c.d.trade:
			var rule: Dictionary = c.d.trade[good]
			if rule.mode not in ["Export","Balance"] or shop.filter not in ["All",good] or good in c.book.raw:
				continue
			if c.book.prices[good]>=5 and good not in c.d.routes:
				continue
			request(t,i,good,4+2*int(c.d.horses)+int(c.d.fleet>0 and t.owns("port"))*4,shop.radius,rule.target,"Export")
	if t.frontier.data.pledge=="Port" and t.frontier.data.year==t.year and not t.frontier.data.sailing and t.owns("port"):
		var port: int = t.index_of("port")
		request(t,port,"wine",12,600,0,"Harbor")
		request(t,port,"bread",48,600,2*int(t.rules.households),"Harbor")
