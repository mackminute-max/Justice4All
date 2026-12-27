extends "res://ui/inquiry/screen.gd"
## The District between visits. The Case File is open on the desk: choose a page, and see what can be done with it.
## The theory board stays beside it.

const SLOT_WORDS := {"window": "At the window", "car": "In the sedan", "others": "Not somebody else"}

var _desk: Dictionary  # what the player was looking at, kept by main between screens


func _init(main: Control) -> void:
	super(main)
	_desk = main.desk


func _page() -> Control:
	if _desk["shift"] != _game.shift:
		_desk["shift"] = _game.shift
		_desk["news"] = 0
	var left: int = _game.shifts_left()
	var end := Kit.button("End shift" if left > 0 else "Finish the case", _ask_end, _game.available.is_empty(), 17)
	var line := "%s. %s." % [_game.shift_name(), Signs.capital(Signs.count(left, "shift")) + " left after this one" if left > 0 else "The last shift"]
	var body: Control
	if _desk["news"] < _game.news.size():
		body = _news()
	elif _desk["search"] != "":
		body = _warrant()
	elif _desk["returned"] and not _game.returned.is_empty():
		body = _returned()
	else:
		var book := Notebook.build(self, _desk["book"], {"kinds": Signs.SECTIONS.keys(), "actions": _actions, "marks": _marks, "dark": true,
			"empty": "Choose a page to see what you can do with it."})
		book.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body = Kit.row([book, _board()], 14)
	return Kit.column([_top("The District", line, [end]), _team(), _fill(body)], 12)


## The Case File is already open here, so its button isn't needed.
func _top(title: String, line: String, extra: Array) -> Control:
	var head := _header(title, line, extra)
	((head.get_child(0) as Control).get_child(2).get_child(-1) as Control).visible = false
	return head


# --- Who is free, and what is out ---


func _team() -> Control:
	var line := Kit.row([], 18)
	for id: String in _game.setup["detectives"]:
		var info: Dictionary = _game.DETECTIVES[id]
		var free: bool = id in _game.available
		var person := PanelContainer.new()
		person.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		person.add_child(Kit.row([Art.portrait(id, "calm", 48, info["name"]), Kit.column([Kit.label(info["name"], 16, Kit.WHITE if free else Kit.MUTED, Kit.BOLD),
			Kit.label("Ready to go out" if free else "Out for this shift", 14, Signs.INVESTIGATION if free else Kit.MUTED)], 0)], 8))
		_tips.attach(person, id)
		line.add_child(person)
	line.add_child(Kit.spacer())
	for request: Dictionary in _game.pending:
		var wait: int = request["due"] - _game.shift
		line.add_child(Signs.icon(request["desk"], 17))
		line.add_child(Kit.label("%s, %s" % [_entries.title(request["card"]), "next shift" if wait == 1 else "in %s" % Signs.count(wait, "shift")], 14, Kit.MUTED))
	for detective: String in _game.setup["detectives"]:
		if "favor" in _game.techniques[detective] and _game.technique_problem(detective, "favor") == "":
			line.add_child(_action("technique", _game.TECHNIQUES["favor"]["name"], func() -> void: _send({"type": "technique", "detective": detective, "technique": "favor"})))
	return line


# --- What can be done with a page ---


func _actions(id: String) -> Array:
	var out := []
	if _game.data["places"].has(id):
		if not _game.is_open(id):
			return [Kit.wrapped(_game.data["places"][id]["gone_text"], 15, Color("a33a28"), Kit.BOLD)]
		for detective: String in _game.available:
			out.append(_action("talk", "Send %s" % _game.DETECTIVES[detective]["name"], func() -> void: _main.send_inquiry({"type": "visit", "detective": detective, "place": id}), true))
		if id in _game.search_targets() and _game.warrant_ready():
			out.append(_action("judge", "Ask a judge to search here", func() -> void:
				_desk["search"] = id
				_desk["grounds"] = []
				_build()))
		return out
	var kind: String = _entries.card(id)["kind"]
	for desk: String in ["lab", "records"]:
		if _game.can_request(desk, id) == "":
			out.append(_action(desk, "Send to the lab" if desk == "lab" else "Ask Records", func() -> void: _send({"type": "request", "desk": desk, "card": id})))
	if kind == "person" and _game.board["who"] != id:
		out.append(_action("pinned", "This is who did it", func() -> void: _send({"type": "board", "slot": "who", "value": id})))
	if kind in ["evidence", "statement"]:
		for slot: String in _game.data["board"]:
			var pinned: Array = _game.board[slot]
			if id in pinned:
				out.append(Kit.button("Take off the board: %s" % SLOT_WORDS[slot].to_lower(), _pin.bind(slot, id, false), false, 15))
			elif pinned.size() < _game.data["board"][slot]["size"]:
				out.append(_action("pinned", SLOT_WORDS[slot], _pin.bind(slot, id, true)))
	return out


