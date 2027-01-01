extends "res://tests/suite.gd"
## The rules of the new investigation, on the Starlite case.

const Catalog := preload("res://src/io/catalog.gd")
const Affidavit := preload("res://src/investigation/affidavit.gd")
const Exchanges := preload("res://src/investigation/exchanges.gd")
const Forensics := preload("res://src/investigation/forensics.gd")
const CaseHost := preload("res://ui/case/host.gd")
const Investigation := preload("res://src/investigation/investigation.gd")
const Player := preload("res://tools/investigation_player.gd")


func _game(squad := ["cruz", "price"], seed_ := 1) -> Investigation:
	return Investigation.new({"case": "starlite", "detectives": squad, "seed": seed_})


func _do(game: Investigation, steps: Array) -> void:
	for step: Dictionary in steps:
		equal(game.dispatch(step), "", str(step))
		answer(game)


func _say(by: String, verb: String, card: String, statement := "") -> Dictionary:
	return {"type": "talk", "by": by, "verb": verb, "card": card, "statement": statement}


const ROLES := {"type": "roles", "roles": {"cruz": "canvass", "price": "search"}}


func _list(game: Investigation) -> Array:
	return game.data["scene"]["areas"].keys().filter(func(area: String) -> bool: return area not in game.inventoried).map(func(area: String) -> Dictionary: return {"type": "inventory", "area": area})


## The best test for each thing, one form each.
func _forms(tests: Dictionary) -> Array:
	return tests.keys().map(func(item: String) -> Dictionary: return {"type": "lab", "item": item, "tests": [{"test": tests[item]}]})


func _look(items: Array, mark := true) -> Array:
	var steps := []
	for item: String in items:
		steps.append({"type": "look", "item": item})
		if mark:
			steps.append({"type": "mark", "item": item, "on": true})
	return steps


## Cruz talks and Price searches. Marks the given items and lets the scene go.
func _past_scene(items := ["i_shards"], squad := ["cruz", "price"], seed_ := 1) -> Investigation:
	var game := _game(squad, seed_)
	_do(game, [{"type": "roles", "roles": {squad[0]: "canvass", squad[1]: "search"}}, {"type": "approach", "detective": squad[0], "person": "nora"},
		_say(squad[0], "ask", "t_robbery"), _say(squad[0], "pin", "t_money"), _say(squad[0], "ask", "t_closing"), _say(squad[0], "ask", "t_door"), {"type": "end_talk", "person": "nora", "witness": true}])
	_do(game, _list(game) + _look(items) + [{"type": "release"}])
	return game


func _to_dutton(items := ["i_shards"], squad := ["cruz", "price"], custody := false) -> Investigation:
	var game := _past_scene(items, squad)
	_do(game, [{"type": "go", "plan": {squad[0]: "dutton", squad[1]: "dutton"}, "custody": custody}])
	return game


func test_rush_slip_replays_and_only_the_last_choice_runs() -> void:
	var game := _game()
	var slip := {"type": "rush", "item": "i_tape", "test": "violet"}
	_do(game, [ROLES] + _list(game) + [{"type": "mark", "item": "i_tape", "on": true}])
	ok(game.dispatch(slip) != "", "a marker alone isn't enough")
	_do(game, [{"type": "look", "item": "i_tape"}] + _look(["i_shoe"]))
	for test: String in ["match_tread", "unknown"]:
		ok(game.dispatch({"type": "rush", "item": "i_shoe", "test": test}) != "", "no comparisons or unknown tests")
	_do(game, [{"type": "rush", "item": "i_shoe", "test": "cast"}, slip])
	var again: Investigation = Investigation.restore(game.to_save())
	equal(again.rush, {"item": "i_tape", "test": "violet"}, "the rush slip survives a save")
	_do(again, [{"type": "release"}])
	equal(again.reports.keys(), ["i_tape"], "only the last test ran")
	equal(again.reports["i_tape"][0]["block"], 1, "back at the first desk")
	ok(again.lifts.has("i_tape") and not again.matches.has("i_tape"), "no name until prints are on file")
	ok(again.dispatch(slip) != "" and again.dispatch(_forms({"i_tape": "violet"})[0]) != "", "no second run")
	equal(again.favors, game.favors, "no favor spent")


func test_rush_collection_limit_and_removing_markers() -> void:
	var game := _game()
	var slip := {"type": "rush", "item": "i_tape", "test": "powder"}
	_do(game, [ROLES] + _list(game) + _look(["i_tape"]))
	var items := game.visible_items()
	items.erase("i_tape")
	for id: String in items.slice(0, 14):
		_do(game, [{"type": "mark", "item": id, "on": true}])
	_do(game, [slip, {"type": "mark", "item": items[14], "on": true}])
	ok(game.dispatch(slip) != "", "a sixteenth item ties up the crew")
	var heavy: Investigation = Investigation.restore(game.to_save())
	_do(heavy, [{"type": "release"}])
	ok(heavy.reports.is_empty() and heavy.marked.size() == 16, "all collected without a rush")
	_do(game, [{"type": "mark", "item": items[14], "on": false}])
	ok(game.rush_room() and not game.rush.is_empty(), "back down to fifteen restores the slip")
	_do(game, [{"type": "mark", "item": "i_tape", "on": false}])
	ok(game.rush.is_empty() and game.dispatch(slip) != "", "leaving the evidence cancels the slip")
	_do(game, [{"type": "mark", "item": "i_tape", "on": true}, slip, {"type": "release"}])
	ok(game.reports.has("i_tape") and not game.lifts.has("i_tape"), "powder on glue still gives an empty result")


func test_investigation_roles() -> void:
	var game := _game()
	for wrong: Dictionary in [{"cruz": "canvass"}, {"cruz": "canvass", "price": "canvass"}, {"cruz": "search", "price": "search"}]:
		ok(game.dispatch({"type": "roles", "roles": wrong}) != "", "one searches and one talks: %s" % wrong)
	_do(game, [ROLES])
	ok(game.dispatch({"type": "approach", "detective": "price", "person": "nora"}) != "", "the searcher doesn't interview")
	_do(game, [{"type": "approach", "detective": "cruz", "person": "nora"}, {"type": "end_talk", "person": "nora", "witness": false}])
	ok(game.dispatch({"type": "approach", "detective": "cruz", "person": "nora"}) != "", "an interview that is over stays over")
	equal(game.looks_left(), 20, "one searcher has time for twenty things")
	equal(game.interviews_left(), 3, "and there's time for four people")
	# With nobody there, both of them search.
	game = _game()
	game.data = game.data.duplicate(true)
	game.data["scene"]["people"] = []
	ok(game.dispatch(ROLES) != "", "there's nobody to talk to")
	_do(game, [{"type": "roles", "roles": {"cruz": "search", "price": "search"}}])
	equal(game.looks_left(), 25, "two searchers have time for more")


