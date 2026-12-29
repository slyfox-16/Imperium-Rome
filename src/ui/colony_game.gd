extends Node3D

const Colony := preload("res://src/sim/colony.gd")
const Roads := preload("res://src/sim/roads.gd")
const Landscape := preload("res://src/ui/colony_view.gd")
const Dashboard := preload("res://src/ui/colony_hud.gd")
const AUTUMN := "user://civitas-autumn.json"
const HOME := Vector2(1,2)
const DEFAULT_ANGLE := 0.57
const DEFAULT_ZOOM := 39.0

var state := Colony.new(true)
var stake := Vector2.INF
var difficulty := "Magistrate"
var sound := preload("res://src/ui/soundscape.gd").new()
var view := Landscape.new()
var camera := Camera3D.new()
var hud := Dashboard.new()
var focus := HOME
var angle := DEFAULT_ANGLE
var zoom := DEFAULT_ZOOM
var speed := 0
var resume_speed := 1
var fraction := 0.0
var selected := -1
var following := -1
var tool := ""
var start := Vector2.INF
var depth := 16.5
var street_end := Vector2.INF
var corners := []
var site_names := false
var last_cursor := Vector2.INF
var benchmarking := false
var visiting := false


func _ready() -> void:
	add_child(view)
	add_child(camera)
	add_child(hud)
	add_child(sound)
	hud.command.connect(_command)
	hud.council.leave.connect(_leave_council)
	camera.fov = 48.0
	camera.near = 0.22
	camera.far = 1380
	camera.current = true
	get_viewport().size_changed.connect(_quality)
	_quality()
	_home()
	_update_camera()
	view.refresh(state)
	view.animate(state,0,0)
	_update_hud()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			_take_screenshot(arg.trim_prefix("--screenshot="))
		if arg in ["--benchmark-colony","--benchmark-civitas","--benchmark-edits"]:
			_benchmark(arg!="--benchmark-colony",arg=="--benchmark-edits")


func _quality() -> void:
	var display := get_viewport().get_texture().get_size()
	var scale_3d := minf(1.0, float(hud.render_width)/maxf(display.x,display.y*16/9))
	get_viewport().scaling_3d_scale = scale_3d
	hud.buttons.scale.text = "3D resolution limit   ·   %d × %d     /     Click to change" % [
		hud.render_width,roundi(hud.render_width*9.0/16)]


func _update_camera() -> void:
	if visiting:
		camera.position = Landscape.ground(focus)+Vector3.UP*1.8
		camera.rotation = Vector3(-0.075,angle,0)
		view.sight_range(12)
		return
	var pitch := deg_to_rad(13 + 49*smoothstep(14,104,zoom) + 20*smoothstep(132,342,zoom))
	var center := Landscape.ground(focus)
	camera.position = center + Vector3(0,sin(pitch),cos(pitch)).rotated(Vector3.UP,angle)*zoom
	camera.look_at(center)
	view.sight_range(zoom)


func _pan(delta: Vector2) -> void:
	if delta.length_squared() > 0:
		following = -1
	focus += delta.rotated(-angle)
	focus.x = clampf(focus.x,-305,305)
	focus.y = clampf(focus.y,-48,305)


func _time(rate: int) -> void:
	speed = rate if not state.finished() else 0
	if speed > 0:
		resume_speed = speed


func _select(id: int) -> void:
	selected = id
	following = -1
	view.highlight(state,id)
	tool = ""
	start = Vector2.INF
	street_end = Vector2.INF
	corners.clear()
	view.preview.hide()
	last_cursor = Vector2.INF


func _dialog(name: String) -> void:
	hud.show()
	var retry := name in ["help","report"] and state.checkpoint(AUTUMN)!=null
	hud.dialog(name,retry)
	for key in ["retry","autumn"]:
		hud.buttons[key].text = "Autumn  ·  Year %d" % state.year if retry else "No autumn save"
		hud.buttons[key].tooltip_text = "%s, year %d, day 25" % [state.rules.name,state.year] if retry else "No checkpoint for this colony and year"


func _load_game(next: Colony) -> void:
	if not next:
		hud.announce("No valid colony save found.")
		return
	_select(-1)
	state = next
	if state.recovered:
		hud.announce("Primary save unreadable. Loaded the previous verified backup.")
	elif state.migrated:
		hud.announce("Older town restored. Check the roster and raid date in Council. F5 saves in the new format.")
	stake = Vector2.INF
	site_names = false
	hud.buttons.names.set_pressed_no_signal(false)
	fraction = 0
	speed = 0
	resume_speed = 1
	view.last_version = -1
	view.refresh(state)
	_home()
	_dialog("report" if state.finished() else "")


