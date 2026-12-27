extends "res://ui/investigation/base_screen.gd"
## The detectives' desk: the board on the left, one page of the Case File in the middle, the list on the right.
## The layout follows Mack's Case File mockup. From here the partners go out, ask for favors and file affidavits.

const Affidavit := preload("res://src/investigation/affidavit.gd")
const BoardView := preload("res://ui/investigation/board_view.gd")

const KINDS := ["person", "place", "evidence", "statement", "topic"]

var _view: Dictionary  # {section, id, board, news}, kept by the host
var _plan := {}  # detective -> person to see
var _tying := {}  # {card, to}. What is being pinned, and what it connects to once that is chosen.


func _init(main: Control) -> void:
	super(main)
	_view = main.view
	_view.merge({"section": "person", "id": "", "board": 0, "news": -1})


func _page() -> Control:
	if _view["news"] != _game.block:
		if not _game.news.is_empty():
			return _news()
		_view["news"] = _game.block
	var affidavit: bool = _view["section"] == "affidavit"
	var body: Array = [_board_side()]
	if affidavit:
		body.append(_affidavit())
	else:
		body.append_array([_middle(), _right()])
	return Kit.column([_top(), _fill(Kit.row(body, 12)), _bottom()], 10)


# --- The top and the bottom ---


func _top() -> Control:
	var tabs := []
	for kind: String in KINDS + ["affidavit"]:
		var title: String = Signs.SECTIONS.get(kind, "Affidavit")
		var hit := Kit.button("", func() -> void:
			_view["section"] = kind
			_view["id"] = ""
			_tying = {}
			_build(), false, 16)
		hit.set_meta("key", "section:" + kind)
		hit.accessibility_name = title
		if _view["section"] == kind:
			hit.add_theme_stylebox_override("normal", Kit.box(Kit.RAISED, 6, 7, _accent))
		var line := [Kit.label(title, 16, Kit.WHITE, Kit.BOLD)]
		if kind not in ["affidavit", "place"] and _view["section"] != kind and _entries.of_kind(kind).any(func(id: String) -> bool: return not _seen.has(id)):
			line.append(Signs.icon("new", 13))
		tabs.append(_over(hit, Kit.row(line, 6)))
	return _bar("Case File", "%s, %s. %s." % [_game.data["number"], _game.data["title"], _game.time_name()], tabs)


func _bottom() -> Control:
	if _game.blocks_left() <= 0:
		return Kit.panel(Kit.row([Kit.wrapped("Time is up. The captain wants an affidavit tonight, or the case goes in a drawer.", 16, Kit.GOLD, Kit.BOLD),
			Kit.button("Close the case with nobody charged", _ask_first.bind("Close the case?", "Nobody is charged. The file goes in a drawer.", "Close it", func() -> void: _send({"type": "close"})), false, 16)], 12), Kit.PANEL, 10)
	var line := Kit.row([], 14)
	for by: String in _game.setup["detectives"]:
		var going: String = _plan.get(by, "")
		var words := Kit.column([Kit.label(_name_of(by), 15, Kit.WHITE, Kit.BOLD), Kit.label("Going to see %s" % _entries.title(going) if going != "" else "At the desk", 14, Signs.INVESTIGATION if going != "" else Kit.MUTED)], 0)
		var tile := PanelContainer.new()
		tile.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		tile.add_child(Kit.row([Art.portrait(by, "calm", 42, _name_of(by)), words], 8))
		_tips.attach(tile, by)
		line.add_child(tile)
	for out: Array in [["lab", _game.lab.size(), "At the lab: %s"], ["records", _game.requests.size(), "At Records: %s"]]:
		if out[1] > 0:
			line.add_child(Kit.row([Signs.icon(out[0], 16), Kit.label(out[2] % Signs.count(out[1], "thing"), 14, Kit.MUTED)], 5))
	var favors := PanelContainer.new()
	favors.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	favors.add_child(Kit.row([Signs.icon("technique", 16), Kit.label(Signs.capital(Signs.count(_game.favors, "favor")), 14, Kit.MUTED)], 5))
	_tips.attach(favors, "term:favor")
	line.add_child(favors)
	line.add_child(Kit.spacer())
	if not _plan.is_empty():
		line.add_child(Kit.button("Never mind", func() -> void:
			_plan = {}
			_build(), false, 15))
		line.add_child(_action("done", "Go", func() -> void: _send({"type": "go", "plan": _plan.duplicate()}), true))
	else:
		line.add_child(_action("clock", "Wait out the %s" % ("morning" if _game.block % 2 == 0 else "afternoon"), func() -> void: _send({"type": "wait"})))
	return Kit.panel(line, Kit.PANEL, 9)


