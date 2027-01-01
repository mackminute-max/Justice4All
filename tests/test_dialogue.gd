extends "res://tests/suite.gd"
## What people say: nobody repeats anybody, nothing is said that wasn't said in 1983, and the squad never talks about more than has happened.

const Catalog := preload("res://src/io/catalog.gd")
const Investigation := preload("res://src/investigation/investigation.gd")
const Player := preload("res://tools/investigation_player.gd")
const Pages := preload("res://ui/court/pages.gd")
const Trial := preload("res://src/prosecution/trial.gd")
const Squad := preload("res://src/investigation/squad.gd")

const INTERVIEWS := "res://data/investigation/interviews"
const DETECTIVES := ["cruz", "price", "vega", "bell"]
## The least share of somebody's exchanges in which they ask something back, going by "Asks back" in docs/voices.md.
## Some people never do. Anybody not listed here is held to the usual share.
const ASKS_BACK := {"dutton": 0.3, "nora": 0.2, "hendry": 0.15, "skip": 0.1, "walt": 0.1, "pruitt": 0.1, "carol": 0.1, "whitaker": 0.1,
	"tina": 0.05, "manny": 0.05, "hutchins": 0.05, "artie": 0.0, "denny": 0.0, "marek": 0.0, "tolliver": 0.0, "moss": 0.0}
const USUAL_SHARE := 0.1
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
	for person: String in _written():
		for line: Array in _spoken(Catalog.load_json("res://data/investigation/interviews/%s.json" % person)):
			var who := person if line[0] == "a" else "detective"
			# A detective asks more than one person the same plain question.
			if line[1].length() < (16 if line[0] == "a" else 60):
				continue
			var key: String = line[1].to_lower()
			ok(not said.has(key) or who == "detective" and said[key] == person + ":detective", "\"%s\" is said by %s and by %s" % [line[1], who, said.get(key, "")])
			said[key] = person + ":" + who


## Talk goes both ways. How much somebody asks back is their own, and all together there's plenty of it.
func test_dialogue_goes_both_ways() -> void:
	var all := 0
	var asked := 0
	for person: String in _written():
		var talks := _exchanges(Catalog.load_json("%s/%s.json" % [INTERVIEWS, person]))
		var back: int = talks.filter(func(one: Dictionary) -> bool: return one["lines"].any(func(line: Array) -> bool: return line[0] == "a" and "?" in line[1])).size()
		var share: float = ASKS_BACK.get(person, USUAL_SHARE)
		ok(back >= floori(share * talks.size()), "%s asks back %d times in %d" % [person, back, talks.size()])
		ok(share == 0.0 or talks.any(func(one: Dictionary) -> bool: return one.has("replies")), "%s waits for an answer somewhere" % person)
		all += talks.size()
		asked += back
	ok(asked * 6 >= all, "somebody asks back %d times in %d" % [asked, all])


func test_dialogue_squad_scenes_are_complete() -> void:
	var rules: Dictionary = Catalog.load_json("res://data/investigation/rules.json")
	var ids := {}
	var said := {}
	for scene: Dictionary in Catalog.load_json(Squad.PATH)["scenes"]:
		ok(not ids.has(scene["id"]), "%s is used once" % scene["id"])
		ids[scene["id"]] = true
		var pair: Array = scene.get("pair", ["cruz", "price"])
		var driving: bool = scene["at"] == "car"
		ok(driving and scene["from"] == "" or scene["at"] in ["start", "end"] and scene["from"] in ["park", "varney"] + DETECTIVES and scene["from"] not in pair, "%s has a time and a person" % scene["id"])
		var lines: Array = scene["lines"].duplicate()
		for reply: Dictionary in scene.get("replies", []):
			ok(reply["by"] in pair and reply["lines"].size() > 0, "%s: whoever answers is heard" % scene["id"])
			lines.append([reply["by"], reply["say"]])
			lines.append_array(reply["lines"])
		for line: Array in scene["lines"]:
			ok(line[0] == "" or rules["detectives"].has(line[0]) or rules["squad"].has(line[0]), "%s knows who %s is" % [scene["id"], line[0]])
		for line: Array in lines:
			ok(line[1].length() < 260, "a line fits: %s" % line[1])
			ok(line[1].length() < 12 or not said.has(line[1]), "said twice: %s" % line[1])
			said[line[1]] = true
		# About the case, the two on it talk to the squad, never to each other. In the car they're alone, and talk about anything else.
		ok(scene["lines"].any(func(line: Array) -> bool: return line[0] not in [""] + pair) != driving, "somebody else is there, or nobody is: %s" % scene["id"])
		ok(lines.all(func(line: Array) -> bool: return line[0] in ["", scene["from"]] + pair), "nobody walks in: %s" % scene["id"])
		if driving:
			for word: String in ["rink", "Starlite", "Pell", "Nora", "Denny", "Dutton", "Skip", "Manny", "Tina", "robbery"]:
				ok(not lines.any(func(line: Array) -> bool: return word in line[1]), "they leave the case out of the car: %s" % scene["id"])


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


