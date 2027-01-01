extends "res://ui/case/case_screen.gd"
## The crime scene: who searches and who talks, the floor plan, one room at a time, the people, and releasing it.

const FloorPlan := preload("res://ui/case/floor_plan.gd")
const RoomView := preload("res://ui/case/room_view.gd")
const Forensics := preload("res://src/investigation/forensics.gd")

var _item := ""
var _leaving := false
var _review := ""
var _roles := {}


func _ready() -> void:
	if inv.alone():
		for by: String in inv.setup["detectives"]:
			_roles[by] = "search"
	_build()


func _build() -> void:
	_clear()
	if inv.roles.is_empty():
		_choose_roles()
	elif _leaving:
		_release()
	elif inv.roles[view["who"]] != "search":
		_choose_person()
	elif view["area"] == "":
		_map()
	else:
		_room()
	if _focus != null:
		Look.focus(_focus)


## The half shift, by its name.
func _half() -> String:
	return "First Half" if inv.first_half() else "Second Half"


## The scene is released. Somewhere that was searched is only left.
func _done() -> String:
	return "Release the scene" if inv.site == inv.data["scene"]["place"] else "Finish the search"


func _place_name() -> String:
	return str(inv.data["places"][inv.site]["short"]).trim_prefix("the ").capitalize()


func _behind(area: String) -> Control:
	return RoomView.new(inv, area, [], [], host.title_of, Callable())


# --- The roles ---


## Somebody who is in a cell, or who has said all they're going to, isn't there to open the door.
func _arrival() -> String:
	var words: String = inv.scene()["arrival"] if inv.present() == inv.scene()["people"] else inv.scene().get("arrival_empty", "Nobody's home. The landlord has a key.")
	for search: Dictionary in inv.court["searches"]:
		if search["place"] == inv.site and not search["wants"].is_empty():
			words += "\n\nThe warrant covers: %s." % ", ".join(search["wants"].map(func(thing: String) -> String: return str(inv.data["wants"][thing]["name"]).to_lower()))
	return words


## One of them searches and the other talks, so choosing for one chooses for both.
func _choose_roles() -> void:
	add_child(_behind("floor" if inv.scene()["areas"].has("floor") else inv.scene()["areas"].keys()[0]))
	add_child(Look.title_card("The %s" % _place_name(), "Robbery Division", host.when()))
	var squad: Array = inv.setup["detectives"]
	host.signs(self, "Go in" if _roles.size() == 2 else "", func() -> void: host.send({"type": "roles", "roles": _roles.duplicate()}), "next")
	var page := Look.column([Look.wrapped(_arrival(), 17), Look.line(),
		Look.wrapped("There's nobody here to talk to. You both have the %s to go over the place." % _half() if inv.alone() else "You have the %s. One of you goes over the place, and the other talks to the people in it." % _half(), 15)], 10)
	for by: String in squad:
		var other: String = squad[1 - squad.find(by)]
		var picks := Look.row([], 12)
		for role: String in inv.ROLES if not inv.alone() else []:
			var pick := Look.button("Canvassing Witnesses" if role == "canvass" else "Working the Scene", func() -> void:
				_roles = {by: role, other: "search" if role == "canvass" else "canvass"}
				_build(), Look.TEAL if _roles.get(by, "") == role else Look.PAPER, 20)
			picks.add_child(pick)
			if _focus == null and _roles.is_empty():
				_focus = pick
		page.add_child(Look.row([Look.portrait(by, "calm", host.title_of(by), Vector2(92, 122)),
			Look.column([Look.title(host.title_of(by), 26), picks], 8)], 14))
	add_child(Look.place(Look.box(Look.scroll(page), Look.PAPER, 18, 8), 300, 116, 680, 470))


# --- The search ---


