extends RefCounted
## The investigation from the report to the State Attorney. There are no dice: the same choices always give the same result.
## Everything goes through dispatch(), and a save is the setup plus the list of commands.
## The words, people and clues are in data/investigation. Nothing here knows which case it is.
## Patience and the lawyer threshold are kept in half dots, so a question can cost less than a dot.

const Affidavit := preload("res://src/investigation/affidavit.gd")
const Catalog := preload("res://src/io/catalog.gd")
const Events := preload("res://src/investigation/events.gd")
const Exchanges := preload("res://src/investigation/exchanges.gd")
const Forensics := preload("res://src/investigation/forensics.gd")

const VERBS := ["ask", "pin", "confront", "bluff", "intimidate", "small"]
const STANCES := ["", "believed", "doubted", "contradicted"]
const ROLES := ["canvass", "search"]

var setup: Dictionary  # {case, detectives, seed, version}. The version is which telling of the case this is. Only load_case() looks at it.
var data: Dictionary
var rules: Dictionary
var commands: Array[Dictionary] = []

var phase := "briefing"  # briefing, scene, desk, talk, warrant, over. "warrant" is one partner holding a place while the other is at the office.
var block := 0  # index into data["times"]. The last one is the evening after the final block.
var until := 0  # the block in which the time runs out. An arrest moves it to the first appearance, two half days after the booking.
var roles := {}  # detective -> canvass or search
var case_file: Array[String] = []
var places: Array[String] = []
var inventoried: Array[String] = []  # rooms somebody has made a list of
var looked: Array[String] = []  # items somebody has examined, in order. Each one is photographed for the Case File.
var marked := {}  # item -> its number, in the order the markers were put down
var rush := {}  # one optional lab slip held until the first scene is released
var released := false  # the first scene
var site := ""  # the place being searched
var finished: Array[String] = []  # places that were searched later and left again
var cleaned: Array[String] = []  # places whose owner had time to clean up first
var phoning := false  # the conversation is on the telephone
var calls_left := 0
var consents := {}  # place -> who said the detectives may look around
var press := ""  # what the District told the newspaper, once it has called
var lab: Array[Dictionary] = []  # {item, test, with, due}. The player is never shown when.
var reports := {}  # item -> [{test, with, block, text}]
var results := {}  # item -> block in which the lab settled what it means
var lifts := {}  # item -> whose prints are on it. The player only learns that from a comparison.
var cards := {}  # person -> {how, due}: whose fingerprints are on file
var matches := {}  # item -> {person: block}
var requests: Array[Dictionary] = []  # {card, due}
var requested := {}
var requests_left := 0
var favors := 0
var subpoenas_left := 0
var asked := {}  # "subpoena:dutton:bank", "files:denny" and so on -> true. Nobody answers the same question twice.
var pictured: Array[String] = []  # people a photo lineup has been built for
var booked := -1  # the half day the polygraph examiner is coming
var testing := ""  # who is on the polygraph now
var answer := {}  # {title, text, gives}: what the last desk request brought back straight away
var people := {}  # person -> see _meet()
var talks := {}  # detective -> person, this block
var closed: Array = []  # people whose conversation is over for this block
var custody := false
var station := false  # the conversation is in the interview room, with somebody who came in without being arrested
var coming := {}  # person -> {by, how, block}: who has said they'll come in, and when they said it. It holds through the next half day.
var leaned := {}  # person -> how much being pressured to come in will weigh on them the next time they sit down
var turned_down := {}  # "person:how" -> how often they've given that answer, so nobody says no the same way twice
var _replaying := false  # a save is being opened. Older ones brought people in without asking.
var used := {}  # "ability:detective:person" or "ability:detective:scene" -> true
var stances := {}  # statement -> believed, doubted or contradicted
var flags := {}  # card -> yes, no or witness: the player's own notes. No rule reads them.
var boards: Array[Dictionary] = []  # {subject, pins: [{card, to, rel}], places: {card: [x, y]}}
var draft := {}  # the affidavit: {board, subject, lines: [{card, to, rel, in}], wants: {thing: the card behind it}}
var news: Array[Dictionary] = []  # {title, text, gives}
var events: Array = []  # what else the county has going on, and when. See events.gd
var flagged := {}  # what an ability pointed at this block: {person or "scene": [ids]}
var warned := {}  # person -> block in which they learned what the police have
var arrest := {}  # {person, block, when, how, strength, free, prints}, once somebody has been booked. "strength" is what there was when they put the cuffs on, "free" the first half day after the booking, and "prints" whether that booking is why the lab has theirs.
var released_from: Array[Dictionary] = []  # arrests that ended with a judge letting somebody go: {..., released}
var hearings: Array[Dictionary] = []  # first appearances: {person, block, held}
var apb := ""  # who every patrol car is looking for
var refusals := {}  # place -> {person, block}: who said the detectives may not look around, and when
var securing := ""  # the place one partner is holding while the other sees the judge
var warrants := {}  # place -> what the judge lets them look for
var filings: Array[Dictionary] = []  # applications a judge is reading: {place, due, entry}
var denied := {}  # place -> how much was known when a judge said no
var spoken: Array[String] = []  # people who had nothing more to say by the time a search began
var radioed := false  # the one call from the car
var by_radio := false  # that call is being made now
var submitted: Array[Dictionary] = []  # locked copies: {kind, place, block, draft, approved, words, wants, struck}
var court := {"witnesses": [], "threats": [], "bluffs": [], "overstated": [], "left_out": [], "searches": [], "custody": [], "voluntary": [], "lineups": [], "polygraph": [], "said": []}
var ending := {}
var first_words := {}  # statement -> {by, block, verb, asked, shown}: who asked, when, and what this person had been shown or told by then
var told := {}  # person -> [{card, by, block, claimed}], in the order the detectives brought things up
var turns := {}  # which of a detective's ways of saying something comes next
var _way_of := ""  # the one about to be said
var replaced := {}  # statement -> the statement that took its place, when somebody changed their story
var _filed := {}  # a finished investigation kept as it was filed, for trying the courtroom by itself


func _init(run_setup: Dictionary) -> void:
	setup = run_setup.duplicate(true)
	data = load_case(setup["case"], setup.get("version", ""))
	rules = Catalog.load_json("res://data/investigation/rules.json")
	site = data["scene"]["place"]
	until = rules["blocks"]
	calls_left = rules["calls"]
	favors = rules["favors"]
	requests_left = rules["records_per_shift"]
	subpoenas_left = rules["subpoenas_per_block"]
	case_file.assign(data["start"])
	# For testing one interview by itself: what the detectives already have to ask about.
	for id: String in setup.get("known", []):
		if id not in case_file:
			case_file.append(id)
	for id: String in data["places"]:
		if data["places"][id].get("known", false):
			places.append(id)
	boards = [_new_board()]
	events = Events.plan(setup)


const UNWRITTEN_OPINIONS := {"lawyer": "\"They asked for a lawyer. That's the end of them talking to us.\"",
	"lost": "\"They ran out of patience with us. We won't get any more out of them today.\""}

static var _loaded := {}  # "case:version" -> its data. Every game reads the same copy, and nothing in play ever writes to it.


static func load_case(id: String, version := "") -> Dictionary:
	var name_ := "%s:%s" % [id, version]
	if not _loaded.has(name_):
		_loaded[name_] = _read_case(id, version)
	return _loaded[name_]


static func _read_case(id: String, version: String) -> Dictionary:
	var loaded: Dictionary = Catalog.load_json("res://data/investigation/%s.json" % id)
	var change: Dictionary = Catalog.load_json("res://data/investigation/%s_%s.json" % [id, version]) if version != "" else {}
	overlay(loaded, change.get("case", {}))
	# Items, warrant finds and cards share one set of ids.
	for item: String in loaded["items"]:
		loaded["cards"][item] = {"kind": "evidence", "title": loaded["items"][item]["title"], "text": loaded["items"][item]["text"]}
	for person: String in loaded["people"]:
		if loaded["people"][person].has("interview"):
			loaded["people"][person].merge(Catalog.load_json("res://data/investigation/interviews/%s.json" % loaded["people"][person]["interview"]), true)
			overlay(loaded["people"][person], change.get("interviews", {}).get(person, {}))
	# A photo lineup for anybody Records has a picture of, and a chart for anybody the examiner can test.
	for person: String in loaded["people"]:
		if loaded["people"][person].get("minor", false):
			continue
		var name_: String = loaded["cards"][person]["title"]
		loaded["cards"]["lineup_" + person] = {"kind": "evidence", "lineup": person, "no_court": true, "title": "Photo lineup: %s" % name_,
			"text": "Six photographs on a card. One of them is %s, and the other five are not." % name_}
	for person: String in loaded.get("polygraph", {}):
		loaded["cards"]["poly_" + person] = {"kind": "record", "no_court": true, "title": "Polygraph: %s" % loaded["cards"][person]["title"],
			"text": loaded["polygraph"][person].get("text", "")}
	for item: String in loaded["finds"]:
		loaded["cards"][item] = {"kind": "evidence", "title": loaded["finds"][item]["title"], "text": loaded["finds"][item]["text"], "find": true}
	return loaded


## Lays a different telling of the case over the first one. Dictionaries are merged, and anything else replaces what was there. null takes it away.
static func overlay(under: Dictionary, over: Dictionary) -> void:
	for key: String in over:
		if over[key] == null:
			under.erase(key)
		elif over[key] is Dictionary and under.get(key) is Dictionary:
			overlay(under[key], over[key])
		else:
			under[key] = over[key]


static func restore(saved: Dictionary) -> RefCounted:
	var game: RefCounted = load("res://src/investigation/investigation.gd").new(saved["setup"])
	if saved.has("filed"):
		game._open_filed(saved["filed"])
	game._replaying = true
	for command: Dictionary in saved["commands"]:
		if game.dispatch(command) != "":
			return null
	game._replaying = false
	return game


