extends Control
## The State's story on the easel pad, while it is still being written: what goes in each part, who brings it in, the order of the witnesses, and what to promise the jury.
## It never says if a piece is in the right place, or if something is missing.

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
	add_child(Look.backdrop("res://art/rooms/state-attorney-day.png", "State Attorney's office: a big easel pad beside the conference table"))
	add_child(Look.title_card("The State's story", "State Attorney", host.when(), Look.GOLD))
	host.signs(self, "Back to the office", _leave, "next")
	add_child(Look.place(Look.box(Look.fitted("Put what you have where it belongs, and choose who tells the jury. You can change all of it until the trial.", 14, Vector2(500, 38), Look.TYPED, Look.INK, true), Look.PAPER, 8, 0), 290, 84, 520, 50))
	add_child(Look.place(Look.button("Read your opening", _opening, Look.PAPER, 19 / Look.text_scale), 826, 88, 216, 42))
	_pad()
	_witnesses()
	_charge()


func _leave() -> void:
	host.view["open"] = ""
	host.refresh()


func _pad() -> void:
	var trial = host.trial
	add_child(Look.place(Look.box(null, Look.PAPER, 0), 16, 146, 1246, 380))
	var x := 24.0
	for part: String in trial.rules["order"]:
		var top := Look.row([Look.title(trial.court["parts"][part]["name"], 24 / Look.text_scale)], 6)
		(top.get_child(0) as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_child(Look.place(top, x, 151, 230, 30))
		var at: int = trial.promises.find(part)
		var promise := Look.button("Promised %s" % ["first", "second", "third"][at] if at >= 0 else "Promise this", _promise.bind(part), Look.TEAL if at >= 0 else Look.PAPER, 15 / Look.text_scale)
		add_child(Look.place(promise, x, 184, 226, 28))
		var list := Look.column([], 6)
		for piece: Dictionary in trial.plan[part]:
			list.add_child(_piece(piece))
		var add := Look.button("Add something", _add.bind(part), Look.PAPER, 16 / Look.text_scale)
		list.add_child(add)
		add_child(Look.place(Look.scroll(list), x, 220, 232, 298))
		x += 247
		if part == trial.rules["order"][0]:
			Look.focus(add)
	for i in 4:
		var rule := ColorRect.new()
		rule.color = Look.INK
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(Look.place(rule, 263 + i * 247, 156, 2, 362))


func _piece(piece: Dictionary) -> Button:
	var trial = host.trial
	var who: String = "Nobody brings it in yet" if piece["witness"] == "" else trial.title_of(piece["witness"])
	return Look.card(Look.column([Look.wrapped(trial.card(piece["card"])["title"], 13.5), Look.wrapped(who.to_upper(), 13, Look.TITLE)], 1), _open.bind(piece["card"]), Look.PAPER, 7)


## Everything that can be done with one piece: who tells it, where it goes, and out.
func _open(id: String) -> void:
	var trial = host.trial
	var now: String = trial.pre.who_brings(id)
	var choices := []
	for who: String in trial.pre.tellers(id):
		if who != now:
			choices.append({"text": trial.title_of(who), "fill": Look.TEAL, "call": _place.bind(id, trial.pre.where(id), who)})
	choices.append({"text": "Move it", "fill": Look.PAPER, "call": _move.bind(id)})
	choices.append({"text": "Take it out", "fill": Look.PAPER, "call": func() -> void: host.send({"type": "unplace", "card": id})})
	var words: String = trial.text_of(id) if trial.card(id)["kind"] != "statement" else "%s: \"%s\"" % [trial.title_of(trial.card(id)["by"]), trial.card(id)["text"]]
	host.note(trial.card(id)["title"], "%s\n\n%s" % [words, "Who should tell the jury?" if now == "" else "%s tells the jury." % trial.title_of(now)], choices, trial.card(id)["kind"] == "statement")


func _move(id: String) -> void:
	var trial = host.trial
	host.note("Move it where?", trial.card(id)["title"], trial.rules["order"].filter(func(part: String) -> bool: return part != trial.pre.where(id)).map(func(part: String) -> Dictionary:
		return {"text": trial.court["parts"][part]["name"], "fill": Look.TEAL, "call": _place.bind(id, part, trial.pre.who_brings(id))}))


func _add(part: String) -> void:
	var trial = host.trial
	host.choose(trial.court["parts"][part]["name"], func(id: String) -> bool: return trial.pre.place_problem(id) == "" and trial.pre.where(id) != part, "Put it here", func(id: String) -> void:
		var tellers: Array = trial.pre.tellers(id)
		if tellers.is_empty():
			_place(id, part, "")
			return
		var choices := tellers.map(func(who: String) -> Dictionary: return {"text": trial.title_of(who), "fill": Look.TEAL, "call": _place.bind(id, part, who)})
		choices.append({"text": "Decide later", "fill": Look.PAPER, "call": _place.bind(id, part, "")})
		host.note("Who tells the jury?", "%s. Only somebody with a real connection to it can bring it in." % trial.card(id)["title"], choices))


func _place(id: String, part: String, who: String) -> void:
	host.send({"type": "place", "card": id, "part": part, "witness": who})


func _promise(part: String) -> void:
	host.send({"type": "promise", "part": part})


func _opening() -> void:
	var trial = host.trial
	if trial.promises.is_empty():
		host.note("Your opening", "You haven't promised the jury anything yet. Choose up to three parts, in the order you want to say them. Whatever you promise, you have to prove.")
		return
	host.note("Your opening", "\n\n".join(trial.promises.map(func(part: String) -> String: return "\"%s\"" % trial.pre.promise_line(part))) + "\n\nWhatever you promise, you have to prove.", [], true)


## Three chairs. Whoever was asked to bring something in takes the next one.
func _witnesses() -> void:
	var trial = host.trial
	for i in int(trial.rules["witnesses"]):
		var inside: Control
		if i < trial.order.size():
			var id: String = trial.order[i]
			var count: int = trial.subjects(id).size()
			var words := Look.column([Look.fitted(trial.title_of(id).to_upper(), 22, Vector2(184, 26), Look.TITLE),
				Look.fitted("%s %s" % ["Nothing to tell yet." if count == 0 else "%d thing%s to tell." % [count, "" if count == 1 else "s"], "Ready on: %s." % ", ".join(trial.ready[id].map(trial.about)) if trial.ready.has(id) and not trial.ready[id].is_empty() else "Not prepared."], 12.5, Vector2(184, 62))], 4)
			var row := Look.row([], 8)
			if i > 0:
				row.add_child(Look.button("Earlier", func() -> void: host.send({"type": "order", "witness": id, "to": i - 1}), Look.PAPER, 15 / Look.text_scale))
			row.add_child(Look.button("Take off", func() -> void: host.send({"type": "order", "witness": id, "to": -1}), Look.PAPER, 15 / Look.text_scale))
			words.add_child(row)
			var art: String = trial.court["special"][id]["art"] if trial.court["special"].has(id) else id
			inside = Look.row([Look.portrait(art, "calm", trial.title_of(id), Vector2(84, 126)), words], 10)
		else:
			inside = Look.column([Look.fitted("WITNESS %d" % (i + 1), 22, Vector2(270, 26), Look.TITLE), Look.fitted("Nobody yet. Anybody you ask to tell the jury something takes this place.", 13, Vector2(270, 60))], 6)
			inside.add_child(Look.button("Add a witness", _add_witness, Look.PAPER, 16 / Look.text_scale))
			(inside.get_child(-1) as Control).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		add_child(Look.place(Look.box(inside, Look.PAPER, 10), 16 + i * 316, 540, 304, 164))


func _add_witness() -> void:
	var trial = host.trial
	host.note("Call who?", "", trial.could_call().filter(func(id: String) -> bool: return id not in trial.order).map(func(id: String) -> Dictionary:
		return {"text": trial.title_of(id), "fill": Look.TEAL, "call": host.send.bind({"type": "order", "witness": id, "to": trial.order.size()})}))


## The charge as a checklist. A check means somebody is going to say something about it, not that a jury will believe it.
func _charge() -> void:
	var trial = host.trial
	var charge: Dictionary = trial.rules["charges"][trial.charge]
	var proof := Look.column([Look.title("To prove %s" % charge["short"], 20)], 4)
	for part: String in charge["parts"]:
		var covered: bool = trial.pre.proof(part).any(func(id: String) -> bool: return trial.pre.who_brings(id) != "")
		var row := Look.row([Look.symbol("check", 15) if covered else Control.new(), Look.wrapped(trial.rules["part_names"][part] + ".", 13)], 7)
		(row.get_child(0) as Control).custom_minimum_size = Vector2(15, 15)
		proof.add_child(row)
	add_child(Look.place(Look.box(Look.scroll(proof), Look.PAPER, 9), 964, 540, 298, 164))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not host.has_note():
		get_viewport().set_input_as_handled()
		_leave()


## What's here that may be new to the player. See tutorials.gd.
func lessons() -> Array:
	return ["story"]
