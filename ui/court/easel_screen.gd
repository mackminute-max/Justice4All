extends Control
## The easel pad: both stories, part by part, as the jury has them. It is shown between witnesses, for the rebuttal and for the closing argument.

const Look := preload("res://ui/look/look.gd")

var host: Control
var _at_table := false
var _next := ""


func _init(on: Control) -> void:
	host = on


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var trial = host.trial
	add_child(Look.backdrop("res://art/rooms/courtroom.png", "The courtroom: the judge's bench, the witness stand, the jury box along the right wall, two lawyers' tables"))
	if _at_table:
		_counsel_table()
		return
	var name_: String = {"state": "Between witnesses", "rebuttal": "Rebuttal", "closing": "Your closing"}[trial.stage]
	add_child(Look.title_card(name_, "State Attorney", host.when(), Look.GOLD))
	match trial.stage:
		"state":
			host.signs(self, "The State rests" if not trial.called.is_empty() else "", func() -> void:
				var words := "You can't call anybody else after this."
				var gaps: Array = trial.rules["charges"][trial.charge]["parts"].filter(func(part: String) -> bool: return not trial.covered(part))
				if not gaps.is_empty():
					words += "\n\nThe judge may ask about this.\n" + "\n".join(gaps.map(func(part: String) -> String: return trial.rules["part_names"][part]))
				host.note("Rest the State's case?", words, [{"text": "The State rests", "call": host.send.bind({"type": "rest"})}]), "done")
		"rebuttal":
			host.signs(self, "No rebuttal", host.send.bind({"type": "no_rebuttal"}), "done")
		"closing":
			host.signs(self, "Give your closing" if not trial.arguments.is_empty() else "", host.send.bind({"type": "close"}), "talk")
	var hint: String = {"state": "Call your witnesses in any order. You may call %s." % ["none", "one", "two", "three"][trial.rules["witnesses"]],
		"rebuttal": "One witness may answer something the defense brought up.",
		"closing": "Choose up to three things to argue. The jury only knows what it has heard."}[trial.stage]
	if trial.stage == "state" and trial.called.size() >= int(trial.rules["witnesses"]):
		hint = "You've called all the witnesses you may call."
	add_child(Look.place(Look.box(Look.fitted(hint, 15, Vector2(560, 36), Look.TYPED, Look.INK, true), Look.PAPER, 8, 0), 290, 88, 580, 48))
	_pad()
	add_child(Look.place(Look.button("Drop the case", _drop, Look.PAPER, 16 / Look.text_scale), 886, 94, 130, 36))
	match trial.stage:
		"state": _witnesses()
		"rebuttal": _rebuttal()
		"closing": _arguments()


## The jury has been sworn, so this is for good.
func _drop() -> void:
	var trial = host.trial
	host.note("Drop the case?", "The jury has been sworn, so this is final. %s goes home, and can't be tried for this again." % trial.title_of(trial.defendant), [{"text": "Drop it", "call": host.send.bind({"type": "drop"})}])


func _pad() -> void:
	var trial = host.trial
	add_child(Look.place(Look.box(null, Look.PAPER, 0), 16, 146, 1246, 366))
	var x := 30.0
	for part: String in trial.rules["order"]:
		add_child(Look.place(Look.title(trial.court["parts"][part]["name"], 25 / Look.text_scale), x, 150))
		add_child(Look.place(_ours(part), x - 8, 182, 246, 160))
		add_child(Look.place(_theirs(part), x - 8, 350, 246, 158))
		x += 246
	for i in 4:
		var rule := ColorRect.new()
		rule.color = Look.INK
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(Look.place(rule, 266 + i * 246, 158, 2, 344))
	var across := Look.line()
	add_child(Look.place(across, 26, 345, 1226, 2))