func _open_filed(filed: Dictionary) -> void:
	_filed = filed.duplicate(true)
	for key: String in filed:
		if get(key) is Array:
			(get(key) as Array).assign(filed[key].duplicate(true))
		else:
			set(key, filed[key].duplicate(true) if filed[key] is Dictionary else filed[key])


func to_save() -> Dictionary:
	var saved := {"setup": setup, "commands": commands}
	return saved if _filed.is_empty() else saved.merged({"filed": _filed})


## Applies a command. Returns a reason and changes nothing if the rules refuse it.
## A command may carry "at", the number of commands before it. A second click on the same button then does nothing.
func dispatch(command: Dictionary) -> String:
	if command.has("at") and int(command["at"]) != commands.size():
		return "that's already done"
	answer = {}
	var error := _apply(command)
	if error == "":
		var kept := command.duplicate(true)
		kept.erase("at")
		commands.append(kept)
	return error


func _apply(c: Dictionary) -> String:
	# The player's notes can still change while the case is being tried.
	if phase == "over" and c["type"] not in ["stance", "flag"]:
		return "the case is finished"
	match c["type"]:
		"roles": return _roles(c["roles"])
		"inventory": return _inventory(c["area"])
		"look": return _look(c["item"])
		"mark": return _mark(c["item"], c["on"])
		"rush": return _rush(c["item"], c["test"])
		"approach": return _approach(c["detective"], c["person"])
		"talk": return _talk(c["by"], c["verb"], c["card"], c.get("statement", ""))
		"reply": return _reply(c["person"], c["choice"])
		"ability": return _ability(c["by"])
		"end_talk": return _end_talk(c["person"], c["witness"])
		"release": return _release()
		"go": return _go(c["plan"], c.get("custody", false))
		"ask_in": return _ask_in(c["by"], c["person"], c["how"])
		"sit_down": return _sit_down(c["person"])
		"call": return _call(c["by"], c["person"])
		"consent_search": return _consent_search(c["place"])
		"serve": return _use_warrant(c["place"])
		"secure": return _secure(c["place"])
		"let_go": return _let_go()
		"arrest": return _arrest(c["person"], c["how"])
		"hand_over": return _hand_over()
		"radio": return _radio(c["request"])
		"press": return _press(c["answer"])
		"finish_talks": return _finish_talks()
		"wait": return _wait()
		"records": return _records(c["card"])
		"lab": return Forensics.request(self, c["item"], c["tests"])
		"favor": return _favor(c["desk"], c["card"])
		"lineup": return _lineup(c["person"])
		"showup": return _showup(c["witness"], c["suspect"])
		"broadcast": return _broadcast(c["target"], c.get("favor", false))
		"subpoena": return _subpoena(c["target"], c["kind"])
		"old_files": return _old_files(c["target"])
		"informant": return _informant(c["informant"], c["about"])
		"book_polygraph": return _book_polygraph()
		"polygraph": return _polygraph(c["person"])
		"stance": return _stance(c["statement"], c["value"])
		"flag": return _flag(c["card"], c["value"])
		"board_new": return _board_new()
		"board_subject": return _board_subject(c["board"], c["subject"])
		"pin": return _pin(c["board"], c["card"], c["to"], c["rel"])
		"unpin": return _unpin(c["board"], c["card"], c["to"])
		"move": return _move(c["board"], c["card"], c["at"])
		"commit": return _commit(c["board"])
		"include": return _include(c["line"], c["on"])
		"want": return _want(c["thing"], c["card"])
		"submit": return _submit(c["place"])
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
	return name_of_time(block)


## Whether a half shift is a morning. The case starts at night, so this goes by the name and not by the count.
func first_half(at := -1) -> bool:
	return name_of_time(block if at < 0 else at).ends_with("Morning")


## Whether the sun is up, which is every half shift but the first and the last night.
func daylight(at := -1) -> bool:
	return not name_of_time(block if at < 0 else at).ends_with("Night")


## "morning", "afternoon" or "night", for a sentence.
func part_of_day() -> String:
	return time_name().get_slice(", ", 1).to_lower()


## What a half day is called. The days after an arrest at the end of the week have names of their own.
func name_of_time(at: int) -> String:
	var last: int = data["times"].size() - 1
	if at < last or at == last and until <= last:
		return data["times"][at]
	# The evening when the time has run out belongs to the day before.
	var past := at - last
	return "%s, Night" % str(data["after_times"][past - 1]).get_slice(",", 0) if at >= until and past % 2 == 0 and past > 0 else data["after_times"][past]


func blocks_left() -> int:
	return until - block


## At the District, or on the car radio to somebody who is.
func at_desk() -> bool:
	return phase == "desk" or by_radio


## In the interview room, under arrest or not.
func in_room() -> bool:
	return custody or station


func in_custody(person: String) -> bool:
	return person != "" and arrest.get("person", "") == person


## The first day half shift after this one, which is when the slow things come back. The night the case comes in is half shift 0,
## so the day halves are the odd ones.
func next_morning() -> int:
	return (block + 1) / 2 * 2 + 1


## The place being searched: the crime scene, or somewhere a warrant opened.
func scene(place := site) -> Dictionary:
	return data["scene"] if place == data["scene"]["place"] else data["sites"][place]


func site_of(area: String) -> String:
	for place: String in data["sites"]:
		if data["sites"][place]["areas"].has(area):
			return place
	return data["scene"]["place"]


func area_info(area: String) -> Dictionary:
	return scene(site_of(area))["areas"][area]


## What is really in a place. Somebody who was warned has had time to move things, and some places change on their own.
func is_there(id: String) -> bool:
	var only: String = data["items"][id].get("only", "")
	return only == "" or (only == "warned") == (site_of(data["items"][id]["area"]) in cleaned)


## The things on the lists the detectives have made. Everything is there from the start, and nobody can tell them about something they haven't listed.
func visible_items(area := "") -> Array:
	return data["items"].keys().filter(func(id: String) -> bool:
		var where: String = data["items"][id]["area"]
		return (where == area or area == "" and site_of(where) == site) and is_there(id) and (where in inventoried or released and site_of(where) == data["scene"]["place"]))


## Who can be seen at the place. Somebody under arrest is in a cell.
func present() -> Array:
	return scene()["people"].filter(func(id: String) -> bool: return not in_custody(id))


## Who is at the place now, and willing to talk.
func here() -> Array:
	return present().filter(func(id: String) -> bool: return id not in spoken and not people.get(id, {}).get("lawyer", false) or id in talks.values() or id in closed)


## With nobody to interview, both partners search, and there's time for more.
func alone() -> bool:
	return here().is_empty() if roles.is_empty() else "canvass" not in roles.values()


func looks_left() -> int:
	return int(rules["scene"]["alone" if alone() else "looks"]) - looked.filter(func(id: String) -> bool: return site_of(data["items"][id]["area"]) == site).size()


## How many more people there's time to interview at the scene.
func interviews_left() -> int:
	return int(rules["scene"]["interviews"]) - scene()["people"].filter(func(id: String) -> bool: return people.has(id) and people[id]["block"] == block).size()


## Everything there is to talk about.
func topics() -> Array:
	return case_file.duplicate()


## What the lab found is known, or the thing speaks for itself.
func is_solid(id: String) -> bool:
	return not is_item(id) or results.has(id) or data["items"][id].get("plain", false)


## The number on the marker, in the order they were put down. It settles when the scene is released.
func number(id: String) -> int:
	if not marked.has(id):
		return 0
	return marked.keys().find(id) + 1


func text_of(id: String) -> String:
	var info := card(id)
	if is_item(id) and lab_text(id) != "":
		return "%s %s" % [info["text"], lab_text(id)]
	return info["text"]


## What the lab has said about something so far.
func lab_text(id: String) -> String:
	if reports.has(id):
		return Forensics.text(self, id)
	return data["items"][id]["lab"] if results.has(id) and data["items"][id].has("lab") else ""


## The lab can show that something isn't this person's.
func cleared(id: String, person: String) -> bool:
	return Forensics.cleared(self, id, person)


## Statements this person has made and still stands by.
func standing(person: String) -> Array:
	return case_file.filter(func(id: String) -> bool:
		return card(id).get("by", "") == person and not replaced.has(id) and id not in people.get(person, {}).get("broken", []))


func is_silent(person: String) -> bool:
	return people[person]["lawyer"] or people[person]["patience"] <= 0 or person in closed


## People the detectives know how to find and may still talk to.
func reachable() -> Array:
	return bringable().filter(func(id: String) -> bool: return not in_custody(id))


## The same people, and whoever is in a cell. They can be brought up to the interview room.
func bringable() -> Array:
	return case_file.filter(func(id: String) -> bool:
		return card(id)["kind"] == "person" and data["people"].has(id) and data["people"][id].get("phone", "") != "only" and id not in closed and not people.get(id, {}).get("lawyer", false))


## People who can be called between trips. A call is short, and nobody can show anybody anything.
func callable() -> Array:
	return case_file.filter(func(id: String) -> bool:
		return card(id)["kind"] == "person" and data["people"].get(id, {}).has("phone") and id not in closed and not in_custody(id))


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


## How the case's own writing speaks of a card: {the: what a detective calls it in the middle of a sentence}.
func words(id: String) -> Dictionary:
	return data.get("words", {}).get(id, {})


## What a detective calls something in the middle of a sentence.
func about(id: String) -> String:
	return words(id).get("the", "this: " + str(card(id)["title"]).left(1).to_lower() + str(card(id)["title"]).substr(1))


## The next of a detective's own ways of saying something. Each is used once before any comes round again.
## Nothing counts as said until _spoken() is told, so the screen can show the words first.
func _way(ways: Array, of: String) -> String:
	_way_of = of
	return ways[int(turns.get(of, 0)) % ways.size()]


