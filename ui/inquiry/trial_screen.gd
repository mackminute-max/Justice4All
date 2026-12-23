extends "res://ui/inquiry/screen.gd"
## The courtroom, from the charge to the verdict. One question on screen at a time, and only what applies to it.

const STAGES := {"charge": "The charge", "pretrial": "Before the trial", "jury": "Choosing a jury", "opening": "Opening statement",
	"state": "The State's case", "witness": "The State's case", "cross": "Cross-examination", "redirect": "One more question", "ruling": "The judge rules",
	"defense": "The defense", "closing": "Closing argument", "verdict": "The verdict", "hung": "No verdict"}

var _trial: RefCounted
var _step := 0  # charge: what, how, who
var _charge := ""
var _plan := {}
var _team: Array = []
var _hidden: Array = []
var _promises: Array = []
var _closing: Array = []
var _who := ""  # the juror or witness being looked at
var _line := ""
var _agree := false  # choosing an exhibit both sides accept
var _files := false  # looking at what the defense must see
var _pages := {"section": "statement", "id": ""}
var _from := 0
var _error := ""


func _init(main: Control) -> void:
	super(main)
	_trial = main.inquiry.trial
	_accent = Signs.COURT
	for id: String in _trial.file["case_file"]:
		_seen[id] = true


func _page() -> Control:
	var line := "The State v. %s" % _entries.title(_trial.defendant)
	if _trial.charge != "":
		line += ". " + _trial.data["charges"][_trial.charge]["name"]
	var extra := []
	if _trial.stage in ["state", "witness", "cross", "redirect", "defense", "closing"]:
		extra.append(_mood("judge", ["The judge has had enough of you", "The judge is short with you", "The judge is waiting", "The judge is patient"][clampi(_trial.judge, 0, 3)], _trial.judge > 1))
		extra.append(_mood("person", "The jury is losing faith in you" if _trial.trust < 1 else "The jury is wary of you" if _trial.trust == 1 else "The jury is with you", _trial.trust > 1))
	var parts := [_header(STAGES[_trial.stage], line, extra)]
	if _error != "":
		parts.append(Kit.wrapped(_error, 16, Kit.GOLD, Kit.BOLD))
	parts.append(_fill(call("_stage_" + _trial.stage)))
	return Kit.column(parts, 12)


func _mood(icon: String, text: String, good: bool) -> Control:
	var color: Color = Kit.WHITE if good else Kit.GOLD
	return Kit.row([Signs.icon(icon, 16, color), Kit.label(text, 15, color)], 6)


# --- The charge ---


func _stage_charge() -> Control:
	var parts := []
	var foot := []
	match _step:
		0:
			parts.append(_question("What will you charge?", "A heavier charge means a longer sentence, and more to prove."))
			var tiles := Kit.row([], 12)
			for id: String in _trial.data["charges"]:
				var info: Dictionary = _trial.data["charges"][id]
				var needs := Kit.column([Kit.wrapped(info["name"], 21, Kit.INK, Kit.BOLD), Kit.wrapped(info["text"], 16, Kit.INK_SOFT)], 6)
				for part: String in info["parts"]:
					needs.add_child(Kit.row([Signs.icon("done", 13, Kit.INK_SOFT), Kit.wrapped(_trial.part_title(part), 15, Kit.INK)], 7))
				tiles.add_child(Kit.wide(Kit.card(needs, func() -> void:
					_charge = id
					_step = 1
					_who = info["parts"][0]
					_pages["id"] = ""
					_build(), Kit.PAPER, id == _charge)))
			parts.append(tiles)
			foot = [_drop_button("Don't file")]
		1:
			return _prove()
		2:
			parts.append(_question("Who will try it?", "Choose two. Each has one technique, and it works once."))
			var tiles := Kit.row([], 12)
			for id: String in _trial.data["prosecutors"]:
				var info: Dictionary = _trial.data["prosecutors"][id]
				tiles.add_child(Kit.wide(Kit.card(Kit.column([Art.portrait(id, "calm", 150, info["name"]), Kit.wrapped(info["name"], 18, Kit.INK, Kit.BOLD),
					Kit.wrapped(info["technique"], 16, Kit.INK, Kit.BOLD), Kit.wrapped(info["text"], 15, Kit.INK_SOFT)], 4), _pick_lawyer.bind(id), Kit.PAPER, id in _team)))
			parts.append(tiles)
			foot = [Kit.button("Back", _to_step.bind(1), false, 17)]
			if _team.size() == 2:
				foot.append_array([Kit.spacer(), _action("judge", "File the charge", _file_charge, true)])
	return _with_footer(parts, foot)


