extends Control
## The end of the case, in three pages: why it ended the way it did, what the investigation did in court, and the record that goes in the drawer.
## Every reason names something the player did or something the jury believed. It never says if the verdict was right, or if the defense's story was true.

const Look := preload("res://ui/look/look.gd")

const ENDINGS := {"guilty": "Guilty", "lesser": "Guilty of less", "acquitted": "Not guilty", "hung": "A hung jury", "dismissed": "Dismissed", "mistrial": "Mistrial", "dropped": "Dropped", "plea": "A plea"}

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
	add_child(Look.backdrop("res://art/rooms/district_day.png", ""))
	add_child(Look.title_card("Case closed", "State Attorney", host.when(), Look.GOLD))
	host.signs(self, "Put it away", func() -> void: host.play(host.Pages.last_look(trial), "Another case", _put_away), "next")
	var again := Look.button("Try this case again", func() -> void: host.take(host.Trial.Investigation.restore(host.trial.inv.to_save())), Look.PAPER, 24)
	add_child(Look.place(again, 300, 15, 270, 49))
	Look.focus(again)
	_why()
	_investigation()
	_record()


## The case is finished, so there's nothing left to go back to.
func _put_away() -> void:
	host.saves.clear()
	host.left.emit()


func _why() -> void:
	var trial = host.trial
	var page := _page(ENDINGS[trial.outcome], 0)
	if trial.outcome == "plea":
		_plea(page)
	if trial.split != "":
		_say(page, "The jury couldn't agree, and the State didn't try it again." if trial.split == "hung" else "The judge sent the jury home, and the State didn't try it again.")
	if trial.votes.has("last"):
		var guilty: int = trial.votes["last"].values().filter(func(value: int) -> bool: return value > 0).size()
		_say(page, "The last vote: %d to convict, %d to acquit." % [guilty, trial.jury.size() - guilty])
	elif trial.outcome == "dismissed":
		_say(page, trial.log.back()["text"])
	elif trial.outcome == "dropped":
		_say(page, "The State dropped the case%s." % ("" if trial.jury.is_empty() else " after the jury was sworn. Nobody can file it again"))
	var reasons: Array = trial.deciding()
	if not reasons.is_empty():
		_heading(page, "What decided it" if trial.votes.has("last") else "What moved the jury")
		for moment: Dictionary in reasons:
			_reason(page, moment)
	elif trial.votes.has("last"):
		_heading(page, "What decided it")
		_say(page, "No single thing did.")
	if not trial.votes.has("last"):
		return
	_heading(page, "What they believed")
	var titles := func(against: bool) -> Array: return trial.believed(against).map(func(id: String) -> String: return trial.card(id)["title"])
	_say(page, _sentence("From the State: %s" % (", ".join(titles.call(true)) if not titles.call(true).is_empty() else "nothing")))
	_say(page, _sentence("From the defense: %s" % (", ".join(titles.call(false)) if not titles.call(false).is_empty() else "nothing")))
	_heading(page, "Doubts nobody answered")
	var doubts: Array = trial.open_doubts().map(func(id: String) -> String: return trial.rules["doubts"][id]["short"])
	_lines(page, doubts if not doubts.is_empty() else ["None of theirs."])
	if not trial.broken_promises.is_empty():
		_heading(page, "Promises you didn't keep")
		_lines(page, trial.broken_promises.map(func(part: String) -> String: return trial.pre.promise_line(part)))
	if not trial.their_broken.is_empty():
		_heading(page, "Promises the defense didn't keep")
		_lines(page, trial.their_broken.map(func(part: String) -> String: return trial.defense.version["parts"][part]["say"]))


## A reason opens the thing it was about.
func _reason(page: VBoxContainer, moment: Dictionary) -> void:
	var trial = host.trial
	var words := Look.wrapped(_sentence(moment["text"]), 14)
	if moment.get("card", "") == "":
		page.add_child(Look.box(words, Look.PAPER, 9, 0, 2))
		return
	page.add_child(Look.card(words, host.choose.bind("Case File", func(_id: String) -> bool: return true, "", Callable(), [], moment["card"]), Look.PAPER, 9))


