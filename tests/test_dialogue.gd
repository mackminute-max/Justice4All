extends "res://tests/suite.gd"
## What people say: nobody repeats anybody, nothing is said that wasn't said in 1983, and the squad never talks about more than has happened.

const Catalog := preload("res://src/io/catalog.gd")
const Investigation := preload("res://src/investigation/investigation.gd")
const Player := preload("res://tools/investigation_player.gd")
const Squad := preload("res://src/investigation/squad.gd")

## People whose interviews have been rewritten. The rest join as they're done.
const WRITTEN := ["nora", "denny", "dutton", "skip", "tina", "marek", "hutchins", "pruitt", "walt", "carol", "hendry", "whitaker", "tolliver", "moss", "ronnie", "cabrera", "marcy", "driver"]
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


## About one conversation in three has somebody asking something back.
func test_dialogue_goes_both_ways() -> void:
	for person: String in WRITTEN:
		var talks := _exchanges(Catalog.load_json("res://data/investigation/interviews/%s.json" % person))
		var back: int = talks.filter(func(one: Dictionary) -> bool: return one["lines"].any(func(line: Array) -> bool: return line[0] == "a" and "?" in line[1])).size()
		ok(back * 3 >= talks.size() * 0.9, "%s asks back %d times in %d" % [person, back, talks.size()])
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


func _files() -> Array:
	var out := ["res://data/investigation/starlite.json", "res://data/investigation/starlite_b.json", "res://data/investigation/rules.json", Squad.PATH]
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
