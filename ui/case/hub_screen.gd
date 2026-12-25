extends "res://ui/case/case_screen.gd"
## The District, where the case is worked between trips. The things in the room are the menu, and the clipboard lists them too.

const SPOTS := [
	["go", "Go and see somebody", Rect2(342, 178, 134, 268)], ["bring", "Bring somebody in", Rect2(490, 125, 238, 330)], ["records", "Records", Rect2(732, 174, 112, 300)],
	["go", "Go and see somebody", Rect2(854, 196, 264, 176)], ["lab", "Forensics", Rect2(1128, 154, 146, 360)], ["affidavit", "Type an affidavit", Rect2(322, 456, 202, 118)], ["news", "What has come in", Rect2(4, 530, 186, 122)],
]

var _plan := {}


func _ready() -> void:
	_plan = view.get("plan", {})
	view.erase("plan")
	# Whatever came in is on the desk before anything else.
	if view["news"] != inv.block:
		view["news"] = inv.block
		if not inv.news.is_empty():
			view["open"] = "news"
	_build()


func _build() -> void:
	_clear()
	add_child(Look.backdrop("res://art/rooms/district_%s.png" % ("day" if inv.block % 2 == 0 and inv.blocks_left() > 0 else "night"), "The squad room"))
	_wall_signs()
	add_child(Look.title_card("The District", "Robbery Division", host.when()))
	if inv.blocks_left() <= 0:
		host.signs(self, "Close the case", func() -> void: host.note("Close the case?", "Nobody is charged. The file goes in a drawer.", [{"text": "Close it", "call": func() -> void: host.send({"type": "close"})}]), "stop")
	else:
		host.signs(self, "End shift", _end_shift, "clock")
	if view["open"] == "":
		for spot: Array in SPOTS:
			_spot(spot[0], spot[1], spot[2])
	_roll_call()
	if view["open"] != "":
		_sheet(view["open"])
	if _focus != null:
		Look.focus(_focus)


## The picture leaves the signs blank, so the letters stay sharp.
func _wall_signs() -> void:
	for sign_: Array in [["EXIT", 408, 167, 8, 23], ["RECORDS", 788, 262, 2, 19], ["FORENSICS", 1204, 258, 0, 19]]:
		var words := Look.label(sign_[0], sign_[4] / Look.text_scale, Look.TITLE)
		add_child(words)
		words.reset_size()
		words.pivot_offset = words.size / 2
		words.rotation_degrees = sign_[3]
		words.position = Vector2(sign_[1], sign_[2]) - words.size / 2


## Something in the room that can be used. It shows its name and an ink outline when it's pointed at or selected.
func _spot(what: String, name_: String, where: Rect2) -> void:
	var hit := Button.new()
	hit.accessibility_name = name_
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = Look.INK
	ring.set_border_width_all(5)
	hit.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	for state: String in ["hover", "pressed", "focus"]:
		hit.add_theme_stylebox_override(state, ring)
	hit.pressed.connect(_open.bind(what))
	add_child(Look.place(hit, where.position.x, where.position.y, where.size.x, where.size.y))
	var tag := Look.box(Look.title(name_, 20 / Look.text_scale), Look.PAPER, 8, 3)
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
	if what == "affidavit":
		host.open_sheet(host.AffidavitSheet.new(host))
		return
	view["open"] = what
	_plan = {}
	_build()


## The same places as the room, for anybody who'd rather read a list.
func _roll_call() -> void:
	var list := Look.column([], 7)
	var pending := []
	if not inv.lab.is_empty():
		pending.append("%d at the lab" % inv.lab.size())
	if not inv.requests.is_empty():
		pending.append("%d at Records" % inv.requests.size())
	list.add_child(Look.wrapped("%s\n%s\n%s\n%d favor%s with the lab and Records." % [" and ".join(inv.setup["detectives"].map(func(by: String) -> String: return host.title_of(by))) + ".", host._left(),
		"Waiting: %s." % ", ".join(pending) if not pending.is_empty() else "Nothing is pending.", inv.favors, "" if inv.favors == 1 else "s"], 13))
	list.add_child(Look.line())
	var named := {}
	for spot: Array in SPOTS:
		if named.has(spot[0]):
			continue
		named[spot[0]] = true
		var way := Look.button(spot[1], func() -> void:
			_lifted = false
			_open(spot[0]), Look.PAPER, 19)
		way.alignment = HORIZONTAL_ALIGNMENT_LEFT
		list.add_child(way)
	if view["open"] == "":
		_clipboard("Roll Call", list, host._left().trim_suffix("."))


