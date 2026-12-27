extends "res://tests/suite.gd"
## The rules of the new investigation, on the Starlite case.

const Catalog := preload("res://src/io/catalog.gd")
const Affidavit := preload("res://src/investigation/affidavit.gd")
const Investigation := preload("res://src/investigation/investigation.gd")
const Player := preload("res://tools/investigation_player.gd")


func _game(squad := ["cruz", "price"], seed_ := 1) -> Investigation:
	return Investigation.new({"case": "starlite", "detectives": squad, "seed": seed_})


func _do(game: Investigation, steps: Array) -> void:
	for step: Dictionary in steps:
		equal(game.dispatch(step), "", str(step))


func _say(by: String, verb: String, card: String, statement := "") -> Dictionary:
	return {"type": "talk", "by": by, "verb": verb, "card": card, "statement": statement}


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
	_do(game, _look(items) + [{"type": "release"}])
	return game


func _to_dutton(items := ["i_shards"], squad := ["cruz", "price"], custody := false) -> Investigation:
	var game := _past_scene(items, squad)
	_do(game, [{"type": "go", "plan": {squad[0]: "dutton", squad[1]: "dutton"}, "custody": custody}])
	return game


func test_investigation_roles_and_leads() -> void:
	var game := _game()
	ok(game.dispatch({"type": "roles", "roles": {"cruz": "canvass"}}) != "", "both partners need a role")
	_do(game, [{"type": "roles", "roles": {"cruz": "canvass", "price": "search"}}])
	ok("i_shoe" not in game.visible_items(), "the shoe print needs a lead")
	ok(game.dispatch({"type": "look", "item": "i_shoe"}) != "", "it can't be looked at yet")
	ok(game.dispatch({"type": "approach", "detective": "price", "person": "nora"}) != "", "the searcher doesn't interview")
	_do(game, [{"type": "approach", "detective": "cruz", "person": "nora"}, _say("cruz", "ask", "t_closing")])
	ok("i_shoe" in game.visible_items(), "an answer opens the shoe print")
	ok("i_fuse" not in game.topics(), "nobody can ask about a thing nobody has found")
	_do(game, _look(["i_fuse"], false) + [_say("cruz", "ask", "i_fuse")])
	ok("dutton" in game.case_file, "a find opens a question that names somebody")
	_do(game, [{"type": "end_talk", "person": "nora", "witness": false}])
	ok(game.dispatch({"type": "approach", "detective": "cruz", "person": "nora"}) != "", "an interview that is over stays over")


func test_investigation_both_roles_the_same() -> void:
	var game := _game()
	_do(game, [{"type": "roles", "roles": {"cruz": "canvass", "price": "canvass"}}, {"type": "approach", "detective": "cruz", "person": "nora"}, {"type": "approach", "detective": "price", "person": "denny"}])
	ok(game.dispatch({"type": "look", "item": "i_fuse"}) != "", "nobody is searching")
	_do(game, [{"type": "hold"}])
	equal([game.block, game.phase], [1, "scene"], "holding the scene costs the afternoon")
	_do(game, [{"type": "roles", "roles": {"cruz": "search", "price": "search"}}, {"type": "look", "item": "i_fuse"}])
	ok(game.dispatch({"type": "hold"}) != "", "it can't be held overnight")


func test_investigation_lab_groups() -> void:
	var items := ["i_tray", "i_mug", "i_ash", "i_fuse", "i_shards", "i_tape", "i_paint"]
	var game := _past_scene(items)
	equal(game.lab.size(), 7, "everything marked goes to the lab")
	var by_block := {}
	while game.blocks_left() > 0:
		_do(game, [{"type": "wait"}])
		by_block[game.block] = game.results.size()
	equal([by_block[2], by_block[4]], [3, 6], "three things come back each shift")
	ok(not game.results.has("i_tape"), "slow work comes last")
	equal(_past_scene(items).lab, _past_scene(items).lab, "the same seed gives the same order")
	var orders := {}
	for seed_ in 12:
		orders[str(_past_scene(items, ["cruz", "price"], seed_).lab)] = true
	ok(orders.size() > 6, "another seed gives another order")
	ok("i_fuse" in _past_scene(["i_shards"]).missed(), "what wasn't marked is missed")