func _spoken() -> void:
	if _way_of != "":
		turns[_way_of] = int(turns.get(_way_of, 0)) + 1
	_way_of = ""


func _shared(by: String, kind: String, fill := {}) -> String:
	var filled := _way(rules["lines"][by][kind], "%s:%s" % [by, kind]).format(fill)
	# A thing's name can land at the start of a sentence.
	for i in filled.length() - 2:
		if filled[i] in ".?!" and filled[i + 1] == " ":
			filled[i + 2] = filled[i + 2].to_upper()
	return filled[0].to_upper() + filled.substr(1)


## The exact words the detective will say.
func line(by: String, verb: String, id: String, statement := "", to := "") -> String:
	_way_of = ""
	var info := card(id)
	if card(id).has("lineup"):
		return _shared(by, "lineup")
	if to != "" and people.has(to) and Exchanges.written_for(self, to):
		var written := Exchanges.next(self, to, by, verb, id, statement)
		if not written.is_empty() and written["lines"][0][0] == "q":
			return Exchanges.spoken(written, by, "", to)[0][1]
	# Nobody wants their own words read back to them, so these only name what was talked about.
	var fill := {"it": about(id), "st": about(statement) if statement != "" else "", "name": ""}
	if info["kind"] == "statement":
		fill["name"] = str(card(info["by"])["title"]).trim_prefix("Officer ").get_slice(" ", 0)
	match verb:
		"ask", "pin":
			if info["kind"] in ["topic", "person", "personal"]:
				return info.get("%s_%s" % [verb, by], info[verb])
			if info["kind"] == "statement":
				return _shared(by, "back" if info["by"] == to else "other", fill)
			return _shared(by, "show" if verb == "ask" or info["kind"] != "evidence" else "handled", fill)
		"confront":
			if statement == "":
				return _shared(by, "accuse")
			match info["kind"]:
				"topic", "person", "personal": return _shared(by, "doubt", fill)
				"statement": return _shared(by, "own" if info["by"] == to else "told", fill)
			return _shared(by, "against", fill)
		"bluff":
			if data["items"].get(id, {}).has("bluff"):
				return data["items"][id].get("bluff_" + by, data["items"][id]["bluff"])
			return _shared(by, "prints" if is_item(id) else "seen", fill)
		"intimidate":
			return info.get("threat_" + by, info["threat"]) if info.has("threat") else _way(detective(by)["threat"], by + ":threat")
	return _way(detective(by)["small"], by + ":small")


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
		return "already used here" if used.has("%s:%s:scene:%s" % [kind, by, site]) else ""
	if person == "" or talks.get(by, "") != person or is_silent(person):
		return "only while talking to somebody"
	if not waiting(person).is_empty():
		return "they're waiting for an answer"
	return "already used in this interview" if used.has("%s:%s:%s:%d" % [kind, by, person, block]) else ""


func waiting_at_lab() -> Array:
	var waiting := []
	for entry: Dictionary in lab:
		if entry["item"] not in waiting:
			waiting.append(entry["item"])
	return waiting


func favor_problem() -> String:
	if favors <= 0:
		return "no favors left"
	return "there is no time left for it to come back" if blocks_left() <= 0 else ""


# --- The scene ---


## One partner searches and the other talks to people. Where there's nobody to talk to, both of them search.
func _roles(wanted: Dictionary) -> String:
	if phase != "briefing":
		return "not now"
	for id: String in setup["detectives"]:
		if wanted.get(id, "") not in ROLES:
			return "give both of them a role"
	var searching := wanted.values().count("search")
	if searching != (setup["detectives"].size() if alone() else 1):
		return "there's nobody here to talk to, so both of them search" if alone() else "one of them searches, and the other talks to people"
	roles = wanted.duplicate()
	phase = "scene"
	return ""


## The first thing in any room is a list of what's in it.
func _inventory(area: String) -> String:
	if phase != "scene":
		return "nobody is working the scene"
	if not scene()["areas"].has(area) or area in inventoried:
		return "that room has been listed"
	inventoried.append(area)
	return ""


## Examining something takes time, and puts a photograph of it in the Case File.
func _look(id: String) -> String:
	if phase != "scene":
		return "nobody is working the scene"
	if id not in visible_items():
		return "make a list of that room first"
	if id in looked:
		return "you've examined it"
	if looks_left() <= 0:
		return "there's no time to examine anything else"
	looked.append(id)
	_gain([id] + data["items"][id].get("leads", []))
	return ""


## A marker costs nothing, and something can be collected without being examined first.
func _mark(id: String, on: bool) -> String:
	if phase != "scene" or id not in visible_items():
		return "make a list of that room first"
	if on == marked.has(id):
		return "nothing changes"
	if on:
		marked[id] = true
	else:
		marked.erase(id)
		if rush.get("item") == id:
			rush.clear()
	return ""


## The crew has time for one early test if the collection fits in one load.
func rush_room() -> bool:
	return not released and phase == "scene" and marked.size() <= int(rules["scene"]["rush_limit"])


func _rush(id: String, test: String) -> String:
	if phase != "scene" or released:
		return "the first collection has gone"
	if id == "" and test == "":
		rush.clear()
		return ""
	if not rush_room():
		return "the crew is busy packing the evidence"
	if not marked.has(id) or id not in looked:
		return "examine it and mark it first"
	var why := Forensics.problem(self, id, test)
	if why != "":
		return why
	rush = {"item": id, "test": test}
	return ""


func _approach(by: String, person: String) -> String:
	if phase != "scene" or roles.get(by) != "canvass":
		return "they aren't canvassing"
	if person not in present():
		return "they aren't here"
	if people.get(person, {}).get("lawyer", false):
		return "they've asked for a lawyer"
	if person in closed:
		return "that interview is over. Bring them back in later"
	if people.get(person, {}).get("block", -1) != block and interviews_left() <= 0:
		return "there's no time to interview anybody else here"
	talks[by] = person
	_meet(person)
	_open_with(person)
	return ""


## The rush slip goes through the ordinary lab, including spoilage and later print matches.
func _release() -> String:
	if phase != "scene":
		return "not at the scene"
	talks = {}
	for id: String in marked:
		_gain([id] + data["items"][id].get("leads", []))
	if site == data["scene"]["place"]:
		if not rush.is_empty() and rush_room():
			lab.append(rush.merged({"with": "", "due": block + 1, "late": false}))
		rush.clear()
		released = true
	else:
		finished.append(site)
		var taken: Array = marked.keys().filter(func(id: String) -> bool: return site_of(data["items"][id]["area"]) == site)
		var seen: Array = looked.filter(func(id: String) -> bool: return site_of(data["items"][id]["area"]) == site and id not in taken)
		for search: Dictionary in court["searches"]:
			if search["place"] == site and search["block"] == block:
				search["finds"] = taken + seen
				search["outside"] = search["finds"].filter(func(id: String) -> bool: return outside(id))
	roles = {}
	phase = "desk"
	_next_block()
	return ""


## A place somebody agreed to have searched. It needs no judge, and a court may ask if they were the one to agree.
func _consent_search(place: String) -> String:
	if not consents.has(place) or place in finished:
		return "nobody has said you may look there"
	if phase == "talk":
		if not can_search_now(place):
			return "you aren't there"
	elif phase != "desk" or blocks_left() <= 0:
		return "there is no time left"
	_serve(place, consents[place])
	return ""


## Both partners are standing in a place they've been told they may look around, so they can start right away.
func can_search_now(place: String) -> bool:
	return consents.has(place) and place not in finished and _visiting(place) and consents[place] in talks.values()


## Whoever controls the place has just said no. One partner can stay and hold it while the other goes for a warrant.
func can_secure(place: String) -> bool:
	return refusals.get(place, {}).get("block", -1) == block and place not in finished and not consents.has(place) and _visiting(place) and refusals[place]["person"] in talks.values()


func _visiting(place: String) -> bool:
	return phase == "talk" and not phoning and not in_room() and blocks_left() > 0 and data["may_consent"].get(place, []).any(func(id: String) -> bool: return id in talks.values())


func _secure(place: String) -> String:
	if not can_secure(place):
		return "there's no reason to hold the place"
	securing = place
	phase = "warrant"
	return ""


## Nobody goes to the judge after all. The interview picks up where it stopped.
func _let_go() -> String:
	if phase != "warrant":
		return "nobody is holding a place"
	securing = ""
	draft = {}
	phase = "talk"
	return ""


## A warrant that came back signed. Serving it takes a half day.
func _use_warrant(place: String) -> String:
	if phase != "desk" or blocks_left() <= 0:
		return "there is no time left"
	if not warrants.has(place) or place in finished:
		return "you have no warrant for that place"
	_serve(place, "")
	return ""


## Whether something at the place being searched isn't on the warrant. Somebody who invites the police in hasn't written a list.
func outside(id: String) -> bool:
	if not data["items"].has(id):
		return false
	var place := site_of(data["items"][id]["area"])
	for search: Dictionary in court["searches"]:
		if search["place"] == place and search["consent"] == "":
			return not search["wants"].any(func(thing: String) -> bool: return id in data["wants"][thing]["covers"])
	return false


## The District answers the newspaper once. What it says will be in the paper the next morning.
func _press(answer: String) -> String:
	if phase != "desk" or press != "" or not press_waiting() or not data["press"]["answers"].has(answer):
		return "nobody is waiting for an answer"
	press = answer
	var said: Dictionary = data["press"]["answers"][answer]
	var gained := _gain(said.get("gives", []))
	news.push_front({"title": data["press"]["title"], "text": said["text"], "gives": gained})
	if said.has("printed"):
		requests.append({"card": "", "due": next_morning(), "gives": said["printed"], "title": data["press"]["paper"], "text": ""})
	return ""


func press_waiting() -> bool:
	return data.has("press") and press == "" and phase == "desk" and block >= int(data["press"]["block"]) and blocks_left() > 0


