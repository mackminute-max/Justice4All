extends RefCounted
## The investigation from the report to the affidavit. There are no dice: the same choices always give the same result.
## Everything goes through dispatch(), and a save is the setup plus the list of commands.
## The words, people and clues are in data/investigation. Nothing here knows which case it is.
## Patience and the lawyer threshold are kept in half dots, so a question can cost less than a dot.

const Affidavit := preload("res://src/investigation/affidavit.gd")
const Catalog := preload("res://src/io/catalog.gd")
const RngStream := preload("res://src/core/rng_stream.gd")

const VERBS := ["ask", "pin", "confront", "bluff", "intimidate", "small"]
const STANCES := ["", "believed", "doubted", "contradicted"]
const NEVER := 99
const ROLES := ["canvass", "search"]

var setup: Dictionary  # {case, detectives, seed}
var data: Dictionary
var rules: Dictionary
var commands: Array[Dictionary] = []

var phase := "briefing"  # briefing, scene, desk, talk, over
var block := 0  # index into data["times"]. The last one is the evening after the final block.
var roles := {}  # detective -> canvass or search
var case_file: Array[String] = []
var places: Array[String] = []
var looked: Array[String] = []  # items somebody has looked at closely, in order
var leads := {}  # item -> the card that opened it
var marked := {}  # item -> its number, once the scene is released. Before that, true.
var released := false
var lab: Array[Dictionary] = []  # {item, due}. The player is never shown the order.
var results := {}  # item -> block in which it came back
var requests: Array[Dictionary] = []  # {card, due}
var requested := {}
var requests_left := 0
var favors := 0
var people := {}  # person -> see _meet()
var talks := {}  # detective -> person, this block
var closed: Array = []  # people whose conversation is over for this block
var custody := false
var used := {}  # "ability:detective:person" or "ability:detective:scene" -> true
var stances := {}  # statement -> believed, doubted or contradicted
var boards: Array[Dictionary] = []  # {subject, pins: [{card, to, rel}], places: {card: [x, y]}}
var draft := {}  # the affidavit: {board, subject, lines: [{card, to, rel, in}]}
var news: Array[Dictionary] = []  # {title, text, gives}
var flagged := {}  # what an ability pointed at this block: {person or "scene": [ids]}
var warned := {}  # person -> block in which they learned what the police have
var submitted: Array[Dictionary] = []  # locked copies: {kind, place, block, draft, approved, words, unsupported}
var court := {"witnesses": [], "threats": [], "bluffs": [], "overstated": [], "left_out": [], "searches": [], "custody": []}
var ending := {}
var first_words := {}  # statement -> {by, block, verb, asked, shown}: who asked, when, and what this person had been shown or told by then
var told := {}  # person -> [{card, by, block, claimed}], in the order the detectives brought things up
var replaced := {}  # statement -> the statement that took its place, when somebody changed their story


func _init(run_setup: Dictionary) -> void:
	setup = run_setup.duplicate(true)
	data = load_case(setup["case"])
	rules = Catalog.load_json("res://data/investigation/rules.json")
	favors = rules["favors"]
	requests_left = rules["records_per_shift"]
	case_file.assign(data["start"])
	for id: String in data["places"]:
		if data["places"][id].get("known", false):
			places.append(id)
	boards = [_new_board()]


static func load_case(id: String) -> Dictionary:
	var loaded: Dictionary = Catalog.load_json("res://data/investigation/%s.json" % id)
	# Items, warrant finds and cards share one set of ids.
	for item: String in loaded["items"]:
		loaded["cards"][item] = {"kind": "evidence", "title": loaded["items"][item]["title"], "text": loaded["items"][item]["text"]}
	for item: String in loaded["finds"]:
		loaded["cards"][item] = {"kind": "evidence", "title": loaded["finds"][item]["title"], "text": loaded["finds"][item]["text"], "find": true}
	return loaded


static func restore(saved: Dictionary) -> RefCounted:
	var game: RefCounted = load("res://src/investigation/investigation.gd").new(saved["setup"])
	for command: Dictionary in saved["commands"]:
		if game.dispatch(command) != "":
			return null
	return game


func to_save() -> Dictionary:
	return {"setup": setup, "commands": commands}


## Applies a command. Returns a reason and changes nothing if the rules refuse it.
## A command may carry "at", the number of commands before it. A second click on the same button then does nothing.
func dispatch(command: Dictionary) -> String:
	if command.has("at") and int(command["at"]) != commands.size():
		return "that's already done"
	var error := _apply(command)
	if error == "":
		var kept := command.duplicate(true)
		kept.erase("at")
		commands.append(kept)
	return error


func _apply(c: Dictionary) -> String:
	if phase == "over":
		return "the case is finished"
	match c["type"]:
		"roles": return _roles(c["roles"])
		"look": return _look(c["item"])
		"mark": return _mark(c["item"], c["on"])
		"approach": return _approach(c["detective"], c["person"])
		"talk": return _talk(c["by"], c["verb"], c["card"], c.get("statement", ""))
		"ability": return _ability(c["by"])
		"end_talk": return _end_talk(c["person"], c["witness"])
		"hold": return _leave_scene(true)
		"release": return _leave_scene(false)
		"go": return _go(c["plan"], c.get("custody", false))
		"finish_talks": return _finish_talks()
		"wait": return _wait()
		"records": return _records(c["card"])
		"favor": return _favor(c["desk"], c["card"])
		"stance": return _stance(c["statement"], c["value"])
		"board_new": return _board_new()
		"board_subject": return _board_subject(c["board"], c["subject"])
		"pin": return _pin(c["board"], c["card"], c["to"], c["rel"])
		"unpin": return _unpin(c["board"], c["card"], c["to"])
		"move": return _move(c["board"], c["card"], c["at"])
		"commit": return _commit(c["board"])
		"include": return _include(c["line"], c["on"])
		"submit": return _submit(c["kind"], c.get("place", ""))
		"close": return _close()
	return "unknown command"


