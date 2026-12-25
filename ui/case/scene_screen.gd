extends "res://ui/case/case_screen.gd"
## The crime scene: giving out the roles, searching the rooms, choosing who to talk to, and releasing it.

const RoomView := preload("res://ui/case/room_view.gd")

var _item := ""
var _leaving := false
var _roles := {}


func _ready() -> void:
	_build()


func _build() -> void:
	_clear()
	if inv.roles.is_empty():
		_choose_roles()
	elif _leaving:
		_release()
	elif inv.roles[view["who"]] == "search":
		_search()
	else:
		_choose_person()
	if _focus != null:
		Look.focus(_focus)


func _place_name() -> String:
	return str(inv.data["places"][inv.data["scene"]["place"]]["short"]).trim_prefix("the ").capitalize()


func _room() -> Control:
	return RoomView.new(inv, view["area"], "", [], [], Callable())


# --- The roles ---


func _choose_roles() -> void:
	add_child(_room())
	add_child(Look.title_card("The %s" % _place_name(), "Robbery Division", host.when()))
	host.signs(self, "Go in" if _roles.size() == 2 else "", func() -> void: host.send({"type": "roles", "roles": _roles.duplicate()}), "next")
	var page := Look.column([
		Look.wrapped(inv.data["scene"]["arrival"] if inv.phase == "briefing" else "You've held the scene for the afternoon. Everything is where you left it, and everybody is still here.", 17), Look.line(),
		Look.wrapped("Give each partner a job. They can both do the same one, and you can switch between them at any time.", 14),
	], 10)
	for by: String in inv.setup["detectives"]:
		var picks := Look.row([], 12)
		for role: String in inv.ROLES:
			var pick := Look.button("Canvassing Witnesses" if role == "canvass" else "Working the Scene", func() -> void:
				_roles[by] = role
				_build(), Look.TEAL if _roles.get(by, "") == role else Look.PAPER, 20)
			picks.add_child(pick)
			if _focus == null and not _roles.has(by):
				_focus = pick
		page.add_child(Look.row([Look.portrait(by, "calm", host.title_of(by), Vector2(92, 122)),
			Look.column([Look.title(host.title_of(by), 26), picks, Look.wrapped("Talks to the people here." if _roles.get(by, "") == "canvass" else "Goes over the place and marks what matters." if _roles.get(by, "") == "search" else "", 13)], 8)], 14))
	add_child(Look.place(Look.box(Look.scroll(page), Look.PAPER, 18, 8), 300, 116, 680, 470))


# --- The search ---


func _search() -> void:
	for item: String in inv.leads:
		view["leads"][item] = true
	var opened: Array = inv.leads.keys().filter(func(item: String) -> bool: return item not in inv.looked)
	var pointed: Array = inv.flagged.get("scene", []).filter(func(id: String) -> bool: return not inv.marked.has(id))
	add_child(RoomView.new(inv, view["area"], _item, opened + pointed, inv.visible_items(), _look))
	add_child(Look.title_card(inv.data["scene"]["areas"][view["area"]]["name"], "Working the Scene", host.when()))
	_partners()
	host.signs(self, "Release the scene", func() -> void:
		_leaving = true
		_build(), "done")
	_areas()
	_hint(opened, pointed)
	var able := _ability(view["who"], "")
	if able != null:
		add_child(able)
		able.position = Vector2(780, 84)
	var list := Look.column([], 7)
	for id: String in inv.looked:
		if inv.marked.has(id):
			list.add_child(Look.card(Look.row([Look.marker(inv.number(id), 24), Look.wrapped(host.title_of(id), 13.5)], 8), _go_to.bind(id), Look.PAPER, 8))
	if list.get_child_count() == 0:
		list.add_child(Look.wrapped("Nothing is marked yet. Look closely at something, and put a marker beside it if it matters.", 14))
	_clipboard("Evidence", list, "%d marked" % inv.marked.size())
	if _item != "":
		_close_up()


func _areas() -> void:
	var y := 144.0
	for id: String in inv.data["scene"]["areas"]:
		var fresh: bool = inv.leads.keys().any(func(item: String) -> bool: return item not in inv.looked and inv.data["items"][item]["area"] == id)
		var door := Look.button(inv.data["scene"]["areas"][id]["name"], func() -> void:
			view["area"] = id
			_item = ""
			_build(), Look.TEAL if id == view["area"] else Look.PAPER, 20 / Look.text_scale)
		door.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if fresh:
			door.add_child(Look.place(Look.symbol("star", 18), 142, 10))
			door.accessibility_name = "%s, somewhere new to look" % inv.data["scene"]["areas"][id]["name"]
		add_child(Look.place(door, 16, y, 172, 40))
		y += 48


## Where the other partner's interview says to look, and what a sharp eye has caught.
func _hint(opened: Array, pointed: Array) -> void:
	var words := []
	for id: String in opened:
		var by: String = inv.card(inv.leads[id]).get("by", "")
		words.append("%s gives you somewhere to look: %s." % ["What %s said" % host.title_of(by) if by != "" else host.title_of(inv.leads[id]), inv.data["items"][id]["where"]])
	for id: String in pointed:
		words.append("%s stops by the %s. \"That doesn't belong.\"" % [host.first_name(view["who"]), host.title_of(id).to_lower()])
	if words.is_empty() and inv.looked.is_empty():
		words = ["Choose a thing to look at it closely."]
	if not words.is_empty():
		var text := " ".join(words)
		add_child(Look.place(Look.box(Look.fitted(text, 13.5, Vector2(462, minf(Look.measure(text, 13.5, 462).y + 2, 72))), Look.PAPER, 10, 4), 284, 84))


