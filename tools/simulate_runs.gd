extends SceneTree
## Plays whole runs, from the crime scene to the verdict, and prints the outcomes.
## godot --headless --path . --script res://tools/simulate_runs.gd -- 300

const Player := preload("res://tools/field_player.gd")
const Run := preload("res://src/run/run.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var count := int(args[0]) if not args.is_empty() else 300
	for mode: String in ["story", "standard", "expert"]:
		for style: String in ["informed", "suspicious", "random"]:
			var tally := {}
			var points := 0
			for i in count:
				var run := Run.new({"seed": i, "mode": mode, "detectives": ["bell", "cruz"], "attorneys": ["reyes", "cole"]})
				Player.new(run, style).finish()
				var key := "%s %s" % [run.defendant, run.disposition]
				tally[key.strip_edges()] = tally.get(key.strip_edges(), 0) + 1
				points += run.score()["total"]
			print("%-9s %-10s average score %d  %s" % [mode, style, points / count, tally])
	quit()
