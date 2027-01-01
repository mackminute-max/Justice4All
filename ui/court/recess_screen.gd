extends Control
## The lunch recess. There's time for one thing.

const Look := preload("res://ui/look/look.gd")

var host: Control
var _witness := ""
var _subjects: Array = []


func _init(on: Control) -> void:
	host = on


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	add_child(Look.backdrop("res://art/panels/court-recess.png", "Lunch recess: a paper coffee cup and a wrapped sandwich on the courthouse steps"))
	add_child(Look.title_card("Lunch recess", "One hour", "%s / Noon" % host.trial.court["day"], Look.GOLD))
	if _witness != "":
		_prepare()
		return
	host.signs(self)
	var trial = host.trial
	var options := [
		["Get a witness ready", "Go over up to two subjects with somebody who hasn't testified yet.", func() -> void: _pick_person("Who do you get ready?", trial.could_call().filter(func(id: String) -> bool: return id not in trial.called), _set_witness)],
		["Prepare for the other side", "Write out your questions for somebody the defense may call. They'll have fewer ways around you.", func() -> void: _pick_person("Who might they call?", trial.expected(), func(id: String) -> void: _go({"task": "cross", "witness": id}))],
		["Ask Records", "Have them look up a person, or something somebody said. They'll call back before the hour is up.", func() -> void: host.choose("Ask Records", func(id: String) -> bool: return trial.records_problem(id) == "", "Ask about this", func(id: String) -> void: _go({"task": "records", "card": id}))],
		["Eat lunch", "The jury gets its rest either way.", _go.bind({"task": "none"})],
	]
	add_child(Look.place(Look.box(Look.title("There's time for one thing", 28 / Look.text_scale), Look.PAPER, 14), 60, 164, 400, 54))
	for i in options.size():
		var words := Look.column([Look.wrapped(options[i][0].to_upper(), 28, Look.TITLE), Look.wrapped(options[i][1], 15)], 8)
		var card := Look.card(words, options[i][2], Look.PAPER, 16)
		add_child(Look.place(card, 60 + (i % 2) * 590, 240 + (i / 2) * 210, 568, 188))
		if i == 0:
			Look.focus(card)


func _pick_person(title: String, ids: Array, then: Callable) -> void:
	if ids.is_empty():
		host.note(title, "There's nobody left.")
		return
	host.note(title, "", ids.slice(0, 6).map(func(id: String) -> Dictionary: return {"text": host.trial.title_of(id), "fill": Look.TEAL, "call": then.bind(id)}))


func _set_witness(id: String) -> void:
	_witness = id
	_subjects = []
	_build()


func _prepare() -> void:
	var trial = host.trial
	host.signs(self, "Go over it" if not _subjects.is_empty() else "", func() -> void: _go({"task": "prepare", "witness": _witness, "subjects": _subjects}))
	var list := Look.column([], 9)
	for id: String in trial.case_file.filter(func(c: String) -> bool: return trial.can_bring(_witness, c) and not trial.kept_out.has(c)):
		var words := Look.column([Look.wrapped(trial.card(id)["title"], 17), Look.wrapped(trial.text_of(id), 13.5)], 4)
		list.add_child(Look.card(words, _toggle.bind(id), Look.TEAL if id in _subjects else Look.PAPER, 11))
	add_child(Look.place(Look.box(Look.title("Two subjects for %s" % trial.title_of(_witness), 26 / Look.text_scale), Look.PAPER, 12), 300, 80, 620, 50))
	add_child(Look.place(Look.box(Look.scroll(list), Look.PAPER, 10), 300, 146, 620, 500))
	add_child(Look.place(Look.button("Back", _set_witness.bind(""), Look.PAPER, 22), 300, 660, 120, 44))


func _toggle(id: String) -> void:
	if id in _subjects:
		_subjects.erase(id)
	elif _subjects.size() < 2:
		_subjects.append(id)
	_build()


func _go(task: Dictionary) -> void:
	if host.send({"type": "recess"}.merged(task)):
		host.note("Court is back in session", " ".join(host.trial.log.map(func(entry: Dictionary) -> String: return entry["text"])), [], true)


## What's here that may be new to the player. See tutorials.gd.
func lessons() -> Array:
	return ["recess"]