## A list first, then twenty things. Markers cost nothing, and nothing depends on an interview.
func test_investigation_searching() -> void:
	var game := _game()
	_do(game, [ROLES])
	equal(game.visible_items(), [], "nothing can be chosen before there's a list")
	ok(game.dispatch({"type": "look", "item": "i_fuse"}) != "", "or examined")
	_do(game, [{"type": "inventory", "area": "office"}])
	ok(game.dispatch({"type": "inventory", "area": "office"}) != "", "a room is listed once")
	ok("i_fuse" in game.visible_items() and "i_tape" not in game.visible_items(), "only that room's things are on it")
	_do(game, _list(game))
	equal(game.visible_items().size(), 59, "everything is there from the start")
	_do(game, _look(["i_fuse", "i_mug"], false) + [{"type": "mark", "item": "i_mug", "on": true}, {"type": "mark", "item": "i_gum", "on": true}, {"type": "mark", "item": "i_fuse", "on": true}])
	equal([game.number("i_mug"), game.number("i_gum"), game.number("i_fuse")], [1, 2, 3], "markers count in the order they're put down")
	ok("i_fuse" in game.case_file and "i_gum" not in game.case_file, "examining something photographs it")
	_do(game, [{"type": "mark", "item": "i_mug", "on": false}])
	equal([game.number("i_mug"), game.number("i_gum")], [0, 1], "and close up when one is taken away")
	for id: String in game.visible_items():
		if id not in game.looked and game.looks_left() > 0:
			_do(game, [{"type": "look", "item": id}])
	var left: String = game.visible_items().filter(func(id: String) -> bool: return id not in game.looked)[0]
	ok(game.dispatch({"type": "look", "item": left}) != "", "there isn't time for a twenty-first")
	_do(game, [{"type": "mark", "item": left, "on": true}, {"type": "release"}])
	ok("i_gum" in game.case_file and left in game.case_file, "whatever has a marker is collected")
	ok("i_mug" in game.missed() and "i_mug" in game.case_file, "the rest stays behind, but a photograph doesn't")
	equal(game.lab, [], "nothing goes to the lab until somebody asks")


func test_investigation_lab_forms() -> void:
	var game := _past_scene(["i_shoe", "i_shards", "i_slip", "i_tape", "i_mug"])
	var form := func(item: String, tests: Array) -> Dictionary: return {"type": "lab", "item": item, "tests": tests}
	ok(game.dispatch(form.call("i_tray", [{"test": "powder"}])) != "", "only something that was collected")
	ok(game.dispatch(form.call("i_mug", [])) != "", "a form needs a tick")
	ok(game.dispatch(form.call("i_mug", [{"test": "fit"}])) != "", "a comparison needs two things")
	ok(game.dispatch(form.call("i_mug", [{"test": "powder"}, {"test": "powder"}])) != "", "not the same test twice")
	_do(game, [form.call("i_shoe", [{"test": "cast"}]), form.call("i_shards", [{"test": "materials"}]), form.call("i_mug", [{"test": "drugs"}]), form.call("i_slip", [{"test": "ninhydrin"}, {"test": "handwriting"}])])
	ok(game.dispatch(form.call("i_shoe", [{"test": "cast"}])) != "", "or once it's been asked for")
	equal(game.lab.size(), 5, "every tick is a job")
	_do(game, [{"type": "wait"}])
	ok(game.is_solid("i_shoe") and not game.is_solid("i_shards"), "some sections are slower")
	ok(game.lab_text("i_mug").contains("No controlled substances"), "a pointless test gets an honest answer")
	equal(game.reports["i_slip"].size(), 1, "tests on one thing are done one after another")
	_do(game, [{"type": "wait"}])
	equal(game.reports["i_slip"][1]["text"], Forensics.info(game, "ninhydrin")["spoiled"], "and the first can spoil the second")
	ok(game.is_solid("i_shards"), "the slow one is back")
	var alone := _past_scene(["i_shoe"])
	_do(alone, [form.call("i_shoe", [{"test": "cast"}])])
	equal(alone.lab[0]["due"], 2, "a quiet section answers in half a day")
	var pile := _past_scene(["i_tray", "i_mug", "i_drawer", "i_chair", "i_ext", "i_shoe"])
	_do(pile, _forms({"i_tray": "powder", "i_mug": "powder", "i_drawer": "powder", "i_chair": "powder", "i_ext": "powder", "i_shoe": "cast"}))
	equal(pile.lab.map(func(entry: Dictionary) -> int: return entry["due"]), [2, 2, 2, 2, 3, 2], "a pile slows down its own section and no other")


func test_investigation_favors() -> void:
	var game := _past_scene(["i_shards"])
	_do(game, _forms({"i_shards": "materials"}) + [{"type": "favor", "desk": "lab", "card": "i_shards"}, {"type": "wait"}])
	ok(game.results.has("i_shards"), "a favor brings one thing back in the next block")
	equal(game.favors, 1, "and costs one")
	_do(game, [{"type": "records", "card": "nora"}, {"type": "favor", "desk": "records", "card": "nora"}, {"type": "wait"}])
	ok("r_nora" in game.case_file, "Records shares the same favors")
	equal(game.favor_problem(), "no favors left", "and they run out")


## The lab has a print from the start, and says whose it is only once that person's fingerprints are on file.
func test_investigation_fingerprints() -> void:
	var game := _past_scene(["i_tape", "i_bulb"])
	_do(game, _forms({"i_tape": "violet", "i_bulb": "powder"}) + [{"type": "go", "plan": {"cruz": "denny"}}, _say("cruz", "ask", "t_prints"), {"type": "end_talk", "person": "denny", "witness": false}, {"type": "finish_talks"}])
	equal(game.cards["denny"]["how"], "consent", "Denny agrees to it")
	ok(game.lab_text("i_bulb").contains("Denny Rusk's prints are on it"), "so his can be named")
	ok(not game.results.has("i_tape") and not game.lab_text("i_tape").contains("Dutton") and game.lab_text("i_tape").contains("aren't Denny Rusk's"), "the tape is somebody else's, and nobody knows whose")
	ok(game.cleared("i_tape", "denny") and not game.cleared("i_tape", "dutton"), "that clears one of them")
	_do(game, [{"type": "go", "plan": {"cruz": "dutton"}}, _say("cruz", "ask", "t_prints"), {"type": "end_talk", "person": "dutton", "witness": false}, {"type": "finish_talks"}])
	ok(not game.cards.has("dutton"), "somebody can say no")
	ok(game.dispatch({"type": "submit", "kind": "prints", "place": ""}) != "", "and no judge orders it")


## An earlier arrest leaves a card behind, and so does this one.
func test_investigation_fingerprints_on_file() -> void:
	var game := _past_scene(["i_bulb"])
	_do(game, [{"type": "records", "card": "denny"}, {"type": "wait"}, {"type": "wait"}])
	equal(game.cards["denny"]["how"], "an earlier arrest", "Records sends his old set")
	game = Player.new(_game(["cruz", "price"], 3), "careful").play()
	if game.ending["arrested"] != "":
		equal(game.cards.has(game.ending["arrested"]), true, "everybody who is booked is fingerprinted")
	ok(true, "")


