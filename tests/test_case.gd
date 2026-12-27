extends "res://tests/suite.gd"
## What the rebuilt investigation adds: exact first words, what people were shown first, and the comic pages.

const Catalog := preload("res://src/io/catalog.gd")
const Investigation := preload("res://src/investigation/investigation.gd")
const Pages := preload("res://ui/case/pages.gd")
const Player := preload("res://tools/investigation_player.gd")
const Trial := preload("res://src/prosecution/trial.gd")

const CASE := "starlite"


func _at_the_scene() -> Investigation:
	var game := Investigation.new({"case": CASE, "detectives": ["cruz", "price"], "seed": 1})
	_do(game, [{"type": "roles", "roles": {"cruz": "canvass", "price": "search"}}, {"type": "approach", "detective": "cruz", "person": "nora"}])
	return game


func _do(game: Investigation, steps: Array) -> void:
	for step: Dictionary in steps:
		equal(game.dispatch(step), "", str(step))


func _say(verb: String, card: String, statement := "") -> Dictionary:
	return {"type": "talk", "by": "cruz", "verb": verb, "card": card, "statement": statement}


func test_case_first_words_stay_on_file() -> void:
	var game := _at_the_scene()
	_do(game, [_say("ask", "t_robber")])
	var first: Dictionary = game.first_words["s_nora_tall"]
	equal([first["by"], first["verb"], first["block"], first["shown"]], ["cruz", "ask", 0, []], "who asked, how and when")
	equal(first["asked"], game.people["nora"]["log"][0]["said"], "and the exact question")
	_do(game, [{"type": "inventory", "area": "office"}, {"type": "look", "item": "i_drawer"}, _say("ask", "i_drawer"), _say("pin", "t_robber")])
	equal(game.replaced["s_nora_tall"], "s_nora_kneeling", "a sharper answer takes over")
	ok("s_nora_tall" in game.case_file and "s_nora_kneeling" in game.case_file, "and both stay on file")
	equal(game.first_words["s_nora_kneeling"]["shown"], ["i_drawer"], "by then she had been shown the drawer")
	equal(game.told["nora"].size(), 1, "topics don't count as something she was shown")
	equal(game.first_words["s_nora_tall"], first, "nothing rewrites the first words")


func test_case_a_second_click_does_nothing() -> void:
	var game := _at_the_scene()
	var click := _say("ask", "t_robbery").merged({"at": game.commands.size()})
	equal(game.dispatch(click), "", "the first click counts")
	var patience: int = game.people["nora"]["patience"]
	ok(game.dispatch(click) != "", "the second is refused")
	equal(game.people["nora"]["patience"], patience, "and costs nothing")
	ok(not game.commands.back().has("at"), "the save doesn't keep the count")


## A version shows the newest wording, and only what has been said.
func test_case_versions_follow_the_file() -> void:
	var game := _at_the_scene()
	equal(Pages.story(game, "nora"), [], "nothing said, nothing drawn")
	_do(game, [_say("ask", "t_robber")])
	equal(Pages.story(game, "nora").map(func(entry: Array) -> String: return entry[0]), ["s_nora_tall"], "one part")
	_do(game, [_say("pin", "t_robber"), _say("ask", "t_robbery")])
	equal(Pages.story(game, "nora").map(func(entry: Array) -> String: return entry[0]), ["s_nora_robbery", "s_nora_kneeling"], "the changed part is redrawn")
	for panel: Dictionary in Pages.version(game, Pages.story(game, "nora"), false)[0]["panels"]:
		ok(panel["who"].begins_with("Nora Pell"), "every panel says whose version it is")


## The panel rules, checked on the case's own data.
func test_case_panels_follow_the_rules() -> void:
	var data := Investigation.load_case(CASE)
	var banned := RegEx.create_from_string("(?i)\\b(hands?|gloves?|shoes?|cars?|vans?|doors?|afraid|angry|scared|sad)\\b")
	ok(data["intro"].size() == 8, "two pages of four panels")
	for panel: Dictionary in data["intro"]:
		ok(banned.search(panel["see"] + " " + panel["words"]) == null, "the intro gives something away: %s" % panel["see"])
	var names := []
	for id: String in data["people"]:
		names.append(str(data["cards"][id]["title"]).get_slice(" ", 1))
	for person: String in data["versions"]:
		equal(data["versions"][person].size(), 3, "%s has three parts" % person)
		for part: Array in data["versions"][person]:
			for entry: Array in part:
				equal(data["cards"].get(entry[0], {}).get("by", ""), person, "%s is theirs" % entry[0])
				ok(entry[1].get("see", "") != "" and (entry[1].has("room") or entry[1].has("mood") or entry[1].has("moment") or entry[1].has("prop")), "%s has a picture and says what it is" % entry[0])
				for name_: String in names:
					ok(name_ not in entry[1]["see"], "%s names somebody the figure can't be known to be" % entry[0])