# --- The board ---


func _board_side() -> Control:
	_view["board"] = mini(_view["board"], _game.boards.size() - 1)
	var tabs := Kit.row([], 6)
	for i in _game.boards.size():
		var who: String = _game.boards[i]["subject"]
		var tab := Kit.button("John Doe" if who == "" else _entries.title(who), func() -> void:
			_view["board"] = i
			_tying = {}
			_build(), false, 14)
		tab.set_meta("key", "board:%d" % i)
		if i == _view["board"]:
			tab.add_theme_stylebox_override("normal", Kit.box(Kit.RAISED, 6, 6, _accent))
		tabs.add_child(tab)
	if _game.boards.size() < 4:
		tabs.add_child(Kit.button("+ New board", func() -> void:
			_view["board"] = _game.boards.size()
			_send({"type": "board_new"}), false, 14))
	var cork := BoardView.new(self, _view["board"], _view["id"], _pick_on_board)
	var side := Kit.column([tabs, cork], 6)
	side.custom_minimum_size.x = 590
	return side


func _pick_on_board(id: String) -> void:
	if not _tying.is_empty() and not _tying.has("to"):
		if id != _tying["card"]:
			_tying["to"] = id
		_build()
		return
	if id == "subject":
		id = _game.boards[_view["board"]]["subject"]
		if id == "":
			return
	_open(id)


func _open(id: String) -> void:
	_tying = {}
	_view["id"] = id
	_view["section"] = _entries.summary(id)["kind"]
	_seen[id] = true
	_build()


# --- One page of the Case File ---


func _middle() -> Control:
	var parts := []
	var id: String = _view["id"]
	if not _tying.is_empty():
		parts = _tie_steps()
	elif id == "":
		parts = [Kit.wrapped("Choose something from the list.", 16, Kit.INK_SOFT)]
	else:
		parts = Notebook.page(self, id)
		parts.append_array(_details(id))
	var sheet := Kit.panel(_kept(Kit.column(parts, 10), "page"), Kit.PAPER, 14)
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return sheet