## Each part of the charge needs a witness or a thing to prove it with. This is only a plan.
func _prove() -> Control:
	var needed: Array = _trial.data["charges"][_charge]["parts"]
	var side := [_question("How will you prove it?", "This is only your plan. Nothing counts until the jury hears it.")]
	for part: String in needed:
		var pinned: String = _plan.get(part, "")
		side.append(Kit.card(Kit.column([Kit.wrapped(_trial.part_title(part), 16, Kit.INK, Kit.BOLD),
			Kit.wrapped(_entries.title(pinned) if pinned != "" else "Choose from the Case File", 15, Kit.INK if pinned != "" else Kit.INK_SOFT, Kit.TYPED)], 2), func() -> void:
			_who = part
			_build(), Kit.PAPER, part == _who))
	var foot := [Kit.button("Back", _to_step.bind(0), false, 17)]
	if needed.all(func(part: String) -> bool: return _plan.has(part)):
		foot.append(Kit.button("Next", _to_step.bind(2), true, 17))
	side.append(Kit.row(foot, 8))
	var book := Notebook.build(self, _pages, {"kinds": ["person", "statement", "evidence"], "dark": true, "actions": func(id: String) -> Array:
		return [_action("pinned", "Prove it with this", func() -> void:
			_plan[_who] = id
			_pages["id"] = ""
			for part: String in needed:
				if not _plan.has(part):
					_who = part
					break
			_build(), true)]})
	return _beside(side, book)


func _to_step(step: int) -> void:
	_step = step
	_build()


func _pick_lawyer(id: String) -> void:
	if id in _team:
		_team.erase(id)
	else:
		if _team.size() == 2:
			_team.pop_front()
		_team.append(id)
	_build()


func _file_charge() -> void:
	var plan := {}
	for part: String in _trial.data["charges"][_charge]["parts"]:
		plan[part] = _plan[part]
	_send({"type": "charge", "charge": _charge, "plan": plan, "prosecutors": _team.duplicate()})


func _drop_button(text: String) -> Button:
	return Kit.button(text, _ask_first.bind("Drop the case?", "%s goes free, and nobody goes to trial." % _entries.title(_trial.defendant), "Drop the case", func() -> void: _send({"type": "drop"})), false, 16)


# --- Before trial ---


func _stage_pretrial() -> Control:
	if _files:
		return _disclosure()
	var weeks: int = _trial.weeks
	var jobs := Kit.column([Kit.wrapped("%s until trial. Each of these takes one." % Signs.capital(Signs.count(weeks, "week")) if weeks > 0 else "There's no time left to prepare.", 17, Signs.COURT, Kit.BOLD)], 8)
	if weeks > 0:
		if not _trial.alibi_checked:
			jobs.add_child(_job("clock", "Check the alibi", "Find out what %s can really say." % _trial.data["alibi"]["name"], {"type": "check_alibi"}))
		if _trial.motion_pending() and not _trial.motion_answered:
			jobs.add_child(_job("judge", "Answer the motion", "If the warrant is thin, the officers' good faith may save the evidence." if _trial.good_faith()
				else "The law gives no second chance to a thin warrant.", {"type": "answer_motion"}))
		for id: String in _trial.witnesses():
			if id != "lab" and id not in _trial.prepared:
				jobs.add_child(_job("person", "Prepare %s" % _name(id), "", {"type": "prepare", "witness": id}))
	var right := Kit.column([], 12)
	right.add_child(_latest(_trial.log.slice(_from) if _from > 0 else _trial.log.slice(-2)))
	if not _trial.prepared.is_empty():
		right.add_child(Kit.wrapped("Ready for cross-examination: %s." % ", ".join(_trial.prepared.map(_name)), 15, Kit.MUTED))
	var ways := []
	if not _trial.disclosed:
		ways.append(_action("records", "Send the file to the defense", func() -> void:
			if _trial.must_disclose().is_empty():
				_send({"type": "disclose", "hidden": []})
			else:
				_files = true
				_build(), true))
	else:
		ways.append(_action("judge", "Go to trial", func() -> void:
			if _trial.weeks > 0:
				_ask_first("Go to trial now?", "You still have time to prepare.", "Go to trial", _send.bind({"type": "trial"}))
			else:
				_send({"type": "trial"}), true))
	if not _trial.offered:
		ways.append_array(_offers())
	ways.append(_drop_button("Drop the case"))
	right.add_child(Kit.flow(ways, 8))
	if not _trial.disclosed:
		right.add_child(Kit.wrapped("The defense needs its copy of the file before there can be a trial.", 15, Kit.MUTED))
	if not _trial.offered:
		right.add_child(_text("You can offer one plea. If the defense takes it, the case ends there.", 15, Kit.MUTED, Kit.BODY))
	return Kit.row([Kit.wide(_kept(jobs, "jobs")), Kit.wide(_kept(right, "notes"))], 20)