# --- Time ---


## "steps" is 0 for the one thing that happens after the last evening: a booking overnight.
func _next_block(steps := 1) -> void:
	block += steps
	news = []
	spoken = []
	radioed = false
	securing = ""
	closed = []
	talks = {}
	custody = false
	station = false
	phoning = false
	calls_left = rules["calls"]
	subpoenas_left = rules["subpoenas_per_block"]
	testing = ""
	flagged = {}
	if first_half():
		requests_left = rules["records_per_shift"]
	if apb != "":
		var found := apb
		apb = ""
		_book(found, "apb", block)
	_deliver()
	Events.begin(self)
	_go_home()
	if not arrest.is_empty() and block >= until:
		_first_appearance()
	for person: String in people:
		var again: Dictionary = data["people"][person].get("talks_again", {})
		if people[person]["lawyer"] and not again.is_empty() and not people[person]["returned"] and block > people[person]["lawyer_block"] + int(again["after"]) - 1:
			people[person]["lawyer"] = false
			people[person]["returned"] = true
			people[person]["law"] = 4
			news.append({"title": card(person)["title"], "text": again["text"], "gives": [person]})


func _deliver() -> void:
	for entry: Dictionary in requests.duplicate():
		if entry["due"] > block or entry.get("late", false):
			continue
		requests.erase(entry)
		if entry.has("title"):
			news.append({"title": entry["title"], "text": entry["text"], "gives": _gain(entry["gives"])})
			continue
		if data["places"].has(entry["card"]):
			news.append({"title": "Records: %s" % data["places"][entry["card"]]["name"], "text": "Nothing on file.", "gives": []})
			continue
		var gives: Array = data["records"].get(entry["card"], {}).get("gives", [])
		var gained := _gain(gives)
		news.append({"title": "Records: %s" % card(entry["card"])["title"], "text": "Nothing on file." if gives.is_empty() else "", "gives": gives if gained.is_empty() else gained})
	Forensics.deliver(self)
	_hear_judge()
	_check_bluffs()


## A real result can prove a bluff right or wrong. Somebody who was lied to hears about it.
func _check_bluffs() -> void:
	for bluff: Dictionary in court["bluffs"]:
		var item: String = bluff["card"]
		var about: String = bluff["person"]
		if bluff["true"] != null or not is_item(item) or not results.has(item) and not cleared(item, about):
			continue
		bluff["true"] = data["items"][item].get("points_to", "") == about and results.has(item)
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


## Where somebody can be found. People at the same place can be seen on the same trip.
func where_is(person: String) -> String:
	var info: Dictionary = data["people"].get(person, {})
	return str(info.get("at", info.get("place", person)))


func place_name(where: String) -> String:
	return data["places"][where]["name"] if data["places"].has(where) else where


func _go(plan: Dictionary, bring: bool) -> String:
	if phase != "desk" or blocks_left() <= 0:
		return "there is no time left"
	if plan.is_empty():
		return "nobody is going"
	# A trip takes both of them. Whoever isn't named goes along to the same person.
	plan = plan.duplicate()
	for by: String in setup["detectives"]:
		if not plan.has(by):
			plan[by] = plan.values()[0]
	if not bring and plan.values().any(func(p: String) -> bool: return where_is(p) != where_is(plan.values()[0])):
		return "they go together. Both people have to be at the same place"
	for by: String in plan:
		if by not in setup["detectives"] or plan[by] not in (bringable() if bring else reachable()):
			return "they can't go there"
		if bring and not in_custody(plan[by]) and not _replaying:
			return "they aren't under arrest. Ask them to come in"
	if bring and (plan.size() != setup["detectives"].size() or plan.values().any(func(p: String) -> bool: return p != plan.values()[0])):
		return "an interrogation takes both of them"
	news = []
	talks = plan.duplicate()
	custody = bring
	phase = "talk"
	for person: String in plan.values():
		_meet(person)
		_gain(data["people"][person].get("arrive", []) if not custody else [])
		_open_with(person)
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
	if phoning:
		phoning = false
		talks = {}
	else:
		var tested := testing
		_next_block()
		if tested != "":
			news.push_front({"title": "Polygraph: %s" % card(tested)["title"], "text": data["polygraph"][tested]["text"], "gives": _gain(["poly_" + tested])})
	return ""


# --- Asking somebody in ---


## Why this detective can't ask this person now, or nothing. It never says what the answer would be.
func ask_in_problem(by: String, person: String) -> String:
	if by not in setup["detectives"] or person not in case_file or card(person)["kind"] != "person" or not data["people"].has(person):
		return "choose somebody from the Case File"
	if in_custody(person):
		return "%s is in a cell downstairs" % card(person)["title"]
	if data["people"][person].get("minor", false):
		return "there's no reason to bring them in"
	if people.get(person, {}).get("lawyer", false):
		return "their lawyer says no"
	if apb == person:
		return "every car is already looking for them"
	if coming.has(person):
		return "they've already said they'll come"
	if in_room():
		return "they're already here"
	if not waiting(person).is_empty():
		return "they're waiting for an answer"
	if asked.has(_asked_in(person)):
		return "you've had their answer for this half shift"
	if phase in ["scene", "talk"]:
		if talks.get(by, "") != person or is_silent(person):
			return "you aren't talking to them"
		return "there's no half shift left to sit down with them" if blocks_left() <= 1 else ""
	if phase != "desk" or blocks_left() <= 0:
		return "there is no time left"
	return "there's no time for another call" if calls_left <= 0 else ""


## Whether they've been asked in this half day already.
func answered_today(person: String) -> bool:
	return asked.has(_asked_in(person))


func _asked_in(person: String) -> String:
	return "in:%s:%d" % [person, block]


## The exact words.
func ask_in_line(by: String, how: String, person := "") -> String:
	_way_of = ""
	var own: Dictionary = data["people"].get(person, {}).get("asked_in", {}).get("by", {}).get(by, {})
	if own.has(how) and not turns.has("%s:%s:%s" % [by, how, person]):
		_way_of = "%s:%s:%s" % [by, how, person]
		return own[how]
	return _way(detective(by)["invite" if how == "persuade" else "press_in"], "%s:%s" % [by, how])


## Whether they'll come. It depends on what sort of person they are, how accused they feel, and who is asking. It never looks at what they did.
func willing(person: String, by: String, how: String) -> bool:
	var info: Dictionary = data["people"][person]
	var law: int = info["law"] * 2
	if people.has(person):
		law = people[person]["law"]
		if people[person]["block"] != block:
			law = mini(info["law"] * 2, law + int(rules["rest_law"]))
	var way: Dictionary = rules["ask_in"][how]
	return law - int(leaned.get(person, 0)) >= int(way["needs"][info["type"]]) + int(rules["ask_in"]["how"][outcome(by, person, way["match"])])


## On the telephone it uses a call. Face to face it costs nothing. Either way they answer once in a half day.
func _ask_in(by: String, person: String, how: String) -> String:
	var problem := ask_in_problem(by, person)
	if problem != "":
		return problem
	if how not in ["persuade", "pressure"]:
		return "choose how to ask"
	var here_ := phase != "desk"
	if not here_:
		calls_left -= 1
	asked[_asked_in(person)] = true
	var yes := willing(person, by, how)
	var said := ask_in_line(by, how, person)
	_spoken()
	var words_: Array = data["people"][person]["asked_in"][("" if how == "persuade" else "pressed_") + ("yes" if yes else "no")]
	var key := "%s:%s:%s" % [person, how, yes]
	var reply: String = words_[mini(turned_down.get(key, 0), words_.size() - 1)]
	turned_down[key] = turned_down.get(key, 0) + 1
	if how == "pressure":
		court["threats"].append({"person": person, "by": by, "block": block, "personal": false, "gave": [], "said": said})
		if here_:
			_lower(person, "law", rules["ask_in"]["press_law"], 2)
		if not here_ or yes:
			leaned[person] = leaned.get(person, 0) + int(rules["ask_in"]["press_law"])
	if yes:
		coming[person] = {"by": by, "how": how, "block": block}
	if here_:
		people[person]["last"] = "bad" if how == "pressure" else ""
		people[person]["log"].append({"by": by, "verb": "ask_in", "how": how, "yes": yes, "card": "", "said": said, "text": "\"%s\"" % reply, "lines": [[by, said], [person, reply]], "gives": [], "tag": "", "cue": "", "block": block, "face": expression(person)})
	answer = {"title": card(person)["title"], "text": reply, "gives": []}
	return ""


## The interview somebody agreed to. It takes both partners and the half day. Nobody is under arrest, so nobody reads them their rights, and they can leave.
func _sit_down(person: String) -> String:
	if phase != "desk" or blocks_left() <= 0:
		return "there is no time left"
	if not coming.has(person):
		return "they haven't said they'll come in"
	var agreed: Dictionary = coming[person]
	coming.erase(person)
	news = []
	talks = {}
	for by: String in setup["detectives"]:
		talks[by] = person
	station = true
	phase = "talk"
	_meet(person)
	if agreed["how"] == "pressure":
		people[person]["flags"]["threatened"] = true
		people[person]["pressure"] = maxi(1, people[person]["pressure"])
	_open_with(person)
	court["voluntary"].append({"person": person, "block": block, "by": agreed["by"], "how": agreed["how"], "walked": false})
	return ""


## A yes doesn't last. Whoever wasn't seen by the end of the next half day goes home.
func _go_home() -> void:
	for person: String in coming.keys():
		if in_custody(person) or people.get(person, {}).get("lawyer", false):
			coming.erase(person)
		elif block > int(coming[person]["block"]) + 1:
			coming.erase(person)
			news.append({"title": card(person)["title"], "text": "Sgt. Varney: \"%s\"" % _varney("bench"), "gives": []})