# --- What the player can see ---


func card(id: String) -> Dictionary:
	return data["cards"][id]


func is_item(id: String) -> bool:
	return data["items"].has(id)


func detective(id: String) -> Dictionary:
	return rules["detectives"][id]


func time_name() -> String:
	return data["times"][block]


func blocks_left() -> int:
	return rules["blocks"] - block


func shift() -> int:
	return block / 2


## Things a searcher can see now. The rest need a lead.
func visible_items(area := "") -> Array:
	return data["items"].keys().filter(func(id: String) -> bool:
		return (area == "" or data["items"][id]["area"] == area) and (not data["items"][id].has("lead") or leads.has(id)))


## Everything there is to talk about: the Case File, and at the scene whatever has been looked at.
func topics() -> Array:
	var all := case_file.duplicate()
	if not released:
		for id in looked:
			if id not in all:
				all.append(id)
	return all


## What the lab found is known, or the thing speaks for itself and is right there.
func is_solid(id: String) -> bool:
	if not is_item(id):
		return true
	return results.has(id) or not released and data["items"][id].get("plain", false)


## The number on the marker. It follows the order things were found in, and settles when the scene is released.
func number(id: String) -> int:
	if not marked.has(id):
		return 0
	return marked[id] if released else looked.filter(func(item: String) -> bool: return marked.has(item)).find(id) + 1


func text_of(id: String) -> String:
	var info := card(id)
	if is_item(id) and results.has(id):
		return "%s %s" % [info["text"], data["items"][id]["lab"]]
	return info["text"]


## Statements this person has made and still stands by.
func standing(person: String) -> Array:
	return case_file.filter(func(id: String) -> bool:
		return card(id).get("by", "") == person and id not in people.get(person, {}).get("broken", []))


func is_silent(person: String) -> bool:
	return people[person]["lawyer"] or people[person]["patience"] <= 0 or person in closed


## People the detectives know how to find and may still talk to.
func reachable() -> Array:
	return case_file.filter(func(id: String) -> bool:
		return card(id)["kind"] == "person" and not people.get(id, {}).get("lawyer", false))


func dots(half: int) -> int:
	return ceili(maxi(half, 0) / 2.0)


## What this detective believes the count is. The true count never leaves the rules, except in the person's own words.
func reading(by: String, person: String) -> Dictionary:
	var out := {}
	for key: String in ["patience", "law"]:
		var truth := dots(people[person][key])
		var seen := truth
		match detective(by)["reads"]:
			"high": seen = truth + 1
			"low": seen = maxi(1, truth - 1)
			"late": seen = maxi(1, int(people[person]["was"][key]))
		out[key] = 0 if truth == 0 or people[person]["lawyer"] else seen
	return out


## How the case's own writing speaks of a card: {the, you: a statement told back in the second person, press: [a question about one detail, its answer]}.
func words(id: String) -> Dictionary:
	return data.get("words", {}).get(id, {})


## What a detective calls something in the middle of a sentence.
func about(id: String) -> String:
	return words(id).get("the", "this: " + str(card(id)["title"]).left(1).to_lower() + str(card(id)["title"]).substr(1))


## The exact words the detective will say.
func line(by: String, verb: String, id: String, statement := "", to := "") -> String:
	var info := card(id)
	match verb:
		"ask", "pin":
			if info["kind"] in ["topic", "person", "personal"]:
				return info[verb]
			if info["kind"] == "statement":
				if info["by"] == to:
					# Nobody wants their own words read back to them. Each statement has a question about one detail of it.
					return "Let's go back to %s. Is there anything you left out?" % about(id) if verb == "ask" else str(words(id).get("press", ["How do you know that?"])[0])
				return "%s told us this: \"%s\" %s" % [card(info["by"])["title"], info["text"], "What do you say to that?" if verb == "ask" else "What can you tell me about that, exactly?"]
			if verb == "ask":
				return "I'd like to show you something. What can you tell me about %s?" % about(id)
			return "Take a good look at %s. %s" % [about(id), "Have you ever handled that, or moved it?" if info["kind"] == "evidence" else "Is there anything in there you can explain?"]
		"confront":
			var claim := "You're not telling me the truth." if statement == "" else "You told us %s." % words(statement)["you"] if words(statement).has("you") else "You said, \"%s\"" % card(statement)["text"]
			match info["kind"]:
				"topic", "person", "personal":
					return "%s I don't believe you." % claim if statement != "" else claim
				"statement":
					if info["by"] == to:
						return "%s You also told us %s. Which is it?" % [claim, words(id)["you"]] if words(id).has("you") else "%s But you also said, \"%s\"" % [claim, info["text"]]
					return "%s %s says, \"%s\"" % [claim, card(info["by"])["title"], info["text"]]
			return "%s Then explain %s." % [claim, about(id)]
		"bluff":
			return data["items"].get(id, {}).get("bluff", "The lab found your prints on the %s." % info["title"].to_lower() if is_item(id) else "We've got somebody who saw you there.")
		"intimidate":
			return info["threat"] if info["kind"] == "personal" else detective(by)["threat"]
	return detective(by)["small"]


