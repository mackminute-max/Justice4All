extends RefCounted
## An investigation without dice. The same question always gets the same answer.
## The Case File is a list of card ids. "Card" is the word for one entry in the data. The player never sees it.
## Everything goes through dispatch(), and a save is the setup plus the list of commands.

const Catalog := preload("res://src/io/catalog.gd")
const Trial := preload("res://src/inquiry/trial.gd")

const REQUESTS_PER_SHIFT := 2
const BAD_CONFRONT_COST := 2
const LAWYER_AFTER := 2  # bad confrontations
const CALM_PATIENCE := 3
const QUESTIONS_PER_REVIEW := 3
const STRONG := {"window": 4, "car": 2, "clears": 2}
## The six pictures every person has. They show a mood, never guilt, and nothing in the rules reads them.
const EXPRESSIONS := ["calm", "nervous", "angry", "upset", "guarded", "broken"]

const TECHNIQUES := {
	"calm": {"name": "Slow it down", "text": "Put someone at ease. Their patience comes back.", "at": "person"},
	"silence": {"name": "Say nothing", "text": "Let the quiet work. They fill it with something.", "at": "person"},
	"readback": {"name": "Read it back", "text": "Go through what they've said and ask how they know. It costs no patience.", "at": "person"},
	"look": {"name": "Look again", "text": "Go over this place inch by inch.", "at": "place"},
	"street": {"name": "Work the street", "text": "Ask the people around this place who never get asked.", "at": "place"},
	"favor": {"name": "Call in a favor", "text": "Everything you've sent to the lab and Records comes back now.", "at": "office"},
}
const DETECTIVES := {
	"cruz": {"name": "Elena Cruz", "techniques": ["calm", "silence"], "eye": "Reads people."},
	"bell": {"name": "Jo Bell", "techniques": ["readback", "silence"], "eye": "Notices routines and routes."},
	"price": {"name": "Martin Price", "techniques": ["look", "readback"], "eye": "Notices physical traces."},
	"vega": {"name": "Luis Vega", "techniques": ["street", "calm"], "eye": "Knows the back ways."},
	"foster": {"name": "Diane Foster", "techniques": ["favor", "look"], "eye": "Notices paperwork."},
}

var setup: Dictionary
var data: Dictionary
var commands: Array[Dictionary] = []
var phase := "office"  # office, visit, court, debrief
var shift := 1
var case_file: Array[String] = []  # everything the player can prove or ask about, oldest first
var numbers := {}  # evidence -> its number on the marker, in the Case File and in court
var found_at := {}  # card -> place
var places: Array[String] = []
var available: Array = []  # detectives who haven't gone out this shift
var visit := {}  # {detective, place}
var techniques := {}  # detective -> techniques still unused
var pending: Array[Dictionary] = []  # {desk, card, due}
var requests_left := REQUESTS_PER_SHIFT
var requested := {}  # "desk:card" -> true
var people := {}  # person -> {patience, played, shown, broken, bad, lawyer, talked_shift, hand_size}
var transcript: Array[Dictionary] = []  # this visit
var news: Array[Dictionary] = []  # reports since the last shift: {title, text, gives}
var board := {"who": "", "window": [], "car": [], "others": []}
var review: Array[String] = []
var opinion := ""  # how strong the file looked when she read it
var reviewed_shift := 0
var warrant_shift := 0
var searched := {}
var warrant_grounds := {}  # place -> the cards the judge signed on
var returned := {}  # the last arrest the prosecutor sent back: {board, words, reasons}
var trial: Trial  # after an arrest
var used_places := {}  # "technique:place" -> true
var visited := {}
var ending := {}
var stats := {"plays": 0, "useful": 0, "bad": 0, "visits": 0}


func _init(run_setup: Dictionary) -> void:
	setup = run_setup.duplicate(true)
	data = Catalog.load_json("res://data/inquiry/%s.json" % setup["case"])
	for id: String in setup["detectives"]:
		techniques[id] = DETECTIVES[id]["techniques"].duplicate()
	available = setup["detectives"].duplicate()
	case_file.assign(data["start_cards"])
	places.assign(data["start_places"])
	news = [{"title": data["title"], "text": data["briefing"], "gives": []}]


## The day of the crime, as YYYY-MM-DD. Some law depends on it.
func date() -> String:
	return setup.get("date", data["date"])