func test_investigation_solid_only_with_a_result() -> void:
	var game := _to_dutton(["i_tape"])
	_do(game, [_say("cruz", "pin", "t_door"), _say("cruz", "confront", "i_tape", "s_dutton_gone")])
	ok("s_dutton_gone" in game.standing("dutton"), "nobody has matched it, so the story holds")
	ok("s_dutton_excuse" in game.case_file, "and he has explained it away")
	game = _with_his_prints()
	_do(game, [_say("cruz", "pin", "t_door"), _say("cruz", "confront", "i_tape", "s_dutton_gone")])
	ok("s_dutton_cracked" in game.case_file, "with the match and the story pinned down, it breaks")


## The lab has matched the tape to Dutton, and the partners are at his shop.
func _with_his_prints(custody := false, before := []) -> Investigation:
	var game := _past_scene(["i_tape"])
	_do(game, _forms({"i_tape": "violet"}))
	Forensics.take(game, "dutton", "a judge's order", 2)
	_do(game, before if not before.is_empty() else [{"type": "wait"}])
	_do(game, _asked_in("dutton") if custody else [{"type": "go", "plan": {"cruz": "dutton", "price": "dutton"}}])
	return game


func _asked_in(person: String, how := "persuade") -> Array:
	return [{"type": "ask_in", "by": "cruz", "person": person, "how": how}, {"type": "sit_down", "person": person}]


func test_investigation_every_action_always_answers() -> void:
	# Whatever the game lets somebody say gets an answer or ends the conversation.
	for squad: Array in [["cruz", "bell"], ["price", "vega"]]:
		for person: String in ["nora", "denny"]:
			for verb: String in Investigation.VERBS:
				var game := _game(squad)
				_do(game, [{"type": "roles", "roles": {squad[0]: "canvass", squad[1]: "search"}}])
				_do(game, _list(game) + _look(["i_fuse", "i_skates", "i_tires"], false) + [{"type": "approach", "detective": squad[0], "person": person}])
				var said := 0
				for id: String in game.topics():
					if game.is_silent(person):
						break
					ok(game.line(squad[0], verb, id, "", person) != "", "%s has a line" % verb)
					if game.talk_problem(squad[0], verb, id) != "":
						continue
					said += 1
					_do(game, [_say(squad[0], verb, id)])
					ok(game.people[person]["log"].back()["text"] != "", "%s gets an answer" % verb)
				ok(said > 0, "%s can be tried on %s" % [verb, person])


func test_investigation_bluff_and_its_result() -> void:
	for person: String in ["denny", "dutton"]:
		var game := _past_scene(["i_tape"])
		_do(game, _forms({"i_tape": "violet"}))
		Forensics.take(game, person, "consent", 2)
		_do(game, [{"type": "go", "plan": {"cruz": person}}, _say("cruz", "bluff", "i_tape")])
		equal(game.court["bluffs"][0]["true"], null, "nobody knows yet")
		var law: int = game.people[person]["law"]
		_do(game, [{"type": "end_talk", "person": person, "witness": false}, {"type": "finish_talks"}])
		equal(game.court["bluffs"][0]["true"], person == "dutton", "the result proves it right or wrong")
		equal(game.people[person]["law"] < law, person == "denny", "a false claim costs trust")
	var game := _to_dutton(["i_drawer"])
	_do(game, [_say("cruz", "bluff", "i_drawer")])
	ok(not game.data["people"]["dutton"]["bluffs"]["i_drawer"][0]["believed"], "somebody who wore gloves knows it's false")
	equal(game.people["dutton"]["law"], 7, "and it costs more")


func test_investigation_false_confession() -> void:
	var push := [_say("price", "intimidate", "t_night"), _say("price", "bluff", "t_robbery"), _say("price", "bluff", "t_night")]
	var game := _past_scene([])
	_do(game, _asked_in("denny") + push)
	ok("s_denny_confess" in game.case_file, "a scared innocent person can be pushed into it")
	ok(not game.people["denny"]["lawyer"], "before asking for a lawyer")
	_do(game, [_say("price", "pin", "t_details")])
	ok("s_denny_wrong" in game.case_file, "and gets the details wrong")
	game = _past_scene([])
	_do(game, [{"type": "go", "plan": {"cruz": "denny", "price": "denny"}}] + push)
	ok("s_denny_confess" not in game.case_file, "only in the interview room")
	var rare := 0
	for seed_ in 40:
		if "s_denny_confess" in Player.new(_game(["cruz", "price"], seed_), "random").play().case_file:
			rare += 1
	ok(rare < 8, "it's rare: %d of 40 random games" % rare)


func test_investigation_real_confession() -> void:
	var game := _with_his_prints(true, [{"type": "go", "plan": {"cruz": "dutton", "price": "dutton"}},
		_say("cruz", "pin", "t_door"), _say("cruz", "pin", "t_night"), _say("cruz", "pin", "t_games"),
		{"type": "end_talk", "person": "dutton", "witness": false}, {"type": "finish_talks"},
		{"type": "records", "card": "s_dutton_lodge"}, {"type": "records", "card": "dutton"}, {"type": "wait"}, {"type": "wait"}])
	_do(game, [_say("cruz", "confront", "r_lodge", "s_dutton_lodge"), _say("cruz", "confront", "r_dutton_debt", "s_dutton_fine")])
	ok("s_dutton_admit" not in game.case_file, "two broken stories aren't enough")
	_do(game, [_say("cruz", "confront", "i_tape", "s_dutton_gone")])
	ok("s_dutton_admit" in game.case_file, "the third one ends it")


func test_investigation_abilities() -> void:
	var game := _game(["price", "bell"])
	_do(game, [{"type": "roles", "roles": {"price": "search", "bell": "canvass"}}])
	ok(game.dispatch({"type": "ability", "by": "price"}) != "", "Sharp eye needs a room that has been listed")
	_do(game, _list(game) + [{"type": "ability", "by": "price"}])
	equal(game.flagged["scene"].size(), 1, "Sharp eye points at one thing")
	ok(game.dispatch({"type": "ability", "by": "price"}) != "", "once")
	_do(game, [{"type": "approach", "detective": "bell", "person": "denny"}, _say("bell", "ask", "t_night")])
	ok(game.dispatch({"type": "ability", "by": "bell"}) != "", "Good ear isn't used up when there's nothing to hear")
	_do(game, [{"type": "end_talk", "person": "denny", "witness": false}, {"type": "approach", "detective": "bell", "person": "nora"},
		_say("bell", "ask", "t_robber"), _say("bell", "ask", "t_closing"), _say("bell", "ask", "t_door")] + _look(["i_tape"]) + [{"type": "ability", "by": "bell"}])
	equal(game.flagged["nora"], ["s_nora_door", "i_tape"], "Good ear finds the two that don't fit")
	game = _to_dutton(["i_shards"], ["cruz", "vega"])
	_do(game, [_say("cruz", "pin", "t_night"), _say("cruz", "pin", "t_games")])
	var law: int = game.people["dutton"]["law"]
	_do(game, [{"type": "ability", "by": "cruz"}, {"type": "ability", "by": "vega"}])
	ok(game.people["dutton"]["law"] > law, "Reassure gives some back")
	equal(game.flagged["dutton"], ["t_night"], "Read picks out the uneasy subject")
	for person: Dictionary in game.data["people"].values():
		ok(not person["uneasy"].is_empty(), "everybody is uneasy about something")


