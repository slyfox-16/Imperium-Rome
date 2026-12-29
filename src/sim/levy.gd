extends RefCounted
## Family IDs survive census changes. Names are retained for the assembly roll.
const ARMS := {"Spears":["spears","shields"],"Blades":["swords","shields"],"Archers":["bows"],
	"Pikes":["pikes"],"Bolts":["arbalests"],"Horse":["swords"]}
const ARMOR := ["cuirass","mail","helmets","padding"]
const FREIGHT := ["spears","shields","swords","bows","pikes","arbalests"] + ARMOR
const SERVICE := -2


static func recruit(t, arm: String, requested: String) -> String:
	var c = t.civic
	var d: Dictionary = c.d
	if not ARMS.has(arm):
		return "Unknown formation"
	c.census(t)
	var family := ""
	var id := -1
	var job := -1
	for f in d.families:
		if (requested.is_empty() and f.job==-1) or f.name==requested or str(f.id)==requested:
			id = f.id
			family = f.name
			job = f.job
			break
	if family.is_empty() or job==SERVICE:
		return "Choose an available household"
	if t.frontier.data.wounded.any(func(w):return w.name==family):
		return "This worker is still recovering"
	if job<0 and t.free_workers()<1:
		return "Release a family before calling a levy"
	if job>=0 and t.sites[job].kind=="house":
		return "This family is committed to a household trade"
	if arm=="Horse" and d.horses<1:
		return "Order a horse first"
	var depot: int = t.index_of("yard")
	var yard: Dictionary = t.sites[depot]
	for item in ARMS[arm]:
		if t.at_site(depot,item)<1:
			return "Waiting for %s at the yard. Check carts, workshop and road." % item
	# Order matters. A missing shield or active delivery must leave both
	# the workforce and all equipment intact.
	if job>=0:
		var issue: String = t.assign(job,-1)
		if issue:
			return issue
	for item in ARMS[arm]:
		yard[item] -= 1
	if arm=="Horse":
		d.horses -= 1
	var armor := ""
	for item in ARMOR:
		if t.at_site(depot,item)>0:
			yard[item] -= 1
			armor = item
			break
	d.militia.append({"type":arm,"armor":armor,"family":family,"id":id})
	c.census(t)
	c.mobilize(t)
	t._note("%s joined the %s." % [family,arm.to_lower()])
	return ""


static func restore(t) -> bool:
	# Older saves deducted a workforce slot without identifying its owner.
	var c = t.civic
	var d: Dictionary = c.d
	var seen := {}
	var members := {}
	var used_ids := {}
	for f in d.families:
		if not f.id is int or f.id<0 or f.id>=d.serial or used_ids.has(f.id):
			return false
		used_ids[f.id] = true
		if f.members.size() not in [2,3]:
			return false
		for person in f.members:
			if not person is Dictionary or not person.get("age") is int or not person.get("duty") is String or person.get("role") not in ["Worker","Partner","Apprentice"]:
				return false
		if f.name.is_empty() or members.has(f.name):
			return false
		members[f.name] = f
	for unit in d.militia:
		if not unit is Dictionary or not ARMS.has(unit.get("type")) or unit.get("armor") not in ARMOR+[""]:
			return false
		if unit.has("family"):
			if not members.has(unit.family) or seen.has(unit.family) or members[unit.family].id in t.frontier.convoy():
				return false
			if unit.get("id",members[unit.family].id)!=members[unit.family].id:
				return false
			unit.id = members[unit.family].id
			seen[unit.family] = true
	for unit in d.militia:
		if unit.has("family"):
			continue
		for f in d.families:
			if f.job==-1 and not seen.has(f.name):
				unit.id = f.id
				unit.family = f.name
				seen[f.name] = true
				break
		if not unit.has("family"):
			return false
	if d.militia:
		c.census(t)
	return true


static func casualty(t) -> void:
	var c = t.civic
	var soldier: Dictionary = c.d.militia.pop_back()
	for i in c.d.families.size():
		if c.d.families[i].id == soldier.id:
			t.frontier.bereaved(t,c.d.families[i])
			c.d.families.remove_at(i)
			t.rules.households -= 1
			c.d.dead += 1
			c.census(t)
			t._note("%s was lost defending the colony." % soldier.family)
			return


static func dispatch(t, cart: Dictionary) -> bool:
	# Bring equipment to the supply yard in batches on the same drivers
	# and road network as food, after the food and construction queues.
	var c = t.civic
	var yard: int = t.index_of("yard")
	for kind in ["forge","joiner","house","store"]:
		for i in c.ids(kind):
			var site: Dictionary = t.sites[i]
			if kind=="house" and site.specialty not in ["forge","joiner"]:
				continue
			for item in FREIGHT:
				if site[item]>0 and t._offer(cart,kind,yard,item,4):
					return true
	return false
