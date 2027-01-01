extends "res://ui/look/table.gd"
## Runs one investigation on the screen, from the crime to the day the file goes to the State Attorney: what is showing, the Case File, and the save.

const OPENING := "res://data/campaign/opening.json"

const Affidavit := preload("res://src/investigation/affidavit.gd")
const AskInSheet := preload("res://ui/case/ask_in_sheet.gd")
const AffidavitSheet := preload("res://ui/case/affidavit_sheet.gd")
const BoardSide := preload("res://ui/case/board_side.gd")
const CaseFile := preload("res://ui/look/case_file.gd")
const Catalog := preload("res://src/io/catalog.gd")
const EndScreen := preload("res://ui/case/end_screen.gd")
const Flags := preload("res://ui/look/flags.gd")
const HubScreen := preload("res://ui/case/hub_screen.gd")
const Investigation := preload("res://src/investigation/investigation.gd")
const LabSheet := preload("res://ui/case/lab_sheet.gd")
const Linked := preload("res://ui/look/linked.gd")
const NotebookSheet := preload("res://ui/case/notebook_sheet.gd")
const Pages := preload("res://ui/case/pages.gd")
const PhotoSheet := preload("res://ui/case/photo_sheet.gd")
const ReportScreen := preload("res://ui/case/report_screen.gd")
const RadioSheet := preload("res://ui/case/radio_sheet.gd")
const RoomView := preload("res://ui/case/room_view.gd")
const RollCallScreen := preload("res://ui/case/roll_call_screen.gd")
const Squad := preload("res://src/investigation/squad.gd")
const SquadScreen := preload("res://ui/case/squad_screen.gd")
const Summary := preload("res://src/investigation/summary.gd")
const SummarySheet := preload("res://ui/case/summary_sheet.gd")
const SceneScreen := preload("res://ui/case/scene_screen.gd")
const TalkScreen := preload("res://ui/case/talk_screen.gd")

const CASE := "starlite"
const VERSIONS := ["", "b", "m"]  # who did it changes with the telling, and so does some of what's there to find
const NUMBERED := ["m", "", "b"]  # the number Test tools shows for each telling is its place here, counting from 1
const TABS := {"People": ["person"], "Places": [], "Evidence": ["evidence"], "Statements": ["statement"], "Records": ["record"], "Subjects": ["topic", "personal"]}

signal to_court(investigation: RefCounted)

var inv: Investigation  # null until two detectives have been chosen
var data: Dictionary
var telling := "any"  # a particular one can be asked for, for testing
var saves := SafeSave.new(CASE)
## What the player has open and has already seen. Saved with the case, and never read by the rules.
var view := {}
## The filters on the lists, while the Case File or notebook stays open.
var list_memory := {}
var _queue: Array = []  # comic pages still to play, each {pages, last}
var _tying := {}  # {card, to}: something being pinned to the board


func has_save() -> bool:
	return saves.exists()


## A new game: the opening, and then the first case, which comes in that night.
func open_game() -> void:
	data = Investigation.load_case(CASE)
	inv = null
	view = _fresh()
	play(Pages.opening(opening()), "That night", start.bind(true))


static func opening() -> Dictionary:
	return Catalog.load_json(OPENING)


## The first case. In a new game, roll call waits until the night's half shift is over.
func start(campaign := false) -> void:
	data = Investigation.load_case(CASE)
	inv = null
	view = _fresh()
	view["roll_call"] = campaign
	play(Pages.intro(data), "Read the report", func() -> void: show_screen(ReportScreen.new(self)))


static func _fresh() -> Dictionary:
	return {"who": "", "area": "", "at": "", "topic": "", "news": -1, "open": "", "board": 0, "versions": {}, "summaries": {}, "read": {}, "finds": {}, "sorts": {}, "squad": {}}


## Puts the two detectives' last names where something read out at the District has room for them.
func with_names(words: String, two: Array) -> String:
	var last := func(id: String) -> String: return str(_rules()["detectives"][id]["name"]).get_slice(" ", 1)
	return words.format({"first": last.call(two[0]), "second": last.call(two[-1])})