## Any two of the four can have the case. Each pair has its own talk at the District and in the car, and at the courthouse.
func test_dialogue_every_pairing_has_its_own_talk() -> void:
	var halls: Dictionary = Catalog.load_json("res://data/prosecution/starlite.json")["hall"]["detectives"]
	for i in DETECTIVES.size():
		for j in range(i + 1, DETECTIVES.size()):
			var two := [DETECTIVES[i], DETECTIVES[j]]
			var game: Investigation = Player.new(Investigation.new({"case": "starlite", "detectives": two, "seed": i + j}), "careful").play()
			var seen := {}
			var drives := 0
			for block in 9:
				for at: String in ["start", "car", "end"]:
					var scene := Squad.pick(game, at, block, seen)
					if not scene.is_empty():
						ok(Squad.is_for(scene, two), "%s is for %s" % [scene["id"], two])
						seen[scene["id"]] = -1
						drives += 1 if at == "car" else 0
			ok(seen.size() >= 9 and drives == 3, "%s have somebody to talk to: %d, %d in the car" % [two, seen.size(), drives])
			ok(halls.has("+".join(two)), "%s wait at the courthouse" % [two])
			for person: String in ["nora", "dutton", "skip"]:
				for asker: String in two:
					var partner: String = two[1 - two.find(asker)]
					ok(Catalog.load_json("%s/%s.json" % [INTERVIEWS, person])["openers"].any(func(one: Dictionary) -> bool: return one["lines"].any(func(line: Array) -> bool: return line.size() > 3 and line[2] == asker and line[3] == partner)), "%s and %s have something to say to %s together" % [asker, partner, person])


## Wherever one detective has words of their own, all four do.
func test_dialogue_every_detective_can_ask_everything() -> void:
	var rules: Dictionary = Catalog.load_json("res://data/investigation/rules.json")
	for id: String in DETECTIVES:
		for kind: String in rules["lines"]["cruz"]:
			equal(rules["lines"][id][kind].size(), rules["lines"]["cruz"][kind].size(), "%s has as many ways to %s" % [id, kind])
			for i in rules["lines"][id][kind].size():
				for hole: String in ["{it}", "{st}", "{name}"]:
					ok(hole not in rules["lines"][id][kind][i] or rules["lines"]["cruz"][kind].any(func(words: String) -> bool: return hole in words), "%s can fill in %s for %s" % [id, hole, kind])
		equal(rules["warning"][id].keys(), ["first", "again"], "%s can read the card" % id)
	var cards: Dictionary = Catalog.load_json("res://data/investigation/starlite.json")["cards"]
	for id: String in cards:
		if cards[id].has("ask_price"):
			for key: String in ["ask_vega", "pin_vega", "ask_bell", "pin_bell"]:
				ok(cards[id].has(key), "%s has %s" % [id, key])
	for person: String in _written():
		_all_four(person, Catalog.load_json("%s/%s.json" % [INTERVIEWS, person]))
	for version: String in ["b", "m"]:
		_all_four(version, Catalog.load_json("res://data/investigation/starlite_%s.json" % version)["interviews"])


func _all_four(where: String, all: Variant) -> void:
	if all is Dictionary:
		if all.has("persuade") or not all.has("by"):
			pass
		elif all["by"] is Dictionary:
			equal(all["by"].keys(), DETECTIVES, "%s can be asked in by anybody" % where)
		if all.get("lines") is Array:
			_everybody(where, all["lines"], func(line: Variant) -> String: return line[2] if line is Array and line.size() == 3 and line[0] != "p" else "")
		if all.get("replies") is Array:
			_everybody(where, all["replies"], func(reply: Variant) -> String: return reply.get("only", ""))
		for key: String in all:
			_all_four(where, all[key])
	elif all is Array:
		for one: Variant in all:
			_all_four(where, one)


