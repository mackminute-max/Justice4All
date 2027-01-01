extends "res://tests/suite.gd"
## What the rebuilt investigation adds: exact first words, what people were shown first, and the comic pages.

const Catalog := preload("res://src/io/catalog.gd")
const Investigation := preload("res://src/investigation/investigation.gd")
const Pages := preload("res://ui/case/pages.gd")
const Player := preload("res://tools/investigation_player.gd")
const Look := preload("res://ui/look/look.gd")
const Summary := preload("res://src/investigation/summary.gd")
const Transition := preload("res://ui/look/transition.gd")
const Trial := preload("res://src/prosecution/trial.gd")

const CASE := "starlite"


func _at_the_scene() -> Investigation:
	var game := Investigation.new({"case": CASE, "detectives": ["cruz", "price"], "seed": 1})
	_do(game, [{"type": "roles", "roles": {"cruz": "canvass", "price": "search"}}, {"type": "approach", "detective": "cruz", "person": "nora"}])
	return game


func _do(game: Investigation, steps: Array) -> void:
	for step: Dictionary in steps:
		equal(game.dispatch(step), "", str(step))
		answer(game)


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


## A summary has the newest wording, and only what has been said.
func test_case_summaries_follow_the_file() -> void:
	var game := _at_the_scene()
	ok(Summary.is_empty(Summary.whole(game, "nora")), "nothing said, nothing written")
	_do(game, [_say("ask", "t_robber")])
	var tall := Summary.sentence(game, "s_nora_tall")
	equal(Summary.whole(game, "nora")["paragraphs"], [tall], "one sentence")
	var before := Summary.mark(game, "nora")
	_do(game, [_say("pin", "t_robber"), _say("ask", "t_robbery")])
	var page := Summary.since(game, "nora", before)
	ok(not " ".join(page["paragraphs"]).contains(tall), "the next page doesn't say it again")
	ok(" ".join(page["paragraphs"]).contains(Summary.sentence(game, "s_nora_robbery")), "and has what's new")
	equal(page["by"], ["cruz"], "it says who asked")
	for id: String in page["learned"]:
		ok(id in game.case_file or id in game.places, "%s was learned" % id)
		ok(game.data["cards"].get(id, {}).get("kind", "") != "statement", "%s is no statement" % id)
	# What they say differently later is put beside what they said first.
	game.replaced["s_nora_tall"] = "s_nora_robbery"
	equal(Summary.since(game, "nora", before)["changed"], [{"before": tall, "now": Summary.sentence(game, "s_nora_robbery")}], "before and now")
	ok(not " ".join(Summary.whole(game, "nora")["paragraphs"]).contains(tall), "the whole story only has the newest")
	game.replaced.erase("s_nora_tall")
	game.people["nora"]["broken"].append("s_nora_tall")
	equal(Summary.since(game, "nora", before)["back"], [tall], "taken back")


## Everybody with a summary has one sentence for everything they can say, in every telling.
func test_case_summaries_are_complete() -> void:
	var file: Dictionary = Catalog.load_json("res://data/investigation/starlite_summaries.json")
	equal(file["order"].size(), 8, "eight people have one")
	for version: String in ["", "b", "m"]:
		var game := Investigation.new({"case": CASE, "detectives": ["cruz", "price"], "seed": 1, "version": version})
		for person: String in file["order"]:
			var order := []
			for part: Array in file["order"][person]:
				order.append_array(part)
			for id: String in game.data["cards"]:
				var info: Dictionary = game.data["cards"][id]
				if info["kind"] == "statement" and info.get("by", "") == person:
					equal(order.count(id), 1, "%s has one place" % id)
					var words := Summary.sentence(game, id)
					ok(words.ends_with(".") or words.ends_with("\""), "%s is a sentence" % id)
					ok(not words.contains("—") and not words.begins_with("I ") and not words.contains(" my "), "%s is in the detectives' words" % id)


## The next picture of Miami is never one the player has just seen, until they've all been by.
func test_case_transitions_take_turns() -> void:
	Transition._read = true  # leaves the player's own list alone
	Transition.seen = []
	var all: Array = Catalog.load_json("res://data/transitions.json")["pictures"]
	var drawn := []
	for turn in all.size():
		drawn.append(Transition.draw_one("day" if turn % 2 else "night")["picture"])
	drawn.sort()
	for i in range(1, drawn.size()):
		ok(drawn[i] != drawn[i - 1], "%s came once" % drawn[i])
	var last: String = Transition.seen.back()
	ok(Transition.draw_one("day")["picture"] != last, "and not twice in a row")
	for one: Dictionary in all:
		ok(ResourceLoader.exists("res://art/transitions/%s.png" % one["picture"]) and one["light"] in ["day", "night"], "%s is there" % one["picture"])


