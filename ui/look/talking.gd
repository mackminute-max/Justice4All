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
var _page := -1  # which page of the talk is showing, or -1 for the start of the latest answer
var _heard := true  # the player has seen all of the latest answer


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


## On the telephone there's nobody to look at, only the phone with its receiver up.
func _speaker(art: String, expression: String, name_: String) -> void:
	var phone := Look.texture("res://art/interface/telephone-in-use.png") if art == "telephone" else null
	if phone != null:
		# A black telephone needs something pale behind it.
		add_child(Look.place(Look.box(Look.drawing(phone, Vector2(220, 332)), Look.TEAL, 10, 4), 290, 84, 240, 352))
	else:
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


## A new answer is about to be shown, from its beginning.
func _hear() -> void:
	_page = -1
	_heard = false


## Shows one page of what was said, with a way on to the rest and a way back. Nothing here scrolls.
## Each answer is a list of balloons and papers. True once the player has seen all of the last one.
func _talk(answers: Array, area: Rect2) -> bool:
	const FOOT := 48.0
	var pages: Array = Look.Speech.pages(answers, area.size.y)
	if pages.size() > 1:
		pages = Look.Speech.pages(answers, area.size.y - FOOT)
	var last: Array = Look.Speech.pages([answers.back()], area.size.y - (FOOT if pages.size() > 1 else 0.0)) if not answers.is_empty() else []
	if _page < 0 or _page >= pages.size():
		_page = maxi(0, pages.size() - last.size())
	_heard = _heard or _page >= pages.size() - 1
	for i in pages.size():
		if i != _page:
			for piece: Control in pages[i]:
				piece.free()
	if pages.is_empty():
		return true
	add_child(Look.place(Look.column(pages[_page], int(Look.Speech.GAP)), area.position.x, area.position.y, area.size.x))
	var y := area.end.y - 40
	if _page > 0:
		add_child(Look.place(Look.button("Earlier", _turn.bind(-1), Look.PAPER, 18 / Look.text_scale), area.position.x + 22, y, 120, 38))
	if _page < pages.size() - 1:
		var on := Look.button("Next", _turn.bind(1), Look.CORAL, 20 / Look.text_scale)
		add_child(Look.place(on, area.end.x - 142, y, 120, 38))
		if not _heard:
			_focus = on
	return _heard


func _turn(by: int) -> void:
	_page = maxi(0, _page + by)
	_build()


## Each screen draws itself its own way.
func _build() -> void:
	pass


## What is about to be said, or a word to the player, which stays typed.
func _say_caption(who: String, words: String, below := "", tall := 128.0, aloud := false) -> void:
	if _caption != null and is_instance_valid(_caption) and _caption.get_parent() == self:
		remove_child(_caption)
		_caption.queue_free()
	var inside := Control.new()
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var text := Look.fitted(words, Look.Speech.LETTERS if aloud else 18.0, Vector2(860, tall - 54 if who != "" else tall - 32), Look.LETTERER if aloud else Look.TYPED)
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