func _everybody(where: String, list: Array, whose: Callable) -> void:
	var who := {}
	for one: Variant in list:
		who[whose.call(one)] = true
	# Price sometimes lets a thing go by without a word. The rest of them don't.
	if DETECTIVES.any(func(id: String) -> bool: return who.has(id)):
		ok(["cruz", "vega", "bell"].all(func(id: String) -> bool: return who.has(id)) or who.has("price") and not who.has("cruz"), "%s: only %s have something to say after \"%s\"" % [where, who.keys(), str(list[0]).left(60)])


## What a detective says on the stand in their own way is still the same testimony, and nothing is kept that no longer fits anything.
func test_dialogue_detectives_testify_in_their_own_words() -> void:
	var own: Dictionary = Catalog.load_json(Trial.OWN_WORDS)
	equal(own.keys(), DETECTIVES, "all four")
	var written := {}
	for name_: String in ["rules", "starlite", "starlite_b", "starlite_m"]:
		for words: String in _strings(Catalog.load_json("res://data/prosecution/%s.json" % name_)):
			written[words] = true
	var said := {}
	for id: String in own:
		for before: String in own[id]:
			ok(written.has(before), "%s: nobody says this any more: %s" % [id, before])
			var words: String = own[id][before]
			ok(words.count("\"") % 2 == 0, "the quotes close: %s" % words)
			ok(words.length() < 40 or not said.has(words), "only one of them says it: %s" % words)
			said[words] = true
	for name_: String in ["starlite", "starlite_b", "starlite_m"]:
		var told: Dictionary = Catalog.load_json("res://data/prosecution/%s.json" % name_)["talk"]["told"]
		for card: String in told:
			if told[card] != null:
				for id: String in ["vega", "bell"]:
					ok(own[id].has(told[card]["say"]), "%s has their own way to tell %s" % [id, card])


## A witness tells the jury what they told the detectives, in other words.
func test_dialogue_nobody_repeats_their_interview_in_court() -> void:
	var heard := {}
	for person: String in _written():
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
	ok(Pages.hall(trial).size() == 2, "the lawyers have a word in the hall first, and so do the detectives")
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
	var out := ["res://data/prosecution/starlite.json", "res://data/prosecution/starlite_b.json", "res://data/prosecution/rules.json", "res://data/investigation/starlite.json", "res://data/investigation/starlite_b.json", "res://data/investigation/starlite_m.json", "res://data/investigation/rules.json", Squad.PATH]
	for person: String in _written():
		out.append("%s/%s.json" % [INTERVIEWS, person])
	return out


## Everybody with an interview.
func _written() -> Array:
	return Array(DirAccess.get_files_at(INTERVIEWS)).filter(func(file: String) -> bool: return file.ends_with(".json")).map(func(file: String) -> String: return file.get_basename())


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


## From the second day on Park passes down what comes from above: the Major first, then Hale, and then why. Both detectives on the case can answer, whoever they are.
func test_dialogue_pressure_from_above() -> void:
	const PAIRS := [["cruz", "price"], ["cruz", "vega"], ["cruz", "bell"], ["price", "vega"], ["price", "bell"], ["vega", "bell"]]
	for pair: Array in PAIRS:
		var game := Investigation.new({"case": "starlite", "detectives": pair, "seed": 1})
		var seen := {}
		var told := []
		for block in range(1, 8):
			var scene := Squad.pick(game, "start", block, seen)
			if scene.is_empty():
				continue
			seen[scene["id"]] = -1
			if scene["id"].contains("push_"):
				told.append(scene["id"].get_slice("push_", 1))
				equal(scene["from"], "park", "it's Park who says it")
				for id: String in pair:
					ok(scene["replies"].any(func(reply: Dictionary) -> bool: return reply["by"] == id), "%s can answer in %s" % [id, scene["id"]])
		equal(told, ["first", "who", "win"], "%s hear it in order" % " and ".join(pair))