## The State's side of one part. What the jury has heard has a check. What's only planned doesn't.
func _ours(part: String) -> Control:
	var trial = host.trial
	var list := Look.column([Look.label("THE STATE", 11)], 5)
	if part in trial.promises:
		list.add_child(Look.wrapped("You promised: \"%s\"" % trial.pre.promise_line(part), 12))
	var closing: bool = trial.stage == "closing"
	var ids: Array = [] if closing else trial.plan[part].map(func(piece: Dictionary) -> String: return piece["card"])
	for id: String in trial.heard:
		if trial.part_of(id) == part and id not in ids:
			ids.append(id)
	var argued: bool = trial.arguments.any(func(old: Dictionary) -> bool: return old["side"] == "ours" and old["part"] == part)
	for id: String in ids:
		var words := Look.row([Look.wrapped(trial.card(id)["title"], 13)], 6)
		if trial.heard.has(id):
			words.add_child(Look.symbol("check", 14))
		var card := Look.card(words, _argue.bind("ours", part, id) if closing else host.choose.bind("Case File", func(_id: String) -> bool: return true, "", Callable(), [], id), Look.PAPER, 6, not closing or not argued)
		list.add_child(card)
	if closing and not argued:
		list.add_child(Look.button("Something else", func() -> void:
			host.choose("Argue what?", func(id: String) -> bool: return trial.heard.has(id), "Argue this", func(id: String) -> void: _argue("ours", part, id)), Look.PAPER, 15))
	return Look.scroll(list)


func _theirs(part: String) -> Control:
	var trial = host.trial
	var list := Look.column([Look.label("THE DEFENSE", 11)], 5)
	if not trial.their_opening_waits and part in trial.defense.promises():
		list.add_child(Look.wrapped("Promised: \"%s\"" % trial.defense.version["parts"][part]["say"], 12))
	if trial.stage == "closing" and not trial.arguments.any(func(old: Dictionary) -> bool: return old["side"] == "theirs" and old["part"] == part):
		list.add_child(Look.button("Answer this", func() -> void:
			host.choose("Answer with what?", func(id: String) -> bool: return trial.heard.has(id), "Answer with this", func(id: String) -> void: _argue("theirs", part, id),
				[{"text": "They never proved it", "call": _argue.bind("theirs", part, "")}]), Look.PAPER, 15))
	for id: String in trial.standing:
		if trial.part_of(id) == part:
			var words := Look.row([Look.wrapped(trial.claim(id)["title"], 13)], 6)
			words.add_child(Look.symbol("no" if trial.broken.has(id) else "check", 14))
			list.add_child(Look.card(words, host.choose.bind("Case File", func(_id: String) -> bool: return true, "", Callable(), [], id), Look.PAPER, 6))
	return Look.scroll(list)


func _argue(side: String, part: String, id: String) -> void:
	host.send({"type": "argue", "side": side, "part": part, "card": id})


# --- Between witnesses ---


func _witnesses() -> void:
	var trial = host.trial
	var review := Look.button("Counsel table", _table.bind(true), Look.TEAL, 21 / Look.text_scale)
	add_child(Look.place(review, 1030, 90, 230, 44))
	var slots: Array = trial.called.duplicate()
	for id: String in trial.order:
		if id not in slots and slots.size() < trial.rules["witnesses"]:
			slots.append(id)
	var focus: Button
	for i in slots.size():
		var id: String = slots[i]
		var done: bool = id in trial.called
		var words := Look.column([Look.fitted(trial.title_of(id).to_upper(), 23, Vector2(188, 28), Look.TITLE)], 5)
		var prepared: Array = trial.ready.get(id, [])
		words.add_child(Look.fitted("Has testified." if done else "Ready on: %s." % ", ".join(prepared.map(trial.about)) if not prepared.is_empty() else "Nobody has prepared them.", 12.5, Vector2(188, 66)))
		if not done:
			var call_ := Look.button("Call", _ask_who.bind(id), Look.CORAL, 20 / Look.text_scale)
			call_.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			words.add_child(call_)
			if focus == null:
				focus = call_
		var art: String = trial.court["special"][id]["art"] if trial.court["special"].has(id) else id
		add_child(Look.place(Look.box(Look.row([Look.portrait(art, "calm", trial.title_of(id), Vector2(84, 126)), words], 10), Look.PAPER, 11), 16 + i * 316, 528, 304, 174))
	var charge: Dictionary = trial.rules["charges"][trial.charge]
	var proof := Look.column([Look.title("To prove %s" % charge["short"], 21)], 4)
	for part: String in charge["parts"]:
		proof.add_child(Look.row([Look.symbol("check" if trial.covered(part) else "clock", 14), Look.wrapped(trial.rules["part_names"][part] + ".", 13.5)], 6))
	add_child(Look.place(Look.box(Look.scroll(proof), Look.PAPER, 8), 964, 528, 298, 174))
	Look.focus(focus if focus != null else review)


