extends SceneTree
## Plays the investigations that the courtroom can be tried with by itself, and files each one as it stood at the arrest:
## godot --headless --path . --script res://tools/make_ready.gd
## Run it again whenever the shape of an investigation changes, or what people say in one.

const Investigation := preload("res://src/investigation/investigation.gd")
const Player := preload("res://tools/investigation_player.gd")
const CaseHost := preload("res://ui/case/host.gd")
const PATH := "res://data/prosecution/starlite_ready.json"
## Who is charged, how it was played, and which telling of the case it was. "needs" is something that has to be true of the file.
const WANTED := [
	{"who": "dutton", "style": "careful", "needs": "denny"},
	{"who": "dutton", "style": "mark_all", "needs": "lab"},
	{"who": "dutton", "style": "mark_nothing", "needs": ""},
	{"who": "denny", "style": "mark_all", "needs": "denny", "hurry": 3},
	{"who": "denny", "style": "mark_nothing", "needs": ""},
	{"who": "denny", "style": "intimidate", "needs": "threat", "squad": ["price", "bell"]},
	{"who": "skip", "style": "bluffer", "needs": ""},
	{"who": "skip", "style": "mark_all", "needs": "search", "version": "b"},
	{"who": "dutton", "style": "mark_all", "needs": "", "version": "b"},
	{"who": "denny", "style": "mark_nothing", "needs": "", "version": "b"},
	{"who": "manny", "style": "mark_all", "needs": "", "version": "m"},
	# The other pairings, so that every detective takes the stand in some file.
	{"who": "manny", "style": "intimidate", "needs": "", "version": "m", "squad": ["vega", "bell"]},
	{"who": "dutton", "style": "careful", "needs": "", "squad": ["cruz", "vega"]},
	{"who": "skip", "style": "mark_all", "needs": "", "version": "b", "squad": ["cruz", "bell"]},
	{"who": "denny", "style": "intimidate", "needs": "threat", "squad": ["price", "vega"]},
]
const KEPT := ["phase", "block", "case_file", "places", "inventoried", "looked", "marked", "rush", "released", "site", "finished", "cleaned", "consents", "press", "lab", "reports", "results", "lifts",
	"cards", "matches", "requests", "requested", "requests_left", "favors", "people", "stances", "boards", "warned", "submitted", "court", "ending", "arrest", "released_from", "hearings", "until", "warrants", "refusals", "first_words", "told", "replaced"]


func _initialize() -> void:
	var files := []
	for want: Dictionary in WANTED:
		if want.get("version", "") not in CaseHost.VERSIONS:
			continue
		var found := {}
		for seed_ in 60:
			var player := Player.new(Investigation.new({"case": "starlite", "detectives": want.get("squad", ["cruz", "price"]), "seed": seed_, "version": want.get("version", "")}), want["style"])
			player.only = want["who"]
			player.hurry = want.get("hurry", 1)
			var game: Investigation = player.play()
			if game.ending.get("arrested", "") == want["who"] and "s_nora_robbery" in game.case_file and _fits(game, want):
				found = {"setup": game.setup, "commands": [], "filed": {}}
				for key: String in KEPT:
					found["filed"][key] = game.get(key)
				break
		print("%s, %s%s: %s" % [want["who"], want["style"], ", %s" % want["version"] if want.has("version") else "", "nothing fits" if found.is_empty() else "seed %d, %d in the file, %s" % [found["setup"]["seed"], found["filed"]["case_file"].size(), found["filed"]["arrest"]["strength"]]])
		if found.is_empty():
			quit(1)
			return
		files.append(found)
	var out := FileAccess.open(PATH, FileAccess.WRITE)
	out.store_string(JSON.stringify(files))
	out.close()
	quit()


static func _fits(game: Investigation, want: Dictionary) -> bool:
	match want["needs"]:
		"lab": return game.results.has("i_tape")
		"threat": return game.people["denny"]["log"].any(func(entry: Dictionary) -> bool: return entry["verb"] == "intimidate" and not entry["gives"].is_empty())
		"search": return "w_sbag" in game.case_file
		"denny": return want["who"] == "dutton" and "w_bag" in game.case_file or want["who"] == "denny" and not game.lab.is_empty()
	return true