func _details(id: String) -> Array:
	var parts := []
	var ways := []
	var kind: String = _entries.summary(id)["kind"]
	var board: Dictionary = _game.boards[_view["board"]]
	if _game.data["places"].has(id):
		return [Kit.wrapped("To ask for a search, tie something on the board to this place.", 15, Kit.INK_SOFT)] if _game.data["places"][id]["search"] else []
	if kind == "person":
		if id in _game.court["witnesses"]:
			parts.append(Kit.wrapped("On the witness list.", 15, Kit.INK, Kit.BOLD))
		if id not in _game.reachable():
			parts.append(Kit.wrapped("Has asked for a lawyer. No more questions.", 15, Color("a33a28"), Kit.BOLD))
		elif _game.blocks_left() > 0:
			ways.append(_action("talk", "Go and talk", func() -> void: _send({"type": "go", "plan": _both(id)}), true))
			for by: String in _game.setup["detectives"]:
				ways.append(_action("person", "Send only %s" % _first_name(by), func() -> void:
					_plan[by] = id
					_build()))
			ways.append(_action("judge", "Bring in for questioning", _ask_first.bind("Bring in %s?" % _entries.title(id),
				"Both partners, in the interrogation room, with rights read first. In custody people feel accused from the start.", "Bring them in", func() -> void:
				_send({"type": "go", "plan": _both(id), "custody": true}))))
		if board["subject"] != id and not _game.on_board(_view["board"], id):
			ways.append(_action("pinned", "Make them this board's subject", func() -> void: _send({"type": "board_subject", "board": _view["board"], "subject": id})))
	if _entries.card(id)["kind"] == "statement":
		parts.append(_stances(id))
	if _entries.card(id)["kind"] in ["person", "statement"] and _game.blocks_left() > 0:
		if _game.requested.has(id):
			var waiting: bool = _game.requests.any(func(entry: Dictionary) -> bool: return entry["card"] == id)
			parts.append(Kit.row([Signs.icon("records", 15, Kit.INK_SOFT), Kit.wrapped("Records is looking." if waiting else "Records has answered.", 15, Kit.INK_SOFT)], 7))
			if waiting:
				ways.append_array(_favor("records", id))
		elif _game.requests_left > 0:
			ways.append(_action("records", "Ask Records", func() -> void: _send({"type": "records", "card": id})))
	if id in _game.waiting_at_lab():
		ways.append_array(_favor("lab", id))
	if kind != "topic" and id != board["subject"]:
		for entry: Dictionary in board["pins"]:
			if entry["card"] == id:
				var other := _end_name(entry["to"])
				parts.append(Kit.row([Signs.icon("pinned", 14, Color("1f6f66")), Kit.wrapped("%s: %s" % [_game.rules["relations"][entry["rel"]]["name"], other], 15, Kit.INK),
					_cut(entry)], 6))
		ways.append(_action("pinned", "Pin to the board", func() -> void:
			_tying = {"card": id}
			_build(), kind != "person"))
	if not ways.is_empty():
		parts.append(Kit.flow(ways, 7))
	return parts


func _both(id: String) -> Dictionary:
	var plan := {}
	for by: String in _game.setup["detectives"]:
		plan[by] = id
	return plan


func _cut(entry: Dictionary) -> Button:
	var cut := Kit.button("Take down", func() -> void: _send({"type": "unpin", "board": _view["board"], "card": entry["card"], "to": entry["to"]}), false, 13)
	cut.set_meta("key", "cut:%s:%s" % [entry["card"], entry["to"]])
	return cut


func _favor(desk: String, id: String) -> Array:
	if _game.favor_problem(desk) != "":
		return [Kit.wrapped("The lab isn't taking favors after a load like that.", 15, Color("a33a28"))] if desk == "lab" and _game.favors > 0 and _game.blocks_left() > 0 else []
	for entry: Dictionary in _game.lab + _game.requests:
		if entry.get("item", entry.get("card")) == id and entry.has("favor"):
			return [Kit.wrapped("They've promised it for the next block.", 15, Kit.INK, Kit.BOLD)]
	return [_action("technique", "Call in a favor", _ask_first.bind("Use a favor?", "%s comes back in the next block. You have %s." % [_entries.title(id), Signs.count(_game.favors, "favor")], "Make the call",
		func() -> void: _send({"type": "favor", "desk": desk, "card": id})))]


## What the player thinks of a statement. The game never says if that is right.
func _stances(id: String) -> Control:
	var line := Kit.row([Kit.label("You", 15, Kit.INK_SOFT)], 6)
	var now: String = _game.stances.get(id, "")
	for value: String in ["believed", "doubted", "contradicted"]:
		var pick := Kit.button({"believed": "believe it", "doubted": "doubt it", "contradicted": "say it's contradicted"}[value], func() -> void:
			_send({"type": "stance", "statement": id, "value": "" if now == value else value}), now == value, 14)
		pick.set_meta("key", "stance:" + value)
		line.add_child(pick)
	return line


# --- Tying a string: what it connects to, then the relationship ---


