extends SceneTree
## Uses the mouse, the keyboard and a finger in the rebuilt courtroom.
## godot --headless --path . --script res://tests/prosecution_input.gd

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
	_main.start_court(0)
	var host: Control = _main._screen
	await _wait()
	for command: Dictionary in [{"type": "begin", "team": ["cole", "grant"]}, {"type": "openings_done"}, {"type": "call", "witness": "nora", "by": "cole"}]:
		host.send(command)
	await _wait()
	var trial = host.trial

	# The mouse: pointing shows the words, and one click says them.
	var pin := _action(1)
	_move(pin)
	await _wait()
	_check(host.screen._verb == "pin", "pointing at an action shows its words")
	var shown: String = trial.line("ask", "basic")
	var before: int = trial.commands.size()
	_move(_action(0))
	_click(_action(0))
	_click(_action(0))
	await _wait()
	_check(trial.commands.size() == before + 1, "a double click says it once")
	_check(trial.log[0]["said"] == shown, "and says what was shown")

	# A long answer has a way on, and the actions come back after the last of it.
	await _hear_out(host)

	# The keyboard: focus shows the words, and Enter says them.
	before = trial.commands.size()
	_key(KEY_ENTER)
	await _wait()
	_check(trial.commands.size() == before + 1, "Enter says what's in focus: %s" % host.screen._verb)

	await _hear_out(host)

	# A finger: the first tap shows the words and the second says them.
	before = trial.commands.size()
	host.screen._take_subject(trial.subjects("nora")[1])
	await create_timer(0.3).timeout
	_tap(_action(1))
	await create_timer(0.3).timeout
	_check(trial.commands.size() == before and host.screen._verb == "pin", "the first tap only shows the words")
	_tap(_action(1))
	await _wait()
	_check(trial.commands.size() == before + 1, "the second tap says them")

	# The Case File opens and closes without touching the trial.
	before = trial.commands.size()
	host.open_file()
	await _wait()
	_key(KEY_ESCAPE)
	await _wait()
	_check(host.sheet == null and trial.commands.size() == before, "Escape closes the Case File")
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
	return Vector2(16 + 226 * index + 107, 671)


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
