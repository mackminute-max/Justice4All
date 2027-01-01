extends Control
## The county lab's request form. What Forensics collected is on the left, the form for one thing is in the middle, and what the lab has said is on the right.
## The tests are done one after another in the order they're ticked, because some of them spoil the thing for the next one.

const Forensics := preload("res://src/investigation/forensics.gd")
const Look := preload("res://ui/look/look.gd")
const RoomView := preload("res://ui/case/room_view.gd")

var host: Control
var inv: RefCounted
var _item := ""
var _ticks: Array = []  # {test, with}
var _pairing := ""  # a comparison that still needs its other half
var _form: ScrollContainer


func _init(on: Control, item := "") -> void:
	host = on
	inv = host.inv
	_item = item
	size = Look.STAGE


func _ready() -> void:
	var all := _sendable()
	if _item == "" and not all.is_empty():
		_item = all[0]
	_build()


## In the order of the markers.
func _sendable() -> Array:
	return inv.marked.keys()


func _build() -> void:
	var down := _form.scroll_vertical if is_instance_valid(_form) else 0
	for child in get_children():
		remove_child(child)
		child.queue_free()
	add_child(Look.backdrop("res://art/rooms/district_%s.png" % ("day" if inv.first_half() and inv.blocks_left() > 0 else "night"), ""))
	add_child(Look.title_card("Forensics", "Lab requests", host.when()))
	var close := Look.sign_button("Back to work", "back", host.close_sheet, Look.PAPER, 19)
	add_child(close)
	Look.focus(close)
	_shelf()
	if _item == "":
		add_child(Look.place(Look.box(Look.wrapped("Nothing at the scene had a marker, so Forensics didn't collect anything.", 17), Look.PAPER, 20), 290, 146, 640))
		return
	_request()
	_answers()
	if down > 0:
		await get_tree().process_frame
		if is_instance_valid(_form):
			_form.scroll_vertical = down


func _shelf() -> void:
	var list := Look.column([], 7)
	list.add_child(Look.title("Compare with" if _pairing != "" else "Collected", 24))
	if _pairing != "":
		list.add_child(Look.button("Never mind", func() -> void:
			_pairing = ""
			_build(), Look.PAPER, 17))
	for id: String in Forensics.collected(inv) if _pairing != "" else _sendable():
		if _pairing != "" and id == _item:
			continue
		var words := Look.row([Look.tag(inv, id, 24)] if inv.number(id) > 0 else [], 8)
		words.add_child(Look.wrapped(host.title_of(id), 13))
		if _pairing == "" and id in inv.waiting_at_lab():
			words.add_child(Look.symbol("clock", 16))
		elif _pairing == "" and inv.reports.has(id):
			words.add_child(Look.symbol("check", 16))
		list.add_child(Look.card(words, _choose.bind(id), Look.TEAL if id == _item and _pairing == "" else Look.PAPER, 8))
	add_child(Look.place(Look.box(Look.scroll(list), Look.PAPER, 10), 16, 146, 262, 558))


func _choose(id: String) -> void:
	if _pairing != "":
		var why := Forensics.problem(inv, _item, _pairing, id)
		if why != "":
			host.note("Not now", why.left(1).to_upper() + why.substr(1) + ".")
			return
		_ticks.append({"test": _pairing, "with": id})
		_pairing = ""
	else:
		_item = id
		_ticks = []
	_build()


func _request() -> void:
	var page := Look.column([Look.label("METRO-DADE CRIME LAB / REQUEST FOR EXAMINATION", 13), Look.line()], 9)
	var head := Look.row([Look.tag(inv, _item, 32), Look.wrapped(str(host.title_of(_item)).to_upper(), 30, Look.TITLE)], 10)
	page.add_child(Look.row([RoomView.photo(inv, _item, host.title_of(_item), Vector2(190, 116)), Look.column([head, Look.wrapped(inv.card(_item)["text"], 14)], 4)], 14))
	var open: bool = inv.phase == "desk" and inv.blocks_left() > 0
	if not open:
		page.add_child(Look.wrapped("There's no time left for the lab to answer.", 15))
	for section: Dictionary in Forensics.sections(inv) if open else []:
		page.add_child(Look.line())
		var name_ := Look.title(section["name"], 22)
		name_.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.add_child(Look.row([name_, Look.label(Forensics.mood(inv, section), 13)], 8))
		for test: String in section["tests"]:
			page.add_child(_test(test, section["tests"][test]))
	_form = Look.scroll(page)
	var foot := Look.row([], 12)
	if open:
		var send := Look.button("Send it to the lab", _send, Look.CORAL, 22)
		send.disabled = _ticks.is_empty()
		foot.add_child(send)
		if _ticks.size() > 1:
			foot.add_child(Look.wrapped("They'll do them in this order.", 13))
	add_child(Look.place(Look.sheet_of(Look.column([_form, foot], 10), "res://art/interface/form-sheet.png", 34, 80, 56), 292, 84, 640, 620))


