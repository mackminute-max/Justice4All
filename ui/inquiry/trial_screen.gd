extends Control
## The courtroom, from the charge to the verdict. One screen that changes with the stage of the trial.

const Hand := preload("res://ui/inquiry/hand.gd")
const Kit := preload("res://ui/kit.gd")

const STEPS := [["Charge", ["charge"]], ["Before trial", ["pretrial"]], ["Jury", ["jury"]], ["Opening", ["opening"]],
	["State's case", ["state", "witness", "cross", "redirect", "ruling"]], ["Defense", ["defense"]], ["Closing", ["closing"]], ["Verdict", ["verdict", "hung"]]]
const RED := Color("a33a28")
const GREEN := Color("1f6f66")

var _main: Control
var _trial: RefCounted
var _filter := "all"
var _charge := "robbery"
var _plan := {}
var _part := "taking"
var _team: Array = []
var _hidden: Array = []
var _promises: Array = []
var _card := ""
var _line := ""
var _closing: Array = []
var _confirming := {}
var _error := ""
var _scrolls := {"HandScroll": 0, "MainScroll": 0}
var _log: ScrollContainer


func _init(main: Control) -> void:
	_main = main
	_trial = main.inquiry.trial


func _ready() -> void:
	_build()


func _build() -> void:
	for id: String in _scrolls:
		var old := find_child(id, true, false) as ScrollContainer
		if old != null:
			_scrolls[id] = old.scroll_vertical
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_log = null
	var middle: Control = call("_stage_" + _trial.stage)
	var row := [Kit.wide(middle)]
	if _trial.stage not in ["jury", "opening", "verdict", "hung", "ruling", "cross"]:
		row.append(Hand.build(_trial, {"filter": _filter, "picked": _picked(), "note": _note, "usable": _usable, "on_pick": _pick, "only_usable": _trial.stage == "closing",
			"on_filter": func(id: String) -> void:
				_filter = id
				_build()}))
	var body := Kit.row(row, 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var page := [_header(), body]
	if _error != "":
		page.insert(1, Kit.wrapped(_error, 16, Kit.GOLD, Kit.BOLD))
	add_child(Kit.page(Kit.column(page, 12)))
	if not _confirming.is_empty():
		add_child(Kit.modal(Kit.column([Kit.label(_confirming["title"], 28, Kit.INK, Kit.HEAD), Kit.wrapped(_confirming["text"], 17, Kit.INK),
			Kit.row([Kit.button(_confirming["yes"], func() -> void:
				var command: Dictionary = _confirming["command"]
				_confirming = {}
				_send(command), true, 18), Kit.button("Not yet", func() -> void:
				_confirming = {}
				_build(), false, 18)])], 14), 540))
	_settle.call_deferred()


## Containers need a frame to lay out before they can scroll.
func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree():
		return
	for id: String in _scrolls:
		var node := find_child(id, true, false) as ScrollContainer
		if node != null:
			node.scroll_vertical = _scrolls[id]
	if is_instance_valid(_log):
		_log.scroll_vertical = int(_log.get_v_scroll_bar().max_value)


func _header() -> Control:
	var steps := Kit.row([], 14)
	for step: Array in STEPS:
		var now: bool = _trial.stage in step[1]
		steps.add_child(Kit.label(step[0], 16, Kit.CORAL if now else Kit.MUTED, Kit.BOLD if now else Kit.BODY))
	var title := "The State v. %s" % _trial.card(_trial.data["defendant"])["title"]
	if _trial.charge != "":
		title += ": " + _trial.data["charges"][_trial.charge]["name"].to_lower()
	var side := Kit.row([], 16)
	if _trial.stage in ["state", "witness", "cross", "redirect", "ruling", "defense", "closing"]:
		side.add_child(Kit.label("Judge's patience: %d" % _trial.judge, 15, Kit.WHITE if _trial.judge > 1 else Kit.GOLD))
		side.add_child(Kit.label("The jury is %s" % _mood(), 15, Kit.WHITE if _trial.trust > 1 else Kit.GOLD))
	return Kit.column([Kit.row([Kit.label(title, 28, Kit.WHITE, Kit.HEAD), Kit.spacer(), side]), steps], 2)


func _mood() -> String:
	if _trial.trust >= 2:
		return "listening to you"
	return "wary of you" if _trial.trust == 1 else "losing faith in you"


# --- Charge ---


func _stage_charge() -> Control:
	var parts := [_paper_log(), Kit.wrapped("What will you charge? A heavier charge means a longer sentence and more to prove.", 16, Kit.MUTED)]
	var charges := Kit.row([], 8)
	for id: String in _trial.data["charges"]:
		var info: Dictionary = _trial.data["charges"][id]
		charges.add_child(Kit.wide(Kit.card(Kit.column([Kit.wrapped(info["name"], 18, Kit.INK, Kit.TYPED), Kit.wrapped(info["text"], 15, Kit.INK_SOFT)], 1), func() -> void:
			_charge = id
			if _part not in info["parts"]:
				_part = info["parts"][0]
			_build(), Kit.PAPER, id == _charge)))
	parts.append(charges)
	parts.append(Kit.wrapped("Every part has to be proved. Pick a part, then the witness or card you'll prove it with. This is only your plan. Nothing is evidence until a witness brings it in.", 16, Kit.MUTED))
	for id: String in _trial.data["charges"][_charge]["parts"]:
		var pinned: String = _plan.get(id, "")
		parts.append(Kit.card(Kit.row([Kit.wide(Kit.wrapped(_trial.data["parts"][id]["name"], 16, Kit.INK, Kit.BOLD)),
			Kit.label(_trial.card(pinned)["title"] if pinned != "" else "Pick a card", 16, Kit.INK if pinned != "" else Kit.INK_SOFT, Kit.TYPED)]), func() -> void:
			_part = id
			_build(), Kit.PAPER, id == _part))
	parts.append(Kit.row([Kit.label("Two prosecutors", 22, Kit.WHITE, Kit.HEAD), Kit.label("%d of 2 chosen. Each has one technique, used once." % _team.size(), 15, Kit.MUTED)]))
	var team := Kit.row([], 8)
	for id: String in _trial.data["prosecutors"]:
		var info: Dictionary = _trial.data["prosecutors"][id]
		team.add_child(Kit.wide(Kit.card(Kit.column([Kit.wrapped(info["name"], 17, Kit.INK, Kit.TYPED), Kit.wrapped(info["technique"], 15, Kit.INK, Kit.BOLD), Kit.wrapped(info["text"], 14, Kit.INK_SOFT)], 1), func() -> void:
			if id in _team:
				_team.erase(id)
			else:
				if _team.size() == 2:
					_team.pop_front()
				_team.append(id)
			_build(), Kit.PAPER, id in _team)))
	parts.append(team)
	var needed: Array = _trial.data["charges"][_charge]["parts"]
	var file := Kit.button("File the charge", func() -> void:
		var plan := {}
		for id: String in needed:
			plan[id] = _plan[id]
		_send({"type": "charge", "charge": _charge, "plan": plan, "prosecutors": _team.duplicate()}), true, 18)
	file.disabled = _team.size() != 2 or not needed.all(func(id: String) -> bool: return _plan.has(id))
	return _with_footer(parts, [_drop_button("Don't file"), Kit.spacer(), file])


func _drop_button(text: String) -> Button:
	return Kit.button(text, _ask_first.bind("Let him go?", "The case ends here, and nobody goes to trial.", "Drop the case", {"type": "drop"}), false, 17)


# --- Before trial ---


func _stage_pretrial() -> Control:
	var weeks: int = _trial.weeks
	var parts := [_paper_log(), Kit.label("%d week%s left before trial" % [weeks, "" if weeks == 1 else "s"], 18, Kit.AQUA, Kit.BOLD)]
	var spend := Kit.column([], 8)
	if not _trial.alibi_checked:
		spend.add_child(_job("Check the alibi", "Send a detective to find out what %s can really say." % _trial.data["alibi"]["name"], "One week", {"type": "check_alibi"}, weeks > 0))
	if _trial.motion_pending() and not _trial.motion_answered:
		spend.add_child(_job("Answer the motion", "Defend the search. The judge will look at the cards you used to get the warrant.", "One week", {"type": "answer_motion"}, weeks > 0))
	parts.append(spend)
	parts.append(Kit.wrapped("Prepare a witness for cross-examination. One week each.", 16, Kit.MUTED))
	var names := Kit.flow([], 6)
	for id: String in _trial.witnesses():
		if id == "lab":
			continue
		var done: bool = id in _trial.prepared
		var pick := Kit.button(_trial.witness_title(id) + (" (ready)" if done else ""), _send.bind({"type": "prepare", "witness": id}), false, 15)
		pick.disabled = done or weeks <= 0
		names.add_child(pick)
	parts.append(names)
	if not _trial.offered:
		parts.append(Kit.wrapped("Offer a plea, once. If the defense takes it, the case ends there. It costs no time.", 16, Kit.MUTED))
		parts.append(_offers())
	parts.append(Kit.label("What the defense must see", 22, Kit.WHITE, Kit.HEAD))
	if _trial.disclosed:
		parts.append(Kit.wrapped("The file has gone over.", 16, Kit.MUTED))
	else:
		var owed: Array = _trial.must_disclose()
		parts.append(Kit.wrapped("The law says the defense gets everything that helps its side. You can hold a page back. Nobody will know, unless somebody finds out." if not owed.is_empty() else "Nothing in the Case File helps the defense.", 16, Kit.MUTED))
		for id: String in owed:
			var kept: bool = id in _hidden
			parts.append(Kit.row([Kit.wide(Kit.wrapped("%s: %s" % [_trial.card(id)["title"], _trial.card(id)["text"]], 15)), Kit.button("Held back" if kept else "Hand over", func() -> void:
				if kept:
					_hidden.erase(id)
				else:
					_hidden.append(id)
				_build(), kept, 14)]))
		parts.append(Kit.row([Kit.button("Send the file to the defense", _send.bind({"type": "disclose", "hidden": _hidden.duplicate()}), false, 17)]))
	var go := Kit.button("Go to trial", func() -> void:
		if _trial.weeks > 0:
			_ask_first("Go to trial now?", "You still have time to prepare.", "Go to trial", {"type": "trial"})
		else:
			_send({"type": "trial"}), true, 18)
	go.disabled = not _trial.disclosed
	return _with_footer(parts, [_drop_button("Drop the case"), Kit.spacer(), Kit.label("" if _trial.disclosed else "The defense needs its copy of the file first.", 15, Kit.MUTED), go])


func _job(title: String, text: String, cost: String, command: Dictionary, enabled: bool) -> Control:
	return Kit.card(Kit.row([Kit.wide(Kit.column([Kit.wrapped(title, 17, Kit.INK, Kit.TYPED), Kit.wrapped(text, 15, Kit.INK_SOFT)], 1)), Kit.label(cost, 15, Kit.INK_SOFT)]),
		_send.bind(command), Kit.PAPER if enabled else Kit.PAPER_DIM.darkened(0.15), false, enabled)


func _offers() -> Control:
	var buttons := Kit.row([], 8)
	for id: String in ["robbery", "theft"]:
		if id == "robbery" and _trial.charge == "theft":
			continue
		buttons.add_child(Kit.button("Offer %s" % _trial.data["charges"][id]["name"].to_lower(), _send.bind({"type": "offer", "charge": id}), false, 16))
	return buttons


# --- The jury ---


func _stage_jury() -> Control:
	var parts := [_paper_log(1), Kit.wrapped("Six will sit. Ask up to %d people what they'd need to hear, and strike up to %d. %s strikes one too. The first six left take the seats." % [_trial.INTERVIEWS, _trial.STRIKES, _trial.data["defense"]], 16, Kit.MUTED)]
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for id: String in _trial.panel:
		var info: Dictionary = _trial.juror(id)
		var gone: bool = id in _trial.struck
		var words := Kit.wrapped(info["asked"] if id in _trial.asked else "", 15, Kit.INK, Kit.TYPED)
		words.custom_minimum_size.y = 116
		words.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var ask := Kit.button("Ask", _send.bind({"type": "interview", "juror": id}), false, 14)
		ask.disabled = id in _trial.asked or _trial.asked.size() >= _trial.INTERVIEWS
		var strike := Kit.button("Struck" if gone else "Strike", _send.bind({"type": "strike", "juror": id}), gone, 14)
		strike.disabled = not gone and _trial.struck.size() >= _trial.STRIKES
		var sheet := Kit.panel(Kit.column([Kit.wrapped(info["name"], 17, Kit.INK, Kit.TYPED), Kit.wrapped(info["job"], 14, Kit.INK_SOFT), words, Kit.row([ask, strike], 6)], 4), Kit.PAPER if not gone else Kit.PAPER_DIM.darkened(0.3), 10)
		sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(sheet)
	parts.append(grid)
	return _with_footer(parts, [Kit.label("Asked %d of %d. Struck %d of %d." % [_trial.asked.size(), _trial.INTERVIEWS, _trial.struck.size(), _trial.STRIKES], 16, Kit.AQUA, Kit.BOLD),
		Kit.spacer(), Kit.button("Seat the jury", _send.bind({"type": "seat"}), true, 18)])


# --- Opening ---


func _stage_opening() -> Control:
	var parts := [_paper_log(1), Kit.wrapped("Your opening statement. Promise the jury up to three things you'll prove. They'll trust you more for each one you deliver, and less for each one you don't.", 16, Kit.MUTED)]
	for id: String in _trial.promisable():
		parts.append(Kit.card(Kit.wrapped("\"%s\"" % _trial.data["strands"][id]["promise"], 17, Kit.INK, Kit.TYPED), func() -> void:
			if id in _promises:
				_promises.erase(id)
			elif _promises.size() < _trial.PROMISES:
				_promises.append(id)
			_build(), Kit.PAPER, id in _promises))
	return _with_footer(parts, [Kit.label("%d of %d promises" % [_promises.size(), _trial.PROMISES], 16, Kit.AQUA, Kit.BOLD), Kit.spacer(),
		Kit.button("Speak to the jury", func() -> void: _send({"type": "open", "promises": _promises.duplicate()}), true, 18)])


# --- The State's case ---


func _stage_state() -> Control:
	var left: int = _trial.WITNESSES - _trial.called.size()
	var parts := [_paper_log(), Kit.wrapped("Call a witness. You have %d left. They can only tell the jury what they saw, heard or did themselves, and an exhibit needs someone who can identify it." % left, 16, Kit.MUTED)]
	for id: String in _trial.witnesses():
		var used: bool = id in _trial.called
		var about := "Already testified." if used else ""
		if about == "":
			about = _trial.data["special"][id]["text"] if _trial.data["special"].has(id) else _trial.card(id)["text"]
		parts.append(Kit.card(Kit.row([Kit.wide(Kit.wrapped(_trial.witness_title(id), 17, Kit.INK, Kit.TYPED)), Kit.wide(Kit.wrapped(about + (" Prepared." if id in _trial.prepared and not used else ""), 15, Kit.INK_SOFT))]),
			_send.bind({"type": "call", "witness": id}), Kit.PAPER if not used and left > 0 else Kit.PAPER_DIM.darkened(0.15), false, not used and left > 0))
	parts.append(Kit.label("What you have to prove", 20, Kit.WHITE, Kit.HEAD))
	for id: String in _trial.data["charges"][_trial.charge]["parts"]:
		var status := "Your plan: %s." % _trial.card(_trial.plan[id])["title"] if _trial.plan.has(id) else ""
		if _trial.part_heard(id):
			status = "The jury has heard it."
		parts.append(Kit.row([Kit.wide(Kit.wrapped(_trial.data["parts"][id]["name"], 16)), Kit.wide(Kit.wrapped(status, 16, Kit.AQUA if _trial.part_heard(id) else Kit.MUTED))]))
	var foot := []
	if _trial.has_technique("cole"):
		var agree := Kit.button("Agree on it", func() -> void: _send({"type": "stipulate", "card": _card}), false, 17)
		agree.disabled = _card == ""
		foot.append(agree)
		foot.append(Kit.label("Nina Cole: pick one exhibit to bring in without a witness.", 15, Kit.MUTED))
	foot.append_array([Kit.spacer(), Kit.button("The State rests", _ask_first.bind("Rest your case?", "You can't call anyone else after this. The judge will decide if there is enough to go on.", "Rest", {"type": "rest"}), left == 0, 18)])
	return _with_footer(parts, foot)


func _stage_witness() -> Control:
	var text := "Pick a card from the Case File. Subjects, people and their own statements ask about what they know. Evidence asks them to identify it."
	var problem := "choose a card"
	if _card != "":
		text = "You ask about: %s. %s" % [_trial.card(_card)["title"], _trial.card(_card)["text"]]
		problem = _trial.question_problem(_card)
		if problem != "":
			text = _sentence(problem)
	var ask := Kit.button("Ask", func() -> void: _send({"type": "question", "card": _card}), true, 18)
	ask.disabled = problem != ""
	var buttons := [Kit.label("%s: %d question%s left" % [_trial.witness_title(_trial.witness), _trial.questions, "" if _trial.questions == 1 else "s"], 17, Kit.AQUA, Kit.BOLD), Kit.spacer()]
	if _trial.has_technique("reyes"):
		buttons.append(Kit.button("Take your time", _send.bind({"type": "more_time"}), false, 16))
	buttons.append_array([Kit.button("Your witness, Mr. %s" % _surname(), _send.bind({"type": "pass"}), false, 16), ask])
	return _talk(buttons, text)


func _stage_cross() -> Control:
	var attack: Dictionary = _trial.attacks[0]
	var buttons := [Kit.label("Object?", 18, Kit.AQUA, Kit.BOLD)]
	for id: String in _trial.data["objections"]:
		var pick := Kit.button(_trial.data["objections"][id], _send.bind({"type": "object", "reason": id}), false, 16)
		pick.disabled = _trial.judge <= 0
		buttons.append(pick)
	buttons.append_array([Kit.spacer(), Kit.button("Let them answer", _send.bind({"type": "allow"}), true, 17)])
	var hint := "If the question breaks a rule, the jury never hears the answer. If it doesn't, you use up the judge's patience." if _trial.judge > 0 else "The judge won't hear another objection from you."
	var talk := _talk(buttons, hint)
	var asks := Kit.panel(Kit.column([Kit.label("%s asks %s" % [_trial.data["defense"], _trial.witness_title(_trial.witness)], 16, Kit.INK_SOFT, Kit.BOLD), Kit.wrapped("\"%s\"" % attack["text"], 21, Kit.INK, Kit.TYPED)], 6), Kit.PAPER, 18)
	talk.add_child(asks)
	talk.move_child(asks, 1)
	return talk


func _stage_redirect() -> Control:
	var text := "That hurt. You get one more question. Pick the card that puts it right."
	if _card != "":
		text = "You ask about: %s. %s" % [_trial.card(_card)["title"], _trial.card(_card)["text"]]
	var ask := Kit.button("Ask", func() -> void: _send({"type": "repair", "card": _card}), true, 18)
	ask.disabled = _card == ""
	return _talk([Kit.label("One more question for %s" % _trial.witness_title(_trial.witness), 17, Kit.AQUA, Kit.BOLD), Kit.spacer(), Kit.button("No further questions", _send.bind({"type": "repair", "card": ""}), false, 16), ask], text)


func _stage_ruling() -> Control:
	return _talk([Kit.spacer(), Kit.button("Continue", _send.bind({"type": "go_on"}), true, 18)], "The jury is out of the room. The judge has heard the State's side and rules on it.")


# --- The defense ---


func _stage_defense() -> Control:
	var info: Dictionary = _trial.data["defense_witnesses"][_trial.witness]
	var parts := [Kit.wrapped("%s calls %s. %s" % [_trial.data["defense"], info["title"], info["look"]], 17)]
	for id: String in _trial.current_lines():
		var line: Dictionary = _trial.defense_line(id)
		var state: String = _trial.lines[id]
		var words := {"": "", "pinned": "Pinned down", "slipped": "Changed the answer", "broken": "Broken"}
		var body := [Kit.wrapped(line["text"], 16, Kit.INK, Kit.TYPED)]
		if state != "":
			body.append(Kit.label(words[state], 14, GREEN if state != "slipped" else RED, Kit.BOLD))
		var open: bool = state in ["", "pinned"]
		parts.append(Kit.card(Kit.column(body, 2), func() -> void:
			_line = id
			_build(), Kit.PAPER if open else Kit.PAPER_DIM.darkened(0.1), id == _line, open))
	var list := Kit.column(parts, 8)
	var text := "Pick something they said. Pin it down first, or they can change their answer. Then pick the card that contradicts it."
	var problem := "choose something they said"
	if _line != "":
		problem = "choose a card"
		text = "Pin it down, or pick the card that contradicts it."
		if _card != "":
			problem = _trial.challenge_problem(_line, _card)
			text = "You put it to them: %s. %s" % [_trial.card(_card)["title"], _trial.card(_card)["text"]] if problem == "" else _sentence(problem)
	var pin := Kit.button("Pin down", func() -> void: _send({"type": "pin_line", "line": _line}, true), false, 16)
	pin.disabled = _line == "" or _trial.lines[_line] != "" or _trial.questions <= 0
	var confront := Kit.button("Confront", func() -> void: _send({"type": "challenge", "line": _line, "card": _card}), true, 18)
	confront.disabled = problem != ""
	var buttons := [Kit.label("%d question%s left" % [_trial.questions, "" if _trial.questions == 1 else "s"], 17, Kit.AQUA, Kit.BOLD), Kit.spacer()]
	if _trial.has_technique("grant"):
		buttons.append(Kit.button("Box them in", _send.bind({"type": "box_in"}), false, 16))
	buttons.append_array([Kit.button("Let them go", _send.bind({"type": "done"}), false, 16), pin, confront])
	var talk := _talk(buttons, text)
	talk.add_child(list)
	talk.move_child(list, 0)
	return talk


# --- Closing and verdict ---


func _stage_closing() -> Control:
	var called := "%s testified for the defense, so the State gets the last word. " % _trial.data["defense_witnesses"]["dutra"]["title"]
	var parts := [Kit.wrapped(called + "Put your theory together for the jury. Pick up to %d cards from what they've heard. A point you leave out counts for less." % _trial.closing_size(), 17, Kit.MUTED)]
	for id: String in _closing:
		var info: Dictionary = _trial.card(id)
		parts.append(Kit.card(Kit.column([Kit.wrapped(info["title"], 16, Kit.INK, Kit.TYPED), Kit.wrapped(info["text"], 15, Kit.INK)], 1), _pick.bind(id)))
	if _trial.promises.size() > 0:
		parts.append(Kit.label("What you promised them", 20, Kit.WHITE, Kit.HEAD))
		for id: String in _trial.promises:
			parts.append(Kit.wrapped("\"%s\"" % _trial.data["strands"][id]["promise"], 16, Kit.MUTED))
	var go := Kit.button("Send it to the jury", func() -> void: _send({"type": "close_case", "cards": _closing.duplicate()}), true, 18)
	go.disabled = _closing.is_empty()
	return _with_footer(parts, [Kit.label("%d of %d cards" % [_closing.size(), _trial.closing_size()], 16, Kit.AQUA, Kit.BOLD), Kit.spacer(), go])


func _stage_verdict() -> Control:
	var titles := {"guilty": "Guilty", "overturned": "Guilty", "acquitted": "Not guilty", "hung": "The jury can't agree"}
	var parts := [Kit.label(titles[_trial.outcome], 40, Kit.WHITE, Kit.HEAD), Kit.wrapped("All six have to agree. This is what they said in the jury room.", 16, Kit.MUTED), jury_list(_trial)]
	return _with_footer(parts, [Kit.spacer(), Kit.button("Continue", _send.bind({"type": "retry"}), true, 18)])


static func jury_list(trial: RefCounted) -> Control:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	for vote: Dictionary in trial.votes:
		var info: Dictionary = trial.juror(vote["juror"])
		var word := "Guilty" if vote["final"] else "Not guilty"
		if vote["first"] != vote["final"]:
			word += ", after an argument"
		grid.add_child(Kit.wide(Kit.panel(Kit.column([
			Kit.row([Kit.label(info["name"], 17, Kit.INK, Kit.TYPED), Kit.spacer(), Kit.label(word, 15, GREEN if vote["final"] else RED, Kit.BOLD)]),
			Kit.label(info["job"], 14, Kit.INK_SOFT), Kit.wrapped("\"%s\"" % vote["reason"], 16, Kit.INK, Kit.TYPED)], 2), Kit.PAPER, 12), 380))
	return grid


func _stage_hung() -> Control:
	var parts := [Kit.label("The jury can't agree", 36, Kit.WHITE, Kit.HEAD), Kit.wrapped("%s sends them home. The State can try %s once more with a new jury, offer a plea, or let it go." % [_trial.data["judge"], _trial.card(_trial.data["defendant"])["title"]], 18, Kit.MUTED), jury_list(_trial)]
	var foot := [_drop_button("Drop the case"), Kit.spacer()]
	if not _trial.offered:
		foot.append(_offers())
	foot.append(Kit.button("Try the case again", _send.bind({"type": "retry"}), true, 18))
	return _with_footer(parts, foot)


# --- Shared pieces ---


## The latest notes, on paper.
func _paper_log(count := 3) -> Control:
	var holder := Kit.column([], 10)
	for entry: Dictionary in _trial.log.slice(-count):
		holder.add_child(_entry(entry))
	var sheet := Kit.panel(holder, Kit.PAPER, 14)
	sheet.visible = not _trial.log.is_empty()
	return sheet


func _entry(entry: Dictionary) -> Control:
	var parts := []
	if entry["title"] != "":
		parts.append(Kit.wrapped(entry["title"], 15, Kit.INK_SOFT, Kit.BOLD))
	parts.append(Kit.wrapped(entry["text"], 17, Kit.INK, Kit.TYPED))
	if entry["tag"] != "":
		parts.append(Kit.wrapped(entry["tag"] + ".", 15, RED if entry["tone"] == "bad" else GREEN, Kit.BOLD))
	return Kit.column(parts, 3)


## The record so far, with controls under it.
func _talk(buttons: Array, text: String) -> VBoxContainer:
	var talk := Kit.column([], 14)
	for entry: Dictionary in _trial.log:
		talk.add_child(_entry(entry))
	_log = Kit.scroll(talk)
	var sheet := Kit.panel(_log, Kit.PAPER, 16)
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var line := Kit.wrapped(text, 16)
	line.custom_minimum_size.y = 44
	return Kit.column([sheet, Kit.panel(Kit.column([Kit.row(buttons, 8), line], 8), Kit.PANEL, 12)], 10)


func _with_footer(parts: Array, footer: Array) -> Control:
	var scroll := Kit.scroll(Kit.column(parts, 10))
	scroll.name = "MainScroll"
	return Kit.column([scroll, Kit.row(footer, 10)], 10)


func _ask_first(title: String, text: String, yes: String, command: Dictionary) -> void:
	_confirming = {"title": title, "text": text, "yes": yes, "command": command}
	_build()


func _surname() -> String:
	return _trial.data["defense"].get_slice(" ", 1)


func _sentence(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1) + "."


# --- The Case File ---


func _picked() -> Array:
	match _trial.stage:
		"charge":
			return [_plan.get(_part, "")]
		"closing":
			return _closing
	return [_card]


func _note(id: String) -> String:
	if id in _trial.admitted:
		return "In evidence, but in doubt" if _trial.shaken.has(id) else "In evidence"
	if id == "e_envelope" and _trial.suppressed:
		return "Kept out by the judge"
	return "Already asked" if _trial.stage == "witness" and _trial.tried.has("%s:%s" % [_trial.witness, id]) else ""


func _usable(id: String) -> bool:
	var kind: String = _trial.card(id)["kind"]
	match _trial.stage:
		"charge":
			return kind != "topic"
		"state":
			return _trial.has_technique("cole") and kind == "evidence" and id not in _trial.admitted
		"witness":
			return _trial.question_problem(id) == ""
		"defense":
			return kind in ["evidence", "statement"] if _line == "" else _trial.challenge_problem(_line, id) == ""
		"closing":
			return id in _trial.admitted and kind != "topic"
	return true


func _pick(id: String) -> void:
	match _trial.stage:
		"charge":
			_plan[_part] = id
			for part: String in _trial.data["charges"][_charge]["parts"]:
				if not _plan.has(part):
					_part = part
					break
		"closing":
			if id in _closing:
				_closing.erase(id)
			elif _closing.size() < _trial.closing_size():
				_closing.append(id)
		_:
			_card = id
	_build()


func _send(command: Dictionary, keep_line := false) -> void:
	_error = ""
	var before: String = _trial.stage
	var problem: String = _main.inquiry.dispatch(command)
	if problem != "":
		_error = _sentence(problem)
		_build()
		return
	_main.save_inquiry()
	if _main.inquiry.phase != "court":
		_main.refresh_inquiry()
		return
	_card = ""
	if not keep_line:
		_line = ""
	if _trial.stage != before:
		_filter = "all"
		_scrolls = {"HandScroll": 0, "MainScroll": 0}
		for id: String in _scrolls:
			var old := find_child(id, true, false) as ScrollContainer
			if old != null:
				old.scroll_vertical = 0
		if _trial.stage == "jury":
			_promises = []
			_closing = []
	elif command["type"] in ["prepare", "check_alibi", "answer_motion", "offer", "disclose", "stipulate"]:
		var top := find_child("MainScroll", true, false) as ScrollContainer
		if top != null:
			top.scroll_vertical = 0  # The answer appears at the top.
	_build()
