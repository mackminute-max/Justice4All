extends Control
## The courtroom while somebody is on the stand. The witness is in the middle, the jury and the clipboard on the right, and the two prosecutors on the left.
## The exact words appear along the bottom before they're said. Pointing at an action or moving to it with the keyboard shows its words, and a click says them.
## With a finger, the first tap shows the words and the second says them.

const Look := preload("res://ui/look/look.gd")

const COMPOSURE_DOTS := 8
const ATTENTION_DOTS := 9

var host: Control
var _who := ""  # the witness, kept for a moment after they've stepped down
var _subject := ""
var _with := ""  # what the player means to hold up
var _verb := ""  # the action whose words are showing
var _verb_before := ""
var _armed_at := 0
var _after := false  # the witness has gone, and the player is reading how it ended
var _caption: Control
var _focus: Control
var _tapped := ""  # the action whose words were showing when the finger came down


func _init(on: Control) -> void:
	host = on


func _ready() -> void:
	_who = host.trial.witness
	# The finger also moves the pointer onto the action, which shows its words an instant before this. Those don't count as seen yet.
	host.touched.connect(func() -> void: _tapped = _verb_before if Time.get_ticks_msec() - _armed_at < 60 else _verb)
	_choose_subject()
	_build()


func _send(command: Dictionary) -> void:
	var stage: String = host.trial.stage
	var before: String = host.trial.witness
	if not host.send(command, true):
		return
	_with = ""
	_verb = ""
	var trial = host.trial
	if trial.stage == "over":
		_after = true
	elif trial.witness != before:
		# Show how it ended before anybody new sits down.
		if trial.witness != "" or trial.log.is_empty():
			host.refresh()
			return
		_after = true
	if trial.stage != stage:
		_choose_subject()
	elif trial.stage in ["stand", "theirs"] and _why_not("ask") != "" and _why_not("pin") != "":
		# There's nothing plain left to ask about this, so move on to the next thing on the clipboard.
		for id: String in _clipboard():
			if id == "basic" or not trial.is_claim(id) and not trial.heard.has(id):
				if not trial.already("ask", id):
					_subject = id
					break
	_build()


func _choose_subject() -> void:
	var ids := _clipboard()
	_subject = ids[0] if not ids.is_empty() else ""


## What can be asked about without opening the Case File.
func _clipboard() -> Array:
	var trial = host.trial
	match trial.stage:
		"stand": return ["basic"] + trial.subjects(_who)
		"theirs": return trial.claims_made
	return []


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_focus = null
	var trial = host.trial
	add_child(Look.backdrop("res://art/rooms/courtroom.png", "The courtroom: the judge's bench, the witness stand, the jury box along the right wall, two lawyers' tables"))
	add_child(Look.title_card("Courtroom 4", "The State's case" if not trial.rested else "The defense's case", host.when(), Look.GOLD))
	if _after:
		host.signs(self, "Go on", host.refresh, "next")
	elif trial.stage in ["stand", "theirs"]:
		host.signs(self, "No further questions", _done, "done")
	else:
		host.signs(self)
	_witness()
	_exchange()
	_prosecutors()
	_jury()
	_list()
	_bottom()
	if _focus != null:
		Look.focus(_focus)


# --- The room ---


func _witness() -> void:
	var trial = host.trial
	var art: String = trial.court["special"][_who]["art"] if trial.court["special"].has(_who) else _who
	add_child(Look.place(Look.portrait(art, trial.expression(_who), trial.title_of(_who), Vector2(240, 352)), 290, 84))
	var sign_ := Look.box(Look.title(trial.title_of(_who), 25 / Look.text_scale), Look.PAPER, 10, 4)
	add_child(sign_)
	sign_.reset_size()
	sign_.position = Vector2(410 - sign_.get_combined_minimum_size().x / 2, 438)


## What was just said: the question on a strip of paper, and the answer beside the witness.
func _exchange() -> void:
	var trial = host.trial
	var talk := Look.column([], 10)
	for entry: Dictionary in trial.log:
		if entry["said"] != "":
			var from := "%s: " % trial.title_of(entry["from"]).get_slice(" ", 1).to_upper()
			talk.add_child(Look.box(Look.wrapped(from + str(entry["said"]).trim_prefix("\"").trim_suffix("\""), 13), Look.PAPER, 10, 0, 2))
		if entry["text"] != "":
			talk.add_child(_spoken(entry["text"]))
		if entry["tag"] != "":
			var words := Look.row([Look.wrapped(entry["tag"].to_upper(), 17, Look.TITLE)], 8)
			if entry["tone"] != "":
				words.add_child(Look.symbol("check" if entry["tone"] == "good" else "no", 18))
			talk.add_child(Look.box(words, Look.PAPER, 9, 0, 3))
	var scroller := Look.scroll(talk)
	add_child(Look.place(scroller, 536, 78, 382, 414))


