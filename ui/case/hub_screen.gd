extends "res://ui/case/case_screen.gd"
## The District desk, where the case is worked between trips. Every station action is a button with a picture on it,
## and every one of them can always be pressed. Asking for something that isn't there gets a plain no.

# id, name, icon, for every action. MENUS says which button each one is under.
const ACTIONS := [
	["news", "What has come in", "envelope"], ["go", "See somebody", "car"], ["search", "Search a place", "search"], ["arrest", "Make an arrest", "cuffs"],
	["bring", "Ask somebody in", "recorder"], ["lineup", "Photo lineup", "lineup"], ["showup", "In-person lineup", "showup"], ["polygraph", "Polygraph", "polygraph"],
	["call", "Make a call", "phone"], ["informant", "Call an informant", "hat"], ["reporter", "The newspaper", "paper"], ["broadcast", "Patrol broadcast", "radio"],
	["lab", "Forensics", "flask"], ["records", "Records", "drawer"], ["oldfiles", "Old case files", "box"], ["subpoena", "Subpoena records", "seal"],
	["affidavit", "Ask for a search warrant", "form"], ["handover", "Send the file to the State Attorney", "scales"],
]
# id, name, icon, actions. Two rows of three at the bottom right. A button with one action does it straight away.
const MENUS := [
	["come_in", "What has come in", "envelope", ["news"]], ["out", "Go out", "car", ["go", "search", "arrest"]], ["room", "Interview room", "recorder", ["bring", "lineup", "showup", "polygraph"]],
	["telephone", "Telephone", "phone", ["call", "informant", "reporter", "broadcast"]], ["paperwork", "Records and lab", "drawer", ["lab", "records", "oldfiles", "subpoena"]], ["legal", "Legal", "scales", ["affidavit", "handover"]],
]
const OUT := ["go", "bring", "search", "showup", "polygraph", "arrest"]  # these take a half shift

var _pick := {}  # what a two-part request has chosen so far
var _menu := ""  # the menu that's open over the desk


func _ready() -> void:
	# Whatever came in is on the desk before anything else.
	if view["news"] != inv.block:
		view["news"] = inv.block
		if not inv.news.is_empty() or inv.press_waiting():
			view["open"] = "news"
	_build()


func _build() -> void:
	_clear()
	add_child(Look.backdrop("res://art/rooms/district_%s.png" % ("day" if inv.first_half() and inv.blocks_left() > 0 else "night"), "The squad room"))
	_wall_signs()
	add_child(Look.title_card("The District", "Robbery Division", host.when(), Look.TEAL, _counts()))
	_top_signs()
	if inv.phase == "warrant":
		_at_the_office()
	elif view["open"] == "":
		_desk()
	else:
		_sheet(view["open"])
	if _focus != null:
		Look.focus(_focus)


## Half shifts left, calls and favors.
func _counts() -> Control:
	return Look.row([_count("clock", inv.blocks_left(), "Half shifts left"), _count("phone", inv.calls_left, "Calls before the next half shift"),
		_count("star", inv.favors, "Favors with the lab, Records and patrol")], 26)


## The Case File, and the one button that ends the half shift. Its number changes with the half.
func _top_signs() -> void:
	if inv.phase == "warrant":
		host.signs(self)
		return
	if inv.blocks_left() <= 0:
		var arrested: bool = not inv.arrest.is_empty()
		host.signs(self, "Send the file" if arrested else "Close the case", _end_shift, "scales" if arrested else "stop")
		return
	var first: bool = inv.first_half()
	host.signs(self, "Signal 12" if first else "Signal 06", _end_shift, "clock", "Ends First Half" if first else "Ends Second Half")


## The picture leaves the signs blank, so the letters stay sharp.
func _wall_signs() -> void:
	for sign_: Array in [["EXIT", 432, 183, 8, 23], ["RECORDS", 800, 262, 2, 19], ["FORENSICS", 1207, 258, 0, 19]]:
		var words := Look.label(sign_[0], sign_[4] / Look.text_scale, Look.TITLE)
		add_child(words)
		words.reset_size()
		words.pivot_offset = words.size / 2
		words.rotation_degrees = sign_[3]
		words.position = Vector2(sign_[1], sign_[2]) - words.size / 2


