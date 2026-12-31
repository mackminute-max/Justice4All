extends RefCounted
## Plays the investigation by itself, for the tests and the strategy report.
## It knows what the evidence supports when it builds a board, but not who did it: it arrests whoever its file supports best.
## It also knows which proof breaks which story, so every style plays its interviews better than a person would.
## Styles: careful, random, mark_all, mark_nothing, intimidate, confront_first, no_bluff, bluffer, scene_first.

const Affidavit := preload("res://src/investigation/affidavit.gd")
const Forensics := preload("res://src/investigation/forensics.gd")
const Investigation := preload("res://src/investigation/investigation.gd")
const RngStream := preload("res://src/core/rng_stream.gd")

## What an experienced detective would look at first, from the plain names on the lists.
const FIRST := ["i_tape", "i_shoe", "i_shards", "i_paint", "i_ticket", "i_drawer", "i_fuse", "i_sleep", "i_cash", "i_skates", "i_bulb", "i_chair", "i_keys"]
const ELSEWHERE := ["cabrera", "marcy", "driver"]

var game: Investigation
var style: String
var skip: Array  # items never marked
var replying := -1  # always the first answer, or the second, or -1 for a different one each time
var only := ""  # the one person it goes after, whatever the file says
var _dice: RngStream


func _init(new_game: Investigation, new_style: String, new_skip: Array = []) -> void:
	game = new_game
	style = new_style
	skip = new_skip
	_dice = RngStream.new(int(game.setup["seed"]), "player:" + style)


func play() -> Investigation:
	if style == "random":
		return _random()
	for step in 60:
		if game.phase in ["briefing", "scene"]:
			_scene()
		elif game.phase == "desk":
			_desk()
		else:
			break
	return game


func _do(command: Dictionary) -> bool:
	var done := game.dispatch(command) == ""
	# Somebody who asks something back gets an answer, a different one from game to game.
	for person: String in game.talks.values():
		while not game.waiting(person).is_empty():
			if game.dispatch({"type": "reply", "person": person, "choice": replying if replying >= 0 and replying < game.waiting(person).size() else (int(game.setup["seed"]) + game.commands.size()) % game.waiting(person).size()}) != "":
				return done
	return done


# --- At the scene ---


func _scene() -> void:
	var squad: Array = game.setup["detectives"]
	var first := not game.released
	_do({"type": "roles", "roles": {squad[0]: "search" if game.alone() else "canvass", squad[1]: "search"}})
	for area: String in game.scene()["areas"]:
		_do({"type": "inventory", "area": area})
	var ids: Array = (FIRST if first else []) + game.visible_items().filter(func(id: String) -> bool: return id not in FIRST)
	for id: String in ids:
		_do({"type": "look", "item": id})
		if id not in skip and _worth_marking(id):
			_do({"type": "mark", "item": id, "on": true})
	if style != "scene_first" or not first:
		for person: String in _order(game.here()):
			if _do({"type": "approach", "detective": squad[0], "person": person}):
				_interview(person, [squad[0]], true)
	_do({"type": "release"})
	_to_the_lab()


## The manager and the attendant first. Who else there's time for changes from game to game.
func _order(there: Array) -> Array:
	var rest := there.filter(func(id: String) -> bool: return id not in ["nora", "denny"])
	for i in int(game.setup["seed"]) % maxi(1, rest.size()):
		rest.push_back(rest.pop_front())
	return there.filter(func(id: String) -> bool: return id in ["nora", "denny"]) + rest


func _worth_marking(id: String) -> bool:
	if style == "mark_nothing":
		return false
	return style == "mark_all" or id in FIRST or id == "w_cash" or game.data["items"][id].get("plain", false)