## The panel rules, checked on the case's own data.
func test_case_panels_follow_the_rules() -> void:
	var data := Investigation.load_case(CASE)
	var banned := RegEx.create_from_string("(?i)\\b(hands?|gloves?|shoes?|cars?|vans?|doors?|afraid|angry|scared|sad)\\b")
	ok(data["intro"].size() == 8, "two pages of four panels")
	for panel: Dictionary in data["intro"]:
		ok(banned.search(panel["see"] + " " + panel["words"]) == null, "the intro gives something away: %s" % panel["see"])


func test_case_opening_is_complete() -> void:
	var opening: Dictionary = Catalog.load_json("res://data/campaign/opening.json")
	equal(opening["pages"].size(), 5, "five pages")
	for page: Dictionary in Pages.opening(opening):
		# Park's two panels on the last page moved to roll call, the morning after.
		var many := 3 if page["title"] == "First week" else 5
		equal(page["panels"].size(), many, "%d panels on %s" % [many, page["title"]])
		equal(page["frames"].size(), many, "a frame for every panel on %s" % page["title"])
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
			var charges: Array = trial.rules["charges"].keys().filter(trial.pre.can_file)
			ok(not charges.is_empty(), "and there's something to charge")
			equal(trial.dispatch({"type": "charge", "charge": charges[0]}), "", "which can be filed")
			equal(trial.dispatch({"type": "team", "team": ["cole", "grant"]}), "", "and two prosecutors take it")
	ok(tried.size() >= 1, "somebody was arrested")


## Words go in balloons, and what somebody does is told outside them.
func test_case_speech_is_told_from_gestures() -> void:
	for told: Array in [
		["\"Red,\" the detective says. \"It's blue.\"", [[true, "Red. It's blue."]]],
		["\"It was a Wednesday,\" he says, and gets a little red.", [[true, "It was a Wednesday."], [false, "He gets a little red."]]],
		["\"He laughed,\" Mr. Salas says. \"So do I.\"", [[true, "He laughed. So do I."]]],
		["\"Taped?\" She closes her eyes. \"I heard it shut.\"", [[true, "Taped?"], [false, "She closes her eyes."], [true, "I heard it shut."]]],
		["He has said \"yes, sir\" four times.", [[false, "He has said \"yes, sir\" four times."]]],
		["She stops.", [[false, "She stops."]]],
	]:
		equal(Look.Speech.pieces(told[0]), told[1], told[0])


## Nothing said in an interview or on the stand needs a scroll bar, at any text size, and no words are lost between the pages.
func test_case_every_answer_fits_its_pages() -> void:
	var all := []
	for file: String in ["investigation/starlite", "investigation/interviews/denny", "investigation/interviews/nora", "investigation/interviews/skip", "investigation/interviews/tina", "investigation/starlite_b", "prosecution/starlite", "prosecution/rules"]:
		_texts(JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % file)), all)
	ok(all.size() > 500, "there's plenty to say")
	var size_ := Look.text_scale
	for scale_: float in Look.SIZES:
		Look.text_scale = scale_
		for text: String in all:
			var parts := Look.Speech.portions(text, Look.Speech.LETTERS, 308, 330)
			equal(" ".join(parts), text, "nothing is lost")
			var answer: Array = Look.Speech.voice("Elena", text, 366, 360) + Look.Speech.shown(text, 366, 360)
			var pieces := answer.size()
			var pages: Array = Look.Speech.pages([answer], 360)
			equal(pages.reduce(func(sum: int, page: Array) -> int: return sum + page.size(), 0), pieces, "every piece is on a page")
			for page: Array in pages:
				ok(Look.Speech.height(page) <= 360, "it fits: %s" % text)
				for piece: Control in page:
					piece.free()
	Look.text_scale = size_


func _texts(from: Variant, into: Array) -> void:
	if from is Dictionary:
		for key: String in from:
			_texts(from[key], into)
	elif from is Array:
		for one: Variant in from:
			_texts(one, into)
	elif from is String and " " in from:
		into.append(from)


## The summary at the end of an interview goes by how it went.
func test_case_opinion_follows_the_interview() -> void:
	var game := Investigation.new({"case": "starlite", "detectives": ["cruz", "price"], "seed": 1, "version": ""})
	game.dispatch({"type": "roles", "roles": {"cruz": "canvass", "price": "search"}})
	game.dispatch({"type": "approach", "detective": "cruz", "person": "nora"})
	var usual: String = game.data["people"]["nora"]["opinions"]["cruz"]
	equal(game.opinion("cruz", "nora"), usual, "it went as usual")
	game.people["nora"]["patience"] = 0
	ok(game.opinion("cruz", "nora") != usual, "they lost patience")
	var lost: String = game.opinion("cruz", "nora")
	game.people["nora"]["lawyer"] = true
	ok(game.opinion("cruz", "nora") not in [usual, lost], "they asked for a lawyer")