## The case begins when two detectives have been picked.
## Nobody is told which telling of the case this is.
func send_out(detectives: Array) -> void:
	var version: String = VERSIONS.pick_random() if telling == "any" else telling
	inv = Investigation.new({"case": CASE, "detectives": detectives, "seed": randi() % 100000, "version": version, "events": true})
	data = inv.data
	view["who"] = detectives[0]
	for id: String in inv.case_file:
		view["read"][id] = true
	_queue = []
	_squad("start", 0)
	_queue.append({"pages": Pages.arrival(inv), "last": "Go in"})
	save()
	refresh()


func resume() -> bool:
	var found: Variant = saves.read(func(saved: Variant) -> Variant:
		if saved is not Dictionary or not saved.has("commands") or not saved.has("setup"):
			return null
		var whole: Dictionary = Catalog.integers(saved)
		var game: Variant = Investigation.restore(whole)
		if game != null:
			view = _fresh().merged(whole.get("view", {}), true)
		return game)
	if found == null:
		saves.clear()
		return false
	inv = found
	data = inv.data
	_queue = []
	# Closed before roll call was over: it's read again.
	if view.get("roll_call", false) and inv.block > 0 and inv.phase != "over":
		_roll_call()
	refresh()
	return true


func can_save() -> bool:
	return inv != null


func save() -> bool:
	return saves.write(inv.to_save().merged({"view": view}))


func snapshot() -> Dictionary:
	return {"kind": "case", "data": inv.to_save().merged({"view": view}), "label": "%s. %s" % [inv.data["title"], inv.time_name()]}


## Sends a command and saves. A second click on the same button carries the same count and is refused.
func send(command: Dictionary, stay := false) -> bool:
	var before := {"phase": inv.phase, "block": inv.block, "commands": inv.commands.size(), "site": inv.site, "arrest": inv.arrest.is_empty(), "hearings": inv.hearings.size()}
	command["at"] = inv.commands.size()
	var error := inv.dispatch(command)
	if error != "":
		note("Not now", error.left(1).to_upper() + error.substr(1) + ".")
		return false
	_after(command, before)
	save()
	if not stay or not _queue.is_empty():
		refresh()
	return true


## Lines up the comic pages a command has earned.
func _after(command: Dictionary, before: Dictionary) -> void:
	match command["type"]:
		"release":
			if before["site"] == inv.data["scene"]["place"]:
				_queue.append({"pages": Pages.release(), "last": "Proceed"})
			view["area"] = ""
			view["last_area"] = ""
		"consent_search":
			_queue.append({"pages": Pages.consent(inv, command["place"]), "last": "Go in"})
		"call":
			view["who"] = command["by"]
			view["topic"] = ""
		"go":
			view["who"] = inv.talks.keys()[0]
			view["topic"] = ""
			if inv.custody:
				_queue.append({"pages": Pages.interrogation(inv, inv.talks.values()[0]), "last": "Sit down"})
			else:
				_squad("car", inv.block)
		"sit_down":
			view["who"] = inv.talks.keys()[0]
			view["topic"] = ""
			view["open"] = ""
			_queue.append({"pages": Pages.sits_down(inv, command["person"]), "last": "Sit down"})
		"end_talk": _end_of_talk(command["person"])
		"secure":
			view["open"] = ""
			_queue.append({"pages": Pages.secured(inv, command["place"]), "last": "Proceed"})
		"serve": _queue.append({"pages": Pages.warrant(inv, command["place"]), "last": "Go in"})
		"submit":
			if inv.phase == "briefing":
				_queue.append({"pages": Pages.warrant(inv, command["place"]), "last": "Go in"})
	# A bulletin can bring somebody in at the end of anything.
	if before["arrest"] and not inv.arrest.is_empty():
		_queue.append({"pages": Pages.arrest(inv), "last": "Proceed"})
	if inv.block != before["block"]:
		_squad("end", before["block"])
	for hearing: Dictionary in inv.hearings.slice(before["hearings"]):
		_queue.append({"pages": Pages.first_appearance(inv, hearing), "last": "Proceed"})
	if command["type"] == "hand_over" and inv.phase == "over":
		_queue.append({"pages": Pages.handed_over(inv), "last": "Close the folder"})
	if inv.phase == "over":
		if inv.arrest.is_empty():
			_queue.append({"pages": Pages.unsolved(inv), "last": "Proceed"})
	elif inv.block != before["block"]:
		view["open"] = ""
		_queue.append({"time": inv.time_name(), "below": Pages.time_left(inv)})
		if view.get("roll_call", false):
			_roll_call()
		_squad("start", inv.block)


