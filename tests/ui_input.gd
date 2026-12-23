extends SceneTree
## Uses the mouse, the keyboard and a finger on the real screens: summaries, and summaries inside them.
## godot --headless --path . --script res://tests/ui_input.gd

var _main: Control
var _failed := 0


func _initialize() -> void:
	_main = load("res://ui/main.tscn").instantiate()
	root.add_child(_main)
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	_main.start_inquiry({"case": "blue_marlin", "detectives": ["cruz", "price"], "panel": 1})
	for command: Dictionary in [{"type": "visit", "detective": "cruz", "place": "p_lobby"}, {"type": "ask", "person": "rosa", "card": "t_robber"}]:
		_main.inquiry.dispatch(command)
	_main.refresh_inquiry(true)
	await _wait(0.1)

	# The mouse: hover opens, leaving closes, and a click pins.
	var link := await _link_place()
	_move(link)
	await _wait(0.5)
	_check(_main.tips.depth_open() == 1, "hovering over a link opens a summary")
	await _wait(1.0)
	_check(_main.tips.depth_open() == 1, "it stays while the pointer is on the link")
	_move(Vector2(5, 700))
	await _wait(0.8)
	_check(_main.tips.depth_open() == 0, "it closes when the pointer leaves")
	_click(link)
	await _wait(0.2)
	_move(Vector2(5, 700))
	await _wait(0.8)
	_check(_main.tips.depth_open() == 1, "a click pins it")
	var inner := await _link_place(_main.tips)
	_move(inner)
	await _wait(0.5)
	_check(_main.tips.depth_open() == 2, "a link inside a summary opens the next one")
	_key(KEY_ESCAPE)
	await _wait(0.1)
	_check(_main.tips.depth_open() == 1, "Escape closes the last one")
	_click(Vector2(5, 700))
	await _wait(0.1)
	_check(_main.tips.depth_open() == 0, "a click elsewhere closes them all")

	# A finger.
	_tap(link)
	await _wait(0.2)
	_check(_main.tips.depth_open() == 1, "a tap opens a summary")
	_main.tips.clear()

	# The keyboard: Tab reaches the picture and the text, Enter opens, Escape comes back.
	var text: RichTextLabel = _links(_main._screen)[0]
	text.grab_focus()
	_key(KEY_RIGHT)
	_key(KEY_LEFT)
	_key(KEY_ENTER)
	await _wait(0.1)
	_check(_main.tips.depth_open() == 1, "Enter opens a summary")
	_check(_main.tips.is_ancestor_of(root.gui_get_focus_owner()), "the keyboard moves into the summary")
	_key(KEY_ENTER)
	await _wait(0.1)
	_check(_main.tips.depth_open() == 2, "Enter opens the next one")
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	await _wait(0.1)
	_check(_main.tips.depth_open() == 0 and root.gui_get_focus_owner() == text, "Escape goes back to the text")

	quit(1 if _failed > 0 else 0)


func _links(from: Node) -> Array:
	return from.find_children("*", "RichTextLabel", true, false).filter(func(text: Node) -> bool: return not text._ids.is_empty())


## Finds a point on a link by moving the mouse over the text.
func _link_place(from: Node = _main._screen) -> Vector2:
	var text: RichTextLabel = _links(from)[0]
	var hit := [false]
	var found := func(_id: Variant) -> void: hit[0] = true
	text.meta_hover_started.connect(found)
	var area := text.get_global_rect()
	for y in range(8, int(area.size.y), 8):
		for x in range(4, int(area.size.x), 12):
			_move(area.position + Vector2(x, y))
			await process_frame
			if hit[0]:
				_move(Vector2(5, 700))
				await _wait(0.05)
				text.meta_hover_started.disconnect(found)
				return area.position + Vector2(x + 6, y)
	_check(false, "found a link on screen")
	return Vector2.ZERO


func _move(to: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = to
	event.global_position = to
	_send(event)


func _click(at: Vector2) -> void:
	_move(at)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = at
		event.global_position = at
		_send(event)


## A phone or tablet sends the touch as a mouse press too.
func _tap(at: Vector2) -> void:
	for down: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.pressed = down
		event.position = at
		_send(event)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		_send(event)


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _check(condition: bool, what: String) -> void:
	print("%s %s" % ["ok  " if condition else "FAIL", what])
	if not condition:
		_failed += 1
