extends "res://tests/colony_playthrough.gd"
## A real UI pass through the curved street and recruitment controls.

func _press_text(panel: Node, label: String) -> void:
	for b in panel.find_children("*","Button",true,false):
		if b.text==label:
			_click(b.get_global_rect().get_center())
			return
	_check(false,"Missing "+label)


func _play() -> void:
	game = Entry.instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	_button("Settler")
	_click(_world(0,0))
	_button("settle")
	await process_frame
	await process_frame
	_button("council")
	await process_frame
	await process_frame
	var desk := game.hud.council
	_press_text(desk.menu,"Build")
	await process_frame
	await process_frame
	_press_text(desk.body,"Curved street")
	_check(game.tool=="vicus","survey active")
	game.focus = Vector2(78,20)
	game.angle = 0
	game.zoom = 105
	await process_frame
	await process_frame
	_click(_world(52,10))
	_click(_world(120,10))
	_check(game.street_end.is_finite(),"street end chosen")
	var motion := InputEventMouseMotion.new()
	motion.position = _world(85,34)
	root.push_input(motion,true)
	await process_frame
	await _capture("survey_preview")
	_click(_world(85,34))
	_check(game.state.sites.size()==6,"four street homes")
	for n in 96*6:
		game.state.step()
	_check(game.state.housing()==8,"all built")
	game.view.refresh(game.state)
	game._update_hud()
	game.zoom = 84
	game.focus = Vector2(90,24)
	game.angle = 2.84
	await process_frame
	await _capture("vicus")
	_button("council")
	await process_frame
	await process_frame
	_press_text(desk.menu,"Households")
	await process_frame
	await process_frame
	_press_text(desk.body,"Levy spears")
	await process_frame
	await process_frame
	_check(game.state.civic.d.militia.size()==1,"called reserve family")
	await _capture("levy")
	_press_text(desk.menu,"Defense")
	await process_frame
	await process_frame
	await _capture("garrison")
	_press_text(desk.body,"Stand down")
	_check(game.state.civic.d.militia.is_empty(),"stand down")
	game._leave_council("close|")
	game._command("council")
	desk.settings.large = true
	desk.open(game.state,"Households")
	await process_frame
	await process_frame
	_check(desk.body.size.x<=desk.scroll.size.x,"large text fits census")
	await _capture("large")
	game._leave_council("close|")
	game._command("parcel")
	game.focus = Vector2(-30,22)
	game.angle = 0
	game.zoom = 79
	await process_frame
	await process_frame
	for point in [[-47,15],[-21,16],[-20,32],[-35,37],[-47,33],[-47,15]]:
		_click(_world(point[0],point[1]))
	_check(game.state.sites.back().kind=="farm","manual field")
	for n in 192:
		game.state.step()
	game.view.refresh(game.state)
	game._update_hud()
	_click(_world(-45,30))
	_check(game.selected==game.state.sites.size()-1,"select field at its far edge")
	await _capture("field")
	# The original scene covers earning a charter. Inject the same outcome
	# here to exercise the assembly without playing a second full year.
	game.state.delivered = int(game.state.rules.requisition)
	game._command("council")
	await process_frame
	await process_frame
	await _capture("assembly")
	_press_text(desk.body,"Port   ·   Last sailing")
	_check(game.state.frontier.data.pledge=="Port","accepted obligation")
	await process_frame
	await _capture("last_sailing")
	game._leave_council("close|")
	game._command("restart_now")
	_check(game.state.ready_to_found(),"clean restart")
	print("Colonia playthrough failures: ",problems)
	quit(int(problems>0))