func _job(icon: String, title: String, text: String, command: Dictionary) -> Control:
	var words := Kit.column([Kit.wrapped(title, 17, Kit.INK, Kit.BOLD)], 0)
	if text != "":
		words.add_child(Kit.wrapped(text, 15, Kit.INK_SOFT))
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return Kit.card(Kit.row([Signs.icon(icon, 18, Kit.INK_SOFT), words], 10), _send.bind(command), Kit.PAPER)


## "the detective" in the middle of a line, names as they are.
func _name(id: String) -> String:
	return _trial.witness_title(id).replace("The ", "the ")


func _offers() -> Array:
	var out := []
	for id: String in ["robbery", "theft"]:
		if id != "robbery" or _trial.charge != "theft":
			out.append(_action("talk", "Offer a plea to %s" % _trial.data["charges"][id]["name"].to_lower(), _send.bind({"type": "offer", "charge": id})))
	return out


func _disclosure() -> Control:
	var owed: Array = _trial.must_disclose()
	var side := [_question("What the defense must see", "The law gives the defense everything that helps its side. You can hold a page back. Nobody will know, unless somebody finds out.")]
	for id: String in _hidden:
		side.append(Kit.row([Signs.icon("out", 14), Kit.wrapped("Held back: %s" % _entries.title(id), 15, Signs.BAD)], 7))
	side.append(Kit.flow([_action("records", "Hand it over" if _hidden.is_empty() else "Hand over the rest", func() -> void:
		_files = false
		_send({"type": "disclose", "hidden": _hidden.duplicate()}), true), Kit.button("Not yet", func() -> void:
		_files = false
		_build(), false, 16)], 8))
	var book := Notebook.build(self, _pages, {"kinds": ["statement", "evidence"], "dark": true, "usable": func(id: String) -> bool: return id in owed,
		"actions": func(id: String) -> Array:
		return [Kit.button("Hand it over after all" if id in _hidden else "Hold this back", func() -> void:
			if id in _hidden:
				_hidden.erase(id)
			else:
				_hidden.append(id)
			_build(), false, 16)]})
	return _beside(side, book)


# --- The jury ---


