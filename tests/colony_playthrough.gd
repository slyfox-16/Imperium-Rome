extends SceneTree
## Exercise the actual scene, including UI event routing. No player saves are written.
const Entry := preload("res://src/ui/main.tscn")
const Game := preload("res://src/ui/colony_game.gd")
const Colony := preload("res://src/sim/colony.gd")
var game: Game
var problems := 0


func _init() -> void:
	call_deferred("_play")


func _check(condition: bool, description: String) -> void:
	if not condition:
		printerr("FAIL  ",description)
		problems += 1


func _click(point: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion,true)
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = point
		event.pressed = down
		root.push_input(event,true)


func _button(key: String) -> void:
	_click(game.hud.buttons[key].get_global_rect().get_center())


func _world(x: float, z: float) -> Vector2:
	return game.camera.unproject_position(Vector3(x,0,z))


func _capture(name: String) -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--captures="):
			for i in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(arg.trim_prefix("--captures=").path_join(name+".png"))


func _play() -> void:
	game = Entry.instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	_check(game.state.tick == 0,"paused at launch")
	_check(game.state.ready_to_found(),"empty coastline")
	_button("charter")
	await process_frame
	_check(game.hud.council.visible,"founding charter")
	await _capture("charter")
	game._leave_council("close|")
	_button("Frontier")
	_click(_world(0,0))
	_check(game.stake == Vector2.ZERO,"mark camp")
	_button("settle")
	await process_frame
	await process_frame
	_check(game.state.level == "Frontier" and game.state.sites.size() == 2,"camp and road exit only")
	await _capture("encampment")
	_button("council")
	await process_frame
	await process_frame
	var desk := game.hud.council
	_check(desk.visible and desk.page=="Overview","open council")
	await _capture("overview")
	_click(desk.menu.get_child(1).get_global_rect().get_center())
	await process_frame
	await process_frame
	_check(desk.page=="Build","building catalog")
	await _capture("build")
	var catalog := desk.body.get_child(-1)
	_click(catalog.get_child(0).get_child(0).get_global_rect().get_center())
	_check(game.tool=="market" and game.hud.modal=="","market tool")
	_click(_world(27,1))
	_check(game.state.index_of("market")==2,"market placement")
	_button("undo")
	_check(game.state.sites.size()==2,"undo market")
	_click(_world(0,0),MOUSE_BUTTON_RIGHT)
	_button("map")
	await process_frame
	await process_frame
	_check(game.hud.map_open,"region map")
	await _capture("region")
	_click(_world(0,4))
	await process_frame
	await process_frame
	_check(not game.hud.map_open,"zoom from region")
	_button("help")
	_check(game.hud.modal == "help","open guide")
	await _capture("guide")
	_button("close")
	_button("road")
	await process_frame
	await process_frame
	_click(_world(10,30))
	_click(_world(28,30))
	_check(game.state.roads.size() == 3,"draw branch road")
	_button("remove")
	_click(_world(15,30))
	_check(game.state.roads.size() == 2,"remove branch road")
	_button("mill")
	_click(_world(0,19))
	_button("undo")
	_check(game.state.sites.size() == 2,"undo last plan")
	_button("fishery")
	_click(_world(10,-29))
	_button("farm")
	_click(_world(-26,-4))
	_button("granary")
	await process_frame
	await process_frame
	_check(game.tool == "granary","choose a plot")
	await _capture("survey")
	_click(_world(-16,20))
	_check(game.state.index_of("granary") >= 0,"place granary from camera ray")
	_check(game.selected == game.state.index_of("granary"),"inspect foundation")
	_button("priority")
	_check(game.state.priority >= 0,"set priority")
	await _capture("inspector")
	for plan in [["mill",0,19],["oven",20,0],["house",-30,20],["house",-44,20],["house",22,20],["house",35,20],["house",48,20],["house",-48,0]]:
		if game.tool != plan[0]:
			_button(plan[0])
		_click(_world(plan[1],plan[2]))
	_check(game.state.sites.size() == 13,"plan eleven buildings")
	_click(_world(0,0),MOUSE_BUTTON_RIGHT)
	_click(_world(0,0))
	_check(game.selected == game.state.index_of("yard"),"inspect yard")
	_button("plus")
	_check(game.state.sites[0].staff == 3,"add driver")
	_button("minus")
	_button("plus")
	_button("ship")
	_check(game.state.send_grain,"authorize levy")
	_button("3")
	_check(game.speed == 3,"start time")
	game._process(2)
	_button("pause")
	_check(game.speed == 0 and game.state.tick > 0,"pause time")
	_check(game.hud.selected_cart >= 0,"track a delivery")
	_button("cart")
	_check(game.following >= 0,"follow cart")
	_button("cart")
	game._command("home")
	_click(_world(0,0),MOUSE_BUTTON_RIGHT)
	for i in 15*Colony.TICKS:
		game.state.step()
	game._update_hud()
	await _capture("summer")
	_button("council")
	var paused := game.state.tick
	for tab in desk.TABS:
		desk.open(game.state,tab)
		await process_frame
		_check(desk.page==tab,"visit "+tab)
		if tab in ["Households","Supplies","Province","Defense","Government"]:
			await _capture(tab.to_lower())
	for i in game.state.sites.size():
		desk.open(game.state,"Site",i)
		await process_frame
		if i==game.state.index_of("farm"):
			await _capture("farm")
	game._leave_council("close|")
	_check(game.state.tick==paused,"council is paused")
	while game.state.tick < Colony.YEAR*Colony.TICKS-1:
		game.state.step()
	game._command("1")
	game._process(1.0)
	await process_frame
	await process_frame
	_check(game.hud.modal == "report","winter report")
	_check(not game.hud.labels.result.text.is_empty(),"show result")
	_check(game.state.succeeded(),"meet all four objectives")
	await _capture("report")
	_check(game.state.charters == 1,"charter awarded")
	_button("spring")
	_check(game.state.tick == 0 and game.state.year == 2,"continue into next year")
	_button("survey")
	await process_frame
	await process_frame
	_click(_world(100,100))
	_check(not game.state.expedition.is_empty(),"dispatch from region")
	_button("help")
	_button("new")
	_button("restart_now")
	_check(game.state.ready_to_found() and game.hud.modal == "","start over")
	game.state.found(Vector2.ZERO,"Settler")
	var display := game.state
	display.rules.households = 60
	var n := 0
	for key in display.civic.book.buildings:
		if n%8==0:
			display.build_road(Vector2(-110,30+n*3),Vector2(110,30+n*3))
		var lot := display._site(key,Vector2((n%8-4)*20,38+floori(n/8.0)*24))
		lot.built = true
		lot.staff = 1 if display.definitions[key].has("staff") else 0
		display.sites.append(lot)
		n += 1
	display._rebuild()
	for j in 2*Colony.TICKS:
		display.step()
	game._home()
	game._update_hud()
	display.civic.command(display,"muster","Spears")
	game.focus = Vector2(0,63)
	game.zoom = 93
	await process_frame
	await _capture("streets")
	game._command("council")
	for i in range(2,display.sites.size()):
		desk.open(display,"Site",i)
		await process_frame
	game._leave_council("close|")
	print("Colony playthrough failures: ",problems)
	quit(1 if problems else 0)