static func restore(saved: Dictionary) -> RefCounted:
	var game: RefCounted = load("res://src/inquiry/inquiry.gd").new(saved["setup"])
	for command: Dictionary in saved["commands"]:
		if game.dispatch(command) != "":
			return null
	return game


func to_save() -> Dictionary:
	return {"setup": setup, "commands": commands}


## Applies a command. Returns a reason and changes nothing if the rules refuse it.
func dispatch(command: Dictionary) -> String:
	var error := _apply(command)
	if error == "":
		commands.append(command.duplicate(true))
	return error


func _apply(command: Dictionary) -> String:
	if phase == "debrief":
		return "the case is closed"
	if phase == "court":
		var problem := trial.dispatch(command)
		if trial.stage == "over":
			_finish("court")
		return problem
	match command["type"]:
		"visit":
			return _visit(command["detective"], command["place"])
		"ask", "pin":
			return _talk(command["type"], command["person"], command["card"])
		"confront":
			return _confront(command["person"], command["statement"], command["card"])
		"technique":
			return _technique(command["detective"], command["technique"], command.get("person", ""))
		"mark":
			return _mark(command["prop"])
		"leave":
			return _leave()
		"request":
			return _request(command["desk"], command["card"])
		"warrant":
			return _warrant(command["place"], command["cards"])
		"board":
			return _board(command["slot"], command["value"])
		"review":
			return _review()
		"end_shift":
			return _end_shift()
		"arrest":
			return _arrest()
		"close":
			if phase != "office":
				return "finish the visit first"
			_finish("none")
			return ""
	return "unknown command"


# --- What the player can see ---


func card(id: String) -> Dictionary:
	return data["cards"][id]


func shift_name() -> String:
	return data["shifts"][shift - 1]


func shifts_left() -> int:
	return data["shifts"].size() - shift


func is_open(place: String) -> bool:
	return shift <= int(data["places"][place].get("last_shift", 99))


## People at the current place, after arriving.
func present() -> Array:
	return data["places"][visit["place"]]["people"] if phase == "visit" else []


func is_done(person: String) -> bool:
	return people[person]["patience"] <= 0 or people[person]["lawyer"]


## Statements this person has made and still stands by.
func standing_statements(person: String) -> Array:
	return case_file.filter(func(id: String) -> bool:
		return card(id).get("by", "") == person and id not in people[person]["broken"])


## Playing evidence or someone's statement shows them what you have.
func reveals(person: String, id: String) -> bool:
	return card(id)["kind"] in ["evidence", "statement"] and card(id).get("by", "") != person


func check_talk(verb: String, person: String, id: String) -> String:
	var problem := _check_person(person)
	if problem != "":
		return problem
	if id not in case_file:
		return "it isn't in the Case File"
	if id == person:
		return "that's who you're talking to"
	var own: bool = card(id).get("by", "") == person
	if own and verb == "ask":
		return "they already said it. Pin it down to ask how they know"
	if verb == "pin" and not own and card(id)["kind"] in ["evidence", "statement"]:
		return "pin down a subject or one of their own statements"
	if "%s:%s" % [verb, id] in people[person]["played"]:
		return "you've asked them that. The answer won't change"
	return ""


func check_confront(person: String, statement: String, id: String) -> String:
	var problem := _check_person(person)
	if problem != "":
		return problem
	if statement not in standing_statements(person):
		return "choose something they told you"
	if id not in case_file or not reveals(person, id):
		return "choose evidence or someone else's statement"
	if "confront:%s:%s" % [statement, id] in people[person]["played"]:
		return "you've tried that. The answer won't change"
	return ""


func _check_person(person: String) -> String:
	if person not in present():
		return "they aren't here"
	if people[person]["lawyer"]:
		return "they've asked for a lawyer"
	if people[person]["patience"] <= 0:
		return "they're done talking for now"
	return ""


## What the detective says when the card is played.
func line(verb: String, person: String, id: String) -> String:
	var info := card(id)
	match info["kind"]:
		"topic":
			return info[verb]
		"person":
			return ("What can you tell me about %s?" if verb == "ask" else "When did you last see %s, and where?") % info["title"]
		"statement":
			if info["by"] == person:
				return "You told me: %s How do you know that?" % info["text"]
			return "%s told me: %s What do you say to that?" % [card(info["by"])["title"], info["text"]]
	return "Take a look at this. %s" % info["title"]


