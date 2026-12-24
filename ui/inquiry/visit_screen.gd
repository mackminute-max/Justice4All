extends "res://ui/inquiry/screen.gd"
## Out on a visit. First the room as a picture, then one person at a time.
## The player chooses a thing they know, and sees what can be done with it here.

const RoomView := preload("res://ui/inquiry/room_view.gd")

var _person := ""  # who the detective is talking to, or "" for the room
var _prop := {}
var _topic := {"section": "topic", "id": ""}
var _statement := ""  # something they said, while choosing what contradicts it
var _from := 0  # first line of the transcript that is still news
var _earlier := false


func _page() -> Control:
	var place: Dictionary = _game.data["places"][_game.visit["place"]]
	var who: String = _game.DETECTIVES[_game.visit["detective"]]["name"]
	var extra := []
	if _person != "":
		extra.append(_action("place", "Back to the room", _go_to.bind("")))
	extra.append(Kit.button("Leave", func() -> void: _main.send_inquiry({"type": "leave"}), false, 17))
	var body := _room() if _person == "" else _interview()
	return Kit.column([_header(place["name"], "%s. %s" % [_game.shift_name(), who], extra), _fill(body)], 12)


# --- The room ---


func _room() -> Control:
	var picture := RoomView.new(self, _game.visit["place"], _prop.get("id", ""), func(prop: Dictionary) -> void:
		_prop = prop
		_build(), _go_to)
	picture.size_flags_stretch_ratio = 2.3
	var side := Kit.column([], 12)
	if _prop.is_empty():
		for entry: Dictionary in _game.transcript.slice(_from):
			side.add_child(_entry(entry))
	else:
		side.add_child(_closer())
	var techniques := _techniques("place")
	if not techniques.is_empty():
		side.add_child(Kit.column(techniques, 6))
	var sheet := _kept(side, "side")
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return Kit.row([picture, sheet], 14)


## A closer look at one thing, and the choice to mark it. Nothing says whether that's worth doing.
func _closer() -> Control:
	var number: int = _entries.number(_prop["card"])
	var parts := []
	if number == 0:
		parts.append(Kit.wrapped(_prop["name"], 20, Kit.INK, Kit.BOLD))
		parts.append(_text(_entries.card(_prop["card"])["text"]))
		parts.append(_action("evidence", "Mark it as evidence", func() -> void:
			_send({"type": "mark", "prop": _prop["id"]}), true))
		if _game.data["places"][_game.visit["place"]]["room"].has("released") and _prop.get("swept", false):
			parts.append(Kit.row([Signs.icon("clock", 16, Color("8a5a00")), Kit.wrapped("The scene is released after this shift. What isn't marked may be gone.", 15, Kit.INK_SOFT)], 7))
	else:
		parts = Notebook.page(self, _prop["card"])
		parts.append(Kit.wrapped("Marked, and in the Case File.", 15, Kit.INK_SOFT))
	return Kit.panel(Kit.column(parts, 8), Kit.PAPER, 16)


# --- One person ---


func _interview() -> Control:
	var state: Dictionary = _game.people[_person]
	var left := Kit.column([Art.portrait(_person, _game.expression(_person), 300, _entries.title(_person)), Kit.wrapped(_entries.title(_person), 20, Kit.WHITE, Kit.BOLD)], 8)
	if state["lawyer"]:
		left.add_child(Kit.wrapped("Asked for a lawyer. You won't get another word.", 15, Signs.BAD, Kit.BOLD))
	elif state["patience"] <= 0:
		left.add_child(Kit.wrapped("Done talking for now. Come back in a later shift, with something new.", 15, Signs.BAD, Kit.BOLD))
	else:
		var dots := _dots(state["patience"])
		var line := PanelContainer.new()
		line.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		line.add_child(dots)
		_tips.attach(line, "term:patience")
		left.add_child(line)
	for technique: Control in _techniques("person"):
		left.add_child(technique)
	var side := _kept(left, "person")
	side.custom_minimum_size.x = 214
	side.size_flags_horizontal = Control.SIZE_FILL
	var middle := Kit.column([_answer(), _choice()], 12)
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := [side, middle]
	if not _game.is_done(_person):
		var book := Notebook.build(self, _topic, {"kinds": ["topic", "person", "evidence", "statement"], "usable": _usable, "dark": true, "page": false})
		book.custom_minimum_size.x = 430
		row.append(book)
	return Kit.row(row, 14)


