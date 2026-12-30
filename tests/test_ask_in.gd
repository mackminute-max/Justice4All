extends "res://tests/suite.gd"
## Asking somebody to come in and talk. They can say no, and what they did never decides it.

const Catalog := preload("res://src/io/catalog.gd")
const Investigation := preload("res://src/investigation/investigation.gd")
const Trial := preload("res://src/prosecution/trial.gd")

const SUSPECTS := ["nora", "denny", "dutton", "skip", "tina", "marek"]


func _desk(version := "", squad := ["cruz", "price"]) -> Investigation:
	var game := Investigation.new({"case": "starlite", "detectives": squad, "seed": 1, "version": version})
	_do(game, [{"type": "roles", "roles": {squad[0]: "canvass", squad[1]: "search"}}, {"type": "release"}])
	game._gain(SUSPECTS)
	return game


func _do(game: Investigation, steps: Array) -> void:
	for step: Dictionary in steps:
		equal(game.dispatch(step), "", str(step))
		answer(game)


func _ask(person: String, how := "persuade", by := "cruz") -> Dictionary:
	return {"type": "ask_in", "by": by, "person": person, "how": how}


## What a detective might say to get Denny to come in.
func _words(by: String, kind: String, how: String) -> Array:
	return _desk().detective(by)[kind] + [Investigation.Catalog.load_json("res://data/investigation/interviews/denny.json")["asked_in"]["by"][by][how]]


func _end(person: String) -> Array:
	return [{"type": "end_talk", "person": person, "witness": false}, {"type": "finish_talks"}]


func _say(by: String, verb: String, card: String) -> Dictionary:
	return {"type": "talk", "by": by, "verb": verb, "card": card, "statement": ""}


func test_ask_in_by_telephone() -> void:
	var game := _desk()
	ok(game.dispatch({"type": "go", "plan": {"cruz": "denny"}, "custody": true}) != "", "nobody is simply brought in any more")
	ok(game.dispatch({"type": "sit_down", "person": "denny"}) != "", "nor do they turn up without being asked")
	_do(game, [_ask("denny")])
	equal([game.phase, game.calls_left, game.block], ["desk", 1, 1], "asking takes a call and no time")
	ok(game.coming.has("denny") and game.court["threats"].is_empty(), "he'll come, and nobody was threatened")
	ok(game.dispatch(_ask("denny")) != "", "there's no need to ask again")
	_do(game, [{"type": "sit_down", "person": "denny"}])
	ok(game.station and not game.custody and game.court["custody"].is_empty(), "it isn't custody, so no rights")
	equal(game.talks.size(), 2, "it takes both of them")
	equal(game.people["denny"]["law"], 10, "asking nicely costs nothing")
	ok(not game.on_trip() and game.radio_problem() != "", "and they aren't out in the car")
	_do(game, _end("denny"))
	equal([game.block, game.station], [2, false], "and the half day")
	ok(game.dispatch(_ask("pruitt")) != "" and game.dispatch(_ask("t_night")) != "", "not everybody has a reason to come")


func test_ask_in_a_no_is_an_answer() -> void:
	var game := _desk()
	game._meet("dutton")
	game.people["dutton"]["law"] = 3
	_do(game, [_ask("dutton")])
	ok(not game.coming.has("dutton") and game.answer["text"] != "", "he says no")
	ok(game.dispatch(_ask("dutton", "pressure")) != "", "once is all he answers in a half day")
	var first: String = game.answer.get("text", "")
	_do(game, [{"type": "wait"}])
	game.people["dutton"]["law"] = 3
	game.people["dutton"]["block"] = game.block
	_do(game, [_ask("dutton")])
	ok(game.answer["text"] != first, "and he doesn't say it the same way twice")
	_do(game, [{"type": "go", "plan": {"cruz": "dutton"}}])
	equal(game.phase, "talk", "he can still be seen where he is")


