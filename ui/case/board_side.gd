extends Control
## The left side of the Case File: the corkboard, or the two steps that tie something to it.
## The subject is at the top center. A string and its label take their color from the relationship the player chose, right or wrong.

const Flags := preload("res://ui/look/flags.gd")
const Look := preload("res://ui/look/look.gd")

const CORK := Color("C9975C")
const AREA := Vector2(592, 552)
const CARD := 150.0
const SPOTS := [[0.17, 0.42], [0.5, 0.5], [0.83, 0.42], [0.17, 0.62], [0.83, 0.62], [0.5, 0.7], [0.17, 0.82], [0.83, 0.82], [0.5, 0.9], [0.17, 0.2], [0.83, 0.2]]

var host: Control
var inv: RefCounted
var _index := 0
var _chosen := ""
var _cork: Control
var _nodes := {}
var _held := ""
var _from := Vector2.ZERO
var _moved := false


func _init(on: Control, chosen: String) -> void:
	host = on
	inv = host.inv
	_chosen = chosen
	size = AREA
	_index = mini(host.view["board"], inv.boards.size() - 1)
	host.view["board"] = _index


func _ready() -> void:
	if host._tying.is_empty():
		_tabs()
		_board()
	else:
		_tie()


func _tabs() -> void:
	var tabs := Look.row([], 6)
	for i in inv.boards.size():
		tabs.add_child(Look.button(_end_name("subject", i).get_slice(" ", 1) if inv.boards.size() > 2 else _end_name("subject", i), func() -> void:
			host.view["board"] = i
			host.file_at(_chosen), Look.TEAL if i == _index else Look.PAPER, 16 / Look.text_scale))
	if inv.boards.size() < 4 and inv.phase in ["desk", "warrant"]:
		tabs.add_child(Look.button("New board", func() -> void:
			host.view["board"] = inv.boards.size()
			host.file_send({"type": "board_new"}, _chosen), Look.PAPER, 16 / Look.text_scale))
	add_child(Look.place(tabs, 130, -36))
	tabs.reset_size()


func _end_name(end: String, board := -1) -> String:
	if end != "subject":
		return host.title_of(end)
	var who: String = inv.boards[_index if board < 0 else board]["subject"]
	return "John Doe" if who == "" else host.title_of(who)


# --- The board ---


func _board() -> void:
	_cork = Control.new()
	_cork.clip_contents = true
	add_child(Look.place(_cork, 0, 6, AREA.x, AREA.y - 6))
	var picture := Look.texture("res://art/interface/corkboard.png")
	if picture != null:
		# The wooden frame keeps its width, and only the cork stretches.
		var frame := NinePatchRect.new()
		frame.texture = picture
		frame.patch_margin_left = 24
		frame.patch_margin_right = 24
		frame.patch_margin_top = 24
		frame.patch_margin_bottom = 24
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cork.add_child(Look.place(frame, 0, 0, _cork.size.x, _cork.size.y))
	var strings := Control.new()
	strings.size = _cork.size
	strings.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strings.draw.connect(_draw_strings.bind(strings, picture == null))
	_cork.add_child(strings)
	var board: Dictionary = inv.boards[_index]
	_add("subject", _subject(board["subject"]))
	for entry: Dictionary in board["pins"]:
		for id: String in [entry["card"], entry["to"]]:
			if not _nodes.has(id):
				_add(id, _card(id))
	if board["pins"].is_empty():
		var hint := "Open something on the right and pin it here. Then say how it connects." if inv.phase in ["desk", "warrant"] else "The board is back at the District. You can start on it once the scene is released."
		_cork.add_child(Look.place(Look.box(Look.wrapped(hint, 14), Look.PAPER, 12, 4), 146, 300, 300, 80))
	await get_tree().process_frame
	if is_inside_tree():
		_place(strings)


func _add(id: String, content: Control) -> void:
	var who: String = inv.boards[_index]["subject"] if id == "subject" else id
	var state: Dictionary = Flags.state(inv, who) if who != "" else {"flag": "", "lab": ""}
	var node := Look.sheet_of(content, "res://art/interface/index-card.png", 9, 16)
	if state["flag"] != "" or state["lab"] != "":
		# The card takes the flag's color, with its symbol at the corner.
		var paper := node.get_theme_stylebox("panel")
		if paper is StyleBoxTexture:
			paper.modulate_color = Flags.fill(state)
		else:
			content.get_parent().remove_child(content)
			node.queue_free()
			node = Look.box(content, Flags.fill(state), 9, 4)
		var signs := Flags.badges(state, 18)
		node.draw.connect(func() -> void:
			signs.position = Vector2(node.size.x - 14, -6))
		node.add_child(signs, false, Node.INTERNAL_MODE_BACK)
	var pin := Look.texture("res://art/interface/pushpin.png")
	if pin != null:
		# The pin is drawn over the card, which lays out only its words.
		node.draw.connect(func() -> void: node.draw_texture_rect(pin, Rect2(node.size.x / 2 - 9, -8, 18, 24), false))
	node.custom_minimum_size.x = CARD
	node.mouse_filter = Control.MOUSE_FILTER_STOP
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	node.gui_input.connect(_on_input.bind(id))
	_cork.add_child(node)
	_nodes[id] = node


func _subject(id: String) -> Control:
	var title := _end_name("subject")
	var picture := Look.portrait(id if id != "" else "doe", inv.expression(id) if id != "" else "calm", title if id != "" else "? ?", Vector2(66, 84))
	picture.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var words := Look.title(title, 19 / Look.text_scale)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return Look.column([picture, words], 2)


