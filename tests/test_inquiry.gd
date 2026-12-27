extends "res://tests/inquiry_suite.gd"
## The investigation prototype: rules, the case data, and what guessing gets you.

## Facts the case can't be solved without. Each needs two separate ways to find it.
const KEY_FACTS := {
	"Marsh never collected the car": ["e_stub", "e_spike", "s_ines_kerb", "s_otis_leo"],
	"the booth was empty": ["s_walter_bell", "s_ines_kerb", "s_pruitt_jacket"],
	"Joey knew the pickup was late": ["s_ines_call", "e_pad", "s_joey_call"],
	"Reed was elsewhere": ["e_letter", "r_dana"],
	"Marsh was in the bar": ["l_bar", "s_walter_leo"],
	"the robber was tall": ["s_rosa_stoop", "l_window", "o_seat"],
	"Reed lent the car": ["s_dana_loan", "e_carbon", "l_tag"],
	"the payroll": ["e_envelope"],
}


func test_inquiry_repeated_question_is_refused() -> void:
	var game := _game()
	_do(game, [_visit("cruz", "p_drive"), _ask("joey", "t_sedan")])
	var patience: int = game.people["joey"]["patience"]
	ok(game.dispatch(_ask("joey", "t_sedan")) != "", "the same question can't be asked twice")
	equal(game.people["joey"]["patience"], patience, "a refused play costs nothing")


func test_inquiry_showing_evidence_early_changes_the_story() -> void:
	var held := _game()
	var shown := _game()
	for game: Inquiry in [held, shown]:
		_do(game, [_visit("price", "p_drive")])
	ok("e_spike" in held.case_file, "Price notices the stub spike")
	_do(held, [_ask("joey", "t_keys", "pin"), _confront("joey", "s_joey_stub", "e_spike")])
	ok("s_joey_stub" in held.case_file and "s_joey_lost" in held.case_file, "holding it back gets two stories")
	_do(shown, [_ask("joey", "e_spike"), _ask("joey", "t_keys", "pin")])
	ok("s_joey_stub" not in shown.case_file, "showing it first loses the lie")


func test_inquiry_bad_confrontations_bring_a_lawyer() -> void:
	var game := _game()
	_do(game, [_visit("cruz", "p_drive"), _ask("joey", "t_time"), _mark("key_tag"), _confront("joey", "s_joey_booth", "e_tag")])
	equal(game.people["joey"]["patience"], 2, "one ask and one bad confrontation")
	_do(game, [{"type": "leave"}, _visit("price", "p_lobby"), _mark("counter_smudge"), {"type": "leave"}, {"type": "end_shift"}, _visit("cruz", "p_drive"),
			_confront("joey", "s_joey_booth", "e_smudge")])
	ok(game.people["joey"]["lawyer"], "the second bad confrontation ends it")
	ok(game.dispatch(_ask("joey", "t_cap")) != "", "no more questions")


func test_inquiry_solved_by_reasoning() -> void:
	var game := _solve()
	equal(game.review, [] as Array[String], "the prosecutor has nothing left to ask")
	_do(game, [{"type": "arrest"}])
	equal(game.phase, "court", "the right arrest goes to trial")


func test_inquiry_save_replays() -> void:
	var game := _solve()
	var saved: Variant = JSON.parse_string(JSON.stringify(game.to_save()))
	var again: Inquiry = Inquiry.restore(preload("res://src/io/catalog.gd").integers(saved))
	ok(again != null, "the save loads")
	equal(again.case_file, game.case_file, "same case_file")
	equal(again.board, game.board, "same board")


func test_inquiry_wrong_theory_is_not_flagged() -> void:
	var game := _game()
	_do(game, [_visit("cruz", "p_drive"), _ask("otis", "t_sedan"), {"type": "leave"},
		{"type": "board", "slot": "who", "value": "dana"}, {"type": "board", "slot": "window", "value": ["s_otis_reed"]}, {"type": "review"}])
	for question: String in game.review:
		ok(question.ends_with("?") or not question.contains("wrong"), "she asks, she doesn't judge")


func test_inquiry_thin_file_comes_back() -> void:
	var game := _game()
	_do(game, [_visit("cruz", "p_drive"), _ask("otis", "t_sedan"), {"type": "leave"},
		{"type": "board", "slot": "who", "value": "dana"}, {"type": "board", "slot": "window", "value": ["s_otis_reed"]}, {"type": "arrest"}])
	equal(game.phase, "office", "the investigation goes on")
	equal(game.shift, 1, "no time is lost")
	ok(not game.returned["words"].is_empty(), "she says why")
	ok(game.dispatch({"type": "arrest"}) != "", "the same file can't go up twice")
	_do(game, [{"type": "end_shift"}])


func test_inquiry_anyone_with_a_file_is_tried() -> void:
	for game: Inquiry in [_against_dana(), _against_leo(), _solve()]:
		ok(game.standing() in ["enough", "solid"], "%s: %s" % [game.board["who"], game.standing()])
		_do(game, [{"type": "arrest"}])
		equal(game.phase, "court", "the arrest goes to trial")
		equal(game.trial.defendant, game.board["who"], "the person on the board is the defendant")


## Nothing the player can read before the closed door may say who did it.
func test_inquiry_ending_keeps_the_truth_apart() -> void:
	var game := _game()
	_do(game, [{"type": "close"}])
	equal(game.ending, {"result": "none"}, "the ending has no solution in it")
	ok(not game.record()["truth"]["culprit"].is_empty(), "the record keeps the truth for the campaign")


