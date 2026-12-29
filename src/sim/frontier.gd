extends RefCounted
## Annual obligations, outpost continuity and work shared within households.
const OATHS := ["Port","Road","Civic"]
var data := {"missed":0,"first_missed":-1,"pledge":"","year":0,"progress":0,"won":false,"fed":0,
	"relief":0,"debt":0,"pacts":[],"survivors":[],"sailing":{},
	"battle":"","last":"","watch":"East","wounded":[]}
var help_by_field := {}


func restore(t, value: Variant) -> bool:
	if not value is Dictionary or not t.civic.matches_schema(value,data):
		return false
	if value.pledge not in OATHS+[""] or value.year>t.year or value.watch not in ["East","West"]:
		return false
	if not value.pacts.all(func(n):return t._valid_id(n,t.civic.d.districts.size())):
		return false
	if value.first_missed!=-1 and not t._valid_id(value.first_missed,t.sites.size()):
		return false
	if value.sailing:
		var s: Dictionary = value.sailing
		if value.pledge!="Port" or not t.owns("port") or not t.civic.matches_schema(s,manifest(0,false,false)):
			return false
		if not t._valid_id(s.day,5) or s.team.size()!=1+int(s.crew) or s.shipped<0 or s.shipped>12:
			return false
		if s.day<4:
			var seen := {}
			for id in s.team:
				if not t._valid_id(id,t.civic.d.serial) or seen.has(id) or not t.civic.d.families.any(func(f):return f.id==id and f.job==t.Levy.SERVICE):
					return false
				seen[id] = true
	for family in value.survivors+value.wounded:
		if not family is Dictionary or not t.civic.matches_schema(family,{"name":"","until":0}):
			return false
	data = t._normalize(value)
	recount(t)
	return true


func away(t, home: int) -> int:
	var n := 0
	for f in t.civic.d.families:
		if f.home==home and f.members[1].duty=="Harvest":
			n += 1
	return n


func recount(t) -> void:
	help_by_field.clear()
	for f in t.civic.d.families:
		var partner: Dictionary = f.members[1]
		if partner.duty=="Harvest":
			var field := int(partner.get("field",-1))
			if f.home>=0 and t.sites[f.home].specialty=="" and t.sites[f.home].tier<4 and field>=0 and field<t.sites.size() and t.sites[field].kind=="farm" and t.civic.distance(t,f.home,field)<=160:
				help_by_field[field] = int(help_by_field.get(field,0))+1
			else:
				partner.duty = "Home"
				partner.erase("field")


func helpers(_t, field: int) -> int:
	return int(help_by_field.get(field,0))


func bereaved(t, f: Dictionary) -> void:
	# A lost principal leaves dependents at the camp. A family can sponsor
	# them again while there is a bed and food to support them.
	data.survivors.append({"name":f.name,"until":t.civic.date(t)+6,"count":f.members.size()-1})


func command(t, action: String, value: String, _i: int) -> String:
	var c = t.civic
	var d: Dictionary = c.d
	match action:
		"partner":
			for family in d.families:
				if str(family.id)!=value:
					continue
				var member: Dictionary = family.members[1]
				if member.duty=="Harvest":
					member.duty = "Home"
				else:
					if family.home<0 or t.sites[family.home].specialty!="" or t.sites[family.home].tier==4:
						return "Choose a housed family without a workshop"
					var fields: Array = c.near(t,family.home,c.ids("farm"),160)
					if fields.is_empty():
						return "No field within 160 road meters"
					member.field = fields.front()
					member.duty = "Harvest"
				recount(t)
				return ""
			return "Unknown family"
		"oath":
			if value not in OATHS or t.delivered<t.rules.requisition or data.year==t.year:
				return "Earn this year’s charter and choose one obligation"
			data.year = t.year
			data.pledge = value
			data.won = false
			data.progress = 0
			data.sailing = {}
			t._note("The assembly accepted the "+value+" obligation.")
		"relief":
			if data.relief==t.year or t.provisions()>=t.rules.households*4:
				return "One advance each year when fewer than four days of food remain"
			data.relief = t.year
			data.debt += 12
			t.sites[t.index_of(t.pantry())].bread += int(t.rules.households)*3
			t._note("Rome advanced three days of bread. Repay 12 wealth next spring.")
		"companion":
			if not data.survivors or t.housing()<=t.rules.households or not c.take(t,"bread",6):
				return "Provide one vacant bed and six bread to resettle dependents"
			var family: Dictionary = data.survivors.pop_front()
			t.rules.households += 1
			c.census(t)
			t._note(family.name+"’s dependents founded a new household.")
		"pact":
			var n := int(value)
			if n<0 or n>=d.districts.size() or n in data.pacts:
				return "Choose an unsigned district"
			var region: Dictionary = d.districts[n]
			if not t.surveyed(t.Roads.point(region.pos)) or region.owner=="Rival" and not region.ally:
				return "Survey the district and resolve any rival claim first"
			if not c.take(t,"bread",8):
				return "Offer eight bread for shared use of the frontier road"
			data.pacts.append(n)
			d.peace = mini(100,d.peace+4)
			t._note(region.name+" signed a road pact. Allies bring winter provisions.")
		"sailing":
			if data.pledge!="Port" or data.year!=t.year or data.sailing or t.day()+int(t.tick%t.TICKS!=0)>45:
				return "Choose the Port charter and allow four days before winter ends"
			if not t.owns("port") or c.distance(t,t.index_of("yard"),t.index_of("port"))==INF:
				return "Connect a trading harbor to the yard"
			var crew := value.contains("Crew")
			var port: int = t.index_of("port")
			if t.free_workers()<1+int(crew) or t.at_site(port,"wine")<12 or t.at_site(port,"bread")<48:
				return "Stage 12 wine and 48 bread at the port. Free one driver plus the optional quay worker."
			c.census(t)
			var team := []
			for f in d.families:
				if f.job==-1 and not data.wounded.any(func(w):return w.name==f.name):
					team.append(f.id)
					if team.size()==1+int(crew):
						break
			if team.size()!=1+int(crew):
				return "Free a healthy household for each convoy duty"
			t.sites[port].wine -= 12
			t.sites[port].bread -= 48
			var extra := 24 if d.water>=24 else (8 if d.water>=8 else 0)
			d.water -= extra
			data.sailing = manifest(24+extra,crew,value.begins_with("Wine"))
			data.sailing.team = team
			c.census(t)
			data.sailing.start = c.date(t)+int(t.tick%t.TICKS!=0)
			t._note("The ridge convoy leaves at dawn. Wine sails after the third day.")
		_: return "Unknown assembly order"
	return ""


