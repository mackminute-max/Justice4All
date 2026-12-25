extends "res://ui/trial/base_screen.gd"
## The trial itself, from the State's first witness to the verdict. One thing to do at a time, with the jury along the bottom.

const BoardView := preload("res://ui/investigation/board_view.gd")

const STAGES := {"state": "The State's case", "stand": "The State's case", "cross": "Cross-examination", "redirect": "One more question", "ruling": "The jury is out of the room",
	"defense": "The defense's case", "closing": "Closing argument", "verdict": "The verdict", "hung": "No verdict"}

var _who := ""  # the witness about to be called
var _topic := ""
var _picking := false  # choosing which story to confront
var _agreeing := ""  # the prosecutor offering an exhibit for both sides to accept
var _refusal := ""  # what the defense said to the last exhibit offered
var _list := {"section": "statement", "id": ""}
var _tying := {}  # {card, to}
var _line_label: Label


func _init(main: Control) -> void:
	super(main)
	_topic = "t_robbery" if _game.stage == "stand" else ""


func _page() -> Control:
	var extra := []
	if _game.stage in ["state", "stand", "cross", "redirect", "defense"]:
		extra.append(_mood("judge", ["The judge has had enough of you", "The judge is short with you", "The judge is watching you", "The judge is waiting", "The judge is patient"][clampi(_game.judge, 0, 4)], _game.judge > 2))
	var parts := [_header(STAGES[_game.stage], _case_name(), extra), _fill(call("_stage_" + _game.stage))]
	if _game.stage in ["state", "stand", "cross", "redirect", "defense"]:
		parts.append(_jury_row())
	return Kit.column(parts, 10)


# --- Between witnesses ---


func _stage_state() -> Control:
	if _agreeing != "":
		return _agree()
	var left: int = _game.rules["witnesses"] - _game.called.size()
	var people := _kept(_people_grid(_game.could_call(), _who, func(id: String) -> Array:
		if id in _game.called:
			return ["done", "Has testified", Kit.INK_SOFT]
		return ["heard", "Prepared", DARK_GREEN] if id in _game.prepared else [], func(id: String) -> void:
		_who = id
		_build()), "witnesses")
	var side := []
	if _who in _game.could_call() and _who not in _game.called and left > 0:
		side.append(Kit.wrapped(_game.title_of(_who), 21, Kit.WHITE, Kit.BOLD))
		side.append(_text(_entries.summary(_who)["text"], 15, Kit.WHITE, Kit.BODY, _who))
		side.append(Kit.wrapped("Who asks the questions? The other one watches the jury.", 15, Kit.MUTED))
		side.append(Kit.flow(_game.prosecutors.map(func(by: String) -> Control: return _action("talk", "Call them. %s asks" % _last_name(by), func() -> void: _send({"type": "call", "witness": _who, "by": by}), by == _game.prosecutors[0])), 8))
	elif not _game.log.is_empty():
		side.append(Kit.panel(Kit.column(_game.log.map(_entry), 12), Kit.PAPER, 14))
	side.append(Kit.row([Signs.icon("person", 16), Kit.label("Witnesses the judge will still hear", 15, Kit.MUTED), _dots(left, Kit.GOLD) if left > 0 else Kit.label("None", 15, Kit.MUTED)], 7))
	side.append(Kit.label("What you have to prove", 18, Kit.WHITE, Kit.HEAD))
	for part: String in _game.rules["charges"][_game.charge]["parts"]:
		var heard: bool = _game.part_heard(part)
		side.append(Kit.row([Signs.icon("heard" if heard else "topic", 15, Signs.GOOD if heard else Kit.MUTED), Kit.wrapped(_game.part_title(part), 15, Kit.WHITE if heard else Kit.MUTED)], 7))
	side.append(Kit.flow(_abilities() + [_action("judge", "Rest the State's case", _ask_first.bind("Rest your case?", "You can't call anyone after this. The judge decides if there's enough for a jury.", "Rest", func() -> void: _send({"type": "rest"})), left == 0)], 8))
	return Kit.row([Kit.wide(people), _side(side, 380)], 16)


func _use_ability(by: String, kind: String) -> void:
	if kind == "stipulate":
		_refusal = ""
		_agreeing = by
		_build()
	else:
		super(by, kind)