func test_investigation_favors() -> void:
	var game := _past_scene(["i_tape"])
	_do(game, [{"type": "favor", "desk": "lab", "card": "i_tape"}, {"type": "wait"}])
	ok(game.results.has("i_tape"), "a favor brings one thing back in the next block")
	equal(game.favors, 1, "and costs one")
	_do(game, [{"type": "records", "card": "nora"}, {"type": "favor", "desk": "records", "card": "nora"}, {"type": "wait"}])
	ok("r_nora" in game.case_file, "Records shares the same favors")
	equal(game.favor_problem("lab"), "no favors left", "and they run out")
	var flooded := _game()
	_do(flooded, [{"type": "roles", "roles": {"cruz": "canvass", "price": "search"}}] + _look(flooded.visible_items()) + [{"type": "release"}])
	ok(flooded.favor_problem("lab") != "" and flooded.favor_problem("records") == "", "a flooded lab does no favors")


func test_investigation_solid_only_with_a_result() -> void:
	var game := _to_dutton(["i_tape"])
	_do(game, [_say("cruz", "pin", "t_door"), _say("cruz", "confront", "i_tape", "s_dutton_gone")])
	ok("s_dutton_gone" in game.standing("dutton"), "the lab hasn't reported, so the story holds")
	ok("s_dutton_excuse" in game.case_file, "and he has explained it away")
	game = _past_scene(["i_tape"])
	_do(game, [{"type": "favor", "desk": "lab", "card": "i_tape"}, {"type": "wait"}, {"type": "go", "plan": {"cruz": "dutton", "price": "dutton"}},
		_say("cruz", "pin", "t_door"), _say("cruz", "confront", "i_tape", "s_dutton_gone")])
	ok("s_dutton_cracked" in game.case_file, "with the result and the story pinned down, it breaks")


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


func test_investigation_repeats_cost_and_give_nothing() -> void:
	var game := _to_dutton()
	_do(game, [_say("cruz", "ask", "t_night")])
	var patience: int = game.people["dutton"]["patience"]
	var size := game.case_file.size()
	_do(game, [_say("cruz", "ask", "t_night")])
	equal([game.case_file.size(), patience - game.people["dutton"]["patience"]], [size, 2], "a repeated question")


func test_investigation_every_action_always_answers() -> void:
	# All six actions, on everything, give an answer or end the conversation.
	for squad: Array in [["cruz", "bell"], ["price", "vega"]]:
		for person: String in ["nora", "denny"]:
			for verb: String in Investigation.VERBS:
				var game := _game(squad)
				_do(game, [{"type": "roles", "roles": {squad[0]: "canvass", squad[1]: "search"}}])
				_do(game, _look(["i_fuse", "i_skates", "i_tires"], false) + [{"type": "approach", "detective": squad[0], "person": person}])
				for id: String in game.topics():
					if game.is_silent(person):
						break
					ok(game.line(squad[0], verb, id, "", person) != "", "%s has a line" % verb)
					_do(game, [_say(squad[0], verb, id)])
					ok(game.people[person]["log"].back()["text"] != "", "%s gets an answer" % verb)


func test_investigation_lawyer() -> void:
	var game := _to_dutton()
	for i in 6:
		if not game.is_silent("dutton"):
			_do(game, [_say("price", "intimidate", "t_night")])
	ok(game.people["dutton"]["lawyer"], "pushed far enough, he asks for a lawyer")
	ok(game.dispatch(_say("cruz", "ask", "t_night")) != "", "and the questions stop")
	_do(game, [{"type": "end_talk", "person": "dutton", "witness": false}, {"type": "finish_talks"}])
	ok("dutton" not in game.reachable(), "for good")
	equal(game.court["threats"].size() > 0, true, "threats are kept for court")
	game = _past_scene([])
	_do(game, [{"type": "go", "plan": {"price": "denny"}}])
	for i in 8:
		if not game.is_silent("denny"):
			_do(game, [_say("price", "confront", "t_night")])
	ok(game.people["denny"]["lawyer"], "somebody scared can ask too")
	_do(game, [{"type": "end_talk", "person": "denny", "witness": false}, {"type": "finish_talks"}])
	ok("denny" in game.reachable(), "but may choose to talk again")


