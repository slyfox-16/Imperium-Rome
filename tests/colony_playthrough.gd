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
	_button("help")
	_check(game.hud.modal == "help","open guide")
	await _capture("guide")
	_button("close")
	_button("road")
	await process_frame
	await process_frame
	_click(_world(2,36))
	_click(_world(28,36))
	_check(game.state.roads.size() == 5,"draw branch road")
	_button("remove")
	_click(_world(15,36))
	_check(game.state.roads.size() == 4,"remove branch road")
	_button("mill")
	_click(_world(13,-5))
	_button("undo")
	_check(game.state.sites.size() == 7,"undo last plan")
	_button("granary")
	await process_frame
	await process_frame
	_check(game.tool == "granary","choose a plot")
	await _capture("survey")
	_click(_world(25,14))
	_check(game.state.index_of("granary") >= 0,"place granary from camera ray")
	_check(game.selected == game.state.index_of("granary"),"inspect foundation")
	_button("priority")
	_check(game.state.priority >= 0,"set priority")
	await _capture("inspector")
	for plan in [["mill",13,-5],["oven",-35,-4],["house",-37,14],["house",-50,14],["house",40,14],["house",54,14]]:
		if game.tool != plan[0]:
			_button(plan[0])
		_click(_world(plan[1],plan[2]))
	_check(game.state.sites.size() == 14,"plan all seven buildings")
	_click(_world(0,0),MOUSE_BUTTON_RIGHT)
	_click(_world(-10,15))
	_check(game.selected == game.state.index_of("yard"),"inspect yard")
	_button("plus")
	_check(game.state.sites[1].staff == 3,"add driver")
	_button("minus")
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
	_button("restart")
	_button("restart_now")
	_check(game.state.tick == 0 and game.hud.modal == "","start over")
	print("Colony playthrough failures: ",problems)
	quit(1 if problems else 0)
