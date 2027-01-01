extends Control
## Jury selection. The first six chairs are the jury, and four more people are next in line. Choose somebody to see what they've said, ask them something, or send them home.
## The defense takes its turn after yours, and everybody can hear what is asked.

const Look := preload("res://ui/look/look.gd")

var host: Control
var _who := ""


func _init(on: Control) -> void:
	host = on


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var trial = host.trial
	var picking = trial.selection
	if _who not in picking.chairs:
		_who = picking.chairs[0]
	add_child(Look.backdrop("res://art/rooms/courtroom.png", "The courtroom: ten people in and around the jury box, and more on the benches behind the rail"))
	add_child(Look.title_card("Jury selection", "Courtroom 4", host.when(), Look.GOLD))
	host.signs(self, "Take these six", _accept, "next")
	var hint := "The first six are your jury unless somebody sends them home. When a chair empties, everybody moves up."
	add_child(Look.place(Look.box(Look.fitted(hint, 14.5, Vector2(536, 40), Look.TYPED, Look.INK, true), Look.PAPER, 8, 0), 290, 84, 558, 54))
	var focus: Button
	for i in picking.chairs.size():
		var inside: bool = i < picking.seats()
		var at := Vector2(16 + i * 141, 172) if inside else Vector2(16 + (i - picking.seats()) * 141, 408)
		var chair := _chair(picking.chairs[i])
		add_child(Look.place(chair, at.x, at.y, 134, 192))
		if picking.chairs[i] == _who:
			focus = chair
	add_child(Look.place(Look.box(Look.title("The jury, so far", 18 / Look.text_scale), Look.PAPER, 5, 0), 16, 140))
	add_child(Look.place(Look.box(Look.title("Next in line", 18 / Look.text_scale), Look.PAPER, 5, 0), 16, 376))
	_tally()
	_last_words()
	_person()
	if focus != null:
		Look.focus(focus)


func _chair(id: String) -> Button:
	var info: Dictionary = host.trial.selection.info(id)
	var words := Look.column([Look.portrait(id, "calm", info["name"].get_slice(" ", 0), Vector2(114, 116)), Look.fitted(info["name"].to_upper(), 16 / Look.text_scale, Vector2(114, 20), Look.TITLE, Look.INK, true), Look.fitted(info["job"], 12, Vector2(114, 32), Look.TYPED, Look.INK, true)], 4)
	return Look.card(words, _choose.bind(id), Look.TEAL if id == _who else Look.PAPER, 7)


func _choose(id: String) -> void:
	_who = id
	_build()


## What each side has left.
func _tally() -> void:
	var picking = host.trial.selection
	var rows := Look.column([Look.row([Look.title("Still to use", 20 / Look.text_scale), Look.button("?", host.explain.bind("jury selection"), Look.PAPER, 11 / Look.text_scale, Look.TYPED)], 8)], 7)
	for side: Array in [["state", "The State"], ["defense", "The defense"]]:
		rows.add_child(Look.fitted("%s: %d questions, %d to send home" % [side[1], picking.asks[side[0]], picking.strikes[side[0]]] if picking.asks[side[0]] != 1 else "%s: 1 question, %d to send home" % [side[1], picking.strikes[side[0]]], 13, Vector2(250, 40)))
	if not picking.gone.is_empty():
		rows.add_child(Look.fitted("Sent home: %s." % ", ".join(picking.gone.map(func(one: Dictionary) -> String: return picking.info(one["id"])["name"])), 12, Vector2(250, 48)))
	add_child(Look.place(Look.box(rows, Look.PAPER, 10), 584, 408, 278, 192))


## What just happened, out loud. It's made to fit, so nothing scrolls.
func _last_words() -> void:
	var trial = host.trial
	var told := []
	for entry: Dictionary in trial.log:
		if entry["said"] != "":
			told.append([trial.title_of(entry["from"]), entry["said"]])
			told.append([trial.title_of(entry["who"]), entry["text"]])
		else:
			told.append(["", entry["text"]])
	if trial.log.is_empty():
		told.append(["", "Each side may ask five questions and send three people home. Neither has to say why."])
	var talk := Look.column([], 2)
	var each := 74.0 / told.size() - 2
	for one: Array in told:
		if one[0] == "":
			talk.add_child(Look.fitted(one[1], 14, Vector2(812, each)))
			continue
		var name_ := Look.fitted(one[0].to_upper(), 17, Vector2(150, each), Look.TITLE)
		talk.add_child(Look.row([name_, Look.fitted(str(one[1]).trim_prefix("\"").trim_suffix("\""), 19, Vector2(652, each), Look.LETTERER)], 10))
	add_child(Look.place(Look.box(talk, Look.PAPER, 9), 16, 610, 846, 96))


func _person() -> void:
	var trial = host.trial
	var picking = trial.selection
	var info: Dictionary = picking.info(_who)
	var page := Look.column([Look.wrapped(info["name"].to_upper(), 28, Look.TITLE), Look.wrapped(info["job"], 14), Look.Speech.lines(info["asked"], 15), Look.line()], 8)
	var said: Array = picking.answers.get(_who, [])
	for question: String in said:
		page.add_child(Look.wrapped(trial.rules["selection"]["short"][question], 12.5))
		page.add_child(Look.Speech.lines(info["answers"][question], 15))
	if said.is_empty():
		page.add_child(Look.wrapped("Nobody has asked them anything yet.", 13))
	var foot := Look.column([], 7)
	for question: String in trial.rules["selection"]["ask"]:
		if question not in said:
			var ask := Look.card(Look.wrapped(trial.rules["selection"]["ask"][question], 17, Look.LETTERER), _ask.bind(question), Look.PAPER, 8, picking.asks["state"] > 0)
			foot.add_child(ask)
	var home := Look.button("Send them home", _send_home, Look.PAPER, 20 / Look.text_scale)
	home.disabled = picking.strikes["state"] <= 0
	foot.add_child(home)
	add_child(Look.place(Look.box(Look.column([Look.scroll(page), foot], 8), Look.PAPER, 12), 878, 84, 384, 622))


func _ask(question: String) -> void:
	host.send({"type": "ask_juror", "juror": _who, "question": question}, true)
	_build()


func _send_home() -> void:
	var picking = host.trial.selection
	host.note("Send %s home?" % picking.info(_who)["name"], "You can do this %s. You don't have to give a reason." % ["", "once more", "twice more", "three times"][picking.strikes["state"]], [{"text": "Send them home", "call": func() -> void:
		host.send({"type": "send_home", "juror": _who}, true)
		_build()}])


func _accept() -> void:
	if not host.send({"type": "accept_jury"}, true):
		return
	if host.trial.stage == "selection":
		_build()
		host.note("Not yet", "The defense isn't content. %s" % " ".join(host.trial.log.filter(func(entry: Dictionary) -> bool: return entry["said"] == "").map(func(entry: Dictionary) -> String: return entry["text"])))
	else:
		host.refresh()


## What's here that may be new to the player. See tutorials.gd.
func lessons() -> Array:
	return ["jury"]