func _marks(id: String) -> Array:
	var out := []
	if _game.data["places"].has(id):
		var info: Dictionary = _game.data["places"][id]
		if not _game.is_open(id):
			return ["done"]
		if _game.shift <= int(info.get("last_shift", info["room"].get("released", 0))):
			out.append("clock")
		return out
	if _game.requested.has("lab:" + id) or _game.requested.has("records:" + id):
		out.append("sent")
	if id == _game.board["who"] or ["window", "car", "others"].any(func(slot: String) -> bool: return id in _game.board[slot]):
		out.append("pinned")
	var by: String = _entries.card(id).get("by", "")
	if by != "" and id in _game.people[by]["broken"]:
		out.append("broken")
	return out


# --- The theory board ---


func _board() -> Control:
	var who: String = _game.board["who"]
	var parts := [Kit.label("Theory board", 20, Kit.WHITE, Kit.HEAD)]
	if who == "":
		parts.append(Kit.wrapped("Choose a person in the Case File and name them here. Nobody will tell you if you're right.", 15, Kit.MUTED))
		return _side(parts)
	parts.append(Kit.row([Art.portrait(who, _game.expression(who), 66, _entries.title(who)), Kit.wrapped(_entries.title(who), 18, Kit.WHITE, Kit.TYPED)], 10))
	if not _game.review_ready():
		parts.append(Kit.label("Ana Robles, for the State", 14, Kit.MUTED, Kit.BOLD))
		parts.append(_text("\"%s\"" % _game.data["arrest"]["words"][_game.opinion], 15, Kit.WHITE, Kit.TYPED, who))
		for question: String in _game.review:
			parts.append(_text("\"%s\"" % question, 15, Kit.WHITE, Kit.TYPED, who))
	for slot: String in _game.data["board"]:
		var info: Dictionary = _game.data["board"][slot]
		parts.append(Kit.wrapped(info["name"], 15, Signs.INVESTIGATION, Kit.BOLD))
		if _game.board[slot].is_empty():
			parts.append(Kit.wrapped("Nothing yet.", 14, Kit.MUTED))
		for id: String in _game.board[slot]:
			parts.append(Kit.row([Signs.icon(_entries.card(id)["kind"], 14), Kit.wrapped(_entries.title(id), 15), _take_off(slot, id)], 6))
	var ways := []
	if _game.review_ready():
		ways.append(_action("person", "Show it to the prosecutor", func() -> void: _send({"type": "review"})))
	if _game.returned.get("board", {}) != _game.board:
		ways.append(_action("judge", "Arrest %s" % _entries.title(who), _ask_first.bind("Arrest %s?" % _entries.title(who),
			"If the file holds up, the investigation ends here and the case goes to trial with whatever is in it.", "Make the arrest", _arrest), true))
	else:
		ways.append(Kit.wrapped("She sent this file back. Bring her something new.", 15, Kit.GOLD))
	return _side(parts, ways)


func _take_off(slot: String, id: String) -> Button:
	var off := Kit.button("Take off", _pin.bind(slot, id, false), false, 13)
	off.set_meta("key", "off:%s:%s" % [slot, id])
	off.accessibility_name = "Take off %s" % _entries.title(id)
	return off


## The buttons stay in view while the list scrolls.
func _side(parts: Array, ways: Array = []) -> Control:
	var sheet := Kit.panel(Kit.column([_kept(Kit.column(parts, 8), "board")] + ways, 8), Kit.PANEL, 14)
	sheet.custom_minimum_size.x = 310
	return sheet


