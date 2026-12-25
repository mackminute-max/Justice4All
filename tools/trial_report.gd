extends SceneTree
## How trials turn out, by how the investigation was played and how the trial was. Add "write" to refresh the ready-made cases for "Skip to a trial".
## godot --headless --path . --script res://tools/trial_report.gd -- 6

const Investigation := preload("res://src/investigation/investigation.gd")
const InvestigationPlayer := preload("res://tools/investigation_player.gd")
const Player := preload("res://tools/trial_player.gd")
const Trial := preload("res://src/trial/trial.gd")
const FIELD := ["careful", "mark_all", "mark_nothing", "intimidate", "confront_first", "bluffer"]
const STYLES := ["careful", "lazy", "bully", "bluffer", "overclaim", "hide", "random"]
const SQUADS := [["cruz", "price"], ["vega", "bell"], ["price", "bell"]]


func _initialize() -> void:
	var words := OS.get_cmdline_user_args()
	var seeds := int(words[0]) if not words.is_empty() else 6
	var right: String = Investigation.Catalog.load_json("res://data/investigation/starlite_truth.json")["who"]
	var kept := {"right": [], "wrong": []}
	print("%-15s %-6s %5s | guilty/hung/acquitted/dismissed for each trial style" % ["investigation", "arrest", "cases"])
	for field: String in FIELD:
		var files := {"right": [], "wrong": []}
		for squad: Array in SQUADS:
			for seed_ in seeds:
				var game: Investigation = InvestigationPlayer.new(Investigation.new({"case": "starlite", "detectives": squad, "seed": seed_}), field).play()
				if game.ending["arrested"] != "":
					files["right" if game.ending["arrested"] == right else "wrong"].append(game)
		for side: String in files:
			if files[side].is_empty():
				continue
			var row := []
			for style: String in STYLES:
				var sum := {"guilty": 0, "acquitted": 0, "dismissed": 0, "dropped": 0, "plea": 0}
				for game: Investigation in files[side]:
					var trial: Trial = Player.new(Trial.new(game), style).play()
					sum[trial.outcome] = sum.get(trial.outcome, 0) + 1
					if "why" in words:
						print(trial.defendant, " ", style, " ", trial.outcome, " strength ", trial.strength(), " ", trial._weigh(trial.defendant, trial._counting())["total"], " rival ", trial.rival(), " hurt ", trial.hurt, " gained ", trial.gained, " trust ", trial.trust, " caught ", trial.caught, " heard ", trial.admitted.keys())
				row.append("%s %d/%d/%d/%d" % [style, sum["guilty"], sum["dropped"], sum["acquitted"], sum["dismissed"]] + ("+%d" % sum["plea"] if sum["plea"] > 0 else ""))
			print("%-15s %-6s %5d | %s" % [field, side, files[side].size(), "  ".join(row)])
			if field in ["careful", "bluffer", "intimidate", "mark_all", "mark_nothing"]:
				kept[side].append(files[side][kept[side].size() * 4 % files[side].size()].to_save())
	if "write" in words:
		var out := FileAccess.open("res://data/trial/starlite_ready.json", FileAccess.WRITE)
		out.store_string(JSON.stringify(kept["right"].slice(0, 3) + kept["wrong"].slice(0, 3)) + "\n")
	quit()