func _tie_steps() -> Array:
	var id: String = _tying["card"]
	var board: Dictionary = _game.boards[_view["board"]]
	var parts := [Kit.row([Signs.icon(_entries.summary(id)["kind"], 18, Kit.INK_SOFT), Kit.wrapped(_entries.title(id), 19, Kit.INK, Kit.BOLD)], 8)]
	var back := Kit.button("Never mind", func() -> void:
		_tying = {}
		_build(), false, 15)
	if not _tying.has("to"):
		parts.append(Kit.wrapped("What does it connect to? Choose here or on the board.", 16, Kit.INK))
		var ends := ["subject"]
		for entry: Dictionary in board["pins"]:
			for end: String in [entry["card"], entry["to"]]:
				if end != id and end not in ends:
					ends.append(end)
		for place: String in _game.places:
			if place not in ends:
				ends.append(place)
		for end: String in ends:
			var tile := _line_button(_end_name(end), func() -> void:
				_tying["to"] = end
				_build(), "end:" + end)
			parts.append(tile)
		parts.append(Kit.row([back]))
		return parts
	parts.append(Kit.wrapped("How does it relate to %s?" % _end_name(_tying["to"]), 16, Kit.INK))
	for rel: String in _game.relations_to(_tying["to"]):
		var info: Dictionary = _game.rules["relations"][rel]
		var tile := Kit.card(Kit.column([Kit.wrapped(info["name"], 15, Kit.INK, Kit.BOLD), Kit.wrapped(info["text"], 14, Kit.INK_SOFT)], 0), func() -> void:
			var tied := _tying
			_tying = {}
			_send({"type": "pin", "board": _view["board"], "card": id, "to": tied["to"], "rel": rel}), Kit.PAPER_DIM)
		_hit(tile).set_meta("key", "rel:" + rel)
		_hit(tile).accessibility_name = info["name"]
		parts.append(tile)
	parts.append(Kit.row([back]))
	return parts


func _end_name(end: String) -> String:
	if end != "subject":
		return _entries.title(end)
	var who: String = _game.boards[_view["board"]]["subject"]
	return "John Doe" if who == "" else _entries.title(who)


# --- The list ---


func _right() -> Control:
	var section: String = _view["section"]
	var board: int = _view["board"]
	var rows := Kit.column([Kit.label(Signs.SECTIONS[section], 19, Kit.WHITE, Kit.HEAD)], 3)
	for id: String in _entries.of_kind(section):
		var line := []
		if _game.number(id) > 0:
			line.append(Notebook.marker(_game.number(id)))
		line.append(Kit.wrapped(_entries.title(id), 15, Kit.INK, Kit.TYPED))
		if id in _game.waiting_at_lab() or _game.requests.any(func(entry: Dictionary) -> bool: return entry["card"] == id):
			line.append(Signs.icon("sent", 14, Kit.INK_SOFT))
		var by: String = _entries.card(id).get("by", "") if section != "place" else ""
		if by != "" and id in _game.people.get(by, {}).get("broken", []):
			line.append(Signs.icon("broken", 14, Color("a33a28")))
		if id == _game.boards[board]["subject"] or _game.on_board(board, id):
			line.append(Signs.icon("pinned", 14, Color("1f6f66")))
		if section != "place" and not _seen.has(id):
			line.append(Signs.icon("new", 14, Color("c8412b")))
		var row := Kit.card(Kit.row(line, 7), _open.bind(id), Kit.PAPER_DIM, id == _view["id"])
		_hit(row).set_meta("key", "row:" + id)
		_hit(row).accessibility_name = _entries.title(id)
		rows.add_child(row)
	var list := _kept(rows, "list:" + section)
	list.custom_minimum_size.x = 262
	list.size_flags_horizontal = Control.SIZE_FILL
	return list


# --- The affidavit ---


