extends "res://tests/suite.gd"

const Flags := preload("res://ui/look/flags.gd")
const Investigation := preload("res://src/investigation/investigation.gd")


func _game() -> RefCounted:
	var game := Investigation.new({"case": "starlite", "detectives": ["cruz", "price"], "seed": 1, "version": ""})
	game.case_file.append_array(["p_nora"].filter(func(id: String) -> bool: return game.data["cards"].has(id) and id not in game.case_file))
	return game


func _first(game: RefCounted, kind: String) -> String:
	for id: String in game.data["cards"]:
		if game.data["cards"][id]["kind"] == kind:
			if id not in game.case_file:
				game.case_file.append(id)
			return id
	return ""


func test_each_kind_takes_its_own_flags() -> void:
	var game := _game()
	var person := _first(game, "person")
	var thing := _first(game, "evidence")
	equal(game.dispatch({"type": "flag", "card": person, "value": "witness"}), "", "step 1")
	equal(Flags.of(game, person), "witness", "step 2")
	ok(game.dispatch({"type": "flag", "card": thing, "value": "witness"}) != "", "a thing isn't a witness")
	equal(game.dispatch({"type": "flag", "card": thing, "value": "no"}), "", "step 3")
	equal(game.dispatch(Flags.command(game, thing, "no")), "", "step 4")
	equal(Flags.of(game, thing), "", "pressing the same flag takes it off")


func test_statements_keep_using_stances() -> void:
	var game := _game()
	var said := _first(game, "statement")
	equal(game.dispatch(Flags.command(game, said, "bad")), "", "step 6")
	equal(game.stances[said], "contradicted", "step 7")
	equal(Flags.of(game, said), "bad", "step 8")


func test_sorting() -> void:
	var states := {"a": {"flag": "no", "lab": "", "title": "beta", "by": "Y"}, "b": {"flag": "", "lab": "lab", "title": "Gamma", "by": "X"},
		"c": {"flag": "bad", "lab": "", "title": "delta", "by": "Y"}, "d": {"flag": "", "lab": "", "title": "Alpha", "by": "X"}, "e": {"flag": "yes", "lab": "back", "title": "eps", "by": "Y"}}
	var ids := ["a", "b", "c", "d", "e"]
	var info := func(id: String) -> Dictionary: return states[id]
	equal(Flags.sorted(ids, "old", info), ids, "step 9")
	equal(Flags.sorted(ids, "new", info), ["e", "d", "c", "b", "a"], "step 10")
	equal(Flags.sorted(ids, "abc", info), ["d", "a", "c", "e", "b"], "step 11")
	equal(Flags.sorted(ids, "flag", info), ["c", "e", "b", "d", "a"], "step 12")
	equal(Flags.sorted(ids, "by", info, "X"), ["b", "d", "a", "c", "e"], "step 13")
	ok(Flags.matches(states["e"], "back") and Flags.matches(states["e"], "yes"), "a flagged thing keeps its lab status")