## Only spoken words get a balloon. Anything with a gesture in it is told on square paper.
func _spoken(text: String) -> Control:
	if text.count("\"") == 2 and text.begins_with("\"") and text.ends_with("\""):
		var balloon := Look.balloon(text.trim_prefix("\"").trim_suffix("\""), 344, Vector2(-1, 0), 17, 400)
		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 22)
		margin.add_child(balloon)
		return margin
	return Look.box(Look.wrapped(text, 16), Look.PAPER, 14, 4, 3)


func _prosecutors() -> void:
	var trial = host.trial
	if _after:
		return
	var asker: Dictionary = trial.rules["prosecutors"][trial.by]
	var dots := Look.dots(mini(trial.composure_seen(), COMPOSURE_DOTS), COMPOSURE_DOTS, 14)
	_side_card(trial.by, asker["name"], "%s's composure" % trial.title_of(_who).get_slice(" ", 1 if _who != "lab" else 2), dots, "composure", "", 146, 146)
	var second: String = trial.watcher()
	var eyes := Look.dots(mini(trial.attention_seen(), ATTENTION_DOTS), ATTENTION_DOTS, 12)
	_side_card(second, trial.title_of(second), "The jury's attention", eyes, "attention", trial.face, 304, 188)


func _side_card(id: String, name_: String, what: String, dots: Control, term: String, whisper: String, y: float, tall: float) -> void:
	var words := Look.column([Look.label(name_.to_upper(), 20 / Look.text_scale, Look.TITLE)], 3)
	if id != host.trial.by and host.trial.can_stand_up():
		var swap := Look.button("Let them ask", func() -> void:
			_send({"type": "stand_up", "by": id}), Look.PAPER, 15 / Look.text_scale)
		words.add_child(swap)
	var inside := Look.column([Look.row([Look.portrait(id, "calm", name_, Vector2(56, 68)), words], 9)], 4)
	var help := Look.row([Look.label(what, 12.5 / Look.text_scale), Look.button("?", host.explain.bind(term), Look.PAPER, 11 / Look.text_scale, Look.TYPED)], 7)
	inside.add_child(help)
	inside.add_child(dots)
	if whisper != "":
		inside.add_child(Look.fitted("\"%s\"" % whisper, 12.5, Vector2(226, 34)))
	add_child(Look.place(Look.box(inside, Look.PAPER, 10), 16, y, 256, tall))


func _jury() -> void:
	var trial = host.trial
	for i in trial.jury.size():
		var info: Dictionary = trial.jury[i]
		var face: String = trial.juror_face(info["id"])
		var hit := Button.new()
		hit.flat = true
		hit.tooltip_text = "%s, %s" % [info["name"], info["job"].to_lower()]
		hit.pressed.connect(func() -> void: host.note(info["name"], "%s. When the lawyers asked: %s" % [info["job"], info["asked"]]))
		hit.add_child(Look.portrait(info["id"], face, info["name"].get_slice(" ", 0), Vector2(106, 104)))
		add_child(Look.place(hit, 928 + (i % 3) * 112, 80 + (i / 3) * 110, 106, 104))


# --- The clipboard ---


func _list() -> void:
	var trial = host.trial
	var board := Look.texture("res://art/interface/clipboard.png")
	var back := TextureRect.new()
	back.texture = board
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(Look.place(back, 924, 306, 340, 486))
	var list := Look.column([], 7)
	var title := "Questions"
	if _after:
		title = "Notes"
		list.add_child(Look.wrapped("%s steps down." % trial.title_of(_who), 14))
	elif trial.stage in ["stand", "theirs"]:
		title = "Questions" if trial.stage == "stand" else "What they've said"
		var ids := _clipboard()
		if _subject not in ids and _subject != "":
			ids = ids + [_subject]
		for id: String in ids:
			list.add_child(_subject_card(id))
		if trial.stage == "stand":
			list.add_child(Look.button("Something else", func() -> void:
				host.choose("Ask about", func(_id: String) -> bool: return not trial.is_claim(_id), "Ask about this", _take_subject), Look.PAPER, 18))
	elif trial.stage == "direct":
		title = "Their story"
		list.add_child(Look.wrapped("%s is asking %s to tell it. An objection comes before the answer." % [trial.lawyer()["name"], trial.title_of(_who)], 14))
		for id: String in trial.claims_made:
			list.add_child(Look.box(Look.wrapped(trial.claim(id)["title"], 14), Look.PAPER, 9, 0, 2))
	else:
		title = "What they raised"
		for ask: Dictionary in trial.landed:
			list.add_child(Look.box(Look.wrapped(ask["text"], 13), Look.PAPER, 9, 0, 2))
		if trial.landed.is_empty():
			list.add_child(Look.wrapped("Nothing yet. An objection comes before the answer.", 14))
	add_child(Look.place(Look.title(title, 25 / Look.text_scale), 960, 384))
	add_child(Look.place(Look.scroll(list), 948, 416, 294, 300))


