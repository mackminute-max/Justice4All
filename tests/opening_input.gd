extends SceneTree
## Plays from the title to the first scene with a mouse, a finger and the keyboard, one text size each, then opens the save and starts over.
## godot --headless --path . --script res://tests/opening_input.gd

const Look := preload("res://ui/look/look.gd")

var _main: Control
var _failed := 0


func _initialize() -> void:
	_main = load("res://ui/main.tscn").instantiate()
	root.add_child(_main)
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	await _wait()
	for i in 3:
		var how: String = ["mouse", "finger", "keyboard"][i]
		Look.text_scale = Look.SIZES[i]
		_main.show_title()
		await _wait()
		_check(_find("New Game") == null, "the menu isn't on the title screen")
		await _use("Main menu", how)
		await _use("New Game", how)
		if _main._screen.has_method("has_note") and _main._screen.has_note():
			await _use("New Game", how)  # yes, start over
		_check(_main._screen.screen._shown == 1, "a page starts with one panel")
		if i == 0:
			await create_timer(2.1).timeout
			_check(_main._screen.screen._shown == 2, "and the next one comes by itself")
		var presses := 0
		while _find("That night") == null and presses < 60:
			await _use("Next", how)
			presses += 1
		_check(presses == 9, "one press fills a page and one turns it, five times, by %s: %d" % [how, presses])
		await _use("That night", how)
		await _use("Skip", how)
		_check(_where().ends_with("report_screen.gd"), "the report follows the crime by %s" % how)
		await _use("Send them out", how)
		_check(_main._screen.inv == null and _main._screen.has_note(), "nobody goes until two are picked, by %s" % how)
		_main._screen.close_note()
		await _wait()
		for name_: String in ["Martin Price", "Elena Cruz", "Elena Cruz, going", "Jo Bell", "Luis Vega"]:
			await _use(name_, how)
		_check(_main._screen.screen._picked == ["bell", "vega"], "taken off by a second press, and replaced by a third pick, by %s: %s" % [how, _main._screen.screen._picked])
		await _use("Send them out", how)
		_check(_main._screen.inv != null and _main._screen.inv.setup["detectives"] == ["bell", "vega"], "the two who were picked are sent out by %s" % how)
		if _where().ends_with("squad_screen.gd"):
			await _use("Skip" if _find("Skip") != null else "Proceed", how)
		await _use("Skip", how)
		_check(_where().ends_with("scene_screen.gd"), "and arrive by %s" % how)
	var before := JSON.stringify(_main._screen.inv.to_save())
	_main.show_title()
	await _wait()
	var key := InputEventKey.new()
	key.keycode = KEY_K
	key.physical_keycode = KEY_K
	key.pressed = true
	Input.parse_input_event(key)
	await _wait()
	await _use("Continue", "mouse")
	_check(_main._screen.inv != null and JSON.stringify(_main._screen.inv.to_save()) == before, "Continue opens the same case")
	print("%d problems" % _failed)
	quit(1 if _failed > 0 else 0)


func _where() -> String:
	return _main._screen.screen.get_script().resource_path


## The topmost button with these words on it.
func _find(words: String) -> Button:
	var found: Button = null
	for button: Button in _main._screen.find_children("*", "Button", true, false):
		if not button.is_visible_in_tree() or button.disabled or button.get_focus_mode_with_override() == Control.FOCUS_NONE:
			continue
		var labels: Array = button.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text.to_lower())
		if button.text.to_lower() == words.to_lower() or button.accessibility_name == words or words.to_lower() in labels:
			found = button
	return found


func _use(words: String, how: String) -> void:
	var button := _find(words)
	_check(button != null, "there is a button for %s by %s" % [words, how])
	if button == null:
		return
	var up := button.get_parent()
	while up != null and up is not ScrollContainer:
		up = up.get_parent()
	if up != null:
		up.ensure_control_visible(button)
		await process_frame
	var at := button.get_global_rect().get_center()
	_check(Rect2(0, 0, 1280, 720).encloses(button.get_global_rect().grow(-2)), "%s is on the screen" % words)
	if how == "keyboard":
		button.grab_focus()
		for down: bool in [true, false]:
			var key := InputEventKey.new()
			key.keycode = KEY_ENTER
			key.physical_keycode = KEY_ENTER
			key.pressed = down
			Input.parse_input_event(key)
	elif how == "finger":
		for down: bool in [true, false]:
			var tap := InputEventScreenTouch.new()
			tap.position = at
			tap.pressed = down
			Input.parse_input_event(tap)
	else:
		for down: bool in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = at
			click.global_position = at
			click.pressed = down
			Input.parse_input_event(click)
	# Two presses in the same spot within a quarter of a second count as a double click.
	await create_timer(0.27 if how != "keyboard" else 0.02).timeout
	await _wait()


func _wait() -> void:
	for i in 3:
		await process_frame


func _check(good: bool, what: String) -> void:
	if not good:
		_failed += 1
		print("FAIL ", what)
