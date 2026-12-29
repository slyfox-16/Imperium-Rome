extends Panel
## Paused management desk. Navigation is local. All gameplay goes through
## the same commands used by the simulation tests.
signal leave(action: String)
const Colony := preload("res://src/sim/colony.gd")
const Roads := preload("res://src/sim/roads.gd")
const TABS := ["Overview","Build","Sites","Households","Supplies","Trade","Government","Province","Defense","Record"]
const SECTIONS := ["Streets","Land","Craft","Civic"]
const GOLD := Color("f1cc8b")
const IVORY := Color("fff4da")
const MUTED := Color("c3cec6")
const TEAL := Color("a9dcc7")
const ALERT := Color("ffb494")
var town: Colony
var sim
var d: Dictionary
var book: Dictionary
var page := "Overview"
var section := "Streets"
var selection := -1
var item := "bread"
var menu: VBoxContainer
var body: VBoxContainer
var scroll: ScrollContainer
var top: Label
var footer: Label
var serif: Font
var census_page := 0
var settings := {"effects":60,"ambience":40,"motion":true,"large":false}
var warning := ""
var pending := ""
var name_edit: LineEdit
var pick := ""



func skin(fill: Color, line: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_border_width_all(1)
	style.border_color = line
	style.set_corner_radius_all(4)
	return style


func words(parent: Control, value: String, width: int, tint := IVORY, px := 17, title := false) -> Label:
	var label := Label.new()
	parent.add_child(label)
	label.custom_minimum_size = Vector2(width,30)
	label.add_theme_font_size_override("font_size",px+int(settings.large and parent!=self)*2)
	label.add_theme_color_override("font_color",tint)
	if title:
		label.add_theme_font_override("font",serif)
	label.text = value
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func btn(parent: Control, label: String, action: String, value := "", i := -1, width := 206, active := false, hint := "") -> Button:
	var b := Button.new()
	parent.add_child(b)
	b.text = label
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_stylebox_override("focus",skin(Color("554233"),GOLD))
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(width,41)
	b.clip_text = true
	b.tooltip_text = hint if hint else label
	b.add_theme_font_size_override("font_size",16+int(settings.large))
	b.add_theme_color_override("font_color",GOLD if active else IVORY)
	b.add_theme_stylebox_override("normal",skin(Color("674239") if active else Color("2b4042"),Color("c9a25d") if active else Color("47615d")))
	b.add_theme_stylebox_override("hover",skin(Color("425552"),GOLD))
	b.add_theme_stylebox_override("pressed",skin(Color("89472c"),GOLD))
	b.pressed.connect(_pressed.bind(action,value,i))
	return b


func setup(font: Font) -> void:
	var config := ConfigFile.new()
	if config.load("user://colonia-settings.cfg")==OK:
		for key in settings:
			var option = config.get_value("local",key,settings[key])
			if typeof(option)==typeof(settings[key]):
				settings[key] = option
	serif = font
	add_theme_stylebox_override("panel",skin(Color("132326fc"),Color("ae935f")))
	words(self,"C O U N C I L",214,GOLD,19,true).position = Vector2(32,26)
	top = words(self,"",925,IVORY,19)
	top.position = Vector2(254,26)
	btn(self,"Return    Esc","close","",-1,148).position = Vector2(1225,21)
	menu = VBoxContainer.new()
	add_child(menu)
	menu.position = Vector2(22,96)
	menu.add_theme_constant_override("separation",10)
	scroll = ScrollContainer.new()
	add_child(scroll)
	scroll.position = Vector2(254,85)
	scroll.size = Vector2(1125,646)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body = VBoxContainer.new()
	scroll.add_child(body)
	body.custom_minimum_size.x = 1090
	body.add_theme_constant_override("separation",10)
	footer = words(self,"",1330,GOLD,17)
	footer.position = Vector2(32,750)
	hide()


func open(state: Colony, tab: String, site := -1) -> void:
	town = state
	sim = town.civic
	d = sim.d
	book = sim.book
	page = tab
	selection = site
	pending = ""
	pick = ""
	warning = ""
	show()
	refresh(true)


func _pressed(action: String, value: String, i: int) -> void:
	if action=="name":
		value = name_edit.text
	warning = ""
	if action in ["close","build","locate","survey","visit","successor"]:
		leave.emit(action+"|"+value)
		return
	var reset := true
	match action:
		"setting":
			reset = false
			if settings[value] is bool:
				settings[value] = not settings[value]
			else:
				settings[value] = (settings[value]+20)%120
			var config := ConfigFile.new()
			for key in settings:
				config.set_value("local",key,settings[key])
			if config.save("user://colonia-settings.cfg")!=OK:
				warning = "Could not save preferences"
		"census_page": census_page = int(value)
		"tab": page = value
		"section": section = value
		"site":
			selection = i
			page = "Site"
		"pick":
			pick = value
			page = "Choose"
		"good":
			item = value
			page = "Trade"
		"set":
			warning = sim.command(town,pick,value,selection)
			page = "Site"
		_:
			reset = false
			if action in ["convert","demolish","slaughter"] and pending != action+value:
				pending = action+value
				footer.text = "Permanent decision. Click the same button again to confirm."
				footer.add_theme_color_override("font_color",ALERT)
				return
			warning = sim.command(town,action,value,i)
	pending = ""
	refresh(reset)


func row() -> HBoxContainer:
	var r := HBoxContainer.new()
	body.add_child(r)
	r.add_theme_constant_override("separation",10)
	return r


func head(value: String, detail := "") -> void:
	words(body,value,1070,GOLD,24,true)
	if detail:
		words(body,detail,1070,MUTED,16)


func line(value: String, tint := IVORY) -> void:
	words(body,value,1070,tint)


func refresh(reset := false) -> void:
	var previous := get_viewport().gui_get_focus_owner()
	var focus_text: String = previous.text if previous is Button else ""
	var offset := scroll.scroll_vertical
	for parent in [body,menu]:
		for child in parent.get_children():
			parent.remove_child(child)
			child.queue_free()
	for tab in ["Charter"] if town.ready_to_found() else TABS:
		btn(menu,tab,"tab",tab,-1,202,tab==page or tab=="Sites" and page in ["Site","Choose"]).custom_minimum_size.y = 50
	top.text = "Founding charter    /    Options apply to this settlement" if town.ready_to_found() else (
		"%s     /     Year %d   •   Day %d     /     %s      /      %d free     /     %d wealth     /     %d treasury" % [
			town.rules.name,town.year,town.day(),d.weather,town.free_workers(),d.wealth,d.purse])
	footer.add_theme_color_override("font_color",ALERT if warning else GOLD)
	footer.text = warning if warning else "Clock paused    /    Scroll for more orders    /    C or Esc to return"
	match page:
		"Charter": charter()
		"Overview": overview()
		"Build": plans()
		"Sites": sites()
		"Site": inspect()
		"Households": households()
		"Trade": trade()
		"Supplies","Choose": supplies()
		"Government": government()
		"Province": province()
		"Defense": defense()
		"Record": records()
	if reset:
		scroll.scroll_vertical = 0
	else:
		scroll.set_deferred("scroll_vertical",offset)
		if focus_text and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			for child in body.find_children("*","Button",true,false):
				if child.text==focus_text:
					child.grab_focus()
					break


func charter() -> void:
	head("The terms of settlement","Select a value to cycle through options. Difficulty and camp location remain on the coast screen.")
	var r: HBoxContainer
	var n := 0
	for key in book.options:
		if n%3==0:
			r = row()
		btn(r,"%s    ·    %s" % [str(key).capitalize(),str(d.options[key])],"option",key,-1,350)
		n += 1
	r = row()
	btn(r,"Shuffle outcrops    ·    %d" % d.map_seed,"shuffle","",-1,322)
	name_box(r)
	if d.options.mission=="Pacification" and d.options.camps==0 and d.options.rivals=="None":
		line("Peaceful mandate. Sign two district road pacts to win.",TEAL)
	if d.options.start in ["Autumn","Winter"]:
		line("The normal harvest has ended. Winter starts with the levy closed. Secure food for spring.",ALERT)
	head("Origins and geography")
	line("Etruscans work more iron and wood at the cost of herd yield. Sabines favor crops. Mariners replenish shoals faster. Latins have no production modifier.",MUTED)
	line("Valleys have abundant groundwater. Highlands are sandy and wooded. A late start leaves less time for the first levy. Choose Open for an endless mandate.",MUTED)


func name_box(r: Control) -> void:
	name_edit = LineEdit.new()
	r.add_child(name_edit)
	name_edit.custom_minimum_size = Vector2(272,40)
	name_edit.max_length = 18
	name_edit.text = d.title
	name_edit.text_submitted.connect(func(text): _pressed("name",text,-1))
	btn(r,"Name colony","name","",-1,170)


func overview() -> void:
	var mission: String = d.options.mission
	var goal: String = {"Prosperity":"Reach 24 prosperity, 36 culture and 60 favor together.",
		"Dominion":"Supply three settlements on working routes for six consecutive days.  %d / 6" % town.frontier.data.fed,
		"Pacification":"Sign two road pacts with surveyed districts." if d.options.camps==0 and d.options.rivals=="None" else "Remove every camp. Befriend or displace all rivals.",
		"Monument":"Maintain a triumphal arch and its chosen rating for twelve days.",
		"Open":"Govern without a final victory condition."}[mission]
	head("Mandate    /    "+mission,goal if not d.victory else "Achieved    •    "+d.victory+"    /    Free play continues")
	line("Prosperity   %d      •      Culture   %d      •      Peace   %d      •      Favor   %d      •      Reputation   %d      •      Score   %d" % [d.prosperity,d.culture,d.peace,d.favor,d.reputation,d.score],TEAL)
	line("%d families    /    %d beds    /    %d committed    /    %d ill    /    %d injured    /    %d%% approval    /    %d hope" % [town.rules.households,town.housing(),sim.locked(town)+town.frontier.committed(),d.sick,d.wounds,d.approval,d.hope])
	var shortfall: int = sim.supper(town,false)
	line("Food in stores   %d     /     Can eat now   %d of %d     /     Current stocks, diets and roads" % [town.provisions(),d.families.size()-shortfall,d.families.size()],ALERT if shortfall else TEAL)
	assembly()
	var next: Array = sim.request()
	head("Dispatches from Rome","Extra requests are independent of the annual grain levy. Each delivery earns six wealth, three influence and eight favor.")
	var r := row()
	btn(r,"Fulfilled" if d.fulfilled else "Send %d %s" % [next[1],next[0]],"request")
	words(r,"Due at dusk on day %d     /     Patience used   %d     /     Influence   %d" % [ceili(town.day()/12.0)*12,d.patience,d.influence],840)
	head("Magistrate’s brief")
	if town.housing() < town.rules.households:
		line("Build courtyards along the supply roads. Families without a home lose goodwill after day 12.")
	if not town.owns("market") or not town.owns("well"):
		line("For the first promotion, place a well and a macellum. Link the stall to the yard, or hire a granary porter to gather two food groups.")
	if town.delivered>=town.rules.requisition:
		line("Your charter pays for one public work. Develop a port or guild, establish a curia and invest your tithe in a second settlement.",TEAL)
	if d.options.raids!="Off":
		line("Expected raid in %d days    /    Defense %d against %d    /    %s" % [maxi(0,d.raid-sim.date(town)),sim.strength(town),sim.threat(town),d.enemy],ALERT if sim.strength(town)<sim.threat(town) else TEAL)
	line("Use Sites for a field rotation, workshop bill or supply route. Select a house to see exactly what that street lacks.",MUTED)
	r = row()
	for tab in ["Build","Sites","Supplies","Government"]:
		btn(r,tab,"tab",tab)
	btn(r,"Visit streets","visit")
	if d.crisis:
		line("Danger at the ruins. Dispatch a free crew from Province before the water is fouled.",ALERT)
	var damage: int = town.sites.filter(func(lot):return lot.damage>0).size()
	if damage or d.refuse>=10 or d.taint:
		line("Damaged sites  %d     /     Refuse  %d     /     Pollution  %d     /     Check Sites, hire vigiles or flush a reservoir." % [damage,d.refuse,d.taint],ALERT)
	if d.victory:
		btn(row(),"Found successor  •  carry the legacy","successor","",-1,360)


func assembly() -> void:
	var f: Dictionary = town.frontier.data
	if town.delivered>=town.rules.requisition and f.year!=town.year:
		head("The assembly awaits your choice","One obligation for this year, independent of public works. Success earns ten favor and four knowledge.")
		var r := row()
		btn(r,"Port   ·   Last sailing","oath","Port",-1,334)
		btn(r,"Road   ·   Guard a pact","oath","Road",-1,334)
		btn(r,"Civic   ·   Supply water","oath","Civic",-1,334)
		line("Port requires 12 wine and 48 bread. Road requires six days guarding a signed pact. Civic requires six days of water for twelve housed families.",MUTED)
	elif f.year==town.year and f.won:
		line(f.last,TEAL)
	elif f.year==town.year and f.pledge=="Port":
		head("The last sailing","Supply a twelve-family ridge for four days. Wine leaves on day three. Day two closes the gate. A quay worker can bring water back with a wine load. Stage eight jars or more with no shortages.")
		if f.sailing:
			line(f.sailing.log if f.sailing.log else "Convoy leaves at dawn",TEAL)
			line("Shipped %d / 12    ·    Ridge water %d    ·    Missed meals %d    ·    Unserved water %d" % [f.sailing.shipped,f.sailing.water,f.sailing.missed,f.sailing.dry])
		else:
			var stock := "Build a trading harbor first"
			if town.owns("port"):
				var port: Dictionary = town.sites[town.index_of("port")]
				stock = "Harbor    %d / 12 wine    ·    %d / 48 bread    ·    %d water in reserve" % [port.wine,port.bread,d.water]
			line(stock,TEAL)
			line("Porters keep two days of bread in town. Each convoy needs one driver. Extra water and a second family help fill the ship.",MUTED)
			var r := row()
			for plan in ["Bread","Wine","Bread + Crew","Wine + Crew"]:
				btn(r,plan+" first" if not "+" in plan else plan,"sailing",plan,-1,242)
	elif f.year==town.year:
		var task := "Sign a road pact in Province and rally six defense at a connected post" if f.pledge=="Road" else "Serve twelve housed families with wells or fountains"
		head("%s obligation    /    %d of 6 days" % [f.pledge,f.progress],task)
	if town.provisions()<town.rules.households*4 and f.relief!=town.year:
		btn(row(),"Borrow three days of bread    ·    12 wealth next spring","relief","",-1,584)
	if f.survivors:
		btn(row(),"Sponsor dependents of %s    ·    6 bread and a bed" % f.survivors[0].name,"companion","",-1,584)
	if f.missed:
		var r := row()
		words(r,"Last supper    /    %d missed meals" % f.missed,466,ALERT)
		if f.first_missed>=0:
			btn(r,"Find first missed home","locate",str(f.first_missed),-1,264)
		else:
			words(r,"First shortage at camp",300,MUTED)


func plans() -> void:
	head("Extend the colony","Choose a plan, then click beside a road. The main toolbar holds the founding buildings and the three charter projects.")
	var r := row()
	for key in SECTIONS:
		btn(r,key,"section",key,-1,259,section==key)
	if section=="Land":
		btn(row(),"Survey a field   ·   3–10 corners","build","parcel",-1,385)
	if section=="Streets":
		r = row()
		btn(r,"Curved street","build","vicus",-1,248,false,"Choose a road, a destination and a bend toward the homes.")
		btn(r,"Plan housing row","build","frontage",-1,258,false,"Choose first and last house centers along a road.")
		btn(r,"Dig water channel","build","canal",-1,258,false,"Start near a reservoir. Spend a tool and one plank per 40 m. Roads bridge the water.")
		btn(r,"Road snap    ·    "+("On" if d.snap else "Off"),"snap","",-1,258)
	var grid := GridContainer.new()
	body.add_child(grid)
	grid.columns = 3
	grid.add_theme_constant_override("h_separation",12)
	grid.add_theme_constant_override("v_separation",12)
	for kind in book.buildings:
		var spec: Dictionary = book.buildings[kind]
		if spec.section!=section:
			continue
		var box := VBoxContainer.new()
		grid.add_child(box)
		btn(box,"%s    ·    %d wood" % [spec.name,spec.wood],"build",kind,-1,348,false,spec.description)
		words(box,spec.description,348,MUTED,15)


func sites() -> void:
	head("Streets and workplaces","Select a site to change orders. The route button returns to the building on the coast.")
	for i in town.sites.size():
		var lot: Dictionary = town.sites[i]
		if lot.kind=="ruin":
			continue
		var r := row()
		btn(r,"#%d    %s" % [i+1,town.definitions[lot.kind].name],"site","",i,245)
		words(r,town.status(i),460,ALERT if lot.damage or lot.reason else IVORY)
		words(r,"%d staff" % lot.staff if town.definitions[lot.kind].has("staff") else "",125,MUTED)
		btn(r,"Locate","locate",str(i),-1,170)


func households() -> void:
	head("The census","Call up a worker to leave one job for the spear levy. Stand down returns the family to the labor pool.")
	line("Educated   %d     /     Children   %d     /     Unburied   %d     /     Refuse   %d     /     New family   %d of 6" % [d.educated,d.children.size(),d.dead,d.refuse,d.growth],TEAL)
	var pages := ceili(d.families.size()/12.0)
	census_page = clampi(census_page,0,maxi(0,pages-1))
	if pages>1:
		var controls := row()
		btn(controls,"Previous","census_page",str(census_page-1))
		words(controls,"Page %d of %d" % [census_page+1,pages],196,TEAL)
		btn(controls,"Next","census_page",str(census_page+1))
	for family in d.families.slice(census_page*12,census_page*12+12):
		var r := row()
		words(r,"%s\nAge %d" % [family.name,family.age],132)
		words(r,"%s\n%s" % [family.skill,family.likes],149,MUTED)
		words(r,"Mood %d" % family.mood,90)
		var help: String = "Partner  ·  "+family.members[1].duty
		var roles := PackedStringArray()
		for member in family.members:
			roles.append("%s (%d)   ·   %s" % [member.role,member.age,member.duty])
		btn(r,help,"partner",str(family.id),-1,181,false,"\n".join(roles)+"\nToggle help at harvest instead of the garden.")
		if family.home>=0:
			btn(r,"Home  #%d" % [family.home+1],"site","",family.home,154)
		else:
			words(r,"Camp",154,ALERT)
		if family.id in town.frontier.convoy():
			words(r,"Convoy  ·  "+family.members[0].duty,245,GOLD)
		elif family.job == Colony.Levy.SERVICE:
			words(r,"Serving in the levy",245,GOLD)
		elif family.job>=0:
			btn(r,"%s   #%d" % [town.definitions[town.sites[family.job].kind].name,family.job+1],"site","",family.job,196)
			if town.sites[family.job].kind!="house":
				btn(r,"Call up","enlist",str(family.id),-1,112,false,"Release one shift and issue a spear and shield. Stand down returns the family to the labor pool.")
		else:
			btn(r,"Levy spears","enlist",str(family.id),-1,218,false,"Call this household with a spear and shield from the yard.")


func site_button(r: Control, key: String, title: String, value := "", width := 204) -> void:
	btn(r,title,key,value,selection,width)


func inspect() -> void:
	var i := selection
	var lot: Dictionary = town.sites[i]
	var spec: Dictionary = town.definitions[lot.kind]
	var r := row()
	words(r,"#%d    %s    /    %s" % [i+1,spec.name,town.status(i)],700,GOLD,21,true)
	btn(r,"Locate","locate",str(i),-1,164)
	btn(r,"All sites","tab","Sites",-1,164)
	line(spec.description,MUTED)
	if not lot.built:
		site_button(row(),"priority","Clear priority" if town.priority==i else "Build first")
		return
	var stock := []
	for key in book.prices.keys()+["logs","wood"]:
		if lot[key] and (key!="wood" or lot.kind=="yard"):
			stock.append("%d %s" % [lot[key],key])
	line("Here    /    "+("No goods" if not stock else "     ".join(stock)),TEAL)
	if lot.has("parcel"):
		line("Surveyed area   ·   %d m²    /    Permanent street entrance" % Colony.Vicus.area(lot.parcel))
	for job in town.porters:
		if i in [job.source,job.to]:
			var eta := "Road cut" if town.network.route(job.source,job.to).is_empty() else "%d ticks left" % ceili((Roads.length(job.path)-job.distance)/Colony.Logistics.SPEED)
			line("%s    /    %d %s   ·   #%d → #%d   ·   %s" % [job.reason,job.amount,job.item,job.source+1,job.to+1,eta],TEAL)
	if lot.damage:
		site_button(row(),"repair","Repair    ·    1 tool or 3 wood + builder","",374)
	if spec.has("staff"):
		r = row()
		words(r,"Staff   %d / %d    •    Absent   %d" % [lot.staff,spec.staff,lot.offline],270)
		site_button(r,"staff","Release","-1",133)
		site_button(r,"staff","Assign","1",133)
		site_button(r,"post","First assignment" if d.post!=i else "Clear first assignment")
		site_button(r,"radius","Fetch   ·   %d m" % lot.radius)
		r = row()
		words(r,"Seasonal staff",174,MUTED)
		for s in 4:
			site_button(r,"schedule",Colony.SEASONS[s]+"    "+("Keep" if lot.schedule[s]<0 else str(lot.schedule[s])),str(s),202)
	if lot.kind in ["curia","legion"]:
		r = row()
		site_button(r,"train","Order pending" if lot.dispatch_day else ("Sponsor family" if lot.kind=="curia" else "Train guard"))
		words(r,"Three days    /    "+("10 bread and a vacancy" if lot.kind=="curia" else "4 bread, sword and shield. One treasury upkeep every fourth day."),820,MUTED)
	if lot.kind in sim.SERVICES and lot.kind not in ["tavern","market"]:
		line("Range   %d m    /    %d served of %d    /    %s" % [sim.SERVICES[lot.kind]+20*(lot.tier-1),lot.visits,lot.use,"Last stop  #%d" % [lot.patrol+1] if lot.patrol>=0 else "No service route"],MUTED)
	match lot.kind:
		"house":
			head("Level %d    /    %d residents    /    Appeal %d" % [lot.tier,lot.occupants,lot.appeal])
			line("Services    •    "+(", ".join(lot.reach) if lot.reach else "None")+"      /      Foods    •    "+(", ".join(lot.groups) if lot.groups else "No stall coverage"))
			if "market" in lot.reach:
				site_button_link(row(),lot.vendor)
			elif "market" in lot.missing:
				var candidates: Array = sim.near(town,i,sim.ids("market"),140)
				if candidates:
					site_button_link(row(),candidates.front())
				else:
					line("No market within walking distance. Check the road connection.",ALERT)
			line("Current gaps    /    "+(", ".join(lot.missing) if lot.missing else "None"),ALERT if lot.missing else TEAL)
			if lot.tier<4:
				var next: Array = sim.requirements(town,i,lot.tier+1)
				line("For promotion    /    "+(", ".join(next) if next else "Services ready"),MUTED)
			if lot.specialty=="" and lot.tier<4:
				r = row()
				site_button(r,"expand","Extra bed   ·   2 planks")
				words(r,"Yard    /    %s     •     Changing costs %d wealth" % [lot.yard_type,4 if lot.extra else 2],650)
				for n in book.backyards.size():
					if n%6==0:
						r = row()
					site_button(r,"plant",book.backyards[n],book.backyards[n],168)
				head("Permanent trades","Level II or III only. All residents leave ordinary employment. Estate doubles backyard output.")
				var trades: Array = ["estate"]+book.recipes.keys()
				for n in trades.size():
					if n%5==0:
						r = row()
					site_button(r,"convert",str(trades[n]).capitalize(),trades[n])
			elif lot.specialty:
				line("Dedicated   /   "+lot.specialty)
		"farm":
			head("Three-year rotation    /    %d%% soil rating    /    %d maximum" % [sim.fertility(town,lot),sim.harvest_limit(town,lot)],"Cut days 13–18. Late salvage declines through day 27 and sacrifices autumn sowing. Rest fields with clover or fallow for recovery and summer compost.")
			r = row()
			for offset in 3:
				var index := (town.year-1+offset)%3
				site_button(r,"rotation","Year %d   ·   %s" % [town.year+offset,lot.rotation[index]],str(index),266)
			line("Soil   %d     •     Weeds   %d     •     Blight   %d     •     Fertilized   %d years     •     Sheaves   %d" % [lot.soil,lot.weeds,lot.blight,lot.fertilized,lot.sheaves])
			r = row()
			site_button(r,"mix","Sand   ·   %d%%" % lot.sand)
			site_button(r,"salvage","Salvage late" if lot.mode else "Sow next crop")
			policy(r,"draft")
			policy(r,"seed")
		"market","granary","store","exchange","tavern":
			line("Trips or residents served    %d     /     Capacity    %d     /     Waiting    %d     /     %s" % [lot.visits,lot.use if lot.kind in ["market","tavern"] else lot.tier*lot.workforce,lot.queue,lot.trace])
			r = row()
			if lot.kind=="market":
				site_button(r,"link","Supplier   ·   "+("Nearest" if lot.link<0 else "#%d" % [lot.link+1]))
				btn(r,"Exclude   ·   "+lot.exclude,"pick","exclude")
			if lot.kind in ["market","tavern"]:
				site_button(r,"buffer","Buffer   ·   %d" % lot.buffer)
			else:
				btn(r,"Accept   ·   "+lot.filter,"pick","filter")
		"pasture":
			line("Adults   %d     /     Young   %d     /     Capacity   %d     /     Feed   %d" % [lot.herd,lot.young,lot.tier*4,town.total("feed")])
			r = row()
			site_button(r,"mode","Sheep" if lot.mode else "Cattle")
			site_button(r,"order","Order   ·   6 wealth","herd")
			site_button(r,"slaughter","Slaughter one")
		"stable","yard":
			line("Oxen  %d    /    Horses  %d    /    Mules  %d    /    Pending  %d    /    Spaces  %d" % [d.ox,d.horses,d.mules,d.orders.size(),2+4*sim.staffed(town,"stable")])
			r = row()
			policy(r,"draft")
			for a in ["ox","horses","mules"]:
				site_button(r,"order","Order %s   ·   6" % a,a)
		"reservoir":
			line("Water   %d     /     Pollution   %d     /     A closed sluice stores rain. Flush to clear dirty water." % [d.water,d.taint])
			r = row()
			site_button(r,"mode",["Open","Hold","Flush"][lot.mode])
			site_button(r,"automatic","Automatic" if lot.automatic else "Manual")
		"arch": site_button(row(),"gate","Open gate" if lot.closed else "Close gate")
		"grove":
			r = row()
			site_button(r,"mode",["Gather","Hunt","Replant"][lot.mode])
			site_button(r,"floor","Hunt floor   ·   %d" % lot.floor)
		"mine","quarry","fishery","forester","pit":
			line("Local reserves   %s    /    Produced today   %d" % ["Deep" if lot.deep else str(lot.stock),lot.output_today])
			r = row()
			site_button(r,"limit","Target   ·   "+str(lot.limit if lot.limit else "Open"))
			if lot.kind in ["mine","quarry"]:
				site_button(r,"deep","Deep shaft   ·   gear + mechanism","",336)
	if sim.recipes(lot):
		var recipe: Dictionary = sim.recipes(lot)[lot.mode]
		var costs := []
		for key in recipe.inputs:
			costs.append("%d %s" % [recipe.inputs[key],key])
		head("Workshop bill",", ".join(costs)+"    →    %d %s per batch     /     %s" % [recipe.count,recipe.good,"Water power" if lot.powered else "Hand power"])
		r = row()
		site_button(r,"mode","Make   ·   "+recipe.good)
		site_button(r,"batch","Batches   ·   "+("Repeat" if lot.batch<0 else str(lot.batch)))
		site_button(r,"limit","Target   ·   "+str(lot.limit if lot.limit else "Open"))
		site_button(r,"reserve","Keep inputs   ·   %d" % lot.reserve)
		site_button(r,"shift",lot.shift+" shift")
		r = row()
		site_button(r,"destination","Send to   ·   "+lot.destination)
		site_button(r,"machine","Powered gears installed" if lot.machine else "Fit gear + mechanism","",256)
		words(r,"Extended shifts cause injuries. Maintenance uses tools.",556,MUTED,15)
	r = row()
	if lot.kind in sim.SERVICES or lot.kind in ["pasture","wall","house","store","granary","exchange","reservoir"]:
		var cost := "%d planks" % [2*lot.tier]+(" + 2 tiles + mortar" if lot.tier>=2 else "")
		site_button(r,"upgrade","Upgrade   ·   "+cost,"",424)
	if lot.kind in ["tower","wall","legion","yard","port","arch"]:
		site_button(r,"rally","Clear rally" if d.rally==i else "Rally soldiers here")
	if i>=town.rules.sites.size() and lot.kind not in town.WORKS:
		site_button(r,"demolish","Demolish   ·   half timber","",245)


func site_button_link(r: Control, vendor: int) -> void:
	var provider: Dictionary = town.sites[vendor]
	btn(r,"Stall   #%d" % [vendor+1],"site","",vendor)
	words(r,"%s    /    %d of %d served    /    %s" % [provider.trace,provider.visits,provider.use,provider.reason if provider.reason else town.status(vendor)],820,MUTED)


func supplies() -> void:
	var picker := page=="Choose"
	head("Storage orders" if picker else "Stock and commitments","Pick a good." if picker else "Total on site   /   free after cart reservations and grain seed. Select goods for trade orders.")
	var r := row()
	if picker:
		btn(r,"Clear filter","set","None" if pick=="exclude" else "All")
		btn(r,"Back","site","",selection)
	else:
		btn(r,"Oats   ·   "+("Edible" if d.eat_oats else "Feed only"),"oats")
		words(r,"Heat   %d days for all homes     /     %d spoiled this year     /     Water   %d" % [floori(town.total("firewood")*2.0/town.rules.households),d.ledger.get("spoilage",0),d.water],780,MUTED)
	var keys: Array = book.food.keys() if picker and pick=="exclude" else book.prices.keys()
	keys.sort()
	var grid := GridContainer.new()
	body.add_child(grid)
	grid.columns = 5
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",8)
	for key in keys:
		var total := town.total(key)
		btn(grid,"%s    %d / %d" % [str(key).capitalize(),total,sim.available(town,key)],"set" if picker else "good",key,-1,207,total>0)


func trade() -> void:
	head("The emporium","Staff an emporium. Casual merchants arrive every six days, dedicated merchants every two. Sell processed goods. A route is essential for expensive exports.")
	var r := row()
	btn(r,"Choose goods","tab","Supplies")
	words(r,"%s    /    %d free    /    Buy %d including tariff    /    Sell %s" % [item.capitalize(),sim.available(town,item),sim.price(item,true),"local only" if item in book.raw else str(sim.price(item))],790,TEAL)
	var rule: Dictionary = d.trade.get(item,{"mode":"Off","target":6})
	r = row()
	btn(r,rule.mode,"trade",item)
	btn(r,"Target   ·   %d" % rule.target,"target",item)
	btn(r,"Dedicated route" if item in d.routes else "Buy route   ·   %d wealth" % mini(20,5+2*d.routes.size()),"route",item,-1,264)
	head("Standing orders","Imports fill to the target. Exports protect that amount. Saturated goods recover one price step every six days.")
	for key in d.trade:
		var order: Dictionary = d.trade[key]
		r = row()
		btn(r,str(key).capitalize(),"good",key)
		words(r,"%s    /    target %d    /    free %d    /    price pressure %d    /    %s" % [order.mode,order.target,sim.available(town,key),d.prices.get(key,0),"Dedicated" if key in d.routes else "Passing"],790)


func policy(r: Control, key: String) -> void:
	btn(r,"%s   ·   %s" % [key.capitalize(),str(d[key])],"policy",key)


func government() -> void:
	head("Civic policy","Protect a service from worker absences. Tax each fourth day through staffed curias. Higher wages cost two wealth. Soup stretches meals at a cost to approval.")
	var r := row()
	for key in ["priority","tax","wages","rations","treatment"]:
		policy(r,key)
	r = row()
	policy(r,"heat")
	btn(r,"Tithe   ·   6 bread","tithe")
	btn(r,"Pledge 70% approval","promise")
	words(r,"Stress   %d / 5    •    %s" % [d.stress,"Pledge due in %d days" % [d.promised-sim.date(town)] if d.promised else "Pledges last five days"],400,MUTED)
	r = row()
	policy(r,"schooling")
	policy(r,"restriction")
	words(r,"Reserve a food group for level III and IV homes only.",624,MUTED,16)
	if d.petition:
		r = row()
		words(r,"Two families seek asylum. They will need food tonight.",520)
		for action in ["Accept","Refuse"]:
			btn(r,action,"petition",action)
	head("Rank %d    /    Privilege    •    %s" % [d.rank,d.edict],"At rank II with one reputation, choose a permanent bonus. Faster milling, extra batches with a guild or better foreign sales.")
	r = row()
	for choice in ["Milling","Crafts","Markets"]:
		btn(r,choice,"edict",choice,-1,214,d.edict==choice)
	head("Festivals and learning","A celebration costs six wealth. Mercury brings income, Mars reinforces defenses. Each study costs eight knowledge, with eight occupied beds.")
	r = row()
	for god in ["Mercury","Mars"]:
		btn(r,"Honor "+god,"festival",god,-1,204,d.blessing==god)
	words(r,"Knowledge   %d    /    Relics   %d    /    Mechanisms   %d" % [d.knowledge,d.relics,d.machinery],590,TEAL)
	r = row()
	btn(r,"Ceres    ·    crops","patron","Ceres",-1,204,d.patron=="Ceres")
	btn(r,"Minerva    ·    study","patron","Minerva",-1,204,d.patron=="Minerva")
	words(r,"Dedicate a recovered relic at a staffed temple.",602,MUTED)
	head("Workshop privileges    /    %d available" % maxi(0,d.reputation-d.guilds.size()),"Each privilege adds one batch to the selected industry. Complete a request for Rome to earn another.")
	for n in book.recipes.size():
		if n%5==0:
			r = row()
		var good: String = book.recipes.keys()[n]
		btn(r,town.definitions[good].name,"guild",good,-1,204,good in d.guilds)
	head("Research")
	for tech in book.research:
		r = row()
		btn(r,tech,"research",tech,-1,206,tech in d.research)
		words(r,book.research[tech],800,MUTED)


func province() -> void:
	head("The coastal districts","Survey the marked areas first. Claim with six influence. Then fund a village for twelve treasury, or pay eight for a work camp costing one per day.")
	line("Influence   %d    /    Free ships   %d    /    Mules   %d    /    Caches   %d" % [d.influence,d.fleet-int(d.escort),d.mules,d.cache],TEAL)
	if d.crisis:
		btn(row(),"Clear ruins   ·   one tool   /   %d days left" % [d.crisis-sim.date(town)],"ruins","",-1,420)
	for n in d.districts.size():
		var region: Dictionary = d.districts[n]
		var known := town.surveyed(Roads.point(region.pos))
		var r := row()
		words(r,"%s   •   %s" % [region.name,region.resource if known else "?"],244)
		words(r,"%s    /    %d food    /    %d stock" % ["Ally" if region.ally else region.owner,region.food,region.stock],304,MUTED)
		if not known:
			btn(r,"Survey here","survey",str(n))
		elif region.owner=="Settled":
			btn(r,"Route    ·    "+region.route,"shipping",str(n))
			btn(r,"Specialized" if region.progress else "Improve   ·   8 + tools","improve",str(n))
		elif region.owner=="Claimed":
			btn(r,"Village","settle",str(n))
			btn(r,"Work camp","demesne",str(n))
		elif not region.ally:
			btn(r,"Claim","claim",str(n))
			if region.owner=="Rival":
				btn(r,"Gift   ·   5 wealth","ally",str(n))
		if known and n not in town.frontier.data.pacts:
			btn(row(),"Sign "+region.name+" road pact   ·   8 bread","pact",str(n),-1,414)
	line("Signed pacts   %d    /    Each district brings six winter rations." % town.frontier.data.pacts.size(),TEAL)
	line("Two gifts secure an ally. Every three days a route exchanges three bread for local output. Hire a charter for three wealth per trip, assign a ship or staff a mule station.",MUTED)
	head("Exploration and shipping","Land expeditions take six days. A free ship halves the journey. Open caches for iron and a relic or send them to Rome using a tool.")
	var r := row()
	btn(r,"Send scouts   ·   4 bread" if not d.expedition else "Scouts away","expedition")
	btn(r,"Open cache","cache","Keep")
	btn(r,"Send to Rome","cache","Rome")
	btn(r,"Ship   ·   4 planks","fleet")


func defense() -> void:
	head("The garrison","Call a specific family from Households. Carts deliver weapons to the yard. Stand down to return gear and labor.")
	line("Attack   %d    /    Defense   %d    /    %s    /    Morale   %d    /    Fatigue   %d    /    Camps   %d" % [sim.strength(town,true),sim.strength(town),"Raids off" if d.options.raids=="Off" else "%s strength %d in %d days" % [d.enemy,sim.threat(town),maxi(0,d.raid-sim.date(town))],d.morale,d.fatigue,d.camps],TEAL)
	var r := row()
	for unit in sim.ARMS:
		btn(r,unit+"   "+str(d.militia.filter(func(m):return m.type==unit).size()),"muster",unit,-1,168,false,", ".join(sim.ARMS[unit]))
	r = row()
	btn(r,"Stand down","release")
	btn(r,"Hire guard   ·   6","guard")
	btn(r,"Dismiss" if d.mercs else "Auxiliaries   ·   4","mercs")
	btn(r,"Leave shelter" if d.shelter else "Shelter two","shelter")
	btn(r,"Release escort" if d.escort else "Fleet escort","escort")
	line("Guards   %d     /     Guards cost one each and auxiliaries cost four every fourth day. Hover a unit to see its equipment." % d.guard,MUTED)
	var yard: Dictionary = town.sites[town.index_of("yard")]
	line("Supply yard    /    %d spears    ·    %d shields    ·    %d swords    ·    %d bows    ·    %d pikes    ·    %d arbalests" % [yard.spears,yard.shields,yard.swords,yard.bows,yard.pikes,yard.arbalests],TEAL)
	for soldier in d.militia:
		line("%s    /    %s    /    %s" % [soldier.family,soldier.type,soldier.armor if soldier.armor else "Unarmored"],IVORY)
	line("Approach   ·   "+town.frontier.data.watch+"    /    "+(town.frontier.data.battle if town.frontier.data.battle else "Face the threatened road before the raid."),TEAL)
	for wounded in town.frontier.data.wounded:
		line("%s recovering until day %d" % [wounded.name,wounded.until],ALERT)
	head("Battle orders","Brace spears against horse. Loose ranks resist arrows. Attack with engines or press forward. Running makes camps easier to reach but tires militia. Volley fire risks friendly wounds.")
	r = row()
	for key in ["stance","line","facing","fire","march"]:
		policy(r,key)
	r = row()
	btn(r,"Raid camp   ·   town loot","clear","wealth",-1,243)
	btn(r,"Raid camp   ·   treasury","clear","purse",-1,243)
	btn(r,"Recruit captive   ·   %d held" % d.captives,"recruit","",-1,254)
	r = row()
	policy(r,"standard")
	words(r,"Rally at a wall, tower, camp or port through Sites.   /   "+("At camp" if d.rally<0 else "Site #%d   •   %d days away" % [d.rally+1,maxi(0,d.arrive-sim.date(town))]),840,MUTED)
	head("Dedicate the triumphal arch","Maintain 36 culture, 100 wealth or 12 defense for twelve days. The arch requires two drivers, four dressed blocks and two mortar.")
	r = row()
	policy(r,"trophy")
	words(r,"Held   %d / 12 days" % d.held,600)


func records() -> void:
	head("Colony and controls","Council always opens with C. Choose a second shortcut and increase the contrast of street labels here.")
	var controls := row()
	name_box(controls)
	btn(controls,"Key   ·   "+d.shortcut,"shortcut")
	btn(controls,"High contrast" if d.accessibility else "Standard labels","accessibility")
	var prefs := row()
	for key in ["ambience","effects","motion","large"]:
		var label := "Large type" if key=="large" else str(key).capitalize()
		var value := ("On" if settings[key] else "Off") if settings[key] is bool else str(settings[key])+"%"
		btn(prefs,label+"   ·   "+value,"setting",key,-1,236)
	line("Honors    /    "+(", ".join(d.honors) if d.honors else "No mandates completed yet"),TEAL)
	head("The annual accounts","Recorded production, losses and transactions. The previous account closes on advancing to spring.")
	for title in ["This year","Last year"]:
		var report: Dictionary = d.ledger if title=="This year" else d.last
		var totals := []
		for key in report:
			if report[key]:
				totals.append("%s  %d" % [str(key).capitalize(),report[key]])
		line(title+"    /    "+("     •     ".join(totals) if totals else "No entries"),TEAL)
	head("Town record")
	for entry in town.logbook:
		line(entry,MUTED)