func test_case_opening_is_complete() -> void:
	var opening: Dictionary = Catalog.load_json("res://data/campaign/opening.json")
	equal(opening["pages"].size(), 5, "five pages")
	for page: Dictionary in Pages.opening(opening):
		equal(page["panels"].size(), 5, "five panels on %s" % page["title"])
		equal(page["frames"].size(), 5, "a frame for every panel on %s" % page["title"])
		for i in page["frames"].size():
			var at := Rect2(page["frames"][i][0], page["frames"][i][1], page["frames"][i][2], page["frames"][i][3])
			ok(Rect2(0, 60, 1280, 594).encloses(at), "frame %d of %s is on the page and clear of the buttons" % [i + 1, page["title"]])
			for j in i:
				ok(not at.intersects(Rect2(page["frames"][j][0], page["frames"][j][1], page["frames"][j][2], page["frames"][j][3])), "frames %d and %d of %s don't overlap" % [j + 1, i + 1, page["title"]])
		for panel: Dictionary in page["panels"]:
			ok(panel.get("see", "") != "" and (panel.has("moment") or panel.has("cast") or panel.get("front_page") is Dictionary), "every panel has a picture and says what it is")
	var detectives: Dictionary = Catalog.load_json("res://data/investigation/rules.json")["detectives"]
	for id: String in opening["roll_call"]["on_duty"]:
		ok(detectives.has(id), "%s is on the roll" % id)


func test_case_data_is_complete() -> void:
	var data := Investigation.load_case(CASE)
	var rules: Dictionary = Investigation.new({"case": CASE, "detectives": ["cruz", "price"], "seed": 1}).rules
	for by: String in rules["detectives"]:
		ok(data["arrives"].get(by, "") != "", "%s says something at the scene" % by)
	for area: String in data["scene"]["areas"]:
		equal(data["rooms"].get(area, []).size(), 2, "%s has a picture" % area)
	for person: String in data["people"]:
		equal(data["sits"].get(person, []).size(), 2, "%s sits somewhere" % person)
		ok(data["versions"].has(person), "%s has a version" % person)
		for by: String in rules["detectives"]:
			ok(data["people"][person]["opinions"].has(by), "%s has a view of %s" % [by, person])
	for later: String in data["later"]:
		for old: String in data["later"][later]:
			equal(data["cards"][later]["by"], data["cards"][old]["by"], "%s replaces their own words" % later)


## The rules and the screens can't leak what they never read.
func test_case_nobody_reads_the_truth() -> void:
	for folder: String in ["res://src/investigation", "res://src/prosecution", "res://ui/case", "res://ui/look", "res://ui/court"]:
		for file: String in DirAccess.get_files_at(folder):
			if file.ends_with(".gd"):
				ok("_truth" not in FileAccess.get_file_as_string("%s/%s" % [folder, file]), "%s reads the truth" % file)


## Whoever is arrested, the courtroom opens, and it opens the same way from a save.
func test_case_every_arrest_reaches_court() -> void:
	var tried := {}
	for style: String in ["careful", "bluffer", "random", "intimidate"]:
		for seed_ in 6:
			var pair: Array = [["cruz", "price"], ["vega", "bell"]][seed_ % 2]
			var game: Investigation = Player.new(Investigation.new({"case": CASE, "detectives": pair, "seed": seed_}), style).play()
			var again: Investigation = Investigation.restore(Catalog.integers(JSON.parse_string(JSON.stringify(game.to_save()))))
			ok(JSON.stringify(again.record()) == JSON.stringify(game.record()), "the same choices give the same file")
			var who: String = game.ending.get("arrested", "")
			if who == "":
				continue
			tried[who] = true
			var trial := Trial.new(game)
			equal(trial.defendant, who, "the trial is of whoever was arrested")
			equal(trial.dispatch({"type": "team", "team": ["cole", "grant"]}), "", "two prosecutors take it")
			var charges: Array = trial.rules["charges"].keys().filter(trial.pre.can_file)
			ok(not charges.is_empty(), "and there's something to charge")
			equal(trial.dispatch({"type": "charge", "charge": charges[0]}), "", "which can be filed")
	ok(tried.size() >= 1, "somebody was arrested")
