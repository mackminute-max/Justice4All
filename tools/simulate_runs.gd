extends SceneTree
## Plays whole runs, from the crime scene to the verdict, and prints the outcomes.
## godot --headless --path . --script res://tools/simulate_runs.gd -- coral_court 200

const Player := preload("res://tools/field_player.gd")
const Run := preload("res://src/run/run.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var case_id: String = args[0] if args.size() > 0 else "blue_marlin"
	var count := int(args[1]) if args.size() > 1 else 200
	var squad: Array = ["bell", "cruz"] if case_id == "blue_marlin" else ["price", "cruz"]
	for mode: String in ["story", "standard", "expert"]:
		for style: String in ["informed", "suspicious", "random"]:
			var tally := {}
			var points := 0
			for i in count:
				var run := Run.new({"case": case_id, "seed": i, "mode": mode, "detectives": squad, "attorneys": ["reyes", "cole"], "extras": []})
				Player.new(run, style).finish()
				var key := ("%s %s" % [run.defendant, run.disposition]).strip_edges()
				tally[key] = tally.get(key, 0) + 1
				points += run.score()["total"]
			print("%-9s %-10s average score %d  %s" % [mode, style, points / count, tally])
	quit()