## One form for each thing worth it, with the test that suits it. Somebody who marks everything asks about everything.
func _to_the_lab() -> void:
	for id: String in game.marked:
		if game.reports.has(id) or id in game.waiting_at_lab():
			continue
		var tests: Dictionary = game.data["items"][id].get("tests", {})
		var best := ""
		for test: String in tests:
			if best == "" or tests[test].get("solid", false) and not tests[best].get("solid", false) or game.data["items"][id].get("points_to", "?") in tests[test].get("prints", []):
				best = test
		if best != "":
			_do({"type": "lab", "item": id, "tests": [{"test": best}]})
	# Something from the scene beside something from a search, wherever the two could be from the same thing.
	for pair: Dictionary in game.data["compares"]:
		var two: Array = pair["cards"]
		if two.all(func(id: String) -> bool: return game.marked.has(id)) and not two.all(func(id: String) -> bool: return game.site_of(game.data["items"][id]["area"]) == game.data["scene"]["place"]):
			_do({"type": "lab", "item": two[0], "tests": [{"test": pair["test"], "with": two[1]}]})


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


func _question(by: String, person: String, asked: Dictionary) -> Dictionary:
	var fresh := func(verb: String, id: String, statement := "") -> Dictionary:
		if asked.has("%s:%s:%s" % [verb, id, statement]) or game.people[person]["played"].has("%s:%s:%s" % [verb, id, statement]):
			return {}
		if game.talk_problem(by, verb, id, statement) != "":
			return {}
		return {"type": "talk", "by": by, "verb": verb, "card": id, "statement": statement}
	var seen := game.reading(by, person)
	# Everyone stops short of the lawyer, except the player who only knows how to push.
	if not game.cards.has(person) and not asked.has("prints") and "t_prints" in game.topics():
		asked["prints"] = true
		var prints: Dictionary = fresh.call("ask", "t_prints")
		if not prints.is_empty():
			return prints
	if style == "intimidate" and person != "nora" and int(asked.get("threats", 0)) < 3 and game.talk_problem(by, "intimidate", "t_robbery") == "":
		asked["threats"] = int(asked.get("threats", 0)) + 1
		return {"type": "talk", "by": by, "verb": "intimidate", "card": "t_robbery", "statement": ""}
	if style == "confront_first":
		for id: String in game.topics():
			if game.card(id)["kind"] in ["evidence", "statement", "record"] and game.card(id).get("by", "") != person and int(asked.get("early", 0)) < 3:
				var early: Dictionary = fresh.call("confront", id, game.standing(person)[0] if not game.standing(person).is_empty() else "")
				if not early.is_empty():
					asked["early"] = int(asked.get("early", 0)) + 1
					return early
	if game.case_file.all(func(id: String) -> bool: return game.card(id).get("about", "") != person) and not asked.has("small") and game.talk_problem(by, "small", "t_robbery") == "":
		asked["small"] = true
		return {"type": "talk", "by": by, "verb": "small", "card": "t_robbery", "statement": ""}
	# Proof first, once there is a story to hold it against.
	for statement: String in game.standing(person):
		for id: String in game.data["people"][person].get("breaks", {}).get(statement, {}).get("cards", []):
			if id in game.topics() and game.is_solid(id) and (id in game.results or game.card(id)["kind"] != "evidence" or game.data["items"].get(id, {}).get("plain", false)):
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
				if id in game.data["people"][person].get("breaks", {}).get(statement, {}).get("cards", []):
					var claim: Dictionary = fresh.call("bluff", id)
					if not claim.is_empty():
						asked["bluffs"] = 1
						return claim
	if seen["law"] <= 1 and person != "nora":
		return {}
	var order := game.topics().filter(func(id: String) -> bool: return game.card(id)["kind"] in ["topic", "person", "personal", "statement", "record"] and id != person or not game.released and id in FIRST)
	# With odd seeds the player asks about the door and the night first, because results depend a lot on what is asked early.
	for id: String in ["t_night", "t_door"]:
		if int(game.setup["seed"]) % 2 == 1 and id in order:
			order.erase(id)
			order.push_front(id)
	var leads := {"skip": ["t_night", "t_truck", "t_money", "i_shoe"], "nora": ["t_robbery", "t_robber", "s_nora_unsure", "i_ticket"], "artie": ["i_ticket", "t_night", "t_look", "manny"], "manny": ["t_night", "t_robber", "t_door", "t_robbery", "t_money", "i_ticket"], "tina": ["manny"]}
	for lead: String in leads.get(person, []) if style not in ["mark_nothing", "intimidate"] else []:
		if lead in game.topics():
			var follow: Dictionary = fresh.call("ask", lead)
			if not follow.is_empty():
				return follow
	for id: String in order:
		if id in game.data["people"][person].get("warned_by", []) or game.card(id).get("about", person) != person:
			continue
		for verb: String in ["pin", "ask"] if game.data["people"][person]["type"] == "cocky" else ["ask", "pin"]:
			if not Investigation.Exchanges.answers(game.data["people"][person], person, verb, id).is_empty():
				var ask: Dictionary = fresh.call(verb, id)
				if not ask.is_empty():
					return ask
	return {}


