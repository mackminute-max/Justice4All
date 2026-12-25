extends Control
## The State Attorney's Office, where the case is made ready. The things in the room are the menu, and the docket lists them too.

const Look := preload("res://ui/look/look.gd")

## What each thing opens: name, what to draw while the picture is missing, and where it is.
const SPOTS := [
	["go", "The courthouse", "A door, half open, to the courthouse hall", Rect2(560, 150, 170, 250)],
	["story", "The State's story", "A wide easel pad, five columns ruled on it", Rect2(890, 146, 360, 400)],
	["talks", "The phone", "A desk phone with a row of lit buttons", Rect2(346, 440, 170, 120)],
	["motions", "The typewriter", "An electric typewriter with a sheet in it", Rect2(530, 440, 170, 120)],
	["defense", "The defense's boxes", "Three filing boxes, tied with string", Rect2(714, 420, 160, 140)],
	["prep", "Getting ready", "A clipboard with a calendar page on it", Rect2(346, 576, 170, 126)],
]
const NAMES := {"story": "The State's story", "defense": "The defense", "talks": "Plea talks", "motions": "Motions", "prep": "Getting ready", "news": "What has come in", "go": "Go to court"}
const ROOM := "res://art/rooms/state-attorney-day.png"

var host: Control
var view: Dictionary
var _focus: Control
# What's being put together on a sheet.
var _hold: Array = []
var _witness := ""
var _subjects: Array = []
var _going := ""
var _charge := ""
var _rec := "middle"


func _init(on: Control) -> void:
	host = on
	view = host.view


func _ready() -> void:
	_charge = host.trial.charge
	# Whatever just came in is on the desk before anything else.
	if view.get("news", 0) < host.trial.pre.news.size():
		view["open"] = "news"
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_focus = null
	var trial = host.trial
	add_child(Look.backdrop(ROOM, "State Attorney's office: a long table, tall windows with the courthouse outside, law books, wood paneling"))
	add_child(Look.title_card("The office", "State Attorney", host.when(), Look.GOLD))
	host.signs(self, "See the judge" if not trial.pre.motions.is_empty() and not trial.pre.ruled else "Go to court", _go, "next")
	if view["open"] == "":
		for spot: Array in SPOTS:
			_spot(spot)
	_docket()
	if view["open"] != "":
		_sheet(view["open"])
	if _focus != null:
		Look.focus(_focus)


func _spot(spot: Array) -> void:
	var where: Rect2 = spot[3]
	if not ResourceLoader.exists(ROOM):
		var words := Look.column([Look.wrapped(spot[1].to_upper(), 21 / Look.text_scale, Look.TITLE), Look.fitted(spot[2], 12, Vector2(where.size.x - 22, where.size.y - 56))], 4)
		add_child(Look.place(Look.card(words, _open.bind(spot[0]), Look.GRAY, 9), where.position.x, where.position.y, where.size.x, where.size.y))
		return
	var hit := Look.hotspot(spot[1], _open.bind(spot[0]))
	add_child(Look.place(hit, where.position.x, where.position.y, where.size.x, where.size.y))
	var tag := Look.box(Look.title(spot[1], 20 / Look.text_scale), Look.PAPER, 8, 3)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.visible = false
	add_child(tag)
	tag.reset_size()
	tag.position = Vector2(clampf(where.get_center().x - tag.size.x / 2, 8, 1272 - tag.size.x), where.end.y - tag.size.y - 8)
	for on: Signal in [hit.mouse_entered, hit.focus_entered]:
		on.connect(tag.show)
	for off: Signal in [hit.mouse_exited, hit.focus_exited]:
		off.connect(tag.hide)


func _open(what: String) -> void:
	if what == "go":
		_go()
		return
	view["open"] = what
	_hold = host.trial.pre.held.keys()
	_witness = ""
	_subjects = []
	_going = ""
	if what == "story":
		host.refresh()
	else:
		_build()