func _home() -> void:
	visiting = false
	focus = HOME
	angle = DEFAULT_ANGLE
	zoom = DEFAULT_ZOOM
	if state.ready_to_found():
		focus = Vector2(-4,-13)
		angle = 0.29
		zoom = 57
	elif state.level != "Legacy":
		focus = Roads.point(state.sites[state.index_of("yard")].pos)
	following = -1


func _region() -> void:
	visiting = false
	focus = Vector2(0,117)
	angle = 0
	zoom = 410
	following = -1


func _before_founding(action: String) -> void:
	match action:
		"restore","load": _load_game(Colony.restore())
		"Settler","Magistrate","Frontier": difficulty = action
		"bay","forest","ridge":
			focus = {"bay":Vector2(0,-9),"forest":Vector2(-166,42),"ridge":Vector2(128,158)}[action]
			zoom = 105
			angle = 0.14
		"map": _home() if zoom >= 300 else _region()
		"home": _home()
		"cancel":
			stake = Vector2.INF
			view.preview.hide()
		"settle":
			if stake.is_finite() and state.found(stake,difficulty) == "":
				_select(-1)
				_home()
				zoom = 124
				angle = 0
				focus.y += 4
				view.refresh(state)
	_update_hud()


func _leave_council(message: String) -> void:
	var parts := message.split("|")
	_dialog("")
	match parts[0]:
		"build":
			_select(-1)
			_command(parts[1])
		"locate":
			_home()
			_select(int(parts[1]))
			focus = Roads.point(state.sites[selected].pos)
			zoom = 55
		"survey":
			_select(-1)
			var destination: Vector2 = Roads.point(state.civic.d.districts[int(parts[1])].pos)
			var issue := state.explore(destination)
			hud.announce(issue if issue else "Survey dispatched. Run the clock for the return trip.")
		"visit": _command("visit")
		"successor": _dialog("new")
	view.refresh(state)
	_update_hud()


func _command(action: String) -> void:
	if benchmarking:
		return
	if action in ["council","manage","charter"]:
		_dialog("council")
		hud.council.open(state,"Charter" if state.ready_to_found() else ("Site" if action=="manage" and selected>=0 else "Overview"),selected)
		return
	var warning := ""
	if state.ready_to_found():
		_before_founding(action)
		return
	if action in Dashboard.TOOLS or action in Dashboard.INDUSTRY or action in Colony.WORKS or state.civic.book.buildings.has(action) or action in ["frontage","canal","vicus","parcel"]:
		visiting = false
		if action in Colony.WORKS and state.project_error(action) != "":
			_select(-1)
			_update_hud()
			hud.announce(state.project_error(action))
			return
		var was_selected := action == tool
		_select(-1)
		if not was_selected:
			tool = action
			if tool == "survey":
				_region()
			elif zoom < 72:
				zoom = 124.0
				if state.level == "Legacy":
					focus = Vector2(0,14)
				angle = 0.14
	else:
		match action:
			"visit":
				visiting = not visiting
				_select(-1)
				zoom = 34
				if visiting:
					hud.announce("Street view    ·    WASD to walk    /    Q and E to turn    /    V to return")
			"cancel":
				visiting = false
				_select(-1)
			"pause": _time(0)
			"toggle": _time(0 if speed else resume_speed)
			"1","3","12": _time(action.to_int())
			"home": _home()
			"map": _home() if zoom >= 300 else _region()
			"names":
				site_names = not site_names
				hud.buttons.names.set_pressed_no_signal(site_names)
			"undo":
				if tool=="parcel" and corners:
					corners.pop_back()
					last_cursor = Vector2.INF
					return
				warning = state.undo_plan()
				if warning == "":
					_select(-1)
					hud.announce("Last plan removed. Timber released.")
			"ship":
				state.toggle_shipping()
				hud.announce("Carts will take surplus grain to Rome." if state.send_grain else "New shipments suspended.")
			"minus","plus":
				warning = state.assign(selected,1 if action == "plus" else -1)
			"priority": state.prioritize(selected)
			"cart":
				following = -1 if following >= 0 else hud.selected_cart
				if following >= 0:
					zoom = 25
			"save": hud.announce("Colony saved." if state.save() else "Could not write the save.")
			"load","load_year": _load_game(Colony.restore())
			"autumn","retry": _load_game(state.checkpoint(AUTUMN))
			"restart","new": _dialog("new")
			"restart_now":
				var next := Colony.new(true)
				next.civic.d.campaign = state.civic.d.campaign
				next.civic.d.wealth += 5*int(next.civic.d.campaign)
				next.civic.d.knowledge += 2*int(next.civic.d.campaign)
				_load_game(next)
			"spring":
				state.next_spring()
				_select(-1)
				fraction = 0
				_dialog("")
				_home()
			"help": _dialog("help")
			"close","dismiss": _dialog("report" if state.finished() else "")
			"scale":
				var widths := [1280,1600,1920]
				hud.render_width = widths[(widths.find(hud.render_width)+1)%widths.size()]
				_quality()
	if warning != "":
		hud.announce(warning)
	_update_hud()