## Which of the six pictures to show. The same rules apply to everyone, so it says nothing about guilt.
func expression(person: String) -> String:
	var info: Dictionary = data["people"][person]
	if not people.has(person):
		return info["mood"]
	match people[person]["last"]:
		"broke", "scared":
			return "broken" if people[person]["broken"].size() > 1 else "upset"
		"bad":
			return info["pressed"]
		"angry":
			return "angry"
		"calmed":
			return "calm"
	return info["pressed"] if people[person]["patience"] <= 4 else info["mood"]


func ability_problem(by: String, person := "") -> String:
	var kind: String = detective(by)["ability"]
	if rules["abilities"][kind]["at"] == "scene":
		if phase != "scene" or roles.get(by) != "search":
			return "only while working a scene"
		return "already used here" if used.has("%s:%s:scene" % [kind, by]) else ""
	if person == "" or talks.get(by, "") != person or is_silent(person):
		return "only while talking to somebody"
	return "already used in this interview" if used.has("%s:%s:%s:%d" % [kind, by, person, block]) else ""


## A rough wait for what is marked now. Nothing about what comes first.
func lab_word() -> String:
	for wait: Array in rules["lab"]["waits"]:
		if marked.size() <= wait[0]:
			return wait[1]
	return ""


func waiting_at_lab() -> Array:
	return lab.map(func(entry: Dictionary) -> String: return entry["item"])


func favor_problem(desk: String) -> String:
	if favors <= 0:
		return "no favors left"
	if blocks_left() <= 0:
		return "there is no time left for it to come back"
	if desk == "lab" and marked.size() > rules["lab"]["flood"]:
		return "the lab isn't taking favors after a load like that"
	return ""


# --- The scene ---


func _roles(wanted: Dictionary) -> String:
	if phase != "briefing" and not (phase == "scene" and roles.is_empty()):
		return "not now"
	for id: String in setup["detectives"]:
		if wanted.get(id, "") not in ROLES:
			return "give both of them a role"
	roles = wanted.duplicate()
	phase = "scene"
	return ""


func _look(id: String) -> String:
	if phase != "scene" or "search" not in roles.values():
		return "nobody is working the scene"
	if id not in visible_items():
		return "you don't see that here"
	if id in looked:
		return "you've looked at it"
	looked.append(id)
	_open_leads([id])
	return ""


func _mark(id: String, on: bool) -> String:
	if phase != "scene" or id not in looked:
		return "look at it first"
	if on == marked.has(id):
		return "nothing changes"
	if on:
		marked[id] = true
	else:
		marked.erase(id)
	return ""


func _approach(by: String, person: String) -> String:
	if phase != "scene" or roles.get(by) != "canvass":
		return "they aren't canvassing"
	if person not in data["scene"]["people"]:
		return "they aren't here"
	if person in closed:
		return "that interview is over. Bring them back in later"
	talks[by] = person
	_meet(person)
	return ""


## Holding the scene costs the next block. Releasing it sends what is marked to the lab, and the rest is gone.
func _leave_scene(hold: bool) -> String:
	if phase != "scene" or roles.is_empty():
		return "not at the scene"
	if hold and block % 2 == 1:
		return "the scene can't be held overnight"
	talks = {}
	if hold:
		roles = {}
		_next_block()
		phase = "scene"
		return ""
	released = true
	var order := _lab_order()
	var place := 0
	for id: String in looked:
		if marked.has(id):
			place += 1
			marked[id] = place
			_gain([id])
	var first := shift() + 1
	for i in order.size():
		var due_shift: int = first + i / int(rules["lab"]["group"])
		if data["items"][order[i]].get("slow", false):
			due_shift = maxi(due_shift, first + 1)
		# The last evening is only for filing. Whatever isn't back by then comes too late, unless a favor moves it up.
		lab.append({"item": order[i], "due": due_shift * 2 if due_shift * 2 < rules["blocks"] else NEVER})
	roles = {}
	phase = "desk"
	_next_block()
	return ""


## The case's seed sets the order, and slow work goes last. What else is marked doesn't change who is ahead of whom.
func _lab_order() -> Array:
	var stream := RngStream.new(int(setup["seed"]), "lab")
	var rank := {}
	for id: String in data["items"]:
		rank[id] = stream.below(1 << 20) + ((1 << 21) if data["items"][id].get("slow", false) else 0)
	var order := marked.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return rank[a] < rank[b])
	return order


# --- Time ---


func _next_block() -> void:
	block += 1
	news = []
	closed = []
	talks = {}
	custody = false
	flagged = {}
	if block % 2 == 0:
		requests_left = rules["records_per_shift"]
	_deliver()
	for person: String in people:
		var again: Dictionary = data["people"][person].get("talks_again", {})
		if people[person]["lawyer"] and not again.is_empty() and not people[person]["returned"] and block > people[person]["lawyer_block"] + int(again["after"]) - 1:
			people[person]["lawyer"] = false
			people[person]["returned"] = true
			people[person]["law"] = 4
			news.append({"title": card(person)["title"], "text": again["text"], "gives": [person]})