## Which of the six pictures to show. The same rules apply to everyone, so it says nothing about guilt.
func expression(person: String) -> String:
	var info: Dictionary = data["people"].get(person, {"mood": "calm", "pressed": "guarded"})
	if not people.has(person):
		return info["mood"]
	var state: Dictionary = people[person]
	if state["lawyer"]:
		return "guarded"
	match state["last"]:
		"broke":
			return "broken" if state["broken"].size() > 1 else "upset"
		"bad":
			return info["pressed"]
		"calmed":
			return "calm"
	return info["pressed"] if state["patience"] <= 1 else info["mood"]


func can_request(desk: String, id: String) -> String:
	if requests_left <= 0:
		return "no requests left this shift"
	if id not in case_file:
		return "it isn't in the Case File"
	if requested.has("%s:%s" % [desk, id]):
		return "you've already sent that"
	if desk == "lab" and card(id)["kind"] != "evidence":
		return "the lab needs a physical thing"
	return ""


func review_ready() -> bool:
	return reviewed_shift != shift


func warrant_ready() -> bool:
	return warrant_shift != shift


## Known places that a judge can be asked about.
func search_targets() -> Array:
	return data["warrants"].keys().filter(func(id: String) -> bool: return id in places and not searched.has(id))


func technique_problem(detective: String, technique: String, person := "") -> String:
	if technique not in techniques.get(detective, []):
		return "already used"
	var at: String = TECHNIQUES[technique]["at"]
	if at == "office":
		if phase != "office":
			return "use this from the squad room"
		return "" if not pending.is_empty() else "nothing is out at the lab or Records"
	if phase != "visit" or visit["detective"] != detective:
		return "they aren't out on a visit"
	if at == "place":
		return "you've already done that here" if used_places.has("%s:%s" % [technique, visit["place"]]) else ""
	if person == "" or person not in present():
		return "choose someone here"
	if people[person]["lawyer"]:
		return "they've asked for a lawyer"
	if technique == "silence" and "silence" in people[person]["played"]:
		return "you've already tried that on them"
	if technique == "readback" and _unproved(person).is_empty():
		return "they haven't told you anything you can read back"
	return ""


# --- Visits ---


func _visit(detective: String, place: String) -> String:
	if phase != "office":
		return "finish the current visit first"
	if detective not in available:
		return "they've already been out this shift"
	if place not in places or not is_open(place):
		return "you can't go there"
	var info: Dictionary = data["places"][place]
	available.erase(detective)
	phase = "visit"
	visit = {"detective": detective, "place": place}
	visited[place] = true
	stats["visits"] += 1
	transcript = []
	for person: String in info["people"]:
		_meet(person)
	var in_picture: Array = info["room"]["props"].map(func(prop: Dictionary) -> String: return prop["card"])
	_log("", info["text"], _gain(info["finds"].filter(func(id: String) -> bool: return id not in in_picture)))
	var seen: Array = info["eye"].get(detective, [])
	if seen.any(func(id: String) -> bool: return id not in case_file):
		_log(DETECTIVES[detective]["name"], info["eye_text"], _gain(seen))
	return ""


## Things in the room at the moment. The detective hasn't noticed the hidden ones yet.
func props(place: String) -> Array:
	return data["places"][place]["room"]["props"].filter(func(prop: Dictionary) -> bool:
		if prop["card"] in case_file:
			return true
		return not prop.get("hidden", false) and not (prop.get("swept", false) and is_released(place)))


## After this, anything that wasn't marked may be gone.
func is_released(place: String) -> bool:
	return shift > int(data["places"][place]["room"].get("released", 99))


## Marks a thing in the room as evidence. The game never says whether it was worth marking.
func _mark(id: String) -> String:
	if phase != "visit":
		return "you aren't on a visit"
	for prop: Dictionary in props(visit["place"]):
		if prop["id"] == id:
			if prop["card"] in case_file:
				return "it's already marked"
			_log(prop["name"], card(prop["card"])["text"], _gain([prop["card"]]))
			return ""
	return "you don't see that here"