func _agree() -> Control:
	var side := [_question("Agree on it", "Choose one exhibit. If %s accepts it, the jury hears it read out, and what it means." % _defense()), Kit.row([Kit.button("Never mind", func() -> void:
		_agreeing = ""
		_build(), false, 16)])]
	if _refusal != "":
		side.append(Kit.panel(_text(_refusal, 17), Kit.PAPER, 14))
	var book := Notebook.build(self, _list, {"kinds": ["evidence"], "dark": true, "marks": _marks, "usable": func(id: String) -> bool: return _game.usable(id) and _game.admitted.get(id, "") != "lab",
		"actions": func(id: String) -> Array: return [_action("evidence", "Offer it", _offer.bind(_agreeing, id), true)]})
	book.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return Kit.row([_side(side), book], 16)


## The defense can turn one down, and that isn't a mistake. The player may offer another.
func _offer(by: String, id: String) -> void:
	_refusal = _game.offer_problem(id)
	if _refusal != "":
		_build()
		return
	_agreeing = ""
	_send({"type": "ability", "by": by, "card": id})


# --- Somebody on the stand ---


func _stage_stand() -> Control:
	return _examining()


func _stage_defense() -> Control:
	return _examining()


## The same six actions as an interview room, with a judge listening.
func _examining() -> Control:
	var id: String = _game.witness
	var defending: bool = _game.stage == "defense"
	var over: bool = _game.composure[id] <= 0 or _game.judge <= 0
	var middle := Kit.column([_record(_game.log)] + ([] if over else [_ways()]), 10)
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var done := _action("done", "No more questions" if defending else "Your witness, %s" % _defense(), func() -> void: _send({"type": "pass"}), over)
	var row := [_stand_side([_reading()] + _abilities() + _switch() + [done]), middle]
	if not over:
		var book := Notebook.build(self, _list, {"kinds": ["statement", "evidence", "topic", "person"], "dark": true, "page": false, "picked": [_topic],
			"usable": func(card: String) -> bool: return card != id and (_game.usable(card) or card in _game.court["forbidden"] and card in _game.case_file), "marks": _marks,
			"on_pick": func(card: String) -> void:
			_topic = card
			_picking = false})
		book.custom_minimum_size.x = 380
		row.append(book)
	return Kit.row(row, 14)


func _stand_side(parts: Array) -> Control:
	var id: String = _game.witness
	var left := Kit.column([Art.portrait(id, _game.expression(id), 190, _game.title_of(id)), Kit.wrapped(_game.title_of(id), 20, Kit.WHITE, Kit.BOLD)] + parts, 8)
	var side := _kept(left, "person")
	side.custom_minimum_size.x = 214
	side.size_flags_horizontal = Control.SIZE_FILL
	return side


func _reading() -> Control:
	var line := PanelContainer.new()
	line.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	line.add_child(Kit.row([Signs.icon("clock", 17, Kit.WHITE), _dots(_game.reading(_game.by), Color("d8503c"))], 7))
	_tips.attach(line, "term:composure")
	return Kit.panel(Kit.column([Kit.label("What %s sees" % _last_name(_game.by), 14, Kit.MUTED), line], 5), Kit.PANEL, 9)


## Before the first question to a defense witness, the partners can trade places.
func _switch() -> Array:
	if _game.stage != "defense" or _game.tried.keys().any(func(key: String) -> bool: return key.begins_with(_game.witness + ":")):
		return []
	var other: String = _game.watcher()
	return [_action("person", "Let %s ask" % _last_name(other), func() -> void: _send({"type": "stand_up", "by": other}))]


