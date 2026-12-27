extends Control
## What the witness stand and an interview share: the speaker at full height, what they just said, and actions whose exact words show before they're said.
## Pointing at an action or moving to it with the keyboard shows its words, and a click says them. With a finger, the first tap shows the words and the second says them.

const Look := preload("res://ui/look/look.gd")

var host: Control
var _verb := ""  # the action whose words are showing
var _verb_before := ""
var _armed_at := 0
var _tapped := ""  # the action whose words were showing when the finger came down
var _caption: Control
var _focus: Control
var _buttons := {}  # the actions along the bottom


func _init(on: Control) -> void:
	host = on


## Shows the words an action would say. Each screen has its own.
func _arm(_which: String) -> void:
	pass


## Says them.
func _press(_which: String) -> void:
	pass


func _listen() -> void:
	# The finger also moves the pointer onto the action, which shows its words an instant before this. Those don't count as seen yet.
	host.touched.connect(func() -> void: _tapped = _verb_before if Time.get_ticks_msec() - _armed_at < 60 else _verb)


func _now(verb: String) -> void:
	if verb != _verb:
		_verb_before = _verb
		_armed_at = Time.get_ticks_msec()
	_verb = verb
	for other: String in _buttons:
		if is_instance_valid(_buttons[other]) and not _buttons[other].get_meta("hot"):
			Look.dress(_buttons[other], Look.TEAL if other == verb else Look.PAPER)


## True if a finger has only brought up the words so far.
func _only_shown(verb: String) -> bool:
	if not host.by_touch or _tapped == verb:
		return false
	_tapped = verb
	_arm(verb)
	return true


func _speaker(art: String, expression: String, name_: String) -> void:
	add_child(Look.place(Look.portrait(art, expression, name_, Vector2(240, 352)), 290, 84))
	var sign_ := Look.box(Look.title(name_, 25 / Look.text_scale), Look.PAPER, 10, 4)
	add_child(sign_)
	sign_.reset_size()
	sign_.position = Vector2(410 - sign_.get_combined_minimum_size().x / 2, 438)


## One of the actions along the bottom. The one whose words are showing is teal.
func _action(verb: String, icon: String, name_: String, open: bool, hot: bool, points := 25.0) -> Button:
	var button := Look.button("", _press.bind(verb), Look.CORAL if hot else Look.PAPER)
	var inside := Look.row([Look.symbol(icon, points - 1), Look.title(name_, points / Look.text_scale)], 10 if points > 22 else 6)
	inside.alignment = BoxContainer.ALIGNMENT_CENTER
	inside.set_anchors_preset(Control.PRESET_FULL_RECT)
	button.add_child(inside)
	button.accessibility_name = name_
	button.set_meta("hot", hot)
	_buttons[verb] = button
	button.disabled = not open
	if not open:
		inside.modulate = Color(1, 1, 1, 0.45)
	button.mouse_entered.connect(_arm.bind(verb))
	button.focus_entered.connect(_arm.bind(verb))
	return button


## Only spoken words get a balloon. Anything with a gesture in it is told on square paper.
func _spoken(text: String) -> Control:
	if text.count("\"") == 2 and text.begins_with("\"") and text.ends_with("\""):
		var balloon := Look.balloon(text.trim_prefix("\"").trim_suffix("\""), 344, Vector2(-1, 0), 17, 400)
		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 22)
		margin.add_child(balloon)
		return margin
	return Look.box(Look.wrapped(text, 16), Look.PAPER, 14, 4, 3)


func _say_caption(who: String, words: String, below := "", tall := 128.0) -> void:
	if _caption != null and is_instance_valid(_caption) and _caption.get_parent() == self:
		remove_child(_caption)
		_caption.queue_free()
	var inside := Control.new()
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var text := Look.fitted(words, 18, Vector2(860, tall - 54 if who != "" else tall - 32))
	if who != "":
		inside.add_child(Look.place(Look.title(who, 18 / Look.text_scale), 14, 5))
		inside.add_child(Look.place(text, 14, 27))
	else:
		inside.add_child(Look.place(text, 14, 10))
	if below != "":
		inside.add_child(Look.place(Look.fitted(below, 12.5, Vector2(860, 18)), 14, tall - 25))
	_caption = Look.box(null, Look.PAPER, 0)
	_caption.add_child(inside)
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(Look.place(_caption, 16, 500, 892, tall))
