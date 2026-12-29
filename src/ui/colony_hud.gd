extends CanvasLayer
## Fixed design coordinates scale with the canvas. Only panels catch pointer input.

signal command(action: String)
const Colony := preload("res://src/sim/colony.gd")
const Council := preload("res://src/ui/council.gd")
var council := Council.new()
var districts: Array[Label] = []
const TOOLS := {"road":"Road", "house":"House", "farm":"Field", "granary":"Granary",
	"mill":"Mill", "oven":"Oven", "remove":"Lift road"}
const INK := Color("182428f5")
const GOLD := Color("efc986")
const BONE := Color("fff5db")
const FAINT := Color("c1cbc5")
const LINE := Color("ae925e")
const MOSS := Color("b4deac")
const RUST := Color("ffae89")
const INDUSTRY := {"survey":"Survey", "fishery":"Fishing", "forester":"Woodcutters", "quarry":"Quarry", "mine":"Mine", "smith":"Smith"}
const GUIDE := """Plan a field, granary, mill and oven beside roads. Add one house per two families. Free families build. Assign drivers at the yard. Keep four harvesters in each field on days 13–18. Every family eats one ration at dusk. Fish count as food.

Fishing wharves need the sandy strip and road access. Try a field and wharf early on Frontier. Woodcutters replenish timber. Press M for the region and Survey an unknown outcrop with a free family. Use a quarry for stone or a mine for gold, copper or tin.

Smiths use one copper and one tin to forge a bronze tool. Carts deliver finished goods to the yard. Deliver the levy by day 36 to earn one charter. Hover over each public work for its costs and benefits. Keep 12 grain for spring.

C opens Council. V visits the streets. Space pauses. WASD pans. Q and E orbit. Wheel or pinch to zoom. Esc cancels. Tab hides the interface. F5 saves and F9 loads."""
var start_panel: Panel
var start_bar: Panel
var overview: Panel
var map_open := false
var play_panels: Array[Panel] = []
var deposits: Array[Label] = []
var serif := SystemFont.new()
var buttons := {}
var labels := {}
var render_width := 1600
var inspector: Panel
var message: Panel
var sheet: ColorRect
var guide: Panel
var report: Panel
var new_game: Panel
var announcement := ""
var expire := 0
var modal := ""
var selected_cart := -1
var tags: Array[Label] = []