## One partner is holding a place, and the other has come back only to write it up.
func _at_the_office() -> void:
	var place: String = inv.data["places"][inv.securing]["name"]
	var page := Look.column([Look.wrapped(("Holding %s" % place).to_upper(), 32, Look.TITLE), Look.line(),
		Look.wrapped("%s is waiting at the door. The judge is down the hall, and answers right away. If it's no, the visit is over." % host.first_name(inv.setup["detectives"][1]), 16)], 12)
	var write := Look.button("Write the affidavit", func() -> void: host.open_sheet(host.AffidavitSheet.new(host)), Look.CORAL, 22)
	page.add_child(Look.row([write, Look.button("Case File and board", host.open_file, Look.TEAL, 22), Look.button("Let it go", func() -> void: host.send({"type": "let_go"}), Look.PAPER, 22)], 12))
	add_child(Look.place(Look.box(page, Look.PAPER, 18, 8), 290, 220, 700))
	_focus = write


# --- The desk ---


func _desk() -> void:
	var corner := Vector2(Look.STAGE.x - 16 - 3 * 156 - 2 * 10, Look.STAGE.y - 16 - 2 * 82 - 10)
	for i in MENUS.size():
		var button := _menu_button(MENUS[i])
		add_child(Look.place(button, corner.x + (i % 3) * 166, corner.y + (i / 3) * 92, 156, 82))
		if _focus == null and (_menu == "" or _menu == MENUS[i][0]):
			_focus = button
	if _menu != "":
		_open_menu(corner.y)


func _menu_button(menu: Array) -> Button:
	var actions: Array = menu[3]
	var button := Look.button("", func() -> void:
		if actions.size() == 1:
			_open(actions[0])
			return
		_menu = "" if _menu == menu[0] else menu[0]
		_build(), Look.TEAL if _menu == menu[0] else Look.PAPER)
	button.accessibility_name = menu[1]
	var picture := Look.symbol(menu[2], 34)
	button.add_child(Look.place(picture, 61, 9, 34, 34))
	var words := Look.fitted(str(menu[1]).to_upper(), 19 / Look.text_scale, Vector2(148, 30), Look.TITLE, Look.INK, true)
	button.add_child(Look.place(words, 4, 47, 148, 30))
	var waiting: int = _limit("news") if menu[0] == "come_in" else -1
	if waiting > 0:
		button.add_child(Look.place(Look.label(str(waiting), 19 / Look.text_scale, Look.TITLE), 132, 6))
	return button


## The actions under one button, listed just above the two rows.
func _open_menu(bottom: float) -> void:
	var away := Button.new()  # a click anywhere else puts the menu away
	away.focus_mode = Control.FOCUS_NONE
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		away.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	away.pressed.connect(func() -> void:
		_menu = ""
		_build())
	add_child(Look.place(away, 0, 170, Look.STAGE.x, bottom - 170))
	var list := Look.column([], 8)
	var name_ := ""
	for menu: Array in MENUS:
		if menu[0] != _menu:
			continue
		name_ = menu[1]
		for id: String in menu[3]:
			list.add_child(_item(id))
	var paper := Look.box(Look.column([Look.title(name_, 22), Look.line(), list], 8), Look.PAPER, 12, 8)
	paper.custom_minimum_size.x = 420
	add_child(paper)
	paper.reset_size()
	paper.position = Vector2(Look.STAGE.x - 16 - paper.size.x, bottom - paper.size.y - 14)
	_focus = list.get_child(0)