func _deliver() -> void:
	for entry: Dictionary in lab.duplicate():
		if entry["due"] > block:
			continue
		lab.erase(entry)
		var id: String = entry["item"]
		results[id] = block
		var gained := _gain(data["items"][id].get("lab_gives", []))
		news.append({"title": "The lab: %s" % card(id)["title"], "text": data["items"][id]["lab"], "gives": [id] + gained})
		_check_bluffs(id)
	for entry: Dictionary in requests.duplicate():
		if entry["due"] > block:
			continue
		requests.erase(entry)
		var gives: Array = data["records"].get(entry["card"], {}).get("gives", [])
		var gained := _gain(gives)
		news.append({"title": "Records: %s" % card(entry["card"])["title"], "text": "Nothing on file." if gives.is_empty() else "", "gives": gives if gained.is_empty() else gained})


## A real result can prove a bluff right or wrong. Somebody who was lied to hears about it.
func _check_bluffs(item: String) -> void:
	for bluff: Dictionary in court["bluffs"]:
		if bluff["card"] != item or bluff["true"] != null:
			continue
		var about: String = bluff["person"]
		bluff["true"] = data["items"][item].get("points_to", "") == about
		if bluff["true"]:
			news.append({"title": "What you told %s" % card(about)["short"], "text": "You said the lab had this on %s. Now it does." % card(about)["title"], "gives": [item, about]})
		else:
			_lower(about, "law", rules["cost"]["caught_law"], 1)
			news.append({"title": "What you told %s" % card(about)["short"], "text": "You said the lab had this on %s. It doesn't, and word gets around. It will come up if this goes to court." % card(about)["title"], "gives": [item, about]})


## Work the file: the block passes with nobody going out.
func _wait() -> String:
	if phase != "desk" or blocks_left() <= 0:
		return "not now"
	_next_block()
	return ""


# --- Going to see people ---


func _go(plan: Dictionary, in_custody: bool) -> String:
	if phase != "desk" or blocks_left() <= 0:
		return "there is no time left"
	if plan.is_empty():
		return "nobody is going"
	for by: String in plan:
		if by not in setup["detectives"] or plan[by] not in reachable():
			return "they can't go there"
	if in_custody and (plan.size() != setup["detectives"].size() or plan.values().any(func(p: String) -> bool: return p != plan.values()[0])):
		return "an interrogation takes both of them"
	news = []
	talks = plan.duplicate()
	custody = in_custody
	phase = "talk"
	for person: String in plan.values():
		_meet(person)
		_gain(data["people"][person].get("arrive", []) if not custody else [])
	if custody:
		var person: String = plan.values()[0]
		court["custody"].append({"person": person, "block": block, "rights": true})
	return ""


func _finish_talks() -> String:
	if phase != "talk":
		return "not now"
	if talks.values().any(func(person: String) -> bool: return person not in closed):
		return "finish the interview first"
	phase = "desk"
	_next_block()
	return ""


func _meet(person: String) -> void:
	var info: Dictionary = data["people"][person]
	if not people.has(person):
		people[person] = {"patience": info["patience"] * 2, "law": info["law"] * 2, "was": {"patience": info["patience"], "law": info["law"]},
			"played": {}, "broken": [], "flags": {}, "pressure": 0, "pressed": 0, "lawyer": false, "lawyer_block": -1, "returned": false, "block": block, "last": "", "log": [], "witness": null}
	elif people[person]["block"] != block:
		var state: Dictionary = people[person]
		state["patience"] = maxi(state["patience"], info["back"] * 2)
		state["law"] = mini(info["law"] * 2, state["law"] + int(rules["rest_law"]))
		state["was"] = {"patience": dots(state["patience"]), "law": dots(state["law"])}
		state["block"] = block
		state["last"] = ""
		state["flags"].erase("threatened")
		state["pressure"] = 0
	else:
		return
	if custody:
		_lower(person, "law", rules["cost"]["custody_law"], 2)


# --- Talking ---


func talk_problem(by: String, verb: String, id: String, statement := "") -> String:
	var person: String = talks.get(by, "")
	if phase not in ["scene", "talk"] or person == "":
		return "they aren't talking to anybody"
	if people[person]["lawyer"]:
		return "they've asked for a lawyer"
	if is_silent(person):
		return "that conversation is over"
	if verb not in VERBS:
		return "unknown action"
	if id not in topics():
		return "it isn't in the Case File"
	if statement != "" and (verb != "confront" or statement not in standing(person)):
		return "choose something they told you"
	return ""