func _map() -> void:
	add_child(_behind("lot" if inv.scene()["areas"].has("lot") else inv.scene()["areas"].keys()[0]))
	add_child(Look.title_card("The %s" % _place_name(), "Working the Scene", host.when()))
	_partners(_radio(host.signs(self, _done(), _leave, "done")))
	add_child(Look.place(FloorPlan.new(inv, view.get("last_area", ""), _enter), 420, 86))
	_time_left()
	var list := Look.column([], 7)
	for id: String in inv.marked.keys().filter(func(id: String) -> bool: return inv.data["items"][id]["area"] in inv.scene()["areas"]):
		list.add_child(_line(id, func() -> void:
			view["area"] = inv.data["items"][id]["area"]
			_pick(id)))
	if inv.marked.is_empty():
		list.add_child(Look.wrapped("Nothing has a marker yet." if not inv.inventoried.is_empty() else "Choose a room on the floor plan.", 14))
	_lifted = true
	_clipboard("Evidence", list, "", true)


func _enter(area: String) -> void:
	view["area"] = area
	view["last_area"] = area
	_item = ""
	_lifted = area in inv.inventoried
	host.save()
	_build()


func _leave() -> void:
	_review = inv.rush.get("item", inv.marked.keys()[0] if not inv.marked.is_empty() else "")
	_leaving = true
	_build()


## How much more there's time for, and the ability that belongs to searching.
func _time_left() -> void:
	var left: int = inv.looks_left()
	var words := "There's time to examine %d more thing%s." % [left, "" if left == 1 else "s"] if left > 0 else "There's no time to examine anything else. You can still put markers down."
	var page := Look.column([Look.wrapped(words, 14)], 8)
	if not inv.released:
		page.add_child(Look.line())
		page.add_child(Look.wrapped("%d marked. Keep it to %d or fewer for one rush test before you leave." % [inv.marked.size(), inv.rules["scene"]["rush_limit"]], 14))
	for id: String in _pointed():
		var area: String = inv.data["items"][id]["area"]
		var where: String = str(inv.scene()["areas"][area]["name"]).to_lower()
		page.add_child(Look.wrapped("%s stops by the %s. \"That doesn't belong.\"" % [host.first_name(view["who"]), str(host.title_of(id)).to_lower()] if area == view["area"] else "%s keeps thinking about something in the %s." % [host.first_name(view["who"]), where], 14))
	var able := _ability(view["who"], "")
	if able != null and not inv.inventoried.is_empty():
		page.add_child(Look.row([able]))
	add_child(Look.place(Look.box(page, Look.PAPER, 11, 4), 16, 146, 256))


## What a sharp eye has caught and nobody has followed up.
func _pointed() -> Array:
	return inv.flagged.get("scene", []).filter(func(id: String) -> bool: return id not in inv.looked and not inv.marked.has(id))


func _room() -> void:
	var area: String = view["area"]
	var listed: bool = area in inv.inventoried
	add_child(RoomView.new(inv, area, _pointed() + ([_item] if _item != "" else []), inv.visible_items(area) if listed else [], host.title_of, _pick))
	add_child(Look.title_card(inv.scene()["areas"][area]["name"], "Working the Scene", host.when()))
	_partners(host.signs(self, "Floor plan", func() -> void:
		view["area"] = ""
		_build(), "back"))
	_time_left()
	if not listed:
		var take := Look.button("Take inventory", func() -> void:
			_lifted = true
			host.send({"type": "inventory", "area": area}, true)
			_build(), Look.CORAL, 30)
		add_child(take)
		take.reset_size()
		take.position = Vector2(640 - take.get_combined_minimum_size().x / 2, 630)
		_focus = take
		return
	var list := Look.column([], 7)
	for id: String in inv.visible_items(area):
		list.add_child(_line(id, _pick.bind(id)))
	_clipboard("Inventory", list, "%d things" % inv.visible_items(area).size(), true)
	if _item != "":
		_close_up()