func test_investigation_bluff_and_its_result() -> void:
	for person: String in ["denny", "dutton"]:
		var game := _past_scene(["i_tape"])
		_do(game, [{"type": "favor", "desk": "lab", "card": "i_tape"}, {"type": "go", "plan": {"cruz": person}}, _say("cruz", "bluff", "i_tape")])
		equal(game.court["bluffs"][0]["true"], null, "nobody knows yet")
		var law: int = game.people[person]["law"]
		_do(game, [{"type": "end_talk", "person": person, "witness": false}, {"type": "finish_talks"}])
		equal(game.court["bluffs"][0]["true"], person == "dutton", "the result proves it right or wrong")
		equal(game.people[person]["law"] < law, person == "denny", "a false claim costs trust")
	var game := _to_dutton(["i_drawer"])
	_do(game, [_say("cruz", "bluff", "i_drawer")])
	ok(not game.data["people"]["dutton"]["bluffs"]["i_drawer"]["believed"], "somebody who wore gloves knows it's false")
	equal(game.people["dutton"]["law"], 7, "and it costs more")


func test_investigation_personalities_decide() -> void:
	var game := _game()
	equal(game.outcome("price", "denny", "intimidate"), "strong", "hard-nosed on the scared")
	equal(game.outcome("price", "dutton", "intimidate"), "backfire", "hard-nosed on the cocky")
	equal(game.outcome("vega", "denny", "intimidate"), "strong", "streetwise on somebody with a record")
	equal(game.outcome("vega", "dutton", "small"), "weak", "streetwise on a professional")
	equal(game.outcome("bell", "dutton", "small"), "strong", "smooth on the cocky")
	equal(game.outcome("cruz", "denny", "small"), "strong", "warm on the scared")
	equal(game.outcome("cruz", "dutton", "intimidate"), "weak", "a warm threat")


func test_investigation_false_confession() -> void:
	var push := [_say("price", "intimidate", "t_night"), _say("price", "bluff", "t_robbery"), _say("price", "bluff", "t_night")]
	var game := _past_scene([])
	_do(game, [{"type": "go", "plan": {"cruz": "denny", "price": "denny"}, "custody": true}] + push)
	ok("s_denny_confess" in game.case_file, "a scared innocent person can be pushed into it")
	ok(not game.people["denny"]["lawyer"], "before asking for a lawyer")
	_do(game, [_say("price", "pin", "t_details")])
	ok("s_denny_wrong" in game.case_file, "and gets the details wrong")
	game = _past_scene([])
	_do(game, [{"type": "go", "plan": {"cruz": "denny", "price": "denny"}}] + push)
	ok("s_denny_confess" not in game.case_file, "only in custody")
	var rare := 0
	for seed_ in 40:
		if "s_denny_confess" in Player.new(_game(["cruz", "price"], seed_), "random").play().case_file:
			rare += 1
	ok(rare < 8, "it's rare: %d of 40 random games" % rare)


func test_investigation_real_confession() -> void:
	var game := _past_scene(["i_tape"])
	_do(game, [{"type": "favor", "desk": "lab", "card": "i_tape"}, {"type": "go", "plan": {"cruz": "dutton", "price": "dutton"}},
		_say("cruz", "pin", "t_door"), _say("cruz", "pin", "t_night"), _say("cruz", "pin", "t_games"),
		{"type": "end_talk", "person": "dutton", "witness": false}, {"type": "finish_talks"},
		{"type": "records", "card": "s_dutton_lodge"}, {"type": "records", "card": "dutton"}, {"type": "wait"}, {"type": "wait"},
		{"type": "go", "plan": {"cruz": "dutton", "price": "dutton"}, "custody": true},
		_say("cruz", "confront", "r_lodge", "s_dutton_lodge"), _say("cruz", "confront", "r_dutton_debt", "s_dutton_fine")])
	ok("s_dutton_admit" not in game.case_file, "two broken stories aren't enough")
	_do(game, [_say("cruz", "confront", "i_tape", "s_dutton_gone")])
	ok("s_dutton_admit" in game.case_file, "the third one ends it")