func _update_hud() -> void:
	hud.update_town(state,speed,tool,selected,following)
	if state.ready_to_found():
		hud.founding(state,difficulty,stake)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.meta_pressed:
		return
	var shortcut: bool = event.keycode==KEY_C or OS.get_keycode_string(event.keycode)==state.civic.d.shortcut
	if hud.modal != "":
		if hud.modal=="council" and (event.keycode==KEY_ESCAPE or shortcut):
			_leave_council("close|")
		elif event.keycode == KEY_ESCAPE:
			_command("close")
		return
	if shortcut:
		_command("manage" if selected>=0 else "council")
		return
	match event.keycode:
		KEY_BRACKETLEFT,KEY_BRACKETRIGHT:
			if tool=="vicus":
				depth = clampf(depth+(1.5 if event.keycode==KEY_BRACKETRIGHT else -1.5),15,27)
				last_cursor = Vector2.INF
		KEY_V: _command("visit")
		KEY_SPACE: _command("toggle")
		KEY_1: _command("1")
		KEY_3: _command("3")
		KEY_ESCAPE: _command("cancel")
		KEY_HOME: _command("home")
		KEY_M: _command("map")
		KEY_L: _command("names")
		KEY_U: _command("undo")
		KEY_F5: _command("save")
		KEY_F9: _command("load")
		KEY_H: _command("help")
		KEY_TAB:
			if state.ready_to_found():
				return
			_select(-1)
			hud.visible = not hud.visible
			_update_hud()


func _unhandled_input(event: InputEvent) -> void:
	if benchmarking or hud.modal != "":
		return
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
		_pan(-event.relative*zoom*0.0015)
	elif event is InputEventPanGesture:
		_pan(event.delta*zoom*0.008)
	elif event is InputEventMagnifyGesture:
		zoom = clampf(zoom/event.factor,12,410)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP: zoom = maxf(zoom*0.9,12)
			MOUSE_BUTTON_WHEEL_DOWN: zoom = minf(zoom*1.11,410)
			MOUSE_BUTTON_RIGHT: _command("cancel")
			MOUSE_BUTTON_LEFT:
				if hud.visible:
					_click(event.position)


func _point(screen: Vector2) -> Vector2:
	var p: Variant = Plane(Vector3.UP,0).intersects_ray(
		camera.project_ray_origin(screen),camera.project_ray_normal(screen))
	if p == null:
		return Vector2.INF
	return Vector2(p.x,p.z)


func _pick(screen: Vector2) -> int:
	var origin := camera.project_ray_origin(screen)
	var ray := camera.project_ray_normal(screen)
	var nearest := INF
	var result := -1
	for i in state.sites.size():
		var site: Dictionary = state.sites[i]
		if site.kind=="ruin":
			continue
		if site.has("parcel"):
			if Geometry2D.is_point_in_polygon(_point(screen),Colony.Vicus.polygon(site.parcel)):
				return i
			if site.kind=="farm":
				continue
		var r: float = state.definitions[site.kind].radius * 0.86
		var height := 4.3
		match site.kind:
			"forum","gate": height = 7.3
			"farm": height = 1.25
		var lower := Landscape.ground(Roads.point(site.pos))-Vector3(r,0,r)
		var hit: Variant = AABB(lower,Vector3(r*2,height,r*2)).intersects_ray(origin,ray)
		if hit != null and origin.distance_to(hit) < nearest:
			nearest = origin.distance_to(hit)
			result = i
	return result


func _road_at(p: Vector2) -> int:
	var closest := 2.0
	var result := -1
	for i in state.roads.size():
		var distance := p.distance_to(Roads.projection(p,state.roads[i]))
		if distance <= closest:
			closest = distance
			result = i
	return result