func manifest(water: int, crew: bool, wine_first: bool) -> Dictionary:
	return {"water":water,"crew":crew,"wine_first":wine_first,"bread":12,"day":0,
		"team":[],"initial":water,"shipped":0,"missed":0,"dry":0,"start":0,"stored":36,"log":""}


func convoy() -> Array:
	return data.sailing.team if data.sailing and data.sailing.day<4 else []


func committed() -> int:
	return convoy().size()


# The ridge has three round trips per day. Day two is reserved for the
# watch. A staffed quay can turn one wine trip into a water backhaul.
static func sail_day(s: Dictionary, route_open: bool) -> void:
	s.day += 1
	var trips := 3
	var wine := 0
	var water := 0
	var open: bool = route_open and s.day!=2
	if open and s.day<4:
		var need := maxi(0,ceili((12*(5-s.day)-s.water)/8.0))
		var future_pair := int(s.day==1 and s.crew)
		var paired := int(need>0 and s.crew and s.shipped<12)
		water = mini(3,maxi(0,need-future_pair))
		trips -= water
		wine = paired
		var water_trips := maxi(0,ceili((48-s.initial)/8.0)-2*int(s.crew))
		var target := 3 if s.wine_first else maxi(0,3-water_trips)
		var more := clampi(target-int(s.shipped/4)-paired-future_pair,0,trips)
		wine += more
		trips -= more
	elif open and s.day==4:
		water = mini(trips,maxi(0,ceili((12-s.water)/8.0)))
		trips -= water
	var bread := mini(s.stored,4*trips)
	s.stored -= bread
	s.bread += bread-12
	s.water += 8*water-12
	s.shipped += 4*wine
	s.missed += maxi(0,-s.bread)
	s.dry += maxi(0,-s.water)
	s.bread = maxi(0,s.bread)
	s.water = maxi(0,s.water)
	s.log = "Day %d   ·   %d bread, %d water, %d wine   ·   %d missed meals" % [s.day,bread,water*8,wine*4,s.missed]


func open_day(t) -> void:
	var c = t.civic
	var d: Dictionary = c.d
	var date: int = c.date(t)
	if t.day()==1 and data.debt:
		var pay := mini(data.debt,d.wealth)
		d.wealth -= pay
		data.debt -= pay
		d.favor = maxi(0,d.favor-data.debt)
	if t.day()==37 and data.pacts:
		t.sites[t.index_of(t.pantry())].bread += 6*data.pacts.size()
		t._note("Winter provisions arrived under the road pacts.")
	if d.options.raids!="Off" and date==d.raid-3:
		data.watch = "West" if (d.camps+t.year)%2 else "East"
		t._note("Scouts sighted riders on the "+data.watch.to_lower()+" approach.")
	for entry in data.survivors.duplicate():
		if date>=entry.until:
			data.survivors.erase(entry)
			d.hope = maxi(0,d.hope-2)
	for entry in data.wounded.duplicate():
		if date>=entry.until:
			data.wounded.erase(entry)
	recount(t)


func close_day(t) -> void:
	var c = t.civic
	var d: Dictionary = c.d
	var supplied: int = d.districts.filter(func(r):return r.owner=="Settled" and r.food>0 and r.route!="Idle").size()
	data.fed = data.fed+1 if supplied>=3 else 0
	if data.year!=t.year or data.won:
		return
	match data.pledge:
		"Port":
			var s: Dictionary = data.sailing
			if not s or s.day>=4 or c.date(t)<s.start:
				return
			var port: int = t.index_of("port")
			sail_day(s,c.distance(t,t.index_of("yard"),port)<INF)
			t._note(s.log)
			if s.day<4:
				return
			c.census(t)
			t.sites[port].wine += 12-s.shipped
			t.sites[port].bread += s.stored
			d.wealth += s.shipped*2
			d.approval = maxi(0,d.approval-s.missed-s.dry)
			data.won = s.shipped>=8 and s.missed+s.dry==0
		"Road":
			var guarded: bool = c.strength(t)>=6 and d.rally>=0 and c.distance(t,t.index_of("yard"),d.rally)<INF and d.arrive<=c.date(t)
			data.progress = data.progress+1 if guarded and data.pacts else 0
			data.won = data.progress>=6
			if data.won:
				t.sites[t.index_of("yard")].copper += 12
		"Civic":
			var served := 0
			for i in c.ids("house"):
				var home: Dictionary = t.sites[i]
				if "fountain" in home.reach or "well" in home.reach:
					served += int(home.occupants)
			data.progress = data.progress+1 if served>=12 else 0
			data.won = data.progress>=6
			if data.won:
				d.petition = true
	if data.won:
		d.favor = mini(100,d.favor+10)
		d.knowledge += 4
		data.last = "%s obligation fulfilled in year %d" % [data.pledge,t.year]
		t._note(data.last+". Rome granted ten favor and four knowledge.")
