extends SceneTree
## Smoke-test a fixed opening without granting resources or touching saves.
const Town := preload("res://src/sim/colony.gd")
const PLANS := [["fishery",10,-29],["farm",-26,-4],["granary",-16,20],
	["mill",0,19],["oven",20,0],["house",-30,20],["house",-44,20],
	["house",22,20],["house",35,20],["house",48,20],["house",-48,0]]


func _init() -> void:
	print("Difficulty | Day | Housed | Missed meals | Grain sent | Seed | Outcome")
	var failures := 0
	for level in ["Settler","Magistrate","Frontier"]:
		var t := Town.new(true)
		t.found(Vector2.ZERO,level)
		t.assign(0,1)
		for plan in PLANS:
			var error := t.place(plan[0],Vector2(plan[1],plan[2]))
			if error:
				push_error(level+" "+plan[0]+" "+error)
				quit(1)
				return
		t.toggle_shipping()
		while not t.finished():
			t.step()
		failures += int(not t.succeeded())
		var result := "Passed" if t.succeeded() else ("Abandoned" if t.abandoned() else "Shortfall")
		print("%s | %d | %d/%d | %d | %d/%d | %d | %s" % [level,t.day(),
			mini(t.housing(),t.rules.households),t.rules.households,t.hungry,t.delivered,
			t.rules.requisition,t.total("grain","granary"),result])
	print("Colony comparison complete")
	quit(int(failures>0))
