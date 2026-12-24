extends RefCounted
## Plays the investigation by itself, for the tests and the strategy report.
## It knows what the evidence supports when it builds a board, but not who did it: it charges whoever its file supports best.
## It also knows which proof breaks which story, so every style plays its interviews better than a person would.
## Styles: careful, random, mark_all, mark_nothing, intimidate, confront_first, no_bluff, bluffer, scene_first.

const Affidavit := preload("res://src/investigation/affidavit.gd")
const Investigation := preload("res://src/investigation/investigation.gd")
const RngStream := preload("res://src/core/rng_stream.gd")

var game: Investigation
var style: String
var skip: Array  # items never marked
var _dice: RngStream


func _init(new_game: Investigation, new_style: String, new_skip: Array = []) -> void:
	game = new_game
	style = new_style
	skip = new_skip
	_dice = RngStream.new(int(game.setup["seed"]), "player:" + style)


func play() -> Investigation:
	if style == "random":
		return _random()
	_scene()
	for step in 40:
		if game.phase != "desk":
			break
		_desk()
	return game


func _do(command: Dictionary) -> bool:
	return game.dispatch(command) == ""


# --- At the scene ---


func _scene() -> void:
	var squad: Array = game.setup["detectives"]
	if style == "scene_first":
		_do({"type": "roles", "roles": {squad[0]: "search", squad[1]: "search"}})
		_search()
		_do({"type": "release"})
		return
	_do({"type": "roles", "roles": {squad[0]: "canvass", squad[1]: "search"}})
	_search()
	for person: String in game.data["scene"]["people"]:
		_do({"type": "approach", "detective": squad[0], "person": person})
		_interview(person, [squad[0]], true)
		_search()
	_do({"type": "release"})


func _search() -> void:
	var found := true
	while found:
		found = false
		for id: String in game.visible_items():
			if id not in game.looked:
				_do({"type": "look", "item": id})
				found = true
				if id not in skip and _worth_marking(id):
					_do({"type": "mark", "item": id, "on": true})


## A sensible guess from the plain description. Anything that needed a lead, was broken off, or could be measured.
func _worth_marking(id: String) -> bool:
	if style == "mark_nothing":
		return false
	return style == "mark_all" or id in ["i_shoe", "i_tape", "i_shards", "i_fuse", "i_sleep", "i_cash"]


# --- Talking ---


func _interview(person: String, by: Array, witness: bool) -> void:
	var asked := {}
	for step in 40:
		if game.is_silent(person):
			break
		var speaker := _speaker(by, person)
		var next := _question(speaker, person, asked)
		if next.is_empty():
			break
		asked["%s:%s:%s" % [next["verb"], next["card"], next["statement"]]] = true
		if not _do(next):
			break
		_calm(by, person)
		_search_if_opened()
	_do({"type": "end_talk", "person": person, "witness": witness})


func _speaker(by: Array, person: String) -> String:
	var order := ["strong", "fair", "weak", "backfire"]
	var best: String = by[0]
	for id: String in by:
		if order.find(game.outcome(id, person, "small")) < order.find(game.outcome(best, person, "small")):
			best = id
	return best


func _calm(by: Array, person: String) -> void:
	for id: String in by:
		if game.detective(id)["ability"] == "reassure" and not game.is_silent(person):
			var seen := game.reading(id, person)
			if seen["patience"] <= 2 or seen["law"] <= 2:
				_do({"type": "ability", "by": id})


func _search_if_opened() -> void:
	if game.phase == "scene" and "search" in game.roles.values():
		_search()