func _stage_jury() -> Control:
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	for id: String in _trial.panel:
		var info: Dictionary = _trial.juror(id)
		var gone: bool = id in _trial.struck
		var words := Kit.column([Art.portrait(id, "guarded" if gone else "calm", 126, info["name"]), Kit.wrapped(info["name"], 15, Kit.INK, Kit.BOLD)], 4)
		if gone:
			words.add_child(Kit.row([Signs.icon("out", 13, Color("a33a28")), Kit.label("Sent home", 14, Color("a33a28"), Kit.BOLD)], 5))
		elif id in _trial.asked:
			words.add_child(Kit.row([Signs.icon("asked", 13, Kit.INK_SOFT), Kit.label("Asked", 14, Kit.INK_SOFT)], 5))
		else:
			words.add_child(Kit.wrapped(info["job"], 14, Kit.INK_SOFT))
		grid.add_child(Kit.wide(Kit.card(words, func() -> void:
			_who = id
			_build(), Kit.PAPER_DIM.darkened(0.25) if gone else Kit.PAPER, id == _who)))
	var asks: int = _trial.INTERVIEWS - _trial.asked.size()
	var strikes: int = _trial.STRIKES - _trial.struck.size()
	var side := []
	if _who in _trial.panel:
		var info: Dictionary = _trial.juror(_who)
		side.append(Kit.wrapped(info["name"], 21, Kit.WHITE, Kit.BOLD))
		side.append(Kit.wrapped(info["job"], 16, Kit.MUTED))
		if _who in _trial.asked:
			side.append(Kit.panel(_text(info["asked"], 17), Kit.PAPER, 14))
		var ways := []
		if _who not in _trial.asked and asks > 0:
			ways.append(_action("talk", "Ask what they'd need to hear", _send.bind({"type": "interview", "juror": _who}), true))
		if _who in _trial.struck:
			ways.append(_action("person", "Call them back", _send.bind({"type": "strike", "juror": _who})))
		elif strikes > 0:
			ways.append(_action("out", "Send them home", _send.bind({"type": "strike", "juror": _who})))
		side.append(Kit.flow(ways, 8))
	else:
		side.append_array([_latest(_trial.log.slice(-1)), Kit.wrapped("Six of them will decide. The defense sends one home too, and the first six left take the seats.", 16, Kit.MUTED)])
	side.append(Kit.wrapped("You can question %s, and send home %s." % ["nobody else" if asks == 0 else Signs.word(asks) + " more", "nobody else" if strikes == 0 else Signs.word(strikes) + " more" if strikes < _trial.STRIKES else "up to three"], 15, Kit.MUTED))
	side.append(_action("judge", "Seat the jury", _send.bind({"type": "seat"}), asks == 0 or strikes == 0))
	return Kit.row([Kit.wide(_kept(grid, "panel")), _side(side)], 16)


# --- Opening ---


func _stage_opening() -> Control:
	var parts := [_question("What do you promise them?", "Up to three things you'll prove. They'll trust you more for each one you deliver, and less for each one you don't.")]
	for id: String in _trial.promisable():
		parts.append(Kit.card(Kit.wrapped("\"%s\"" % _trial.data["strands"][id]["promise"], 18, Kit.INK, Kit.TYPED), func() -> void:
			if id in _promises:
				_promises.erase(id)
			elif _promises.size() < _trial.PROMISES:
				_promises.append(id)
			_build(), Kit.PAPER, id in _promises))
	return _with_footer(parts, [Kit.spacer(), _action("talk", "Speak to the jury" if not _promises.is_empty() else "Promise nothing", func() -> void:
		_send({"type": "open", "promises": _promises.duplicate()}), true)])


# --- The State's case ---