## How an interview ended, and then a page of what was said in it that was new.
func _end_of_talk(person: String) -> void:
	var state: Dictionary = inv.people[person]
	var here: Array = state["log"].filter(func(entry: Dictionary) -> bool: return entry["block"] == inv.block)
	if state["flags"].has("confessed") and not view["versions"].has("tape:" + person):
		view["versions"]["tape:" + person] = true
		_queue.append({"pages": Pages.admission(inv, person), "last": "Proceed"})
	if state["lawyer"] and not here.is_empty():
		_queue.append({"pages": Pages.wants_lawyer(inv, person), "last": "Proceed"})
	if inv.walked_out(person):
		_queue.append({"pages": Pages.walks_out(inv, person), "last": "Proceed"})
	if Summary.has(inv, person):
		var before: Dictionary = view["summaries"].get(person, {"log": 0, "broken": 0})
		var page := Summary.since(inv, person, before)
		if not Summary.is_empty(page):
			_queue.append({"summary": page, "person": person, "first": int(before["log"]) == 0})
			view["summaries"][person] = Summary.mark(inv, person)


## The morning after the case comes in: Park's two panels, and then the sheet.
func _roll_call() -> void:
	var sheet: Dictionary = opening()["roll_call"].duplicate(true)
	sheet["notes"][0] = with_names(sheet["notes"][0], inv.setup["detectives"])
	for id: String in sheet["remark"]:
		if id in inv.setup["detectives"]:
			sheet["remark"] = sheet["remark"][id]
			break
	for event: Dictionary in inv.events:
		if event["from"] == inv.block:
			sheet["notes"].insert(1, event["roll_call"])
	_queue.append({"pages": [{"title": "Roll call", "note": "", "panels": sheet["panels"]}], "last": "Roll call"})
	_queue.append({"roll_call": sheet})


func _dismissed() -> void:
	view["roll_call"] = false
	save()
	refresh()


## Lines up what somebody on the squad has to ask, if anybody does, or what the two of them talk about on the way somewhere.
func _squad(at: String, block: int) -> void:
	var scene := Squad.pick(inv, at, block, view["squad"])
	if not scene.is_empty():
		view["squad"][scene["id"]] = -1
		_queue.append({"squad": scene.merged({"block": block})})


## Anybody on the squad, whether or not they're on this case: {name, ...}.
func squad(id: String) -> Dictionary:
	return inv.rules["detectives"].get(id, inv.rules["squad"].get(id, {}))


func refresh() -> void:
	if not _queue.is_empty():
		var next: Dictionary = _queue.pop_front()
		if next.has("roll_call"):
			show_screen(RollCallScreen.new(self, next["roll_call"], _dismissed))
			return
		if next.has("summary"):
			var page := SummarySheet.new(self, next["person"], next["summary"], next["first"])
			page.finished.connect(refresh)
			show_screen(page)
			return
		if next.has("time"):
			pass_time(next["time"], next["below"], refresh)
			return
		if next.has("squad"):
			show_screen(SquadScreen.new(self, next["squad"], refresh))
			return
		play(next["pages"], next["last"], refresh)
		return
	match inv.phase:
		"briefing": show_screen(SceneScreen.new(self))
		"scene":
			if inv.roles.get(view["who"], "") == "canvass" and inv.talks.has(view["who"]):
				show_screen(TalkScreen.new(self))
			else:
				show_screen(SceneScreen.new(self))
		"talk":
			if not inv.talks.has(view["who"]) or inv.talks[view["who"]] in inv.closed:
				for by: String in inv.talks:
					if inv.talks[by] not in inv.closed:
						view["who"] = by
						view["topic"] = ""
			show_screen(TalkScreen.new(self))
		"desk", "warrant": show_screen(HubScreen.new(self))
		"over": show_screen(EndScreen.new(self))


