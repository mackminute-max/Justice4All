extends Control
## The end of the case, in three pages: how it ended and why, what was left unanswered, and what the investigation did in court.
## It never says if the verdict was right.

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
	host.signs(self, "Another case", host.left.emit, "next")
	var again := Look.button("Try this case again", func() -> void: host.take(host.Trial.Investigation.restore(host.trial.inv.to_save())), Look.PAPER, 24)
	add_child(Look.place(again, 300, 15, 270, 49))
	Look.focus(again)
	var one := _page(ENDINGS[trial.outcome], 0)
	one.add_child(Look.wrapped("%s. Charge: %s." % [trial.title_of(trial.defendant), trial.charge_name()], 15))
	if trial.outcome == "plea":
		_plea(one)
		_investigation()
		return
	if trial.votes.has("last"):
		var guilty: int = trial.votes["last"].values().filter(func(value: int) -> bool: return value > 0).size()
		one.add_child(Look.wrapped("The last vote: %d to convict, %d to acquit." % [guilty, trial.jury.size() - guilty], 15))
	elif not trial.log.is_empty():
		one.add_child(Look.wrapped(trial.log.back()["text"], 15))
	if trial.outcome in ["guilty", "lesser"]:
		one.add_child(Look.wrapped(trial.sentence(), 15))
	_heading(one, "What decided it")
	var reasons: Array = trial.deciding().map(func(moment: Dictionary) -> String: return moment["text"])
	_lines(one, reasons if not reasons.is_empty() else ["The jury never got to decide."] if not trial.votes.has("last") else ["No single thing did."])
	var two := _page("What the jury was left with", 1)
	if trial.votes.has("last"):
		_heading(two, "Doubts nobody answered")
		var doubts: Array = trial.open_doubts().map(func(id: String) -> String: return trial.rules["doubts"][id]["short"])
		_lines(two, doubts if not doubts.is_empty() else ["None of theirs."])
		_heading(two, "What they believed")
		_lines(two, trial.believed(true).map(func(id: String) -> String: return trial.card(id)["title"]) if not trial.believed(true).is_empty() else ["Nothing the State showed them."])
		_heading(two, "What made them hesitate")
		_lines(two, trial.believed(false).map(func(id: String) -> String: return trial.card(id)["title"]) if not trial.believed(false).is_empty() else ["Nothing the defense showed them."])
	else:
		two.add_child(Look.wrapped("The case ended before a verdict.", 15))
	if not trial.broken_promises.is_empty():
		_heading(two, "Promises you didn't keep")
		_lines(two, trial.broken_promises.map(func(part: String) -> String: return trial.pre.promise_line(part)))
	_investigation()


## A deal has no jury, so these two pages say what was agreed, and what each side gave up.
func _plea(one: VBoxContainer) -> void:
	var trial = host.trial
	var deal: Dictionary = trial.pre.deal
	one.add_child(Look.wrapped("Plea: %s." % deal["plea"], 15))
	one.add_child(Look.wrapped("Sentence: %s." % deal["sentence"], 15))
	if deal["charge"] != trial.filed:
		one.add_child(Look.wrapped("The charge filed was %s." % trial.rules["charges"][trial.filed]["short"], 15))
	if deal["plea"] == "no contest":
		one.add_child(Look.wrapped("%s admits nothing, and the record says so." % trial.title_of(trial.defendant), 15))
	_heading(one, "What it counts for")
	one.add_child(Look.wrapped("The case is closed. For the Office, a plea counts for less than a verdict.", 15))
	var two := _page("The talks", 1)
	for old: Dictionary in trial.pre.talks:
		two.add_child(Look.wrapped("You: \"%s\"" % trial.pre.offer_line(old["offer"]["charge"], old["offer"]["rec"]), 13.5))
		two.add_child(Look.wrapped(old["text"], 15))
		two.add_child(Look.line())


func _investigation() -> void:
	var trial = host.trial
	var three := _page("The investigation, in court", 2)
	if trial.links.is_empty():
		three.add_child(Look.wrapped("Nothing the detectives did came up, one way or the other.", 15))
	for good: bool in [true, false]:
		var found: Array = trial.links.filter(func(link: Dictionary) -> bool: return link["good"] == good)
		if not found.is_empty():
			_heading(three, "It helped" if good else "It hurt")
			_lines(three, found.map(func(link: Dictionary) -> String: return link["text"]))


func _page(title: String, index: int) -> VBoxContainer:
	var page := Look.column([Look.wrapped(title.to_upper(), 32, Look.TITLE), Look.line()], 9)
	add_child(Look.place(Look.box(Look.scroll(page), Look.PAPER, 14), 16 + index * 418, 146, 408, 556))
	return page


func _heading(page: VBoxContainer, text: String) -> void:
	page.add_child(Look.title(text, 21))


func _lines(page: VBoxContainer, texts: Array) -> void:
	for text: String in texts:
		var words := text.left(1).to_upper() + text.substr(1)
		page.add_child(Look.wrapped(words if words.right(1) in [".", "?", "\""] else words + ".", 14.5))