## The same things as the room, for anybody who'd rather read a list.
func _docket() -> void:
	var trial = host.trial
	var pre = trial.pre
	var list := Look.column([
		Look.wrapped("State v. %s" % trial.title_of(trial.defendant), 14), Look.wrapped(trial.charge_name() + ".", 14),
		Look.wrapped(_time_left(), 14), Look.line()], 8)
	for what: String in ["story", "defense", "prep", "talks", "motions", "news"]:
		var way := Look.button(NAMES[what], _open.bind(what), Look.TEAL if view["open"] == what else Look.PAPER, 20)
		way.alignment = HORIZONTAL_ALIGNMENT_LEFT
		list.add_child(way)
		if what == "story" and view["open"] == "":
			_focus = way
	list.add_child(Look.line())
	var drop := Look.button("Drop the case", func() -> void:
		host.note("Drop the case?", "The charge is withdrawn, and %s goes home. The file stays in the records." % trial.title_of(trial.defendant), [{"text": "Drop it", "call": host.send.bind({"type": "drop"})}]), Look.PAPER, 17)
	drop.alignment = HORIZONTAL_ALIGNMENT_LEFT
	list.add_child(drop)
	add_child(Look.place(Look.box(Look.scroll(list), Look.PAPER, 14), 16, 146, 310, 556))


func _time_left() -> String:
	var pre = host.trial.pre
	if pre.ruled:
		return "The judge has ruled. The trial is next."
	return ["There's no time left to prepare.", "One half day left to prepare.", "Two half days left to prepare."][pre.half_days()]


## Whatever can still go wrong with leaving now is said here, once.
func _go() -> void:
	var trial = host.trial
	var pre = trial.pre
	var judge_first: bool = not pre.motions.is_empty() and not pre.ruled
	if not pre.served:
		host.note("Not yet", "The defense has to have your file before a judge will hear any of this.", [{"text": "The file", "fill": Look.TEAL, "call": _open.bind("defense")}])
		return
	if trial.order.is_empty() and not judge_first:
		host.note("Not yet", "You need at least one witness.", [{"text": "The State's story", "fill": Look.TEAL, "call": _open.bind("story")}])
		return
	var lines := []
	if pre.half_days() > 0:
		lines.append("You still have %s to prepare. You won't get it back." % ["", "one half day", "two half days"][pre.half_days()])
	if judge_first:
		lines.push_front("The judge will rule on what the defense wants kept out. After that you can still change your story, and then it's the trial.")
	else:
		var waiting: Array = pre.waiting()
		if not waiting.is_empty():
			lines.append("The defense hasn't been sent %s. You can't use anything it hasn't seen." % ", ".join(waiting.map(trial.about)))
		if trial.promises.is_empty():
			lines.append("You haven't chosen anything to promise the jury in your opening.")
		lines.append("Once the jury is seated, there are no more plea talks.")
	host.note("See the judge?" if judge_first else "Go to court?", "\n\n".join(lines), [{"text": "Proceed", "call": host.send.bind({"type": "hearing" if judge_first else "go"})}])


# --- The papers on the table ---


func _sheet(what: String) -> void:
	var page := Look.column([], 12)
	var foot := Look.row([], 12)
	match what:
		"defense": _defense(page, foot)
		"prep": _prep(page, foot)
		"talks": _talks(page, foot)
		"motions": _motions(page)
		"news": _news(page)
	var back := Look.button("Close" if what != "news" else "Back to work", _close, Look.PAPER if what != "news" else Look.CORAL, 22)
	foot.add_child(back)
	if _focus == null:
		_focus = back
	var body := Look.column([Look.wrapped(NAMES[what].to_upper(), 32, Look.TITLE), Look.line(), Look.scroll(page), foot], 8)
	add_child(Look.place(Look.box(body, Look.PAPER, 18, 8), 346, 84, 916, 618))


func _close() -> void:
	view["news"] = host.trial.pre.news.size()
	view["open"] = ""
	_build()


func _say(page: VBoxContainer, words: String, points := 15.0) -> void:
	page.add_child(Look.wrapped(words, points))


func _send(command: Dictionary) -> void:
	host.send(command)


# --- The defense ---