func _stage_state() -> Control:
	if _agree:
		return _stipulation()
	var left: int = _trial.WITNESSES - _trial.called.size()
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	for id: String in _trial.witnesses():
		var used: bool = id in _trial.called
		var words := Kit.column([Art.portrait(id, "calm", 126, _trial.witness_title(id)), Kit.wrapped(_trial.witness_title(id), 15, Kit.INK, Kit.BOLD)], 4)
		if used:
			words.add_child(Kit.row([Signs.icon("done", 13, Kit.INK_SOFT), Kit.label("Has testified", 14, Kit.INK_SOFT)], 5))
		elif id in _trial.prepared:
			words.add_child(Kit.row([Signs.icon("talk", 13, Color("1d6b3c")), Kit.label("Prepared", 14, Color("1d6b3c"), Kit.BOLD)], 5))
		grid.add_child(Kit.wide(Kit.card(words, func() -> void:
			_who = id
			_build(), Kit.PAPER_DIM.darkened(0.25) if used else Kit.PAPER, id == _who)))
	var side := []
	if _who in _trial.witnesses() and _who not in _trial.called and left > 0:
		var info: Dictionary = _entries.summary(_who)
		side.append(Kit.wrapped(_trial.witness_title(_who), 21, Kit.WHITE, Kit.BOLD))
		side.append(_text(info["text"], 16, Kit.WHITE, Kit.BODY, _who))
		side.append(_action("talk", "Call to the stand", _send.bind({"type": "call", "witness": _who}), true))
	elif not _trial.log.is_empty():
		side.append(_latest(_trial.log.slice(-1)))
	side.append(Kit.wrapped("The judge will hear %s." % ("nobody else" if left == 0 else "%s more" % Signs.count(left, "witness").replace("witnesss", "witnesses")) if left < _trial.WITNESSES else "The judge will hear five witnesses.", 15, Kit.MUTED))
	side.append(Kit.label("What you have to prove", 18, Kit.WHITE, Kit.HEAD))
	for part: String in _trial.data["charges"][_trial.charge]["parts"]:
		var heard: bool = _trial.part_heard(part)
		side.append(Kit.row([Signs.icon("heard" if heard else "topic", 15, Signs.GOOD if heard else Kit.MUTED), Kit.wrapped(_trial.part_title(part), 15, Kit.WHITE if heard else Kit.MUTED)], 7))
	var ways := []
	if _trial.has_technique("cole"):
		ways.append(_action("technique", _trial.data["prosecutors"]["cole"]["technique"], func() -> void:
			_agree = true
			_build()))
	ways.append(_action("judge", "Rest your case", _ask_first.bind("Rest your case?", "You can't call anyone else after this. The judge will decide if there's enough to go on.", "Rest", _send.bind({"type": "rest"})), left == 0))
	side.append(Kit.flow(ways, 8))
	return Kit.row([Kit.wide(_kept(grid, "witnesses")), _side(side)], 16)


func _stipulation() -> Control:
	var side := [_question("Agree on it", "Choose one exhibit. If the defense accepts it, the jury hears it without a witness."), Kit.row([Kit.button("Never mind", func() -> void:
		_agree = false
		_build(), false, 16)])]
	var book := Notebook.build(self, _pages, {"kinds": ["evidence"], "dark": true, "marks": _marks, "usable": func(id: String) -> bool: return id not in _trial.admitted,
		"actions": func(id: String) -> Array: return [_action("evidence", "Offer it", _send.bind({"type": "stipulate", "card": id}), true)]})
	return _beside(side, book)


func _stage_witness() -> Control:
	var id: String = _pages["id"]
	var choice := []
	if id != "":
		var info: Dictionary = _entries.card(id)
		choice.append(Kit.row([Signs.icon(info["kind"], 17), Kit.wrapped(info["title"], 17, Kit.WHITE, Kit.BOLD)], 8))
		choice.append(_text(info["text"], 15, Kit.WHITE, Kit.BODY))
		choice.append(Kit.flow([_action("evidence" if info["kind"] == "evidence" else "talk", "Ask them to identify it" if info["kind"] == "evidence" else "Ask about it", _send.bind({"type": "question", "card": id}), true)]))
	elif _trial.questions > 0:
		choice.append(Kit.wrapped("Choose what to ask about. They can only tell the jury what they saw, heard or did themselves.", 16, Kit.MUTED))
	var ways := [_action("person", "Your witness, Mr. %s" % _surname(), _send.bind({"type": "pass"}), _trial.questions <= 0)]
	if _trial.has_technique("reyes"):
		ways.append(_action("technique", _trial.data["prosecutors"]["reyes"]["technique"], _send.bind({"type": "more_time"})))
	choice.append(Kit.flow(ways, 8))
	return _stand(choice, _questions_left(), func(card: String) -> bool: return _trial.question_problem(card) == "" if _trial.questions > 0 else false)


func _questions_left() -> String:
	return ["The judge won't allow more questions", "One last question", "Two more questions"][_trial.questions] if _trial.questions < 3 else "Time for several questions"


func _stage_cross() -> Control:
	var attack: Dictionary = _trial.attacks[0]
	var asks := Kit.panel(Kit.column([Kit.label("%s asks" % _trial.data["defense"], 15, Kit.INK_SOFT, Kit.BOLD), _text("\"%s\"" % attack["text"], 21)], 6), Kit.PAPER, 18)
	var ways := []
	if _trial.judge > 0:
		for id: String in _trial.data["objections"]:
			ways.append(_action("judge", "Objection: %s" % _trial.data["objections"][id].to_lower(), _send.bind({"type": "object", "reason": id})))
	ways.append(_action("talk", "Let them answer", _send.bind({"type": "allow"}), true))
	return _stand([asks, _text("An objection only works if the question breaks a rule." if _trial.judge > 0 else "The judge won't hear another objection from you.", 15, Kit.MUTED, Kit.BODY), Kit.flow(ways, 8)], "", Callable())


