extends SceneTree
## Plays whole cases by pressing random buttons on the real screens, and opens summaries on the way.
## godot --headless --path . --script res://tests/ui_walk.gd -- 1 6
## The numbers are the first and last case to play. Cases take turns to start at the scene, halfway, in court, and at the defense's case.
## Fails if a screen has no way forward, or shows counts such as "2 of 5" or a percentage. Script errors appear in the output.

const SKIP := ["Version 2", "Close the case", "Drop the case", "Don't file", "Offer a plea to robbery", "Offer a plea to grand theft"]
const LAST := ["Send it to the jury", "Case File", "Rest your case", "No more questions", "Your witness", "Send the file to the defense", "Go to trial"]  # ends a part of the trial
const PATIENCE := 500  # presses before it may give up on a case
const LIMIT := 1500

var _main: Control
var _dice := RandomNumberGenerator.new()
var _math := RegEx.create_from_string("\\d+ of \\d+|\\d+%|\\d+ (cards?|questions?|weeks?|shifts?) left|%[sd]")
var _failed := false
var _pressed := {}  # button -> times pressed in this case
var _met := {}  # stage -> times seen


func _initialize() -> void:
	_main = load("res://ui/main.tscn").instantiate()
	root.add_child(_main)
	_play.call_deferred()


func _play() -> void:
	var words := OS.get_cmdline_user_args()
	var first := int(words[0]) if words.size() > 0 else 0
	var last := int(words[1]) if words.size() > 1 else first + 1
	for i in range(first, last + 1):
		_dice.seed = i + 1
		_pressed = {}
		_main.records = []
		var staff := ["cruz", "price"] if i % 2 == 0 else ["vega", "foster"]
		match i % 4:
			0:
				_main.start_inquiry({"case": "blue_marlin", "detectives": staff, "panel": i})
			1:
				_main.start_inquiry({"case": "blue_marlin", "detectives": ["cruz", "price"], "panel": i})
				var solved: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/inquiry/blue_marlin_solved.json"))[_dice.randi() % 3]
				for command: Dictionary in solved.slice(0, _dice.randi_range(8, solved.size() - 1)):
					_main.inquiry.dispatch(command)
				_main.refresh_inquiry(true)
			2:
				seed(i)
				_main.start_in_court()
			3:
				var suite: RefCounted = load("res://tests/test_trial.gd").new()
				var game: RefCounted = suite._trial()
				suite._to_jury(game)
				suite._do(game, [{"type": "open", "promises": ["keys"]}])
				suite._state_case(game)
				suite._do(game, [{"type": "rest"}])
				_main.inquiry = game
				_main.save_inquiry()
				_main.refresh_inquiry(true)
		await _finish_case(i)
	print("Screens met: %s" % _met)
	quit(1 if _failed else 0)


func _finish_case(number: int) -> void:
	for step in LIMIT:
		await process_frame
		var game: RefCounted = _main.inquiry
		var stage: String = game.trial.stage if game.phase == "court" else game.phase
		_met[stage] = _met.get(stage, 0) + 1
		_check_text(stage)
		if step % 40 == 20:
			await _open_summaries()
		if step % 150 == 100:
			# Close the game and come back.
			_main.show_title()
			_main.resume_inquiry()
			await process_frame
			if _main.inquiry == null:
				_fail("the save didn't load at %s" % stage)
				return
		if game.phase == "debrief":
			print("case %d: %s after %d presses" % [number, _main.records[0]["outcome"], step])
			_main.show_records()
			await process_frame
			_press(_buttons()[0])
			await process_frame
			return
		var open := _buttons().filter(func(b: Button) -> bool: return step > PATIENCE or _name(b) not in SKIP)
		if open.is_empty():
			open = _buttons()
		if open.is_empty():
			_fail("nothing to press at %s" % stage)
			return
		_press(_pick(open))
	_fail("case %d never ended" % number)


## Only the sheet on top can be pressed while it is open.
func _buttons() -> Array:
	var from: Node = _main._screen
	var last := from.get_child(-1)
	if last is ColorRect:
		from = last
	return from.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.is_visible_in_tree() and not b.disabled)


## Mostly the buttons pressed least, so that a walk gets everywhere.
func _pick(open: Array) -> Button:
	var least := func(b: Button) -> float: return _pressed.get(_name(b), 0) + _dice.randf() + (3.0 if LAST.any(_name(b).begins_with) else 0.0)
	var ranked := open.map(func(b: Button) -> Array: return [least.call(b), b])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var chosen: Button = ranked[0][1]
	_pressed[_name(chosen)] = _pressed.get(_name(chosen), 0) + 1
	return chosen


func _name(b: Button) -> String:
	var text: String = b.get_meta("key", b.text)
	if text == "":
		# A tile: its content sits beside the button.
		for label: Node in b.get_parent().find_children("*", "Label", true, false):
			text += label.text + "/"
	return text


func _press(b: Button) -> void:
	b.pressed.emit()


func _open_summaries() -> void:
	for text: Node in _main._screen.find_children("*", "RichTextLabel", true, false):
		if is_instance_valid(text) and not text._ids.is_empty():
			for id: String in text._ids:
				_main.tips.pin(id, 0, Vector2(400, 300))
				for inner: Node in _main.tips.find_children("*", "RichTextLabel", true, false):
					if not inner._ids.is_empty():
						_main.tips.pin(inner._ids[0], 1, Vector2(500, 350))
						break
			await process_frame
	_main.tips.clear()


func _check_text(stage: String) -> void:
	for node: Node in _main._screen.find_children("*", "Label", true, false) + _main._screen.find_children("*", "RichTextLabel", true, false) + _main._screen.find_children("*", "Button", true, false):
		if _math.search(node.text) != null:
			_fail("numbers on screen at %s: %s" % [stage, node.text])


func _fail(text: String) -> void:
	_failed = true
	printerr("FAIL " + text)
