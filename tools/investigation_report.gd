extends SceneTree
## How different ways to play the Starlite case turn out, over many lab orders and every pair of detectives.
## godot --headless --path . --script res://tools/investigation_report.gd -- 20, or -- 20 b for the other telling

const Investigation := preload("res://src/investigation/investigation.gd")
const Player := preload("res://tools/investigation_player.gd")
const STYLES := ["careful", "mark_all", "mark_nothing", "intimidate", "confront_first", "no_bluff", "bluffer", "scene_first", "random"]
const SQUADS := [["cruz", "price"], ["cruz", "vega"], ["cruz", "bell"], ["price", "vega"], ["price", "bell"], ["vega", "bell"]]


func _initialize() -> void:
	var words := OS.get_cmdline_user_args()
	var seeds := int(words[0]) if not words.is_empty() else 20
	var version: String = words[1] if words.size() > 1 else ""
	var right: String = Investigation.Catalog.load_json("res://data/investigation/starlite_truth%s.json" % ("" if version == "" else "_" + version))["who"]
	print("%-15s %6s %6s %6s %6s %6s %6s %7s %7s %7s %7s" % ["style", "right", "wrong", "nobody", "let go", "search", "strong", "block", "threats", "warned", "badbluf"])
	for style: String in STYLES:
		var sum := {"right": 0, "wrong": 0, "nobody": 0, "let_go": 0, "search": 0, "strong": 0, "block": 0, "threats": 0, "warned": 0, "bad": 0}
		for squad: Array in SQUADS:
			for seed_ in seeds:
				var game: Investigation = Player.new(Investigation.new({"case": "starlite", "detectives": squad, "seed": seed_, "version": version, "events": true}), style).play()
				var who: String = game.ending["arrested"]
				sum["nobody" if who == "" else "right" if who == right else "wrong"] += 1
				sum["let_go"] += 1 if not game.released_from.is_empty() else 0
				sum["strong"] += 1 if game.record()["strength"] == "strong" else 0
				sum["search"] += 1 if not game.court["searches"].is_empty() else 0
				sum["block"] += game.ending["block"]
				sum["threats"] += game.court["threats"].size()
				sum["warned"] += 1 if game.warned.has(right) else 0
				sum["bad"] += game.court["bluffs"].filter(func(bluff: Dictionary) -> bool: return bluff["true"] == false).size()
		var games := float(SQUADS.size() * seeds)
		print("%-15s %5.0f%% %5.0f%% %5.0f%% %5.0f%% %5.0f%% %5.0f%% %7.1f %7.1f %6.0f%% %7.1f" % [style, 100 * sum["right"] / games, 100 * sum["wrong"] / games, 100 * sum["nobody"] / games, 100 * sum["let_go"] / games, 100 * sum["search"] / games, 100 * sum["strong"] / games,
			sum["block"] / games, sum["threats"] / games, 100 * sum["warned"] / games, sum["bad"] / games])
	quit()