func _end_shift() -> void:
	var evening: bool = inv.block + 1 >= int(inv.rules["blocks"])
	host.note("End the shift?", "Nobody goes out. The %s passes at the desk, and you see what comes in.%s" % ["morning" if inv.block % 2 == 0 else "afternoon", " After that, there's only the evening left to file." if evening else ""],
		[{"text": "End it", "call": func() -> void: host.send({"type": "wait"})}])


# --- The papers on the desk ---


func _sheet(what: String) -> void:
	var page := Look.column([], 12)
	var foot := Look.row([], 12)
	var title := ""
	match what:
		"go": title = _go(page, foot)
		"bring": title = _bring(page)
		"records": title = _records(page)
		"lab": title = _lab(page)
		"news": title = _news(page)
	var back := Look.button("Close" if what != "news" else "Back to work", func() -> void:
		view["open"] = ""
		_build(), Look.PAPER if what != "news" else Look.CORAL, 22)
	foot.add_child(back)
	if _focus == null:
		_focus = back
	var body := Look.column([Look.wrapped(title.to_upper(), 32, Look.TITLE), Look.line(), Look.scroll(page), foot], 8)
	add_child(Look.place(Look.box(body, Look.PAPER, 18, 8), 290, 84, 700, 616))


func _nothing(page: VBoxContainer, words: String) -> void:
	page.add_child(Look.wrapped(words, 16))


## Who can be reached. The partners can see one person together, or split up.
func _go(page: VBoxContainer, foot: HBoxContainer) -> String:
	if inv.blocks_left() <= 0:
		_nothing(page, "There's no time left to go anywhere.")
		return "Where to?"
	page.add_child(Look.wrapped("A trip takes half a day. The partners can go together, or see two people at once.", 14))
	for id: String in inv.reachable():
		var picks := Look.row([], 10)
		for by: String in inv.setup["detectives"]:
			var going: bool = _plan.get(by, "") == id
			var pick := Look.button(host.title_of(by), func() -> void:
				if going:
					_plan.erase(by)
				else:
					_plan[by] = id
				_build(), Look.TEAL if going else Look.PAPER, 19)
			picks.add_child(pick)
		page.add_child(Look.row([Look.portrait(id, inv.expression(id), host.title_of(id), Vector2(84, 110)),
			Look.column([Look.title(host.title_of(id), 26), Look.wrapped(str(inv.data["people"][id]["place"]), 14), picks], 6)], 14))
	_gone_quiet(page)
	if not _plan.is_empty():
		var go := Look.button("Go", func() -> void: host.send({"type": "go", "plan": _plan.duplicate()}), Look.CORAL, 22)
		foot.add_child(go)
		_focus = go
	return "Where to?"


func _gone_quiet(page: VBoxContainer) -> void:
	for id: String in inv.case_file:
		if inv.card(id)["kind"] == "person" and inv.people.get(id, {}).get("lawyer", false):
			page.add_child(Look.wrapped("%s has asked for a lawyer, and won't talk." % host.title_of(id), 14))


func _bring(page: VBoxContainer) -> String:
	if inv.blocks_left() <= 0:
		_nothing(page, "There's no time left to question anybody.")
		return "The interview room"
	page.add_child(Look.wrapped("Both partners, half a day, and rights read first. Somebody in custody feels accused from the start. You don't need an approved arrest to ask questions, only to keep them.", 14))
	for id: String in inv.reachable():
		var bring := Look.button("Bring them in", func() -> void:
			var both := {}
			for by: String in inv.setup["detectives"]:
				both[by] = id
			host.note("Bring in %s?" % host.title_of(id), "It takes both partners and the rest of the %s." % ("morning" if inv.block % 2 == 0 else "afternoon"), [{"text": "Bring them in", "call": func() -> void: host.send({"type": "go", "plan": both, "custody": true})}]), Look.CORAL, 20)
		page.add_child(Look.row([Look.portrait(id, inv.expression(id), host.title_of(id), Vector2(84, 110)), Look.column([Look.title(host.title_of(id), 26), Look.row([bring])], 10)], 14))
	_gone_quiet(page)
	return "The interview room"