func _go_to(id: String) -> void:
	view["area"] = inv.data["items"][id]["area"]
	_lifted = false
	_item = id
	_build()


func _look(id: String) -> void:
	_item = id
	_lifted = false
	if id not in inv.looked:
		host.send({"type": "look", "item": id}, true)
	_build()


## What it looks like up close, on the half of the picture it isn't in.
func _close_up() -> void:
	var on: bool = inv.marked.has(_item)
	var box: Array = inv.data["items"][_item]["box"]
	var head := Look.row([Look.wrapped(host.title_of(_item).to_upper(), 30, Look.TITLE)], 8)
	if on:
		head.add_child(Look.marker(inv.number(_item), 32))
	var back := func() -> void:
		_item = ""
		_build()
	var mark := Look.button("Take the marker away" if on else "Mark it as evidence", func() -> void:
		host.send({"type": "mark", "item": _item, "on": not on}, true)
		back.call(), Look.PAPER if on else Look.CORAL, 21)
	var body := Look.column([head, Look.picture(Look.texture("res://art/props/%s.png" % _item.trim_prefix("i_")), "%s, close up" % host.title_of(_item), Vector2(372, 190)),
		Look.wrapped(inv.card(_item)["text"], 17), Look.row([mark, Look.button("Step back", back, Look.PAPER, 21)], 12)], 12)
	# In a column, the paper is as tall as its words once they've wrapped.
	var paper := Look.column([Look.box(body, Look.PAPER, 18, 8)])
	add_child(paper)
	paper.size.x = 408
	var left: bool = box[0] + box[2] / 2 > 0.5
	paper.position = Vector2(200 if left else 700, 150)
	_focus = mark


# --- The people ---


func _choose_person() -> void:
	add_child(_room())
	add_child(Look.title_card("The %s" % _place_name(), "Canvassing Witnesses", host.when()))
	_partners()
	host.signs(self, "Release the scene", func() -> void:
		_leaving = true
		_build(), "done")
	var left: bool = inv.data["scene"]["people"].any(func(id: String) -> bool: return id not in inv.closed and not inv.people.get(id, {}).get("lawyer", false))
	add_child(Look.place(Look.box(Look.wrapped("WHO DOES %s TALK TO?" % host.first_name(view["who"]).to_upper() if left else "THERE'S NOBODY LEFT TO TALK TO", 24 / Look.text_scale, Look.TITLE), Look.PAPER, 12), 284, 92, 482, 48))
	var x := 284.0
	for id: String in inv.data["scene"]["people"]:
		var over: bool = id in inv.closed or inv.people.has(id) and inv.people[id]["lawyer"]
		var words := Look.column([Look.wrapped(host.title_of(id).to_upper(), 28, Look.TITLE), Look.wrapped(inv.card(id)["text"], 15), Look.wrapped("You've finished with them for now." if over else "", 14)], 8)
		var card := Look.card(Look.row([Look.portrait(id, inv.expression(id), host.title_of(id), Vector2(170, 250)), words], 14), func() -> void:
			view["topic"] = ""
			view["read"][id] = true
			host.send({"type": "approach", "detective": view["who"], "person": id}), Look.PAPER, 16, not over)
		card.accessibility_name = host.title_of(id)
		add_child(Look.place(card, x, 160, 470, 290))
		if _focus == null and not over:
			_focus = card
		x += 486


# --- Leaving ---


## The player goes over what is marked. The lab says roughly how long, and nothing else.
func _release() -> void:
	add_child(_room())
	add_child(Look.title_card("Before you go", "Robbery Division", host.when()))
	host.signs(self, "Release it", func() -> void: host.send({"type": "release"}), "done")
	var rooms := Look.row([], 14)
	rooms.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for area: String in inv.data["scene"]["areas"]:
		var list := Look.column([Look.title(inv.data["scene"]["areas"][area]["name"], 22), Look.line()], 7)
		for id: String in inv.looked:
			if inv.data["items"][id]["area"] != area:
				continue
			var on: bool = inv.marked.has(id)
			var line := Look.row([Look.marker(inv.number(id), 24)] if on else [], 8)
			line.add_child(Look.wrapped(host.title_of(id), 13.5))
			list.add_child(Look.card(line, func() -> void:
				host.send({"type": "mark", "item": id, "on": not on}, true)
				_build(), Look.PAPER if on else Color("DDD8CE"), 8))
		if list.get_child_count() == 2:
			list.add_child(Look.wrapped("Nobody has looked closely at anything here.", 13.5))
		rooms.add_child(list)
	var page := Look.column([Look.wrapped("Forensics collects what has a marker. The rest is swept up and gone. Choose a thing to change your mind.", 15), Look.scroll(rooms), Look.line(), Look.wrapped(inv.lab_word(), 16)], 10)
	for person: String in inv.data["scene"]["people"]:
		if not inv.people.has(person):
			page.add_child(Look.wrapped("Nobody has talked to %s." % host.title_of(person), 14))
		elif person in inv.talks.values():
			page.add_child(Look.wrapped("You're still in the middle of talking to %s." % host.title_of(person), 14))
	var ways := Look.row([Look.button("Keep working", func() -> void:
		_leaving = false
		_build(), Look.PAPER, 22)], 12)
	if inv.block % 2 == 0:
		ways.add_child(Look.button("Hold it for the afternoon", func() -> void: host.note("Hold the scene?", "You stay for another half day, and can give out the jobs again. Nothing has gone to the lab until you release it.", [{"text": "Hold it", "call": func() -> void: host.send({"type": "hold"})}]), Look.PAPER, 22))
	page.add_child(ways)
	add_child(Look.place(Look.box(page, Look.PAPER, 18, 8), 120, 146, 1040, 556))
	_focus = ways.get_child(0)