func _stage_redirect() -> Control:
	var id: String = _pages["id"]
	var choice := [Kit.wrapped("That hurt. You get one more question. What puts it right?", 17, Kit.WHITE, Kit.BOLD)]
	if id != "":
		choice.append(_text("%s. %s" % [_entries.title(id), _entries.card(id)["text"]], 15, Kit.WHITE, Kit.BODY))
		choice.append(Kit.flow([_action("talk", "Ask about it", _send.bind({"type": "repair", "card": id}), true)]))
	choice.append(Kit.row([Kit.button("No further questions", _send.bind({"type": "repair", "card": ""}), false, 16)]))
	return _stand(choice, "", func(card: String) -> bool: return _trial.repair_problem(card) == "")


func _stage_ruling() -> Control:
	var center := CenterContainer.new()
	var sheet := Kit.column([Kit.wrapped("The jury is out of the room.", 16, Kit.MUTED), _latest(_trial.log), Kit.row([_action("judge", "Continue", _send.bind({"type": "go_on"}), true)])], 14)
	sheet.custom_minimum_size.x = 680
	center.add_child(sheet)
	return center


# --- The defense ---


func _stage_defense() -> Control:
	var id: String = _pages["id"]
	var choice := []
	var said := Kit.column([], 6)
	for line: String in _trial.current_lines():
		var state: String = _trial.lines[line]
		var body := Kit.row([_wide_text(_trial.defense_line(line)["text"])], 8)
		if state != "":
			var good: bool = state != "slipped"
			body.add_child(Kit.row([Signs.icon({"pinned": "pinned", "broken": "broken", "slipped": "doubt"}[state], 15, Color("1d6b3c") if good else Color("a33a28")),
				Kit.label({"pinned": "Pinned down", "broken": "Broken", "slipped": "Changed it"}[state], 14, Color("1d6b3c") if good else Color("a33a28"), Kit.BOLD)], 5))
		var open: bool = state in ["", "pinned"] and _trial.questions > 0
		said.add_child(Kit.card(body, func() -> void:
			_line = line
			_pages["id"] = ""
			_build(), Kit.PAPER if open else Kit.PAPER_DIM.darkened(0.1), line == _line, open))
	choice.append(said)
	var ways := []
	if _line != "":
		if _trial.lines[_line] == "":
			ways.append(_action("pinned", "Pin it down", _send.bind({"type": "pin_line", "line": _line}, true), id == ""))
		if id != "" and _trial.challenge_problem(_line, id) == "":
			choice.append(_text("%s. %s" % [_entries.title(id), _entries.card(id)["text"]], 15, Kit.WHITE, Kit.BODY))
			ways.append(_action("broken", "Confront", _send.bind({"type": "challenge", "line": _line, "card": id}), true))
	elif _trial.questions > 0:
		choice.append(_text("Choose something they said. Until you pin down a story, they can change it.", 15, Kit.MUTED, Kit.BODY))
	if _trial.has_technique("grant"):
		ways.append(_action("technique", _trial.data["prosecutors"]["grant"]["technique"], _send.bind({"type": "box_in"})))
	ways.append(Kit.button("No more questions", _send.bind({"type": "done"}), _trial.questions <= 0, 16))
	choice.append(Kit.flow(ways, 8))
	return _stand(choice, _questions_left(), func(card: String) -> bool: return _line != "" and _trial.challenge_problem(_line, card) == "")


func _wide_text(text: String) -> Control:
	return Kit.wide(Kit.wrapped(text, 15, Kit.INK, Kit.TYPED))


# --- Closing and verdict ---