## The answer only depends on temperament, who asks, and how accused they feel.
func test_ask_in_never_knows_who_did_it() -> void:
	var one := _desk()
	var other := _desk("b")
	var said := {}
	for person: String in SUSPECTS:
		for game: Investigation in [one, other]:
			game._meet(person)
		for law in range(1, 11):
			for by: String in one.rules["detectives"]:
				for how: String in ["persuade", "pressure"]:
					for game: Investigation in [one, other]:
						game.people[person]["law"] = law
					var yes := one.willing(person, by, how)
					equal(yes, other.willing(person, by, how), "%s answers the same in both tellings" % person)
					said[how] = said.get(how, 0) + int(yes)
					if how == "persuade" and yes:
						ok(one.willing(person, by, "pressure"), "%s would also come for %s under pressure" % [person, by])
					if law > 1 and one.people[person]["law"] == law:
						one.people[person]["law"] = law - 1
						ok(yes or not one.willing(person, by, how), "feeling more accused never helps")
						one.people[person]["law"] = law
	ok(said["pressure"] > said["persuade"] and said["persuade"] > 0, "pressure works more often: %s" % said)


func test_ask_in_face_to_face() -> void:
	var game := _desk()
	_do(game, [{"type": "go", "plan": {"cruz": "denny", "price": "denny"}}, _ask("denny", "persuade", "price")])
	equal(game.calls_left, 2, "it takes no call")
	var last: Dictionary = game.people["denny"]["log"].back()
	ok(last["yes"] and last["lines"].size() == 2 and last["said"] in _words("price", "invite", "persuade"), "it's part of the conversation")
	ok(game.coming.has("denny") and game.phase == "talk", "which goes on")
	_do(game, _end("denny") + [{"type": "sit_down", "person": "denny"}])
	equal(game.people["denny"]["visits"], 2, "and he's there the next half day")
	# With nothing left after this half day, there's no point.
	game = _desk()
	_do(game, [{"type": "wait"}, {"type": "wait"}, {"type": "wait"}, {"type": "wait"}, {"type": "wait"}, {"type": "wait"}, {"type": "go", "plan": {"cruz": "denny"}}])
	equal(game.blocks_left(), 1, "the last half day")
	ok(game.dispatch(_ask("denny")) != "", "there's no time left to sit down with him")


func test_ask_in_does_not_keep() -> void:
	var game := _desk()
	_do(game, [_ask("denny"), {"type": "wait"}])
	ok(game.coming.has("denny"), "a yes holds through the next half day")
	_do(game, [{"type": "wait"}])
	ok(not game.coming.has("denny") and game.news.any(func(item: Dictionary) -> bool: return item["title"] == "Denny Rusk"), "and then he goes home")


func test_ask_in_pressure_is_remembered() -> void:
	var game := _desk()
	_do(game, [_ask("denny", "pressure", "price"), {"type": "sit_down", "person": "denny"}])
	equal(game.people["denny"]["law"], 8, "he's closer to asking for a lawyer")
	ok(game.court["threats"][0]["said"] in _words("price", "press_in", "pressure"), "and the words are on file")
	ok(game.people["denny"]["log"][0]["lines"][0][1].contains("against the wall"), "he comes in differently")


func test_ask_in_people_can_walk_out() -> void:
	var game := _desk()
	_do(game, [_ask("denny"), {"type": "sit_down", "person": "denny"}])
	game.people["denny"]["patience"] = 1
	_do(game, [_say("cruz", "ask", "t_night")])
	ok(game.walked_out("denny") and game.is_silent("denny"), "he's gone")
	ok(str(game.people["denny"]["log"].back()["cue"]).trim_prefix("\"").trim_suffix("\"") in game.data["people"]["denny"]["asked_in"]["walk"], "and says so")
	ok(game.court["voluntary"][0]["walked"], "it's on file")
	_do(game, _end("denny"))
	# In a cell there's nowhere to walk to.
	game = _desk()
	game.arrest = {"person": "denny"}
	_do(game, [{"type": "go", "plan": {"cruz": "denny", "price": "denny"}, "custody": true}])
	game.people["denny"]["patience"] = 1
	_do(game, [_say("cruz", "ask", "t_night")])
	ok(game.is_silent("denny") and not game.walked_out("denny"), "under arrest, he only stops talking")