# --- At the desk ---


func _desk() -> void:
	if game.phase != "desk":
		return
	if game.press_waiting():
		_do({"type": "press", "answer": ["nothing", "confirm", "trade"][int(game.setup["seed"]) % 3]})
	for id: String in ["denny", "dutton", "skip", "manny", "s_dutton_lodge", "s_denny_address", "s_dutton_hialeah", "s_dutton_clip", "s_skip_station", "s_whit_dutton", "s_skip_truck", "s_tina_home"]:
		if id in game.case_file:
			_do({"type": "records", "card": id})
	if style != "mark_all" and game.block >= 2:
		for id: String in game.waiting_at_lab():
			_do({"type": "favor", "desk": "lab", "card": id})
	if style in ["careful", "no_bluff"] and game.block < 4 and "dry" not in game.lab_text("i_ticket") and game.consents.has("reyes") and "reyes" not in game.finished and _do({"type": "consent_search", "place": "reyes"}):
		return
	if _file():
		return
	# People who only know about something else come after everybody tied to the case.
	var phones := game.callable()
	phones.sort_custom(func(a: String, b: String) -> bool: return int(a in ELSEWHERE) < int(b in ELSEWHERE) if (a in ELSEWHERE) != (b in ELSEWHERE) else game.case_file.find(a) < game.case_file.find(b))
	for person: String in phones:
		if not game.people.has(person) and game.calls_left > 0 and _do({"type": "call", "by": game.setup["detectives"][1], "person": person}):
			_interview(person, [game.setup["detectives"][1]], true)
			_do({"type": "finish_talks"})
	if game.blocks_left() <= 0:
		_do({"type": "close"})
		return
	var squad: Array = game.setup["detectives"]
	var last := {}
	var known := game.reachable()
	if int(game.setup["seed"]) % 4 >= 2:
		known.reverse()
	for person: String in known:
		if person == "artie" and not game.people.has(person) or person not in ["nora", "marek"] and not game.data["people"][person].get("minor", false) or style == "scene_first" and not game.people.has("nora"):
			last[person] = game.people[person]["block"] if game.people.has(person) else -1
	if style == "scene_first" and not game.people.has("nora"):
		_visit("nora", squad, false)
		return
	if style in ["careful", "no_bluff"] and "pickup" in game.lab_text("i_shards") and "skip" in last and not game.people.has("skip"):
		_visit("skip", squad, false)
		return
	if style in ["careful", "no_bluff"] and "artie" in last and not game.people.has("artie") and "i_ticket" in game.case_file:
		_visit("artie", squad, false)
		return
	if last.is_empty():
		_do({"type": "wait"})
		return
	var next: String = last.keys()[0]
	for person: String in last:
		if last[person] < last[next]:
			next = person
	_visit(next, squad, game.block >= 5)


## The two half days after an arrest: the search if there is one, and then the interview room.
func _after_arrest() -> void:
	var who: String = game.arrest["person"]
	if game.blocks_left() <= 0:
		_do({"type": "hand_over"})
	elif who in game.bringable() and (int(game.setup["seed"]) + game.block) % 2 == 0:
		_visit(who, game.setup["detectives"], true)
	else:
		_do({"type": "wait"})


func _visit(person: String, squad: Array, custody: bool) -> void:
	# Somebody who isn't under arrest has to be asked in. If it's no, the detectives go to them.
	if custody and not game.in_custody(person):
		custody = false
		_do({"type": "ask_in", "by": _speaker(squad, person), "person": person, "how": "pressure" if style == "intimidate" else "persuade"})
		if _do({"type": "sit_down", "person": person}):
			_interview(person, squad, person == "nora")
			_do({"type": "finish_talks"})
			return
	if not _do({"type": "go", "plan": {squad[0]: person, squad[1]: person}, "custody": custody}):
		_do({"type": "wait"})
		return
	_interview(person, squad, person == "nora")
	_do({"type": "finish_talks"})