func _ask_who(id: String, subject := "") -> void:
	var trial = host.trial
	var words := "Who asks the questions? The other one watches the jury."
	if subject != "":
		words = "Start with %s.\n\n%s" % [trial.about(subject), words]
	if id not in trial.order:
		words += "\n\nThis uses one of your witness slots."
	host.note("Call %s" % trial.title_of(id), words, trial.team.map(func(who: String) -> Dictionary:
		var command := {"type": "call", "witness": id, "by": who}
		if subject != "":
			command["subject"] = subject
		return {"text": trial.title_of(who), "call": host.send.bind(command)}))


## A side trip from the easel. Only calling the witness commits anything.
func _table(open: bool, who := "") -> void:
	_at_table = open
	_next = who
	_build()


func _counsel_table() -> void:
	var trial = host.trial
	add_child(Look.title_card("Counsel table", "State Attorney", host.when(), Look.GOLD))
	host.signs(self, "Back to court", _table.bind(false), "back")
	var record := Look.column([], 10)
	for part: String in trial.rules["charges"][trial.charge]["parts"]:
		var cards: Array = trial.on_record(part)
		record.add_child(Look.wrapped(trial.rules["part_names"][part].to_upper(), 20, Look.TITLE))
		var status := "On the record" if trial.covered(part) else "A point to argue" if not cards.is_empty() else "Still open"
		record.add_child(Look.box(Look.wrapped(status, 14), Look.TEAL if trial.covered(part) else Look.GOLD, 6, 0, 2))
		for id: String in cards:
			record.add_child(Look.card(Look.wrapped(trial.card(id)["title"], 14), host.choose.bind("Case File", func(_id: String) -> bool: return true, "", Callable(), [], id), Look.PAPER, 8))
		record.add_child(Look.line())
	var left := Look.column([Look.title("What the jury heard", 24), Look.wrapped("Check the charge against the testimony. Jurors can still doubt it.", 14), Look.scroll(record)])
	add_child(Look.place(Look.box(left, Look.PAPER, 14), 16, 146, 386, 556))
	var available: Array = trial.could_call().filter(func(id: String) -> bool: return id not in trial.called)
	var names := Look.column([], 9)
	var focus: Button
	if trial.can_call_more():
		for id: String in available:
			var status := "Prepared" if trial.ready.has(id) else "On the list" if id in trial.order else "Off the list"
			var art: String = trial.court["special"][id]["art"] if trial.court["special"].has(id) else id
			var text := Look.column([Look.wrapped(trial.title_of(id).to_upper(), 19, Look.TITLE), Look.wrapped(status, 13)], 3)
			var pick := Look.card(Look.row([Look.portrait(art, "calm", trial.title_of(id), Vector2(46, 58)), text]), _table.bind(true, id), Look.TEAL if id == _next else Look.PAPER, 8)
			pick.accessibility_name = trial.title_of(id)
			names.add_child(pick)
			if focus == null or id == _next:
				focus = pick
	else:
		for id: String in trial.called:
			names.add_child(Look.wrapped(trial.title_of(id), 16))
	var middle := Look.column([Look.title("Next witness" if trial.can_call_more() else "Already called", 24), Look.wrapped("You may go off your list. You have %d of %d slots left." % [int(trial.rules["witnesses"]) - trial.called.size(), trial.rules["witnesses"]] if trial.can_call_more() else "No more witness slots.", 14), Look.scroll(names)])
	add_child(Look.place(Look.box(middle, Look.PAPER, 14), 416, 146, 338, 556))
	_questions()
	if focus != null:
		Look.focus(focus)


