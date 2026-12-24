extends "res://ui/trial/base_screen.gd"
## Before the first witness: the charge, the days before trial, the jury and the opening statement.

var _charge := "armed"
var _team: Array = []
var _tab := "people"
var _who := ""
var _hidden: Array = []
var _handing := false  # choosing what the defense sees
var _pages := {"section": "statement", "id": ""}
var _promises: Array = []


func _init(main: Control) -> void:
	super(main)
	if not _game.motions.is_empty():
		_tab = "motions"


func _page() -> Control:
	match _game.stage:
		"charge": return _charging()
		"prep": return _disclosure() if _handing else _preparing()
		"jury": return _choosing()
	return _opening()


# --- The charge ---


func _charging() -> Control:
	var tiles := Kit.row([], 12)
	for id: String in _game.rules["charges"]:
		var info: Dictionary = _game.rules["charges"][id]
		var needs := Kit.column([Kit.row([Kit.wrapped(info["name"], 19, Kit.INK, Kit.BOLD), Kit.label(info["text"], 14, Kit.INK_SOFT)], 6)], 3)
		for part: String in info["parts"]:
			needs.add_child(Kit.row([Signs.icon("topic", 12, Kit.INK_SOFT), Kit.wrapped(_game.part_title(part), 14, Kit.INK)], 7))
		var tile := Kit.card(needs, func() -> void:
			_charge = id
			_build(), Kit.PAPER if id == _charge else Kit.PAPER_DIM, id == _charge)
		_hit(tile).set_meta("key", "charge:" + id)
		_hit(tile).accessibility_name = info["name"]
		tiles.add_child(Kit.wide(tile))
	var people := Kit.row([], 12)
	for id: String in _game.rules["prosecutors"]:
		var info: Dictionary = _game.rules["prosecutors"][id]
		var ability: Dictionary = _game.rules["court_abilities"][info["ability"]]
		var tile := Kit.card(Kit.column([
			Kit.row([Art.portrait(id, "calm", 96, info["name"]), Kit.wide(Kit.column([Kit.wrapped(info["name"], 18, Kit.INK, Kit.BOLD), Kit.wrapped(Signs.capital(info["personality"]), 15, Kit.INK_SOFT, Kit.BOLD)], 2))], 10),
			Kit.wrapped(info["profile"], 14, Kit.INK),
			Kit.row([Signs.icon("technique", 15, Color("8a5a00")), Kit.wrapped(ability["name"], 15, Kit.INK, Kit.BOLD)], 6),
			Kit.wrapped(ability["text"], 14, Kit.INK_SOFT)], 5), _pick_lawyer.bind(id), Kit.PAPER if id in _team else Kit.PAPER_DIM, id in _team)
		_hit(tile).set_meta("key", "lawyer:" + id)
		_hit(tile).accessibility_name = info["name"]
		people.add_child(Kit.wide(tile))
	var file := _action("judge", "File the charge", func() -> void: _send({"type": "charge", "charge": _charge, "prosecutors": _team.duplicate()}), true)
	_hit(file).disabled = _team.size() != 2
	return Kit.column([_header("The charge", _case_name()), Kit.wrapped("What will you charge, and prove?", 17, Kit.WHITE, Kit.BOLD), tiles,
		Kit.wrapped("Who tries it? Choose two. One asks the questions while the other watches the jury.", 17, Kit.WHITE, Kit.BOLD), _fill(_kept(people, "lawyers")),
		Kit.row([_drop_button("Don't file"), Kit.spacer(), file], 10)], 9)


func _pick_lawyer(id: String) -> void:
	if id in _team:
		_team.erase(id)
	else:
		if _team.size() == 2:
			_team.pop_front()
		_team.append(id)
	_build()


# --- The days before trial ---


func _preparing() -> Control:
	var tabs := Kit.row([], 8)
	var names := {"motions": "The defense's motions", "people": "Witnesses", "file": "Records"}
	if _game.motions.is_empty():
		names.erase("motions")
	for id: String in names:
		var tab := Kit.button(names[id], func() -> void:
			_tab = id
			_build(), _tab == id, 16)
		tab.set_meta("key", "tab:" + id)
		tabs.add_child(tab)
	var body: Control
	match _tab:
		"motions": body = _motions()
		"file": body = _records()
		_: body = _kept(_people_grid(_game.could_call() + _game.unlisted(), _who, _standing_of, func(id: String) -> void:
			_who = id
			_build(), 4), "people")
	var side := [_count("clock", "Half days left", _game.prep_left(), "half days")]
	if _tab == "people" and _who != "":
		side.append_array(_person(_who))
	elif not _game.log.is_empty():
		side.append(Kit.panel(Kit.column(_game.log.map(_entry), 12), Kit.PAPER, 14))
	var ways := []
	if not _game.disclosed:
		side.append(_text("The defense gets a copy of the file before there can be a trial.", 15, Kit.MUTED, Kit.BODY))
		ways.append(_action("records", "Send the defense the file", func() -> void:
			if _game.must_disclose().is_empty():
				_send({"type": "disclose", "hidden": []})
			else:
				_handing = true
				_build(), _game.prep_left() == 0))
	else:
		ways.append(_action("judge", "Go to trial", func() -> void:
			if _game.prep_left() > 0:
				_ask_first("Go to trial now?", "There's still time to prepare.", "Go to trial", func() -> void: _send({"type": "trial"}))
			else:
				_send({"type": "trial"}), true))
	ways.append_array(_plea_buttons())
	ways.append(_drop_button("Drop the charge"))
	side.append(Kit.flow(ways, 8))
	return Kit.column([_header("Before the trial", _case_name()), _fill(Kit.row([Kit.wide(Kit.column([tabs, _fill(body)], 10)), _side(side, 390)], 16))], 12)