func _click(screen: Vector2) -> void:
	var p := _point(screen)
	if not p.is_finite():
		return
	if zoom >= 300 and tool == "":
		focus = p
		_pan(Vector2.ZERO)
		zoom = 111
		return
	if state.ready_to_found():
		var issue := Colony.camp_error(p.round())
		if issue == "":
			stake = p.round()
			view.show_plan(stake,8,Vector2.INF,true)
			hud.founding(state,difficulty,stake)
		else:
			hud.announce(issue)
		return
	var result := ""
	match tool:
		"": _select(_pick(screen))
		"survey":
			result = state.explore(p.round())
			if result == "":
				_select(-1)
				_home()
				hud.announce("Surveyors dispatched. Run the clock to complete the trip.")
		"parcel":
			if corners.size()>=3 and Roads.point(corners[0]).distance_to(p)<=4:
				result = Colony.Vicus.field(state,corners,true)
				if result.is_empty():
					_select(state.sites.size()-1)
			elif corners.size()<10:
				corners.append(Roads.pair(p.round()))
			else:
				result = "Close at the first corner or press Esc."
		"vicus":
			if not start.is_finite():
				start = Roads.nearest(p,state.roads,4.0)
				if not start.is_finite():
					result = "Start on an existing street."
			elif not street_end.is_finite():
				var end := state.snap(p)
				if start.distance_to(end)<34 or start.distance_to(end)>136:
					result = "Draw a 34–136 m street."
				else:
					street_end = end
			else:
				result = Colony.Vicus.survey(state,start,street_end,p.round(),true,depth).error
				if result=="":
					_select(-1)
		"frontage","canal":
			if not start.is_finite():
				start = p.round()
			else:
				result = state.frontage(start,p.round(),true) if tool=="frontage" else state.dig(start,p.round())
				if result=="":
					_select(-1)
		"road":
			if not start.is_finite():
				if Colony.inside(state.snap(p),0):
					start = state.snap(p)
				else:
					result = "Start within the colony."
			else:
				result = state.build_road(start,state.snap(p))
				if result.is_empty():
					start = Vector2.INF
		"remove": result = state.remove_road(_road_at(p))
		_:
			result = state.place(tool,p.round())
			if result == "" and tool != "house":
				_select(state.sites.size()-1)
	last_cursor = Vector2.INF
	if result != "":
		hud.announce(result)
	view.refresh(state)
	_update_hud()