func _defense(page: VBoxContainer, foot: HBoxContainer) -> void:
	var trial = host.trial
	var pre = trial.pre
	if pre.served:
		_say(page, pre.their_list())
		for who: String in pre.to_depose():
			var row := Look.row([Look.portrait(who, trial.expression(who), trial.title_of(who), Vector2(70, 92))], 14)
			var side := Look.column([Look.wrapped("%s, UNDER OATH" % trial.title_of(who).to_upper(), 22, Look.TITLE)], 6)
			if pre.deposed.has(who):
				side.add_child(Look.wrapped("You sat in. The transcript is in What Has Come In.", 14))
			elif pre.ruled:
				side.add_child(Look.wrapped("The defense took this one without you.", 14))
			else:
				side.add_child(Look.wrapped("The defense is going to question this witness. You can be in the room. It takes no preparation time.", 14))
				var sit := Look.button("Sit in", _send.bind({"type": "sit_in", "witness": who}), Look.CORAL, 19)
				sit.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
				side.add_child(sit)
			row.add_child(side)
			page.add_child(row)
		page.add_child(Look.line())
	var waiting: Array = pre.waiting()
	if waiting.is_empty():
		_say(page, "The defense has everything you have.")
		return
	_say(page, "%s The law says anything that helps the defendant has to go. You can hold something back, but then you can't use it, and it may come out in court." % ("Everything in the file goes to the defense." if not pre.served else "This hasn't been sent to the defense."))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	for id: String in waiting:
		var stays: bool = id in _hold
		var words := Look.column([Look.wrapped(trial.card(id)["title"], 14), Look.wrapped("HELD BACK" if stays else "GOES TO THE DEFENSE", 13, Look.TITLE)], 1)
		var card := Look.card(words, _toggle_hold.bind(id), Look.PAPER if stays else Look.TEAL, 9)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(card)
	page.add_child(grid)
	if not waiting.all(func(id: String) -> bool: return id in _hold):
		var send := Look.button("Send the file" if not pre.served else "Send what's new", _send.bind({"type": "serve", "hold": _hold.duplicate()}), Look.CORAL, 22)
		foot.add_child(send)
		_focus = send


func _toggle_hold(id: String) -> void:
	if id in _hold:
		_hold.erase(id)
	else:
		_hold.append(id)
	_build()


# --- Preparation ---


func _prep(page: VBoxContainer, foot: HBoxContainer) -> void:
	var trial = host.trial
	var pre = trial.pre
	for done: Dictionary in pre.spent:
		page.add_child(Look.row([Look.symbol("check", 18), Look.wrapped(done["text"], 14.5)], 9))
	if _witness != "":
		_choose_subjects(page, foot)
		return
	if _going != "":
		_choose_errand(page)
		return
	_say(page, _time_left())
	if pre.half_days() <= 0:
		return
	_say(page, "Each of these takes a morning or an afternoon.")
	var options := [
		["Prepare a witness", "Go over one or two subjects with somebody you mean to call. Everybody is ready to say who they are, and why they came.", _pick_witness],
		["Prepare for the other side", "Write out your questions for somebody the defense may call." if pre.served else "You need the defense's witness list first. It comes once you've sent the file.", _pick_other if pre.served else Callable()],
		["Send a detective back out", "Ask somebody about something, or have Records look it up. It may help either side, and the defense gets to see it.", func() -> void:
			_going = "who"
			_build()],
		["Answer a motion", "Give the judge a reason to let something in." if pre.motions.any(func(motion: Dictionary) -> bool: return not motion["answered"]) else "There's nothing to answer.", _open.bind("motions") if pre.motions.any(func(motion: Dictionary) -> bool: return not motion["answered"]) else Callable()],
	]
	for option: Array in options:
		var card := Look.card(Look.column([Look.wrapped(option[0].to_upper(), 23, Look.TITLE), Look.wrapped(option[1], 14)], 3), option[2] if option[2].is_valid() else _build, Look.PAPER, 12, option[2].is_valid())
		page.add_child(card)
		if _focus == null:
			_focus = card


func _pick_witness() -> void:
	var trial = host.trial
	var people: Array = trial.order + trial.could_call().filter(func(id: String) -> bool: return id not in trial.order)
	_pick("Who do you prepare?", people.filter(func(id: String) -> bool: return trial.pre.prepare_problem(id) == "" and not trial.pre.subjects_for(id).is_empty()), func(id: String) -> void:
		_witness = id
		_subjects = []
		_build())


func _pick_other() -> void:
	var trial = host.trial
	_pick("Who might they call?", trial.expected().filter(func(id: String) -> bool: return id not in trial.ready_cross), func(id: String) -> void: _send({"type": "ready_cross", "witness": id}))