## One thing the desk can do: a picture, its name, and what limits it.
func _item(id: String) -> Button:
	var name_ := ""
	var icon := ""
	for action: Array in ACTIONS:
		if action[0] == id:
			name_ = action[1]
			icon = action[2]
	var words := Look.label(name_, 14)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var inside := Look.row([Look.symbol(icon, 26), words], 10)
	if id in OUT and inv.blocks_left() > 0:
		inside.add_child(Look.symbol("clock", 18))
	var number := _limit(id)
	if number >= 0:
		inside.add_child(Look.label(str(number), 17 / Look.text_scale, Look.TITLE))
	var button := Look.card(inside, func() -> void:
		_menu = ""
		_open(id), Look.PAPER, 8)
	button.accessibility_name = name_
	return button


func _count(icon: String, number: int, words: String) -> Control:
	var out := Look.row([Look.symbol(icon, 24), Look.label(str(number), 22, Look.TITLE)], 6)
	out.tooltip_text = words
	out.mouse_filter = Control.MOUSE_FILTER_STOP
	return out


## The number on a tile: how many are left, or how many are waiting. -1 for none.
func _limit(id: String) -> int:
	match id:
		"call", "informant": return inv.calls_left
		"records", "oldfiles": return inv.requests_left
		"subpoena": return inv.subpoenas_left
		"lab": return inv.lab.size() if not inv.lab.is_empty() else -1
		"news": return inv.news.size() if not inv.news.is_empty() else -1
	return -1


func _open(what: String) -> void:
	match what:
		"affidavit": host.open_sheet(host.AffidavitSheet.new(host))
		"lab": host.open_sheet(host.LabSheet.new(host))
		"file": host.open_file()
		"shift": _end_shift()
		"handover": _hand_over()
		_:
			view["open"] = what
			view["plan"] = {}
			_pick = {}
			_build()


func _end_shift() -> void:
	if inv.blocks_left() <= 0 and not inv.arrest.is_empty():
		_hand_over()
		return
	if inv.blocks_left() <= 0:
		host.note("Close the case?", "Nobody is charged. The file goes in a drawer.", [{"text": "Close it", "call": func() -> void: host.send({"type": "close"})}])
		return
	var half := "First Half" if inv.first_half() else "Second Half"
	var after := ""
	if inv.blocks_left() == 1:
		after = " After that, there's only the night left to make an arrest." if inv.arrest.is_empty() and inv.apb == "" else " After that comes the first appearance." if not inv.arrest.is_empty() else ""
	host.note("End the %s?" % half, "Nobody goes out. The %s passes at the desk, and you see what comes in.%s" % [half, after],
		[{"text": "End it", "call": func() -> void: host.send({"type": "wait"})}])


## The file goes across town, with whatever is in it by then.
func _hand_over() -> void:
	if inv.arrest.is_empty():
		host.note("Send the file?", "Nobody is under arrest.")
		return
	var left: int = inv.blocks_left()
	host.note("Send the file?", "%sThe State Attorney's Office reviews it and files the charges. The detectives are finished.%s" % ["" if left <= 0 else "First a judge looks at what you have. If it's enough to hold them, the file goes across town. ", "" if left <= 0 else " You'd be giving up %s." % ("your last half shift" if left == 1 else "%d half shifts" % left)],
		[{"text": "Send it", "call": func() -> void: host.send({"type": "hand_over"})}])


## Sends a request from the desk. Whatever comes straight back is read out.
func _ask(command: Dictionary) -> void:
	if not host.send(command, true):
		return
	var reply: Dictionary = inv.answer
	_pick = {}
	_build()
	if not reply.is_empty():
		for id: String in reply.get("gives", []):
			view["read"][id] = true
		host.note(reply["title"], reply["text"])


# --- The papers on the desk ---


