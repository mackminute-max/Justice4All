extends "res://tests/suite.gd"
## What people say: nobody repeats anybody, nothing is said that wasn't said in 1983, and the squad never talks about more than has happened.

const Catalog := preload("res://src/io/catalog.gd")
const Investigation := preload("res://src/investigation/investigation.gd")
const Player := preload("res://tools/investigation_player.gd")
const Pages := preload("res://ui/court/pages.gd")
const Trial := preload("res://src/prosecution/trial.gd")
const Squad := preload("res://src/investigation/squad.gd")

## People whose interviews have been rewritten. The rest join as they're done.
const WRITTEN := ["nora", "denny", "dutton", "skip", "tina", "marek", "hutchins", "pruitt", "walt", "carol", "hendry", "whitaker", "tolliver", "moss", "ronnie", "cabrera", "marcy", "driver", "manny", "artie", "ida", "raul"]
const LATER := "(?i)\\b(APB|cell ?phones?|voicemail|email|internet|DNA|reach out|closure|no worries|my bad|24/7|process this|toxic|awesome|whatever you say|I'm just saying|I feel like|wait, what|touch base|multitask\\w*|skill set|proactive|Miami Herald|All points)\\b"


func test_dialogue_belongs_to_its_year() -> void:
	var wrong := RegEx.create_from_string(LATER)
	for file: String in _files():
		for words: String in _strings(Catalog.load_json(file)):
			var found := wrong.search(words)
			ok(found == null, "%s: \"%s\" in %s" % [file.get_file(), found.get_string() if found != null else "", words])


## Everything anybody says out loud in an interview, one speaker against all the others.
func test_dialogue_nobody_says_it_twice() -> void:
	var said := {}
	for person: String in WRITTEN:
		for line: Array in _spoken(Catalog.load_json("res://data/investigation/interviews/%s.json" % person)):
			var who := person if line[0] == "a" else "detective"
			# A detective asks more than one person the same plain question.
			if line[1].length() < (16 if line[0] == "a" else 60):
				continue
			var key: String = line[1].to_lower()
			ok(not said.has(key) or who == "detective" and said[key] == person + ":detective", "\"%s\" is said by %s and by %s" % [line[1], who, said.get(key, "")])
			said[key] = person + ":" + who


## Talkers who fish for answers do it more often. Even a terse witness can stop and wait for a reply.
func test_dialogue_goes_both_ways() -> void:
	for person: String in WRITTEN:
		var talks := _exchanges(Catalog.load_json("res://data/investigation/interviews/%s.json" % person))
		var back: int = talks.filter(func(one: Dictionary) -> bool: return one["lines"].any(func(line: Array) -> bool: return line[0] == "a" and "?" in line[1])).size()
		var minimum: int = {"nora": 6, "manny": 5, "artie": 2, "dutton": 5, "tina": 4, "skip": 4, "pruitt": 2, "denny": 3}.get(person, 1)
		ok(back >= minimum, "%s asks back %d times in %d" % [person, back, talks.size()])
		ok(talks.any(func(one: Dictionary) -> bool: return one.has("replies")), "%s waits for an answer somewhere" % person)


func test_dialogue_squad_scenes_are_complete() -> void:
	var rules: Dictionary = Catalog.load_json("res://data/investigation/rules.json")
	var ids := {}
	var said := {}
	for scene: Dictionary in Catalog.load_json(Squad.PATH)["scenes"]:
		ok(not ids.has(scene["id"]), "%s is used once" % scene["id"])
		ids[scene["id"]] = true
		ok(scene["at"] in ["start", "end"] and scene["from"] in ["park", "vega", "bell", "varney"], "%s has a time and a person" % scene["id"])
		var lines: Array = scene["lines"].duplicate()
		for reply: Dictionary in scene.get("replies", []):
			ok(reply["by"] in ["cruz", "price"] and reply["lines"].size() > 0, "%s: whoever answers is heard" % scene["id"])
			lines.append([reply["by"], reply["say"]])
			lines.append_array(reply["lines"])
		for line: Array in scene["lines"]:
			ok(line[0] == "" or rules["detectives"].has(line[0]) or rules["squad"].has(line[0]), "%s knows who %s is" % [scene["id"], line[0]])
		for line: Array in lines:
			ok(line[1].length() < 260, "a line fits: %s" % line[1])
			ok(line[1].length() < 12 or not said.has(line[1]), "said twice: %s" % line[1])
			said[line[1]] = true
		# The two on the case talk to the squad, never to each other.
		ok(scene["lines"].any(func(line: Array) -> bool: return line[0] not in ["", "cruz", "price"]), "somebody else is there: %s" % scene["id"])