func test_investigation_two_ways_to_every_fact() -> void:
	var data := _game().data
	var sources := {}
	for person: String in data["people"]:
		_sources(data["people"][person], person, sources)
	for id: String in ["dutton", "s_denny_van", "s_denny_stayed"]:
		ok(sources.get(id, 0) >= 2, "%s can be learned in two ways" % id)
	for id: String in data["cards"]:
		var kind: String = data["cards"][id]["kind"]
		if kind in ["statement", "personal"]:
			ok(sources.get(id, 0) >= 1, "%s can be learned" % id)


## Everything on the lists has a name that gives nothing away, a description, something to call it by, and tests the lab does.
func test_investigation_things_are_complete() -> void:
	for version: String in CaseHost.VERSIONS:
		_complete(Investigation.new({"case": "starlite", "detectives": ["cruz", "price"], "seed": 1, "version": version}))


func _complete(game: Investigation) -> void:
	for id: String in game.data["items"]:
		var info: Dictionary = game.data["items"][id]
		ok(info["seen"] != "" and info["title"] != "" and info["text"] != "" and game.words(id).has("the"), "%s is described" % id)
		ok(game.scene(game.site_of(info["area"]))["areas"].has(info["area"]) and info["box"].size() == 4 and info["box"][0] + info["box"][2] <= 1 and info["box"][1] + info["box"][3] <= 1, "%s is in a room" % id)
		for test: String in info.get("tests", {}):
			ok(not Forensics.section_of(game, test).is_empty(), "the lab does %s" % test)
		for other: String in game.data["items"]:
			if other > id and game.data["items"][other]["area"] == info["area"] and (not info.has("only") or info["only"] == game.data["items"][other].get("only", info["only"])):
				var a := Rect2(info["box"][0], info["box"][1], info["box"][2], info["box"][3])
				var there: Array = game.data["items"][other]["box"]
				ok(a.intersection(Rect2(there[0], there[1], there[2], there[3])).get_area() < 0.0002, "%s and %s can both be pressed" % [id, other])


## Denny has something to say about every last thing, to either detective, and says nothing twice.
func test_investigation_written_interviews() -> void:
	for version: String in CaseHost.VERSIONS:
		_written(Investigation.load_case("starlite", version))


func _written(data: Dictionary) -> void:
	for person: String in data["people"]:
		var info: Dictionary = data["people"][person]
		if not info.has("exchanges"):
			continue
		var said := {}
		var all := []
		for id: String in info["exchanges"]:
			ok(data["cards"].has(id), "%s is something to ask about" % id)
			all.append_array(info["exchanges"][id])
		for part: String in ["explains", "denials", "bluffs", "intimidate", "small"]:
			for list: Array in info[part].values() if part != "small" else []:
				all.append_array(list)
		all += info.get("accuse", []) + info.get("bluff_other", []) + info.get("personal_threat", []) + info["breaks"].values() + info.get("openers", []) + info.get("asked_in", {}).get("opener", []) + info.get("asked_in", {}).get("opener_pressed", [])
		for end: String in ["confession", "false_confession"]:
			all += [info[end]] if info.has(end) else []
		for exchange: Dictionary in all.duplicate():
			_check_replies(person, exchange.get("replies", []), all)
		for exchange: Dictionary in all:
			for id: String in exchange.get("gives", []):
				ok(data["cards"].has(id) or data["places"].has(id), "%s gives %s" % [person, id])
			for key: String in ["has", "lacks", "all"]:
				for id: String in exchange.get("when", {}).get(key, []):
					ok(data["cards"].has(id), "%s waits for %s" % [person, id])
		for id: String in data["items"]:
			ok(info["exchanges"].has(id) or person not in ["nora", "denny"] or id.begins_with("w_"), "%s can be asked about %s" % [person, id])
		for exchange: Dictionary in all:
			for who: String in ["cruz", "price"]:
				var lines := Exchanges.spoken(exchange, who, "", person)
				if exchange in info.get("openers", []) and lines.size() == 1:
					continue
				ok(lines.any(func(line: Array) -> bool: return line[0] != who), "%s gets an answer: %s" % [who, exchange["lines"][0][1]])
				if exchange["lines"][0][0] == "q":
					ok(lines[0][0] == who, "and speaks first: %s" % exchange["lines"][0][1])
			for line: Array in exchange["lines"]:
				if line[0] == "a" and line[1].length() > 12:
					ok(not said.has(line[1]) , "said twice: %s" % line[1])
					said[line[1]] = true


## Whoever asked gets two or three things to say back, in their own words, and each one is answered.
func _check_replies(person: String, replies: Array, all: Array) -> void:
	if replies.is_empty():
		return
	for who: String in ["cruz", "price"]:
		var own: Array = replies.filter(func(reply: Dictionary) -> bool: return reply.get("only", who) == who)
		ok(own.size() in [2, 3], "%s has a choice of answers for %s: %s" % [who, person, replies[0]["say"]])
	for reply: Dictionary in replies:
		ok(reply["say"] != "" and reply["say"].length() < 130 and reply["lines"].size() > 0, "it's short, and it's answered: %s" % reply["say"])
		ok(reply.get("record", "promise") in ["promise", "lie"], "it's kept as something the court knows")
		all.append(reply.merged({"lines": [["q", reply["say"]]] + reply["lines"]}, true))
		_check_replies(person, reply.get("replies", []), all)


func test_investigation_dots() -> void:
	var truth := {}
	var seen := {}
	for squad: Array in [["cruz", "price"], ["vega", "bell"]]:
		var game := _to_dutton(["i_shards"], squad)
		for step in 5:
			var topic: String = ["t_night", "t_games", "t_money", "t_van", "t_boots"][step]
			_do(game, [_say(squad[0], "pin", topic)])
			var real := {"patience": game.dots(game.people["dutton"]["patience"]), "law": game.dots(game.people["dutton"]["law"])}
			for by: String in squad:
				var read := game.reading(by, "dutton")
				for key: String in real:
					truth.get_or_add(by, []).append(real[key])
					seen.get_or_add(by, []).append(read[key])
			var cue: String = game.people["dutton"]["log"].back()["cue"]
			var words: Dictionary = game.rules["types"]["cocky"]
			for key: String in ["law", "patience"]:
				if cue in words[key]:
					equal(words[key].find(cue) + 1, real[key], "the person's words follow the true count")
	equal(seen["bell"], truth["bell"], "one detective reads them right")
	ok(range(10).all(func(i: int) -> bool: return seen["price"][i] == truth["price"][i] + 1), "one always sees too many")
	ok(range(10).all(func(i: int) -> bool: return seen["cruz"][i] == maxi(1, truth["cruz"][i] - 1)), "one always sees too few")
	ok(seen["vega"] != truth["vega"], "one misses changes")
	for detective: Dictionary in _game().rules["detectives"].values():
		ok(not detective["profile"].to_lower().contains("dot"), "no profile gives it away")