# --- Names and words ---


func when() -> String:
	return inv.time_name().replace(", ", " / ")


func first_name(by: String) -> String:
	return str(inv.detective(by)["name"]).get_slice(" ", 0)


func title_of(id: String) -> String:
	if inv.data["places"].has(id):
		return inv.data["places"][id]["name"]
	if inv.rules["detectives"].has(id):
		return inv.detective(id)["name"]
	# Before anybody has examined or collected something, it only has the name on the room's list.
	if inv.is_item(id) and id not in inv.case_file:
		return inv.data["items"][id]["seen"]
	return inv.card(id)["title"]


func explain(term: String) -> void:
	var words: Array = _rules()["terms"][term]
	note(words[0], words[1])


func _rules() -> Dictionary:
	return inv.rules if inv != null else Catalog.load_json("res://data/investigation/rules.json")


## Text with its known names and terms underlined. Only names that are already in the file.
func linked(text: String, points: float, except := "") -> Control:
	var links := {}
	for term: String in _rules()["terms"]:
		links[term] = "term:" + term
	var known: Array = inv.topics() if inv != null else data["start"]
	for id: String in known:
		if data["cards"][id]["kind"] == "person" and id != except:
			links[str(data["cards"][id]["title"]).to_lower()] = id
	for id: String in data["places"]:
		if id != except and (inv != null and id in inv.places or data["places"][id].get("known", false)):
			links[str(data["places"][id]["name"]).to_lower()] = id
	return Linked.make(text, points, links, peek)


## Explains a name or a term where it stands.
func peek(id: String) -> void:
	if id.begins_with("term:"):
		explain(id.trim_prefix("term:"))
	elif inv == null:
		var info: Dictionary = data["places"].get(id, data["cards"].get(id, {}))
		note(info.get("name", info.get("title", "")), info["text"])
	else:
		note(title_of(id), inv.data["places"][id]["text"] if inv.data["places"].has(id) else inv.text_of(id), [{"text": "Open the notebook" if away() else "Open in the Case File", "fill": Look.TEAL, "call": file_at.bind(id)}])


# --- The Case File ---


## The folder stays at the District. Anywhere else, the detectives have their notebook.
func away() -> bool:
	return inv != null and (inv.phase in ["briefing", "scene"] or inv.phase == "talk" and not inv.in_room() and not inv.phoning)


func file_name() -> String:
	return "Notebook" if away() else "Case File"


func _notebook(start_at: String) -> NotebookSheet:
	var book := NotebookSheet.new(self, start_at)
	book.closed.connect(func() -> void:
		list_memory = {}
		close_sheet()
		if screen.has_method("_build"):
			screen._build())
	return book


func open_file() -> void:
	if inv == null:
		note("Case File", "It's empty until somebody goes to the scene.")
		return
	file_at(view.get("page", ""))


func file_at(id: String) -> void:
	if away():
		open_sheet(_notebook(id))
		return
	var file := _file("Case File", func(_id: String) -> bool: return true, id)
	file.actions = _actions
	file.flag_to = func(card: String, key: String) -> void: file_send(Flags.command(inv, card, key), card)
	file.left_title = "The board"
	file.left = BoardSide.new(self, id)
	if inv.phase in ["desk", "warrant"]:
		file.close_text = "Back to work"
	open_sheet(file)