## A line on the clipboard: the marker, the name, and a check once it has been examined.
func _line(id: String, action: Callable) -> Button:
	var words := Look.row([Look.tag(inv, id, 24)] if inv.marked.has(id) else [], 8)
	words.add_child(Look.wrapped(host.title_of(id), 13.5))
	if id in inv.looked:
		words.add_child(Look.symbol("check", 16))
	return Look.card(words, action, Look.TEAL if id == _item else Look.PAPER, 8)


func _pick(id: String) -> void:
	_item = id
	_lifted = false
	_build()


## One thing up close, on the half of the picture it isn't in. Examining it takes time and photographs it. A marker takes none.
func _close_up() -> void:
	var on: bool = inv.marked.has(_item)
	var seen: bool = _item in inv.looked
	var box: Array = inv.data["items"][_item]["box"]
	var head := Look.row([Look.wrapped(str(host.title_of(_item)).to_upper(), 30, Look.TITLE)], 8)
	if on:
		head.add_child(Look.tag(inv, _item, 32))
	var back := func() -> void:
		_item = ""
		_build()
	var body := Look.column([head], 12)
	if inv.outside(_item):
		var off := Look.row([Look.symbol("no", 16), Look.wrapped("Not on the warrant.", 13.5), Look.button("?", host.explain.bind("plain view"), Look.PAPER, 11 / Look.text_scale, Look.TYPED)], 7)
		off.get_child(1).size_flags_horizontal = Control.SIZE_FILL
		off.get_child(1).autowrap_mode = TextServer.AUTOWRAP_OFF
		body.add_child(off)
	if seen:
		body.add_child(RoomView.photo(inv, _item, host.title_of(_item), Vector2(372, 190)))
		body.add_child(Look.wrapped(inv.card(_item)["text"], 17))
	var ways := HFlowContainer.new()
	ways.add_theme_constant_override("h_separation", 12)
	ways.add_theme_constant_override("v_separation", 12)
	if not seen and inv.looks_left() > 0:
		var examine := Look.button("Examine it", func() -> void:
			host.send({"type": "look", "item": _item}, true)
			_build(), Look.CORAL, 21)
		ways.add_child(examine)
		_focus = examine
	var mark := Look.button("Take the marker away" if on else "Mark it", func() -> void:
		host.send({"type": "mark", "item": _item, "on": not on}, true)
		_build(), Look.PAPER if on or not seen else Look.CORAL, 21)
	ways.add_child(mark)
	ways.add_child(Look.button("Step back", back, Look.PAPER, 21))
	body.add_child(ways)
	if _focus == null:
		_focus = mark
	# In a column, the paper is as tall as its words once they've wrapped.
	var paper := Look.column([Look.box(body, Look.PAPER, 18, 8)])
	add_child(paper)
	paper.size.x = 408
	var left: bool = box[0] + box[2] / 2 > 0.5
	paper.position = Vector2(284 if left else 700, 150)


# --- The people ---


func _choose_person() -> void:
	add_child(_behind("snackbar" if inv.scene()["areas"].has("snackbar") else inv.scene()["areas"].keys()[0]))
	add_child(Look.title_card("The %s" % _place_name(), "Canvassing Witnesses", host.when()))
	_partners(_radio(host.signs(self, _done(), _leave, "done")))
	_interview_marks()
	var over := func(id: String) -> bool: return id in inv.closed or inv.people.has(id) and inv.people[id]["lawyer"] or not inv.people.has(id) and inv.interviews_left() <= 0
	var left: bool = inv.present().any(func(id: String) -> bool: return not over.call(id))
	add_child(Look.place(Look.box(Look.wrapped("WHO DOES %s TALK TO?" % host.first_name(view["who"]).to_upper() if left else "THERE'S NOBODY LEFT TO TALK TO", 24 / Look.text_scale, Look.TITLE), Look.PAPER, 12), 284, 92, 482, 48))
	var index := 0
	for id: String in inv.present():
		var words := Look.column([Look.wrapped(host.title_of(id).to_upper(), 24, Look.TITLE), Look.wrapped(inv.card(id)["text"], 14), Look.wrapped("" if not over.call(id) else "You've finished with them for now." if inv.people.has(id) else "They can be found later.", 13)], 5)
		var card := Look.card(Look.row([Look.portrait(id, inv.expression(id), host.title_of(id), Vector2(108, 146)), words], 12), func() -> void:
			view["topic"] = ""
			view["read"][id] = true
			host.send({"type": "approach", "detective": view["who"], "person": id}), Look.PAPER, 16, not over.call(id))
		card.accessibility_name = host.title_of(id)
		add_child(Look.place(card, 284 + (index % 2) * 486, 152 + (index / 2) * 186, 474, 178))
		if _focus == null and not over.call(id):
			_focus = card
		index += 1