func test_investigation_nobody_repeats_themselves() -> void:
	for person: String in ["nora", "denny", "dutton", "skip", "tina", "marek"]:
		var game := _past_scene([])
		game._gain([person])
		_do(game, [{"type": "go", "plan": {"cruz": person}}])
		var said := {}
		for i in 6:
			for topic: String in ["t_night", "t_door", "t_robbery", "nora"]:
				if game.talk_problem("cruz", "ask", topic) == "" and not game.is_silent(person):
					_do(game, [_say("cruz", "ask", topic)])
					for line: Array in game.people[person]["log"].back()["lines"]:
						ok(not said.has(line[1]) or line[1].length() < 13, "%s twice: %s" % [person, line[1]])
						said[line[1]] = true
		ok(game.is_silent(person) or game.talk_problem("cruz", "ask", "t_night") == "there's nothing more to ask about that", "%s has an end to it" % person)


func test_investigation_lawyer() -> void:
	var game := _to_dutton()
	for step: Dictionary in [_say("price", "intimidate", "t_night"), _say("price", "confront", "t_night"), _say("price", "intimidate", "t_night"), _say("price", "bluff", "t_night"), _say("price", "bluff", "t_robbery"), _say("price", "confront", "t_night")]:
		if not game.is_silent("dutton") and game.talk_problem("price", step["verb"], step["card"]) == "":
			_do(game, [step])
	ok(game.people["dutton"]["lawyer"], "pushed far enough, he asks for a lawyer")
	ok(game.dispatch(_say("cruz", "ask", "t_night")) != "", "and the questions stop")
	_do(game, [{"type": "end_talk", "person": "dutton", "witness": false}, {"type": "finish_talks"}])
	ok("dutton" not in game.reachable(), "for good")
	equal(game.court["threats"].size() > 0, true, "threats are kept for court")
	game = _past_scene([])
	_do(game, [{"type": "go", "plan": {"price": "denny"}}])
	for verb: String in ["confront", "intimidate", "confront", "intimidate", "confront", "intimidate"]:
		if not game.is_silent("denny"):
			_do(game, [_say("price", verb, "t_night")])
	ok(game.people["denny"]["lawyer"], "somebody scared can ask too")
	_do(game, [{"type": "end_talk", "person": "denny", "witness": false}, {"type": "finish_talks"}])
	ok("denny" in game.reachable(), "but may choose to talk again")


func test_investigation_personalities_decide() -> void:
	var game := _game()
	equal(game.outcome("price", "denny", "intimidate"), "strong", "hard-nosed on the scared")
	equal(game.outcome("price", "dutton", "intimidate"), "backfire", "hard-nosed on the cocky")
	equal(game.outcome("vega", "denny", "intimidate"), "strong", "streetwise on somebody with a record")
	equal(game.outcome("vega", "dutton", "small"), "weak", "streetwise on a professional")
	equal(game.outcome("bell", "dutton", "small"), "strong", "smooth on the cocky")
	equal(game.outcome("cruz", "denny", "small"), "strong", "warm on the scared")
	equal(game.outcome("cruz", "dutton", "intimidate"), "weak", "a warm threat")


func test_investigation_board() -> void:
	var game := _to_dutton()
	_do(game, [_say("cruz", "pin", "t_robbery"), {"type": "end_talk", "person": "dutton", "witness": false}, {"type": "finish_talks"}])
	_do(game, [{"type": "pin", "board": 0, "card": "s_dutton_closet", "to": "subject", "rel": "motive"}])
	equal(game.boards[0]["subject"], "", "a board starts with John Doe, and a wrong string stands")
	ok(game.dispatch({"type": "pin", "board": 0, "card": "s_nora_knew", "to": "subject", "rel": "location"}) != "", "a place string needs a place")
	ok(game.dispatch({"type": "pin", "board": 0, "card": "s_nora_knew", "to": "i_shards", "rel": "corroborates"}) != "", "the other end must be on the board")
	_do(game, [{"type": "pin", "board": 0, "card": "s_nora_knew", "to": "s_dutton_closet", "rel": "corroborates"},
		{"type": "pin", "board": 0, "card": "s_dutton_closet", "to": "shop", "rel": "location"},
		{"type": "board_subject", "board": 0, "subject": "dutton"}, {"type": "board_new"}, {"type": "board_subject", "board": 1, "subject": "denny"}])
	equal(game.boards.size(), 2, "another board for another person")
	_do(game, [{"type": "unpin", "board": 0, "card": "s_dutton_closet", "to": "shop"}, {"type": "unpin", "board": 0, "card": "s_dutton_closet", "to": "subject"}])
	equal(game.boards[0]["pins"].size(), 0, "what hung from it comes down too")


func test_investigation_affidavit() -> void:
	var game := _to_dutton()
	_do(game, [_say("cruz", "pin", "t_robbery"), _say("cruz", "ask", "t_van"), _say("cruz", "ask", "t_money"), {"type": "end_talk", "person": "dutton", "witness": false}, {"type": "finish_talks"}])
	ok(game.dispatch({"type": "submit", "place": "shop"}) != "", "it's blank until a board is committed")
	var pin := func(card: String, to: String, rel: String) -> Dictionary: return {"type": "pin", "board": 0, "card": card, "to": to, "rel": rel}
	_do(game, [{"type": "board_subject", "board": 0, "subject": "dutton"}, pin.call("s_dutton_closet", "subject", "knowledge"), pin.call("s_dutton_swap", "subject", "knowledge"),
		pin.call("i_shards", "subject", "motive"), {"type": "stance", "statement": "s_dutton_swap", "value": "doubted"}, {"type": "commit", "board": 0}])
	equal(game.draft["lines"].map(func(line: Dictionary) -> bool: return line["in"]), [true, false, true], "a doubted statement stays out")
	_do(game, [{"type": "include", "line": 1, "on": true}])
	ok(Affidavit.sentence(game, "dutton", game.draft["lines"][1]).contains("claims"), "added, it's worded as a claim")
	equal(game.dispatch({"type": "submit", "place": "shop"}), "say what you're looking for", "a warrant needs a list")
	ok(game.dispatch({"type": "want", "thing": "vehicle", "card": "i_paint"}) != "", "and only what's on the board can back it")
	_do(game, [{"type": "want", "thing": "vehicle", "card": "i_shards"}])
	var before := game.block
	_do(game, [{"type": "submit", "place": "shop"}])
	equal([game.submitted.size(), game.block, game.phase], [0, before, "desk"], "asking takes no time, and nobody answers yet")
	ok(game.dispatch({"type": "submit", "place": "shop"}) != "", "the page is gone")
	_do(game, [{"type": "wait"}])
	ok(not game.submitted[0]["approved"] and not game.warrants.has("shop"), "a search needs a string to the place")
	ok(game.news[0]["title"].contains("refused") and game.news[0]["text"].contains("Bits of amber"), "the judge says why")
	equal(game.court["overstated"].size(), 1, "the overstated line is kept for court")
	_do(game, [pin.call("s_dutton_van", "shop", "location"), {"type": "commit", "board": 0}])
	_do(game, [{"type": "unpin", "board": 0, "card": "s_dutton_van", "to": "shop"}])
	equal(game.draft["lines"].size(), 4, "a committed board doesn't change with the wall")
	_do(game, [{"type": "want", "thing": "vehicle", "card": "i_shards"}])
	equal(game.dispatch({"type": "submit", "place": "shop"}), "the judge has said no, and you have nothing new", "the same file can't go up twice")
	game._gain(["r_dutton_debt"])
	_do(game, [{"type": "submit", "place": "shop"}])