func _stage_closing() -> Control:
	var room: bool = _closing.size() < _trial.closing_size()
	var side := [_question("Put it together for them", "Choose what matters most. A point you leave out counts for less.")]
	for id: String in _closing:
		var off := Kit.button("Take off", func() -> void:
			_closing.erase(id)
			_build(), false, 13)
		off.set_meta("key", "off:" + id)
		side.append(Kit.row([Signs.icon(_entries.card(id)["kind"], 14), Kit.wrapped(_entries.title(id), 15), off], 6))
	if not room:
		side.append(Kit.wrapped("That's as much as a jury will follow.", 15, Kit.GOLD))
	if not _trial.promises.is_empty():
		side.append(Kit.label("What you promised them", 18, Kit.WHITE, Kit.HEAD))
		for id: String in _trial.promises:
			side.append(Kit.wrapped("\"%s\"" % _trial.data["strands"][id]["promise"], 15, Kit.MUTED, Kit.TYPED))
	if not _closing.is_empty():
		side.append(_action("judge", "Send it to the jury", _ask_first.bind("Send it to the jury?", "After this it's up to them.", "Send it", func() -> void: _send({"type": "close_case", "cards": _closing.duplicate()})), true))
	var book := Notebook.build(self, _pages, {"kinds": ["evidence", "statement", "person", "topic"], "dark": true, "marks": _marks, "picked": _closing, "usable": func(id: String) -> bool: return id in _trial.admitted,
		"empty": "This is what the jury has heard.", "actions": func(id: String) -> Array:
		return [_action("talk", "Say it in your closing", func() -> void:
			_closing.append(id)
			_build(), true)] if room and id not in _closing else []})
	return _beside(side, book)


func _stage_verdict() -> Control:
	var titles := {"guilty": "Guilty", "overturned": "Guilty", "acquitted": "Not guilty", "hung": "The jury can't agree"}
	return _with_footer([Kit.label(titles[_trial.outcome], 44, Kit.WHITE, Kit.HEAD), jury_list(self, _trial)], [Kit.spacer(), _action("judge", "Continue", _send.bind({"type": "retry"}), true)])


func _stage_hung() -> Control:
	var foot := [_drop_button("Drop the case"), Kit.spacer()]
	if not _trial.offered:
		foot.append_array(_offers())
	foot.append(_action("judge", "Try the case again", _send.bind({"type": "retry"}), true))
	return _with_footer([_question("The jury can't agree", "%s sends them home. The State can try the case once more, with a new jury." % _trial.data["judge"]), jury_list(self, _trial)], foot)


## How each juror voted and why, in their own words.
static func jury_list(screen: Control, trial: RefCounted) -> Control:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	for vote: Dictionary in trial.votes:
		var info: Dictionary = trial.juror(vote["juror"])
		var word := "Guilty" if vote["final"] else "Not guilty"
		if vote["first"] != vote["final"]:
			word += ", after an argument"
		var color := Color("1d6b3c") if vote["final"] else Color("a33a28")
		var words := Kit.column([Kit.wrapped(info["name"], 16, Kit.INK, Kit.BOLD), Kit.row([Signs.icon("heard" if vote["final"] else "out", 15, color), Kit.label(word, 15, color, Kit.BOLD)], 6),
			Kit.wrapped("\"%s\"" % vote["reason"], 16, Kit.INK, Kit.TYPED)], 3)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(Kit.wide(Kit.panel(Kit.row([Art.portrait(vote["juror"], "calm" if vote["final"] else "guarded", 96, info["name"]), words], 12), Kit.PAPER, 12), 300))
	return grid


# --- Shared pieces ---


func _question(title: String, text: String) -> Control:
	return Kit.column([Kit.wrapped(title, 24, Kit.WHITE, Kit.HEAD), _text(text, 15, Kit.MUTED, Kit.BODY)], 2)