## A person who ran out of patience will talk again in a later shift, if there is something new to talk about.
func _meet(person: String) -> void:
	var info: Dictionary = data["people"][person]
	if not people.has(person):
		people[person] = {"patience": info["patience"], "played": [], "shown": [], "broken": [], "bad": 0,
				"lawyer": false, "shift": shift, "cards": 0, "last": ""}
	elif people[person]["shift"] != shift and case_file.size() > people[person]["cards"]:
		people[person]["patience"] = maxi(people[person]["patience"], info["back"])
	people[person]["shift"] = shift


func _leave() -> String:
	if phase != "visit":
		return "you aren't on a visit"
	for person: String in present():
		people[person]["cards"] = case_file.size()
	phase = "office"
	visit = {}
	return ""


func _talk(verb: String, person: String, id: String) -> String:
	var problem := check_talk(verb, person, id)
	if problem != "":
		return problem
	var said := line(verb, person, id)
	var state: Dictionary = people[person]
	state["played"].append("%s:%s" % [verb, id])
	state["patience"] -= 1
	state["last"] = ""
	var answer := _answer(person, id, verb)
	if reveals(person, id):
		state["shown"].append(id)
	_reply(person, said, answer)
	return ""


func _confront(person: String, statement: String, id: String) -> String:
	var problem := check_confront(person, statement, id)
	if problem != "":
		return problem
	var state: Dictionary = people[person]
	var said := "You told me: %s Then explain this. %s" % [card(statement)["text"], card(id)["title"]]
	state["played"].append("confront:%s:%s" % [statement, id])
	state["shown"].append(id)
	var info: Dictionary = data["people"][person]
	var weak: Dictionary = info["breaks"].get(statement, {})
	if id in weak.get("cards", []):
		state["broken"].append(statement)
		state["last"] = "broke"
		_reply(person, said, weak, "Their story breaks")
		return ""
	stats["bad"] += 1
	state["bad"] += 1
	state["last"] = "bad"
	state["patience"] = maxi(0, state["patience"] - BAD_CONFRONT_COST)
	var tag := "That doesn't contradict them, and now they know you have it"
	if info.get("lawyer", false) and state["bad"] >= LAWYER_AFTER:
		state["lawyer"] = true
		tag = "They ask for a lawyer. You won't get another word"
	_reply(person, said, {"text": info["misc"]["bad"], "gives": []}, tag)
	return ""


func _answer(person: String, id: String, verb: String) -> Dictionary:
	var info: Dictionary = data["people"][person]
	var found: Variant = info["answers"].get(id, {}).get(verb)
	if found is Array:
		for option: Dictionary in found:
			if _applies(option.get("when", {}), person):
				return option
	elif found != null:
		return found
	var kind: String = card(id)["kind"]
	if verb == "pin":
		kind = "stand" if card(id).get("by", "") == person else "pin"
	return {"text": info["misc"][kind], "gives": []}


func _applies(when: Dictionary, person: String) -> bool:
	if when.has("shown"):
		return when["shown"].any(func(id: String) -> bool: return id in people[person]["shown"])
	if when.has("has"):
		return when["has"].any(func(id: String) -> bool: return id in case_file)
	return true


func _reply(person: String, said: String, answer: Dictionary, tag := "") -> void:
	stats["plays"] += 1
	var gained := _gain(answer["gives"])
	if not gained.is_empty():
		stats["useful"] += 1
	transcript.append({"who": person, "face": expression(person), "said": said, "text": answer["text"], "gives": gained, "tag": tag})


func _log(title: String, text: String, gained: Array) -> void:
	transcript.append({"who": "", "face": "", "said": title, "text": text, "gives": gained, "tag": ""})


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
			if phase == "visit":
				found_at[id] = visit["place"]
			if card(id)["kind"] == "evidence":
				numbers[id] = numbers.size() + 1
	return gained


# --- Techniques ---


func _technique(detective: String, technique: String, person: String) -> String:
	var problem := technique_problem(detective, technique, person)
	if problem != "":
		return problem
	techniques[detective].erase(technique)
	var label: String = TECHNIQUES[technique]["name"]
	match technique:
		"calm":
			people[person]["patience"] += CALM_PATIENCE
			people[person]["last"] = "calmed"
			_log(label, "You put your notebook away and take a seat. %s breathes out." % card(person)["title"], [])
		"silence":
			var extra: Dictionary = data["people"][person]["silence"]
			people[person]["played"].append("silence")
			_log(label, extra["text"], _gain(extra["gives"]))
		"readback":
			for id: String in _unproved(person):
				people[person]["played"].append("pin:" + id)
				_reply(person, line("pin", person, id), _answer(person, id, "pin"))
		"favor":
			_deliver(true)
		_:
			used_places["%s:%s" % [technique, visit["place"]]] = true
			var found: Dictionary = data["places"][visit["place"]][technique]
			_log(label, found["text"], _gain(found["gives"]))
	return ""