func _pin(slot: String, id: String, on: bool) -> void:
	var cards: Array = _game.board[slot].duplicate()
	if on:
		cards.append(id)
	else:
		cards.erase(id)
	_send({"type": "board", "slot": slot, "value": cards})


# --- A judge ---


func _warrant() -> Control:
	var grounds: Array = _desk["grounds"]
	var side := [Kit.wrapped("Search: %s" % _game.data["warrants"][_desk["search"]]["name"], 20, Kit.WHITE, Kit.HEAD),
		_text("The judge will read up to three things that tie this place to the robbery. The defense can attack the warrant later.", 15, Kit.MUTED, Kit.BODY)]
	for id: String in grounds:
		side.append(Kit.row([Signs.icon(_entries.card(id)["kind"], 14), Kit.wrapped(_entries.title(id), 15), Kit.button("Take off", func() -> void:
			grounds.erase(id)
			_build(), false, 13)], 6))
	var buttons := []
	if not grounds.is_empty():
		buttons.append(_action("judge", "Ask the judge", func() -> void:
			var place: String = _desk["search"]
			_desk["search"] = ""
			_send({"type": "warrant", "place": place, "cards": grounds.duplicate()}), true))
	buttons.append(Kit.button("Never mind", func() -> void:
		_desk["search"] = ""
		_build(), false, 16))
	side.append(Kit.flow(buttons, 8))
	var book := Notebook.build(self, _desk["book"], {"kinds": ["evidence", "statement"], "marks": _marks, "dark": true, "picked": grounds,
		"empty": "Choose what to show the judge.", "actions": func(id: String) -> Array:
		if id in grounds or grounds.size() >= 3:
			return []
		return [_action("judge", "Show the judge", func() -> void:
			grounds.append(id)
			_build(), true)]})
	book.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return Kit.row([book, _side(side)], 14)


# --- Reports ---


func _news() -> Control:
	var item: Dictionary = _game.news[_desk["news"]]
	var parts := [Kit.wrapped(item["title"], 24, Kit.INK, Kit.HEAD), _text(item["text"], 19)]
	if not item["gives"].is_empty():
		parts.append(Kit.row([Signs.icon("new", 16, Color("c8412b")), LinkText.items(_tips, item["gives"], 16, Color("1f6f66"))], 7))
	parts.append(Kit.row([Kit.button("Continue", func() -> void:
		_desk["news"] += 1
		_build(), true, 18)]))
	return _sheet(parts)


func _returned() -> Control:
	var parts := [Kit.wrapped("The file comes back", 24, Kit.INK, Kit.HEAD), _text("\"%s\"" % _game.returned["words"], 19)]
	for reason: String in _game.returned["reasons"]:
		parts.append(_text("\"%s\"" % reason, 17))
	parts.append(Kit.wrapped("Nobody has been arrested. You still have the time you had.", 16, Kit.INK_SOFT))
	parts.append(Kit.row([Kit.button("Back to work", func() -> void:
		_desk["returned"] = false
		_build(), true, 18)]))
	return _sheet(parts)


func _sheet(parts: Array) -> Control:
	var center := CenterContainer.new()
	var sheet := Kit.panel(Kit.column(parts, 14), Kit.PAPER, 26)
	sheet.custom_minimum_size.x = 680
	center.add_child(sheet)
	return center


# --- Input ---


func _arrest() -> void:
	_desk["returned"] = true
	_send({"type": "arrest"})


func _send(command: Dictionary) -> void:
	_main.send_inquiry(command, false)
	if _game.phase == "office":
		_build()
	else:
		_main.refresh_inquiry()


func _ask_end() -> void:
	if _game.shifts_left() == 0:
		_ask_first("Time is up", "This is the last shift. Make an arrest from the theory board, or close the case with nobody charged.", "Close the case", func() -> void: _main.send_inquiry({"type": "close"}))
	elif not _game.available.is_empty():
		var names: Array = _game.available.map(func(id: String) -> String: return _game.DETECTIVES[id]["name"])
		_ask_first("End the shift?", "%s hasn't been out yet." % names[0] if names.size() == 1 else "Neither detective has been out yet.", "End shift", _end)
	else:
		_end()


func _end() -> void:
	_send({"type": "end_shift"})
