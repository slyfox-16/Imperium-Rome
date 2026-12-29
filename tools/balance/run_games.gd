extends SceneTree
## Archived 4X campaign. Plays whole games with every power run by the computer and prints a
## report on pacing, economy and how often each power collapses.
##
##   godot --headless --path . --script res://tools/balance/run_games.gd -- --games=5 --turns=400
##
## Options: --games (default 3), --turns (default 400), --seed (first seed,
## default 1), --scenario (default the 509 BC world), --out (also write the
## report to this file).

const Campaign := preload("res://src/sim/campaign.gd")
const Content := preload("res://src/sim/content.gd")
const Diplomacy := preload("res://src/sim/diplomacy.gd")
const Trees := preload("res://src/sim/trees.gd")

## Powers the report follows by name; the rest are summed up together.
const WATCHED := ["rome", "carthage", "persia", "macedon", "ptolemies", "seleucids", "syracuse", "epirus", "parthians"]


func _init() -> void:
	var options := {"games": "3", "turns": "400", "seed": "1", "scenario": "", "out": ""}
	for argument in OS.get_cmdline_user_args():
		var pair: PackedStringArray = argument.trim_prefix("--").split("=")
		if pair.size() == 2 and options.has(pair[0]):
			options[pair[0]] = pair[1]
	var games := int(options["games"])
	var turns := int(options["turns"])
	var results: Array = []
	for game in games:
		results.append(_play(int(options["seed"]) + game, turns, options["scenario"]))
		print("game %d of %d done" % [game + 1, games])
	var report := _report(results, turns)
	print(report)
	if options["out"] != "":
		var file := FileAccess.open(options["out"], FileAccess.WRITE)
		file.store_string(report)
	quit()


func _play(game_seed: int, turns: int, scenario: String) -> Dictionary:
	var state: RefCounted = Campaign.new_campaign(game_seed) if scenario == "" else Campaign.new_campaign(game_seed, scenario)
	# Nobody is human: the computer plays Rome as well.
	state.player = ""
	var start := _cities(state)
	var wars_begun := 0
	var wars_before := {}
	var war_turns := 0
	var slowest := 0
	var began := Time.get_ticks_msec()
	for turn in turns:
		var before := Time.get_ticks_msec()
		state.end_turn()
		slowest = maxi(slowest, Time.get_ticks_msec() - before)
		var wars := {}
		for key in state.relations:
			if state.relations[key]["status"] == Diplomacy.WAR:
				wars[key] = true
				if not wars_before.has(key):
					wars_begun += 1
		war_turns += wars.size()
		wars_before = wars
	var end := _cities(state)
	var wealth: Array = []
	var known: Array = []
	var largest := 0
	for faction in end:
		wealth.append(int(state.stockpiles.get(faction, {}).get("wealth", 0)))
		var done := 0
		if state.research.has(faction):
			for tree in Trees.TREES:
				done += state.research[faction][tree]["done"].size()
		known.append(done)
	for id in state.cities:
		largest = maxi(largest, int(state.cities[id]["population"]))
	var starving := 0
	for id in state.cities:
		if int(state.cities[id].get("food_stored", 0)) < 0:
			starving += 1
	wealth.sort()
	known.sort()
	return {
		"seed": game_seed, "year": state.year, "start": start, "end": end,
		"wars_begun": wars_begun, "wars_at_once": float(war_turns) / maxi(1, turns),
		"ms_per_turn": float(Time.get_ticks_msec() - began) / maxi(1, turns), "slowest": slowest,
		"median_wealth": _median(wealth), "median_known": _median(known), "largest_city": largest,
		"rome_known": _known(state, "rome"), "rome_wealth": int(state.stockpiles.get("rome", {}).get("wealth", 0)),
		"milestones": state.world.get("milestones", {}).size(),
	}


func _report(results: Array, turns: int) -> String:
	var lines := PackedStringArray()
	lines.append("# Balance report")
	lines.append("")
	lines.append("%d games of %d turns, every power played by the computer." % [results.size(), turns])
	lines.append("")
	lines.append("## Pacing")
	lines.append("")
	lines.append("| Seed | Ends in | ms a turn | Slowest turn | Wars begun | Wars at once | Powers left | Largest city |")
	lines.append("|---|---|---|---|---|---|---|---|")
	for result in results:
		lines.append("| %d | %s | %.0f | %d | %d | %.1f | %d of %d | %d |" % [result["seed"], _year(result["year"]), result["ms_per_turn"], result["slowest"], result["wars_begun"], result["wars_at_once"], result["end"].size(), result["start"].size(), result["largest_city"]])
	lines.append("")
	lines.append("## Economy")
	lines.append("")
	lines.append("| Seed | Median treasury | Rome's treasury | Median nodes known | Rome's nodes known |")
	lines.append("|---|---|---|---|---|")
	for result in results:
		lines.append("| %d | %d | %d | %d | %d |" % [result["seed"], result["median_wealth"], result["rome_wealth"], result["median_known"], result["rome_known"]])
	lines.append("")
	lines.append("## Powers")
	lines.append("")
	lines.append("Cities at the end of each game (start in brackets). A power that holds none has collapsed.")
	lines.append("")
	var header := "| Power | Collapsed |"
	var rule := "|---|---|"
	for result in results:
		header += " Seed %d |" % result["seed"]
		rule += "---|"
	lines.append(header)
	lines.append(rule)
	for faction in WATCHED:
		var row := "| %s |" % Diplomacy.name_of(faction)
		var cells := ""
		var collapsed := 0
		var appeared := 0
		for result in results:
			var before := int(result["start"].get(faction, 0))
			var after := int(result["end"].get(faction, 0))
			if before > 0 or after > 0:
				appeared += 1
			if before > 0 and after == 0:
				collapsed += 1
			cells += " %d (%d) |" % [after, before]
		lines.append("%s %d of %d |%s" % [row, collapsed, results.size(), cells])
	lines.append("")
	var fallen := 0
	var began := 0
	var biggest := PackedStringArray()
	for result in results:
		var top := ""
		for faction in result["start"]:
			began += 1
			if not result["end"].has(faction):
				fallen += 1
		for faction in result["end"]:
			if top == "" or int(result["end"][faction]) > int(result["end"][top]):
				top = faction
		biggest.append("%s with %d cities (seed %d)" % [Diplomacy.name_of(top), int(result["end"][top]), result["seed"]])
	lines.append("Of all powers on the map at the start, %d%% were gone by the end." % (100 * fallen / maxi(1, began)))
	lines.append("Largest power at the end: %s." % ", ".join(biggest))
	lines.append("")
	return "\n".join(lines)


func _cities(state: RefCounted) -> Dictionary:
	var count := {}
	for id in state.cities:
		var owner: String = state.cities[id]["owner"]
		count[owner] = int(count.get(owner, 0)) + 1
	return count


func _known(state: RefCounted, faction: String) -> int:
	var done := 0
	if state.research.has(faction):
		for tree in Trees.TREES:
			done += state.research[faction][tree]["done"].size()
	return done


func _median(values: Array) -> int:
	return 0 if values.is_empty() else int(values[values.size() / 2])


func _year(year: int) -> String:
	return "%d BC" % -year if year < 0 else "AD %d" % year