func _questions() -> void:
	var trial = host.trial
	var page := Look.column([Look.title("First question", 24)], 10)
	if _next == "":
		page.add_child(Look.wrapped("Choose a witness. Pick a subject to put it on your clipboard and call them. You'll still have to ask the question." if trial.can_call_more() else "Review the record before you rest. If the judge asks about a gap, you can only point to something the jury heard.", 16))
	else:
		page.add_child(Look.wrapped("Call %s with a subject below, or start with an introduction. Picking a subject doesn't prepare the witness." % trial.title_of(_next), 14))
		page.add_child(Look.button("Start with an introduction", _ask_who.bind(_next), Look.CORAL, 18))
		var list := Look.column([], 9)
		for id: String in trial.case_file:
			if trial.pre.place_problem(id) != "" or not trial.can_bring(_next, id):
				continue
			var text: String = trial.card(id)["text"] if trial.is_detective(_next) and trial.is_item(id) else trial.text_of(id)
			var words := Look.column([Look.wrapped(trial.card(id)["title"].to_upper(), 18, Look.TITLE), Look.wrapped(text, 13)], 4)
			if trial.heard.has(id):
				words.add_child(Look.wrapped("Already heard", 13))
			var pick := Look.card(words, _ask_who.bind(_next, id), Look.TEAL if id in trial.ready.get(_next, []) else Look.PAPER, 10)
			pick.accessibility_name = trial.card(id)["title"]
			list.add_child(pick)
		page.add_child(Look.scroll(list))
	add_child(Look.place(Look.box(page, Look.PAPER, 14), 768, 146, 494, 556))


# --- The rebuttal ---


func _rebuttal() -> void:
	var trial = host.trial
	var list := GridContainer.new()
	list.columns = 3
	list.add_theme_constant_override("h_separation", 12)
	list.add_theme_constant_override("v_separation", 10)
	for id: String in trial.rebuttal_claims():
		list.add_child(Look.card(Look.column([Look.wrapped(trial.claim(id)["title"].to_upper(), 19, Look.TITLE), Look.wrapped("\"%s\"" % trial.card(id)["text"], 13)], 3), _answer.bind(id), Look.PAPER, 10))
		(list.get_child(-1) as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(Look.place(Look.box(Look.scroll(list), Look.PAPER, 8), 16, 528, 1246, 176))
	Look.focus((list.get_child(0) as Button))


func _answer(id: String) -> void:
	var trial = host.trial
	var can := func(with: String) -> Array: return trial.could_call().filter(func(who: String) -> bool: return trial.can_bring(who, with))
	host.choose("Answer it with", func(with: String) -> bool: return not trial.is_claim(with) and not trial.kept_out.has(with) and not can.call(with).is_empty(), "Use this", func(with: String) -> void:
		host.note("Who tells the jury?", "", can.call(with).map(func(who: String) -> Dictionary: return {"text": trial.title_of(who), "call": func() -> void:
			if host.send({"type": "rebut", "claim": id, "card": with, "witness": who}):
				var entry: Dictionary = trial.log[0]
				host.note(trial.title_of(who), "%s: %s\n\n%s\n\n%s." % [trial.title_of(entry["from"]), entry["said"], entry["text"], entry["tag"]], [], true)})))


# --- The closing argument ---


func _arguments() -> void:
	var trial = host.trial
	for i in int(trial.rules["arguments"]):
		var inside: Control
		if i < trial.arguments.size():
			var argument: Dictionary = trial.arguments[i]
			var head := "%s: %s" % ["Our story" if argument["side"] == "ours" else "Their story", trial.court["parts"][argument["part"]]["name"]]
			inside = Look.column([Look.row([Look.wrapped(head.to_upper(), 20 / Look.text_scale, Look.TITLE), Look.button("Take out", host.send.bind({"type": "unargue", "index": i}), Look.PAPER, 15 / Look.text_scale)], 8),
				Look.fitted(trial.argument_line(argument), 15, Vector2(380, 106))], 6)
		else:
			inside = Look.fitted("Nothing chosen", 15, Vector2(380, 140), Look.TYPED, Look.INK, true)
		add_child(Look.place(Look.box(inside, Look.PAPER, 10), 16 + i * 418, 528, 408, 174))


## What's here that may be new to the player. See tutorials.gd.
func lessons() -> Array:
	return ["counsel"] if _at_table else {"state": ["state_case"], "rebuttal": ["rebuttal"], "closing": ["closing"]}[host.trial.stage]
