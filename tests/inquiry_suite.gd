extends "res://tests/suite.gd"
## Short ways to play the investigation, shared by its tests and the trial's.

const Inquiry := preload("res://src/inquiry/inquiry.gd")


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


## One sensible way through: listen first, pin the lies down, then use the proof.
func _solve(grounds := ["e_stub", "s_walter_bell"]) -> Inquiry:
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
		{"type": "warrant", "place": "p_drive", "cards": grounds},
		{"type": "board", "slot": "who", "value": "joey"},
		{"type": "board", "slot": "window", "value": ["e_envelope", "s_ines_call", "s_walter_bell", "s_rosa_robber"]},
		{"type": "board", "slot": "car", "value": ["e_stub", "s_otis_lost"]},
		{"type": "board", "slot": "others", "value": ["r_dana", "s_ines_kerb"]},
		{"type": "review"},
	])
	return game
