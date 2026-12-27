extends Control
## Summaries over the screen. Hovering over a link opens one, and links inside it open the next.
## It closes when the pointer leaves, unless it was pinned. Click, tap or Enter opens it pinned. Escape closes the last one.

const Entries := preload("res://ui/inquiry/entries.gd")
const Kit := preload("res://ui/kit.gd")
const LinkText := preload("res://ui/inquiry/link_text.gd")
const Signs := preload("res://ui/inquiry/signs.gd")

const WIDTH := 330
const OPEN_AFTER := 250  # milliseconds, by the clock, so that a slow computer waits no longer
const CLOSE_AFTER := 300

var entries: Entries
var _open: Array[Dictionary] = []  # {id, panel, pinned, touched, at}. The index is the depth.
var _waiting := {}  # {id, depth, source, since}
var _before: Control  # what had the keyboard before a summary took it


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func hover(id: String, depth: int, source: Control) -> void:
	_waiting = {"id": id, "depth": depth, "source": source, "since": Time.get_ticks_msec()}


func unhover(source: Control) -> void:
	if _waiting.get("source") == source:
		_waiting = {}


## Gives any control a summary on hover.
func attach(node: Control, id: String) -> void:
	node.mouse_filter = Control.MOUSE_FILTER_PASS
	node.mouse_entered.connect(func() -> void: hover(id, 0, node))
	node.mouse_exited.connect(func() -> void: unhover(node))
	node.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			pin(id, 0, node.get_global_mouse_position()))


func pin(id: String, depth: int, at: Vector2, keyboard := false) -> void:
	_waiting = {}
	if _open.size() > depth and _open[depth]["id"] == id:
		_open[depth]["pinned"] = true
		_draw_panel(depth)
	else:
		_show(id, depth, at, true)
	if keyboard:
		if depth == 0:
			_before = get_viewport().gui_get_focus_owner()
		_focus_top()


func clear(depth := 0) -> void:
	_waiting = {}
	if _open.size() <= depth:
		return
	var focused := get_viewport().gui_get_focus_owner()
	var inside := focused != null and is_ancestor_of(focused)
	while _open.size() > depth:
		(_open.pop_back()["panel"] as Control).queue_free()
	if not inside:
		return
	if not _open.is_empty():
		_focus_top()
	elif is_instance_valid(_before) and _before.is_inside_tree():
		_before.grab_focus()


func depth_open() -> int:
	return _open.size()


func _show(id: String, depth: int, at: Vector2, pinned: bool) -> void:
	var hovered := _waiting
	clear(depth)
	_waiting = hovered  # it stays open while the pointer is on its link
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Kit.box(Kit.INK, 4, 12, Kit.MUTED))
	panel.custom_minimum_size.x = WIDTH
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	_open.append({"id": id, "panel": panel, "pinned": pinned, "touched": Time.get_ticks_msec(), "at": at})
	_draw_panel(depth)


func _draw_panel(depth: int) -> void:
	var info: Dictionary = entries.summary(_open[depth]["id"])
	var panel: PanelContainer = _open[depth]["panel"]
	for child in panel.get_children():
		panel.remove_child(child)
		child.queue_free()
	var head := Kit.row([], 8)
	if info["kind"] != "":
		head.add_child(Signs.icon(info["kind"], 16))
	head.add_child(Kit.wrapped(info["title"], 17, Kit.WHITE, Kit.BOLD))
	var number: int = entries.number(_open[depth]["id"])
	if number > 0:
		head.add_child(Kit.label(str(number), 17, Kit.GOLD, Kit.BOLD))
	var id: String = _open[depth]["id"]
	if _open[depth]["pinned"]:
		head.add_child(Kit.button("Close", clear.bind(depth), false, 13))
	else:
		head.add_child(Kit.button("Pin", func() -> void: pin(id, depth, Vector2.ZERO), false, 13))
	var body := Kit.column([head], 6)
	for text: String in [info["text"]] + info["rows"]:
		if text != "":
			body.add_child(LinkText.make(self, text, 15, Kit.WHITE, Kit.BODY, id, depth + 1))
	if not info.get("ids", []).is_empty():
		body.add_child(LinkText.items(self, info["ids"], 15, Kit.WHITE, Kit.BODY, depth + 1))
	panel.add_child(body)
	panel.size = Vector2(WIDTH, 0)
	_place.call_deferred(panel, _open[depth]["at"])


func _place(panel: Control, at: Vector2) -> void:
	await get_tree().process_frame
	if not is_instance_valid(panel):
		return
	panel.size = Vector2(WIDTH, 0)
	var spot := at + Vector2(10, 16)
	if spot.y + panel.size.y > size.y - 8:
		spot.y = at.y - panel.size.y - 12
	panel.position = spot.clamp(Vector2(8, 8), (size - panel.size - Vector2(8, 8)).max(Vector2(8, 8)))


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	var mouse := get_global_mouse_position()
	if not _waiting.is_empty():
		if not is_instance_valid(_waiting["source"]):
			_waiting = {}
		else:
			var depth: int = _waiting["depth"]
			var same: bool = _open.size() > depth and _open[depth]["id"] == _waiting["id"]
			var held: bool = _open.size() > depth and _open[depth]["pinned"]
			if now - _waiting["since"] > OPEN_AFTER and not same and not held and depth <= _open.size():
				_show(_waiting["id"], depth, mouse, false)
	# A summary stays while the pointer is on it, on something it opened, or on the link that opened it.
	var wanted := -1
	for depth in _open.size():
		if (_open[depth]["panel"] as Control).get_global_rect().grow(10).has_point(mouse) or _open[depth]["pinned"]:
			wanted = depth
	if not _waiting.is_empty() and _open.size() > _waiting["depth"] and _open[_waiting["depth"]]["id"] == _waiting["id"]:
		wanted = maxi(wanted, _waiting["depth"])
	for depth in range(_open.size() - 1, -1, -1):
		if depth <= wanted:
			_open[depth]["touched"] = now
		elif now - _open[depth]["touched"] > CLOSE_AFTER:
			clear(depth)


func _input(event: InputEvent) -> void:
	if _open.is_empty():
		return
	if event.is_action_pressed("ui_cancel"):
		clear(_open.size() - 1)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		if not _open.any(func(tip: Dictionary) -> bool: return (tip["panel"] as Control).get_global_rect().has_point(event.position)):
			clear()


func _focus_top() -> void:
	var panel: Control = _open.back()["panel"]
	for node in panel.find_children("*", "RichTextLabel", true, false):
		if (node as Control).focus_mode == Control.FOCUS_ALL:
			(node as Control).grab_focus()
			return
	for node in panel.find_children("*", "Button", true, false):
		(node as Control).grab_focus()
		return