## What somebody says after being pressured in can be thrown out. What they say after being asked can't.
func test_ask_in_and_the_judge() -> void:
	for how: String in ["persuade", "pressure"]:
		for answered: bool in [false, true]:
			var game := _desk()
			game._gain(["i_tape", "s_dutton_closet", "s_denny_van", "s_dutton_swap", "r_dutton_debt"])
			_do(game, [_ask("dutton", how), {"type": "sit_down", "person": "dutton"}, _say("cruz", "pin", "t_night"), _say("cruz", "pin", "t_door")] + _end("dutton"))
			var gave: Array = game.people["dutton"]["log"].reduce(func(all: Array, entry: Dictionary) -> Array: return all + entry["gives"].filter(func(id: String) -> bool: return game.data["cards"].get(id, {}).get("by", "") == "dutton"), [])
			ok(not gave.is_empty(), "he said something")
			_do(game, [{"type": "arrest", "person": "dutton", "how": "go"}, {"type": "hand_over"}])
			var trial := Trial.new(game)
			trial.pre._find_motions()
			var found: Array = trial.pre.motions.filter(func(motion: Dictionary) -> bool: return motion["kind"] == "threat")
			equal(found.size(), 1 if how == "pressure" else 0, "the defense objects only to pressure")
			if found.is_empty():
				continue
			ok(found[0]["text"].contains("pressured") and found[0]["cards"].keys().all(func(id: String) -> bool: return id in gave), "to what was said that day")
			found[0]["answered"] = answered
			equal(trial.pre._rule(found[0]), "threat_in" if answered else "threat_out", "and an answer from the State can save it")
			equal(trial.kept_out.has(gave[0]), not answered, "or the jury never hears it")


## Everybody who might be asked has something to say both ways, and a save opens in the same place.
func test_ask_in_is_written_and_saved() -> void:
	var game := _desk()
	var said := {}
	for person: String in game.data["people"]:
		var info: Dictionary = game.data["people"][person]
		if info.get("minor", false):
			continue
		for key: String in ["yes", "no", "pressed_yes", "pressed_no", "walk"]:
			equal(info["asked_in"][key].size(), 2, "%s has two of %s" % [person, key])
			for words: String in info["asked_in"][key]:
				ok(not said.has(words), "said twice: %s" % words)
				said[words] = true
		ok(info["asked_in"]["look"] != "" and game.rules["ask_in"]["persuade"]["needs"].has(info["type"]) and game.rules["ask_in"]["pressure"]["needs"].has(info["type"]), "%s has a temperament" % person)
	for by: String in game.rules["detectives"]:
		ok(game.ask_in_line(by, "persuade") != "" and game.ask_in_line(by, "pressure") != "", "%s can ask" % by)
	game = Investigation.new({"case": "starlite", "detectives": ["cruz", "price"], "seed": 1, "version": ""})
	_do(game, [{"type": "roles", "roles": {"cruz": "canvass", "price": "search"}}, {"type": "approach", "detective": "cruz", "person": "nora"}, _ask("nora"), {"type": "release"}])
	ok(game.coming.has("nora"), "she can be asked at the scene")
	_do(game, [{"type": "sit_down", "person": "nora"}])
	var again: Investigation = Investigation.restore(Catalog.integers(JSON.parse_string(JSON.stringify(game.to_save()))))
	ok(again != null and again.station and JSON.stringify(again.record()) == JSON.stringify(game.record()), "a save opens in the same room")
	# A save from before anybody could say no still opens.
	var old := {"setup": game.setup, "commands": [{"type": "roles", "roles": {"cruz": "canvass", "price": "search"}}, {"type": "release"}, {"type": "go", "plan": {"cruz": "nora", "price": "nora"}, "custody": true}]}
	ok(Investigation.restore(old) != null, "and an older one does too")