func test_investigation_many_strings_are_not_enough() -> void:
	var game := _past_scene(["i_tray", "i_mug", "i_ash", "i_gum", "i_ext"])
	game._gain(["dutton"])
	_do(game, _forms({"i_tray": "powder", "i_mug": "powder", "i_ash": "saliva", "i_gum": "ninhydrin", "i_ext": "powder"}) + [{"type": "wait"}, {"type": "wait"}, {"type": "board_subject", "board": 0, "subject": "dutton"}])
	for item: String in ["i_tray", "i_mug", "i_ash", "i_gum", "i_ext"]:
		_do(game, [{"type": "pin", "board": 0, "card": item, "to": "subject", "rel": "scene"}])
	_do(game, [{"type": "arrest", "person": "dutton", "how": "go"}])
	equal(game.ending.get("thrown_out", ""), "dutton", "five wrong strings convince nobody")


func test_investigation_a_warning_changes_the_search() -> void:
	for warned: bool in [true, false]:
		var game := _past_scene()
		_do(game, _forms({"i_shards": "materials"}) + [{"type": "wait"}, {"type": "go", "plan": {"cruz": "dutton", "price": "dutton"}}])
		_do(game, [_say("cruz", "pin", "t_robbery"), _say("cruz", "ask", "t_van"), _say("cruz", "ask", "t_money")])
		if warned:
			_do(game, [_say("cruz", "ask", "i_shards")])
		_do(game, [{"type": "end_talk", "person": "dutton", "witness": false}, {"type": "finish_talks"}, {"type": "board_subject", "board": 0, "subject": "dutton"},
			{"type": "pin", "board": 0, "card": "s_dutton_closet", "to": "subject", "rel": "knowledge"}, {"type": "pin", "board": 0, "card": "s_dutton_swap", "to": "subject", "rel": "means"},
			{"type": "pin", "board": 0, "card": "i_shards", "to": "subject", "rel": "scene"}, {"type": "pin", "board": 0, "card": "s_dutton_van", "to": "subject", "rel": "means"},
			{"type": "pin", "board": 0, "card": "s_dutton_van", "to": "shop", "rel": "location"}, {"type": "commit", "board": 0}, {"type": "want", "thing": "vehicle", "card": "i_shards"},
			{"type": "want", "thing": "papers", "card": "s_dutton_closet"}, {"type": "submit", "place": "shop"}, {"type": "wait"}, {"type": "serve", "place": "shop"}])
		equal([game.submitted[0]["wants"], game.submitted[0]["struck"]], [["vehicle"], ["papers"]], "the judge strikes what nothing backs up")
		ok(game.submitted[0]["approved"], "the judge signs")
		equal([game.phase, game.site], ["briefing", "shop"], "and the shop is worked like the first scene")
		_do(game, [{"type": "roles", "roles": {"cruz": "canvass", "price": "search"}}] + game.scene()["areas"].keys().map(func(area: String) -> Dictionary: return {"type": "inventory", "area": area}))
		equal(["w_bag" in game.visible_items(), "w_lamp" in game.visible_items()], [not warned, warned], "somebody who was warned has cleaned up")
		equal(game.looks_left(), 20, "with its own twenty things")
		var on := game.block
		_do(game, _look(["w_receipt"]) + [{"type": "look", "item": "w_cans"}, {"type": "release"}])
		equal([game.block, game.court["searches"][0]["finds"]], [on + 1, ["w_receipt", "w_cans"]], "it takes the half day, and the court hears what was found")
		equal(game.court["searches"][0]["outside"], ["w_receipt", "w_cans"], "and what wasn't on the warrant")
		ok(game.dispatch({"type": "serve", "place": "shop"}) != "", "nobody searches it twice")


func test_investigation_the_wrong_person_can_be_charged() -> void:
	var game := _game()
	_do(game, [{"type": "roles", "roles": {"cruz": "canvass", "price": "search"}}, {"type": "approach", "detective": "cruz", "person": "nora"},
		_say("cruz", "ask", "t_robber"), _say("cruz", "ask", "denny"), _say("cruz", "pin", "denny")] + _list(game) + _look(["i_sleep", "i_cash"]) + [{"type": "release"}, {"type": "records", "card": "denny"}] + _forms({"i_sleep": "fibers", "i_cash": "ninhydrin"}) + [
		{"type": "wait"}, {"type": "wait"}, {"type": "board_subject", "board": 0, "subject": "denny"}])  # Records, asked on a morning, answers the next
	for pin: Array in [["s_nora_tall", "id"], ["s_nora_keys", "means"], ["i_sleep", "scene"], ["i_cash", "possession"], ["r_denny_evict", "motive"]]:
		_do(game, [{"type": "pin", "board": 0, "card": pin[0], "to": "subject", "rel": pin[1]}])
	_do(game, [{"type": "arrest", "person": "denny", "how": "go"}, {"type": "hand_over"}])
	equal([game.phase, game.ending.get("arrested")], ["over", "denny"], "the State takes it")
	ok("s_nora_tall" not in game.court["left_out"], "nothing false is recorded")


func test_investigation_saves_and_random_play() -> void:
	for seed_ in 30:
		var squad: Array = [["cruz", "price"], ["vega", "bell"], ["price", "bell"], ["cruz", "vega"], ["price", "vega"], ["cruz", "bell"]][seed_ % 6]
		var game := Player.new(_game(squad, seed_), "random").play()
		equal(game.phase, "over", "random game %d ends" % seed_)
		var saved: Dictionary = game.Catalog.integers(JSON.parse_string(JSON.stringify(game.to_save())))
		var again: Investigation = Investigation.restore(saved)
		ok(again != null, "random game %d loads" % seed_)
		equal(JSON.stringify(again.record()), JSON.stringify(game.record()), "random game %d is the same after loading" % seed_)


func _sources(from: Variant, person: String, into: Dictionary) -> void:
	if from is Dictionary:
		for id: String in from.get("gives", []) if from.get("gives") is Array else []:
			into[id] = into.get(id, 0) + 1
		for value: Variant in from.values():
			_sources(value, person, into)
	elif from is Array:
		for value: Variant in from:
			_sources(value, person, into)