## The person on the stand, what was just said, and what to do next. The Case File shows only what can be used now.
func _stand(choice: Array, left_text: String, usable: Callable) -> Control:
	var id: String = _trial.witness
	var title: String = _trial.witness_title(id)
	var side := Kit.column([Art.portrait(id, _face(id), 300, title), Kit.wrapped(title, 20, Kit.WHITE, Kit.BOLD)], 8)
	if left_text != "":
		side.add_child(Kit.wrapped(left_text, 15, Kit.GOLD if _trial.questions <= 1 else Kit.MUTED))
	if id in _trial.prepared:
		side.add_child(Kit.row([Signs.icon("talk", 14, Signs.GOOD), Kit.label("Prepared", 14, Signs.GOOD)], 6))
	side.custom_minimum_size.x = 204
	var words := Kit.column([], 14)
	var latest: Array = _trial.log.slice(_from) if _from < _trial.log.size() else _trial.log.slice(-1)
	for entry: Dictionary in latest:
		words.add_child(_entry(entry))
	var middle := Kit.column([], 12)
	if not latest.is_empty():
		var sheet := Kit.panel(_kept(words, "record"), Kit.PAPER, 18)
		sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
		middle.add_child(sheet)
	middle.add_child(Kit.panel(Kit.column(choice, 10), Kit.PANEL, 14))
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := [side, middle]
	if usable.is_valid():
		var book := Notebook.build(self, _pages, {"kinds": ["topic", "person", "statement", "evidence"], "usable": usable, "marks": _marks, "dark": true, "page": false})
		if _entries.file().any(usable):
			book.custom_minimum_size.x = 420
			row.append(book)
	return Kit.row(row, 14)


## Follows the same rules for every witness: how ready they are and how the last answer went.
func _face(id: String) -> String:
	if _trial.landed.size() > 0 and _trial.stage in ["cross", "redirect"]:
		return "upset"
	if _trial.stage == "defense":
		var states: Array = _trial.current_lines().map(func(line: String) -> String: return _trial.lines[line])
		return "broken" if states.count("broken") > 1 else "upset" if "broken" in states else "guarded" if "pinned" in states else "calm"
	if _trial.stage == "cross":
		return "guarded"
	return "calm" if id in _trial.prepared or not _game.data["people"].has(id) else _game.data["people"][id]["mood"]


func _latest(entries: Array) -> Control:
	var words := Kit.column([], 12)
	for entry: Dictionary in entries:
		words.add_child(_entry(entry))
	var sheet := Kit.panel(words, Kit.PAPER, 16)
	sheet.visible = not entries.is_empty()
	return sheet


func _entry(entry: Dictionary) -> Control:
	var parts := []
	if entry["title"] != "":
		parts.append(Kit.wrapped(entry["title"], 15, Kit.INK_SOFT, Kit.BOLD))
	parts.append(_text(entry["text"], 17))
	if entry["tag"] != "":
		var bad: bool = entry["tone"] == "bad"
		parts.append(Kit.row([Signs.icon("doubt" if bad else "heard", 15, Color("a33a28") if bad else Color("1d6b3c")), Kit.wrapped(entry["tag"] + ".", 15, Color("a33a28") if bad else Color("1d6b3c"), Kit.BOLD)], 7))
	return Kit.column(parts, 4)


func _side(parts: Array) -> Control:
	var sheet := Kit.panel(_kept(Kit.column(parts, 10), "side"), Kit.PANEL, 16)
	sheet.custom_minimum_size.x = 340
	return sheet


func _beside(side: Array, book: Control) -> Control:
	book.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return Kit.row([_side(side), book], 16)


func _with_footer(parts: Array, footer: Array) -> Control:
	return Kit.column([_kept(Kit.column(parts, 12), "main"), Kit.row(footer, 10)], 12)


func _surname() -> String:
	return _trial.data["defense"].get_slice(" ", 1)


func _marks(id: String) -> Array:
	if _trial.is_out(id):
		return ["out"]
	if id in _trial.admitted:
		return ["doubt" if _trial.shaken.has(id) else "heard"]
	return []


func _send(command: Dictionary, keep_line := false) -> void:
	_error = ""
	var before: String = _trial.stage
	var size: int = _trial.log.size()
	var problem: String = _main.inquiry.dispatch(command)
	if problem != "":
		_error = Signs.sentence(problem)
		_build()
		return
	_main.save_inquiry()
	if _main.inquiry.phase != "court":
		_main.refresh_inquiry()
		return
	# Some steps start a fresh record. Then everything in it is news.
	_from = size if _trial.log.size() > size else 0
	_pages["id"] = ""
	_agree = false
	if not keep_line:
		_line = ""
	if _trial.stage != before:
		_who = ""
		if _trial.stage == "jury":
			_promises = []
			_closing = []
	_build()