func _talk(by: String, verb: String, id: String, statement: String) -> String:
	var problem := talk_problem(by, verb, id, statement)
	if problem != "":
		return problem
	var person: String = talks[by]
	var info: Dictionary = data["people"][person]
	var state: Dictionary = people[person]
	var cost: Dictionary = rules["cost"]
	var said := line(by, verb, id, statement, person)
	# Threats and small talk are the same whatever the subject, unless something personal is behind them.
	var subject := id
	if verb == "small" or verb == "intimidate" and card(id)["kind"] != "personal":
		subject = ""
	var key := "%s:%s:%s" % [verb, subject if subject != "" else by, statement]
	var before := {"patience": dots(state["patience"]), "law": dots(state["law"])}
	state["was"] = before
	state["last"] = ""
	if verb in ["ask", "pin", "confront", "bluff"] and id in info.get("warned_by", []) and not warned.has(person):
		warned[person] = block
	var answer := {}
	var tag := ""
	if state["played"].has(key):
		answer = {"text": info["misc"]["repeat"]}
		state["patience"] -= int(cost["waste"])
		if verb in ["confront", "bluff", "intimidate"]:
			state["pressure"] += 1
			state["law"] -= int(cost["threat_law"])
		if verb == "intimidate":
			answer = {"text": info["misc"]["threat_again"]}
			state["flags"]["threatened"] = true
			court["threats"].append({"person": person, "by": by, "block": block, "personal": subject != "", "gave": []})
	else:
		state["played"][key] = true
		match verb:
			"ask", "pin":
				answer = _answer(person, verb, id)
				state["patience"] -= int(cost["waste" if answer.get("waste", false) else "ask"])
				if verb == "pin":
					state["law"] -= int(cost["pin_law"])
			"confront":
				answer = _confront(person, statement, id)
				tag = answer.get("tag", "")
			"bluff":
				answer = _bluff(person, by, id, said)
			"intimidate":
				answer = _match_reply(person, by, "intimidate", id)
			"small":
				answer = _match_reply(person, by, "small", id)
	state["patience"] = maxi(0, state["patience"])
	state["law"] = maxi(0, state["law"])
	answer = _breaking_point(person, verb, answer)
	_remember_words(person, by, verb, id, said, answer.get("gives", []))
	if tag == "broke":
		for new: String in answer["gives"]:
			if data["cards"].get(new, {}).get("by", "") == person:
				replaced[statement] = new
				break
	var gained := _gain(answer.get("gives", []))
	state["log"].append({"by": by, "verb": verb, "card": id, "said": said, "text": answer["text"], "gives": gained, "tag": tag, "cue": _cue(person, before), "block": block, "face": expression(person)})
	return ""


## Keeps the first wording with who asked for it, and what the detectives had already given away. What they bring up now counts too.
func _remember_words(person: String, by: String, verb: String, id: String, said: String, gives: Array) -> void:
	var shows: bool = verb in ["ask", "pin", "confront", "bluff"] and (card(id)["kind"] in ["evidence", "record"] or card(id)["kind"] == "statement" and card(id)["by"] != person)
	if shows and not told.get(person, []).any(func(entry: Dictionary) -> bool: return entry["card"] == id):
		told[person] = told.get(person, []) + [{"card": id, "by": by, "block": block, "claimed": verb == "bluff"}]
	for new: String in gives:
		if data["cards"].get(new, {}).get("by", "") == person and new not in case_file and not first_words.has(new):
			first_words[new] = {"by": by, "block": block, "verb": verb, "asked": said, "shown": told.get(person, []).map(func(entry: Dictionary) -> String: return entry["card"])}
	for later: String in data.get("later", {}):
		if later in gives and data["later"][later] in case_file:
			replaced[data["later"][later]] = later


func _answer(person: String, verb: String, id: String) -> Dictionary:
	var info: Dictionary = data["people"][person]
	var found: Variant = info["answers"].get(id, {}).get(verb)
	if found != null:
		return _choose(found, person)
	var kind: String = card(id)["kind"]
	if kind == "statement" and card(id)["by"] == person:
		if id in people[person]["broken"]:
			return {"text": info["misc"].get("changed", info["misc"]["repeat"]), "waste": true}
		if verb == "pin" and words(id).has("press"):
			return {"text": words(id)["press"][1], "gives": []}
		return {"text": info["misc"].get("more", info["misc"].get("own", "")), "waste": true}
	elif verb == "pin":
		kind = "pin"
	return {"text": info["misc"][kind], "waste": true}


## The first option whose conditions hold.
func _choose(found: Variant, person: String) -> Dictionary:
	if found is Dictionary:
		return found
	for option: Dictionary in found:
		if _holds(option.get("when", {}), person):
			return option
	return {}


func _holds(when: Dictionary, person: String) -> bool:
	if when.has("has") and not when["has"].any(func(id: String) -> bool: return id in case_file):
		return false
	if when.has("flag") and not people[person]["flags"].has(when["flag"]):
		return false
	return not (when.has("not_flag") and people[person]["flags"].has(when["not_flag"]))


func _confront(person: String, statement: String, id: String) -> Dictionary:
	var info: Dictionary = data["people"][person]
	var state: Dictionary = people[person]
	var weak: Dictionary = info["breaks"].get(statement, {})
	if id in weak.get("cards", []) and is_solid(id):
		state["broken"].append(statement)
		state["last"] = "broke"
		state["law"] -= int(rules["cost"]["break_law"])
		state["patience"] -= 1
		return {"text": weak["text"], "gives": weak["gives"], "tag": "broke"}
	state["last"] = "bad"
	state["patience"] -= int(rules["cost"]["bad"])
	state["law"] -= int(rules["cost"]["bad_law"])
	state["pressure"] += 1
	state["pressed"] += 1
	if info["explains"].has(id):
		return info["explains"][id]
	return {"text": info["misc"]["accuse" if card(id)["kind"] in ["topic", "person"] else "confront"]}


