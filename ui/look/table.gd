extends "res://ui/look/stage.gd"
## What both halves of the game share on top of the stage: the paper buttons at the top right, the pause menu, and comic pages.

const ComicPage := preload("res://ui/look/comic_page.gd")
const Options := preload("res://ui/look/options.gd")
const PauseMenu := preload("res://ui/look/pause_menu.gd")
const HelpPage := preload("res://ui/look/help_page.gd")
const SafeSave := preload("res://src/io/safe_save.gd")

const Transition := preload("res://ui/look/transition.gd")
const Tutorials := preload("res://ui/look/tutorials.gd")

signal left
## A save has been put in place, and the game should open that part of itself again.
signal reopen(kind: String)

var _pause: Control
var _had_focus := 0
var _lesson: Control  # the tutorial on top of everything
var _looked_at := 0  # when the screen was last asked what it has to teach


## Opens the Case File. Each half shows its own.
func open_file() -> void:
	pass


## What that is called where the player is now.
func file_name() -> String:
	return "Case File"


## The two paper buttons at the top right of every screen. Gives back how far they reach from the right edge.
func signs(on: Control, main := "", action := Callable(), icon := "done", tip := "") -> float:
	var right := 19.0
	if main != "":
		var big := Look.sign_button(main, icon, action, Look.CORAL, right)
		big.accessibility_name = main
		big.tooltip_text = tip
		on.add_child(big)
		right += big.custom_minimum_size.x + 9
	var file := Look.sign_button(file_name(), "file", open_file, Look.TEAL, right)
	on.add_child(file)
	right += file.custom_minimum_size.x + 9
	return right


# --- The pause menu, and Space for the Case File ---


## Esc closes whatever is on top. With nothing on top, it stops the game and shows the menu.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		if _lesson != null:
			(_lesson.find_children("*", "Button", true, false)[0] as Button).pressed.emit()
			get_viewport().set_input_as_handled()
		elif _pause != null:
			_pause.back()
			get_viewport().set_input_as_handled()
		elif not has_note():
			pause()
			get_viewport().set_input_as_handled()
	if not get_viewport().is_input_handled():
		super(event)


func _input(event: InputEvent) -> void:
	super(event)
	if event is InputEventKey and event.keycode == KEY_SPACE and is_inside_tree() and not get_viewport().is_input_handled() and not get_viewport().gui_get_focus_owner() is LineEdit:
		# Space never presses a button, so nobody agrees to something they meant to look up.
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo and _pause == null and not has_note():
			_look_it_up()


## Opens the Case File over whatever is showing, or closes it if it's already open.
func _look_it_up() -> void:
	if sheet != null and sheet.has_meta("file"):
		sheet.closed.emit()
		return
	keep_sheet()
	open_file()


# --- Tutorials ---


## A screen or a sheet that has something to explain says so in lessons(), as a list of ids. Whatever is new to the player pops up over it.
func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if not Tutorials.on or now - _looked_at < 120 or _pause != null or has_note():
		return
	_looked_at = now
	var top: Control = sheet if sheet != null else screen
	if top != null and top.has_method("lessons"):
		var id := Tutorials.next(top.lessons())
		if id != "":
			_teach(id)


func _teach(id: String) -> void:
	_set_aside()
	_lesson = Control.new()
	_lesson.size = Look.STAGE
	_lesson.mouse_filter = Control.MOUSE_FILTER_STOP
	var dark := ColorRect.new()
	dark.color = Color(Look.INK, 0.45)
	dark.size = Look.STAGE
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lesson.add_child(dark)
	var fine := Look.button("Got it", _learned.bind(id), Look.CORAL, 23)
	var stop := Look.button("Stop these pop-ups", func() -> void:
		Tutorials.turn(false)
		_learned(id), Look.PAPER, 19)
	var page := HelpPage.article(Tutorials.article(id))
	page.add_child(Look.row([fine, stop], 14))
	page.add_child(Look.wrapped("Kept in the pause menu, under Help.", 13))
	var paper := Look.box(page, Look.PAPER, 22, 8)
	paper.custom_minimum_size.x = 620
	var middle := CenterContainer.new()
	middle.size = Look.STAGE
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.add_child(paper)
	_lesson.add_child(middle)
	_center.add_child(_lesson)
	Look.focus(fine)


func _learned(id: String) -> void:
	Tutorials.mark_seen(id)
	_center.remove_child(_lesson)
	_lesson.queue_free()
	_lesson = null
	_take_up()


## Something over the screen is as good as a note: Space and Esc leave what's under it alone.
func has_note() -> bool:
	return _lesson != null or super()


func pause() -> void:
	_pause = PauseMenu.new(self)
	_pause.closed.connect(resume_play)
	_set_aside()
	_center.add_child(_pause)


## Stops whatever is showing, and remembers where the keyboard was.
func _set_aside() -> void:
	for under: Control in [screen, sheet]:
		if under != null:
			under.process_mode = Node.PROCESS_MODE_DISABLED
			under.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	var owner_ := get_viewport().gui_get_focus_owner()
	_had_focus = owner_.get_instance_id() if owner_ != null else 0


func resume_play() -> void:
	if _pause == null:
		return
	_center.remove_child(_pause)
	_pause.queue_free()
	_pause = null
	_take_up()


func _take_up() -> void:
	for under: Control in [screen, sheet]:
		if under != null:
			under.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	(sheet if sheet != null else screen).process_mode = Node.PROCESS_MODE_INHERIT
	var was := instance_from_id(_had_focus) as Control if _had_focus != 0 else null
	if was != null and was.is_visible_in_tree():
		Look.focus(was)


func text_size(step: int) -> void:
	Options.text_size(step)
	theme = Look.theme()
	for under: Control in [screen, sheet]:
		if under != null and under.has_method("_build"):
			under._build()


## Before a case begins there's nothing to keep.
func can_save() -> bool:
	return false


func save() -> bool:
	return false


## {kind, data, label} of the game as it stands, for a save the player makes.
func snapshot() -> Dictionary:
	return {}


## A comic page as a whole screen. "after" runs when it ends or is skipped.
func play(pages: Array, last: String, after: Callable) -> void:
	var page := ComicPage.new(pages, last)
	page.finished.connect(after)
	show_screen(page)


## A picture of the county with the new day and time on it. "after" runs when it's clicked away.
func pass_time(when_: String, below: String, after: Callable) -> void:
	var page := Transition.new(when_, below)
	page.finished.connect(after)
	show_screen(page)


## A comic page over the screen, to look at again.
func replay(pages: Array, last: String, after := close_sheet) -> void:
	var page := ComicPage.new(pages, last)
	page.finished.connect(after)
	open_sheet(page)