## The six actions, always all of them. Pointing at one shows the exact words.
func _ways() -> Control:
	if _topic == "" or _topic not in _game.topics() or _topic == _game.witness:
		_topic = _game.claims[0] if _game.stage == "defense" and not _game.claims.is_empty() else "t_robbery"
	_line_label = Kit.wrapped("", 16, Kit.WHITE, Kit.TYPED)
	_line_label.custom_minimum_size.y = 62
	if _picking:
		var stories := Kit.column([], 5)
		for id: String in _game.standing(_game.witness):
			stories.add_child(_speaking(_line_button(_entries.card(id)["text"], _confront.bind(id), "story:" + id), "confront", id))
		stories.add_child(_speaking(_line_button("Nothing in particular. Just tell them they're lying.", _confront.bind(""), "story:"), "confront", ""))
		var list := _kept(stories, "stories")
		list.custom_minimum_size.y = 140
		_say("confront", "")
		return Kit.panel(Kit.column([Kit.wrapped("Which thing they said doesn't fit?", 16, Signs.COURT, Kit.BOLD), list, _line_label, Kit.row([Kit.button("Never mind", func() -> void:
			_picking = false
			_build(), false, 15)])], 8), Kit.PANEL, 12)
	var about := Kit.row([Signs.icon(_entries.summary(_topic)["kind"], 17), Kit.wrapped(_entries.title(_topic), 17, Kit.WHITE, Kit.BOLD)], 8)
	var note := _page_note(_topic)
	var parts := [about, _text(_game.text_of(_topic), 14, Kit.MUTED, Kit.BODY, _topic)]
	if note != "":
		parts.append(Kit.wrapped(note, 14, Kit.GOLD))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for verb: String in _game.VERBS:
		var act: Dictionary = _game.rules["court_verbs"][verb]
		var button := _action(act["icon"], act["name"], _act.bind(verb))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_hit(button).set_meta("key", "verb:" + verb)
		_hit(button).tooltip_text = act["text"]
		grid.add_child(_speaking(button, verb, ""))
	_say("ask", "")
	return Kit.panel(Kit.column(parts + [_line_label, grid], 7), Kit.PANEL, 12)


## Where one thing in the Case File stands with the jury.
func _page_note(id: String) -> String:
	if id in _game.out:
		return "The judge has kept this out."
	if _game.taken_back.has(id):
		return "They've taken this back."
	if _game.pinned.has(id):
		return "Pinned down in front of the jury."
	if _game.shaken.has(id):
		return "The jury has heard this, and doubts it."
	if _game.admitted.get(id, "") == "seen" and _game.is_item(id):
		return "The jury has seen it. Nobody has told them what the lab found."
	if _game.admitted.has(id):
		return "The jury has heard this."
	return ""


func _marks(id: String) -> Array:
	if id in _game.out:
		return ["out"]
	if _game.people.get(_entries.card(id).get("by", ""), {"broken": []})["broken"].has(id):
		return ["broken"]
	if _game.shaken.has(id):
		return ["doubt"]
	return ["heard"] if _game.admitted.has(id) else []


func _speaking(control: Control, verb: String, statement: String) -> Control:
	var hit := _hit(control)
	hit.mouse_entered.connect(_say.bind(verb, statement))
	hit.focus_entered.connect(_say.bind(verb, statement))
	return control


func _say(verb: String, statement: String) -> void:
	_line_label.text = "\"%s\"" % _game.line(verb, _topic, statement).replace("\"", "'")


func _act(verb: String) -> void:
	if verb == "confront" and not _game.standing(_game.witness).is_empty():
		_picking = true
		_build()
		return
	_send({"type": "say", "verb": verb, "card": _topic, "statement": ""})


func _confront(statement: String) -> void:
	_picking = false
	_send({"type": "say", "verb": "confront", "card": _topic, "statement": statement})


# --- The defense's turn with your witness ---


func _stage_cross() -> Control:
	var attack: Dictionary = _game.attacks[0]
	var sheet := Kit.panel(Kit.column([Kit.label("%s asks" % _game.court["defense"], 15, Kit.INK_SOFT, Kit.BOLD), _text("\"%s\"" % attack["text"], 21)], 6), Kit.PAPER, 18)
	var ways := []
	if _game.judge > 0:
		for id: String in _game.rules["objections"]:
			ways.append(_action("judge", "Objection: %s" % _game.rules["objections"][id].to_lower(), func() -> void: _send({"type": "object", "reason": id})))
	ways.append(_action("talk", "Let them answer", func() -> void: _send({"type": "allow"}), true))
	var parts := [sheet, _text("An objection works only if the question breaks a rule, and only for the right reason." if _game.judge > 0 else "The judge won't hear another objection from you.", 15, Kit.MUTED, Kit.BODY), Kit.flow(ways, 8)]
	if not _game.log.is_empty():
		parts.push_front(_record(_game.log))
	else:
		parts.append(_fill(Control.new()))
	return Kit.row([_stand_side([]), Kit.wide(Kit.column(parts, 12))], 16)