func _sheet(what: String) -> void:
	var page := Look.column([], 12)
	var foot := Look.row([], 12)
	var title := ""
	for action: Array in ACTIONS:
		if action[0] == what:
			title = action[1]
	if what == "arrive":
		title = inv.place_name(view["at"])
	var out: bool = inv.blocks_left() <= 0 and what not in ["news", "reporter", "arrest"]
	if out:
		_nothing(page, "There's no time left for that.")
	else:
		match what:
			"go": _go(page)
			"arrive": _arrive(page, foot)
			"search": _search(page)
			"call": _call(page)
			"bring": _bring(page)
			"showup": _showup(page, foot)
			"arrest": _arrest(page)
			"polygraph": _polygraph(page)
			"lineup": _lineup(page)
			"informant": _informant(page)
			"broadcast": _broadcast(page)
			"records": _records(page)
			"oldfiles": _old_files(page)
			"subpoena": _subpoena(page)
			"reporter": _paper(page)
			"news": _news(page)
	var back := Look.button("Back to work", func() -> void:
		view["open"] = ""
		_build(), Look.CORAL if what == "news" else Look.PAPER, 22)
	foot.add_child(back)
	if _focus == null:
		_focus = back
	var body := Look.column([Look.wrapped(title.to_upper(), 32, Look.TITLE), Look.line(), Look.scroll(page), foot], 8)
	add_child(Look.place(Look.box(body, Look.PAPER, 18, 8), 290, 84, 700, 616))


func _nothing(page: VBoxContainer, words: String) -> void:
	page.add_child(Look.wrapped(words, 16))


## A face and a name, with whatever can be done about them beside it.
func _row(page: VBoxContainer, id: String, under: String, buttons: Array) -> void:
	var picks := HFlowContainer.new()
	picks.add_theme_constant_override("h_separation", 8)
	picks.add_theme_constant_override("v_separation", 6)
	for button: Control in buttons:
		picks.add_child(button)
	var side := Look.column([Look.title(host.title_of(id), 24)], 5)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if under != "":
		side.add_child(Look.wrapped(under, 13))
	side.add_child(picks)
	var person: bool = inv.data["people"].has(id)
	page.add_child(Look.row([Look.portrait(id, inv.expression(id), host.title_of(id), Vector2(66, 86)), side] if person else [side], 14))


func _button(text: String, action: Callable, chosen := false, fill := Look.PAPER) -> Button:
	return Look.button(text, action, Look.TEAL if chosen else fill, 18)


func _choose(key: String, value: String) -> void:
	_pick[key] = "" if _pick.get(key, "") == value else value
	_build()


func _people() -> Array:
	return inv.case_file.filter(func(id: String) -> bool: return inv.card(id)["kind"] == "person" and inv.data["people"].has(id))


## Everything that can be named in a request: people, places and subjects.
func _named_things(kinds: Array, places: bool) -> Array:
	var out: Array = inv.case_file.filter(func(id: String) -> bool: return inv.card(id)["kind"] in kinds)
	return out + (inv.places.duplicate() if places else [])


func _gone_quiet(page: VBoxContainer) -> void:
	for id: String in inv.case_file:
		if inv.card(id)["kind"] == "person" and inv.people.get(id, {}).get("lawyer", false):
			page.add_child(Look.wrapped("%s has asked for a lawyer, and won't talk." % host.title_of(id), 14))


## Where to. Both detectives go, and sort out who talks to whom when they get there.
func _go(page: VBoxContainer) -> void:
	var places := {}
	for id: String in inv.reachable():
		places[inv.where_is(id)] = places.get(inv.where_is(id), []) + [id]
	for where: String in places:
		var faces := Look.row([], 6)
		for id: String in places[where]:
			var face := Look.portrait(id, inv.expression(id), host.title_of(id), Vector2(56, 74))
			face.tooltip_text = host.title_of(id)
			faces.add_child(face)
		var side := Look.column([Look.title(inv.place_name(where), 22), Look.wrapped(", ".join(places[where].map(host.title_of)), 13)], 4)
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var go := _button("Go", func() -> void:
			var there: Array = places[where]
			if there.size() == 1:
				host.send({"type": "go", "plan": {inv.setup["detectives"][0]: there[0]}})
				return
			view["at"] = where
			view["open"] = "arrive"
			view["plan"] = {}
			_build(), false, Look.CORAL)
		go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		page.add_child(Look.row([side, faces, go], 12))
	_gone_quiet(page)