## Opens the Case File, or the notebook, to choose something. `fits` says what may be chosen, `text` names the button and `picked` gets the card.
func choose(title: String, fits: Callable, text: String, picked: Callable, start_at := "") -> void:
	if away():
		var book := _notebook(start_at)
		book.title = title
		book.fits = fits
		book.picked = func(id: String) -> void:
			close_sheet()
			picked.call(id)
		open_sheet(book)
		return
	var file := _file(title, fits, start_at)
	file.actions = func(id: String) -> Array:
		return [{"text": text, "fill": Look.CORAL, "call": func() -> void:
			close_sheet()
			picked.call(id)}]
	file.left_title = "The board"
	file.left = BoardSide.new(self, "")
	open_sheet(file)


func _file(title: String, fits: Callable, start_at: String) -> CaseFile:
	var file := CaseFile.new()
	file.title = title
	file.lines = ["%s / %s" % [inv.data["number"], inv.data["title"].to_upper()], "%s. %s" % [inv.time_name(), _left()], "Detectives %s" % " and ".join(inv.setup["detectives"].map(func(by: String) -> String: return title_of(by).get_slice(" ", 1)))]
	for name_: String in TABS:
		var ids: Array = inv.topics().filter(func(id: String) -> bool: return inv.card(id)["kind"] in TABS[name_] and fits.call(id))
		if name_ == "Places":
			ids = inv.places.filter(fits)
		file.tabs.append({"name": name_, "ids": ids})
	file.entry = _entry
	file.words = func(id: String, text: String) -> Control: return linked(text, 15, id)
	file.opened = func(id: String) -> void:
		view["page"] = id
		view["read"][id] = true
	file.mark = _mark
	file.flags = func(id: String) -> Dictionary: return Flags.state(inv, id)
	file.sorts = view["sorts"]
	file.sorts_changed = save
	file.memory = list_memory
	file.show_tab(0)
	for i in file.tabs.size():
		if start_at in file.tabs[i]["ids"]:
			file.show_tab(i, start_at)
	file.closed.connect(func() -> void:
		_tying = {}
		list_memory = {}
		close_sheet()
		if screen.has_method("_build"):
			screen._build())
	return file


func _left() -> String:
	var left := inv.blocks_left()
	return "No time left." if left <= 0 else "%d half shift%s left." % [left, "" if left == 1 else "s"]


func taken_back(id: String) -> bool:
	return not inv.data["places"].has(id) and inv.card(id)["kind"] == "statement" and (inv.replaced.has(id) or id in inv.people.get(inv.card(id)["by"], {}).get("broken", []))


func _mark(id: String) -> String:
	if not view["read"].has(id) and not inv.data["places"].has(id):
		return "dot"
	if taken_back(id):
		return "no"
	if inv.requests.any(func(entry: Dictionary) -> bool: return entry["card"] == id):
		return "clock"
	return "pin" if inv.on_board(view["board"], id) or inv.boards[view["board"]]["subject"] == id else ""


func _about_place(id: String) -> Array:
	if id in inv.finished:
		return ["It has been searched."]
	if inv.warrants.has(id):
		return ["You have a warrant for it. It covers: %s." % ", ".join(inv.warrants[id].map(func(thing: String) -> String: return str(inv.data["wants"][thing]["name"]).to_lower()))]
	if inv.filings.any(func(filing: Dictionary) -> bool: return filing["place"] == id):
		return ["A judge is reading the application."]
	if inv.consents.has(id):
		return ["%s says you can look around." % title_of(inv.consents[id])]
	return ["To ask for a search, tie something on the board to this place."] if inv.data["places"][id]["search"] else []


