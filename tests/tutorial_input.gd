extends SceneTree
## Meets the tutorials and uses the help pages with the mouse and the keyboard, as somebody new to the game would.
## godot --headless --path . --script res://tests/tutorial_input.gd
## Add a folder after "--" to save pictures there (needs a window), and a text size from 0 to 2.

const Look := preload("res://ui/look/look.gd")
const Options := preload("res://ui/look/options.gd")
const Tutorials := preload("res://ui/look/tutorials.gd")

var _main: Control
var _failed := 0
var _shots := ""


func _initialize() -> void:
	var words := OS.get_cmdline_user_args()
	_shots = words[0] if words.size() > 0 else ""
	_main = load("res://ui/main.tscn").instantiate()
	root.add_child(_main)
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	if OS.get_cmdline_user_args().size() > 1:
		Look.text_scale = Look.SIZES[int(OS.get_cmdline_user_args()[1])]
	var before := [Tutorials.on, Tutorials.seen, Tutorials.bookmarks]
	_main.start_case("")
	await _wait(0.3)
	var host: Control = _main._screen
	host.show_screen(host.ReportScreen.new(host))
	await _wait(0.3)
	_check(host._lesson == null, "a script that drives the game gets no pop-ups unless it asks")
	Tutorials.seen = []
	Tutorials.bookmarks = []
	Tutorials.on = true
	await _wait(0.4)
	_check(_title(host) == "FINDING YOUR WAY", "the first screen explains the game")
	await _shot("popup_basics")
	_check(root.gui_get_focus_owner() != null and root.gui_get_focus_owner().accessibility_name == "Got it" or _text(root.gui_get_focus_owner()) == "GOT IT", "the keyboard is on the way out of it")
	_key(KEY_SPACE)
	await _wait(0.1)
	_check(host._lesson != null and host.sheet == null, "Space does nothing under it")
	_key(KEY_ENTER)
	await _wait(0.4)
	_check("basics" in Tutorials.seen and _title(host) == "CHOOSING TWO DETECTIVES", "the next one comes after it")
	_key(KEY_ESCAPE)
	await _wait(0.4)
	_check(host._lesson == null and host._pause == null, "Esc closes it, and doesn't open the menu")
	_check(ConfigFile.new() != null and Options.read("tutorials", "seen", []).has("detectives"), "what was seen is kept for the next game")

	# The scene, and then the pause menu with its help pages.
	host.send_out(["cruz", "price"])
	while not host._queue.is_empty():
		host._queue.pop_front()
	host.refresh()
	await _wait(0.4)
	_check(_title(host) == "WHO DOES WHAT", "the scene starts with the roles")
	_click(_button(host._lesson, "GOT IT"))
	await _wait(0.4)
	_check(host._lesson == null, "a click closes it")
	_key(KEY_ESCAPE)
	await _wait(0.2)
	_click(_button(host._pause, "HELP"))
	await _wait(0.3)
	_check(host._pause._helping != null, "the pause menu has help")
	await _shot("help_topics")
	var help: Control = host._pause._helping
	_click(help._find)
	for letter: String in "rush test":
		_type(letter)
	await _wait(0.2)
	_check(help._find.text == "rush test", "Space can be typed in the search box: \"%s\"" % help._find.text)
	_key(KEY_ENTER)
	await _wait(0.2)
	_check(help._open == "rush", "Enter opens the first one found")
	await _shot("help_search")
	_click(_button(help, "BOOKMARK"))
	await _wait(0.2)
	_check(Tutorials.bookmarks == ["rush"], "it's bookmarked")
	_click(help.tabs_()[2])
	await _wait(0.2)
	_check(help._rows.keys() == ["rush"], "and listed there")
	_click(help.tabs_()[1])
	await _wait(0.2)
	_check(help._rows.size() > 60, "the index has all of them")
	await _shot("help_index")
	_click(_button(help, "OFF"))
	await _wait(0.2)
	_check(not Tutorials.on, "the pop-ups can be turned off")
	_key(KEY_ESCAPE)
	await _wait(0.2)
	_check(host._pause != null and host._pause._helping == null, "Esc goes back to the menu")
	_key(KEY_ESCAPE)
	await _wait(0.4)
	_check(host._pause == null and host._lesson == null, "and then to the game, with no more pop-ups")
	host.send({"type": "roles", "roles": {"cruz": "canvass", "price": "search"}})
	await _wait(0.4)
	_check(host._lesson == null, "not even on something new")
	if _shots != "":
		await _pictures(host)
	Tutorials.on = before[0]
	Tutorials.seen = before[1]
	Tutorials.bookmarks = before[2]
	Tutorials._keep()
	quit(1 if _failed > 0 else 0)


## Every pop-up, to look at.
func _pictures(host: Control) -> void:
	for one: Dictionary in Tutorials.all():
		if one["group"] == Tutorials.GLOSSARY:
			continue
		host._teach(one["id"])
		await _wait(0.1)
		var paper: Control = host._lesson.get_child(1).get_child(0)
		_check(paper.size.y <= 700, "%s fits: %d tall" % [one["id"], paper.size.y])
		if one["id"] in ["lab", "appearance", "arrest", "stand"]:
			await _shot("popup_" + one["id"])
		host._learned(one["id"])
		await process_frame


func _title(host: Control) -> String:
	if host._lesson == null:
		return ""
	for label: Node in host._lesson.find_children("*", "Label", true, false):
		if (label as Label).text == (label as Label).text.to_upper():
			return (label as Label).text
	return ""


func _text(button: Control) -> String:
	if button is Button and (button as Button).text != "":
		return (button as Button).text.to_upper()
	for label: Node in button.find_children("*", "Label", true, false) if button != null else []:
		return (label as Label).text.to_upper()
	return ""


func _button(under: Node, words: String) -> Control:
	for node: Node in under.find_children("*", "Button", true, false):
		if _text(node) == words:
			return node
	_check(false, "there's a button called %s" % words)
	return under as Control


func _shot(name_: String) -> void:
	if _shots != "":
		await _wait(0.2)
		root.get_texture().get_image().save_png("%s/%s.png" % [_shots, name_])


func _click(on: Control) -> void:
	# Somewhere else first, so that two clicks are never a double click.
	var at := on.get_global_rect().get_center()
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = at
		event.global_position = at
		_send(event)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		_send(event)


func _type(letter: String) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_SPACE if letter == " " else OS.find_keycode_from_string(letter.to_upper())
	event.unicode = letter.unicode_at(0)
	event.pressed = true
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