func _subject_card(id: String) -> Control:
	var trial = host.trial
	var words := Look.row([], 8)
	if id != "basic" and trial.inv.number(id) > 0:
		words.add_child(Look.marker(trial.inv.number(id), 24))
	words.add_child(Look.wrapped(trial.subject_name(id), 13.5))
	if id != "basic":
		if trial.broken.has(id):
			words.add_child(Look.symbol("no", 16))
		elif trial.heard.has(id) and not trial.is_claim(id):
			words.add_child(Look.symbol("check", 16))
	elif trial.already("ask", "basic"):
		words.add_child(Look.symbol("check", 16))
	return Look.card(words, _take_subject.bind(id), Look.TEAL if id == _subject else Look.PAPER, 9)


func _take_subject(id: String) -> void:
	_subject = id
	_with = ""
	_verb = "ask"
	_build()


# --- The words at the bottom ---


func _bottom() -> void:
	var trial = host.trial
	if _after:
		return
	match trial.stage:
		"stand", "theirs": _actions()
		"cross", "direct": _objections()
		"repair": _repair()


func _say_caption(who: String, words: String, below := "", tall := 128.0) -> void:
	if _caption != null and is_instance_valid(_caption) and _caption.get_parent() == self:
		remove_child(_caption)
		_caption.queue_free()
	var inside := Control.new()
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var text := Look.fitted(words, 18, Vector2(860, tall - 54 if who != "" else tall - 32))
	if who != "":
		inside.add_child(Look.place(Look.title(who, 18 / Look.text_scale), 14, 5))
		inside.add_child(Look.place(text, 14, 27))
	else:
		inside.add_child(Look.place(text, 14, 10))
	if below != "":
		inside.add_child(Look.place(Look.fitted(below, 12.5, Vector2(860, 18)), 14, tall - 25))
	_caption = Look.box(null, Look.PAPER, 0)
	_caption.add_child(inside)
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(Look.place(_caption, 16, 500, 892, tall))


func _actions() -> void:
	var trial = host.trial
	var x := 16.0
	var first: Button
	for verb: String in ["ask", "pin", "confront", "small"]:
		var why := _why_not(verb)
		var name_: String = trial.rules["verbs"][verb]["name"]
		if verb == "confront" and _with != "":
			name_ = "Confront: say it"
		var button := Look.button("", _press.bind(verb), Look.CORAL if verb == "confront" and _with != "" else Look.PAPER)
		var inside := Look.row([Look.symbol({"ask": "talk"}.get(verb, verb), 24), Look.title(name_, 25 / Look.text_scale)], 10)
		inside.alignment = BoxContainer.ALIGNMENT_CENTER
		inside.set_anchors_preset(Control.PRESET_FULL_RECT)
		button.add_child(inside)
		button.disabled = why != ""
		if why != "":
			inside.modulate = Color(1, 1, 1, 0.45)
		button.mouse_entered.connect(_arm.bind(verb))
		button.focus_entered.connect(_arm.bind(verb))
		add_child(Look.place(button, x, 640, 214, 62))
		x += 226
		if why == "" and (first == null or verb == _verb):
			first = button
	_focus = first
	if first == null:
		_say_caption("", trial.say_problem("small", "").left(1).to_upper() + trial.say_problem("small", "").substr(1) + "." if trial.say_problem("small", "") != "" else "There's nothing left to ask about that. Choose another subject, or finish with this witness.")
	else:
		_arm(_verb if _verb != "" and _why_not(_verb) == "" else "ask" if _why_not("ask") == "" else "pin" if _why_not("pin") == "" else "confront")