## A question about somebody's own statement never reads it back to them, and pinning it down gets an answer written for it.
func test_investigation_pin_down_does_not_quote() -> void:
	var data: Dictionary = Catalog.load_json("res://data/investigation/starlite.json")
	var game := Investigation.new({"case": "starlite", "seed": 1, "detectives": ["cruz", "price"]})
	for id: String in data["cards"]:
		var info: Dictionary = data["cards"][id]
		if info["kind"] not in ["statement", "evidence", "record"]:
			continue
		ok(data["words"].has(id), "%s has words to be spoken of" % id)
		if info["kind"] != "statement":
			continue
		ok(not data["words"][id].has("you") and not data["words"][id].has("press"), "%s isn't read back by anybody" % id)
		for by: String in ["cruz", "price"]:
			for verb: String in ["ask", "pin", "confront"]:
				var said := game.line(by, verb, id if verb != "confront" else "i_tape", id if verb == "confront" else "", info["by"])
				ok(not said.contains(info["text"]) and "{" not in said, "%s about %s doesn't read it back: %s" % [verb, id, said])


## No detective has only one way of saying something, and none comes round again until the others have been used.
func test_investigation_shared_lines_vary() -> void:
	var game := Investigation.new({"case": "starlite", "seed": 1, "detectives": ["cruz", "price"]})
	var all := {}
	for by: String in game.rules["lines"]:
		for kind: String in game.rules["lines"][by]:
			var ways: Array = game.rules["lines"][by][kind]
			ok(ways.size() >= 3, "%s has several ways to %s" % [by, kind])
			for way: String in ways:
				ok(not all.has(way), "two of them are the same: %s" % way)
				all[way] = true
	_do(game, [{"type": "roles", "roles": {"cruz": "canvass", "price": "search"}}, {"type": "approach", "detective": "cruz", "person": "nora"}])
	var before := game.line("cruz", "intimidate", "t_robbery", "", "nora")
	equal(game.line("cruz", "intimidate", "t_robbery", "", "nora"), before, "looking at the words doesn't use them up")
	_do(game, [_say("cruz", "intimidate", "t_robbery")])
	equal(game.people["nora"]["log"].back()["said"], before, "what was shown is what was said")
	ok(game.line("cruz", "intimidate", "t_robbery", "", "nora") != before, "and next time it's something else")


## Somebody who asks something back waits for an answer, and the player picks it.
func test_investigation_replies() -> void:
	var game := Investigation.new({"case": "starlite", "seed": 1, "detectives": ["cruz", "price"]})
	_do(game, [{"type": "roles", "roles": {"cruz": "canvass", "price": "search"}}, {"type": "inventory", "area": "office"}, {"type": "look", "item": "i_fuse"}, {"type": "approach", "detective": "cruz", "person": "nora"}])
	var state: Dictionary = game.people["nora"]
	game._await("nora", "cruz", [{"only": "price", "say": "Mine.", "lines": []}, {"say": "I promise.", "record": "promise", "tells": "i_fuse", "patience": -2, "gives": ["s_nora_out"], "lines": [["a", "All right."]], "replies": [{"say": "Good.", "lines": [["a", "Is it?"]]}]}])
	equal(game.waiting("nora").size(), 1, "each detective only has their own words")
	equal(game.dispatch(_say("cruz", "ask", "t_robbery")), "they're waiting for an answer", "nothing else comes first")
	ok(game.dispatch({"type": "reply", "person": "nora", "choice": 1}) != "", "and it has to be one of the answers")
	var patience: int = state["patience"]
	equal(game.dispatch({"type": "reply", "person": "nora", "choice": 0}), "", "it's said")
	equal(state["patience"], patience - 2, "it can cost something")
	ok("s_nora_out" in game.case_file and game.first_words["s_nora_out"]["asked"] == "I promise.", "or bring something out")
	equal(game.court["said"], [{"person": "nora", "by": "cruz", "block": 0, "kind": "promise", "said": "I promise."}], "a promise stays on file")
	equal(game.told["nora"].map(func(entry: Dictionary) -> String: return entry["card"]), ["i_fuse"], "and so does what it gave away")
	equal(state["log"].back()["lines"], [["cruz", "I promise."], ["nora", "All right."]], "both of them are heard")
	equal(game.dispatch({"type": "reply", "person": "nora", "choice": 0}), "", "one answer can lead to another")
	_do(game, [_say("cruz", "ask", "t_robbery")])


## A call fits between two trips. Nobody can show anything, and only some people can be reached that way.
func test_investigation_calls() -> void:
	var game := _past_scene([])
	game._gain(["tolliver", "carol"])
	ok(game.dispatch({"type": "go", "plan": {"cruz": "tolliver"}}) != "", "some people are only a voice")
	ok(game.dispatch({"type": "call", "by": "cruz", "person": "dutton"}) != "", "and some have to be seen")
	var on := game.block
	_do(game, [{"type": "call", "by": "price", "person": "tolliver"}, _say("price", "ask", "dutton")])
	ok("s_tolliver_cards" in game.case_file, "he answers for his friend")
	ok(game.dispatch(_say("price", "confront", "dutton")) != "", "nobody leans on a witness by telephone")
	_do(game, [{"type": "end_talk", "person": "tolliver", "witness": true}, {"type": "finish_talks"}])
	equal([game.phase, game.block, game.calls_left], ["desk", on, 1], "and no time has passed")
	_do(game, [{"type": "call", "by": "cruz", "person": "carol"}, {"type": "end_talk", "person": "carol", "witness": false}, {"type": "finish_talks"}])
	ok(game.dispatch({"type": "call", "by": "cruz", "person": "tolliver"}) != "", "there's time for two")
	_do(game, [{"type": "wait"}])
	equal(game.calls_left, 2, "until the next half day")


## Somebody with the right to can say yes, and then nobody needs a judge.
func test_investigation_consent() -> void:
	var game := _past_scene([])
	game._gain(["carol", "apartment"])
	ok(game.dispatch({"type": "consent_search", "place": "apartment"}) != "", "not without asking")
	_do(game, [{"type": "call", "by": "cruz", "person": "carol"}, _say("cruz", "ask", "t_look"), {"type": "end_talk", "person": "carol", "witness": false}, {"type": "finish_talks"}])
	equal(game.consents, {"apartment": "carol"}, "she says yes")
	_do(game, [{"type": "consent_search", "place": "apartment"}])
	equal([game.phase, game.site, game.court["searches"][0]["consent"]], ["briefing", "apartment", "carol"], "and that opens the door")


## The first officer is told what the newspaper is told, and then everybody can read it.
func test_investigation_the_press() -> void:
	for answer: String in ["nothing", "confirm", "trade"]:
		var game := _past_scene([])
		_do(game, [{"type": "wait"}, {"type": "wait"}, {"type": "wait"}])
		ok(game.press_waiting(), "the Herald calls once")
		_do(game, [{"type": "press", "answer": answer}])
		ok(not game.press_waiting() and game.dispatch({"type": "press", "answer": answer}) != "", "and not again")
		_do(game, [{"type": "wait"}])
		equal("r_paper" in game.case_file, answer != "nothing", "what it's told is in the paper")
		equal("r_dunne" in game.case_file, answer == "trade", "and it can be worth something")