## Somebody who came in on their own feet can leave the same way.
func walked_out(person: String) -> bool:
	return station and people[person]["patience"] <= 0 and not people[person]["lawyer"]


## A call fits between two trips. The time doesn't pass, but there's only room for a few.
func _call(by: String, person: String) -> String:
	if phase != "desk" or blocks_left() <= 0:
		return "call from the detectives' desk"
	if by not in setup["detectives"] or person not in callable():
		return "there's no number for them"
	if calls_left <= 0:
		return "there's no time for another call"
	calls_left -= 1
	talks = {by: person}
	phoning = true
	phase = "talk"
	_meet(person)
	_open_with(person)
	return ""


## Somebody who has been talked to before, or has been brought in, has something to say about it before the first question.
func _open_with(person: String) -> void:
	if not data["people"][person].has("openers") or people[person]["opened"] == block:
		return
	people[person]["opened"] = block
	var first := Exchanges.opener(self, person)
	if first.is_empty():
		return
	var state: Dictionary = people[person]
	state["played"][first["key"]] = true
	var here_: Array = talks.keys().filter(func(by: String) -> bool: return talks[by] == person)
	var lines := Exchanges.spoken(first, here_[0], here_[1] if here_.size() > 1 else "", person)
	_remember_words(person, here_[0], "ask", person, "", first.get("gives", []))
	state["log"].append({"by": here_[0], "verb": "open", "card": "", "said": "", "text": Exchanges.as_text(lines, person), "lines": lines, "gives": _gain(first.get("gives", [])), "tag": "", "cue": "", "block": block, "face": expression(person)})
	_await(person, here_[0], first.get("replies", []))


func _meet(person: String) -> void:
	var info: Dictionary = data["people"][person]
	if not people.has(person):
		people[person] = {"patience": info["patience"] * 2, "law": info["law"] * 2, "was": {"patience": info["patience"], "law": info["law"]},
			"played": {}, "broken": [], "flags": {}, "pressure": 0, "pressed": 0, "lawyer": false, "lawyer_block": -1, "returned": false, "block": block, "last": "", "log": [], "witness": null, "visits": 1, "opened": -1, "pending": {}}
	elif people[person]["block"] != block:
		var state: Dictionary = people[person]
		state["patience"] = maxi(state["patience"], info["back"] * 2)
		state["law"] = mini(info["law"] * 2, state["law"] + int(rules["rest_law"]))
		state["was"] = {"patience": dots(state["patience"]), "law": dots(state["law"])}
		state["block"] = block
		state["visits"] += 1
		state["last"] = ""
		state["flags"].erase("threatened")
		state["pressure"] = 0
		state["pending"] = {}
	else:
		return
	if leaned.has(person):
		_lower(person, "law", leaned[person], 2)
		leaned.erase(person)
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
	if not waiting(person).is_empty():
		return "they're waiting for an answer"
	if verb not in VERBS:
		return "unknown action"
	if verb not in data["people"][person].get("verbs", VERBS):
		return "that isn't called for here"
	if id not in topics():
		return "it isn't in the Case File"
	if statement != "" and (verb != "confront" or statement not in standing(person)):
		return "choose something they told you"
	if card(id).has("lineup"):
		if phoning:
			return "nobody can look at photographs down a telephone"
		return "" if verb in ["ask", "pin"] else "show it to them with Ask or Pin Down"
	if id == "t_prints" and in_custody(person):
		return "their fingerprints were taken at booking"
	if Exchanges.written_for(self, person) and Exchanges.next(self, person, by, verb, id, statement).is_empty():
		if verb not in ["ask", "pin"]:
			return "that has been tried"
		return "there's nothing more to ask about that" if data["people"][person]["exchanges"].has(id) else "they don't know anything about that"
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
	_spoken()
	var whole := Exchanges.next(self, person, by, verb, id, statement) if Exchanges.written_for(self, person) and not card(id).has("lineup") else {}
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
	if whole.is_empty() and state["played"].has(key):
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
		if not whole.is_empty():
			state["played"][whole["key"]] = true
		if card(id).has("lineup"):
			answer = _recognize(person, card(id)["lineup"], false)
			state["patience"] -= int(cost["ask"])
		else: match verb:
			"ask", "pin":
				answer = whole if not whole.is_empty() else _answer(person, verb, id)
				if answer.get("prints", false):
					Forensics.take(self, person, "consent", block + 1)
				if answer.has("consent") and not consents.has(answer["consent"]):
					consents[answer["consent"]] = person
				elif id == "t_look":
					for place: String in data["may_consent"]:
						if person in data["may_consent"][place] and not consents.has(place):
							refusals[place] = {"person": person, "block": block}
				state["patience"] -= int(cost["waste" if answer.get("waste", false) else "ask"])
				if verb == "pin":
					state["law"] -= int(cost["pin_law"])
			"confront":
				answer = _confront(person, statement, id, whole)
				tag = answer.get("tag", "")
			"bluff":
				answer = _bluff(person, by, id, said, whole)
			"intimidate":
				answer = _match_reply(person, by, "intimidate", id, whole)
			"small":
				answer = _match_reply(person, by, "small", id, whole)
	state["patience"] = maxi(0, state["patience"])
	state["law"] = maxi(0, state["law"])
	var confessed: bool = state["flags"].has("confessed")
	answer = _breaking_point(person, verb, answer)
	_remember_words(person, by, verb, id, said, answer.get("gives", []))
	if tag == "broke":
		for new: String in answer["gives"]:
			if data["cards"].get(new, {}).get("by", "") == person:
				replaced[statement] = new
				break
	var gained := _gain(answer.get("gives", []))
	var lines := []
	if answer.has("lines"):
		var partner := ""
		for other: String in talks:
			if other != by and talks[other] == person:
				partner = other
		# An exchange that writes its own question starts with it. The rest answer the question every subject has.
		lines = Exchanges.spoken(answer, by, partner, person, "" if answer["lines"][0][0] == "q" else said)
		answer = answer.merged({"text": Exchanges.as_text(lines, person)}, true)
	state["log"].append({"by": by, "verb": verb, "card": id, "said": said, "text": answer["text"], "lines": lines, "gives": gained, "tag": tag, "cue": _cue(person, before), "block": block, "face": expression(person)})
	# Somebody who has just given it all up isn't waiting for anything.
	if confessed == state["flags"].has("confessed"):
		_await(person, by, answer.get("replies", []))
	return ""


## The person has asked something, or won't go on until they hear something back.
func _await(person: String, by: String, options: Array) -> void:
	people[person]["pending"] = {}
	var fits := Exchanges.replies(self, person, by, options)
	if not fits.is_empty() and not is_silent(person):
		people[person]["pending"] = {"by": by, "replies": fits}


## What the detective could say back, while somebody is waiting for it.
func waiting(person: String) -> Array:
	return people[person]["pending"].get("replies", []) if people.has(person) and not is_silent(person) else []


## Says one of them. What it does to the person is up to the case. What it gives away, promises or makes up stays on file.
func _reply(person: String, choice: int) -> String:
	if person not in talks.values() or waiting(person).is_empty():
		return "nobody is waiting for an answer"
	if choice < 0 or choice >= waiting(person).size():
		return "choose one of the answers"
	var state: Dictionary = people[person]
	var by: String = state["pending"]["by"]
	var picked: Dictionary = waiting(person)[choice]
	var most: Dictionary = data["people"][person]
	var before := {"patience": dots(state["patience"]), "law": dots(state["law"])}
	state["pending"] = {}
	state["was"] = before
	for key: String in ["patience", "law"]:
		state[key] = clampi(state[key] + int(picked.get(key, 0)), 0, maxi(state[key], int(most[key]) * 2))
	if picked.has("face"):
		state["last"] = picked["face"]
	var gives: Array = picked.get("gives", [])
	_remember_words(person, by, "reply", person, picked["say"], gives)
	if picked.has("tells") and not told.get(person, []).any(func(entry: Dictionary) -> bool: return entry["card"] == picked["tells"]):
		told[person] = told.get(person, []) + [{"card": picked["tells"], "by": by, "block": block, "claimed": false}]
	if picked.has("record"):
		court["said"].append({"person": person, "by": by, "block": block, "kind": picked["record"], "said": picked["say"]})
	var partner := ""
	for other: String in talks:
		if other != by and talks[other] == person:
			partner = other
	var lines := Exchanges.spoken(picked, by, partner, person, picked["say"])
	state["log"].append({"by": by, "verb": "reply", "card": "", "said": picked["say"], "text": Exchanges.as_text(lines, person), "lines": lines, "gives": _gain(gives), "tag": "", "cue": _cue(person, before), "block": block, "face": expression(person)})
	_await(person, by, picked.get("replies", []))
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
		if later in gives:
			for old: String in data["later"][later]:
				if old in case_file:
					replaced[old] = later


func _answer(person: String, verb: String, id: String) -> Dictionary:
	var info: Dictionary = data["people"][person]
	var found: Variant = info["answers"].get(id, {}).get(verb)
	if found != null:
		return _choose(found, person)
	var kind: String = card(id)["kind"]
	if kind == "statement" and card(id)["by"] == person:
		if id in people[person]["broken"]:
			return {"text": info["misc"].get("changed", info["misc"]["repeat"]), "waste": true}
		return {"text": info["misc"].get("more", info["misc"].get("own", "")), "waste": true}
	elif verb == "pin":
		kind = "pin"
	return {"text": info["misc"][kind], "waste": true}


## The first option whose conditions hold.
func _choose(found: Variant, person: String) -> Dictionary:
	if found is Dictionary:
		return found
	for option: Dictionary in found:
		if holds(option.get("when", {}), person):
			return option
	return {}