func _why_not(verb: String) -> String:
	var trial = host.trial
	if verb == "small":
		return "done" if trial.already("small", "") else trial.say_problem("small", "")
	if verb == "confront" and _with == "":
		return trial.say_problem("small", "")
	var problem: String = trial.say_problem(verb, _subject, _with if verb == "confront" else "")
	return problem if problem != "" else "said" if trial.already(verb, _subject, _with if verb == "confront" else "") else ""


## Shows the words an action would say.
func _arm(verb: String) -> void:
	if _why_not(verb) != "":
		return
	var trial = host.trial
	if verb != _verb:
		_verb_before = _verb
		_armed_at = Time.get_ticks_msec()
	_verb = verb
	var words := "Choose something to hold up." if verb == "confront" and _with == "" else str(trial.line(verb, _subject, _with if verb == "confront" else ""))
	_say_caption(trial.title_of(trial.by), words, trial.rules["verb_help"]["ours" if trial.stage == "stand" else "theirs"][verb])


func _press(verb: String) -> void:
	if host.by_touch and _tapped != verb:
		_tapped = verb
		_arm(verb)
		return
	if verb == "confront" and _with == "":
		_hold_up()
		return
	_send({"type": "say", "verb": verb, "subject": "" if verb == "small" else _subject, "with": _with if verb == "confront" else ""})


func _hold_up() -> void:
	var trial = host.trial
	var subject := _subject
	host.choose("Hold up what?", func(id: String) -> bool: return trial.say_problem("confront", subject, id) == "" and trial.card(id)["kind"] in ["evidence", "statement", "record", "claim"], "Hold this up", func(id: String) -> void:
		_with = id
		_verb = "confront"
		_build(), [], subject if trial.stage == "stand" and subject != "basic" else "")


func _done() -> void:
	var trial = host.trial
	if trial.say_problem("small", "") == "" and not trial.asked.keys().any(func(key: String) -> bool: return key.begins_with(_who + ":")):
		host.note("Ask nothing?", "You haven't asked %s anything." % trial.title_of(_who), [{"text": "No questions", "call": _send.bind({"type": "pass"})}])
		return
	_send({"type": "pass"})


## The defense has asked something. It hasn't been answered yet.
func _objections() -> void:
	var trial = host.trial
	_say_caption(trial.lawyer()["name"], trial.pending()["text"], "Nobody has answered yet.", 106)
	var allow := Look.card(_two_lines("Let them answer", ""), func() -> void: _send({"type": "allow"}), Look.CORAL, 8)
	add_child(Look.place(allow, 16, 618, 160, 90))
	_focus = allow
	var x := 184.0
	for ground: String in trial.rules["objections"]:
		var info: Dictionary = trial.rules["objections"][ground]
		var card := Look.card(_two_lines(info["name"], info["text"]), func() -> void: _send({"type": "object", "ground": ground}), Look.PAPER, 7, trial.warnings < trial.rules["warnings"])
		add_child(Look.place(card, x, 618, 176, 90))
		x += 183


func _two_lines(name_: String, text: String) -> Control:
	if text == "":
		return Look.fitted(name_.to_upper(), 21, Vector2(140, 72), Look.TITLE, Look.INK, true)
	return Look.column([Look.label(name_.to_upper(), 18 / Look.text_scale, Look.TITLE), Look.fitted(text, 12.5, Vector2(162, 56))], 0)


func _repair() -> void:
	var trial = host.trial
	_say_caption(trial.title_of(trial.by), trial.repair_line(_with) if _with != "" else "You get one more question, about something they just raised.")
	var pick := Look.button("Choose what to ask about" if _with == "" else "Choose something else", func() -> void:
		host.choose("One more question", func(id: String) -> bool: return not trial.is_claim(id) and not trial.kept_out.has(id) and trial.card(id)["kind"] in ["evidence", "statement", "record"], "Ask about this", func(id: String) -> void:
			_with = id
			_build()), Look.PAPER if _with != "" else Look.CORAL, 22)
	add_child(Look.place(pick, 16, 642, 330, 58))
	_focus = pick
	if _with != "":
		var ask := Look.button("Ask it", func() -> void: _send({"type": "repair", "card": _with}), Look.CORAL, 24)
		add_child(Look.place(ask, 360, 642, 200, 58))
		_focus = ask
	add_child(Look.place(Look.button("Let the witness go", func() -> void: _send({"type": "repair", "card": ""}), Look.PAPER, 22), 638, 642, 270, 58))