func _preview() -> void:
	if tool == "":
		hud.hint("")
		return
	var point := _point(get_viewport().get_mouse_position())
	if not point.is_finite() or get_viewport().gui_get_hovered_control() != null:
		last_cursor = Vector2.INF
		view.preview.hide()
		hud.hint("" if hud.map_open else "Click beside a road to plan   ·   Esc to cancel")
		return
	var p := state.snap(point) if tool == "road" else point.round()
	if last_cursor == p:
		return
	last_cursor = p
	var error := ""
	var hint := ""
	var radius := 2.0
	var from := start
	match tool:
		"survey":
			radius = 8
			hint = "Survey within 92 m   ·   Costs one household for 1–3 days"
			error = state.scout_error(p)
		"parcel":
			hint = "Mark a corner 3–10 m from the road. Close at the first corner."
			if corners:
				var shape := corners.duplicate()
				var closing := corners.size()>=3 and Roads.point(corners[0]).distance_to(p)<=4
				if not closing and corners.size()<10:
					shape.append(Roads.pair(p))
				if shape.size()>=3:
					error = Colony.Vicus.field(state,shape)
					hint = "%d m²   ·   4 timber    /    %s" % [Colony.Vicus.area(shape),"Click to build" if closing else "Add corners or close at the first"]
				view.field_outline(shape,error=="")
				hud.hint(error if error else hint,error=="")
				return
		"vicus":
			hint = "Click on an existing street to start a curve."
			if not start.is_finite():
				if not Roads.nearest(point,state.roads,4).is_finite():
					error = hint
			elif not street_end.is_finite():
				p = state.snap(point)
				hint = "Choose an endpoint 34–136 m away. Then bend the street."
				if start.distance_to(p)<34 or start.distance_to(p)>136:
					error = hint
			else:
				var plan := Colony.Vicus.survey(state,start,street_end,p,false,depth)
				error = plan.error
				if error=="":
					view.show_vicus(plan)
					hud.hint("Bend toward homes   /   [ ] depth %.1f m   /   %d plots   /   %d timber   /   Click to build" % [depth,plan.homes.size(),plan.cost],true)
					return
		"frontage":
			radius = 6.0
			hint = "Click the first house center beside a road."
			if start.is_finite():
				error = state.frontage(start,p)
				hint = "Click to plan %d courtyards" % [1+floori(start.distance_to(p)/13.5)]
		"canal":
			hint = "Start near a reservoir. Roads crossing the channel gain bridges."
			if start.is_finite():
				error = state.canal_error(start,p)
				hint = "Dig for one tool and %d planks" % ceili(start.distance_to(p)/40.0)
		"road":
			if not start.is_finite():
				hint = "Choose a start point. Snap to an existing road to connect it."
				if not Colony.inside(p,0):
					error = "Start within the colony."
			else:
				hint = "Click to finish the road   ·   Esc to cancel"
				error = state.road_error(start,p)
		"remove":
			var index := _road_at(point)
			hint = "Click to lift this section of road"
			if index < state.rules.roads.size():
				error = "Select a road you added."
			else:
				from = Roads.point(state.roads[index][0])
				p = Roads.point(state.roads[index][1])
		_:
			var spec: Dictionary = state.definitions[tool]
			radius = spec.radius
			hint = "%s   ·   %d timber   ·   Click to place   ·   Esc to finish" % [spec.name,spec.wood]
			if tool in ["farm","well","grove","pit","forester"]:
				var soil := state.civic.terrain(p)
				hint = "%s    /    %d wood    /    sand %d%%    /    woods %d%%    /    %s" % [spec.name,spec.wood,soil.sand,soil.wood,"wet" if soil.wet else "dry"]
			error = state.plan_error(tool,p)
			if not error:
				var door := Roads.nearest(p,state.roads,radius+5.5)
				var yard: int = state.index_of("yard")
				var depots := state.network.entrances
				var path := []
				if yard in depots:
					var graph := state.network.graph
					var near_id := graph.get_closest_point(door)
					path = Array(graph.get_point_path(depots[yard],near_id))
				var free := state.carts.slice(0,state.sites[yard].staff).filter(func(c):return c.job.is_empty()).size()
				var meters := 0.0
				for k in range(1,path.size()):
					meters += path[k-1].distance_to(path[k])
				if path:
					meters += path.back().distance_to(door)
				hint = "%s · %d timber (%d free) · %s · %d idle carts" % [spec.name,spec.wood,state.timber_left(),("~%d ticks" % ceili(meters/state.cart_speed())) if path else "Road disconnected",free]
	view.show_plan(p,radius,from,error == "",tool == "survey")
	hud.hint(("" if hud.map_open else hint) if error == "" else error,error == "")


func _process(delta: float) -> void:
	sound.update(state,view,focus,delta,hud.modal=="" and speed>0,hud.council.settings)
	view.motion = hud.council.settings.motion
	if hud.modal != "":
		return
	var move := Input.get_vector("ui_left","ui_right","ui_up","ui_down")
	move += Vector2(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),
		int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W)))
	_pan(move*delta*(5.0 if visiting else zoom*0.6))
	angle += (int(Input.is_key_pressed(KEY_E))-int(Input.is_key_pressed(KEY_Q))) * delta * 1.6
	fraction += delta*speed*Colony.TICKS/60.0
	var before := state.tick
	var prior_charters := state.charters
	while fraction >= 1.0 and not state.finished():
		fraction -= 1.0
		state.step()
		if state.charters > prior_charters and not benchmarking:
			_time(0)
			hud.announce("Charter earned. Press C to choose a Port, Road or Civic obligation.")
			fraction = 0
		if state.tick == 24*Colony.TICKS and not benchmarking:
			hud.announce("Autumn checkpoint saved." if state.save(AUTUMN) else "Could not save autumn checkpoint.")
	if state.finished():
		_time(0)
		_dialog("report")
	view.refresh(state)
	view.animate(state,fraction,delta*speed)
	if following >= 0:
		var wagon: Vector3 = view.wagons[following].position
		focus = Vector2(wagon.x,wagon.z)
	_update_camera()
	if before != state.tick or state.finished():
		_update_hud()
	hud.map_visibility(state,zoom >= 300,tool,selected)
	hud.show_deposits(state,camera,zoom > 165 or tool in ["survey","mine","quarry"] or site_names)
	if state.ready_to_found():
		hud.hint("")
		return
	_preview()
	var hover := -1
	if tool == "" and get_viewport().gui_get_hovered_control() == null:
		hover = _pick(get_viewport().get_mouse_position())
	hud.show_sites(state,camera,site_names,hover)


