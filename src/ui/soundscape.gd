extends Node
## Small deterministic nonmusical effects. Each stream is built once.
var silent := DisplayServer.get_name()=="headless"
var surf := AudioStreamPlayer.new()
var alert := AudioStreamPlayer.new()
var hammer := AudioStreamPlayer3D.new()
var wheels := AudioStreamPlayer3D.new()
var steps := AudioStreamPlayer3D.new()
var last_day := -1
var timer := 0.0
var last_focus := Vector2.ZERO


static func clip(kind: String, seconds: float, loop := false) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4112
	const RATE := 22050
	var length := int(RATE*seconds)
	var bytes := PackedByteArray()
	bytes.resize(length*2)
	var low := 0.0
	var deep := 0.0
	for k in length:
		var t := float(k)/RATE
		var noise := rng.randf_range(-1,1)
		low = lerpf(low,noise,0.23)
		deep = lerpf(deep,low,0.045)
		var sample := 0.0
		match kind:
			"sea":
				sample = (low*0.38+deep*1.6)*(0.58+0.32*sin(t*TAU*2/seconds)+0.09*sin(t*TAU*5/seconds))
			"iron":
				sample = 0.36*noise*exp(-105*t)+0.15*(sin(5340*t)+0.52*sin(8592*t)+0.3*sin(14090*t))*exp(-10*t)
			"axle":
				var beat := fmod(t,0.31)
				sample = deep*1.2 + low*exp(-23*beat)+0.09*sin(1120*t+5*sin(21*t))*exp(-10*beat)
			"steps":
				sample = (deep*1.6+low*0.4)*exp(-17*t)
			"horn":
				sample = (0.22*sin(919*t+sin(28*t))+0.16*sin(1870*t)+0.16*low)*sin(PI*t/seconds)
		var ramp := minf(1,minf(t,seconds-t)*300)
		bytes.encode_s16(k*2,roundi(clampf(sample*ramp,-0.85,0.85)*32767))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = bytes
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = length
	return stream


func _ready() -> void:
	for bus in ["Colony ambience","Colony effects"]:
		if AudioServer.get_bus_index(bus)<0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count-1,bus)
	for player in [surf,alert,hammer,wheels,steps]:
		add_child(player)
		player.bus = "Colony ambience" if player==surf else "Colony effects"
		if player is AudioStreamPlayer3D:
			player.unit_size = 18.0
			player.max_distance = 165.0
	surf.stream = clip("sea",6.0,true)
	hammer.stream = clip("iron",0.53)
	wheels.stream = clip("axle",1.24,true)
	steps.stream = clip("steps",0.22)
	alert.stream = clip("horn",0.61)
	if not silent:
		surf.play()


func _exit_tree() -> void:
	for player in [surf,alert,hammer,wheels,steps]:
		player.stop()


func update(t, view, focus: Vector2, delta: float, playing: bool, prefs: Dictionary) -> void:
	if silent:
		return
	AudioServer.set_bus_volume_linear(AudioServer.get_bus_index("Colony ambience"),prefs.ambience*0.01)
	AudioServer.set_bus_volume_linear(AudioServer.get_bus_index("Colony effects"),prefs.effects*0.01)
	surf.volume_db = lerpf(-12,-40,smoothstep(-40,95,focus.y))
	timer -= delta
	if last_focus.distance_to(focus)>0.38 and not steps.playing and view.env.fog_density>0.00082:
		steps.position = Vector3(focus.x,0.5,focus.y)
		steps.play()
		last_focus = focus
	var rolling := false
	if playing and not t.ready_to_found():
		var day: int = t.civic.date(t)
		if day!=last_day and day==t.civic.d.raid-3 and t.civic.d.options.raids!="Off":
			alert.play()
		last_day = day
		for i in t.carts.size():
			if t.carts[i].job and not t.blocked(t.carts[i]):
				wheels.position = view.wagons[i].position
				rolling = true
				break
		if timer<=0:
			timer = 1.74
			for i in t.civic.ids("forge")+t.civic.ids("smith"):
				var site: Dictionary = t.sites[i]
				if site.staff and not site.damage and site.output_today:
					hammer.position = Vector3(site.pos[0],2,site.pos[1])
					hammer.play()
					break
	if rolling!=wheels.playing:
		if rolling:
			wheels.play()
		else:
			wheels.stop()
