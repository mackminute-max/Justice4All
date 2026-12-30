extends SceneTree
## Uses the mouse, the keyboard and a finger in an interview.
## godot --headless --path . --script res://tests/case_input.gd

const Slots := preload("res://src/io/slots.gd")
const Look := preload("res://ui/look/look.gd")

var _main: Control
var _failed := 0


func _initialize() -> void:
	_main = load("res://ui/main.tscn").instantiate()
	root.add_child(_main)
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	await process_frame
	await _wait()
	_main.start_case("")
	var host: Control = _main._screen
	host.send_out(["cruz", "price"])
	for command: Dictionary in [{"type": "roles", "roles": {"cruz": "canvass", "price": "search"}}, {"type": "approach", "detective": "cruz", "person": "nora"}]:
		host.send(command)
	host._queue = []
	host.refresh()
	await _wait()
	var inv = host.inv
	var topic: String = host.view["topic"]

	# The mouse: pointing shows the words, and one click says them.
	_move(_action(1))
	await _wait()
	_check(host.screen._verb == "pin", "pointing at an action shows its words")
	var shown: String = inv.line("cruz", "ask", topic, "", "nora")
	var before: int = inv.commands.size()
	_move(_action(0))
	_click(_action(0))
	_click(_action(0))
	await _wait()
	_check(inv.commands.size() == before + 1, "a double click says it once")
	_check(inv.people["nora"]["log"][-1]["said"] == shown, "and says what was shown")

	# A long answer has a way on, and the actions come back after the last of it.
	await _hear_out(host)

	# The keyboard: focus shows the words, and Enter says them.
	before = inv.commands.size()
	_key(KEY_ENTER)
	await _wait()
	_check(inv.commands.size() == before + 1, "Enter says what's in focus: %s" % host.screen._verb)

	await _hear_out(host)

	# A finger: the first tap shows the words and the second says them.
	before = inv.commands.size()
	host.screen._take("t_money")
	await create_timer(0.3).timeout
	_tap(_action(1))
	await create_timer(0.3).timeout
	_check(inv.commands.size() == before and host.screen._verb == "pin", "the first tap only shows the words")
	_tap(_action(1))
	await _wait()
	_check(inv.commands.size() == before + 1, "the second tap says them")

	# What a subject is shows only while it's being pointed at.
	await _hear_out(host)
	host.by_touch = false
	host.screen._build()
	await _wait()
	_check(not is_instance_valid(host.screen._popup), "nothing about the subject shows by itself")
	# The subjects themselves, not the sort button and filters above them.
	var list: ScrollContainer = host.screen.find_children("*", "ScrollContainer", true, false).filter(func(node: Node) -> bool: return node.get_global_rect().has_point(Vector2(1090, 500)))[0]
	var cards: Array = list.find_children("*", "Button", true, false).filter(func(node: Node) -> bool: return list.get_global_rect().has_point(node.get_global_rect().get_center()))
	_move(cards[0].get_global_rect().get_center())
	await _wait()
	_check(is_instance_valid(host.screen._popup), "pointing at a subject says what it is")
	_move(Vector2(700, 60))
	await _wait()
	_check(not is_instance_valid(host.screen._popup), "and it goes away again")

	# Esc stops the game and shows the menu, and Esc starts it again.
	before = inv.commands.size()
	_key(KEY_ESCAPE)
	await _wait()
	_check(host._pause != null and host.screen.process_mode == Node.PROCESS_MODE_DISABLED, "Escape pauses the game")
	_key(KEY_SPACE)
	await _wait()
	_check(host.sheet == null, "nothing opens behind the menu")
	Slots.delete_all()
	host.save()
	host._pause._save(0)
	_check(host._pause._word == "Saved in slot 1.", "the game can be saved from the menu")
	_check(Slots.read(0)["kind"] == "case", "into a slot of its own")
	host._pause._save(0)
	_check(not host._pause._ask.is_empty(), "and a full slot is only replaced after asking")
	host._pause._ask = {}
	Slots.delete_all()
	_check(not Slots.any(), "and every save can be deleted")
	host._pause._size(2)
	await _wait()
	_check(Look.text_scale == Look.SIZES[2], "and the text made larger")
	host._pause._size(0)
	_key(KEY_ESCAPE)
	await _wait()
	_check(host._pause == null and host.screen.process_mode == Node.PROCESS_MODE_INHERIT, "Escape goes back to the game")

	# Space opens the notebook or the Case File from anywhere, and never presses a button.
	_key(KEY_SPACE)
	await _wait()
	_check(host.sheet != null and host.sheet.has_meta("file"), "Space opens the notebook")
	_key(KEY_SPACE)
	await _wait()
	_check(host.sheet == null, "and closes it")
	host.note("Really?", "", [{"text": "Yes", "call": func() -> void: _check(false, "Space agreed to something")}])
	await _wait()
	_key(KEY_SPACE)
	await _wait()
	_check(host.has_note(), "Space doesn't answer a question")
	_key(KEY_ESCAPE)
	await _wait()
	_check(not host.has_note() and host._pause == null, "Escape only closes the note")
	host.open_sheet(host.PhotoSheet.new(host, host.close_sheet))
	var photos: Control = host.sheet
	_key(KEY_SPACE)
	await _wait()
	_check(host.sheet != photos and host.sheet.has_meta("file"), "Space opens it over another sheet")
	_key(KEY_SPACE)
	await _wait()
	_check(host.sheet == photos and photos.visible, "which is still there afterward")
	host.close_sheet()
	_check(inv.commands.size() == before and host.screen.visible, "and none of it touches the case")

	# The Case File opens and closes without touching the case.
	before = inv.commands.size()
	host.open_file()
	await _wait()
	_key(KEY_ESCAPE)
	await _wait()
	_check(host.sheet == null and inv.commands.size() == before, "Escape closes the Case File")
	print("%d problems" % _failed)
	quit(1 if _failed > 0 else 0)


func _hear_out(host: Control) -> void:
	for i in 8:
		if host.screen._heard:
			break
		_check(host.screen._buttons.values().all(func(button: Variant) -> bool: return not is_instance_valid(button)), "nothing else can be said before the end of the answer")
		_key(KEY_ENTER)
		await _wait()
	_check(host.screen._heard, "Enter goes through the whole answer")


func _action(index: int) -> Vector2:
	return Vector2(16 + 150 * index + 71, 671)


func _wait() -> void:
	for i in 4:
		await process_frame


func _check(good: bool, what: String) -> void:
	print("%s %s" % ["ok  " if good else "FAIL", what])
	_failed += 0 if good else 1


func _move(to: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = to
	event.global_position = to
	event.relative = Vector2(3, 0)
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _click(at: Vector2) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = at
		event.global_position = at
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _tap(at: Vector2) -> void:
	for down: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.pressed = down
		event.position = at
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