## Serves a warrant that came back, makes the arrest as soon as the case is strong or time is short, and asks for a warrant whenever a judge would sign one.
## True if any of it used the half day.
func _file() -> bool:
	for place: String in game.warrants:
		if _do({"type": "serve", "place": place}):
			return true
	if not game.arrest.is_empty():
		_build(game.arrest["person"])
		_ask_judge(game.arrest["person"])
		_after_arrest()
		return true
	var best := ""
	var most := -1
	for subject: String in game.data["support"]:
		if subject in game.case_file and only in ["", subject]:
			_build(subject)
			var total: int = int(Affidavit.weigh(game, Affidavit.draft(game, 0))["total"]) - _against(subject)
			if total > most:
				most = total
				best = subject
	if best == "":
		return false
	_build(best)
	var cause := Affidavit.probable_cause(game, best)
	if cause == "strong" or cause == "enough" and game.blocks_left() <= 1:
		return _do({"type": "arrest", "person": best, "how": "go"})
	_ask_judge(best)
	return false


## An application for every place of theirs that a judge would open.
func _ask_judge(subject: String) -> void:
	for place: String in game.places:
		if game.data["place_of"].get(place, "") != subject or game.search_problem(place) != "":
			continue
		for entry: Dictionary in game.data["nexus"][place]:
			if not _do({"type": "pin", "board": 0, "card": entry["card"], "to": place, "rel": "location"}):
				continue
			_do({"type": "commit", "board": 0})
			for thing: String in game.data["wants"]:
				for line: Dictionary in game.draft["lines"]:
					if line["in"] and line["card"] in game.data["wants"][thing]["backs"]:
						_do({"type": "want", "thing": thing, "card": line["card"]})
						break
			if not game.draft["wants"].is_empty() and Affidavit.judge(game, game.draft, place)["approved"]:
				_do({"type": "submit", "place": place})
				break