func _bluff(person: String, by: String, id: String, said: String) -> Dictionary:
	var info: Dictionary = data["people"][person]
	var state: Dictionary = people[person]
	var answer := _choose(info["bluffs"].get(id, info["bluff_other"]), person)
	var known: Variant = null
	if is_item(id) and results.has(id):
		known = data["items"][id].get("points_to", "") == person
	court["bluffs"].append({"person": person, "by": by, "card": id, "said": said, "block": block, "true": known})
	state["pressure"] += 1
	if answer["believed"]:
		state["last"] = "scared"
		state["law"] -= int(rules["cost"]["bluff_law"])
	else:
		state["last"] = "bad"
		state["patience"] -= int(rules["cost"]["bluff_bad"])
		state["law"] -= int(rules["cost"]["bluff_bad_law"])
	return answer


## Who is asking and who is being asked decide how a threat or some small talk lands.
func outcome(by: String, person: String, verb: String) -> String:
	var info: Dictionary = data["people"][person]
	var row: Dictionary = rules["match"][verb][detective(by)["personality"]]
	for tag: String in info["tags"]:
		if row.has(tag):
			return row[tag]
	return row.get(info["type"], row.get("default", "weak"))


func _match_reply(person: String, by: String, verb: String, id: String) -> Dictionary:
	var info: Dictionary = data["people"][person]
	var state: Dictionary = people[person]
	var cost: Dictionary = rules["cost"]
	var how := outcome(by, person, verb)
	var answer: Dictionary = info[verb][how]
	if verb == "small":
		if how == "strong":
			state["last"] = "calmed"
		else:
			state["patience"] -= int(cost["ask" if how == "fair" else "waste"])
		return answer
	var personal: bool = card(id)["kind"] == "personal"
	court["threats"].append({"person": person, "by": by, "block": block, "personal": personal, "gave": answer["gives"].filter(func(got: String) -> bool: return got not in case_file)})
	state["flags"]["threatened"] = true
	state["pressure"] += 2 if personal else 1
	if how == "backfire":
		state["last"] = "angry"
		state["patience"] -= int(cost["backfire"])
		state["law"] -= int(cost["backfire_law"])
	else:
		state["last"] = "scared" if how != "weak" else "bad"
		state["patience"] -= int(cost["ask"])
		state["law"] -= int(cost["threat_law"])
	return answer


## In custody, somebody who has nothing left to hide may say so. Somebody scared enough may say it when it isn't true.
func _breaking_point(person: String, verb: String, answer: Dictionary) -> Dictionary:
	if not custody:
		return answer
	var info: Dictionary = data["people"][person]
	var state: Dictionary = people[person]
	var end: Dictionary = info.get("confession", {})
	if verb == "confront" and state["last"] == "broke" and not end.is_empty() and state["broken"].size() >= int(end["breaks"]) and not state["flags"].has("confessed"):
		state["flags"]["confessed"] = true
		return {"text": "%s %s" % [answer["text"], end["text"]], "gives": answer["gives"] + end["gives"]}
	var false_: Dictionary = info.get("false_confession", {})
	if verb in ["confront", "bluff", "intimidate"] and state["last"] != "broke" and not false_.is_empty() and state["flags"].has("threatened") \
			and state["pressure"] >= rules["false_confession_pressure"] and not state["flags"].has("confessed") and state["law"] > 0:
		state["flags"]["confessed"] = true
		return {"text": false_["text"], "gives": answer.get("gives", []) + false_["gives"]}
	return answer


## The person's own words always follow the true count. A lower count wins over a higher one.
func _cue(person: String, before: Dictionary) -> String:
	var state: Dictionary = people[person]
	var words: Dictionary = rules["types"][data["people"][person]["type"]]
	if state["law"] <= 0:
		state["lawyer"] = true
		state["lawyer_block"] = block
		return words["lawyer"]
	if state["patience"] <= 0:
		return words["done"]
	var law := dots(state["law"])
	var patience := dots(state["patience"])
	var law_says: bool = law <= words["law"].size() and law < before["law"]
	var patience_says: bool = patience <= words["patience"].size() and patience < before["patience"]
	if law_says and (not patience_says or law <= patience):
		return words["law"][law - 1]
	return words["patience"][patience - 1] if patience_says else ""


## Takes half dots away outside a conversation, but never the last ones.
func _lower(person: String, key: String, by: int, floor_: int) -> void:
	people[person][key] = maxi(mini(floor_, people[person][key]), people[person][key] - by)
	people[person]["was"][key] = dots(people[person][key])


func _ability(by: String) -> String:
	var kind: String = detective(by)["ability"]
	var person: String = talks.get(by, "")
	var problem := ability_problem(by, person)
	if problem != "":
		return problem
	if kind == "sharp_eye":
		var odd: Array = data["sharp_eye"].filter(func(id: String) -> bool: return id in visible_items() and not marked.has(id))
		if odd.is_empty():
			return "nothing stands out"
		flagged["scene"] = [odd[0]]
		used["%s:%s:scene" % [kind, by]] = true
		return ""
	var state: Dictionary = people[person]
	var words := {}
	match kind:
		"reassure":
			state["was"] = {"patience": dots(state["patience"]), "law": dots(state["law"])}
			var most: Dictionary = data["people"][person]
			state["patience"] = mini(most["patience"] * 2, state["patience"] + int(rules["reassure"]["patience"]))
			state["law"] = mini(most["law"] * 2, state["law"] + int(rules["reassure"]["law"]))
			state["flags"].erase("threatened")
			state["pressure"] = 0
			state["last"] = "calmed"
			words = {"said": rules["abilities"][kind]["line"], "text": "%s sits back a little." % card(person)["title"], "ids": []}
		"read":
			var uneasy: Array = data["people"][person]["uneasy"].filter(func(id: String) -> bool: return id in topics())
			if uneasy.is_empty():
				return "nothing yet"
			flagged[person] = uneasy.slice(0, 1)
			words = {"said": "", "text": "%s catches it. Something about this makes them uneasy." % detective(by)["name"], "ids": flagged[person]}
		"good_ear":
			var pair := conflict(person)
			if pair.is_empty():
				return "nothing yet"
			flagged[person] = pair
			words = {"said": "", "text": "%s underlines two lines in the notebook. They don't fit together." % detective(by)["name"], "ids": pair}
	used["%s:%s:%s:%d" % [kind, by, person, block]] = true
	state["log"].append({"by": by, "verb": kind, "card": "", "said": words["said"], "text": words["text"], "gives": words["ids"], "tag": "ability", "cue": "", "block": block, "face": expression(person)})
	return ""