func _stage_redirect() -> Control:
	var id: String = _list["id"]
	var choice := [Kit.wrapped("You get one more question. What puts it right?", 17, Kit.WHITE, Kit.BOLD)]
	if id != "":
		choice.append(_text("%s. %s" % [_entries.title(id), _game.text_of(id)], 15, Kit.WHITE, Kit.BODY))
	var ways := []
	if id != "":
		ways.append(_action("talk", "Ask about it", func() -> void: _send({"type": "repair", "card": id}), true))
	ways.append(_action("done", "No further questions", func() -> void: _send({"type": "repair", "card": ""})))
	choice.append(Kit.flow(ways, 8))
	var middle := Kit.wide(Kit.column([_record(_game.log), Kit.panel(Kit.column(choice, 9), Kit.PANEL, 14)], 10))
	var book := Notebook.build(self, _list, {"kinds": ["statement", "evidence", "topic", "person"], "dark": true, "page": false, "marks": _marks, "usable": func(card: String) -> bool: return _game.usable(card)})
	book.custom_minimum_size.x = 380
	return Kit.row([_stand_side([]), middle, book], 14)


func _stage_ruling() -> Control:
	return _sheet(_game.log.map(_entry) + [Kit.row([_action("judge", "Continue", func() -> void: _send({"type": "go_on"}), true)])])


# --- The closing argument ---