func _arrive(page: VBoxContainer, foot: HBoxContainer) -> void:
	var there: Array = inv.reachable().filter(func(id: String) -> bool: return inv.where_is(id) == view["at"])
	var plan: Dictionary = view["plan"]
	for by: String in inv.setup["detectives"]:
		if plan.get(by, "") not in there:
			plan[by] = there[0]
	for by: String in inv.setup["detectives"]:
		var picks := Look.row([], 10)
		for id: String in there:
			picks.add_child(_button(inv.card(id)["short"], func() -> void:
				plan[by] = id
				_build(), plan[by] == id))
		page.add_child(Look.row([Look.portrait(by, "calm", host.title_of(by), Vector2(66, 86)), Look.column([Look.title(host.title_of(by), 24), picks], 8)], 14))
	var go := Look.button("Talk", func() -> void: host.send({"type": "go", "plan": plan.duplicate()}), Look.CORAL, 22)
	foot.add_child(go)
	_focus = go


## A warrant that came back signed, a place somebody agreed to have searched, or an affidavit that asks a judge.
func _search(page: VBoxContainer) -> void:
	var any := false
	for place: String in inv.warrants:
		if place in inv.finished:
			continue
		any = true
		page.add_child(Look.row([Look.symbol("seal", 30), Look.column([Look.title(inv.data["places"][place]["name"], 24), Look.wrapped("The warrant covers: %s." % ", ".join(inv.warrants[place].map(func(thing: String) -> String: return str(inv.data["wants"][thing]["name"]).to_lower())), 14)], 4),
			_button("Serve it", func() -> void: host.send({"type": "serve", "place": place}), false, Look.CORAL)], 12))
	for filing: Dictionary in inv.filings:
		any = true
		page.add_child(Look.row([Look.symbol("clock", 30), Look.column([Look.title(inv.data["places"][filing["place"]]["name"], 24), Look.wrapped("The judge has the application. The answer comes next half shift.", 14)], 4)], 12))
	for place: String in inv.consents:
		if place in inv.finished or inv.warrants.has(place):
			continue
		any = true
		page.add_child(Look.row([Look.column([Look.title(inv.data["places"][place]["name"], 24), Look.wrapped("%s has said you may look around." % host.title_of(inv.consents[place]), 14)], 4),
			_button("Search it", func() -> void: host.send({"type": "consent_search", "place": place}), false, Look.CORAL)], 12))
	if not any:
		_nothing(page, "You have no warrant, and nobody has said you may look around anywhere.")
	page.add_child(Look.row([_button("Ask a judge for a warrant", func() -> void: _open("affidavit"))]))


## A call doesn't take half a day. The people who matter most are better seen in person.
func _call(page: VBoxContainer) -> void:
	var rest := Look.texture("res://art/interface/telephone-hung-up.png")
	if rest != null:
		var set_down := Look.drawing(rest, Vector2(150, 96))
		set_down.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		page.add_child(set_down)
	var any := false
	for id: String in inv.callable():
		if inv.people.get(id, {}).get("lawyer", false):
			continue
		any = true
		_row(page, id, inv.card(id)["text"], inv.setup["detectives"].map(func(by: String) -> Button:
			return _button("%s calls" % host.first_name(by), func() -> void: host.send({"type": "call", "by": by, "person": id}))))
	if not any:
		_nothing(page, "There's nobody to call yet.")


## Somebody under arrest is brought up. Anybody else has to be asked, and can say no.
func _bring(page: VBoxContainer) -> void:
	_nothing(page, "Anybody who isn't under arrest can say no, and can leave when they like. Asking takes a call. The interview takes both partners and the half shift.")
	var can: Array = inv.bringable().filter(func(id: String) -> bool: return not inv.data["people"][id].get("minor", false))
	var rank := func(id: String) -> int: return 0 if inv.in_custody(id) else 1 if inv.coming.has(id) else 2
	for wanted in 3:
		for id: String in can.filter(func(one: String) -> bool: return rank.call(one) == wanted):
			_who_to_bring(page, id, wanted)
	if can.is_empty():
		_nothing(page, "There's nobody to ask.")
	_gone_quiet(page)