func _unproved(person: String) -> Array:
	return standing_statements(person).filter(func(id: String) -> bool: return "pin:" + id not in people[person]["played"])


# --- The squad room ---


func _request(desk: String, id: String) -> String:
	if phase != "office":
		return "send requests from the squad room"
	var problem := can_request(desk, id)
	if problem != "":
		return problem
	requests_left -= 1
	requested["%s:%s" % [desk, id]] = true
	var known: Dictionary = data["requests"][desk]["cards"].get(id, {})
	pending.append({"desk": desk, "card": id, "due": shift + int(known.get("wait", 1))})
	return ""


func _deliver(all := false) -> void:
	var waiting: Array[Dictionary] = []
	for request: Dictionary in pending:
		if not all and request["due"] > shift:
			waiting.append(request)
			continue
		var desk: Dictionary = data["requests"][request["desk"]]
		var gives: Array = desk["cards"].get(request["card"], {"gives": []})["gives"]
		var gained := _gain(gives)
		var text := " ".join(gives.filter(func(id: String) -> bool: return data["cards"].has(id) and card(id)["kind"] == "evidence").map(func(id: String) -> String: return card(id)["text"]))
		if text == "":
			text = desk["none"] if gives.is_empty() else "You have an address."
		news.append({"title": "%s: %s" % ["Lab" if request["desk"] == "lab" else "Records", card(request["card"])["title"]], "text": text, "gives": gained})
	pending = waiting


func _warrant(place: String, cards: Array) -> String:
	if phase != "office":
		return "see a judge from the squad room"
	if not warrant_ready():
		return "the judge has heard you once this shift"
	if place not in search_targets():
		return "nowhere to search"
	if cards.is_empty() or cards.size() > 3 or not cards.all(func(id: String) -> bool: return id in case_file):
		return "bring one to three things"
	warrant_shift = shift
	var info: Dictionary = data["warrants"][place]
	var shown := {}
	for id: String in cards:
		if id in info["grounds"]:
			shown[id] = true
	if cards.any(func(id: String) -> bool: return id in info["refused_by"]):
		news.append({"title": "Warrant refused", "text": "\"This says he was somewhere else,\" the judge says, and hands it back.", "gives": []})
	elif shown.size() < info["needs"]:
		news.append({"title": "Warrant refused", "text": "\"You want me to open somebody's door,\" the judge says. \"Bring me two things that connect that place or the person in it to the robbery.\"", "gives": []})
	else:
		searched[place] = true
		warrant_grounds[place] = cards.duplicate()
		news.append({"title": "Warrant signed: %s" % info["name"], "text": info["text"], "gives": _gain(info["gives"])})
	return ""


func _end_shift() -> String:
	if phase != "office":
		return "finish the visit first"
	if shifts_left() == 0:
		return "there is no time left"
	shift += 1
	available = setup["detectives"].duplicate()
	requests_left = REQUESTS_PER_SHIFT
	news = []
	for id: String in places:
		if int(data["places"][id].get("last_shift", 99)) == shift - 1:
			news.append({"title": data["places"][id]["name"], "text": data["places"][id]["gone_text"], "gives": []})
		elif int(data["places"][id]["room"].get("released", 99)) == shift - 1:
			news.append({"title": data["places"][id]["name"], "text": data["places"][id]["room"]["released_text"], "gives": []})
	_deliver()
	return ""


# --- The theory ---


func _board(slot: String, value: Variant) -> String:
	if phase != "office":
		return "go back to the squad room"
	if slot == "who":
		if value != "" and (value not in case_file or card(value)["kind"] != "person"):
			return "choose a person"
		board["who"] = value
	elif not data["board"].has(slot):
		return "unknown part of the board"
	else:
		var cards: Array = value
		if cards.size() > data["board"][slot]["size"] or not cards.all(func(id: String) -> bool:
				return id in case_file and cards.count(id) == 1 and card(id)["kind"] in ["evidence", "statement"]):
			return "that doesn't fit there"
		board[slot] = cards.duplicate()
	return ""