## The board from the affidavit comes back, with only what the jury has heard.
func _stage_closing() -> Control:
	var board := BoardView.new(self, 0, _tying.get("card", _list["id"]), func(id: String) -> void:
		if not _tying.is_empty() and not _tying.has("to") and id != _tying["card"]:
			_tying["to"] = id
		elif id != "subject":
			_list["id"] = id
			_list["section"] = _entries.summary(id)["kind"]
			_tying = {}
		_build())
	var room: int = _game.rules["closing"] - _game.boards[0]["pins"].size()
	var foot := Kit.row([Signs.icon("pinned", 16, Kit.WHITE), Kit.label("Strings left", 15, Kit.MUTED), _dots(room, Kit.GOLD) if room > 0 else Kit.label("None. That's as much as a jury will follow", 15, Kit.MUTED), Kit.spacer()], 7)
	for act: Control in _abilities():
		foot.add_child(act)
	foot.add_child(_action("judge", "Argue it to the jury", _ask_first.bind("Send it to the jury?", "You walk them through the board, string by string. After that it's up to them.", "Send it", func() -> void: _send({"type": "close"})), true))
	(foot.get_child(-1).get_child(0) as Button).disabled = _game.boards[0]["pins"].is_empty()
	var right: Control = _tie_steps() if not _tying.is_empty() else _heard()
	right.custom_minimum_size.x = 400
	right.size_flags_horizontal = Control.SIZE_FILL
	var parts := [_fill(Kit.row([Kit.column([_fill(board)]), right], 14))]
	(parts[0].get_child(0) as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _choosing_juror != "" or not _game.insight.is_empty():
		parts.append(_jury_row())
	parts.append(foot)
	return Kit.column(parts, 10)


func _heard() -> Control:
	var parts := [Kit.wrapped("The defense rests. Show the jury how it fits together.", 15, Kit.WHITE, Kit.BOLD)]
	if not _game.promises.is_empty():
		parts.append(Kit.wrapped("You promised: %s" % " ".join(_game.promises.map(_game.promise_text)), 14, Kit.MUTED, Kit.TYPED))
	var id: String = _list["id"]
	if id != "" and _game.admitted.has(id):
		var lines := [Kit.wrapped(_entries.title(id), 17, Kit.INK, Kit.BOLD), _text(_game.text_of(id) if _game.admitted[id] == "lab" else _entries.card(id)["text"], 15)]
		var note := _page_note(id)
		if note != "" and not note.begins_with("The jury has heard this."):
			lines.append(Kit.wrapped(note, 14, DARK_RED))
		for pin: Dictionary in _game.boards[0]["pins"]:
			if pin["card"] == id:
				var cut := Kit.button("Take down", func() -> void: _send({"type": "unpin", "card": id, "to": pin["to"]}), false, 13)
				cut.set_meta("key", "cut:%s:%s" % [id, pin["to"]])
				lines.append(Kit.row([Signs.icon("pinned", 14, Color("1f6f66")), Kit.wrapped("%s: %s" % [_game.rules["relations"][pin["rel"]]["name"], _end_name(pin["to"])], 14, Kit.INK), cut], 6))
		if _game.boards[0]["pins"].size() < _game.rules["closing"]:
			lines.append(_action("pinned", "Pin to the board", func() -> void:
				_tying = {"card": id}
				_build(), true))
		parts.append(Kit.panel(Kit.column(lines, 7), Kit.PAPER, 12))
	var book := Notebook.build(self, _list, {"kinds": ["statement", "evidence", "person", "topic"], "dark": true, "page": false, "marks": func(card: String) -> Array:
		return _marks(card).filter(func(mark: String) -> bool: return mark != "heard") + (["pinned"] if _game.on_board(0, card) else []),
		"usable": func(card: String) -> bool: return _game.arguable(card)})
	parts.append(_fill(book))
	return Kit.column(parts, 10)


func _tie_steps() -> Control:
	var id: String = _tying["card"]
	var parts := [Kit.wrapped(_entries.title(id), 18, Kit.INK, Kit.BOLD)]
	var back := Kit.row([Kit.button("Never mind", func() -> void:
		_tying = {}
		_build(), false, 15)])
	if not _tying.has("to"):
		parts.append(Kit.wrapped("What does it connect to? Choose here or on the board.", 15, Kit.INK))
		var ends := ["subject"]
		for pin: Dictionary in _game.boards[0]["pins"]:
			for end: String in [pin["card"], pin["to"]]:
				if end != id and end not in ends:
					ends.append(end)
		for end: String in ends:
			parts.append(_line_button(_end_name(end), func() -> void:
				_tying["to"] = end
				_build(), "end:" + end))
	else:
		parts.append(Kit.wrapped("What do you tell the jury it means for %s?" % _end_name(_tying["to"]), 15, Kit.INK))
		for rel: String in _game.relations_to(_tying["to"]):
			var info: Dictionary = _game.rules["relations"][rel]
			var tile := Kit.card(Kit.column([Kit.wrapped(info["name"], 15, Kit.INK, Kit.BOLD), Kit.wrapped(info["text"], 14, Kit.INK_SOFT)], 0), func() -> void:
				var tied := _tying
				_tying = {}
				_send({"type": "pin", "card": id, "to": tied["to"], "rel": rel}), Kit.PAPER_DIM)
			_hit(tile).set_meta("key", "rel:" + rel)
			_hit(tile).accessibility_name = info["name"]
			parts.append(tile)
	parts.append(back)
	return Kit.panel(_kept(Kit.column(parts, 8), "tie"), Kit.PAPER, 14)


func _end_name(end: String) -> String:
	return _entries.title(_game.defendant if end == "subject" else end)


# --- The verdict ---


func _stage_verdict() -> Control:
	var titles := {"guilty": "Guilty", "acquitted": "Not guilty", "hung": "The jury can't agree"}
	var parts := [Kit.label(titles[_game.outcome], 40, Kit.WHITE, Kit.HEAD)]
	if not _game.log.is_empty():
		parts.append(Kit.panel(Kit.column(_game.log.map(_entry), 10), Kit.PAPER, 12))
	parts.append(_votes())
	return Kit.column([_kept(Kit.column(parts, 12), "verdict"), Kit.row([Kit.spacer(), _action("judge", "Continue", func() -> void: _send({"type": "verdict"}), true)])], 12)


func _stage_hung() -> Control:
	return Kit.column([_question("The jury can't agree", "%s sends them home. The State can try the case once more, with six new people." % _game.court["judge"]), _kept(_votes(), "verdict"),
		Kit.row([_drop_button("Drop the charge"), Kit.spacer()] + _plea_buttons() + [_action("judge", "Try the case again", func() -> void: _send({"type": "retry"}), true)], 10)], 12)
