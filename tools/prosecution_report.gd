extends SceneTree
## Prints how the finished investigations do in court: godot --headless --script res://tools/prosecution_report.gd -- 20

const Catalog := preload("res://src/io/catalog.gd")
const Player := preload("res://tools/prosecution_player.gd")
const Trial := preload("res://src/prosecution/trial.gd")


func _initialize() -> void:
	var runs := int(OS.get_cmdline_user_args()[0]) if not OS.get_cmdline_user_args().is_empty() else 20
	var cases: Array = Catalog.load_json("res://data/trial/starlite_ready.json")
	for number in cases.size():
		var game := Trial.new(Trial.Investigation.restore(cases[number]))
		print("%d. %s, %s. Defense: %s. Witnesses: %s. Promises: %s" % [number + 1, game.title_of(game.defendant), game.charge, game.defense.version["id"], ", ".join(game.order), ", ".join(game.promises)])
		for skill: String in ["good", "plain", "random"]:
			var count := {}
			var steps := 0
			var lean := 0
			for run in runs:
				var trial := Trial.new(Trial.Investigation.restore(cases[number]))
				Player.new(trial, skill, run).play()
				count[trial.outcome] = count.get(trial.outcome, 0) + 1
				steps += trial.commands.size()
				if trial.votes.has("first"):
					lean += trial.votes["first"].values().reduce(func(a: int, b: int) -> int: return a + b, 0) / 6
			print("   %-7s %s  steps %d  lean %d" % [skill, count, steps / runs, lean / runs])
	quit()