func _pick(title: String, ids: Array, then: Callable) -> void:
	host.note(title, "" if not ids.is_empty() else "There's nobody left.", ids.map(func(id: String) -> Dictionary: return {"text": host.trial.title_of(id), "fill": Look.TEAL, "call": then.bind(id)}))


func _choose_subjects(page: VBoxContainer, foot: HBoxContainer) -> void:
	var trial = host.trial
	_say(page, "One or two subjects for %s. These are the questions they'll be ready for." % trial.title_of(_witness))
	var mine: Array = trial.subjects(_witness)
	var can: Array = trial.pre.subjects_for(_witness)
	# What's in the story comes first.
	for id: String in can.filter(func(one: String) -> bool: return one in mine) + can.filter(func(one: String) -> bool: return one not in mine):
		var words := Look.column([Look.wrapped("%s%s" % [trial.card(id)["title"], " (in your story)" if id in mine else ""], 15), Look.wrapped(trial.text_of(id), 13)], 2)
		page.add_child(Look.card(words, _toggle_subject.bind(id), Look.TEAL if id in _subjects else Look.PAPER, 10))
	if not _subjects.is_empty():
		var go := Look.button("Go over it", _send.bind({"type": "prepare", "witness": _witness, "subjects": _subjects.duplicate()}), Look.CORAL, 22)
		foot.add_child(go)
	foot.add_child(Look.button("Somebody else", _open.bind("prep"), Look.PAPER, 22))


func _toggle_subject(id: String) -> void:
	if id in _subjects:
		_subjects.erase(id)
	elif _subjects.size() < int(host.trial.rules["subjects"]):
		_subjects.append(id)
	_build()


func _choose_errand(page: VBoxContainer) -> void:
	var trial = host.trial
	_say(page, "Who should a detective see? %s has a lawyer now, and won't talk." % trial.title_of(trial.defendant))
	for see: String in trial.pre.can_see() + [trial.pre.RECORDS]:
		var records: bool = see == trial.pre.RECORDS
		var words := Look.column([Look.wrapped("RECORDS" if records else trial.title_of(see).to_upper(), 22, Look.TITLE), Look.wrapped("Look up a person, or something somebody said." if records else trial.card(see)["text"], 14)], 2)
		var card := Look.card(words if records else Look.row([Look.portrait(see, trial.expression(see), trial.title_of(see), Vector2(58, 74)), words], 12), _ask_about.bind(see), Look.PAPER, 10)
		page.add_child(card)
		if _focus == null:
			_focus = card


func _ask_about(see: String) -> void:
	var trial = host.trial
	host.choose("Look up" if see == trial.pre.RECORDS else "Ask %s about" % trial.title_of(see), func(id: String) -> bool: return trial.pre.errand_problem(see, id) == "", "Ask about this", func(id: String) -> void:
		host.note("Who goes?", "It takes a half day.", trial.inv.setup["detectives"].map(func(by: String) -> Dictionary:
			return {"text": trial.title_of(by), "fill": Look.TEAL, "call": _send.bind({"type": "errand", "by": by, "see": see, "card": id})})))


# --- Plea talks ---