func _who_to_bring(page: VBoxContainer, id: String, rank: int) -> void:
	var half := "First Half" if inv.first_half() else "Second Half"
	match rank:
		0: _row(page, id, "In a cell downstairs.", [_button("Bring them up", func() -> void:
			var both := {}
			for by: String in inv.setup["detectives"]:
				both[by] = id
			host.note("Bring up %s?" % host.title_of(id), "Rights are read first. It takes both partners and the rest of the %s." % half, [{"text": "Bring them up", "call": func() -> void: host.send({"type": "go", "plan": both, "custody": true})}]), false, Look.CORAL)])
		1: _row(page, id, "Will come in. After the next half shift, you'd have to ask again." if int(inv.coming[id]["block"]) == inv.block else "Will come in this half shift. After that, you'd have to ask again.",
			[_button("Sit down with them", func() -> void: host.send({"type": "sit_down", "person": id}), false, Look.CORAL)])
		_:
			var ask := _button("Ask them in", func() -> void: host.open_sheet(host.AskInSheet.new(host, id)))
			ask.accessibility_name = "Ask %s in" % host.title_of(id)
			_row(page, id, "Said no this half shift." if inv.answered_today(id) else "", [ask])


## Who, and how. Nobody says whether there's enough.
func _arrest(page: VBoxContainer) -> void:
	if not inv.arrest.is_empty() or inv.apb != "":
		var who: String = inv.arrest.get("person", inv.apb)
		_row(page, who, "Under arrest since %s." % inv.arrest["when"] if not inv.arrest.is_empty() else "Every patrol car is looking for them.", [])
		return
	page.add_child(host.linked("An arrest takes probable cause. Two half shifts later, at the first appearance, a judge decides if there's enough to hold them. Without it they go home, and the case stays open.", 15))
	var evening: bool = inv.blocks_left() <= 0
	# Whoever the board is about comes first.
	var subjects: Array = inv.boards.map(func(board: Dictionary) -> String: return board["subject"])
	var people := _people()
	for id: String in people.filter(func(one: String) -> bool: return one in subjects) + people.filter(func(one: String) -> bool: return one not in subjects):
		if inv.data["people"][id].get("minor", false):
			continue
		var go := _button("Go and get them", func() -> void: host.note("Arrest %s?" % host.title_of(id), "Both detectives go. %s, and includes the booking. Then you have two half shifts before the first appearance." % ("It takes the night" if evening else "It takes the half shift"),
			[{"text": "Make the arrest", "call": func() -> void: host.send({"type": "arrest", "person": id, "how": "go"})}]))
		go.accessibility_name = "Go and get %s" % host.title_of(id)
		var apb := _button("Put out a BOLO", func() -> void: host.note("Put out a BOLO on %s?" % host.title_of(id), "Every patrol car gets the name. They'll be under arrest by the %s, and it takes none of your time." % ("First Half" if evening else "start of the next half shift"),
			[{"text": "Put it out", "call": func() -> void: _bulletin(id)}]))
		apb.accessibility_name = "Put out a BOLO on %s" % host.title_of(id)
		_row(page, id, "There's a board on them in the Case File." if id in subjects else "", [go, apb])
	if _people().is_empty():
		_nothing(page, "There's nobody to arrest.")


func _bulletin(id: String) -> void:
	if inv.blocks_left() <= 0:
		host.send({"type": "arrest", "person": id, "how": "apb"})
	else:
		_ask({"type": "arrest", "person": id, "how": "apb"})


func _showup(page: VBoxContainer, foot: HBoxContainer) -> void:
	page.add_child(Look.title("The witness", 24))
	var witnesses := HFlowContainer.new()
	for id: String in inv.reachable():
		witnesses.add_child(_button(inv.card(id)["short"], _choose.bind("witness", id), _pick.get("witness", "") == id))
	page.add_child(witnesses)
	page.add_child(Look.title("In the row", 24))
	var suspects := HFlowContainer.new()
	for id: String in _people():
		if id != _pick.get("witness", ""):
			suspects.add_child(_button(inv.card(id)["short"], _choose.bind("suspect", id), _pick.get("suspect", "") == id))
	page.add_child(suspects)
	if _pick.get("witness", "") != "" and _pick.get("suspect", "") != "":
		var go := Look.button("Line them up", func() -> void:
			var command := {"type": "showup", "witness": _pick["witness"], "suspect": _pick["suspect"]}
			view["open"] = "news"
			if not host.send(command):
				view["open"] = "showup", Look.CORAL, 22)
		foot.add_child(go)


