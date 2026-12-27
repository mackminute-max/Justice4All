extends SceneTree
## Plays trials after the Starlite investigation by pressing random buttons on the real screens, and saves and resumes on the way.
## godot --headless --path . --script res://tests/starlite_trial_walk.gd -- 0 11
## Every other trial is played to the end of the State's case first, because random questions rarely prove anything.
## Fails if a screen has no way forward, if a count or a score shows, if a page doesn't fit, or if a trial never ends.
## Script errors appear in the output. It uses the game's own save file, so never run two walks at once.

const Catalog := preload("res://src/io/catalog.gd")
const Investigation := preload("res://src/investigation/investigation.gd")
const Player := preload("res://tools/trial_player.gd")
const Trial := preload("res://src/trial/trial.gd")

const LIMIT := 1500

var _main: Control
var _dice := RandomNumberGenerator.new()
var _math := RegEx.create_from_string("\\d+ of \\d+|\\d+%|%[sd]|\\{\\w+\\}|<null>")
var _pressed := {}
var _failed := false
var _seen := {}


func _initialize() -> void:
	_main = load("res://ui/main.tscn").instantiate()
	root.add_child(_main)
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var words := OS.get_cmdline_user_args()
	for i in range(int(words[0]) if words.size() > 0 else 0, (int(words[1]) if words.size() > 1 else 5) + 1):
		_dice.seed = i + 1
		_pressed = {}
		_main.show_investigation()
		seed(i)
		if i % 2 == 0:
			_main._screen.skip_to_trial()
		else:
			_main._screen._open_trial(_halfway(i))
		await _play(i)
	print("stages seen: %s" % ", ".join(_seen.keys()))
	quit(1 if _failed else 0)


func _halfway(number: int) -> Trial:
	var ready: Array = Catalog.load_json("res://data/trial/starlite_ready.json")
	var investigation: Dictionary = ready[(number / 2) % ready.size()]
	var played := Player.new(Trial.new(Investigation.restore(investigation)), ["careful", "bully", "hide", "overclaim"][(number / 2) % 4]).play()
	var steps := []
	for command: Dictionary in played.commands:
		if command["type"] == "go_on":
			break
		steps.append(command)
	return Trial.restore({"investigation": investigation, "commands": steps})


func _play(number: int) -> void:
	for step in LIMIT:
		await process_frame
		var host: Control = _main._screen
		_check(host)
		_seen[host.trial.stage] = true
		if host.trial.stage == "over":
			for tab: String in ["tab:links", "tab:photos", "tab:door"]:
				_buttons(host).filter(func(b: Button) -> bool: return _name(b) == tab)[0].pressed.emit()
				await process_frame
				_check(host)
			print("trial %d: %s, after %d presses" % [number, host.trial.outcome, step])
			return
		if step % 90 == 45:
			var before: String = str(host.trial.record()) + host.trial.stage + str(host.trial.log)
			_main.show_title()
			_main.show_investigation()
			await process_frame
			_main._screen.resume()
			await process_frame
			if _main._screen.trial == null or str(_main._screen.trial.record()) + _main._screen.trial.stage + str(_main._screen.trial.log) != before:
				_fail("the save didn't load as it was")
				return
			continue
		var open := _buttons(host).filter(func(b: Button) -> bool: return not _too_soon(_name(b), host.trial, number, step))
		if open.is_empty():
			_fail("nothing to press in %s" % host.trial.stage)
			return
		var ranked := open.map(func(b: Button) -> Array: return [_pressed.get(_name(b), 0) + _dice.randf() * 2.0, b])
		ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var chosen: Button = ranked[0][1]
		_pressed[_name(chosen)] = _pressed.get(_name(chosen), 0) + 1
		chosen.pressed.emit()
	_fail("trial %d never ended" % number)


## Random presses would end most cases before anybody testified.
func _too_soon(label: String, trial: RefCounted, number: int, step: int) -> bool:
	if label.begins_with("Drop") or label == "Don't file":
		return number % 5 != 4 or trial.stage != "hung"
	if label.begins_with("Offer ") and trial.stage == "prep":
		return number % 5 != 3
	return label.begins_with("Rest ") and trial.called.size() < 4 and step < 900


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
		_fail("%s is too big for the window at %s: %s" % [host._screen.get_script().resource_path, host.trial.stage, page.get_combined_minimum_size()])


func _fail(text: String) -> void:
	_failed = true
	printerr("FAIL " + text)