## A line on the form: a box that takes a number when it's ticked, and what the test is for.
func _test(test: String, info: Dictionary) -> Control:
	var out := Look.column([], 4)
	var pair: bool = info.get("with", false)
	var asked := "" if pair else Forensics.problem(inv, _item, test)
	var at := -1
	for i in _ticks.size():
		if _ticks[i]["test"] == test:
			at = i
			if pair:
				out.add_child(_line(i, "%s: %s" % [info["name"], host.title_of(_ticks[i]["with"])], "", _untick.bind(i), true))
	if pair or at < 0:
		out.add_child(_line(-1, info["name"], info["text"] if asked == "" else "You've asked for this one.", _tick.bind(test, pair), asked == ""))
	else:
		out.add_child(_line(at, info["name"], info["text"], _untick.bind(at), true))
	return out


func _line(at: int, name_: String, text: String, action: Callable, open: bool) -> Button:
	var box := Look.box(null, Look.PAPER, 0, 0, 2)
	box.custom_minimum_size = Vector2(28, 28)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if at >= 0:
		var number := Look.label(str(at + 1), 20 / Look.text_scale, Look.TITLE)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(number)
	var words := Look.column([Look.wrapped(name_, 14.5)], 0)
	if text != "":
		words.add_child(Look.wrapped(text, 12.5))
	return Look.card(Look.row([box, words], 10), action, Look.TEAL if at >= 0 else Look.PAPER, 7, open)


func _tick(test: String, pair: bool) -> void:
	if pair:
		_pairing = test
	else:
		_ticks.append({"test": test, "with": ""})
	_build()


func _untick(at: int) -> void:
	_ticks.remove_at(at)
	_build()


func _send() -> void:
	if host.send({"type": "lab", "item": _item, "tests": _ticks.duplicate(true)}, true):
		_ticks = []
		_pairing = ""
		_build()


func _answers() -> void:
	var list := Look.column([Look.title("What they've said", 24)], 9)
	for report: Dictionary in inv.reports.get(_item, []):
		list.add_child(Look.wrapped(_name(report), 14))
		list.add_child(Look.wrapped(report["text"], 13))
		list.add_child(Look.line())
	if not inv.lifts.get(_item, []).is_empty():
		list.add_child(Look.wrapped(Forensics.whose(inv, _item), 14))
	var waiting: Array = inv.lab.filter(func(entry: Dictionary) -> bool: return entry["item"] == _item and entry.has("test"))
	if not waiting.is_empty():
		list.add_child(Look.title("Waiting", 21))
		for entry: Dictionary in waiting:
			list.add_child(Look.wrapped(_name(entry), 13))
		var info: Dictionary = host.favor("lab", _item, _build)[0]
		if info.get("why", "") == "":
			list.add_child(Look.row([Look.button(info["text"], info["call"], Look.PAPER, 17)]))
		else:
			list.add_child(Look.wrapped(info["why"], 12.5))
	elif not inv.reports.has(_item):
		list.add_child(Look.wrapped("Nothing. Nobody has asked them about it.", 13))
	list.add_child(Look.line())
	list.add_child(Look.title("Fingerprints on file", 21))
	for person: String in inv.cards:
		list.add_child(Look.wrapped("%s, from %s%s" % [host.title_of(person), inv.cards[person]["how"], "." if inv.cards[person]["due"] <= inv.block else ". The lab has them next half shift."], 13))
	if inv.cards.is_empty():
		list.add_child(Look.wrapped("Nobody's.", 13))
	list.add_child(Look.wrapped("The lab compares every print it finds with these. Ask somebody for theirs. Anybody who is arrested has theirs taken.", 12.5))
	add_child(Look.place(Look.box(Look.scroll(list), Look.PAPER, 10), 946, 84, 318, 620))


func _name(entry: Dictionary) -> String:
	var name_: String = Forensics.info(inv, entry["test"])["name"]
	return name_ if entry.get("with", "") == "" else "%s: %s" % [name_, host.title_of(entry["with"])]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not host.has_note():
		get_viewport().set_input_as_handled()
		if _pairing != "":
			_pairing = ""
			_build()
		else:
			host.close_sheet()


## What's here that may be new to the player. See tutorials.gd.
func lessons() -> Array:
	return ["lab"] + (["favors"] if not inv.lab.is_empty() else []) + (["prints"] if not inv.lifts.is_empty() else [])
