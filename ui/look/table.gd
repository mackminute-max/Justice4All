extends "res://ui/look/stage.gd"
## What both halves of the game share on top of the stage: the paper buttons at the top right, the pause menu, and comic pages.

const ComicPage := preload("res://ui/look/comic_page.gd")
const Options := preload("res://ui/look/options.gd")
const PauseMenu := preload("res://ui/look/pause_menu.gd")
const SafeSave := preload("res://src/io/safe_save.gd")

signal left
## A save has been put in place, and the game should open that part of itself again.
signal reopen(kind: String)

var _pause: Control
var _had_focus := 0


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
		if _pause != null:
			resume_play()
			get_viewport().set_input_as_handled()
		elif not has_note():
			pause()
			get_viewport().set_input_as_handled()
	if not get_viewport().is_input_handled():
		super(event)


func _input(event: InputEvent) -> void:
	super(event)
	if event is InputEventKey and event.keycode == KEY_SPACE and is_inside_tree() and not get_viewport().is_input_handled():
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


func pause() -> void:
	_pause = PauseMenu.new(self)
	_pause.closed.connect(resume_play)
	for under: Control in [screen, sheet]:
		if under != null:
			under.process_mode = Node.PROCESS_MODE_DISABLED
			under.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	var owner_ := get_viewport().gui_get_focus_owner()
	_had_focus = owner_.get_instance_id() if owner_ != null else 0
	_center.add_child(_pause)


func resume_play() -> void:
	if _pause == null:
		return
	_center.remove_child(_pause)
	_pause.queue_free()
	_pause = null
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


## A comic page over the screen, to look at again.
func replay(pages: Array, last: String, after := close_sheet) -> void:
	var page := ComicPage.new(pages, last)
	page.finished.connect(after)
	open_sheet(page)