func _polygraph(page: VBoxContainer) -> void:
	if inv.booked != inv.block:
		_nothing(page, "The examiner is booked for next half shift." if inv.booked > inv.block else "The examiner has to be called the half shift before.")
		page.add_child(Look.row([_button("Call the examiner", func() -> void: _ask({"type": "book_polygraph"}), false, Look.CORAL)]))
		return
	_nothing(page, "The examiner is here. It takes the half shift.")
	var can: Array = inv.bringable().filter(func(id: String) -> bool: return inv.data.get("polygraph", {}).has(id))
	for id: String in can:
		_row(page, id, "", [_button("Test them", func() -> void: host.send({"type": "polygraph", "person": id}), false, Look.CORAL)])
	if can.is_empty():
		_nothing(page, "There's nobody who can be tested.")


func _lineup(page: VBoxContainer) -> void:
	for id: String in _people():
		var made: bool = id in inv.pictured
		_row(page, id, "In the Case File." if made else "", [] if made else [_button("Build one", func() -> void: _ask({"type": "lineup", "person": id}))])
	if _people().is_empty():
		_nothing(page, "There's nobody to put in one.")


func _informant(page: VBoxContainer) -> void:
	var who: String = _pick.get("informant", "")
	for id: String in inv.rules["informants"]:
		var info: Dictionary = inv.rules["informants"][id]
		var side := Look.column([Look.title(info["name"], 24), Look.wrapped(info["text"], 13)], 3)
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var marks := Look.row([Look.symbol("phone", 20)], 4)
		if inv.informant_cost(id) > 0:
			marks.add_child(Look.symbol("star", 18))
			marks.tooltip_text = "Their detective isn't on this case. It takes a favor."
		page.add_child(Look.row([side, marks, _button("Ring", _choose.bind("informant", id), who == id)], 10))
		if who != id:
			continue
		var subjects := HFlowContainer.new()
		for about_: String in _named_things(["person", "topic"], false):
			subjects.add_child(_button(host.title_of(about_), func() -> void: _ask({"type": "informant", "informant": id, "about": about_})))
		page.add_child(subjects)


## What else in the county is slowing a desk down.
func _held_up(page: VBoxContainer, desk: String) -> void:
	var event: Dictionary = inv.Events.at(inv, desk)
	if not event.is_empty():
		page.add_child(Look.row([Look.symbol("clock", 22), Look.wrapped(event["sign"], 15)], 10))


func _broadcast(page: VBoxContainer) -> void:
	_nothing(page, "Patrol reports next half shift. A favor gets it now.")
	_held_up(page, "patrol")
	var targets: Array = _named_things(["person"], false) + inv.case_file.filter(func(id: String) -> bool: return inv.card(id)["kind"] == "topic")
	for id: String in targets:
		var sent: bool = inv.asked.has("broadcast:" + id)
		_row(page, id, "Sent." if sent else "", [] if sent else [_button("Send", func() -> void: _ask({"type": "broadcast", "target": id})),
			Look.button("Send now", func() -> void: _ask({"type": "broadcast", "target": id, "favor": true}), Look.PAPER, 18)])


func _records(page: VBoxContainer) -> void:
	_held_up(page, "records")
	for entry: Dictionary in inv.requests.filter(func(waiting: Dictionary) -> bool: return waiting["card"] != ""):
		page.add_child(_waiting(entry["card"], "records"))
	var can_ask := func(kind: String) -> Array: return inv.case_file.filter(func(id: String) -> bool: return inv.card(id)["kind"] == kind)
	for id: String in can_ask.call("person") + inv.places + can_ask.call("statement"):
		if inv.requested.has(id):
			continue
		var text: String = host.title_of(id) if inv.data["places"].has(id) or inv.card(id)["kind"] == "person" else "%s: \"%s\"" % [host.title_of(inv.card(id)["by"]), inv.card(id)["text"]]
		var words := Look.column([Look.wrapped(text, 14)], 0)
		page.add_child(Look.card(words, _ask.bind({"type": "records", "card": id}), Look.PAPER, 10))