## What they just said. Older answers wait behind a button.
func _answer() -> Control:
	var words := Kit.column([], 14)
	var mine: Array = _game.transcript.filter(func(entry: Dictionary) -> bool: return entry["who"] == _person)
	var latest: Array = _game.transcript.slice(_from)
	var shown := mine if _earlier else latest.filter(func(entry: Dictionary) -> bool: return entry["who"] in ["", _person])
	if shown.is_empty():
		var said: Array = _entries.said_by(_person)
		words.add_child(_text(_game.data["people"][_person]["look"], 18, Kit.INK, Kit.TYPED, _person))
		if not said.is_empty():
			words.add_child(Kit.wrapped("What they've told you so far is under Statements.", 15, Kit.INK_SOFT))
	for entry: Dictionary in shown:
		words.add_child(_entry(entry, false))
	if mine.size() > latest.size() or _earlier:
		words.add_child(Kit.row([Kit.button("Only the latest" if _earlier else "Earlier answers", func() -> void:
			_earlier = not _earlier
			_build(), false, 14)]))
	var sheet := Kit.panel(_kept(words, "answer"), Kit.PAPER, 18)
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return sheet


func _entry(entry: Dictionary, paper := true) -> Control:
	var parts := []
	if entry["said"] != "":
		parts.append(Kit.wrapped(entry["said"], 15, Kit.INK_SOFT, Kit.BODY if entry["who"] != "" else Kit.BOLD))
	parts.append(_text(entry["text"], 18))
	if entry["tag"] != "":
		var bad: bool = entry["tag"] != "Their story breaks"
		parts.append(Kit.row([Signs.icon("broken" if not bad else "shown", 16, Color("a33a28") if bad else Color("1d6b3c")), Kit.wrapped(entry["tag"] + ".", 15, Color("a33a28") if bad else Color("1d6b3c"), Kit.BOLD)], 7))
	if not entry["gives"].is_empty():
		parts.append(Kit.row([Signs.icon("new", 15, Color("c8412b")), LinkText.items(_tips, entry["gives"], 15, Color("1f6f66"))], 7))
	var body := Kit.column(parts, 6)
	return Kit.panel(body, Kit.PAPER, 14) if paper else body


## The thing the player picked, and everything that can be done with it here.
func _choice() -> Control:
	var id: String = _topic["id"]
	var parts := []
	if _game.is_done(_person):
		return Kit.column([], 0)
	if _statement != "":
		parts.append(Kit.row([Signs.icon("statement", 17), _text(_entries.card(_statement)["text"], 16, Kit.WHITE, Kit.TYPED, _person)], 8))
		if id == "" or id == _statement:
			parts.append(Kit.wrapped("Now choose what contradicts it.", 16, Signs.INVESTIGATION, Kit.BOLD))
		else:
			parts.append(Kit.row([Signs.icon(_entries.card(id)["kind"], 17), _text(_entries.card(id)["text"], 16, Kit.WHITE, Kit.BODY, _person)], 8))
		var line := []
		if id != "" and id != _statement and _game.check_confront(_person, _statement, id) == "":
			line.append(_action("broken", "Confront", func() -> void: _send({"type": "confront", "person": _person, "statement": _statement, "card": id}), true, [_dots(_game.BAD_CONFRONT_COST, Color("7a2416"), true)]))
		line.append(Kit.button("Never mind", func() -> void:
			_statement = ""
			_topic["id"] = ""
			_build(), false, 15))
		parts.append(Kit.flow(line, 8))
	elif id == "":
		parts.append(Kit.wrapped("Choose something to bring up.", 16, Kit.MUTED))
	else:
		var info: Dictionary = _entries.card(id)
		parts.append(Kit.row([Signs.icon(info["kind"], 17), Kit.wrapped(info["title"], 17, Kit.WHITE, Kit.BOLD)], 8))
		parts.append(_text(info["text"], 15, Kit.WHITE, Kit.BODY, _person))
		parts.append(Kit.flow(_ways(id, info), 8))
	return Kit.panel(Kit.column(parts, 8), Kit.PANEL, 14)