func holds(when: Dictionary, person: String) -> bool:
	if when.has("has") and not when["has"].any(func(id: String) -> bool: return id in case_file):
		return false
	if when.has("lacks") and when["lacks"].any(func(id: String) -> bool: return id in case_file):
		return false
	if when.has("all") and not when["all"].all(func(id: String) -> bool: return id in case_file):
		return false
	if when.has("visit") and people[person]["visits"] < int(when["visit"]):
		return false
	if when.has("broken") and people[person]["broken"].size() < int(when["broken"]):
		return false
	if when.has("custody") and custody != when["custody"] or when.has("phone") and phoning != when["phone"]:
		return false
	if when.has("flag") and not people[person]["flags"].has(when["flag"]):
		return false
	if when.has("promised") and not promised(person, when["promised"]):
		return false
	return not (when.has("not_flag") and people[person]["flags"].has(when["not_flag"]))


## Whether somebody was promised something with this word in it.
func promised(person: String, word: String) -> bool:
	return court["said"].any(func(said: Dictionary) -> bool: return said["person"] == person and said["kind"] == "promise" and word in said["said"])


func _confront(person: String, statement: String, id: String, whole: Dictionary) -> Dictionary:
	var info: Dictionary = data["people"][person]
	var state: Dictionary = people[person]
	var weak: Dictionary = info["breaks"].get(statement, {})
	if id in weak.get("cards", []) and is_solid(id) and (whole.is_empty() or whole.has("broke")):
		state["broken"].append(statement)
		state["last"] = "broke"
		state["law"] -= int(rules["cost"]["break_law"])
		state["patience"] -= 1
		return whole.merged({"tag": "broke"}) if not whole.is_empty() else {"text": weak["text"], "gives": weak["gives"], "tag": "broke"}
	state["last"] = "bad"
	state["patience"] -= int(rules["cost"]["bad"])
	state["law"] -= int(rules["cost"]["bad_law"])
	state["pressure"] += 1
	state["pressed"] += 1
	if not whole.is_empty():
		return whole
	if info["explains"].has(id):
		return info["explains"][id]
	return {"text": info["misc"]["accuse" if card(id)["kind"] in ["topic", "person"] else "confront"]}


func _bluff(person: String, by: String, id: String, said: String, whole: Dictionary) -> Dictionary:
	var info: Dictionary = data["people"][person]
	var state: Dictionary = people[person]
	var answer := whole if not whole.is_empty() else _choose(info["bluffs"].get(id, info["bluff_other"]), person)
	var known: Variant = null
	if is_item(id) and results.has(id):
		known = data["items"][id].get("points_to", "") == person
	elif cleared(id, person):
		known = false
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


func _match_reply(person: String, by: String, verb: String, id: String, whole: Dictionary) -> Dictionary:
	var info: Dictionary = data["people"][person]
	var state: Dictionary = people[person]
	var cost: Dictionary = rules["cost"]
	var how := outcome(by, person, verb)
	var answer: Dictionary = whole if not whole.is_empty() else info[verb][how]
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


## In the interview room, somebody who has nothing left to hide may say so. Somebody scared enough may say it when it isn't true.
func _breaking_point(person: String, verb: String, answer: Dictionary) -> Dictionary:
	if not in_room():
		return answer
	var info: Dictionary = data["people"][person]
	var state: Dictionary = people[person]
	var end: Dictionary = info.get("confession", {})
	if verb == "confront" and state["last"] == "broke" and not end.is_empty() and state["broken"].size() >= int(end["breaks"]) and not state["flags"].has("confessed"):
		state["flags"]["confessed"] = true
		if answer.has("lines"):
			return answer.merged({"lines": answer["lines"] + end["lines"], "gives": answer["gives"] + end["gives"]}, true)
		return {"text": "%s %s" % [answer["text"], end["text"]], "gives": answer["gives"] + end["gives"]}
	var false_: Dictionary = info.get("false_confession", {})
	if verb in ["confront", "bluff", "intimidate"] and state["last"] != "broke" and not false_.is_empty() and state["flags"].has("threatened") \
			and state["pressure"] >= rules["false_confession_pressure"] and not state["flags"].has("confessed") and state["law"] > 0:
		state["flags"]["confessed"] = true
		return false_.merged({"gives": answer.get("gives", []) + false_["gives"]}, true)
	return answer


## The person's own words always follow the true count. A lower count wins over a higher one.
func _cue(person: String, before: Dictionary) -> String:
	var state: Dictionary = people[person]
	if data["people"][person].has("cues"):
		return _own_cue(person, before)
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


## The same, for somebody whose cues are written for them. They have several for each count, and never say one twice.
func _own_cue(person: String, before: Dictionary) -> String:
	var state: Dictionary = people[person]
	var words: Dictionary = data["people"][person]["cues"]
	var now := {"law": dots(state["law"]), "patience": dots(state["patience"])}
	var kind := ""
	if state["law"] <= 0:
		state["lawyer"] = true
		state["lawyer_block"] = block
		kind = "lawyer"
	elif state["patience"] <= 0:
		kind = "done"
	else:
		var falling: Array = ["law", "patience"].filter(func(key: String) -> bool: return now[key] <= words[key].size() and now[key] < before[key])
		falling.sort_custom(func(a: String, b: String) -> bool: return now[a] < now[b])
		if falling.is_empty():
			return ""
		kind = falling[0]
	if kind == "done" and station:
		words = words.merged({"done": data["people"][person]["asked_in"]["walk"]}, true)
		if not court["voluntary"].is_empty() and testing == "":
			court["voluntary"].back()["walked"] = true
	var options: Array = words[kind] if kind in ["lawyer", "done"] else words[kind][now[kind] - 1]
	for i in options.size():
		var name_ := "cue:%s:%d:%d" % ["walk" if kind == "done" and station else kind, now.get(kind, 0), i]
		if not state["played"].has(name_):
			state["played"][name_] = true
			return "\"%s\"" % options[i]
	return "\"%s\"" % options.back() if kind in ["lawyer", "done"] else ""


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
		var odd: Array = data["sharp_eye"].filter(func(id: String) -> bool: return id in visible_items() and id not in looked and not marked.has(id))
		if odd.is_empty():
			return "nothing stands out"
		flagged["scene"] = [odd[0]]
		used["%s:%s:scene:%s" % [kind, by, site]] = true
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
## What a detective made of somebody, going by how the interview went: "opinions", or "opinions_lawyer" once they've asked
## for one, or "opinions_lost" once they've run out of patience. Each is {detective: line}.
func opinion(by: String, person: String) -> String:
	var how := "lawyer" if people.has(person) and people[person]["lawyer"] else "lost" if people.has(person) and people[person]["patience"] <= 0 else ""
	if how == "":
		return data["people"][person]["opinions"][by]
	return data["people"][person].get("opinions_" + how, {}).get(by, UNWRITTEN_OPINIONS[how])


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
			# Somebody who has been booked before has fingerprints on file.
			if card(id).has("prints_on_file"):
				Forensics.take(self, card(id)["prints_on_file"], "an earlier arrest", block)
	return gained


func _records(id: String) -> String:
	if not at_desk() or blocks_left() <= 0:
		return "ask from the detectives' desk"
	if id not in places and (id not in case_file or card(id)["kind"] not in ["person", "statement"]):
		return "Records can look up a person, a place, or something somebody said"
	if requested.has(id):
		return "you've already asked"
	if requests_left <= 0:
		return "Records takes two requests a day"
	requests_left -= 1
	requested[id] = true
	var due := Events.due(self, next_morning(), "records")
	requests.append({"card": id, "due": due, "late": too_late(due)})
	return ""


## The last evening is for deciding, and the lab and Records have gone home. An arrest gives them two more half days.
func too_late(due: int) -> bool:
	return arrest.is_empty() and due >= until


## Moves one thing to the front. It comes back in the next block.
func _favor(desk: String, id: String) -> String:
	if not at_desk():
		return "ask from the detectives' desk"
	var problem := favor_problem()
	if problem != "":
		return problem
	var hurried := false
	for entry: Dictionary in lab if desk == "lab" else requests:
		if entry.get("item", entry.get("card")) == id:
			# It may have been next in line anyway. The player can't know that, so the favor is still spent.
			entry["due"] = mini(entry["due"], block + 1)
			entry["late"] = false
			entry["favor"] = true
			hurried = true
	if not hurried:
		return "it isn't waiting there"
	favors -= 1
	return ""


func _stance(id: String, value: String) -> String:
	if id not in case_file or card(id)["kind"] != "statement" or value not in STANCES:
		return "mark a statement"
	stances[id] = value
	return ""


## Relevant or not for a thing or a subject. Involved, not or a witness for a person.
func _flag(id: String, value: String) -> String:
	var kind: String = card(id)["kind"] if id in case_file else ""
	var allowed: Array = ["", "yes", "no", "witness"] if kind == "person" else ["", "yes", "no"] if kind in ["evidence", "topic", "personal"] else []
	if value not in allowed:
		return "that can't be flagged that way"
	if value == "":
		flags.erase(id)
	else:
		flags[id] = value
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
	if index >= boards.size() or phase not in ["desk", "warrant"]:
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


# --- The other things the desk can ask for ---


func _desk_problem() -> String:
	return "" if at_desk() and blocks_left() > 0 else "there is no time left"


func _known(id: String) -> bool:
	return id in places or id in case_file


## Built on the board. It costs nothing and it's ready at once.
func _lineup(person: String) -> String:
	var problem := _desk_problem()
	if problem != "":
		return problem
	if person in pictured:
		return "that lineup is already in the Case File"
	var picture: String = data.get("pictures", {}).get(person, "")
	if (picture == "" or picture not in case_file) and not in_custody(person):
		return "Records has no booking photograph of %s on your desk" % (card(person)["title"] if data["cards"].has(person) else "them")
	pictured.append(person)
	_gain(["lineup_" + person])
	answer = {"title": card("lineup_" + person)["title"], "text": "It's in the Case File. Show it to a witness in an interview.", "gives": ["lineup_" + person]}
	return ""