## The prosecutor asks what a jury would ask. She never says whether the theory is right.
func _review() -> String:
	if phase != "office":
		return "go back to the squad room"
	if not review_ready():
		return "she has read it once this shift"
	if board["who"] == "":
		return "name someone first"
	reviewed_shift = shift
	review = _questions()
	opinion = standing()
	return ""


func _questions() -> Array[String]:
	var raised: Array[String] = []
	var who: String = board["who"]
	for slot: String in ["window", "car"]:
		if board[slot].is_empty():
			raised.append(data["board"][slot]["empty"])
		elif strength(slot) < STRONG[slot]:
			raised.append(data["board"][slot]["weak"])
	for id: String in board["window"] + board["car"]:
		if data["doubts"].has(id):
			var doubt: Dictionary = data["doubts"][id]
			var known: bool = doubt["until"].any(func(other: String) -> bool: return other in case_file)
			raised.append(doubt["after"] if known else doubt["text"])
	for other: String in open_rivals():
		raised.append(data["other_question"][other])
	if data["who_question"].has(who) and not data["who_answers"][who].any(func(id: String) -> bool: return id in board["window"] + board["car"] + board["others"]):
		raised.append(data["who_question"][who])
	var asked: Array[String] = []
	for question in raised:
		if question != "" and question not in asked and asked.size() < QUESTIONS_PER_REVIEW:
			asked.append(question)
	return asked


func strength(slot: String) -> int:
	var worth: Dictionary = data["support"].get(board["who"], {}).get(slot, {})
	var total := 0
	for id: String in board[slot]:
		total += int(worth.get(id, 0))
	return total


## Other people your own file points at whom the board doesn't rule out.
func open_rivals() -> Array:
	return data["suspects"].filter(func(id: String) -> bool:
		if id == board["who"] or not data["raises"][id].any(func(raised: String) -> bool: return raised in case_file):
			return false
		var total := 0
		for pinned: String in board["others"]:
			total += int(data["clears"][id].get(pinned, 0))
		return total < STRONG["clears"])


## How strong the file looks, in one of four words. It reads the file, never the truth.
func standing() -> String:
	var window := strength("window")
	var car := strength("car")
	if window + car == 0:
		return "none"
	if window < data["arrest"]["window"] or car < data["arrest"]["car"]:
		return "short"
	return "solid" if window >= STRONG["window"] and car >= STRONG["car"] and open_rivals().is_empty() else "enough"


## An arrest needs a file that meets the standard, not an airtight one. A file that falls short comes back.
func _arrest() -> String:
	if phase != "office":
		return "finish the visit first"
	if board["who"] == "":
		return "name someone first"
	if returned.get("board", {}) == board:
		return "she's already sent that file back. Bring her something new"
	if standing() in ["none", "short"]:
		returned = {"board": board.duplicate(true), "words": data["arrest"]["words"][standing()], "reasons": _questions()}
		return ""
	phase = "court"
	trial = Trial.new({"setup": setup, "defendant": board["who"], "date": date(), "cards": data["cards"], "case_file": case_file.duplicate(),
		"people": people, "grounds": warrant_grounds, "numbers": numbers.duplicate()})
	return ""


func _finish(result: String) -> void:
	phase = "debrief"
	ending = {"result": result}


## What a campaign would keep about this case. The truth goes in the same record and stays out of the ending.
func record() -> Dictionary:
	var truth: Dictionary = data["truth"]
	# Each entry lists cards that show the same thing. Any one of them counts as finding it.
	var missed: Array = truth["key_cards"].filter(func(same: Array) -> bool:
		return not same.any(func(id: String) -> bool: return id in case_file))
	var out := {"case": setup["case"], "title": data["title"], "date": date(), "arrested": "", "charge": "", "outcome": "none", "votes": [],
		"arrests": 0, "convictions": 0, "department": data["units"]["department"], "office": data["units"]["office"],
		"proved": [], "lost": [], "marked": numbers.keys(), "case_file": case_file.duplicate(),
		"truth": {"culprit": truth["culprit"], "missed": missed.map(func(same: Array) -> String: return same[0])}}
	if trial != null:
		out.merge(trial.record(), true)
	return out
