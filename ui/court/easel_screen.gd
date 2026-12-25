extends Control
## The easel pad: both stories, part by part, as the jury has them. It is shown between witnesses, for the rebuttal and for the closing argument.

const Look := preload("res://ui/look/look.gd")

var host: Control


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
	var name_: String = {"state": "Between witnesses", "rebuttal": "Rebuttal", "closing": "Your closing"}[trial.stage]
	add_child(Look.title_card(name_, "State Attorney", host.when(), Look.GOLD))
	match trial.stage:
		"state":
			host.signs(self, "The State rests" if not trial.called.is_empty() else "", func() -> void:
				host.note("Rest the State's case?", "You can't call anybody else after this.", [{"text": "The State rests", "call": host.send.bind({"type": "rest"})}]), "done")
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
	match trial.stage:
		"state": _witnesses()
		"rebuttal": _rebuttal()
		"closing": _arguments()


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
	if part in trial.defense.promises():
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
			words.add_child(Look.row([call_, Look.button("Someone else", _swap.bind(id), Look.PAPER, 18 / Look.text_scale)], 9))
			if focus == null:
				focus = call_
		var art: String = trial.court["special"][id]["art"] if trial.court["special"].has(id) else id
		add_child(Look.place(Look.box(Look.row([Look.portrait(art, "calm", trial.title_of(id), Vector2(84, 126)), words], 10), Look.PAPER, 11), 16 + i * 316, 528, 304, 174))
	var charge: Dictionary = trial.rules["charges"][trial.charge]
	var proof := Look.column([Look.title("To prove %s" % charge["short"], 21)], 4)
	for part: String in charge["parts"]:
		proof.add_child(Look.wrapped(trial.rules["part_names"][part] + ".", 13.5))
	add_child(Look.place(Look.box(Look.scroll(proof), Look.PAPER, 8), 964, 528, 298, 174))
	if focus != null:
		Look.focus(focus)


func _ask_who(id: String) -> void:
	var trial = host.trial
	host.note("Call %s" % trial.title_of(id), "Who asks the questions? The other one watches the jury.", trial.team.map(func(who: String) -> Dictionary:
		return {"text": trial.title_of(who), "call": func() -> void: host.send({"type": "call", "witness": id, "by": who})}))


func _swap(old: String) -> void:
	var trial = host.trial
	var others: Array = trial.could_call().filter(func(id: String) -> bool: return id not in trial.called and id not in trial.order)
	if others.is_empty():
		host.note("Someone else", "There's nobody else to call.")
		return
	host.note("Instead of %s" % trial.title_of(old), "", others.map(func(id: String) -> Dictionary: return {"text": trial.title_of(id), "fill": Look.TEAL, "call": func() -> void:
		var at: int = trial.order.find(old)
		if host.send({"type": "order", "witness": old, "to": -1}, true):
			host.send({"type": "order", "witness": id, "to": at})}))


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
		host.note("Who tells the jury?", "\"%s\"" % trial.rebuttal_line(id), can.call(with).map(func(who: String) -> Dictionary: return {"text": trial.title_of(who), "call": func() -> void:
			if host.send({"type": "rebut", "claim": id, "card": with, "witness": who}):
				var entry: Dictionary = trial.log[0]
				host.note(trial.title_of(who), "%s\n\n%s." % [entry["text"], entry["tag"]])})))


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
