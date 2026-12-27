extends SceneTree
## Prints how the finished investigations do in court: godot --headless --script res://tools/prosecution_report.gd -- 20
## Add "court" to skip the pretrial stages, or "fair" or "cheap" to offer pleas along the way.

const Catalog := preload("res://src/io/catalog.gd")
const Player := preload("res://tools/prosecution_player.gd")
const Trial := preload("res://src/prosecution/trial.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var runs := int(args[0]) if not args.is_empty() else 20
	var full := "court" not in args
	var deals := "fair" if "fair" in args else "cheap" if "cheap" in args else "never"
	var cases: Array = Catalog.load_json("res://data/prosecution/starlite_ready.json")
	for number in cases.size():
		var game := Trial.new(Trial.Investigation.restore(cases[number]))
		game.dispatch({"type": "begin", "team": ["cole", "grant"]})
		print("%d. %s, %s. Defense: %s. Strength: %d. Motions: %s" % [number + 1, game.title_of(game.defendant), game.charge, game.defense.version["id"], game.pre.strength(), ", ".join(game.pre.motions.map(func(motion: Dictionary) -> String: return "%s %s" % [motion["id"], motion["ruling"]]))])
		for skill: String in ["good", "plain", "random"]:
			var count := {}
			var steps := 0
			var lean := 0
			for run in runs:
				var trial := Trial.new(Trial.Investigation.restore(cases[number]))
				Player.new(trial, skill, run, full, deals).play()
				count[trial.outcome] = count.get(trial.outcome, 0) + 1
				steps += trial.commands.size()
				if trial.votes.has("first"):
					lean += trial.votes["first"].values().reduce(func(a: int, b: int) -> int: return a + b, 0) / 6
			print("   %-7s %s  steps %d  lean %d" % [skill, count, steps / runs, lean / runs])
	quit()
