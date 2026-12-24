extends SceneTree
## Plays the investigation test by pressing random buttons on its real screens, and saves and resumes on the way.
## godot --headless --path . --script res://tests/investigation_walk.gd -- 0 11
## Fails if a screen has no way forward, if a count or a score shows, or if a case never ends. Script errors appear in the output.

const LIMIT := 1500

var _main: Control
var _dice := RandomNumberGenerator.new()
var _math := RegEx.create_from_string("\\d+ of \\d+|\\d+%|%[sd]|\\{\\w+\\}|<null>")
var _pressed := {}
var _failed := false


func _initialize() -> void:
	_main = load("res://ui/main.tscn").instantiate()
	root.add_child(_main)
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var words := OS.get_cmdline_user_args()
	for i in range(int(words[0]) if words.size() > 0 else 0, (int(words[1]) if words.size() > 1 else 3) + 1):
		_dice.seed = i + 1
		seed(i)
		_pressed = {}
		_main.show_investigation()
		_main._screen.start([["cruz", "price"], ["vega", "bell"], ["price", "vega"], ["cruz", "bell"]][i % 4])
		await _play(i)
	quit(1 if _failed else 0)


func _play(number: int) -> void:
	for step in LIMIT:
		await process_frame
		var host: Control = _main._screen
		_check(host)
		if host.inquiry.phase == "over":
			for tab: String in ["tab:photos", "tab:court", "tab:door"]:
				_buttons(host).filter(func(b: Button) -> bool: return _name(b) == tab)[0].pressed.emit()
				await process_frame
				_check(host)
			print("case %d: %s, after %d presses" % [number, host.inquiry.ending, step])
			return
		if step % 120 == 60:
			_main.show_title()
			_main.show_investigation()
			await process_frame

			_main._screen.resume()
			await process_frame
			if _main._screen.inquiry == null:
				_fail("the save didn't load")
				return
			continue
		var open := _buttons(host).filter(func(b: Button) -> bool: return step > 700 or not _name(b).begins_with("Close"))
		if open.is_empty():
			_fail("nothing to press in %s" % host.inquiry.phase)
			return
		var ranked := open.map(func(b: Button) -> Array: return [_pressed.get(_name(b), 0) + _dice.randf() * 2.0, b])
		ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var chosen: Button = ranked[0][1]
		_pressed[_name(chosen)] = _pressed.get(_name(chosen), 0) + 1
		chosen.pressed.emit()
	_fail("case %d never ended" % number)


func _buttons(host: Control) -> Array:
	var from: Node = host._screen
	if from.get_child(-1) is ColorRect:
		from = from.get_child(-1)
	return from.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.is_visible_in_tree() and not b.disabled)


func _name(b: Button) -> String:
	return b.get_meta("key", b.text)


func _check(host: Control) -> void:
	for kind: String in ["Label", "RichTextLabel", "Button"]:
		for node: Node in host._screen.find_children("*", kind, true, false):
			if _math.search(node.text) != null:
				_fail("on screen: %s" % node.text)
	# Nothing may be wider or taller than the window.
	var page: Control = host._screen.get_child(0) if host._screen.get_child_count() > 0 else null
	if page != null and (page.get_combined_minimum_size().x > 1280 or page.get_combined_minimum_size().y > 720):
		_fail("%s is too big for the window: %s" % [host._screen.get_script().resource_path, page.get_combined_minimum_size()])


func _fail(text: String) -> void:
	_failed = true
	printerr("FAIL " + text)