func _card(id: String) -> Control:
	var line := Look.row([], 5)
	if inv.number(id) > 0:
		line.add_child(Look.tag(inv, id, 20))
	line.add_child(Look.fitted(host.title_of(id), 12 / Look.text_scale, Vector2(108 if inv.number(id) > 0 else 134, 28)))
	var parts := Look.column([line], 3)
	for entry: Dictionary in inv.boards[_index]["pins"]:
		if entry["card"] == id:
			var color := Color(inv.rules["relations"][entry["rel"]]["color"])
			var strip := Look.label(inv.rules["relations"][entry["rel"]]["name"], 10.5 / Look.text_scale, Look.TYPED, Look.INK if color.get_luminance() > 0.4 else Look.PAPER)
			parts.add_child(Look.box(strip, color, 3, 0, 2))
	return parts


func _place(strings: Control) -> void:
	var free := 0
	var at: Dictionary = inv.boards[_index]["at"]
	for id: String in _nodes:
		var node: Control = _nodes[id]
		node.reset_size()
		var spot := Vector2(0.5, 0.14)
		if at.has(id):
			spot = Vector2(at[id][0], at[id][1])
		elif id != "subject":
			var auto: Array = SPOTS[free % SPOTS.size()]
			spot = Vector2(auto[0], auto[1]) + Vector2(0.03, 0.03) * (free / SPOTS.size())
			free += 1
		_put(node, spot * _cork.size)
	strings.queue_redraw()


func _put(node: Control, center: Vector2) -> void:
	node.position = (center - node.size / 2).clamp(Vector2(6, 6), (_cork.size - node.size - Vector2(8, 8)).max(Vector2(6, 6)))


func _on_input(event: InputEvent, id: String) -> void:
	var node: Control = _nodes[id]
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_held = id
			_from = event.global_position
			_moved = false
		elif _held == id:
			_held = ""
			if _moved:
				var center := (node.position + node.size / 2) / _cork.size
				host.send({"type": "move", "board": _index, "card": id, "at": [snappedf(center.x, 0.001), snappedf(center.y, 0.001)]}, true)
			elif id != "subject" or inv.boards[_index]["subject"] != "":
				host.file_at(inv.boards[_index]["subject"] if id == "subject" else id)
	elif event is InputEventMouseMotion and _held == id:
		if not _moved and event.global_position.distance_to(_from) < 6:
			return
		_moved = true
		_put(node, node.position + node.size / 2 + event.relative)
		_cork.get_children().filter(func(child: Node) -> bool: return child.draw.get_connections().size() > 0).map(func(child: Control) -> void: child.queue_redraw())


func _draw_strings(on: Control, plain: bool) -> void:
	if plain:
		on.draw_rect(Rect2(Vector2.ZERO, on.size), CORK)
		on.draw_rect(Rect2(Vector2.ZERO, on.size).grow(-2), Look.INK, false, 4)
	for entry: Dictionary in inv.boards[_index]["pins"]:
		var a: Control = _nodes[entry["card"]]
		var b: Control = _nodes[entry["to"]]
		var from := a.position + Vector2(a.size.x / 2, 6)
		var to := b.position + Vector2(b.size.x / 2, b.size.y - 4 if entry["to"] == "subject" else 6.0)
		on.draw_line(from, to, Look.INK, 7, true)
		on.draw_line(from, to, Color(inv.rules["relations"][entry["rel"]]["color"]), 4, true)


# --- Tying a string: what it connects to, then the relationship ---


func _tie() -> void:
	var tying: Dictionary = host._tying
	var id: String = tying["card"]
	var list := Look.column([], 8)
	var back := Look.button("Never mind", func() -> void:
		host._tying = {}
		host.file_at(id), Look.PAPER, 18)
	if not tying.has("to"):
		list.add_child(Look.wrapped(("What does \"%s\" connect to?" % host.title_of(id)).to_upper(), 24, Look.TITLE))
		var ends := ["subject"]
		for entry: Dictionary in inv.boards[_index]["pins"]:
			for end: String in [entry["card"], entry["to"]]:
				if end != id and end not in ends:
					ends.append(end)
		for place: String in inv.places:
			if place not in ends:
				ends.append(place)
		for end: String in ends:
			var card := Look.card(Look.wrapped(_end_name(end) + (" (the subject)" if end == "subject" else ""), 15), func() -> void:
				host._tying["to"] = end
				host.file_at(id), Look.PAPER, 10)
			list.add_child(card)
			if end == "subject":
				Look.focus(card)
	else:
		list.add_child(Look.wrapped(("How does it relate to %s?" % _end_name(tying["to"])).to_upper(), 24, Look.TITLE))
		list.add_child(Look.wrapped("Your choice stands, right or wrong.", 13))
		for rel: String in inv.relations_to(tying["to"]):
			var info: Dictionary = inv.rules["relations"][rel]
			var chip := Look.box(null, Color(info["color"]), 0, 0, 2)
			chip.custom_minimum_size = Vector2(22, 22)
			chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var card := Look.card(Look.row([chip, Look.column([Look.wrapped(info["name"], 14.5), Look.wrapped(info["text"], 12.5)], 0)], 10), func() -> void:
				var to: String = tying["to"]
				host._tying = {}
				host.file_send({"type": "pin", "board": _index, "card": id, "to": to, "rel": rel}, id), Look.PAPER, 8)
			list.add_child(card)
	list.add_child(Look.row([back]))
	add_child(Look.place(Look.scroll(list), 0, 0, AREA.x, AREA.y))