# --- Leaving ---


## The player goes over what is marked, room by room, before anything is lost.
func _release() -> void:
	add_child(_behind("lot" if inv.scene()["areas"].has("lot") else inv.scene()["areas"].keys()[0]))
	add_child(Look.title_card("Before you go", "Robbery Division", host.when()))
	var first: bool = inv.site == inv.data["scene"]["place"]
	host.signs(self, "Release it" if first else "Leave", func() -> void:
		var words := "Forensics takes what has a marker to the District. Everything else %s, and nobody can come back for it." % ("is cleaned up" if first else "stays here")
		if first:
			words += "\n\n" + (_rush_name() if inv.rush_room() and not inv.rush.is_empty() else "No rush test. You can order tests at the District.")
		host.note("Release the scene?" if first else "Finish the search?", words, [{"text": _done(), "call": func() -> void: host.send({"type": "release"})}]), "done")
	var page := Look.column([], 9)
	if first:
		page.add_child(Look.wrapped("Pick an item to review it. A check means examined. Only numbered items go to the District.", 14))
	for area: String in inv.scene()["areas"]:
		page.add_child(Look.title(inv.scene()["areas"][area]["name"], 22))
		var listed := false
		for id: String in inv.visible_items(area):
			if not inv.marked.has(id) and (not first or id not in inv.looked):
				continue
			listed = true
			var tag := Look.row([Look.tag(inv, id, 24) if inv.marked.has(id) else Look.label("Photo only", 13), Look.wrapped(host.title_of(id), 14)], 7)
			if first:
				if id in inv.looked:
					tag.add_child(Look.symbol("check", 16))
				var pick := Look.card(tag, _review_item.bind(id), Look.TEAL if id == _review else Look.PAPER, 8)
				pick.accessibility_name = host.title_of(id)
				page.add_child(pick)
				if id == _review:
					_focus = pick
			else:
				page.add_child(tag)
		if not listed:
			page.add_child(Look.wrapped("Nobody has been in here." if area not in inv.inventoried else "Nothing has a marker.", 14))
		page.add_child(Look.line())
	for person: String in inv.present():
		if not inv.people.has(person):
			page.add_child(Look.wrapped("Nobody has talked to %s." % host.title_of(person), 14))
		elif person in inv.talks.values() and person not in inv.closed:
			page.add_child(Look.wrapped("You're still in the middle of talking to %s." % host.title_of(person), 14))
	var stay := Look.button("Keep working", func() -> void:
		_leaving = false
		_build(), Look.PAPER, 22)
	add_child(Look.place(Look.box(Look.column([Look.scroll(page), Look.row([stay])], 12), Look.PAPER, 18, 8), 16 if first else 284, 146, 600 if first else 712, 556))
	if _focus == null:
		_focus = stay
	if first:
		_rush_form()


func _review_item(id: String) -> void:
	_review = id
	_build()


func _rush_name() -> String:
	return "Rush: %s / %s" % [host.title_of(inv.rush["item"]), Forensics.info(inv, inv.rush["test"])["name"]]