func _take_screenshot(path: String) -> void:
	for i in 45:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("Frame rate: ", Engine.get_frames_per_second())
	get_tree().quit()


func _benchmark_districts() -> void:
	# A reproducible rendering and service-load fixture, outside player saves.
	state.rules.households = 200
	state.sites[0].bread = 4000
	var catalog: Array = state.civic.book.buildings.keys()
	catalog.erase("salina")
	for x in [-174,174]:
		state.roads.append([[x,54],[x,254]])
	state.roads.append([[10,46],[10,254]])
	for row in 9:
		var y := 54+row*25
		state.roads.append([[-174,y],[174,y]])
		for col in 16:
			var n := row*16+col
			if n>=136:
				break
			var kind: String = catalog[n/3] if n%3==0 and n/3<catalog.size() else "house"
			if col==7:
				kind = "granary"
			var site := state._site(kind,Vector2(-135+19*col,y+10))
			if kind=="granary":
				site.bread = 1500
			site.built = true
			site.staff = 1 if state.definitions[kind].has("staff") else 0
			site.wood = int(state.definitions[kind].wood)
			state.earned_timber += int(site.wood)
			state.sites.append(site)
	state._rebuild()
	for i in Colony.TICKS:
		state.step()


func _benchmark(large := false, edits := false) -> void:
	# Start in summer with active milling and deliveries. Never touch a player save.
	benchmarking = true
	state.found(Vector2.ZERO,"Magistrate")
	state.assign(0,1)
	for plan in [["fishery",10,-29],["farm",-26,-4],["granary",-16,20],["mill",0,19],
			["oven",20,0],["house",-30,20],["house",-44,20],["house",22,20],
			["house",35,20],["house",48,20],["house",-48,0]]:
		state.place(plan[0],Vector2(plan[1],plan[2]))
	state.toggle_shipping()
	for i in 14*Colony.TICKS:
		state.step()
	if large:
		_benchmark_districts()
	_time(12 if edits else 3)
	_update_hud()
	for i in 90:
		await get_tree().process_frame
	var times := PackedFloat64Array()
	var began := Time.get_ticks_usec()
	var previous := began
	var start_tick := state.tick
	print("Start at ",state.tick," speed ",speed," modal ",hud.modal," missed ",state.shortage)
	const FRAMES := 3600
	var edit_times := PackedFloat64Array()
	var edit_frames := PackedFloat64Array()
	var baseline := state.roads.size()
	for i in FRAMES:
		if edits and i%180==0:
			var start_edit := Time.get_ticks_usec()
			var issue := state.build_road(Vector2(174,54),Vector2(239,54)) if state.roads.size()==baseline else state.remove_road(baseline)
			if issue:
				push_error(issue)
				get_tree().quit(1)
				return
			edit_times.append((Time.get_ticks_usec()-start_edit)*0.001)
		var travel := TAU*i/900.0
		angle = DEFAULT_ANGLE+0.54*sin(travel)
		zoom = 76.0-54.0*cos(travel) + 235*pow(maxf(0.0,-cos(travel)),6.0)
		focus = (Vector2(0,124) if large else HOME)+Vector2(26*sin(travel),36*sin(travel*2))
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now-previous)*0.001)
		if edits and i%180==0:
			edit_frames.append(times[-1])
		if times[-1]>50:
			print("Slow frame ",i," at tick ",state.tick," ms ",times[-1])
		previous = now
	times.sort()
	if edits:
		edit_times.sort()
		edit_frames.sort()
		print("Edit frame median ms ",edit_frames[edit_frames.size()/2]," max ",edit_frames[-1])
		print("Road edits ",edit_times.size()," median CPU ms ",edit_times[edit_times.size()/2]," max ",edit_times[-1])
	var seconds := (previous-began)*0.000001
	print("Households ",state.rules.households," / sites ",state.sites.size()," / max ms ",times[-1]," / speed ",speed," / missed ",state.shortage)
	print("Colony benchmark: viewport ",get_viewport().get_texture().get_size()," scale ",get_viewport().scaling_3d_scale)
	print("%d frames, %.1f fps, median %.2f ms, p95 %.2f ms. Sim ticks %d in %.2f seconds." % [
		FRAMES,FRAMES/seconds,times[FRAMES/2],times[ceili(FRAMES*0.95)-1],state.tick-start_tick,seconds])
	get_tree().quit()