## Something they said, and something known that conflicts with it.
func conflict(person: String) -> Array:
	var known := topics()
	for pair: Array in data["conflicts"]:
		if pair.all(func(id: String) -> bool: return id in known) and pair.any(func(id: String) -> bool: return id in standing(person)):
			return pair
	return []


## Ends an interview. The player decides if this person goes on the witness list.
func _end_talk(person: String, witness: bool) -> String:
	if person not in talks.values() or person in closed:
		return "nobody is talking to them"
	closed.append(person)
	people[person]["witness"] = witness
	court["witnesses"].erase(person)
	if witness:
		court["witnesses"].append(person)
	if phase == "scene":
		for by: String in talks.keys():
			if talks[by] == person:
				talks.erase(by)
	return ""


# --- The Case File ---


## Adds new cards and places. Returns only what is new.
func _gain(ids: Array) -> Array:
	var gained := []
	for id: String in ids:
		if data["places"].has(id):
			if id not in places:
				places.append(id)
				gained.append(id)
		elif id not in case_file:
			case_file.append(id)
			gained.append(id)
	_open_leads(gained)
	return gained


func _open_leads(ids: Array) -> void:
	if released:
		return
	for item: String in data["items"]:
		if leads.has(item):
			continue
		for id: String in ids:
			if id in data["items"][item].get("lead", []):
				leads[item] = id
				break


func _records(id: String) -> String:
	if phase != "desk" or blocks_left() <= 0:
		return "ask from the detectives' desk"
	if id not in case_file or card(id)["kind"] not in ["person", "statement"]:
		return "Records can look up a person, or something somebody said"
	if requested.has(id):
		return "you've already asked"
	if requests_left <= 0:
		return "Records takes two requests a day"
	requests_left -= 1
	requested[id] = true
	var due := (shift() + 1) * 2
	requests.append({"card": id, "due": due if due < rules["blocks"] else NEVER})
	return ""


## Moves one thing to the front. It comes back in the next block.
func _favor(desk: String, id: String) -> String:
	if phase != "desk":
		return "ask from the detectives' desk"
	var problem := favor_problem(desk)
	if problem != "":
		return problem
	for entry: Dictionary in lab if desk == "lab" else requests:
		if entry.get("item", entry.get("card")) == id:
			# It may have been next in line anyway. The player can't know that, so the favor is still spent.
			entry["due"] = mini(entry["due"], block + 1)
			entry["favor"] = true
			favors -= 1
			return ""
	return "it isn't waiting there"


func _stance(id: String, value: String) -> String:
	if id not in case_file or card(id)["kind"] != "statement" or value not in STANCES:
		return "mark a statement"
	stances[id] = value
	return ""


# --- Boards ---


func _new_board() -> Dictionary:
	return {"subject": "", "pins": [], "at": {}}


func _board_new() -> String:
	if boards.size() >= 4:
		return "there's no more room on the wall"
	boards.append(_new_board())
	return ""


## An empty subject is John or Jane Doe.
func _board_subject(index: int, subject: String) -> String:
	if index >= boards.size() or subject != "" and (subject not in case_file or card(subject)["kind"] != "person"):
		return "choose a person"
	if on_board(index, subject):
		return "they're already on this board"
	boards[index]["subject"] = subject
	return ""


func on_board(index: int, id: String) -> bool:
	return id != "" and boards[index]["pins"].any(func(entry: Dictionary) -> bool: return entry["card"] == id or entry["to"] == id)


## What a pinned thing is, for choosing a relationship: person, item or place.
func sort_of(id: String) -> String:
	if id == "subject":
		return "person"
	if data["places"].has(id):
		return "place"
	return "person" if card(id)["kind"] == "person" else "item"


func relations_to(id: String) -> Array:
	var sort := sort_of(id)
	return rules["relations"].keys().filter(func(rel: String) -> bool: return rules["relations"][rel]["to"] == sort)


## "to" is "subject", something already on the board, or a place. The choice stands, right or wrong.
func _pin(index: int, id: String, to: String, rel: String) -> String:
	if index >= boards.size() or phase != "desk":
		return "work on the board at the desk"
	var board: Dictionary = boards[index]
	if id not in case_file or card(id)["kind"] == "topic":
		return "that can't go on the board"
	if id == to or id == board["subject"]:
		return "it can't be tied to itself"
	if to != "subject" and not on_board(index, to) and to not in places:
		return "choose something on the board"
	if rel not in relations_to(to):
		return "that string doesn't go there"
	for entry: Dictionary in board["pins"]:
		if entry["card"] == id and entry["to"] == to:
			entry["rel"] = rel
			return ""
	board["pins"].append({"card": id, "to": to, "rel": rel})
	return ""