## The same choices give the same scenes, and the case never feels them.
func test_dialogue_squad_scenes_follow_the_case() -> void:
	var used := {}
	for seed_ in 4:
		var game: Investigation = Player.new(Investigation.new({"case": "starlite", "detectives": ["cruz", "price"], "seed": seed_}), ["careful", "random"][seed_ % 2]).play()
		var before := JSON.stringify(game.record())
		var seen := {}
		for block in 9:
			for at: String in ["start", "end"]:
				var scene := Squad.pick(game, at, block, seen)
				if scene.is_empty():
					continue
				ok(not seen.has(scene["id"]), "nobody asks the same thing twice")
				seen[scene["id"]] = -1
				used[scene["id"]] = true
		equal(JSON.stringify(game.record()), before, "nothing in the case changed")
		ok(seen.size() >= 6, "there's somebody to talk to most of the time: %d" % seen.size())
	var others := Investigation.new({"case": "starlite", "detectives": ["vega", "bell"], "seed": 1})
	ok(Squad.pick(others, "start", 0, {}).is_empty(), "these are written for Cruz and Price")


## A witness tells the jury what they told the detectives, in other words.
func test_dialogue_nobody_repeats_their_interview_in_court() -> void:
	var heard := {}
	for person: String in WRITTEN:
		for line: Array in _spoken(Catalog.load_json("res://data/investigation/interviews/%s.json" % person)):
			if line[0] == "a":
				heard[line[1].to_lower()] = person
	for name_: String in ["starlite", "starlite_b", "starlite_m"]:
		for words: String in _strings(Catalog.load_json("res://data/prosecution/%s.json" % name_)):
			var parts := words.split("\"")
			for i in range(1, parts.size() - 1, 2):
				ok(parts[i].length() < 16 or not heard.has(parts[i].to_lower()), "%s already said this in an interview: %s" % [heard.get(parts[i].to_lower(), ""), parts[i]])


## A promise a detective made, and a detail a detective gave away, are asked about once the jury has heard from that person.
func test_dialogue_what_detectives_said_comes_back_in_court() -> void:
	var trial := Trial.new(Investigation.restore(Catalog.load_json("res://data/prosecution/starlite_ready.json")[0]))
	equal(trial.dispatch({"type": "begin", "team": ["reyes", "grant"]}), "", "the trial starts")
	ok(Pages.hall(trial).size() == 1, "the lawyers have a word in the hall first")
	trial.inv.court["said"] = [{"person": "nora", "by": "cruz", "block": 0, "kind": "promise", "said": "I'll get you open by Monday. I promise."}]
	trial.inv.first_words["s_nora_robbery"] = {"by": "cruz", "block": 0, "verb": "ask", "asked": "", "shown": ["i_chair"]}
	trial.court = trial.court.duplicate(true)
	trial.court["fed"] = {"s_nora_robbery": ["i_chair"]}
	var kinds := func() -> Array: return trial.defense.questions("cruz").map(func(ask: Dictionary) -> String: return ask["id"])
	ok("police:promise" not in kinds.call() and "police:fed" not in kinds.call(), "not before the jury has heard from her")
	trial.heard["s_nora_robbery"] = {}
	ok("police:promise" in kinds.call(), "the promise comes back")
	ok("police:fed" in kinds.call(), "so does what was given away")
	ok("police:promise" not in trial.defense.questions("price").map(func(ask: Dictionary) -> String: return ask["id"]), "only from whoever said it")
	for ask: Dictionary in trial.defense.questions("cruz"):
		if ask["id"] == "police:fed":
			equal(ask["shakes"], ["s_nora_robbery"], "what she said back counts for less")
			ok("{" not in ask["text"], ask["text"])
		if ask["id"] == "police:promise":
			ok(not ask.has("mark"), "a promise isn't held against the case")