func _old_files(page: VBoxContainer) -> void:
	for id: String in _named_things(["person", "topic"], true):
		var done: bool = inv.asked.has("files:" + id)
		_row(page, id, "Pulled." if done else "", [] if done else [_button("Pull the file", func() -> void: _ask({"type": "old_files", "target": id}))])


func _subpoena(page: VBoxContainer) -> void:
	_nothing(page, "One a half shift. It takes two half shifts to come back.")
	for id: String in _named_things(["person"], true):
		var buttons := []
		for kind: String in ["phone", "bank"]:
			if not inv.asked.has("subpoena:%s:%s" % [id, kind]):
				buttons.append(_button(kind.capitalize(), func() -> void: _ask({"type": "subpoena", "target": id, "kind": kind})))
		_row(page, id, "", buttons)


func _paper(page: VBoxContainer) -> void:
	if inv.press_waiting():
		_reporter(page)
	else:
		_nothing(page, "Nobody from the paper is waiting.")


## Something that hasn't come back yet, with the favor that would hurry it.
func _waiting(id: String, desk: String) -> Control:
	var words := Look.row([], 10)
	if inv.number(id) > 0:
		words.add_child(Look.tag(inv, id, 26))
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


func _news(page: VBoxContainer) -> void:
	if inv.press_waiting():
		_reporter(page)
	if inv.news.is_empty() and not inv.press_waiting():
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


## The newspaper asks once. Whatever gets printed, everybody can read.
func _reporter(page: VBoxContainer) -> void:
	page.add_child(Look.wrapped(str(inv.data["press"]["title"]).to_upper(), 23, Look.TITLE))
	page.add_child(Look.Speech.lines(inv.data["press"]["text"], 16))
	var ways := HFlowContainer.new()
	ways.add_theme_constant_override("h_separation", 10)
	ways.add_theme_constant_override("v_separation", 8)
	for answer: String in inv.data["press"]["answers"]:
		ways.add_child(Look.button(inv.data["press"]["answers"][answer]["name"], func() -> void:
			host.send({"type": "press", "answer": answer}, true)
			_build(), Look.PAPER, 19))
	page.add_child(ways)
	page.add_child(Look.line())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _menu != "" and not host.has_note():
		get_viewport().set_input_as_handled()
		_menu = ""
		_build()
		return
	if event.is_action_pressed("ui_cancel") and view["open"] != "" and not host.has_note():
		get_viewport().set_input_as_handled()
		view["open"] = ""
		_build()


## What's here that may be new to the player. See tutorials.gd.
func lessons() -> Array:
	if inv.phase == "warrant":
		return ["hold_place"]
	match view["open"]:
		"":
			var out := ["desk", "half_shifts"]
			if inv.events.any(func(event: Dictionary) -> bool: return event["from"] <= inv.block):
				out.append("events")
			if not inv.arrest.is_empty() or not inv.hearings.is_empty():
				out.append("appearance")
			if inv.blocks_left() <= 0 and inv.arrest.is_empty():
				out.append("last_night")
			return out
		"news": return ["news"]
		"go", "arrive": return ["trips"]
		"search": return ["searching"]
		"arrest": return ["arrest"]
		"bring": return ["ask_in"]
		"lineup": return ["lineup"]
		"showup": return ["showup"]
		"polygraph": return ["polygraph"]
		"call": return ["calls"]
		"informant": return ["informant"]
		"reporter": return ["paper"]
		"broadcast": return ["broadcast", "favors"]
		"records": return ["records", "favors"]
		"oldfiles": return ["oldfiles"]
		"subpoena": return ["subpoena"]
	return []