## What the file has that points away from somebody. A careful detective minds that before choosing who to go after.
func _against(subject: String) -> int:
	if style in ["mark_nothing", "confront_first", "intimidate"]:
		return 0
	return Affidavit.omitted(game, Affidavit.draft(game, 0))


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
		_do({"type": "roles", "roles": {game.setup["detectives"][0]: "search", game.setup["detectives"][1]: "search" if game.alone() else "canvass"}})
		_do({"type": "release"})
	elif game.phase == "warrant":
		_do({"type": "let_go"})
		for person: String in game.talks.values():
			_do({"type": "end_talk", "person": person, "witness": false})
		_do({"type": "finish_talks"})
	while game.apb != "" and game.phase == "desk":
		_do({"type": "wait"})
	_do({"type": "close"})
	_do({"type": "hand_over"})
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
			var out := [{"type": "inventory", "area": _pick(game.scene()["areas"].keys())}, {"type": "ability", "by": by}] + game.here().slice(0, 1).map(func(_p: String) -> Dictionary: return {"type": "approach", "detective": by, "person": _pick(game.here())}) + _anything_said(by) + _anything_said(by)
			for i in 3 if not game.visible_items().is_empty() else 0:
				out.append({"type": "look", "item": _pick(game.visible_items())})
				out.append({"type": "mark", "item": _pick(game.visible_items()), "on": _dice.below(4) > 0})
			if _dice.below(12) == 0:
				out = [{"type": "release"}]
			return out
		"talk":
			var person: String = game.talks.values()[0]
			var out := _anything_said(by) + [{"type": "ability", "by": by}]
			if _dice.below(6) == 0 or game.talks.values().all(func(p: String) -> bool: return game.is_silent(p)):
				out = [{"type": "end_talk", "person": _pick(game.talks.values()), "witness": _dice.below(2) == 0}, {"type": "finish_talks"}]
			if _dice.below(6) == 0:
				out.append({"type": "ask_in", "by": by, "person": person, "how": _pick(["persuade", "pressure"])})
			for place: String in game.data["sites"]:
				if game.can_secure(place):
					out.append({"type": "secure", "place": place})
				if game.can_search_now(place):
					out.append({"type": "consent_search", "place": place})
			if _dice.below(6) == 0:
				out.append({"type": "radio", "request": _pick([{"type": "records", "card": _pick(game.case_file)}, {"type": "broadcast", "target": _pick(game.case_file)}, {"type": "book_polygraph"}])})
			return out if not out.is_empty() else [{"type": "end_talk", "person": person, "witness": false}]
		"warrant":
			if game.draft.is_empty():
				return [{"type": "commit", "board": 0}, {"type": "let_go"}]
			return [_anything_wanted(), _anything_wanted(), {"type": "submit", "place": game.securing}, {"type": "let_go"}]
	var card: String = _pick(game.case_file)
	var to: String = _pick(["subject"] + game.places)
	var person: String = _pick(game.reachable()) if not game.reachable().is_empty() else ""
	var tests: Array = Forensics.sections(game).reduce(func(all: Array, section: Dictionary) -> Array: return all + section["tests"].keys(), [])
	var form := {"type": "lab", "item": _pick(game.marked.keys()), "tests": [{"test": _pick(tests)}, {"test": _pick(tests), "with": card}].slice(0, 1 + _dice.below(2))} if not game.marked.is_empty() else {"type": "wait"}
	var phone: Array = [] if game.callable().is_empty() else [{"type": "call", "by": by, "person": _pick(game.callable())}]
	return phone + [form, form, {"type": "press", "answer": _pick(["nothing", "confirm", "trade"])}, {"type": "consent_search", "place": _pick(game.data["sites"].keys())}, {"type": "records", "card": card}, {"type": "favor", "desk": _pick(["lab", "records"]), "card": card}, {"type": "stance", "statement": card, "value": _pick(Investigation.STANCES)},
		{"type": "pin", "board": 0, "card": card, "to": to, "rel": _pick(game.relations_to(to))}, {"type": "pin", "board": 0, "card": card, "to": "subject", "rel": _pick(game.relations_to("subject"))},
		{"type": "board_subject", "board": 0, "subject": person}, {"type": "commit", "board": 0}, {"type": "submit", "place": _pick(game.places)}, {"type": "serve", "place": _pick(game.places)}, {"type": "hand_over"} if _dice.below(4) == 0 else {"type": "wait"},
		_anything_wanted(), _arrest_anybody(), {"type": "polygraph", "person": person}, {"type": "showup", "witness": "nora", "suspect": person},
		{"type": "go", "plan": {squad[0]: person, squad[1]: person}, "custody": game.in_custody(person)} if person != "" else {"type": "wait"}, {"type": "ask_in", "by": by, "person": person, "how": _pick(["persuade", "pressure"])}, {"type": "sit_down", "person": _pick(game.coming.keys())} if not game.coming.is_empty() else {"type": "wait"}, {"type": "go", "plan": {by: person}} if person != "" else {"type": "wait"}]


func _anything_wanted() -> Dictionary:
	if game.draft.is_empty():
		return {"type": "commit", "board": 0}
	return {"type": "want", "thing": _pick(game.data["wants"].keys()), "card": _pick(game.draft["lines"])["card"]}


## Random play would throw most cases away in the first minute, so it waits until somebody can be held.
func _arrest_anybody() -> Dictionary:
	var who: Array = game.data["support"].keys().filter(func(id: String) -> bool: return id in game.case_file and (Affidavit.probable_cause(game, id) != "" or _dice.below(60) == 0))
	return {"type": "arrest", "person": _pick(who), "how": _pick(["go", "apb"])} if not who.is_empty() else {"type": "wait"}


func _anything_said(by: String) -> Array:
	var person: String = game.talks.get(by, "")
	if person == "" or game.is_silent(person):
		return []
	var verb: String = _pick(Investigation.VERBS)
	var stories := game.standing(person)
	return [{"type": "talk", "by": by, "verb": verb, "card": _pick(game.topics()), "statement": _pick(stories) if verb == "confront" and not stories.is_empty() else ""}]