func _plea(page: VBoxContainer) -> void:
	var trial = host.trial
	var deal: Dictionary = trial.pre.deal
	_say(page, "Plea: %s, to %s." % [deal["plea"], trial.rules["charges"][deal["charge"]]["short"]])
	_say(page, "Sentence: %s." % deal["sentence"])
	if deal["plea"] == "no contest":
		_say(page, "%s admits nothing, and the record says so." % trial.title_of(trial.defendant))
	_heading(page, "The talks")
	for old: Dictionary in trial.pre.talks:
		page.add_child(Look.wrapped("You: \"%s\"" % trial.pre.offer_line(old["offer"]["charge"], old["offer"]["rec"]), 13.5))
		page.add_child(Look.wrapped(old["text"], 15))
		page.add_child(Look.line())


func _investigation() -> void:
	var trial = host.trial
	var page := _page("The investigation, in court", 1)
	if trial.links.is_empty():
		_say(page, "Nothing the detectives did came up, one way or the other.")
	for good: bool in [true, false]:
		var found: Array = trial.links.filter(func(link: Dictionary) -> bool: return link["good"] == good)
		if not found.is_empty():
			_heading(page, "It helped" if good else "It hurt")
			_lines(page, found.map(func(link: Dictionary) -> String: return link["text"]))


## What goes in the drawer. Later cases can look it up.
func _record() -> void:
	var trial = host.trial
	var record: Dictionary = trial.record()
	var page := _page("The case record", 2)
	var rows := [["Case", "%s, %s" % [trial.data["number"], trial.court["title"]]],
		["Arrested", "%s, on %s, by %s" % [trial.title_of(trial.defendant), record["arrested"], " and ".join(record["detectives"].map(trial.title_of))]],
		["Police time used", "%d of %d half shifts" % [mini(record["shifts"], record["of"]), record["of"]]]]
	if trial.filed != "":
		rows.append(["Charged", trial.rules["charges"][trial.filed]["name"]])
		rows.append(["Proved", trial.rules["charges"][trial.charge]["name"] if trial.outcome in ["guilty", "lesser"] else "%s, by a plea" % trial.rules["charges"][trial.charge]["name"] if trial.outcome == "plea" else "Nothing"])
	if record["sentence"] != "":
		rows.append(["Sentence", _sentence(record["sentence"])])
	rows.append(["Kept from the jury", ", ".join(record["suppressed"].map(func(id: String) -> String: return trial.card(id)["title"])) if not record["suppressed"].is_empty() else "Nothing"])
	for row: Array in rows:
		var name_ := Look.label(row[0].to_upper(), 17, Look.TITLE)
		page.add_child(Look.column([name_, Look.wrapped(row[1], 14.5)], 1))
	page.add_child(Look.line())
	_heading(page, "For the Department")
	_say(page, trial.rules["record"]["department"]["won" if record["conviction"] else "lost"])
	_heading(page, "For the Office")
	_say(page, trial.rules["record"]["office"][trial.outcome])


func _page(title: String, index: int) -> VBoxContainer:
	var page := Look.column([Look.wrapped(title.to_upper(), 32, Look.TITLE), Look.line()], 9)
	add_child(Look.place(Look.box(Look.scroll(page), Look.PAPER, 14), 16 + index * 418, 146, 408, 556))
	return page


func _heading(page: VBoxContainer, text: String) -> void:
	page.add_child(Look.title(text, 21))


func _say(page: VBoxContainer, text: String) -> void:
	page.add_child(Look.wrapped(text, 15))


func _lines(page: VBoxContainer, texts: Array) -> void:
	for text: String in texts:
		page.add_child(Look.wrapped(_sentence(text), 14.5))


func _sentence(text: String) -> String:
	var words := text.left(1).to_upper() + text.substr(1)
	return words if words.right(1) in [".", "?", "\""] else words + "."


## What's here that may be new to the player. See tutorials.gd.
func lessons() -> Array:
	return ["wrap"]