## What a witness makes of a face. In the flesh they may say something a photograph wouldn't get.
func _recognize(witness: String, suspect: String, in_person: bool) -> Dictionary:
	var found: Dictionary = {}
	if in_person:
		found = data.get("showups", {}).get(witness, {}).get(suspect, {})
	if found.is_empty():
		var theirs: Dictionary = data.get("lineups", {}).get(witness, {})
		found = theirs.get(suspect, theirs.get("default", data.get("lineups", {}).get("default", {})))
	var fresh: Array = found.get("gives", []).filter(func(id: String) -> bool: return id not in case_file)
	court["lineups"].append({"witness": witness, "suspect": suspect, "block": block, "in_person": in_person, "gives": fresh})
	return {"text": found.get("text", "\"I don't know any of them.\""), "gives": found.get("gives", [])}


## Why this person won't stand in a lineup, or nothing if they will.
func refuses_lineup(person: String) -> String:
	# Nobody under arrest gets a choice. Standing in a row isn't testimony, whatever their lawyer thinks of it.
	if in_custody(person):
		return ""
	if people.get(person, {}).get("lawyer", false):
		return "their lawyer says no"
	return data.get("lineup_refusals", {}).get(person, "")


## In person, with a witness. Half a day, if the person will come in.
func _showup(witness: String, suspect: String) -> String:
	var problem := _desk_problem()
	if problem != "":
		return problem
	if witness not in reachable():
		return "that witness can't be brought in"
	if suspect == witness or suspect not in case_file or card(suspect)["kind"] != "person" or not data["people"].has(suspect):
		return "there's nobody to stand in it"
	if data["people"][suspect].get("minor", false):
		return "there's no reason to put them in a lineup"
	var no := refuses_lineup(suspect)
	if no != "":
		return "%s won't stand in it: %s" % [card(suspect)["title"], no]
	var said := _recognize(witness, suspect, true)
	_next_block()
	news.push_front({"title": "Lineup: %s and %s" % [card(witness)["title"], card(suspect)["title"]], "text": said["text"], "gives": _gain(said["gives"])})
	return ""


## Patrol looks for a person or a car. It comes back with the next half day, or at once for a favor.
func _broadcast(target: String, hurry: bool) -> String:
	var problem := _desk_problem()
	if problem != "":
		return problem
	if not _known(target):
		return "patrol needs a name or a car from the Case File"
	if asked.has("broadcast:" + target):
		return "patrol already has that one"
	if hurry and favors <= 0:
		return "no favors left"
	asked["broadcast:" + target] = true
	var found: Dictionary = data.get("broadcasts", {}).get(target, {})
	var name_: String = data["places"][target]["name"] if data["places"].has(target) else card(target)["title"]
	var reply := {"title": "Patrol: %s" % name_, "text": found.get("text", "\"Drove around an hour. QRU. You want them to try it again tomorrow, or you want the car back?\""), "gives": found.get("gives", [])}
	if hurry:
		favors -= 1
		answer = {"title": reply["title"], "text": reply["text"], "gives": _gain(reply["gives"])}
		news.push_front(answer)
	else:
		requests.append(reply.merged({"card": "", "desk": "patrol", "due": Events.due(self, block + 1, "patrol")}))
	return ""


## Phone or bank records. One subpoena a half day, and two half days before anything comes back.
func _subpoena(target: String, kind: String) -> String:
	var problem := _desk_problem()
	if problem != "":
		return problem
	if not _known(target) or kind not in ["phone", "bank"]:
		return "choose whose records, from the Case File"
	var key := "subpoena:%s:%s" % [target, kind]
	if asked.has(key):
		return "you've subpoenaed those"
	if subpoenas_left <= 0:
		return "one subpoena is all the office will type this half shift"
	subpoenas_left -= 1
	asked[key] = true
	var found: Dictionary = data.get("subpoenas", {}).get(target, {}).get(kind, {})
	var name_: String = data["places"][target]["name"] if data["places"].has(target) else card(target)["title"]
	var due := block + 2
	requests.append({"card": "", "due": due, "late": arrest.is_empty() and due > until, "evening": true, "title": "%s records: %s" % [kind.capitalize(), name_],
		"text": found.get("text", "Nothing in them bears on this case."), "gives": found.get("gives", [])})
	return ""


## An old file takes one of Records' two requests for the day, and comes back the next morning.
func _old_files(target: String) -> String:
	var problem := _desk_problem()
	if problem != "":
		return problem
	if not _known(target):
		return "choose a name or a subject from the Case File"
	if asked.has("files:" + target):
		return "you've pulled that file"
	if requests_left <= 0:
		return "Records takes two requests a day"
	requests_left -= 1
	asked["files:" + target] = true
	var found: Dictionary = data.get("old_files", {}).get(target, {})
	var name_: String = data["places"][target]["name"] if data["places"].has(target) else card(target)["title"]
	var due := next_morning()
	requests.append({"card": "", "due": due, "late": too_late(due), "title": "Old files: %s" % name_,
		"text": found.get("text", "Nothing in the old files connects to this."), "gives": found.get("gives", [])})
	return ""


## An informant belongs to one detective. Without that detective on the case, it takes a favor.
func informant_cost(id: String) -> int:
	return 0 if rules["informants"][id]["handler"] in setup["detectives"] else 1


func _informant(id: String, about_: String) -> String:
	var problem := _desk_problem()
	if problem != "":
		return problem
	if not rules["informants"].has(id) or not _known(about_):
		return "ask about something in the Case File"
	if calls_left <= 0:
		return "there's no time for another call"
	var key := "informant:%s:%s" % [id, about_]
	if asked.has(key):
		return "you've asked them that"
	if favors < informant_cost(id):
		return "no favors left, and they won't talk to a stranger"
	calls_left -= 1
	favors -= informant_cost(id)
	asked[key] = true
	var info: Dictionary = rules["informants"][id]
	var found: Dictionary = data.get("tips", {}).get(id, {}).get(about_, {})
	answer = {"title": info["name"], "text": found.get("text", info["nothing"]), "gives": _gain(found.get("gives", []))}
	news.push_front(answer)
	return ""


## The examiner has to be asked the half day before, on the telephone.
func _book_polygraph() -> String:
	var problem := _desk_problem()
	if problem != "":
		return problem
	if booked > block:
		return "the examiner is already booked"
	if blocks_left() <= 1:
		return "there's no half shift left to bring them in"
	if calls_left <= 0:
		return "there's no time for another call"
	calls_left -= 1
	booked = block + 1
	answer = {"title": "The examiner", "text": "\"I can be there next half shift. Have them rested, and have them willing.\"", "gives": []}
	return ""


## An interview with the needles running. It takes the whole half day, and it's never read to a jury.
func _polygraph(person: String) -> String:
	var problem := _desk_problem()
	if problem != "":
		return problem
	if booked != block:
		return "call the examiner the half shift before"
	if person not in bringable() or not data.get("polygraph", {}).has(person):
		return "they can't be tested"
	if data["polygraph"][person].has("refuses"):
		return "%s won't sit for it: %s" % [card(person)["title"], data["polygraph"][person]["refuses"]]
	news = []
	talks = {}
	for by: String in setup["detectives"]:
		talks[by] = person
	custody = in_custody(person)
	station = not custody
	testing = person
	booked = -1
	phase = "talk"
	_meet(person)
	_lower(person, "law", rules["cost"]["polygraph_law"], 2)
	_open_with(person)
	court["polygraph"].append({"person": person, "block": block})
	if custody:
		court["custody"].append({"person": person, "block": block, "rights": true})
	return ""


# --- The affidavit ---


func _commit(index: int) -> String:
	if phase not in ["desk", "warrant"] or index >= boards.size():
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


## What the warrant should let them look for, and the card on the board that says it's there. An empty card takes it off the list.
func _want(thing: String, id: String) -> String:
	if draft.is_empty() or not data["wants"].has(thing):
		return "commit a board first"
	if id == "":
		return "" if draft["wants"].erase(thing) else "it isn't on the list"
	if not draft["lines"].any(func(line_: Dictionary) -> bool: return line_["card"] == id):
		return "point to something on the board"
	if not draft["wants"].has(thing) and draft["wants"].size() >= int(rules["search"]["wants"]):
		return "three things is all a judge will read"
	draft["wants"][thing] = id
	return ""


## How much the detectives know. A judge who has said no won't look again until this changes.
func what_is_known() -> int:
	return case_file.size() + results.size() + lifts.size() + matches.values().reduce(func(sum: int, found: Dictionary) -> int: return sum + found.size(), 0)


## Why nobody can ask a judge about this place now, or nothing.
func search_problem(place: String) -> String:
	if phase == "warrant" and place != securing:
		return "you're holding %s" % data["places"][securing]["name"]
	if place not in places and place != securing or not data["places"].get(place, {}).get("search", false):
		return "choose a place to search"
	if blocks_left() <= 0:
		return "there is no time left to serve it"
	if place in finished:
		return "that place has been searched"
	if warrants.has(place):
		return "you already have a warrant for that place"
	if filings.any(func(filing: Dictionary) -> bool: return filing["place"] == place):
		return "the judge is still reading the last one"
	if denied.get(place, -1) == what_is_known():
		return "the judge has said no, and you have nothing new"
	return ""