## Nora in the telling with Manny: her doubt and what the robber said come out of any detective, but not once she's been threatened.
func test_dialogue_nora_and_manny() -> void:
	for by: String in ["cruz", "price"]:
		for choice in 2:
			var game := _with_nora(by)
			for asked: Array in [["ask", "t_robbery"], ["ask", "t_robber"], ["pin", "t_robber"]]:
				equal(_say(game, by, asked[0], asked[1]), "", "%s can %s about %s" % [by, asked[0], asked[1]])
			ok("s_nora_unsure" in game.case_file and "s_nora_tall" not in game.standing("nora"), "she isn't sure any more")
			equal(game.dispatch({"type": "talk", "by": by, "verb": "ask", "card": "s_nora_unsure", "statement": ""}), "", "there's more to ask")
			ok("s_nora_threat" not in game.case_file, "she wants an answer first")
			equal(game.dispatch({"type": "reply", "person": "nora", "choice": choice}), "", "she gets one")
			ok("s_nora_threat" in game.case_file, "then she says it")
			equal(_say(game, by, "ask", "i_ticket"), "", "the ticket means something to her")
			equal(_say(game, by, "ask", "manny"), "", "so does Manny")
			equal(_say(game, by, "pin", "s_nora_manny"), "", "and what he paid for")
			ok("s_nora_change" in game.case_file, "he saw the drawer")
		var short := _with_nora(by)
		equal(_say(short, by, "ask", "s_denny_heard"), "", "Denny heard it too")
		ok("s_nora_threat" in short.case_file, "what Denny heard is another way to it")
		var hard := _with_nora(by)
		_say(hard, by, "pin", "t_robber")
		_say(hard, by, "intimidate", "t_robber")
		_say(hard, by, "ask", "s_nora_unsure")
		_say(hard, by, "ask", "s_denny_heard")
		ok("s_nora_threat" not in hard.case_file, "a threat keeps her quiet about the other one")


func _with_nora(by: String) -> Investigation:
	var game := Investigation.new({"case": "starlite", "detectives": ["cruz", "price"], "seed": 1, "version": "m", "known": ["manny", "artie", "i_ticket", "s_denny_heard"]})
	game.dispatch({"type": "roles", "roles": {"cruz": "canvass" if by == "cruz" else "search", "price": "canvass" if by == "price" else "search"}})
	game.dispatch({"type": "approach", "detective": by, "person": "nora"})
	return game


## Says it, and gives the first answer if she waits for one.
func _say(game: Investigation, by: String, verb: String, id: String) -> String:
	var error := game.dispatch({"type": "talk", "by": by, "verb": verb, "card": id, "statement": ""})
	while error == "" and not game.waiting("nora").is_empty():
		game.dispatch({"type": "reply", "person": "nora", "choice": 0})
	return error


func _files() -> Array:
	var out := ["res://data/prosecution/starlite.json", "res://data/prosecution/starlite_b.json", "res://data/prosecution/starlite_m.json", "res://data/prosecution/rules.json", "res://data/investigation/starlite.json", "res://data/investigation/starlite_b.json", "res://data/investigation/starlite_m.json", "res://data/investigation/rules.json", Squad.PATH]
	for file: String in DirAccess.get_files_at("res://data/investigation/interviews"):
		if file.get_basename() in WRITTEN:
			out.append("res://data/investigation/interviews/" + file)
	return out


func _strings(from: Variant) -> Array:
	var out := []
	if from is Dictionary:
		for key: String in from:
			out.append_array(_strings(from[key]))
	elif from is Array:
		for one: Variant in from:
			out.append_array(_strings(one))
	elif from is String:
		out.append(from)
	return out