func _skin(color: Color, line: Color, shadow := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(4)
	style.set_border_width_all(1)
	style.border_color = line
	style.shadow_size = shadow
	style.shadow_color = Color("0e131960")
	style.shadow_offset = Vector2(0,shadow*0.35)
	return style


func _anchor(control: Control, rect: Rect2, anchor: Vector2) -> void:
	control.anchor_left = anchor.x
	control.anchor_right = anchor.x
	control.anchor_top = anchor.y
	control.anchor_bottom = anchor.y
	control.position = rect.position + control.get_parent_area_size()*anchor
	control.size = rect.size


func _panel(parent: Node, rect: Rect2, anchor := Vector2.ZERO) -> Panel:
	var panel := Panel.new()
	parent.add_child(panel)
	_anchor(panel,rect,anchor)
	panel.add_theme_stylebox_override("panel",_skin(INK,LINE,7))
	return panel


func _label(parent: Node, key: String, rect: Rect2, value: String, tint := BONE,
		font_size := 17, title := false, centered := false) -> Label:
	var label := Label.new()
	parent.add_child(label)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color",tint)
	label.add_theme_font_size_override("font_size",font_size)
	if title:
		label.add_theme_font_override("font",serif)
	if centered:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = rect.position
	label.size = rect.size
	label.text = value
	if key != "":
		labels[key] = label
	return label


func _button(parent: Node, key: String, rect: Rect2, value: String, hint := "") -> Button:
	var b := Button.new()
	parent.add_child(b)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.position = rect.position
	b.size = rect.size
	b.text = value
	b.tooltip_text = hint
	b.add_theme_font_size_override("font_size",16)
	b.add_theme_color_override("font_color",BONE)
	b.add_theme_color_override("font_hover_color",GOLD)
	b.add_theme_color_override("font_pressed_color",BONE)
	b.add_theme_stylebox_override("normal",_skin(Color("283638"), Color("4a5650")))
	b.add_theme_stylebox_override("hover",_skin(Color("3e4947"),LINE))
	b.add_theme_stylebox_override("pressed",_skin(Color("88442c"),GOLD))
	b.pressed.connect(func(): command.emit(key))
	buttons[key] = b
	return b


func _ready() -> void:
	serif.font_names = PackedStringArray(["Georgia","Palatino","Times New Roman","DejaVu Serif"])
	var header := _panel(self,Rect2(22,20,294,75))
	_label(header,"name",Rect2(18,5,260,38),"",BONE,27,true)
	_label(header,"date",Rect2(19,42,255,23),"",GOLD,16)
	var stocks := _panel(self,Rect2(-420,20,840,75),Vector2(0.5,0))
	var fields := ["Builders", "Drivers", "Timber", "Grain", "Flour", "Bread", "Food days"]
	for i in fields.size():
		_label(stocks,"",Rect2(i*120,9,120,24),fields[i],FAINT,15,false,true)
		_label(stocks,fields[i],Rect2(i*120,32,120,33),"",BONE,23,true,true)
		if i > 0:
			var line := ColorRect.new()
			line.color = Color("665c45")
			stocks.add_child(line)
			line.position = Vector2(i*120,15)
			line.size = Vector2(1,45)
	var clock := _panel(self,Rect2(-343,20,321,75),Vector2(1,0))
	_label(clock,"clock",Rect2(8,5,305,25),"",GOLD,15,false,true)
	for i in 4:
		var action: String = ["pause","1","3","12"][i]
		var button := _button(clock, action,Rect2(10+76*i,33,72,32),["Pause","1×","3×","12×"][i])
		button.toggle_mode = true
	var goals := _panel(self,Rect2(22,112,294,236))
	_label(goals,"title",Rect2(18,9,260,35),"First winter",GOLD,22,true)
	_label(goals,"goal",Rect2(18,51,260,54),"",BONE,16).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label(goals,"housing",Rect2(18,108,260,22),"",FAINT,16)
	_label(goals,"seed",Rect2(18,133,260,22),"",FAINT,16)
	_label(goals,"levy",Rect2(18,158,260,22),"",FAINT,16)
	_button(goals,"ship",Rect2(16,190,262,34),"Authorize grain levy","Dispatch only surplus grain. Carts already on the road will finish.")
	var tools := _panel(self,Rect2(-384,-106,768,86),Vector2(0.5,1))
	for i in TOOLS.size():
		var action: String = TOOLS.keys()[i]
		var tool := _button(tools,action,Rect2(10+i*107,9,104,68),"")
		tool.toggle_mode = true
		tool.draw.connect(_glyph.bind(tool,action))
		_label(tool,"",Rect2(0,36,104,26),TOOLS[action],BONE,16,false,true)
	var extras := _panel(self,Rect2(-301,-139,279,53),Vector2.ONE)
	_button(extras,"undo",Rect2(9,8,125,37),"Undo plan","Undo the last unsupplied site · U")
	_button(extras,"names",Rect2(139,8,131,37),"Site names","Show site names · L").toggle_mode = true
	var menu := _panel(self,Rect2(-301,-77,279,57),Vector2.ONE)
	_button(menu,"save",Rect2(9,10,76,37),"Save","F5")
	_button(menu,"load",Rect2(90,10,76,37),"Load","F9")
	_button(menu,"help",Rect2(171,10,99,37),"Guide","Controls, graphics and restart")
	var journal := _panel(self,Rect2(22,-106,322,86),Vector2(0,1))
	_label(journal,"",Rect2(15,7,280,20),"TOWN RECORD",GOLD,13)
	_label(journal,"note",Rect2(15,28,290,48),"",BONE,15).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message = _panel(self,Rect2(-345,-221,690,43),Vector2(0.5,1))
	message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label(message,"hint",Rect2(8,3,674,36),"",GOLD,17,false,true)
	var office := _panel(self,Rect2(22,606,294,105))
	_button(office,"council",Rect2(12,10,270,38),"Council & construction     C")
	_label(office,"city",Rect2(14,51,268,48),"",MOSS,15)
	_make_inspector()
	_make_industry()
	for child in get_children():
		if child is Panel and child != message:
			play_panels.append(child)
	_make_founding()
	overview = _panel(self,Rect2(-405,15,810,52),Vector2(0.5,0))
	_label(overview,"region",Rect2(9,3,792,45),"",GOLD,17,false,true)
	overview.hide()
	_make_dialogs()


func _make_founding() -> void:
	start_panel = _panel(self,Rect2(32,34,386,442))
	_label(start_panel,"",Rect2(25,19,330,24),"I M P E R I U M    /    R O M E",GOLD,14)
	_label(start_panel,"",Rect2(24,50,350,50),"Choose your shore",BONE,33,true)
	_label(start_panel,"survey_detail",Rect2(25,108,337,65),"Scout the coast, then click open land to mark your camp. You can move the stake until you settle.",FAINT,16).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label(start_panel,"",Rect2(25,189,334,20),"EXPLORE",GOLD,13)
	for i in 3:
		_button(start_panel,["bay","forest","ridge"][i],Rect2(24+i*114,218,108,40),["The bay","Pinewood","Uplands"][i])
	_label(start_panel,"",Rect2(25,278,340,48),"WASD to move    /    Q and E to orbit\nWheel to zoom    /    M for the region",FAINT,16)
	_button(start_panel,"restore",Rect2(25,334,336,38),"Load saved town")
	_button(start_panel,"charter",Rect2(25,383,336,38),"Founding options    ·    C")
	start_bar = _panel(self,Rect2(-479,-144,958,118),Vector2(0.5,1))
	for i in 3:
		var mode: String = ["Settler","Magistrate","Frontier"][i]
		_button(start_bar,mode,Rect2(20+i*160,17,152,41),mode).toggle_mode = true
	_label(start_bar,"terms",Rect2(21,66,668,33),"",FAINT,16)
	_button(start_bar,"settle",Rect2(700,22,237,73),"Found colony")
	_label(start_bar,"stake",Rect2(504,20,185,38),"",GOLD,15,false,true)


func founding(state: Colony, level: String, stake: Vector2) -> void:
	for mode in state.rules.difficulties:
		buttons[mode].set_pressed_no_signal(mode == level)
	var terms: Dictionary = state.rules.difficulties[level]
	labels.terms.text = "%d timber     ·     %d meals     ·     %d grain owed     ·     %s" % [
		terms.timber,terms.provisions,terms.requisition,
		"Famine after %d lean nights." % terms.hunger_limit if terms.hunger_limit else "No famine."]
	buttons.restore.disabled = not Colony.has_save()
	buttons.settle.disabled = not stake.is_finite()
	if stake.is_finite():
		var soil := state.civic.terrain(stake)
		var ore := INF
		for deposit in state.rules.deposits:
			if deposit[0]!="stone":
				ore = minf(ore,stake.distance_to(Vector2(deposit[1],deposit[2])))
		labels.survey_detail.text = "%s    ·    Woods %d%%\nNearest ore %d m    ·    Shore %d m\n%s" % ["Groundwater" if soil.wet else "Dry soil",soil.wood,roundi(ore),maxi(0,int(stake.y+40)),"Winter start. Levy already closed." if state.civic.d.options.start=="Winter" else "Move the stake to compare another site."]
	else:
		labels.survey_detail.text = "Mark a camp to compare groundwater, woodland, ore and access to the coast."
	labels.stake.text = "Click to mark a site" if not stake.is_finite() else "Site    %d  /  %d" % [stake.x,stake.y]


func _make_industry() -> void:
	var trades := _panel(self,Rect2(-384,-167,768,54),Vector2(0.5,1))
	for i in INDUSTRY.size():
		var key: String = INDUSTRY.keys()[i]
		_button(trades,key,Rect2(9+125*i,8,121,38),INDUSTRY[key]).toggle_mode = true
	var works := _panel(self,Rect2(22,360,294,234))
	_label(works,"projects",Rect2(16,9,265,30),"Public works",GOLD,21,true)
	_label(works,"stores",Rect2(16,40,270,52),"",FAINT,15)
	for i in 3:
		var key: String = Colony.WORKS[i]
		_button(works,key,Rect2(15,96+i*43,264,38),"").toggle_mode = true
	var nav := _panel(self,Rect2(-300,-201,278,53),Vector2.ONE)
	_button(nav,"map",Rect2(9,8,124,37),"Region","M · see known deposits")
	_button(nav,"home",Rect2(139,8,130,37),"Camp","Return to camp")


func _works(state: Colony, tool: String) -> void:
	labels.projects.text = "Public works   ·   %d charter%s" % [state.charters,"" if state.charters == 1 else "s"]
	var yard: Dictionary = state.sites[state.index_of("yard")]
	labels.stores.text = "Stone %d    Tools %d    Gold %d\nCatch landed %d    ·    Fish left %d" % [
		yard.stone,yard.tools,yard.gold,state.landed,state.total("fish",state.pantry())]
	for key in Colony.WORKS:
		var spec: Dictionary = state.definitions[key]
		var button: Button = buttons[key]
		var cost := PackedStringArray()
		for item in spec.cost:
			cost.append("%d %s" % [spec.cost[item],item])
		button.text = spec.name
		if state.owns(key):
			button.text += "   ·   Built"
		elif state.index_of(key) >= 0:
			button.text += "   ·   Planned"
		var error := state.project_error(key)
		button.tooltip_text = "%s\n1 charter, %d timber, %s\n%s" % [spec.description,spec.wood,", ".join(cost),error]
		button.set_pressed_no_signal(tool == key)
		button.add_theme_color_override("font_color",GOLD if error.is_empty() else FAINT)
	for key in INDUSTRY:
		buttons[key].set_pressed_no_signal(tool == key)
		if key == "survey":
			buttons[key].tooltip_text = "Send a free household to identify outcrops within 92 m."
		else:
			var spec: Dictionary = state.definitions[key]
			buttons[key].tooltip_text = "%s   ·   %d timber\n%s" % [spec.name,spec.wood,spec.description]


func map_visibility(state: Colony, wide: bool, tool: String, selected: int) -> void:
	overview.visible = wide
	map_open = wide
	start_panel.visible = not wide and state.ready_to_found()
	start_bar.visible = start_panel.visible
	if wide:
		for panel in play_panels:
			panel.hide()
		labels.region.text = "The Tyrrhenian coast    /    ? marks an outcrop    /    Click land to inspect    /    M to return"
		if tool == "survey":
			labels.region.text = "Choose a survey site    /    ? marks an unknown outcrop    /    Right-click to cancel"
		elif tool != "":
			labels.region.text = "Zoom in to place sites or draw roads   /   Right-click to cancel"
	elif not state.ready_to_found():
		for panel in play_panels:
			panel.visible = panel != inspector or selected >= 0


func show_deposits(state: Colony, camera: Camera3D, enabled: bool) -> void:
	while districts.size()<4:
		var badge := _label(self,"",Rect2(0,0,1,29),"",MOSS,16,true,true)
		badge.add_theme_stylebox_override("normal",_skin(INK,LINE,2))
		move_child(badge,0)
		districts.append(badge)
	for i in districts.size():
		var badge := districts[i]
		badge.hide()
		if map_open and i<state.civic.d.districts.size():
			var district: Dictionary = state.civic.d.districts[i]
			var at := Vector3(district.pos[0],3,district.pos[1])
			badge.text = "  %s   /   %s  " % [district.name,district.owner if state.surveyed(Vector2(at.x,at.z)) else "?"]
			badge.reset_size()
			badge.position = camera.unproject_position(at)-badge.size*0.5
			badge.show()
	while deposits.size() < state.rules.deposits.size():
		var label := _label(self,"",Rect2(0,0,1,25),"",GOLD,15,false,true)
		label.add_theme_stylebox_override("normal",_skin(INK,LINE,2))
		move_child(label,0)
		deposits.append(label)
	for i in deposits.size():
		var tag := deposits[i]
		tag.hide()
		if not enabled:
			continue
		var node: Array = state.rules.deposits[i]
		var pos := Vector3(node[1],2.4,node[2])
		if camera.is_position_behind(pos):
			continue
		var known := state.surveyed(Vector2(pos.x,pos.z))
		tag.text = "   " + (str(node[0]).capitalize() if known else "?") + "   "
		tag.reset_size()
		tag.position = camera.unproject_position(pos)-tag.size*0.5
		tag.show()


func show_sites(state: Colony, camera: Camera3D, show_all: bool, hover: int) -> void:
	while tags.size() < state.sites.size():
		var tag := _label(self,"",Rect2(0,0,1,26),"",BONE,15,false,true)
		tag.add_theme_stylebox_override("normal",_skin(INK,LINE,2))
		move_child(tag,0)
		tags.append(tag)
	for i in tags.size():
		var tag := tags[i]
		tag.hide()
		if i >= state.sites.size() or (not show_all and i != hover):
			continue
		var site: Dictionary = state.sites[i]
		if site.kind=="ruin":
			continue
		var p := Vector3(site.pos[0],4.25,site.pos[1])
		if camera.is_position_behind(p):
			continue
		var spec: Dictionary = state.definitions[site.kind]
		var text: String = spec.name
		if not site.built:
			text += "  ·  Planned"
		elif site.kind=="house":
			text += "  ·  "+(str(site.missing.front()) if site.missing else "Lv %d" % site.tier)
		elif spec.has("staff"):
			text += "  ·  %d/%d" % [site.staff,spec.staff]
		tag.text = "   " + text + "   "
		if tag.get_meta("contrast",false)!=state.civic.d.accessibility:
			tag.set_meta("contrast",state.civic.d.accessibility)
			tag.add_theme_font_size_override("font_size",20 if state.civic.d.accessibility else 15)
			tag.add_theme_stylebox_override("normal",_skin(Color.BLACK if state.civic.d.accessibility else INK,LINE,2))
		tag.reset_size()
		tag.position = camera.unproject_position(p)-tag.size*0.5
		tag.show()


func _glyph(button: Button, kind: String) -> void:
	var origin := Vector2(52,21)
	var lines: Array = []
	match kind:
		"road", "remove":
			lines = [[-15,11,-4,-11],[15,11,4,-11],[-1,11,0,6],[0,2,0,-1],[0,-5,0,-8]]
			if kind == "remove":
				lines = [[-14,10,14,-10],[-14,-10,14,10]]
		"farm":
			lines = [[0,12,0,-12]]
			for y in [-5,0,5]:
				lines.append([-8,y-5,0,y+2,8,y-5])
		"mill":
			button.draw_arc(origin,11,0,TAU,32,GOLD,1.8,true)
			button.draw_arc(origin,4,0,TAU,20,GOLD,1.8,true)
			lines = [[-4,0,-17,0],[4,0,17,0]]
		"oven":
			button.draw_arc(origin+Vector2(0,6),13,PI,TAU,26,GOLD,1.8,true)
			button.draw_arc(origin+Vector2(0,6),6,PI,TAU,16,GOLD,1.8,true)
			lines = [[-16,7,16,7],[-4,-7,-4,-12,4,-12,4,-7]]
		_:
			lines = [[-16,-2,0,-12,16,-2,-16,-2],[-12,-2,-12,10,12,10,12,-2]]
			if kind == "house":
				lines.append([-4,10,-4,2,4,2,4,10])
			else:
				lines.append([-7,-2,-7,10,7,10,7,-2])
				lines.append([-15,13,15,13])
	for row in lines:
		var points := PackedVector2Array()
		for j in range(0,row.size(),2):
			points.append(origin + Vector2(row[j],row[j+1]))
		button.draw_polyline(points,GOLD,1.7,true)


func _make_inspector() -> void:
	inspector = _panel(self,Rect2(-366,112,344,407),Vector2(1,0))
	_label(inspector,"site",Rect2(16,10,268,33),"",GOLD,23,true)
	_button(inspector,"cancel",Rect2(295,10,35,32),"×")
	_label(inspector,"status",Rect2(16,51,312,28),"",MOSS,16)
	_label(inspector,"description",Rect2(16,86,312,70),"",BONE,16).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label(inspector,"stock",Rect2(16,165,312,25),"",GOLD,16)
	_label(inspector,"staff",Rect2(16,200,200,38),"",BONE,17)
	_button(inspector,"minus",Rect2(233,200,43,38),"−")
	_button(inspector,"plus",Rect2(284,200,43,38),"+")
	_button(inspector,"priority",Rect2(16,200,312,38),"Build first")
	_label(inspector,"cargo",Rect2(16,248,312,53),"",FAINT,15).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button(inspector,"manage",Rect2(16,354,312,38),"Manage site     C")
	_button(inspector,"cart",Rect2(16,306,312,37),"Follow cart")


func _make_dialogs() -> void:
	sheet = ColorRect.new()
	add_child(sheet)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sheet.color = Color("080d11a5")
	guide = _panel(sheet,Rect2(-353,-304,706,608),Vector2(0.5,0.5))
	_label(guide,"",Rect2(32,18,640,49),"The magistrate’s guide",GOLD,31,true)
	_label(guide,"",Rect2(32,73,642,415),GUIDE,BONE,16).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button(guide,"scale",Rect2(32,501,642,37),"")
	_button(guide,"new",Rect2(32,553,152,36),"New colony")
	_button(guide,"autumn",Rect2(196,553,236,36),"Return to autumn")
	_button(guide,"close",Rect2(444,553,230,36),"Back to town")
	report = _panel(sheet,Rect2(-298,-206,596,412),Vector2(0.5,0.5))
	_label(report,"account",Rect2(28,22,540,40),"The winter account",GOLD,30,true)
	_label(report,"result",Rect2(28,76,540,36),"",MOSS,21)
	_label(report,"tally",Rect2(28,116,540,175),"",BONE,17)
	_button(report,"spring",Rect2(28,298,540,40),"Continue into spring")
	_button(report,"retry",Rect2(28,347,216,39),"Return to autumn")
	_button(report,"restart",Rect2(254,347,153,39),"New colony")
	_button(report,"load_year",Rect2(417,347,151,39),"Load save")
	new_game = _panel(sheet,Rect2(-237,-112,474,224),Vector2(0.5,0.5))
	_label(new_game,"",Rect2(24,24,422,42),"Found a new colony?",GOLD,28,true)
	_label(new_game,"",Rect2(24,78,422,65),"Unsaved progress will be lost. Your manual save will remain available.",BONE).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button(new_game,"restart_now",Rect2(24,159,206,39),"Start over")
	_button(new_game,"dismiss",Rect2(244,159,206,39),"Cancel")
	sheet.add_child(council)
	_anchor(council,Rect2(-700,-400,1400,800),Vector2(0.5,0.5))
	council.setup(serif)
	sheet.hide()


func dialog(name: String, autumn: bool) -> void:
	council.hide()
	modal = name
	sheet.visible = name != ""
	guide.visible = name == "help"
	new_game.visible = name == "new"
	report.visible = name == "report"
	buttons.autumn.disabled = not autumn
	buttons.retry.disabled = not autumn
	buttons.load_year.disabled = not Colony.has_save()


func announce(value: String) -> void:
	announcement = value
	expire = Time.get_ticks_msec()+2800


func hint(value: String, valid := true) -> void:
	if expire > Time.get_ticks_msec() and value.is_empty():
		value = announcement
	message.visible = not value.is_empty()
	labels.hint.text = value
	labels.hint.add_theme_color_override("font_color",GOLD if valid else RUST)


func update_town(state: Colony, speed: int, tool: String, selected: int, following: int) -> void:
	var founding_now := state.ready_to_found()
	start_panel.visible = founding_now
	start_bar.visible = founding_now
	for panel in play_panels:
		panel.visible = not founding_now
	if founding_now:
		for tag in tags:
			tag.hide()
		return
	_works(state,tool)
	var d: Dictionary = state.civic.d
	labels.city.text = "%d%% approval    /    %d wealth\n%s" % [d.approval,d.wealth,(
		"Raid in %d days  ·  Open Defense" % maxi(0,d.raid-state.civic.date(state)) if d.options.raids!="Off" and d.raid-state.civic.date(state)<=4 else
		(d.victory if d.victory else "%s    ·    %s" % [d.options.mission,d.weather]))]
	labels.name.text = state.rules.name
	labels.title.text = "%s   ·   Year %d" % [state.level,state.year]
	buttons.undo.disabled = state.sites.back().built or state.sites.back().wood > 0 or state.reserved(state.sites.size()-1,"wood",true) > 0
	labels.date.text = "%s   ·   Day %d of 48" % [state.season(),state.day()]
	var hour := floori(24.0*(state.tick % Colony.TICKS)/Colony.TICKS)
	labels.clock.text = "%02d:00     ·     %s" % [hour, "Paused   /   Space to start" if not speed else "Running at %d×" % speed]
	for key in ["pause","1","3","12"]:
		buttons[key].set_pressed_no_signal(speed == key.to_int())
	labels.Builders.text = str(state.free_workers())
	labels.Drivers.text = "%d / 4" % state.sites[state.index_of("yard")].staff
	labels.Timber.text = str(state.timber_left())
	labels.Grain.text = str(state.total("grain","granary"))
	labels.Flour.text = str(state.total("flour"))
	labels.Bread.text = str(state.total("bread",state.pantry()))
	var meals := floori(float(state.provisions())/state.rules.households)
	labels["Food days"].text = str(meals)
	labels["Food days"].tooltip_text = "Eligible rations before distance and household diets. %d missed last supper." % state.frontier.data.missed
	labels["Food days"].mouse_filter = Control.MOUSE_FILTER_PASS
	labels["Food days"].add_theme_color_override("font_color",RUST if meals < 3 else BONE)
	var missing := PackedStringArray()
	for kind in ["farm","granary","mill","oven"]:
		if state.index_of(kind) == -1:
			missing.append(kind)
	if state.shortage > 0 and state.rules.get("hunger_limit",0):
		labels.goal.text = "Food shortage! %d of %d lean nights before abandonment." % [state.shortage,state.rules.hunger_limit]
	elif not state.expedition.is_empty():
		labels.goal.text = "Survey underway   ·   %d hours left" % ceili(state.expedition.left/4.0)
	elif state.frontier.data.missed:
		labels.goal.text = "%d missed supper. Check access and relief in Council." % state.frontier.data.missed
	elif state.delivered>=state.rules.requisition and state.frontier.data.year!=state.year:
		labels.goal.text = "Charter earned. Choose Port, Road or Civic in Council."
	elif state.frontier.data.year==state.year and not state.frontier.data.won:
		var f: Dictionary = state.frontier.data
		if f.pledge!="Port":
			labels.goal.text = "%s obligation · %d / 6 days. Check Council." % [f.pledge,f.progress]
		elif f.sailing:
			labels.goal.text = "Convoy finished short. Review the log in Council." if f.sailing.day==4 else "Convoy · %d of 4 days done · %d wine shipped" % [f.sailing.day,f.sailing.shipped]
		else:
			labels.goal.text = "Port · Stage 12 wine and 48 bread. Open Council."
	elif state.day()>36 and state.delivered<state.rules.requisition:
		labels.goal.text = "Levy closed. Keep food and 12 seed for spring."
	elif not missing.is_empty():
		labels.goal.text = "Plan by a road · " + ", ".join(missing)
	elif state.charters > 0 and not state.owns("capitol"):
		labels.goal.text = "Charter earned. Choose a public work. Hover for materials."
	elif state.housing() < state.rules.households:
		labels.goal.text = "Each courtyard shelters two families. Build more houses."
	elif state.day() <= 18:
		labels.goal.text = "Keep four harvesters in the field for days 13–18."
	elif state.delivered >= state.rules.requisition:
		labels.goal.text = "Council  ·  Fund a district, fulfill requests or pursue your mandate."
	elif state.day() <= 36:
		labels.goal.text = "Supply Rome by day 36 to earn a charter for public works."
	else:
		labels.goal.text = "Keep families fed. Preserve 12 sacks for spring."
	labels.housing.text = "Families housed     %d / %d" % [mini(state.rules.households,state.housing()),state.rules.households]
	var seed := mini(int(state.rules.seed),state.total("grain","granary"))
	labels.seed.text = "Seed reserve           %d / 12" % seed
	labels.levy.text = "Day 36 levy             %d / %d" % [state.delivered,state.rules.requisition]
	buttons.ship.disabled = state.delivered >= state.rules.requisition or state.day() > 36
	buttons.ship.text = "Suspend shipments" if state.send_grain else "Authorize grain levy"
	if buttons.ship.disabled:
		buttons.ship.text = "Levy fulfilled" if state.delivered >= state.rules.requisition else "Deadline passed"
	labels.note.text = state.logbook.front()
	for key in TOOLS:
		buttons[key].set_pressed_no_signal(key == tool)
		if state.definitions.has(key):
			var spec: Dictionary = state.definitions[key]
			buttons[key].tooltip_text = "%s   ·   %d timber\n%s" % [spec.name,spec.wood,spec.description]
	inspector.visible = selected >= 0
	if selected >= 0:
		_inspect(state,selected,following)
	if state.finished():
		labels.account.text = "Settlement abandoned" if state.abandoned() else "The winter account"
		labels.result.text = "The colony has prospered." if state.succeeded() else "The colony fell short of its charter."
		if state.abandoned():
			labels.result.text = "Families left after %d nights of hunger." % state.shortage
		buttons.spring.disabled = state.abandoned()
		labels.tally.text = "Families housed     %d of %d\nMissed suppers      %d\nGrain sent on time     %d of %d\nSeed reserved     %d of 12\nRations left     %d\nCharters available     %d" % [
			mini(state.rules.households,state.housing()),state.rules.households,state.hungry,state.delivered,state.rules.requisition,seed,state.provisions(),state.charters]
		buttons.spring.text = "Famine ended this settlement" if state.abandoned() else "Spring of year %d    ·    %d sacks due" % [state.year+1,mini(64,state.rules.requisition+4)]


func _inspect(state: Colony, id: int, following: int) -> void:
	var site: Dictionary = state.sites[id]
	var spec: Dictionary = state.definitions[site.kind]
	labels.site.text = spec.name
	labels.description.text = spec.description
	labels.status.text = state.status(id).left(35)
	labels.status.tooltip_text = state.status(id)
	var stock := PackedStringArray()
	for item in Colony.GOODS:
		if site.kind == "yard" and item in ["stone","gold","tools","fish"]:
			continue
		if site[item] and (item != "wood" or not site.built or site.kind == "yard"):
			stock.append("%d %s" % [site[item],item])
	labels.stock.text = "   ·   ".join(stock).left(36)
	var staffed: bool = spec.has("staff") and site.built
	labels.staff.visible = staffed
	buttons.plus.visible = staffed
	buttons.minus.visible = staffed
	if staffed:
		labels.staff.text = "Assigned   %d / %d" % [site.staff,spec.staff]
	buttons.priority.visible = not site.built
	buttons.priority.text = "Clear priority" if state.priority == id else "Build first"
	selected_cart = -1
	for i in state.carts.size():
		var job: Dictionary = state.carts[i].job
		if not job.is_empty() and (site.kind == "yard" or job.source == id or job.to == id):
			selected_cart = i
			if following == i:
				break
	labels.cargo.text = "No current deliveries"
	buttons.cart.visible = following >= 0 or selected_cart >= 0
	buttons.cart.text = "Stop following" if following >= 0 else "Follow cart"
	if selected_cart >= 0:
		var cart: Dictionary = state.carts[selected_cart]
		var job: Dictionary = cart.job
		var dest: String = state.definitions[state.sites[job.to].kind].name
		var phase := "Hauling" if job.loaded else "Collecting"
		if state.blocked(cart):
			phase = "Road cut · waiting with" if job.loaded else "Road cut · waiting for"
		labels.cargo.text = "%s %d %s for %s" % [phase,job.amount,job.item,dest]