## Asks a judge for a search warrant. From the desk the answer comes with the next half day, and costs nothing but the wait.
## With somebody holding the place, the judge answers now, and the search follows at once.
func _submit(place: String) -> String:
	if phase not in ["desk", "warrant"] or draft.is_empty():
		return "commit a board first"
	var problem := search_problem(place)
	if problem != "":
		return problem
	if draft["wants"].is_empty():
		return "say what you're looking for"
	var locked := draft.duplicate(true)
	var verdict := Affidavit.judge(self, locked, place)
	var entry := {"kind": "search", "place": place, "block": block, "draft": locked, "approved": verdict["approved"], "words": verdict["words"],
		"wants": verdict["wants"], "struck": verdict["struck"], "overstated": verdict["overstated"], "left_out": Affidavit.left_out(self, locked)}
	draft = {}
	if phase == "desk":
		filings.append({"place": place, "due": block + 1, "known": what_is_known(), "entry": entry})
		return ""
	_answered(entry, what_is_known())
	securing = ""
	if entry["approved"]:
		_serve(place, "")
		answer = {"title": "The judge: yes", "text": "\n".join(entry["words"]), "gives": []}
	else:
		phase = "desk"
		_next_block()
		news.push_front({"title": "The judge: no", "text": "\n".join(entry["words"]), "gives": []})
	return ""


## The judge's answer goes on the record, with whatever the detectives swore to that wasn't so.
func _answered(entry: Dictionary, known: int) -> void:
	submitted.append(entry)
	for line_: Dictionary in entry["overstated"]:
		court["overstated"].append(line_.merged({"block": entry["block"]}))
	for id: String in entry["left_out"]:
		if id not in court["left_out"]:
			court["left_out"].append(id)
	if entry["approved"]:
		warrants[entry["place"]] = entry["wants"]
	else:
		denied[entry["place"]] = known


func _hear_judge() -> void:
	for filing: Dictionary in filings.duplicate():
		if filing["due"] > block:
			continue
		filings.erase(filing)
		var entry: Dictionary = filing["entry"]
		_answered(entry, filing["known"])
		news.push_front({"title": "Warrant for %s: %s" % [data["places"][entry["place"]]["name"], "signed" if entry["approved"] else "refused"], "text": "\n".join(entry["words"]), "gives": []})


# --- The radio in the car ---


## Whether the detectives are out somewhere with the car.
func on_trip() -> bool:
	return phase in ["scene", "warrant"] or phase == "talk" and not phoning and not in_room()


func radio_problem() -> String:
	if not on_trip():
		return "the radio is in the car"
	if radioed:
		return "you've made your call to the District"
	return "there's no time for another call" if calls_left <= 0 else ""


## One call to the District from the car on each trip. Whatever it asks for is done as if it had been asked at the desk.
func _radio(request: Dictionary) -> String:
	var problem := radio_problem()
	if problem != "":
		return problem
	if request["type"] not in rules["radio"] or request["type"] == "arrest" and request["how"] != "apb":
		return "the District can't do that from there"
	by_radio = true
	problem = _apply(request)
	by_radio = false
	if problem != "":
		return problem
	radioed = true
	if not answer.has("varney"):
		answer = {"title": "Sgt. Varney", "text": "\"%s\"%s" % [_varney(request["type"]), "\n\n%s" % answer["text"] if answer.has("text") else ""], "gives": answer.get("gives", [])}
	if request["type"] != "book_polygraph":
		calls_left -= 1
	return ""


## The desk sergeant answers every call from the car, and never the same way twice running.
func _varney(kind: String) -> String:
	var said := _way(rules["varney"][kind], "varney:" + kind)
	_spoken()
	return said


# --- The arrest ---


## Why nobody can go and arrest this person now, or nothing. It never says whether there's probable cause.
func arrest_problem(person: String, how: String) -> String:
	if not at_desk():
		return "not now"
	if not arrest.is_empty():
		return "%s is already under arrest" % card(arrest["person"])["title"]
	if apb != "":
		return "every car is already looking for %s" % card(apb)["title"]
	if person not in case_file or card(person)["kind"] != "person" or not data["people"].has(person):
		return "choose somebody from the Case File"
	if data["people"][person].get("minor", false):
		return "nobody thinks %s did this" % card(person)["title"]
	# The week is over, and it has been stretched once already.
	if released_from.filter(func(old: Dictionary) -> bool: return old["released"] > int(rules["blocks"])).size() > 1:
		return "the lieutenant won't sign for another arrest on this case"
	if how not in ["go", "apb"]:
		return "choose how"
	return "they're standing in front of you" if how == "apb" and person in talks.values() else ""


## Every charge in a case like this is a felony, so it takes probable cause and no paper.
## Going takes both detectives a half day, booking included. A bulletin takes none of their time, and patrol has them by the next one.
func _arrest(person: String, how: String) -> String:
	var problem := arrest_problem(person, how)
	if problem != "":
		return problem
	var last := blocks_left() <= 0
	if how == "apb" and not last:
		apb = person
		answer = {"title": "Sgt. Varney", "text": "\"%s\"" % _varney("arrest"), "gives": [], "varney": true}
		return ""
	_book(person, how, block if last else block + 1)
	_next_block(0 if last else 1)
	return ""


## Booking. Nobody says anything about what there was to arrest them on. The defense may ask about it later.
func _book(person: String, how: String, free: int) -> void:
	arrest = {"person": person, "block": block, "when": time_name(), "how": how, "strength": Affidavit.probable_cause(self, person), "free": free, "prints": not cards.has(person)}
	Forensics.take(self, person, "the arrest", free)
	cards[person]["due"] = mini(cards[person]["due"], free)
	until = free + int(rules["after_arrest"])
	for entry: Dictionary in requests + lab:
		entry["late"] = false


## Two half days after the booking, a judge looks at everything the detectives have by then. With probable cause the person is held.
## Without it they go home with a lawyer, and the case stays open. A judge can't dismiss anything here.
func _first_appearance() -> bool:
	var person: String = arrest["person"]
	if not hearings.is_empty() and hearings.back()["held"]:
		return true
	var held := Affidavit.probable_cause(self, person) != ""
	hearings.append({"person": person, "block": block, "held": held})
	if held:
		return true
	released_from.append(arrest.merged({"released": block}))
	arrest = {}
	until = maxi(int(rules["blocks"]), block)
	for entry: Dictionary in requests + lab:
		if not entry.has("favor"):
			entry["late"] = due_too_late(entry)
	_meet(person)
	people[person]["lawyer"] = true
	people[person]["lawyer_block"] = block
	people[person]["let_go"] = true
	coming.erase(person)
	if not warned.has(person):
		warned[person] = block
	return false


## Phone and bank records can still be read on the last evening. Nothing else can.
func due_too_late(entry: Dictionary) -> bool:
	return entry["due"] > until if entry.has("evening") else too_late(entry["due"])


## The file goes to the State Attorney, by way of a judge. After an arrest it can go early, and it goes when the time is up.
## If it goes early and there isn't enough in it, the time passes anyway, and the judge sees whatever has come in by then.
func _hand_over() -> String:
	if phase != "desk" or arrest.is_empty():
		return "nobody is under arrest"
	if hearings.is_empty() or not hearings.back()["held"]:
		if Affidavit.probable_cause(self, arrest["person"]) == "":
			while not arrest.is_empty() and block < until:
				_next_block()
			if arrest.is_empty():
				return ""
		else:
			_first_appearance()
	phase = "over"
	ending = {"arrested": arrest["person"], "block": arrest["block"], "when": arrest["when"], "handed_over": block}
	Forensics._compare(self)
	return ""


## Opening a place up. It gets a half day of its own, and is worked like the first scene. Somebody who knew what the police had may have cleaned up first.
func _serve(place: String, consent: String) -> void:
	var owner: String = data["place_of"][place]
	var site_info: Dictionary = data["sites"][place]
	var tipped: bool = warned.has(owner) and warned[owner] < (int(arrest["block"]) if in_custody(owner) else block) and site_info.get("cleans", false)
	# Some places change by themselves as time goes by, with nobody having been warned of anything.
	if tipped or site_info.has("cleans_from") and block >= int(site_info["cleans_from"]):
		cleaned.append(place)
	court["searches"].append({"place": place, "block": block, "finds": [], "warned": tipped, "consent": consent, "wants": warrants.get(place, []) if consent == "" else [], "outside": []})
	site = place
	news = []
	roles = {}
	flagged = {}
	# On a trip, whoever is still willing to talk can be interviewed while the other partner searches.
	spoken.assign(talks.values().filter(is_silent))
	talks = {}
	closed = []
	if place not in places:
		places.append(place)
	phase = "briefing"


## Closes the case with nobody under arrest.
func _close() -> String:
	if phase != "desk":
		return "not now"
	if not arrest.is_empty() or apb != "":
		return "there's an arrest on this case"
	phase = "over"
	ending = {"arrested": "", "block": block, "when": time_name()}
	return ""


## What was left behind when the scene was released.
func missed() -> Array:
	return data["items"].keys().filter(func(id: String) -> bool: return not marked.has(id) and data["scene"]["areas"].has(data["items"][id]["area"]))


## What a campaign and the trial would keep. The truth is kept apart, in its own file.
func record() -> Dictionary:
	return {"case": setup["case"], "title": data["title"], "date": data["date"], "detectives": setup["detectives"], "seed": setup["seed"],
		"arrested": ending.get("arrested", ""), "strength": arrest.get("strength", ""), "arrest": arrest.duplicate(), "released": released_from.duplicate(true),
		"affidavits": submitted.duplicate(true), "court": court.duplicate(true), "stances": stances.duplicate(),
		"inventoried": inventoried.duplicate(), "looked": looked.duplicate(), "marked": marked.keys(), "prints": cards.duplicate(true), "results": results.keys(), "missed": missed(), "case_file": case_file.duplicate(), "favors": favors_after(), "opened": false,
		"first_words": first_words.duplicate(true), "told": told.duplicate(true), "replaced": replaced.duplicate(), "press": press, "consents": consents.duplicate()}


## Asking the lab for a little earns a favor for the next case. Asking for everything costs one.
func favors_after() -> int:
	var asked: int = reports.values().reduce(func(sum: int, done: Array) -> int: return sum + done.size(), lab.size())
	if asked > int(rules["lab"]["many"]):
		return maxi(0, favors - 1)
	return favors + (1 if asked > 0 and asked <= int(rules["lab"]["few"]) else 0)
