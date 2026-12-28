extends Node3D

const Colony := preload("res://src/sim/colony.gd")
const Roads := preload("res://src/sim/roads.gd")
const Landscape := preload("res://src/ui/colony_view.gd")
const Dashboard := preload("res://src/ui/colony_hud.gd")
const AUTUMN := "user://frontier-autumn.json"
const HOME := Vector2(1,2)
const DEFAULT_ANGLE := 0.57
const DEFAULT_ZOOM := 39.0

var state := Colony.new(true)
var stake := Vector2.INF
var difficulty := "Magistrate"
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
var site_names := false
var last_cursor := Vector2.INF
var benchmarking := false


func _ready() -> void:
	add_child(view)
	add_child(camera)
	add_child(hud)
	hud.command.connect(_command)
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
		if arg == "--benchmark-colony":
			_benchmark()


func _quality() -> void:
	var display := get_viewport().get_texture().get_size()
	var scale_3d := minf(1.0, float(hud.render_width)/maxf(display.x,display.y*16/9))
	get_viewport().scaling_3d_scale = scale_3d
	hud.buttons.scale.text = "3D resolution limit   ·   %d × %d     /     Click to change" % [
		hud.render_width,roundi(hud.render_width*9.0/16)]


func _update_camera() -> void:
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
	view.preview.hide()
	last_cursor = Vector2.INF


func _dialog(name: String) -> void:
	hud.show()
	hud.dialog(name,FileAccess.file_exists(AUTUMN))


func _load_game(next: Colony) -> void:
	if not next:
		hud.announce("No valid colony save found.")
		return
	_select(-1)
	state = next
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


func _command(action: String) -> void:
	var warning := ""
	if state.ready_to_found():
		_before_founding(action)
		return
	if action in Dashboard.TOOLS or action in Dashboard.INDUSTRY or action in Colony.WORKS:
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
			"cancel": _select(-1)
			"pause": _time(0)
			"toggle": _time(0 if speed else resume_speed)
			"1","3","12": _time(action.to_int())
			"home": _home()
			"map": _home() if zoom >= 300 else _region()
			"names":
				site_names = not site_names
				hud.buttons.names.set_pressed_no_signal(site_names)
			"undo":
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
			"autumn","retry": _load_game(Colony.restore(AUTUMN))
			"restart","new": _dialog("new")
			"restart_now": _load_game(Colony.new(true))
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
	if hud.modal != "":
		if event.keycode == KEY_ESCAPE:
			_command("close")
		return
	match event.keycode:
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
	if hud.modal != "":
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
			error = state.plan_error(tool,p)
	view.show_plan(p,radius,from,error == "",tool == "survey")
	hud.hint(("" if hud.map_open else hint) if error == "" else error,error == "")


func _process(delta: float) -> void:
	if hud.modal != "":
		return
	var move := Input.get_vector("ui_left","ui_right","ui_up","ui_down")
	move += Vector2(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),
		int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W)))
	_pan(move*delta*zoom*0.6)
	angle += (int(Input.is_key_pressed(KEY_E))-int(Input.is_key_pressed(KEY_Q))) * delta * 1.6
	fraction += delta*speed*Colony.TICKS/60.0
	var before := state.tick
	var prior_charters := state.charters
	while fraction >= 1.0 and not state.finished():
		fraction -= 1.0
		state.step()
		if state.charters > prior_charters and not benchmarking:
			_time(0)
			hud.announce("Rome grants a charter. Choose a public work or save it for later.")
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


func _benchmark() -> void:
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
	_time(3)
	_update_hud()
	for i in 90:
		await get_tree().process_frame
	var times := PackedFloat64Array()
	var began := Time.get_ticks_usec()
	var previous := began
	var start_tick := state.tick
	const FRAMES := 3600
	for i in FRAMES:
		var travel := TAU*i/900.0
		angle = DEFAULT_ANGLE+0.54*sin(travel)
		zoom = 76.0-54.0*cos(travel) + 235*pow(maxf(0.0,-cos(travel)),6.0)
		focus = HOME+Vector2(26*sin(travel),36*sin(travel*2))
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now-previous)*0.001)
		previous = now
	times.sort()
	var seconds := (previous-began)*0.000001
	print("Colony benchmark: viewport ",get_viewport().get_texture().get_size()," scale ",get_viewport().scaling_3d_scale)
	print("%d frames, %.1f fps, median %.2f ms, p95 %.2f ms. Sim ticks %d in %.2f seconds." % [
		FRAMES,FRAMES/seconds,times[FRAMES/2],times[ceili(FRAMES*0.95)-1],state.tick-start_tick,seconds])
	get_tree().quit()
