extends Control
## The corkboard: a subject at the top center, and whatever the player has tied to it. A string and its label take
## their color from the relationship the player chose. Things can be dragged. A click picks one.

const Art := preload("res://ui/inquiry/art.gd")
const Kit := preload("res://ui/kit.gd")
const Notebook := preload("res://ui/inquiry/notebook.gd")

const CORK := Color("c9975c")
const CARD := Vector2(158, 0)
const SPOTS := [[0.17, 0.42], [0.5, 0.46], [0.83, 0.42], [0.17, 0.62], [0.83, 0.62], [0.5, 0.68], [0.17, 0.82], [0.83, 0.82], [0.5, 0.88], [0.17, 0.22], [0.83, 0.22]]

var _screen: Control
var _game: RefCounted
var _index: int
var _chosen: String
var _on_pick: Callable
var _nodes := {}  # id -> the card on the board
var _held := ""  # what is being dragged
var _from := Vector2.ZERO
var _moved := false


func _init(screen: Control, index: int, chosen: String, on_pick: Callable) -> void:
	_screen = screen
	_game = screen._game
	_index = index
	_chosen = chosen
	_on_pick = on_pick
	clip_contents = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var board: Dictionary = _game.boards[index]
	_add("subject", _subject(board["subject"]))
	for entry: Dictionary in board["pins"]:
		for id: String in [entry["card"], entry["to"]]:
			if not _nodes.has(id):
				_add(id, _card(id))
	resized.connect(_place)


func _ready() -> void:
	await get_tree().process_frame
	if is_inside_tree():
		_place()


func _add(id: String, content: Control) -> void:
	var node := Kit.panel(content, Kit.PAPER, 7)
	(node.get_theme_stylebox("panel") as StyleBoxFlat).set_border_width_all(2)
	(node.get_theme_stylebox("panel") as StyleBoxFlat).border_color = Kit.CORAL if id == _chosen else Kit.INK
	node.custom_minimum_size = CARD
	node.mouse_filter = Control.MOUSE_FILTER_STOP
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	node.gui_input.connect(_on_input.bind(id))
	add_child(node)
	_nodes[id] = node


func _subject(id: String) -> Control:
	var title := "John Doe" if id == "" else str(_game.card(id)["title"])
	var picture := Art.portrait(id if id != "" else "doe", _game.expression(id) if id != "" else "calm", 84, title if id != "" else "? ?")
	picture.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var words := Kit.label(title, 17, Kit.INK, Kit.BOLD)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return Kit.column([picture, words], 4)


func _card(id: String) -> Control:
	var place: bool = _game.data["places"].has(id)
	var title: String = _game.data["places"][id]["short"].capitalize() if place else _game.card(id)["title"]
	var line := []
	if _game.number(id) > 0:
		line.append(Notebook.marker(_game.number(id), 13))
	else:
		line.append(_screen.Signs.icon(_screen._entries.summary(id)["kind"], 14, Kit.INK_SOFT))
	line.append(Kit.wrapped(title, 14, Kit.INK, Kit.BOLD))
	var parts := [Kit.row(line, 5)]
	for entry: Dictionary in _game.boards[_index]["pins"]:
		if entry["card"] == id:
			parts.append(_label(entry["rel"]))
	return Kit.column(parts, 3)


func _label(rel: String) -> Control:
	var color := Color(_game.rules["relations"][rel]["color"])
	var strip := Kit.label(_game.rules["relations"][rel]["name"], 12, Color.BLACK if color.get_luminance() > 0.45 else Color.WHITE, Kit.BOLD)
	strip.add_theme_stylebox_override("normal", Kit.box(color, 2, 3, Kit.INK))
	return strip


func _place() -> void:
	var free := 0
	var at: Dictionary = _game.boards[_index]["at"]
	for id: String in _nodes:
		var node: Control = _nodes[id]
		node.size = node.get_combined_minimum_size()
		var spot := Vector2(0.5, 0.13)
		if at.has(id):
			spot = Vector2(at[id][0], at[id][1])
		elif id != "subject":
			var auto: Array = SPOTS[free % SPOTS.size()]
			spot = Vector2(auto[0], auto[1]) + Vector2(0.03, 0.03) * (free / SPOTS.size())
			free += 1
		_put(node, spot * size)
	queue_redraw()


func _put(node: Control, center: Vector2) -> void:
	node.position = (center - node.size / 2).clamp(Vector2(4, 4), (size - node.size - Vector2(4, 4)).max(Vector2(4, 4)))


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
				var center := (node.position + node.size / 2) / size
				_game.dispatch({"type": "move", "board": _index, "card": id, "at": [snappedf(center.x, 0.001), snappedf(center.y, 0.001)]})
			else:
				_on_pick.call(id)
	elif event is InputEventMouseMotion and _held == id:
		if not _moved and event.global_position.distance_to(_from) < 6:
			return
		_moved = true
		_put(node, node.position + node.size / 2 + event.relative)
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), CORK)
	draw_rect(Rect2(Vector2.ZERO, size), Color("6b4a26"), false, 8)
	for entry: Dictionary in _game.boards[_index]["pins"]:
		var a: Control = _nodes[entry["card"]]
		var b: Control = _nodes[entry["to"]]
		var from := a.position + Vector2(a.size.x / 2, 6)
		var to := b.position + Vector2(b.size.x / 2, b.size.y - 4 if entry["to"] == "subject" else 6.0)
		draw_line(from, to, Kit.INK, 7, true)
		draw_line(from, to, Color(_game.rules["relations"][entry["rel"]]["color"]), 4, true)
