extends RefCounted
## Interviews written as short conversations instead of single answers. Each one is said once, so nobody ever repeats a line.
## Somebody whose interview is written this way has "exchanges" in their data. A line is [who, words, only]:
## who is q (whoever is asking), p (their partner), a (the person) or n (something the detectives can see).
## An exchange can end with the person waiting for an answer. Then it has "replies", and the player picks what the detective says back:
## {only, when, say, lines, gives, patience, law, tells, record, replies}. "tells" is a card the reply gives away. "record" is promise or lie, and stays on file.
## only is a detective (the line belongs to that detective's version) or both (it needs the partner in the room).
## A line can also name the partner it needs in the room, for what two people do together: ["p", words, asker, partner].

const DETECTIVES := ["cruz", "price", "vega", "bell"]


static func written_for(game: RefCounted, person: String) -> bool:
	return game.data["people"].get(person, {}).has("exchanges")


## The next unused exchange for this action, or nothing: {key, lines, gives, ...}.
static func next(game: RefCounted, person: String, by: String, verb: String, id: String, statement := "") -> Dictionary:
	var info: Dictionary = game.data["people"][person]
	match verb:
		"ask", "pin":
			return _first(game, person, "%s:%s" % [verb, id], info["exchanges"].get(id, []).filter(func(option: Dictionary) -> bool: return option.get("verb", "ask") == verb))
		"confront":
			if statement == "":
				return _first(game, person, "accuse", info.get("accuse", []))
			if game.people[person]["played"].has("confront:%s:%s" % [id, statement]):
				return {}
			var weak: Dictionary = info["breaks"].get(statement, {})
			if id in weak.get("cards", []) and game.is_solid(id):
				return {"key": "break:" + statement, "lines": weak["lines"], "gives": weak["gives"], "replies": weak.get("replies", []), "broke": true}
			var why := _first(game, person, "explain:" + id, info["explains"].get(id, []))
			return why if not why.is_empty() else _first(game, person, "deny:" + statement, info["denials"].get(statement, []))
		"bluff":
			if game.people[person]["played"].has("bluff:%s:" % id):
				return {}
			var known := _first(game, person, "bluff:" + id, info["bluffs"].get(id, []))
			return known if not known.is_empty() else _first(game, person, "bluff", info["bluff_other"])
		"intimidate":
			if game.card(id)["kind"] == "personal":
				return _first(game, person, "threat:" + id, info["personal_threat"])
			return _first(game, person, "threat", info["intimidate"].get(game.outcome(by, person, "intimidate"), []))
	return _first(game, person, "small", info["small"].get(game.outcome(by, person, "small"), []))


## What they say before the first question, when they've been seen before or brought in.
static func opener(game: RefCounted, person: String) -> Dictionary:
	if game.station:
		# Two ways of arriving. The threat is what they remember, if there was one.
		var way := "opener_pressed" if game.people[person]["flags"].has("threatened") else "opener"
		return _first(game, person, way, game.data["people"][person]["asked_in"][way])
	return _first(game, person, "opener", game.data["people"][person]["openers"])


static func _first(game: RefCounted, person: String, key: String, options: Array) -> Dictionary:
	var asked: bool = range(options.size()).any(func(i: int) -> bool: return game.people[person]["played"].has("%s:%d" % [key, i]))
	for i in options.size():
		var name_ := "%s:%d" % [key, i]
		# Some questions only make sense if nothing else about the same thing was asked.
		if asked and options[i].get("instead", false):
			continue
		if not game.people[person]["played"].has(name_) and game.holds(options[i].get("when", {}), person):
			return options[i].merged({"key": name_})
	return {}


## What the detective can say back when the person has asked something and is waiting: [{say, lines, gives, ...}]. Each detective has their own words.
static func replies(game: RefCounted, person: String, by: String, options: Array) -> Array:
	return options.filter(func(option: Dictionary) -> bool: return option.get("only", by) == by and game.holds(option.get("when", {}), person))


## The lines as they'll be spoken: [speaker, words]. "said" is the detective's opening line when the exchange doesn't write its own.
static func spoken(exchange: Dictionary, by: String, partner: String, person: String, said := "") -> Array:
	var out := [] if said == "" else [[by, said]]
	for line: Array in exchange["lines"]:
		var only: String = line[2] if line.size() > 2 else ""
		if only == "both" and partner == "" or only in DETECTIVES and only != by or line[0] == "p" and partner == "" or line.size() > 3 and line[3] != partner:
			continue
		out.append([{"q": by, "p": partner, "a": person, "n": ""}[line[0]], line[1]])
	return out


## What somebody would answer, in the shape of a single answer: a list of {when, gives, text}. For the courtroom, where nobody is counting what has been said.
static func answers(info: Dictionary, person: String, verb: String, id: String) -> Array:
	if not info.has("exchanges"):
		var found: Variant = info.get("answers", {}).get(id, {}).get(verb)
		return [] if found == null else [found] if found is Dictionary else found
	return info["exchanges"].get(id, []).filter(func(option: Dictionary) -> bool: return option.get("verb", "ask") == verb).map(func(option: Dictionary) -> Dictionary:
		return option.merged({"text": as_text(spoken(option, "cruz", "", person), person)}))


## The same conversation as one block of text, for the parts of the game that read a single answer.
static func as_text(lines: Array, person: String) -> String:
	var words := []
	for line: Array in lines:
		if line[0] == person:
			words.append("\"%s\"" % line[1])
		elif line[0] == "":
			words.append(line[1])
	return " ".join(words).replace("\" \"", " ")