func _affidavit() -> Control:
	var parts := [Kit.wrapped("Affidavit", 26, Kit.INK, Kit.HEAD), Kit.wrapped("State of Florida, County of Dade", 15, Kit.INK_SOFT, Kit.TYPED)]
	var draft: Dictionary = _game.draft
	if draft.is_empty():
		parts.append(_text("The page is blank. Commit a board, and its strings become sworn lines.", 17, Kit.INK, Kit.BODY))
		var ways := []
		for i in _game.boards.size():
			if not _game.boards[i]["pins"].is_empty():
				ways.append(_action("pinned", "Commit the board on %s" % Affidavit.name_of(_game, _game.boards[i]["subject"]), func() -> void: _send({"type": "commit", "board": i}), i == _view["board"]))
		if ways.is_empty():
			parts.append(Kit.wrapped("There's nothing on a board yet.", 16, Kit.INK_SOFT))
		parts.append(Kit.flow(ways, 8))
	else:
		parts.append(_text("The affiant swears that the following concerns %s:" % Affidavit.name_of(_game, draft["subject"]), 16))
		for i in draft["lines"].size():
			var line: Dictionary = draft["lines"][i]
			var words := _text(Affidavit.sentence(_game, draft["subject"], line), 15, Kit.INK if line["in"] else Color(Kit.INK_SOFT, 0.75))
			var toggle := Kit.button("Leave out" if line["in"] else "Put it in", func() -> void: _send({"type": "include", "line": i, "on": not line["in"]}), false, 13)
			toggle.set_meta("key", "line:%d" % i)
			toggle.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			var why: Array = [] if line["in"] else [Kit.wrapped("Left out.", 13, Color("a33a28"), Kit.BOLD)]
			parts.append(Kit.row([Kit.label("%d." % (i + 1), 15, Kit.INK_SOFT, Kit.TYPED), Kit.wide(Kit.column([words] + why, 1)), toggle], 8))
		var ways := [_action("person", "Arrest: send it to the DA", _ask_first.bind("Send it to the DA?", "You're asking to arrest %s. If the DA says yes, the investigation ends. If not, it costs you a block." % Affidavit.name_of(_game, draft["subject"]), "Send it", _submit.bind("arrest", "")), true)]
		for place: String in _game.places:
			if _game.data["places"][place]["search"] and _game.blocks_left() > 0:
				ways.append(_action("judge", "Search %s: take it to a judge" % _game.data["places"][place]["short"], _ask_first.bind("Take it to a judge?", "You're asking to search %s. Either way it takes the block." % _game.data["places"][place]["name"], "Take it", _submit.bind("search", place))))
		parts.append(Kit.flow(ways, 8))
		if not _game.boards[_view["board"]]["pins"].is_empty():
			parts.append(Kit.row([Kit.button("Commit the board again", func() -> void: _send({"type": "commit", "board": _view["board"]}), false, 14)]))
	for old: Dictionary in _game.submitted:
		var what := "Arrest %s" % Affidavit.name_of(_game, old["draft"]["subject"]) if old["kind"] == "arrest" else "Search %s" % _game.data["places"][old["place"]]["short"]
		parts.append(Kit.wrapped("%s. %s: %s." % [_game.data["times"][old["block"]], what, "approved" if old["approved"] else "refused"], 14, Kit.INK_SOFT))
	var sheet := Kit.panel(_kept(Kit.column(parts, 10), "affidavit"), Kit.PAPER, 20)
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return sheet


func _submit(kind: String, place: String) -> void:
	_view["section"] = "person"
	_send({"type": "submit", "kind": kind, "place": place})


# --- What has come in ---


func _news() -> Control:
	var parts := []
	for item: Dictionary in _game.news:
		var lines := [Kit.wrapped(item["title"], 21, Kit.INK, Kit.HEAD)]
		if item["text"] != "":
			lines.append(_text(item["text"], 17))
		for id: String in item["gives"]:
			if _game.data["places"].has(id):
				continue
			if _entries.card(id)["kind"] == "record" or _entries.card(id).get("find", false):
				lines.append(_text("%s. %s" % [_entries.title(id), _entries.card(id)["text"]], 17))
		parts.append(Kit.column(lines, 3))
	parts.append(Kit.row([Kit.button("Continue", func() -> void:
		_view["news"] = _game.block
		_build(), true, 18)]))
	return Kit.column([_bar(_game.time_name(), "What came in"), _sheet(parts, 760)], 10)