func _talks(page: VBoxContainer, foot: HBoxContainer) -> void:
	var trial = host.trial
	var pre = trial.pre
	var words: Dictionary = pre.rules["plea"]
	for old: Dictionary in pre.talks:
		var side := Look.column([Look.wrapped("You: \"%s\"" % pre.offer_line(old["offer"]["charge"], old["offer"]["rec"]), 13.5), Look.wrapped(old["text"], 15.5)], 4)
		page.add_child(Look.row([Look.portrait(trial.lawyer()["art"], "calm", trial.lawyer()["name"], Vector2(58, 74)), side], 12))
		page.add_child(Look.line())
	if not pre.agreed.is_empty():
		_say(page, "They've said yes. The judge still has to accept it, and until then either side can walk away.")
		_say(page, _judge(pre.agreed["charge"], pre.agreed["rec"]))
		var enter := Look.button("Take it to the judge", _send.bind({"type": "plead"}), Look.CORAL, 22)
		foot.add_child(enter)
		_focus = enter
		return
	if pre.talk_open() != "":
		_say(page, pre.talk_open().left(1).to_upper() + pre.talk_open().substr(1) + ".")
		if not pre.served:
			var file := Look.button("The file", _open.bind("defense"), Look.TEAL, 20)
			file.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			page.add_child(file)
		return
	_say(page, "%s A plea ends the case today. It counts for less than a verdict, and the jury never hears about talks that fail." % ["", "They'll hear one more offer.", "They'll hear two more offers.", "They'll hear three offers."][pre.tries])
	var row := func(title: String, all: Array, name_: Callable, chosen: String, take: Callable) -> void:
		page.add_child(Look.title(title, 20))
		var line := HFlowContainer.new()
		line.add_theme_constant_override("h_separation", 10)
		line.add_theme_constant_override("v_separation", 8)
		for id: String in all:
			line.add_child(Look.button(name_.call(id), take.bind(id), Look.TEAL if id == chosen else Look.PAPER, 19))
		page.add_child(line)
	row.call("Plead to", pre.pleadable(), func(id: String) -> String: return trial.rules["charges"][id]["name"], _charge, func(id: String) -> void:
		_charge = id
		_build())
	row.call("And the State asks for", words["recs"].keys(), func(id: String) -> String: return words["recs"][id], _rec, func(id: String) -> void:
		_rec = id
		_build())
	page.add_child(Look.line())
	_say(page, "\"%s\"" % pre.offer_line(_charge, _rec), 17)
	_say(page, _judge(_charge, _rec), 14)
	var offer := Look.button("Make the offer", _send.bind({"type": "offer", "charge": _charge, "rec": _rec}), Look.CORAL, 22)
	foot.add_child(offer)
	_focus = offer


func _judge(charge: String, rec: String) -> String:
	var trial = host.trial
	var pre = trial.pre
	var gives: String = pre.judge_gives(charge, rec)
	return pre.rules["plea"]["judge"]["decides" if rec == "none" else "follows" if gives == rec else "heavier"].format({"sentence": pre.sentence_for(charge, gives), "who": trial.title_of(trial.defendant)})


# --- Motions ---


func _motions(page: VBoxContainer) -> void:
	var pre = host.trial.pre
	if not pre.served:
		_say(page, "The defense hasn't asked for anything. It hasn't seen the file.")
	elif pre.motions.is_empty():
		_say(page, "The defense isn't asking the judge to keep anything out.")
	for motion: Dictionary in pre.motions:
		_say(page, motion["text"], 16)
		if pre.ruled:
			_say(page, "The judge: \"%s\"" % motion["said"], 15)
		elif motion["answered"]:
			page.add_child(Look.row([Look.symbol("check", 18), Look.wrapped("Your answer is filed.", 15)], 9))
		elif pre.half_days() > 0:
			var answer := Look.button("Write an answer", func() -> void:
				host.note("Write an answer?", "It takes a half day. The judge is more likely to let it in.", [{"text": "Write it", "call": _send.bind({"type": "answer_motion", "motion": motion["id"]})}]), Look.CORAL, 20)
			answer.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			page.add_child(answer)
			if _focus == null:
				_focus = answer
		else:
			_say(page, "There's no time left to answer it.", 15)
		page.add_child(Look.line())


# --- What has come in ---


func _news(page: VBoxContainer) -> void:
	var pre = host.trial.pre
	if pre.news.is_empty():
		_say(page, "Nobody has called.")
	var fresh: Array = pre.news.slice(view.get("news", 0))
	# The newest is first, unless something has just come in. Then it's only what's new.
	var all: Array = fresh if not fresh.is_empty() else pre.news.duplicate()
	if fresh.is_empty():
		all.reverse()
	for item: Dictionary in all:
		page.add_child(Look.wrapped(item["title"].to_upper(), 23, Look.TITLE))
		_say(page, item["text"], 15.5)
		var papers: Array = item["gives"].filter(pre.is_paper)
		if not papers.is_empty():
			_say(page, "New in the Case File: %s." % ", ".join(papers.map(func(id: String) -> String: return host.trial.card(id)["title"])), 14)
		page.add_child(Look.line())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and view["open"] != "" and not host.has_note():
		get_viewport().set_input_as_handled()
		_close()