func _ways(id: String, info: Dictionary) -> Array:
	var ways := []
	var own: bool = info.get("by", "") == _person
	var cost := func() -> Array: return [_dots(1)]
	if _game.check_talk("ask", _person, id) == "":
		var shows: bool = _game.reveals(_person, id)
		var label := "Ask about it"
		match info["kind"]:
			"person": label = "Ask about them"
			"evidence": label = "Show it"
			"statement": label = "Tell them"
		ways.append(_action("shown" if shows else "talk", label, _talk.bind("ask", id), not own and not shows, cost.call()))
	if _game.check_talk("pin", _person, id) == "":
		var label := "Pin down a detail"
		if own:
			label = "Ask how they know"
		elif info["kind"] == "person":
			label = "Ask when they last met"
		ways.append(_action("pinned", label, _talk.bind("pin", id), own, cost.call()))
	if own and id in _game.standing_statements(_person):
		ways.append(_action("broken", "Challenge it", func() -> void:
			_statement = id
			_topic["id"] = ""
			_topic["section"] = "evidence"
			_build()))
	elif _game.reveals(_person, id):
		var open: Array = _game.standing_statements(_person).filter(func(s: String) -> bool: return _game.check_confront(_person, s, id) == "")
		if not open.is_empty():
			ways.append(Kit.label("Use it against", 15, Kit.MUTED))
			for statement: String in open:
				ways.append(_action("broken", _entries.title(statement), func() -> void:
					_statement = statement
					_build()))
	return ways


func _usable(id: String) -> bool:
	if _statement != "":
		return _game.check_confront(_person, _statement, id) == ""
	if id in _game.standing_statements(_person):
		return true
	return _game.check_talk("ask", _person, id) == "" or _game.check_talk("pin", _person, id) == "" \
		or _game.reveals(_person, id) and _game.standing_statements(_person).any(func(s: String) -> bool: return _game.check_confront(_person, s, id) == "")


## Only the techniques that would work right now.
func _techniques(at: String) -> Array:
	var detective: String = _game.visit["detective"]
	var out := []
	for id: String in _game.techniques[detective]:
		var info: Dictionary = _game.TECHNIQUES[id]
		if info["at"] != at or _game.technique_problem(detective, id, _person) != "" or (at == "person" and _game.is_done(_person) and id != "calm"):
			continue
		var gain := [Kit.label("+", 16, Kit.WHITE, Kit.BOLD), _dots(_game.CALM_PATIENCE, Signs.GOOD)] if id == "calm" else []
		var act := _action("technique", info["name"], func() -> void:
			_send({"type": "technique", "detective": detective, "technique": id, "person": _person}), false, gain)
		(act.get_child(0) as Control).tooltip_text = info["text"]
		out.append(act)
	return out


# --- Input ---


func _go_to(person: String) -> void:
	_person = person
	_prop = {}
	_statement = ""
	_topic = {"section": "topic", "id": ""}
	_from = _game.transcript.size()
	_earlier = false
	_build()


func _talk(verb: String, id: String) -> void:
	_send({"type": verb, "person": _person, "card": id})


func _send(command: Dictionary) -> void:
	_from = _game.transcript.size()
	if not _main.send_inquiry(command, false):
		_from = 0
	_earlier = false
	_statement = ""
	_topic["id"] = ""
	if command["type"] == "technique":
		_prop = {}
	_build()