func _rush_form() -> void:
	var limit: int = inv.rules["scene"]["rush_limit"]
	var page := Look.column([Look.title("Forensics  /  Rush slip", 26), Look.wrapped(
		"%d marked. With %d or fewer, pick one examined item. The result will be at the District when you get back." % [inv.marked.size(), limit] if inv.rush_room() else
		"%d marked. The crew needs the whole shift to pack them. Leave %d behind for a rush test." % [inv.marked.size(), inv.marked.size() - limit], 15)], 10)
	if not inv.rush.is_empty():
		page.add_child(Look.box(Look.row([Look.wrapped(("" if inv.rush_room() else "On hold. ") + _rush_name(), 15), Look.button("Cancel test", _set_test.bind(""), Look.PAPER, 16)]), Look.TEAL if inv.rush_room() else Look.GOLD, 10))
	page.add_child(Look.line())
	var form := Look.column([], 9)
	if _review == "":
		form.add_child(Look.wrapped("Pick an item on the left or keep working at the scene.", 16))
	else:
		var id := _review
		var marked: bool = inv.marked.has(id)
		var head := Look.row([Look.tag(inv, id, 28)] if marked else [])
		head.add_child(Look.wrapped(str(host.title_of(id)).to_upper(), 23, Look.TITLE))
		head.add_child(Look.button("Remove marker" if marked else "Mark it", func() -> void:
			host.send({"type": "mark", "item": id, "on": not marked}, true)
			_review_item(id if id in inv.looked or not marked else ""), Look.PAPER, 16))
		form.add_child(head)
		if id not in inv.looked:
			if inv.looks_left() > 0:
				_focus = Look.button("Examine it", func() -> void:
					host.send({"type": "look", "item": id}, true)
					_build(), Look.CORAL, 20)
				form.add_child(_focus)
				form.add_child(Look.wrapped("This uses one of your %d remaining examinations." % inv.looks_left(), 14))
			else:
				form.add_child(Look.wrapped("No time to examine it. Pick a checked item for the lab.", 15))
		else:
			form.add_child(Look.row([RoomView.photo(inv, id, host.title_of(id), Vector2(150, 90)), Look.wrapped(inv.card(id)["text"], 14)]))
			if marked and inv.rush_room():
				_tests(form)
	page.add_child(Look.scroll(form))
	add_child(Look.place(Look.box(page, Look.PAPER, 16, 8), 630, 146, 632, 556))


func _tests(form: VBoxContainer) -> void:
	for section: Dictionary in Forensics.sections(inv):
		form.add_child(Look.title(section["name"], 19))
		for test: String in section["tests"]:
			var info: Dictionary = section["tests"][test]
			if info.get("with", false):
				continue
			var chosen: bool = inv.rush.get("item") == _review and inv.rush.get("test") == test
			var detail: String = info["text"]
			if info.has("spoils"):
				detail += " This spoils later writing tests."
			var pick := Look.button(info["name"], _set_test.bind(test), Look.TEAL if chosen else Look.PAPER, 17)
			form.add_child(Look.row([pick, Look.wrapped(detail, 14)]))


func _set_test(test: String) -> void:
	host.send({"type": "rush", "item": "" if test == "" else _review, "test": test}, true)
	_build()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not host.has_note() and (_item != "" or _leaving):
		get_viewport().set_input_as_handled()
		if _leaving:
			_leaving = false
		else:
			_item = ""
		_build()


## What's here that may be new to the player. See tutorials.gd.
func lessons() -> Array:
	if inv.roles.is_empty():
		return ["roles"]
	if _leaving:
		return ["release"] + (["rush"] if inv.site == inv.data["scene"]["place"] and inv.rush_room() else [])
	if inv.roles[view["who"]] != "search":
		return ["canvass"]
	return ["search"] if view["area"] == "" else ["markers"] + (["ability"] if inv.looked.size() > 2 and inv.ability_problem(view["who"]) == "" else [])