func test_inquiry_marking_evidence() -> void:
	var game := _game()
	_do(game, [_visit("cruz", "p_lobby")])
	ok("e_smudge" not in game.case_file, "the room starts unmarked")
	_do(game, [_mark("coffee_cup"), _mark("counter_smudge")])
	equal(game.numbers, {"n_coffee_cup": 1, "e_smudge": 2}, "markers count up in the order things are marked")
	ok(game.dispatch(_mark("counter_smudge")) != "", "nothing is marked twice")
	ok(game.dispatch(_mark("blue_cap")) != "", "only what's in this room")


func test_inquiry_unmarked_things_are_lost_when_the_scene_is_released() -> void:
	var game := _game()
	_do(game, [_visit("cruz", "p_lobby"), _mark("ashtray"), {"type": "leave"}, {"type": "end_shift"}])
	ok(game.news.any(func(item: Dictionary) -> bool: return item["title"] == "The Blue Marlin lobby"), "the player is told")
	_do(game, [_visit("cruz", "p_lobby")])
	ok(game.dispatch(_mark("counter_smudge")) != "", "the smudge has been wiped away")
	ok(game.props("p_lobby").any(func(prop: Dictionary) -> bool: return prop["id"] == "ashtray"), "marked things stay in the picture")


func test_inquiry_hidden_things_need_a_good_eye() -> void:
	var game := _game(["cruz", "price"])
	_do(game, [_visit("cruz", "p_drive")])
	ok(game.dispatch(_mark("stub_spike")) != "", "Cruz hasn't noticed the spike")
	_do(game, [{"type": "leave"}, _visit("price", "p_drive")])
	ok(game.numbers.has("e_spike"), "Price has, and it gets a marker")


func test_inquiry_rooms_are_complete() -> void:
	var game := _game()
	var rooms: Dictionary = preload("res://src/io/catalog.gd").load_json("res://data/inquiry/rooms.json")
	for place: Dictionary in game.data["places"].values():
		var room: Dictionary = place["room"]
		var spots: Dictionary = rooms[room["base"]]["spots"]
		var used := {}
		for prop: Dictionary in room["props"]:
			ok(spots.has(prop["spot"]) and not used.has(prop["spot"]), "%s has a place of its own" % prop["id"])
			ok(game.data["cards"].has(prop["card"]), "%s can be marked" % prop["id"])
			used[prop["spot"]] = true
		equal(room["people"].keys(), place["people"], "everyone here is in the picture")
	for id: String in game.data["people"]:
		ok(game.expression(id) in Inquiry.EXPRESSIONS, "%s has a face" % id)


## Counts the separate ways to get each card: every answer, break, place, search or report is one way.
func test_inquiry_key_facts_have_two_routes() -> void:
	var game := _game()
	for fact: String in KEY_FACTS:
		var routes := 0
		for id: String in KEY_FACTS[fact]:
			routes += _count_gives(game.data, id)
		ok(routes >= (2 if fact != "the payroll" else 1), "%s has %d routes" % [fact, routes])


func test_inquiry_every_card_can_be_found() -> void:
	var game := _game()
	for id: String in game.data["cards"]:
		ok(id in game.data["start_cards"] or _count_gives(game.data, id) > 0, "%s can be found" % id)


## Someone asking at random should rarely end up with a case that holds, or even the right name.
func test_inquiry_guessing_does_not_work() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var broken := 0
	for i in 40:
		var game := _game()
		while game.phase != "debrief":
			_random_step(game, dice)
		broken += int("s_joey_none" in game.case_file and "e_envelope" in game.case_file)
	ok(broken <= 4, "random play cracked Joey and found the money %d times in 40" % broken)


func _random_step(game: Inquiry, dice: RandomNumberGenerator) -> void:
	if game.phase == "office":
		if not game.available.is_empty():
			var open := game.places.filter(game.is_open)
			equal(game.dispatch(_visit(game.available[0], open[dice.randi() % open.size()])), "", "visit")
			return
		for i in 2:
			game.dispatch({"type": "request", "desk": ["lab", "records"][dice.randi() % 2], "card": game.case_file[dice.randi() % game.case_file.size()]})
		var targets := game.search_targets()
		if not targets.is_empty():
			game.dispatch({"type": "warrant", "place": targets[dice.randi() % targets.size()], "cards": [game.case_file[dice.randi() % game.case_file.size()]]})
		if game.dispatch({"type": "end_shift"}) != "":
			game.dispatch({"type": "close"})
		return
	var plays := []
	for person: String in game.present():
		for id: String in game.case_file:
			for verb: String in ["ask", "pin"]:
				if game.check_talk(verb, person, id) == "":
					plays.append(_ask(person, id, verb))
			for statement: String in game.standing_statements(person):
				if game.check_confront(person, statement, id) == "":
					plays.append(_confront(person, statement, id))
	equal(game.dispatch({"type": "leave"} if plays.is_empty() else plays[dice.randi() % plays.size()]), "", "random play")


func _count_gives(value: Variant, id: String) -> int:
	var total := 0
	if value is Dictionary:
		total += int(value.get("card", "") is String and value.get("card", "") == id and value.has("spot"))
		for key: Variant in value:
			if key in ["gives", "finds"]:
				total += int(id in value[key])
			elif key == "eye":
				for seen: Array in value[key].values():
					total += int(id in seen)
			else:
				total += _count_gives(value[key], id)
	elif value is Array:
		for item: Variant in value:
			total += _count_gives(item, id)
	return total