func _standing_of(id: String) -> Array:
	if id in _game.unlisted():
		return ["out", "Not on the list", DARK_RED]
	if id in _game.prepared:
		return ["heard", "Prepared", DARK_GREEN]
	return ["asked", "Added late", Kit.INK_SOFT] if id in _game.late else []


func _person(id: String) -> Array:
	var info: Dictionary = _entries.summary(id)
	var parts := [Kit.wrapped(info["title"], 21, Kit.WHITE, Kit.BOLD), _text(info["text"], 15, Kit.WHITE, Kit.BODY, id)]
	if _game.prep_left() == 0:
		return parts
	if id in _game.unlisted():
		parts.append(_text("The detectives never listed them. The defense will have no time for a deposition.", 15, Kit.MUTED, Kit.BODY))
		parts.append(_action("person", "Add them to the list", func() -> void: _send({"type": "list", "witness": id}), true, [_dots(1, Kit.INK)]))
	elif id not in _game.prepared:
		parts.append(_text("Go over the hard questions together. They'll last longer on the stand, and some of what the defense tries won't work.", 15, Kit.MUTED, Kit.BODY))
		parts.append(_action("talk", "Prepare them", func() -> void: _send({"type": "prepare", "witness": id}), true, [_dots(1, Kit.INK)]))
	return parts


func _motions() -> Control:
	var parts := []
	for motion: Dictionary in _game.motions:
		var lines := [Kit.wrapped(motion["title"], 20, Kit.INK, Kit.BOLD), _text(motion["text"], 17)]
		if motion["answered"]:
			lines.append(Kit.row([Signs.icon("heard", 15, DARK_GREEN), Kit.label("Answered. The judge rules when the trial opens.", 15, DARK_GREEN, Kit.BOLD)], 7))
		elif _game.prep_left() > 0:
			lines.append(_action("judge", "Answer it", func() -> void: _send({"type": "answer", "motion": motion["id"]}), true, [_dots(1, Kit.INK)]))
		parts.append(Kit.panel(Kit.column(lines, 8), Kit.PAPER, 16))
	return _kept(Kit.column(parts, 12), "motions")


func _records() -> Control:
	return Notebook.build(self, _pages, {"kinds": ["person", "statement"], "dark": true, "empty": "Records can still look up a person, or something somebody said.",
		"usable": func(id: String) -> bool: return not _game.court["special"].has(id),
		"marks": func(id: String) -> Array: return ["asked"] if _game.records_problem(id) != "" else [],
		"actions": func(id: String) -> Array:
		if _game.records_problem(id) != "":
			return []
		var ways := []
		if _game.prep_left() > 0:
			ways.append(_action("records", "Ask Records", func() -> void: _send({"type": "records", "card": id}), true, [_dots(1, Kit.INK)]))
		if _game.favors > 0:
			ways.append(_action("technique", "Use a favor", func() -> void: _send({"type": "records", "card": id, "favor": true})))
		return ways})


func _disclosure() -> Control:
	var owed: Array = _game.must_disclose()
	var side := [_question("What the defense must see", "The law gives the defense everything exculpatory. You can keep a page back. Nobody will know, unless somebody says it out loud.")]
	for id: String in _hidden:
		side.append(Kit.row([Signs.icon("out", 14), Kit.wrapped("Kept back: %s" % _entries.title(id), 15, Signs.BAD)], 7))
	side.append(Kit.flow([_action("records", "Send everything" if _hidden.is_empty() else "Send the rest", func() -> void:
		_handing = false
		_send({"type": "disclose", "hidden": _hidden.duplicate()}), true), Kit.button("Not yet", func() -> void:
		_handing = false
		_build(), false, 16)], 8))
	var book := Notebook.build(self, _pages, {"kinds": ["statement", "evidence"], "dark": true, "picked": [], "usable": func(id: String) -> bool: return id in owed,
		"marks": func(id: String) -> Array: return ["out"] if id in _hidden else [],
		"actions": func(id: String) -> Array:
		return [Kit.button("Send it after all" if id in _hidden else "Keep this back", func() -> void:
			if id in _hidden:
				_hidden.erase(id)
			else:
				_hidden.append(id)
			_build(), false, 16)]})
	book.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return Kit.column([_header("Before the trial", _case_name()), _fill(Kit.row([_side(side), book], 16))], 12)