func _question(by: String, person: String, asked: Dictionary) -> Dictionary:
	var fresh := func(verb: String, id: String, statement := "") -> Dictionary:
		if asked.has("%s:%s:%s" % [verb, id, statement]) or game.people[person]["played"].has("%s:%s:%s" % [verb, id, statement]):
			return {}
		return {"type": "talk", "by": by, "verb": verb, "card": id, "statement": statement}
	var seen := game.reading(by, person)
	# Everyone stops short of the lawyer, except the player who only knows how to push.
	if style == "intimidate" and int(asked.get("threats", 0)) < 3:
		asked["threats"] = int(asked.get("threats", 0)) + 1
		return {"type": "talk", "by": by, "verb": "intimidate", "card": "t_robbery", "statement": ""}
	if style == "confront_first":
		for id: String in game.topics():
			if game.card(id)["kind"] in ["evidence", "statement", "record"] and game.card(id).get("by", "") != person and int(asked.get("early", 0)) < 3:
				var early: Dictionary = fresh.call("confront", id, game.standing(person)[0] if not game.standing(person).is_empty() else "")
				if not early.is_empty():
					asked["early"] = int(asked.get("early", 0)) + 1
					return early
	if game.case_file.all(func(id: String) -> bool: return game.card(id).get("about", "") != person) and not asked.has("small"):
		asked["small"] = true
		return {"type": "talk", "by": by, "verb": "small", "card": "t_robbery", "statement": ""}
	# Proof first, once there is a story to hold it against.
	for statement: String in game.standing(person):
		for id: String in game.data["people"][person]["breaks"].get(statement, {}).get("cards", []):
			if id in game.topics() and game.is_solid(id) and (id in game.results or game.card(id)["kind"] != "evidence" or not game.released):
				var proof: Dictionary = fresh.call("confront", id, statement)
				if not proof.is_empty():
					return proof
	if style == "bluffer" and int(asked.get("bluffs", 0)) < 2:
		for id: String in game.waiting_at_lab():
			var claim: Dictionary = fresh.call("bluff", id)
			if not claim.is_empty():
				asked["bluffs"] = int(asked.get("bluffs", 0)) + 1
				return claim
	# The careful player bluffs once, only with something at the lab that would really hurt a story just told.
	if style == "careful" and not asked.has("bluffs"):
		for statement: String in game.standing(person):
			for id: String in game.waiting_at_lab():
				if id in game.data["people"][person]["breaks"].get(statement, {}).get("cards", []):
					var claim: Dictionary = fresh.call("bluff", id)
					if not claim.is_empty():
						asked["bluffs"] = 1
						return claim
	if seen["law"] <= 1 and person != "nora":
		return {}
	var order := game.topics().filter(func(id: String) -> bool: return game.card(id)["kind"] in ["topic", "person", "personal"] and id != person or not game.released and game.is_item(id))
	# With odd seeds the player asks about the door and the night first, because results depend a lot on what is asked early.
	for id: String in ["t_night", "t_door"]:
		if int(game.setup["seed"]) % 2 == 1 and id in order:
			order.erase(id)
			order.push_front(id)
	for id: String in order:
		if id in game.data["people"][person].get("warned_by", []) or game.card(id).get("about", person) != person:
			continue
		for verb: String in ["pin", "ask"] if game.data["people"][person]["type"] == "cocky" else ["ask", "pin"]:
			if game.data["people"][person]["answers"].get(id, {}).has(verb):
				var ask: Dictionary = fresh.call(verb, id)
				if not ask.is_empty():
					return ask
	return {}


# --- At the desk ---


func _desk() -> void:
	if game.phase != "desk":
		return
	for id: String in ["denny", "dutton", "s_dutton_lodge", "s_denny_address", "s_dutton_clip"]:
		if id in game.case_file:
			_do({"type": "records", "card": id})
	if style != "mark_all" and game.block >= 2:
		for id: String in game.waiting_at_lab():
			_do({"type": "favor", "desk": "lab", "card": id})
	if _file():
		return
	if game.blocks_left() <= 0:
		_do({"type": "close"})
		return
	var squad: Array = game.setup["detectives"]
	var last := {}
	for person: String in game.reachable():
		if person != "nora" or style == "scene_first" and not game.people.has("nora"):
			last[person] = game.people[person]["block"] if game.people.has(person) else -1
	if style == "scene_first" and not game.people.has("nora"):
		_visit("nora", squad, false)
		return
	if last.is_empty():
		_do({"type": "wait"})
		return
	var next: String = last.keys()[0]
	for person: String in last:
		if last[person] < last[next]:
			next = person
	_visit(next, squad, game.block >= 4)


func _visit(person: String, squad: Array, custody: bool) -> void:
	if not _do({"type": "go", "plan": {squad[0]: person, squad[1]: person}, "custody": custody}):
		_do({"type": "wait"})
		return
	_interview(person, squad, person == "nora")
	_do({"type": "finish_talks"})


## Files as soon as somebody can be arrested or searched.
func _file() -> bool:
	var best := ""
	var most := -1
	for subject: String in game.data["support"]:
		if subject in game.case_file:
			_build(subject)
			var total: int = Affidavit.weigh(game, Affidavit.draft(game, 0))["total"]
			if total > most:
				most = total
				best = subject
	_build(best)
	if not _do({"type": "commit", "board": 0}):
		return false
	var verdict := Affidavit.judge(game, game.draft, "arrest", "")
	if verdict["approved"] and (verdict["strength"] == "strong" or game.blocks_left() <= 1):
		_do({"type": "submit", "kind": "arrest"})
		return true
	for place: String in game.places:
		if not game.data["places"][place]["search"] or game.data["place_of"][place] != best:
			continue
		for entry: Dictionary in game.data["nexus"][place]:
			if _do({"type": "pin", "board": 0, "card": entry["card"], "to": place, "rel": "location"}):
				_do({"type": "commit", "board": 0})
				if Affidavit.judge(game, game.draft, "search", place)["approved"] and _do({"type": "submit", "kind": "search", "place": place}):
					return true
	return false