## Every exchange, with the ones inside replies.
func _exchanges(from: Variant) -> Array:
	var out := []
	if from is Dictionary:
		if from.has("lines"):
			out.append(from)
		for key: String in from:
			if key not in ["lines", "replies"]:
				out.append_array(_exchanges(from[key]))
	elif from is Array:
		for one: Variant in from:
			out.append_array(_exchanges(one))
	return out


func _spoken(from: Variant) -> Array:
	var out := []
	for one: Dictionary in _exchanges(from):
		out.append_array(one["lines"].filter(func(line: Array) -> bool: return line[0] != "n"))
		for reply: Dictionary in one.get("replies", []):
			out.append(["q", reply["say"]])
			out.append_array(_spoken(reply))
	return out

func test_manny_ticket_van_and_tape() -> void:
	for version: String in ["", "b", "m"]:
		var game := Investigation.new({"case": "starlite", "detectives": ["cruz", "price"], "seed": 1, "version": version})
		ok(game.is_there("i_ticket") and game.is_there("w_dodge"), "the same leads are available on Thursday")
		if version == "m":
			ok(not game.is_there("w_repair"), "the lamp is still broken")
		game.block = 4
		equal(game.is_there("w_dodge"), version != "m", "only the damaged van changes on Saturday")
		if version == "m":
			ok(game.is_there("w_repair"), "there is still paint to find")
		var roll := "w_roll" if version == "m" else "w_tape"
		game.lab.append({"item": "i_tape", "test": "fit", "with": roll, "due": 4})
		ok(Investigation.Forensics.will_finish(game, roll) and not Investigation.Forensics.will_finish(game, "i_tape"), "the same rule applies to a late test")
		Investigation.Forensics.deliver(game)
		ok(game.results.has(roll) and not game.results.has("i_tape"), "a torn edge identifies a roll, never a thumb")


func test_manny_closing_patrol() -> void:
	var game := _with_nora("cruz")
	equal(_say(game, "cruz", "ask", "s_denny_heard"), "", "ask what she heard")
	equal(_say(game, "cruz", "pin", "s_nora_threat"), "", "promise the car")
	equal(game.court.get("car"), "promise", "she expects it")
	equal(game.dispatch({"type": "end_talk", "person": "nora", "witness": true}), "", "end interview")
	equal(game.dispatch({"type": "release"}), "", "back to the desk")
	game = Investigation.restore(game.to_save())
	ok(game.needs_patrol(), "the promise survives a save")
	var left := game.calls_left
	equal(game.dispatch({"type": "patrol"}), "", "call Varney")
	equal(game.calls_left, left - 1, "it takes a call")
	ok(not game.needs_patrol() and game.dispatch({"type": "patrol"}) != "", "no duplicate dispatch")


func test_manny_two_defenses_and_nora_on_cross() -> void:
	var files: Array = Catalog.load_json("res://data/prosecution/starlite_ready.json")
	for which in [10, 11]:
		var shaken := 0
		for kept in [false, true]:
			var trial := Trial.new(Investigation.restore(files[which]))
			trial.inv.court["car"] = "promise"
			trial.inv.court.erase("patrol")
			if kept:
				trial.inv.court["patrol"] = 1
			for command: Dictionary in [{"type": "begin", "team": ["cole", "grant"]}, {"type": "openings_done"}, {"type": "call", "witness": "nora", "by": "cole"}]:
				equal(trial.dispatch(command), "", "put Nora on the stand")
			equal(trial.defendant, "manny", "Manny is on trial")
			equal(trial.defense.version.id, "weapon" if which == 10 else "other", "confession changes the defense")
			if kept:
				equal(trial.nerves.nora, shaken + 4, "she remembers the car")
			else:
				shaken = trial.nerves.nora
			var disclosures := func() -> Array: return trial.defense.questions("nora").filter(func(q: Dictionary) -> bool: return q.has("reveals"))
			equal(disclosures.call()[0].reveals, ["s_nora_unsure", "s_nora_threat"], "Salas gets there first")
			trial.heard["s_nora_unsure"] = {}
			equal(disclosures.call()[0].reveals, ["s_nora_threat"], "only the missing detail")
			trial.heard["s_nora_threat"] = {}
			equal(disclosures.call(), [], "no second revelation")