# --- The jury ---


func _choosing() -> Control:
	var asks: int = _game.rules["interviews"] - _game.asked.size()
	var strikes: int = _game.rules["strikes"] - _game.struck.size()
	var grid := _people_grid([], "", Callable(), Callable())
	for old in grid.get_children():
		grid.remove_child(old)
		old.queue_free()
	for id: String in _game.panel:
		var info: Dictionary = _game.juror(id)
		var gone: bool = id in _game.struck
		var words := Kit.column([Art.portrait(id, "calm", 118, info["name"]), Kit.wrapped(info["name"], 15, Kit.INK, Kit.BOLD)], 4)
		if gone:
			words.add_child(Kit.row([Signs.icon("out", 13, DARK_RED), Kit.label("Sent home", 14, DARK_RED, Kit.BOLD)], 5))
		elif id in _game.asked:
			words.add_child(Kit.row([Signs.icon("asked", 13, Kit.INK_SOFT), Kit.label("Asked", 14, Kit.INK_SOFT)], 5))
		else:
			words.add_child(Kit.wrapped(info["job"], 14, Kit.INK_SOFT))
		var tile := Kit.card(words, func() -> void:
			_who = id
			_build(), Kit.PAPER_DIM.darkened(0.25) if gone else Kit.PAPER, id == _who)
		_hit(tile).set_meta("key", "juror:" + id)
		_hit(tile).accessibility_name = info["name"]
		grid.add_child(Kit.wide(tile))
	var side := []
	if _who in _game.panel:
		var info: Dictionary = _game.juror(_who)
		side = [Kit.wrapped(info["name"], 21, Kit.WHITE, Kit.BOLD), Kit.wrapped(info["job"], 16, Kit.MUTED)]
		if _who in _game.asked:
			side.append(Kit.panel(_text(info["asked"], 17), Kit.PAPER, 14))
		var ways := []
		if _who not in _game.asked and asks > 0:
			ways.append(_action("talk", "Ask what they'd need", func() -> void: _send({"type": "interview", "juror": _who}), true))
		if _who in _game.struck:
			ways.append(_action("person", "Call them back", func() -> void: _send({"type": "strike", "juror": _who})))
		elif strikes > 0:
			ways.append(_action("out", "Send them home", func() -> void: _send({"type": "strike", "juror": _who})))
		side.append(Kit.flow(ways, 8))
	else:
		if not _game.log.is_empty():
			side.append(Kit.panel(Kit.column(_game.log.map(_entry), 12), Kit.PAPER, 14))
		side.append(Kit.wrapped("Six of them will decide. %s sends one home too, and the first six left take the seats." % _defense(), 15, Kit.MUTED))
	side.append(Kit.row([Signs.icon("talk", 16), Kit.label("Questions", 15, Kit.MUTED), _dots(asks, Kit.GOLD) if asks > 0 else Kit.label("None", 15, Kit.MUTED)], 7))
	side.append(Kit.row([Signs.icon("out", 16, Kit.WHITE), Kit.label("Strikes", 15, Kit.MUTED), _dots(strikes, Kit.GOLD) if strikes > 0 else Kit.label("None", 15, Kit.MUTED)], 7))
	side.append(_action("judge", "Seat the jury", func() -> void: _send({"type": "seat"}), asks == 0 or strikes == 0))
	return Kit.column([_header("Choosing a jury", _case_name()), _fill(Kit.row([Kit.wide(_kept(grid, "panel")), _side(side)], 16))], 12)


# --- The opening statement ---


func _opening() -> Control:
	var tiles := Kit.column([], 9)
	for rel: String in _game.promisable():
		var tile := Kit.card(Kit.wrapped("\"%s\"" % _game.promise_text(rel), 18, Kit.INK, Kit.TYPED), func() -> void:
			if rel in _promises:
				_promises.erase(rel)
			elif _promises.size() < _game.rules["promises"]:
				_promises.append(rel)
			_build(), Kit.PAPER if rel in _promises else Kit.PAPER_DIM, rel in _promises)
		_hit(tile).set_meta("key", "promise:" + rel)
		_hit(tile).accessibility_name = _game.promise_text(rel)
		tiles.add_child(tile)
	return Kit.column([_header("Opening statement", _case_name()), _question("What do you promise them?", "Up to three things you'll prove. A promise you keep makes them trust you. One you don't keep will be remembered."),
		_fill(_kept(tiles, "promises")), Kit.row([Kit.spacer(), _action("talk", "Speak to the jury" if not _promises.is_empty() else "Promise nothing", func() -> void: _send({"type": "open", "promises": _promises.duplicate()}), true)])], 12)