## Everything in the file that supports this person having done it, tied the way the evidence allows.
func _build(subject: String) -> void:
	for entry: Dictionary in game.boards[0]["pins"].duplicate():
		_do({"type": "unpin", "board": 0, "card": entry["card"], "to": entry["to"]})
	_do({"type": "board_subject", "board": 0, "subject": subject})
	for entry: Dictionary in game.data["support"][subject]:
		if entry["card"] in game.case_file and "exculpatory" not in entry["rel"]:
			var pick: String = entry["rel"][0]
			_do({"type": "pin", "board": 0, "card": entry["card"], "to": "subject", "rel": pick})


# --- Anything goes ---


func _random() -> Investigation:
	for step in 400:
		if game.phase == "over":
			break
		var options := _anything()
		_do(options[_dice.below(options.size())])
	if game.phase == "talk":
		for person: String in game.talks.values():
			_do({"type": "end_talk", "person": person, "witness": false})
		_do({"type": "finish_talks"})
	elif game.phase in ["briefing", "scene"]:
		_do({"type": "roles", "roles": {game.setup["detectives"][0]: "search", game.setup["detectives"][1]: "canvass"}})
		_do({"type": "release"})
	_do({"type": "close"})
	return game


func _pick(from: Array) -> Variant:
	return from[_dice.below(from.size())]


func _anything() -> Array:
	var squad: Array = game.setup["detectives"]
	var by: String = _pick(squad)
	match game.phase:
		"briefing", "scene":
			if game.roles.is_empty():
				return [{"type": "roles", "roles": {squad[0]: _pick(["canvass", "search"]), squad[1]: _pick(["canvass", "search"])}}]
			var out := [{"type": "look", "item": _pick(game.visible_items())}, {"type": "look", "item": _pick(game.visible_items())}, {"type": "mark", "item": _pick(game.visible_items()), "on": _dice.below(4) > 0},
				{"type": "approach", "detective": by, "person": _pick(game.data["scene"]["people"])}, {"type": "ability", "by": by}] + _anything_said(by) + _anything_said(by)
			if _dice.below(8) == 0:
				out = [{"type": _pick(["hold", "release"])}]
			return out
		"talk":
			var person: String = game.talks.values()[0]
			var out := _anything_said(by) + [{"type": "ability", "by": by}]
			if _dice.below(6) == 0 or game.talks.values().all(func(p: String) -> bool: return game.is_silent(p)):
				out = [{"type": "end_talk", "person": _pick(game.talks.values()), "witness": _dice.below(2) == 0}, {"type": "finish_talks"}]
			return out if not out.is_empty() else [{"type": "end_talk", "person": person, "witness": false}]
	var card: String = _pick(game.case_file)
	var to: String = _pick(["subject"] + game.places)
	var person: String = _pick(game.reachable()) if not game.reachable().is_empty() else ""
	return [{"type": "records", "card": card}, {"type": "favor", "desk": _pick(["lab", "records"]), "card": card}, {"type": "stance", "statement": card, "value": _pick(Investigation.STANCES)},
		{"type": "pin", "board": 0, "card": card, "to": to, "rel": _pick(game.relations_to(to))}, {"type": "pin", "board": 0, "card": card, "to": "subject", "rel": _pick(game.relations_to("subject"))},
		{"type": "board_subject", "board": 0, "subject": person}, {"type": "commit", "board": 0}, {"type": "submit", "kind": _pick(["arrest", "search"]), "place": _pick(game.places)},
		{"type": "go", "plan": {squad[0]: person, squad[1]: person}, "custody": _dice.below(2) == 0} if person != "" else {"type": "wait"}, {"type": "go", "plan": {by: person}} if person != "" else {"type": "wait"}]


func _anything_said(by: String) -> Array:
	var person: String = game.talks.get(by, "")
	if person == "" or game.is_silent(person):
		return []
	var verb: String = _pick(Investigation.VERBS)
	var stories := game.standing(person)
	return [{"type": "talk", "by": by, "verb": verb, "card": _pick(game.topics()), "statement": _pick(stories) if verb == "confront" and not stories.is_empty() else ""}]
