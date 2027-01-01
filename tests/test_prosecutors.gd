extends "res://tests/suite.gd"
## The four prosecutors: any two can try a case, each asks and argues in their own words, and every pairing has something to say between the stages.

const Catalog := preload("res://src/io/catalog.gd")
const Pages := preload("res://ui/court/pages.gd")
const Trial := preload("res://src/prosecution/trial.gd")

const FOUR := ["reyes", "grant", "cole", "blake"]
const OWN_SPEECHES := ["cole", "blake"]  # these two also open and close in words of their own
const SQUAD := ["cruz", "price", "vega", "bell"]


func _trial(which := 0, team := ["cole", "blake"]) -> Trial:
	var trial := Trial.new(Trial.Investigation.restore(Catalog.load_json("res://data/prosecution/starlite_ready.json")[which]))
	equal(trial.dispatch({"type": "begin", "team": team}), "", "the trial starts")
	return trial


func _pairs(of: Array) -> Array:
	var out := []
	for i in of.size():
		for j in range(i + 1, of.size()):
			out.append([of[i], of[j]])
	return out


func test_prosecutors_any_two_can_try_it() -> void:
	ok(not Catalog.load_json("res://data/prosecution/starlite.json").has("prosecutors"), "the case doesn't pick for the player")
	var said := {}
	for one: String in FOUR:
		for two: String in FOUR:
			if one != two:
				var trial := _trial(0, [one, two])
				equal(trial.lead(), one, "%s leads" % one)
				var pages := Pages.hall(trial)
				equal(pages.size(), 2, "%s and %s talk in the hall, and so do the detectives" % [one, two])
				said[JSON.stringify(pages[0])] = true
				ok(trial.pre.promise_line("crime") != "", "%s can promise something" % one)
	equal(said.size(), 12, "and it's different for everybody, either way around")


## Whatever Grant has words for, Cole and Blake have too, in every telling.
func test_prosecutors_have_words_for_everything() -> void:
	var seen := [0]
	for name_: String in ["starlite", "starlite_b", "starlite_m"]:
		var file: Dictionary = Catalog.load_json("res://data/prosecution/%s.json" % name_)
		_same_shape(file, name_, seen)
		var talk: Dictionary = file["talk"]
		for kind: String in ["own", "told"]:
			for id: String in talk[kind]:
				var words: Variant = talk[kind][id]
				if words == null:
					continue
				for who: String in OWN_SPEECHES:
					for part: String in ["ask", "pin", "close"] if kind == "own" else ["ask"]:
						ok(not words.has(part) or str(words.get(who, {}).get(part, "")) != "", "%s has a %s for %s in %s" % [who, part, id, name_])
		for id: String in talk["things"]:
			if talk["things"][id] != null and talk["things"][id].has("close"):
				for who: String in OWN_SPEECHES:
					ok(str(talk["things"][id].get(who, {}).get("close", "")) != "", "%s can close with %s in %s" % [who, id, name_])
	ok(seen[0] > 400, "that's a lot of questions")


func _same_shape(at: Variant, where: String, seen: Array) -> void:
	if at is Array:
		for entry: Variant in at:
			_same_shape(entry, where, seen)
	if at is not Dictionary:
		return
	if at.has("grant"):
		for who: String in OWN_SPEECHES:
			seen[0] += 1
			ok(at.has(who) and at[who].size() >= at["grant"].size() and (at[who] is Array or at[who].values().all(func(text: String) -> bool: return text != "")), "%s has words at %s" % [who, where])
	for key: String in at:
		_same_shape(at[key], "%s/%s" % [where, key], seen)


func test_prosecutors_never_ask_with_the_answer() -> void:
	for which: int in [0, 1, 3, 12]:
		var trial := _trial(which)
		for who: String in trial.could_call():
			trial.witness = who
			trial.stage = "stand"
			for by: String in FOUR:
				trial.by = by
				for id: String in trial.case_file:
					if trial.can_bring(who, id):
						var words: Dictionary = trial.talk(who, id)
						for verb: String in ["ask", "pin"]:
							for answer: String in [words["say"], words["firm"], trial.card(id)["text"]]:
								ok(not trial.line(verb, id).contains(answer.replace("\"", "")), "%s, %s about %s doesn't say the answer" % [by, verb, id])
				for id: String in ["basic"]:
					ok(trial.line("ask", id) != "" and trial.line("pin", id) != "", "%s starts with %s" % [by, who])
				ok(trial.line("small", "") != "", "%s is kind to %s" % [by, who])