## Follow-ups and interrogations begin where the last talk ended.
func test_investigation_coming_back() -> void:
	for person: String in ["nora", "denny", "dutton", "skip", "tina", "marek"]:
		for custody: bool in [false, true]:
			var game := _past_scene([])
			game._gain([person])
			if person != "nora":
				_do(game, [{"type": "go", "plan": {"cruz": person}}, {"type": "end_talk", "person": person, "witness": false}, {"type": "finish_talks"}])
			if custody:
				game.arrest = {"person": person}
			_do(game, [{"type": "go", "plan": {"cruz": person, "price": person}, "custody": custody}])
			var log: Array = game.people[person]["log"].filter(func(entry: Dictionary) -> bool: return entry["block"] == game.block)
			equal(log.map(func(entry: Dictionary) -> String: return entry["verb"]), ["open"], "%s says something first" % person)


## In the other telling the evidence leads to somebody else, and nothing the first one leads with is left lying about.
func test_investigation_the_other_telling() -> void:
	var game := Investigation.new({"case": "starlite", "detectives": ["cruz", "price"], "seed": 1, "version": "b"})
	ok(not game.data["items"].has("w_bag") and game.data["items"]["w_sbag"]["points_to"] == "skip", "the bag is somewhere else")
	ok(not game.data["people"]["dutton"].has("confession") and game.data["people"]["skip"].has("confession"), "and so is the confession")
	ok(game.data["items"]["i_shards"]["tests"]["materials"]["text"].contains("Ford"), "the lab says something else")
	for i in 3:
		var played := Player.new(Investigation.new({"case": "starlite", "detectives": ["cruz", "price"], "seed": i, "version": "b"}), "random").play()
		equal(JSON.stringify(Investigation.restore(Catalog.integers(JSON.parse_string(JSON.stringify(played.to_save())))).record()), JSON.stringify(played.record()), "and a save opens the same telling")


## Every request the desk can make, and it all replays.
func test_investigation_desk_actions() -> void:
	var game := _past_scene(["i_tape"])
	game._gain(["dutton", "skip", "denny", "r_denny_1981"])
	equal(game.dispatch({"type": "lineup", "person": "nora"}), "Records has no booking photograph of Nora Pell on your desk", "no picture, no lineup")
	_do(game, [{"type": "lineup", "person": "denny"}, {"type": "subpoena", "target": "dutton", "kind": "bank"}])
	ok(game.dispatch({"type": "subpoena", "target": "dutton", "kind": "phone"}) != "", "one subpoena a half day")
	_do(game, [{"type": "broadcast", "target": "dutton", "favor": false}, {"type": "old_files", "target": "nora"}, {"type": "informant", "informant": "lottie", "about": "denny"}])
	equal(game.calls_left, 1, "an informant takes a call")
	ok("tip_lottie_denny" in game.case_file, "and answers right away")
	_do(game, [{"type": "book_polygraph"}])
	ok(game.dispatch({"type": "polygraph", "person": "denny"}) != "", "not until the next half day")
	_do(game, [{"type": "wait"}])
	ok("shop" in game.places, "patrol reports the next half day")
	ok(not "r_dutton_debt" in game.case_file, "a subpoena takes two")
	equal(game.dispatch({"type": "polygraph", "person": "dutton"}).get_slice(":", 0), "Cal Dutton won't sit for it", "somebody can refuse")
	_do(game, [{"type": "polygraph", "person": "denny"}, {"type": "end_talk", "person": "denny", "witness": false}, {"type": "finish_talks"}])
	ok("poly_denny" in game.case_file, "the chart is filed")
	ok("r_dutton_debt" in game.case_file, "and the bank has answered")
	_do(game, [{"type": "go", "plan": {"cruz": "nora"}}])
	equal(game.talks.size(), 2, "a trip takes both of them")


## Outside events move the lab, Records and patrol. They come from the seed alone, and a favor gets around them.
func test_investigation_outside_events() -> void:
	var seen := {}
	for seed_ in 60:
		var plans := ["", "b", "m"].map(func(version: String) -> Array: return Investigation.Events.plan({"seed": seed_, "version": version, "events": true}))
		equal([plans[1], plans[2]], [plans[0], plans[0]], "the telling never changes them")
		equal(plans[0].size(), 2, "two in a case")
		ok(plans[0][0]["until"] < plans[0][1]["from"], "never on top of each other")
		for event: Dictionary in plans[0]:
			seen[event["id"]] = true
	equal(seen.size(), 8, "all of them turn up")
	ok(Investigation.new({"case": "starlite", "detectives": ["cruz", "price"], "seed": 1}).events.is_empty(), "an older save has none")
	var all: Array = Investigation.Catalog.load_json(Investigation.Events.PATH)["events"]
	for id: String in ["double", "clean_table", "teletype", "oranges"]:
		var event: Dictionary = all.filter(func(one: Dictionary) -> bool: return one["id"] == id)[0]
		for favor: bool in [false, true]:
			var games := [_game(), _game()]
			for game: Investigation in games:
				if game == games[1]:
					game.events = [event.merged({"from": 1, "until": 3})]
				_do(game, [ROLES] + _list(game) + [{"type": "mark", "item": "i_paint", "on": true}, {"type": "release"}, {"type": "lab", "item": "i_paint", "tests": [{"test": "materials"}]}, {"type": "records", "card": "nora"}, {"type": "broadcast", "target": "nora"}])
				if favor and event["desk"] != "patrol":
					_do(game, [{"type": "favor", "desk": event["desk"], "card": "i_paint" if event["desk"] == "lab" else "nora"}])
			ok(games[1].news.any(func(item: Dictionary) -> bool: return item.get("event", "") == id), "somebody calls about it")
			var due := func(game: Investigation) -> int:
				if event["desk"] == "lab":
					return game.lab[0]["due"]
				return game.requests.filter(func(entry: Dictionary) -> bool: return (entry["card"] == "nora") == (event["desk"] == "records"))[0]["due"]
			equal(due.call(games[1]) - due.call(games[0]), 0 if favor and event["desk"] != "patrol" else int(event["delay"]), "%s, favor %s" % [id, favor])
			for other: String in ["lab", "records", "patrol"]:
				if other != event["desk"]:
					ok(Investigation.Events.at(games[1], other).is_empty(), "nobody else notices")


## Something already waiting moves when the trouble starts, and the tests on it stay in order.
func test_investigation_events_move_what_is_waiting() -> void:
	var event: Dictionary = Investigation.Catalog.load_json(Investigation.Events.PATH)["events"].filter(func(one: Dictionary) -> bool: return one["id"] == "hallway")[0]
	var game := _game()
	game.events = [event.merged({"from": 2, "until": 3})]
	_do(game, [ROLES] + _list(game) + [{"type": "mark", "item": "i_ticket", "on": true}, {"type": "release"},
		{"type": "lab", "item": "i_ticket", "tests": [{"test": "fibers"}, {"test": "ninhydrin"}, {"test": "handwriting"}]}])
	var before: Array = game.lab.map(func(entry: Dictionary) -> int: return entry["due"])
	_do(game, [{"type": "wait"}])
	var after: Array = game.lab.map(func(entry: Dictionary) -> int: return entry["due"])
	equal(after, [before[0], before[1] + 1, maxi(before[2], before[1] + 1)], "prints are late, and the handwriting waits for them")