func _entry(id: String) -> Dictionary:
	if inv.data["places"].has(id):
		return {"kicker": "Place", "title": title_of(id), "text": inv.data["places"][id]["text"], "notes": _about_place(id)}
	var info := inv.card(id)
	var notes := []
	var words := inv.text_of(id)
	var from := ""
	var entry := {}
	match info["kind"]:
		"person":
			entry["panel"] = {"person": [id, inv.expression(id)], "see": "%s\n%s" % [info["title"], inv.expression(id)]}
			var said: Array = inv.case_file.filter(func(other: String) -> bool: return inv.card(other).get("by", "") == id)
			if not said.is_empty():
				notes.append("What they've said: %s." % ", ".join(said.map(func(other: String) -> String: return inv.card(other)["title"])))
			if inv.told.has(id):
				notes.append("What you've shown or told them: %s." % ", ".join(inv.told[id].map(func(entry: Dictionary) -> String: return inv.card(entry["card"])["title"] + (" (a bluff)" if entry["claimed"] else ""))))
			if inv.cards.has(id):
				notes.append("Fingerprints on file, from %s." % inv.cards[id]["how"])
			if id in inv.court["witnesses"]:
				notes.append("On the witness list.")
			if inv.data["people"].get(id, {}).get("phone", "") == "only":
				notes.append("Can be reached by telephone.")
			if inv.in_custody(id):
				notes.append("Under arrest since %s." % inv.arrest["when"])
			elif inv.coming.has(id):
				notes.append("Has said they'll come in and talk.")
			elif inv.apb == id:
				notes.append("Every patrol car is looking for them.")
			if inv.people.get(id, {}).get("lawyer", false):
				notes.append("Has asked for a lawyer. No more questions.")
		"statement":
			from = title_of(info["by"])
			words = "\"%s\"" % info["text"]
			notes.append_array(_wording(id))
		"evidence":
			if info.has("lineup"):
				entry["picture"] = func(area: Vector2) -> Control: return _six(info["lineup"], area)
			elif inv.is_item(id):
				entry["picture"] = func(area: Vector2) -> Control: return RoomView.photo(inv, id, info["title"], area)
				if id in inv.waiting_at_lab():
					notes.append("The lab has it.")
				elif inv.released and not inv.marked.has(id):
					notes.append("Only the photograph. It stayed where it was.")
	return entry.merged({"kicker": {"person": "Person", "evidence": "Evidence", "statement": "Statement", "record": "Record", "personal": "Something personal"}.get(info["kind"], "Subject"),
		"title": info["title"], "from": from, "number": inv.number(id), "floor": inv.data["items"].get(id, {}).get("floor", false), "text": words, "notes": notes})


## Six faces on a card, with the one in question somewhere among them.
func _six(person: String, area: Vector2) -> Control:
	var others: Array = ["dolan", "grant", "salas", "ortega", "blake"]
	others.insert(absi(person.hash()) % 6, person)
	var grid := GridContainer.new()
	grid.columns = 3
	var cell := Vector2((area.x - 8) / 3, (area.y - 4) / 2)
	for i in others.size():
		grid.add_child(Look.portrait(others[i], "calm", "Number %d" % (i + 1), cell))
	grid.custom_minimum_size = area
	return grid


## Who asked, when, what this person had been shown by then, and what became of the statement.
func _wording(id: String) -> Array:
	var notes := []
	var first: Dictionary = inv.first_words.get(id, {})
	if first.is_empty():
		notes.append("Said by %s." % title_of(inv.card(id)["by"]))
	else:
		notes.append("Said by %s to %s, %s." % [title_of(inv.card(id)["by"]), title_of(first["by"]), inv.name_of_time(first["block"])])
		if not first["shown"].is_empty():
			notes.append("Before saying it, they had been shown or told: %s." % ", ".join(first["shown"].map(func(card: String) -> String: return title_of(card))))
	if inv.replaced.has(id):
		notes.append("Changed later to: \"%s\" Both stay on file." % inv.card(inv.replaced[id])["text"])
	elif taken_back(id):
		notes.append("They've taken this back. It stays on file.")
	for older: String in inv.replaced:
		if inv.replaced[older] == id:
			notes.append("Before that, they said: \"%s\"" % inv.card(older)["text"])
	return notes