## Two people who ask the same thing in the same words might as well be one.
func test_prosecutors_dont_sound_alike() -> void:
	var file: Dictionary = Catalog.load_json("res://data/prosecution/starlite.json")
	for id: String in file["talk"]["own"]:
		var words: Dictionary = file["talk"]["own"][id]
		equal({words["ask"]: 1, words["cole"]["ask"]: 1, words["blake"]["ask"]: 1}.size(), 3, "%s is asked three ways" % id)
		ok(words["grant"]["ask"] not in [words["cole"]["ask"], words["blake"]["ask"]], "and a fourth")
		equal({words["close"]: 1, words["cole"]["close"]: 1, words["blake"]["close"]: 1}.size(), 3, "and argued three ways")


func test_prosecutors_speak_to_the_jury_in_their_own_words() -> void:
	for who: String in OWN_SPEECHES:
		for which: int in [0, 1, 3]:
			var trial := _trial(which, [who, "grant"])
			trial.dispatch({"type": "promise", "part": "why"})
			var page: Dictionary = Pages.openings(trial)[1]
			ok(page["panels"].size() in range(1, 7), "%s's opening fits a page" % who)
			for panel: Dictionary in page["panels"]:
				ok(not panel["words"].contains("{"), panel["words"])
			for part: String in trial.rules["order"]:
				trial.arguments = [{"side": "ours", "part": part, "card": trial.case_file[0]}, {"side": "theirs", "part": part, "card": ""}, {"side": "theirs", "part": part, "card": trial.case_file[1]}]
				for panel: Dictionary in Pages.closings(trial).filter(func(shown: Dictionary) -> bool: return shown["title"].begins_with("The State"))[0]["panels"]:
					ok(not panel["words"].contains("{") and panel["words"].begins_with("\""), panel["words"])
				for who_did: String in trial.court["defense"]:
					ok(trial.court["parts"][part][who].get(who_did, "") != "", "%s can promise %s about %s" % [who, part, who_did])


## Each two of them, and each of them with each two detectives.
func test_prosecutors_every_pairing_has_its_scenes() -> void:
	var scenes: Dictionary = Catalog.load_json(Pages.SCENES)
	var lines := {}
	for two: Array in _pairs(FOUR):
		for when: String in ["night", "lunch", "wait", "won", "lost", "hung", "plea"]:
			ok(scenes[when].has("+".join(two)), "%s and %s have a %s scene" % [two[0], two[1], when])
			var trial := _trial(0, [two[1], two[0]])
			equal(Pages.between(trial, when).size(), 1, "whichever of them leads")
	for who: String in FOUR:
		for two: Array in _pairs(SQUAD):
			ok(scenes["office"][who].has("+".join(two)), "%s meets %s and %s" % [who, two[0], two[1]])
	for when: String in scenes:
		for pair: String in scenes[when]:
			for said: Array in (scenes[when][pair].values() if when == "office" else [scenes[when][pair]]):
				ok(said.size() in range(3, 7), "%s %s fits a page" % [when, pair])
				for line: Array in said:
					ok(not lines.has(line[1]) and not line[1].contains("—"), "said once: %s" % line[1])
					lines[line[1]] = true
					# They can worry about a case, but none of it points at anybody.
					for suspect: String in ["Dutton", "Denny", "Rusk", "Skip", "Lanier", "Manny", "Delgado"]:
						ok(not line[1].contains(suspect), "%s names nobody" % line[1])


func test_prosecutors_are_answered_politely() -> void:
	var trial := _trial(0, ["cole", "blake"])
	for command: Dictionary in [{"type": "openings_done"}, {"type": "call", "witness": "hutchins", "by": "blake"}, {"type": "say", "verb": "ask", "subject": "basic"}]:
		equal(trial.dispatch(command), "", "on the stand")
	ok(trial.log[-1]["text"].contains("sir") and not trial.log[-1]["text"].contains("ma'am"), "Blake is a sir: %s" % trial.log[-1]["text"])
	equal(trial._to("cole", "\"No, sir. I had them in the car.\""), "\"No, ma'am. I had them in the car.\"", "Cole isn't")
	equal(trial._to("lawyer", "\"No, ma'am.\""), "\"No, sir.\"", "and neither is the defense")
	equal(trial._to("cole", "\"No, sir. No, ma'am. Never saw it.\""), "\"No, sir. No, ma'am. Never saw it.\"", "unless they say both")


func test_prosecutors_version_is_shown() -> void:
	var version := str(ProjectSettings.get_setting("application/config/version", ""))
	ok(RegEx.create_from_string("^\\d+\\.\\d\\d\\.\\d\\d$").search(version) != null, "%s is case and build" % version)