func _records(page: VBoxContainer) -> String:
	if inv.blocks_left() <= 0:
		_nothing(page, "Records has gone home.")
		return "Records"
	page.add_child(Look.wrapped("Records looks up a person, or something somebody said. It comes back the next morning. %s" % ("You can ask for %d more today." % inv.requests_left if inv.requests_left > 0 else "That's all they'll take today."), 14))
	for entry: Dictionary in inv.requests:
		page.add_child(_waiting(entry["card"], "records"))
	var can_ask := func(kind: String) -> Array: return inv.case_file.filter(func(id: String) -> bool: return inv.card(id)["kind"] == kind and not inv.requested.has(id))
	for id: String in can_ask.call("person") + can_ask.call("statement"):
		var words := Look.column([Look.wrapped(host.title_of(id) if inv.card(id)["kind"] == "person" else "%s: \"%s\"" % [host.title_of(inv.card(id)["by"]), inv.card(id)["text"]], 14)], 0)
		page.add_child(Look.card(words, func() -> void:
			host.send({"type": "records", "card": id}, true)
			_build(), Look.PAPER, 10, inv.requests_left > 0))
	return "Records"


func _lab(page: VBoxContainer) -> String:
	if inv.lab.is_empty():
		_nothing(page, "Nothing is waiting at the lab.")
	else:
		page.add_child(Look.wrapped("%s Nobody will say what comes first." % inv.lab_word(), 14))
		# In the order of the markers. The lab's own order is its business.
		var waiting: Array = inv.waiting_at_lab()
		waiting.sort_custom(func(a: String, b: String) -> bool: return inv.number(a) < inv.number(b))
		for id: String in waiting:
			page.add_child(_waiting(id, "lab"))
	if not inv.results.is_empty():
		page.add_child(Look.title("What they've found", 22))
		for id: String in inv.results:
			page.add_child(Look.card(Look.row([Look.marker(inv.number(id), 26), Look.column([Look.wrapped(host.title_of(id), 14), Look.wrapped(inv.data["items"][id]["lab"], 13)], 2)], 10), host.file_at.bind(id), Look.PAPER, 10))
	return "Forensics"


## Something that hasn't come back yet, with the favor that would hurry it.
func _waiting(id: String, desk: String) -> Control:
	var words := Look.row([], 10)
	if inv.number(id) > 0:
		words.add_child(Look.marker(inv.number(id), 26))
	else:
		words.add_child(Look.symbol("clock", 22))
	var info: Dictionary = host.favor(desk, id, _build)[0]
	var side := Look.column([Look.wrapped(host.title_of(id), 14)], 2)
	side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_child(side)
	if info.get("why", "") == "":
		words.add_child(Look.button(info["text"], info["call"], Look.PAPER, 17))
	else:
		side.add_child(Look.wrapped(info["why"], 12.5))
	return words


func _news(page: VBoxContainer) -> String:
	if inv.news.is_empty():
		_nothing(page, "Nobody has called.")
	for item: Dictionary in inv.news:
		page.add_child(Look.wrapped(item["title"].to_upper(), 23, Look.TITLE))
		if item["text"] != "":
			page.add_child(host.linked(item["text"], 16))
		for id: String in item["gives"]:
			if inv.data["places"].has(id):
				continue
			view["read"][id] = true
			var info: Dictionary = inv.card(id)
			if info["kind"] == "record" or info.get("find", false):
				page.add_child(host.linked("%s. %s" % [info["title"], info["text"]], 16))
		page.add_child(Look.line())
	return "What came in"


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and view["open"] != "" and not host.has_note():
		get_viewport().set_input_as_handled()
		view["open"] = ""
		_build()