func _unpin(index: int, id: String, to: String) -> String:
	if index >= boards.size():
		return "no such board"
	for entry: Dictionary in boards[index]["pins"]:
		if entry["card"] == id and entry["to"] == to:
			boards[index]["pins"].erase(entry)
			_drop_loose(index)
			return ""
	return "it isn't there"


## A string whose other end has been taken off the board goes with it.
func _drop_loose(index: int) -> void:
	var pins: Array = boards[index]["pins"]
	var held := {"subject": true}
	var grew := true
	while grew:
		grew = false
		for entry: Dictionary in pins:
			if (held.has(entry["to"]) or places.has(entry["to"])) and not held.has(entry["card"]):
				held[entry["card"]] = true
				grew = true
	boards[index]["pins"] = pins.filter(func(entry: Dictionary) -> bool: return held.has(entry["card"]))


## Where the player has dragged something, as parts of the board's size.
func _move(index: int, id: String, at: Array) -> String:
	if index >= boards.size():
		return "no such board"
	boards[index]["at"][id] = at
	return ""


# --- The affidavit ---


func _commit(index: int) -> String:
	if phase != "desk" or index >= boards.size():
		return "commit a board at the desk"
	if boards[index]["pins"].is_empty():
		return "there's nothing on that board"
	draft = Affidavit.draft(self, index)
	return ""


func _include(index: int, on: bool) -> String:
	if draft.is_empty() or index >= draft["lines"].size():
		return "no such line"
	draft["lines"][index]["in"] = on
	return ""


## An arrest goes to the State Attorney's Office and a search goes to a judge. A refusal costs one block.
func _submit(kind: String, place: String) -> String:
	if phase != "desk" or draft.is_empty():
		return "commit a board first"
	if kind not in ["arrest", "search"]:
		return "choose where it goes"
	if kind == "search":
		if place not in places or not data["places"][place]["search"]:
			return "choose a place to search"
		if blocks_left() <= 0:
			return "there is no time left to serve it"
		if submitted.any(func(old: Dictionary) -> bool: return old["place"] == place and old["approved"]):
			return "that place has been searched"
	var locked := draft.duplicate(true)
	var verdict := Affidavit.judge(self, locked, kind, place)
	var entry := {"kind": kind, "place": place, "block": block, "draft": locked, "approved": verdict["approved"], "words": verdict["words"], "strength": verdict["strength"]}
	submitted.append(entry)
	for line_: Dictionary in verdict["overstated"]:
		court["overstated"].append(line_.merged({"block": block}))
	for id: String in Affidavit.left_out(self, locked):
		if id not in court["left_out"]:
			court["left_out"].append(id)
	draft = {}
	if kind == "arrest" and verdict["approved"]:
		_finish(locked["subject"])
	elif kind == "search" and verdict["approved"]:
		_serve(place, verdict["words"])
	elif blocks_left() <= 0:
		_finish("")
	else:
		_next_block()
		news.push_front({"title": "The %s: no" % ("State Attorney's Office" if kind == "arrest" else "judge"), "text": "\n".join(verdict["words"]), "gives": []})
	return ""


## Serving a warrant takes the block. Somebody who knew what the police had may have cleaned up first.
func _serve(place: String, words: Array) -> void:
	var info: Dictionary = data["searches"][place]
	var owner: String = data["place_of"][place]
	var knew: bool = warned.has(owner) and warned[owner] < block and info.has("finds_warned")
	var gained := _gain(info["finds_warned"] if knew else info["finds"])
	court["searches"].append({"place": place, "block": block, "finds": gained, "warned": knew})
	_next_block()
	news.push_front({"title": "Warrant served: %s" % data["places"][place]["name"], "text": "%s %s" % ["\n".join(words), info["text_warned"] if knew else info["text"]], "gives": gained})


func _close() -> String:
	if phase != "desk":
		return "not now"
	_finish("")
	return ""


func _finish(subject: String) -> void:
	phase = "over"
	ending = {"arrested": subject, "block": block}


## What was left behind when the scene was released.
func missed() -> Array:
	return data["items"].keys().filter(func(id: String) -> bool: return not marked.has(id))


## What a campaign and the trial would keep. The truth is kept apart, in its own file.
func record() -> Dictionary:
	var last: Dictionary = submitted.back() if not submitted.is_empty() else {}
	return {"case": setup["case"], "title": data["title"], "date": data["date"], "detectives": setup["detectives"], "seed": setup["seed"],
		"arrested": ending.get("arrested", ""), "strength": last.get("strength", "") if ending.get("arrested", "") != "" else "",
		"affidavits": submitted.duplicate(true), "court": court.duplicate(true), "stances": stances.duplicate(),
		"marked": marked.keys(), "results": results.keys(), "missed": missed(), "case_file": case_file.duplicate(), "favors": favors_after(), "opened": false,
		"first_words": first_words.duplicate(true), "told": told.duplicate(true), "replaced": replaced.duplicate()}


## Small, careful loads earn a favor for the next case. Flooding the lab costs one.
func favors_after() -> int:
	if marked.size() > rules["lab"]["flood"]:
		return maxi(0, favors - 1)
	return favors + (1 if marked.size() > 0 and marked.size() <= 2 * int(rules["lab"]["group"]) else 0)