func test_investigation_abilities() -> void:
	var game := _game(["price", "bell"])
	_do(game, [{"type": "roles", "roles": {"price": "search", "bell": "canvass"}}, {"type": "ability", "by": "price"}])
	equal(game.flagged["scene"].size(), 1, "Sharp eye points at one thing")
	ok(game.dispatch({"type": "ability", "by": "price"}) != "", "once")
	_do(game, [{"type": "approach", "detective": "bell", "person": "denny"}, _say("bell", "ask", "t_night")])
	ok(game.dispatch({"type": "ability", "by": "bell"}) != "", "Good ear isn't used up when there's nothing to hear")
	_do(game, [{"type": "end_talk", "person": "denny", "witness": false}, {"type": "approach", "detective": "bell", "person": "nora"},
		_say("bell", "ask", "t_robber"), _say("bell", "pin", "t_robber"), {"type": "ability", "by": "bell"}])
	equal(game.flagged["nora"], ["s_nora_tall", "s_nora_kneeling"], "Good ear finds the two lines")
	game = _to_dutton(["i_shards"], ["cruz", "vega"])
	_do(game, [_say("cruz", "pin", "t_night"), _say("cruz", "pin", "t_games")])
	var law: int = game.people["dutton"]["law"]
	_do(game, [{"type": "ability", "by": "cruz"}, {"type": "ability", "by": "vega"}])
	ok(game.people["dutton"]["law"] > law, "Reassure gives some back")
	equal(game.flagged["dutton"], ["t_night"], "Read picks out the uneasy subject")
	for person: Dictionary in game.data["people"].values():
		ok(not person["uneasy"].is_empty(), "everybody is uneasy about something")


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
	ok(game.dispatch({"type": "submit", "kind": "arrest"}) != "", "it's blank until a board is committed")
	var pin := func(card: String, to: String, rel: String) -> Dictionary: return {"type": "pin", "board": 0, "card": card, "to": to, "rel": rel}
	_do(game, [{"type": "board_subject", "board": 0, "subject": "dutton"}, pin.call("s_dutton_closet", "subject", "knowledge"), pin.call("s_dutton_swap", "subject", "knowledge"),
		pin.call("i_shards", "subject", "motive"), {"type": "stance", "statement": "s_dutton_swap", "value": "doubted"}, {"type": "commit", "board": 0}])
	equal(game.draft["lines"].map(func(line: Dictionary) -> bool: return line["in"]), [true, false, true], "a doubted statement stays out")
	_do(game, [{"type": "include", "line": 1, "on": true}])
	ok(Affidavit.sentence(game, "dutton", game.draft["lines"][1]).contains("claims"), "added, it's worded as a claim")
	var before := game.block
	_do(game, [{"type": "submit", "kind": "arrest"}])
	equal([game.submitted[0]["approved"], game.block], [false, before + 1], "a refusal costs a block")
	ok(game.news[0]["text"].contains("building") and game.news[0]["text"].contains("Bits of amber"), "and says why")
	equal(game.court["overstated"].size(), 1, "the overstated line is kept for court")
	_do(game, [{"type": "commit", "board": 0}, {"type": "submit", "kind": "search", "place": "shop"}])
	ok(not game.submitted[1]["approved"], "a search needs a string to the place")
	_do(game, [pin.call("s_dutton_van", "shop", "location"), {"type": "commit", "board": 0}])
	_do(game, [{"type": "unpin", "board": 0, "card": "s_dutton_van", "to": "shop"}])
	equal(game.draft["lines"].size(), 4, "a committed board doesn't change with the wall")


func test_investigation_many_strings_are_not_enough() -> void:
	var game := _past_scene(["i_tray", "i_mug", "i_ash", "i_gum", "i_ext"])
	_do(game, [{"type": "wait"}, {"type": "wait"}, {"type": "board_subject", "board": 0, "subject": "dutton"}])
	for item: String in ["i_tray", "i_mug", "i_ash", "i_gum", "i_ext"]:
		_do(game, [{"type": "pin", "board": 0, "card": item, "to": "subject", "rel": "scene"}])
	_do(game, [{"type": "commit", "board": 0}, {"type": "submit", "kind": "arrest"}])
	ok(not game.submitted[0]["approved"], "five wrong strings convince nobody")


func test_investigation_a_warning_changes_the_search() -> void:
	for warned: bool in [true, false]:
		var game := _to_dutton()
		_do(game, [_say("cruz", "pin", "t_robbery"), _say("cruz", "ask", "t_van"), _say("cruz", "ask", "t_money")])
		if warned:
			_do(game, [_say("cruz", "ask", "i_shards")])
		_do(game, [{"type": "end_talk", "person": "dutton", "witness": false}, {"type": "finish_talks"}, {"type": "board_subject", "board": 0, "subject": "dutton"},
			{"type": "pin", "board": 0, "card": "s_dutton_closet", "to": "subject", "rel": "knowledge"}, {"type": "pin", "board": 0, "card": "s_dutton_swap", "to": "subject", "rel": "means"},
			{"type": "pin", "board": 0, "card": "i_shards", "to": "subject", "rel": "scene"}, {"type": "pin", "board": 0, "card": "s_dutton_van", "to": "subject", "rel": "means"},
			{"type": "pin", "board": 0, "card": "s_dutton_van", "to": "shop", "rel": "location"}, {"type": "commit", "board": 0}, {"type": "submit", "kind": "search", "place": "shop"}])
		ok(game.submitted[0]["approved"], "the judge signs")
		equal("w_bag" in game.case_file, not warned, "somebody who was warned has cleaned up")


