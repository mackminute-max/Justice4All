extends SceneTree
## Plays the office stages with nothing but clicks, once to a plea and once to the first witness, at every text size, and then does part of it with the keyboard.
## godot --headless --path . --script res://tests/pretrial_input.gd

const Look := preload("res://ui/look/look.gd")

var _main: Control
var _scenes := 0
var _failed := 0
var _pictures := []  # the times on the pictures of Miami that were clicked away


func _initialize() -> void:
	_main = load("res://ui/main.tscn").instantiate()
	root.add_child(_main)
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	await process_frame
	for size: float in Look.SIZES:
		Look.text_scale = size
		await _begin(1)
		await _press(["The defense", "Send the file", "Back to work", "Plea talks"])
		for offer: Array in [["Armed robbery", "No recommendation"], ["Robbery", "The low end"]]:
			await _press(offer + ["Make the offer", "Plea talks"])
		_check(_trial().pre.talks.size() == 2, "two offers were made at size %s" % size)
		if _trial().pre.agreed.is_empty():
			await _press(["Grand theft", "The middle", "Make the offer", "Plea talks"])
		await _press(["Take it to the judge"])
		for i in 8:
			if _trial().stage == "plea":
				_key(KEY_ENTER)
				await _wait()
		_check(_trial().outcome == "plea" and _trial().stage == "over", "a plea ends the case at size %s" % size)

		_pictures = []
		await _begin(5)
		await _press(["The State's story", "He came from the back hall", "Nora Pell"] if _find_card("He came from the back hall") else ["The State's story", "Add something", "He came from the back hall", "Put it here", "Nora Pell"])
		_check(_trial().order == ["nora"], "Nora Pell is on the list at size %s" % size)
		await _press(["Promise this", "Back to the office", "The defense", "Send the file", "Back to work", "The defense", "Sit in", "Back to work", "Motions", "Write an answer", "Write it", "Back to work"])
		await _press(["Getting ready", "Prepare a witness", "Nora Pell", "Denny's keys", "Go over it", "Back to work"])
		_check(_trial().ready.has("nora") and _trial().pre.half_days() == 0, "both sessions are spent at size %s" % size)
		await _press(["See the judge", "Proceed", "Proceed"])
		_check(_trial().pre.ruled and _trial().stage == "office", "the judge has ruled at size %s" % size)
		if _find("Back to work") != null:
			await _press(["Back to work"])
		await _press(["Go to court", "Proceed"])
		_check(_trial().stage == "selection", "and the jury is called in at size %s" % size)
		_check(_pictures + [_main._screen.screen.when] == ["Wednesday, Afternoon", "Monday, Morning", "Tuesday, Morning"], "with a picture for every session and day: %s" % [_pictures])
		_check(_scenes > 0, "and the prosecutors have talked along the way")
		_scenes = 0

	# The keyboard: whatever is in focus can be opened, and Escape puts it away.
	Look.text_scale = 1.0
	await _begin(3)
	_check(root.gui_get_focus_owner() is Button, "something is in focus in the office")
	_key(KEY_ENTER)
	await _wait()
	_check(_main._screen.view["open"] == "story", "Enter opens it")
	_key(KEY_ESCAPE)
	await _wait()
	_check(_main._screen.view["open"] == "", "Escape goes back")
	print("%d problems" % _failed)
	quit(1 if _failed > 0 else 0)


func _trial() -> RefCounted:
	return _main._screen.trial


## From the title to the office, with the heaviest charge.
func _begin(file: int) -> void:
	_main.start_court(file)
	await _wait()
	_check(_where() == "transition.gd" and _main._screen.screen.when == "Wednesday, Morning", "a picture of Miami comes first")
	_key(KEY_ENTER)
	await _wait()
	_key(KEY_ENTER)
	await _wait()
	_key(KEY_ENTER)
	await _wait()
	await _press(["File this charge", "File it", "Ana Robles", "Paul Grant", "Take the case"])
	_check(_trial().stage == "office" and _trial().charge == "armed", "the charge is filed")


func _where() -> String:
	return _main._screen.screen.get_script().resource_path.get_file()


func _press(names: Array) -> void:
	for name_: String in names:
		await _hear_them_out()
		# A picture of Miami comes before every new session and day. A click anywhere leaves it.
		if _where() == "transition.gd":
			_pictures.append(_main._screen.screen.when)
			await create_timer(0.26).timeout
			_click(Vector2(900, 300))
			await _wait()
		var button := _find(name_)
		if button == null:
			_check(false, "there's a button that says %s in %s" % [name_, _trial().stage])
			return
		var up: Node = button
		while up != null and up is not ScrollContainer:
			up = up.get_parent()
		if up != null:
			(up as ScrollContainer).ensure_control_visible(button)
			await process_frame
		# Two clicks in the same spot in a quarter of a second count as one.
		await create_timer(0.26).timeout
		_click(button.get_global_rect().get_center())
		await _wait()
	await _hear_them_out()


## The prosecutors talk to each other between one stage and the next. Enter turns the page.
func _hear_them_out() -> void:
	while _trial().stage in ["office", "selection"] and _where() == "comic_page.gd":
		_scenes += 1
		_key(KEY_ENTER)
		await _wait()


func _find_card(name_: String) -> bool:
	return _trial().pre.where(_trial().case_file.filter(func(id: String) -> bool: return _trial().card(id)["title"] == name_)[0]) != ""


## The last button drawn that says this, because a note is drawn over everything else.
func _find(name_: String) -> Button:
	var found: Button
	for node: Node in root.find_children("*", "Button", true, false):
		var button: Button = node
		if not button.is_visible_in_tree() or button.disabled or button.get_focus_mode_with_override() == Control.FOCUS_NONE:
			continue
		var says := [button.text.to_lower()] + button.find_children("*", "Label", true, false).map(func(label: Node) -> String: return (label as Label).text.to_lower())
		if name_.to_lower() in says or says[0] == "" and says.size() > 1 and str(says[1]).begins_with(name_.to_lower()):
			found = button if found == null or found.text == "" and button.text != "" or _main._screen.has_note() else found
	return found


func _wait() -> void:
	for i in 4:
		await process_frame


func _check(good: bool, what: String) -> void:
	if not good:
		_failed += 1
	print("%s %s" % ["ok  " if good else "FAIL", what])


func _click(at: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	move.relative = Vector2(3, 0)
	Input.parse_input_event(move)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = at
		event.global_position = at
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
