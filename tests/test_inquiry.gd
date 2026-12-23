extends "res://tests/suite.gd"
## The investigation prototype: rules, the case data, and what guessing gets you.

const Inquiry := preload("res://src/inquiry/inquiry.gd")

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


func _game(squad := ["cruz", "price"]) -> Inquiry:
	return Inquiry.new({"case": "blue_marlin", "detectives": squad})


func _do(game: Inquiry, steps: Array) -> void:
	for step: Dictionary in steps:
		equal(game.dispatch(step), "", str(step))


func _visit(who: String, place: String) -> Dictionary:
	return {"type": "visit", "detective": who, "place": place}


func _ask(person: String, card: String, verb := "ask") -> Dictionary:
	return {"type": verb, "person": person, "card": card}


func _confront(person: String, statement: String, card: String) -> Dictionary:
	return {"type": "confront", "person": person, "statement": statement, "card": card}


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
	ok("e_spike" in held.hand, "Price notices the stub spike")
	_do(held, [_ask("joey", "t_keys", "pin"), _confront("joey", "s_joey_stub", "e_spike")])
	ok("s_joey_stub" in held.hand and "s_joey_lost" in held.hand, "holding it back gets two stories")
	_do(shown, [_ask("joey", "e_spike"), _ask("joey", "t_keys", "pin")])
	ok("s_joey_stub" not in shown.hand, "showing it first loses the lie")


func test_inquiry_bad_confrontations_bring_a_lawyer() -> void:
	var game := _game()
	_do(game, [_visit("cruz", "p_drive"), _ask("joey", "t_time"), _confront("joey", "s_joey_booth", "e_tag")])
	equal(game.people["joey"]["patience"], 2, "one ask and one bad confrontation")
	_do(game, [{"type": "leave"}, _visit("price", "p_lobby"), {"type": "leave"}, {"type": "end_shift"}, _visit("cruz", "p_drive"),
			_confront("joey", "s_joey_booth", "e_smudge")])
	ok(game.people["joey"]["lawyer"], "the second bad confrontation ends it")
	ok(game.dispatch(_ask("joey", "t_cap")) != "", "no more questions")


func test_inquiry_solved_by_reasoning() -> void:
	var game := _solve()
	equal(game.review, [] as Array[String], "the prosecutor has nothing left to ask")
	_do(game, [{"type": "arrest"}])
	equal(game.ending["result"], "right_strong", "the case holds")


func test_inquiry_save_replays() -> void:
	var game := _solve()
	var saved: Variant = JSON.parse_string(JSON.stringify(game.to_save()))
	var again: Inquiry = Inquiry.restore(preload("res://src/io/catalog.gd").integers(saved))
	ok(again != null, "the save loads")
	equal(again.hand, game.hand, "same hand")
	equal(again.board, game.board, "same board")


func test_inquiry_wrong_theory_is_not_flagged() -> void:
	var game := _game()
	_do(game, [_visit("cruz", "p_drive"), _ask("otis", "t_sedan"), {"type": "leave"},
		{"type": "board", "slot": "who", "value": "dana"}, {"type": "board", "slot": "window", "value": ["s_otis_reed"]}, {"type": "review"}])
	for question: String in game.review:
		ok(question.ends_with("?") or not question.contains("wrong"), "she asks, she doesn't judge")
	_do(game, [{"type": "arrest"}])
	equal(game.ending["result"], "dana", "arresting Reed fails")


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


## Someone playing cards at random should rarely end up with a case that holds, or even the right name.
func test_inquiry_guessing_does_not_work() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var broken := 0
	for i in 40:
		var game := _game()
		while game.phase != "debrief":
			_random_step(game, dice)
		broken += int("s_joey_none" in game.hand and "e_envelope" in game.hand)
	ok(broken <= 4, "random play cracked Joey and found the money %d times in 40" % broken)


func _random_step(game: Inquiry, dice: RandomNumberGenerator) -> void:
	if game.phase == "office":
		if not game.available.is_empty():
			var open := game.places.filter(game.is_open)
			equal(game.dispatch(_visit(game.available[0], open[dice.randi() % open.size()])), "", "visit")
			return
		for i in 2:
			game.dispatch({"type": "request", "desk": ["lab", "records"][dice.randi() % 2], "card": game.hand[dice.randi() % game.hand.size()]})
		var targets := game.search_targets()
		if not targets.is_empty():
			game.dispatch({"type": "warrant", "place": targets[dice.randi() % targets.size()], "cards": [game.hand[dice.randi() % game.hand.size()]]})
		if game.dispatch({"type": "end_shift"}) != "":
			game.dispatch({"type": "close"})
		return
	var plays := []
	for person: String in game.present():
		for id: String in game.hand:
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


## One sensible way through: listen first, pin the lies down, then use the proof.
func _solve() -> Inquiry:
	var game := _game()
	_do(game, [
		_visit("cruz", "p_lobby"), _ask("rosa", "t_robber"), _ask("rosa", "t_robber", "pin"), _ask("rosa", "t_envelope"),
		_ask("walter", "t_time", "pin"), {"type": "leave"},
		_visit("price", "p_drive"), _ask("otis", "t_sedan"), _ask("otis", "s_otis_reed", "pin"), _ask("otis", "t_keys"), _ask("otis", "t_keys", "pin"),
		_ask("joey", "t_time", "pin"), _ask("joey", "t_sedan", "pin"), {"type": "leave"},
		{"type": "request", "desk": "records", "card": "dana"}, {"type": "request", "desk": "records", "card": "leo"}, {"type": "end_shift"},
		_visit("cruz", "p_gulfway"), _ask("ines", "t_courier", "pin"), _ask("ines", "leo", "pin"), {"type": "leave"},
		_visit("price", "p_marsh"), _ask("leo", "t_time"), _confront("leo", "s_leo_room", "e_carbon"), _ask("leo", "t_keys", "pin"), {"type": "leave"},
		{"type": "end_shift"},
		_visit("cruz", "p_drive"), _confront("joey", "s_joey_stub", "e_stub"), _confront("joey", "s_joey_lost", "s_otis_lost"), {"type": "leave"},
		{"type": "warrant", "place": "p_drive", "cards": ["e_stub", "s_walter_bell"]},
		{"type": "board", "slot": "who", "value": "joey"},
		{"type": "board", "slot": "window", "value": ["e_envelope", "s_ines_call", "s_walter_bell", "s_rosa_robber"]},
		{"type": "board", "slot": "car", "value": ["e_stub", "s_otis_lost"]},
		{"type": "board", "slot": "others", "value": ["r_dana", "s_ines_kerb"]},
		{"type": "review"},
	])
	return game