func test_investigation_the_wrong_person_can_be_charged() -> void:
	var game := _game()
	_do(game, [{"type": "roles", "roles": {"cruz": "canvass", "price": "search"}}, {"type": "approach", "detective": "cruz", "person": "nora"},
		_say("cruz", "ask", "t_robber"), _say("cruz", "ask", "denny"), _say("cruz", "pin", "denny")] + _look(["i_sleep", "i_cash"]) + [{"type": "release"}, {"type": "records", "card": "denny"},
		{"type": "wait"}, {"type": "board_subject", "board": 0, "subject": "denny"}])
	for pin: Array in [["s_nora_tall", "id"], ["s_nora_keys", "means"], ["i_sleep", "scene"], ["i_cash", "possession"], ["r_denny_evict", "motive"]]:
		_do(game, [{"type": "pin", "board": 0, "card": pin[0], "to": "subject", "rel": pin[1]}])
	_do(game, [{"type": "commit", "board": 0}, {"type": "submit", "kind": "arrest"}])
	equal([game.phase, game.ending.get("arrested")], ["over", "denny"], "the DA takes it")
	ok("s_nora_tall" not in game.court["left_out"], "nothing false is recorded")


func test_investigation_solved_without_the_slow_result() -> void:
	var solved := 0
	for seed_ in 10:
		var player := Player.new(_game(["cruz", "price"], seed_), "careful", ["i_tape"])
		var game := player.play()
		ok(not game.results.has("i_tape"), "the slow result never came")
		if game.ending["arrested"] == "dutton":
			solved += 1
	ok(solved >= 9, "careful play solves it anyway: %d of 10" % solved)


func test_investigation_saves_and_random_play() -> void:
	for seed_ in 30:
		var squad: Array = [["cruz", "price"], ["vega", "bell"], ["price", "bell"], ["cruz", "vega"], ["price", "vega"], ["cruz", "bell"]][seed_ % 6]
		var game := Player.new(_game(squad, seed_), "random").play()
		equal(game.phase, "over", "random game %d ends" % seed_)
		var saved: Dictionary = game.Catalog.integers(JSON.parse_string(JSON.stringify(game.to_save())))
		var again: Investigation = Investigation.restore(saved)
		ok(again != null, "random game %d loads" % seed_)
		equal(JSON.stringify(again.record()), JSON.stringify(game.record()), "random game %d is the same after loading" % seed_)


func test_investigation_two_ways_to_every_lead() -> void:
	var data := _game().data
	var sources := {}
	for person: String in data["people"]:
		_sources(data["people"][person], person, sources)
	for item: String in data["items"]:
		var info: Dictionary = data["items"][item]
		if info.has("lead") and item != "i_cash":
			ok(info["lead"].size() >= 2, "%s has two leads" % item)
	for id: String in ["dutton", "s_denny_van", "s_denny_stayed"]:
		ok(sources.get(id, 0) >= 2, "%s can be learned in two ways" % id)
	for id: String in data["cards"]:
		var kind: String = data["cards"][id]["kind"]
		if kind in ["statement", "personal"]:
			ok(sources.get(id, 0) >= 1, "%s can be learned" % id)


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
		var words: Dictionary = data["words"][id]
		ok(words["press"][0].ends_with("?") and words["press"][1] != "" and words["you"] != "", "%s has a question and an answer" % id)
		for verb: String in ["ask", "pin", "confront"]:
			var said := game.line("cruz", verb, id if verb != "confront" else "i_tape", id if verb == "confront" else "", info["by"])
			ok(not said.contains(info["text"]) and not said.contains("How do you know that?"), "%s about %s doesn't read it back: %s" % [verb, id, said])
			ok(not said.contains(words["press"][1].replace("\"", "")), "and doesn't answer itself")