## What can be done with a page of the Case File.
func _actions(id: String) -> Array:
	var out := []
	var place: bool = inv.data["places"].has(id)
	var kind: String = "place" if place else inv.card(id)["kind"]
	if place and (id == inv.data["scene"]["place"] or id in inv.finished):
		out.append({"text": "Scene photos", "call": func() -> void: open_sheet(PhotoSheet.new(self, file_at.bind(id), id))})
	if place and inv.phase == "desk" and inv.warrants.has(id) and id not in inv.finished and inv.blocks_left() > 0:
		out.append({"text": "Serve the warrant", "fill": Look.CORAL, "call": func() -> void: send({"type": "serve", "place": id})})
	elif place and inv.phase == "desk" and inv.consents.has(id) and id not in inv.finished and inv.blocks_left() > 0:
		out.append({"text": "Search it", "fill": Look.CORAL, "call": func() -> void: send({"type": "consent_search", "place": id})})
	if kind == "person" and inv.phase == "desk" and inv.blocks_left() > 0 and id in inv.reachable():
		out.append({"text": "Go and talk", "fill": Look.PAPER, "call": func() -> void:
			view["open"] = "arrive"
			view["at"] = inv.where_is(id)
			view["plan"] = {}
			for by: String in inv.setup["detectives"]:
				view["plan"][by] = id
			show_screen(HubScreen.new(self))})
	if kind == "person" and Summary.has(inv, id) and not Summary.is_empty(Summary.whole(inv, id)):
		out.append({"text": "Interview summary", "call": func() -> void:
			var page := SummarySheet.new(self, id, Summary.whole(inv, id), true, "Back to the file")
			page.finished.connect(file_at.bind(id))
			open_sheet(page)})
	if inv.phase not in ["desk", "warrant"]:
		return out
	if inv.phase == "desk" and kind in ["person", "statement"] and inv.blocks_left() > 0:
		if inv.requested.has(id):
			var waiting: bool = inv.requests.any(func(entry: Dictionary) -> bool: return entry["card"] == id)
			if waiting:
				out.append_array(favor("records", id, file_at.bind(id)))
			else:
				out.append({"text": "Ask Records", "why": "Records has answered."})
		else:
			out.append({"text": "Ask Records", "call": func() -> void: file_send({"type": "records", "card": id}, id), "why": "" if inv.requests_left > 0 else "Records takes two requests a day."})
	if inv.phase == "desk" and inv.is_item(id) and inv.marked.has(id):
		out.append({"text": "Lab requests", "fill": Look.TEAL, "call": func() -> void: open_sheet(LabSheet.new(self, id))})
	if place or kind == "topic":
		return out
	var board: Dictionary = inv.boards[view["board"]]
	if id != board["subject"]:
		out.append({"text": "Pin to the board", "fill": Look.CORAL, "call": func() -> void:
			_tying = {"card": id}
			file_at(id)})
		if kind == "person" and not inv.on_board(view["board"], id):
			out.append({"text": "Make them the subject", "call": func() -> void: file_send({"type": "board_subject", "board": view["board"], "subject": id}, id)})
	for entry: Dictionary in board["pins"]:
		if entry["card"] == id:
			out.append({"text": "Take down: %s" % inv.rules["relations"][entry["rel"]]["name"], "fill": Look.PAPER, "call": func() -> void: file_send({"type": "unpin", "board": view["board"], "card": id, "to": entry["to"]}, id)})
	return out


## Sends something from inside the Case File, and opens the same page again.
func file_send(command: Dictionary, id: String) -> void:
	if send(command, true):
		file_at(id)


## The button that spends a favor, if one can help.
func favor(desk: String, id: String, after: Callable) -> Array:
	for entry: Dictionary in inv.lab + inv.requests:
		if entry.get("item", entry.get("card")) == id and entry.has("favor"):
			return [{"text": "Call in a favor", "why": "They've promised it for the next half shift."}]
	var why := inv.favor_problem()
	return [{"text": "Call in a favor", "why": "" if why == "" else why.left(1).to_upper() + why.substr(1) + ".", "call": func() -> void:
		note("Use a favor?", "%s comes back in the next half shift. The District has %d favor%s left, and the next case may need them more." % [title_of(id), inv.favors, "" if inv.favors == 1 else "s"],
			[{"text": "Make the call", "call": func() -> void:
				if send({"type": "favor", "desk": desk, "card": id}, true):
					after.call()}])}]
