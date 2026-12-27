extends Control
## Keeps everything on a stage of 1280 by 720 in the middle of the window, whatever the window's shape.
## Shows one screen at a time, with at most one sheet over it, and knows if the player is using a finger.

const Look := preload("res://ui/look/look.gd")

signal touched

const DOUBLE_CLICK := 250  # milliseconds

static var by_touch := false

var screen: Control
var sheet: Control
var _kept: Control  # a sheet that waits while the Case File is open over it
var _center: Control
var _note: Control
var _clicked := Vector2.ZERO
var _clicked_at := -DOUBLE_CLICK


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = Look.theme()


func _ready() -> void:
	var edge := ColorRect.new()
	edge.color = Look.INK
	edge.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(edge)
	_center = Control.new()
	_center.size = Look.STAGE
	_center.clip_contents = true
	add_child(_center)
	resized.connect(_middle)
	_middle()


func _middle() -> void:
	_center.position = ((size - Look.STAGE) / 2).floor()


func _input(event: InputEvent) -> void:
	# The second half of a double click would land on whatever the first one put there, so nothing hears it.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var now := Time.get_ticks_msec()
		var again: bool = now - _clicked_at < DOUBLE_CLICK and event.position.distance_to(_clicked) < 12
		_clicked_at = now
		_clicked = event.position
		if again:
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey or event is InputEventJoypadButton:
		_keys(true)
	elif event is InputEventMouseButton or event is InputEventMouseMotion and event.relative != Vector2.ZERO:
		_keys(false)
	# A touch arrives as a mouse press first, and that press is what the buttons see.
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION and event.pressed:
		by_touch = true
		touched.emit()
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and event.relative != Vector2.ZERO or event is InputEventKey:
		by_touch = false


## What the keyboard is on goes dark only while the keyboard is in use.
func _keys(on: bool) -> void:
	if Look.PaperBox.by_keys == on:
		return
	Look.PaperBox.by_keys = on
	var owner_ := get_viewport().gui_get_focus_owner()
	if owner_ != null:
		owner_.queue_redraw()


func show_screen(next: Control) -> void:
	while sheet != null:
		close_sheet()
	close_note()
	if screen != null:
		_center.remove_child(screen)
		screen.queue_free()
	screen = next
	screen.size = Look.STAGE
	_center.add_child(screen)


func open_sheet(next: Control) -> void:
	var under := _kept
	_kept = null
	close_sheet()
	_kept = under
	sheet = next
	sheet.size = Look.STAGE
	_center.add_child(sheet)
	# Nothing under a sheet can be reached with the keyboard.
	screen.process_mode = Node.PROCESS_MODE_DISABLED
	screen.visible = false


## Puts the open sheet aside, so the next one goes over it and gives it back.
func keep_sheet() -> void:
	if sheet == null:
		return
	_kept = sheet
	sheet = null
	_kept.visible = false
	_kept.process_mode = Node.PROCESS_MODE_DISABLED


func close_sheet() -> void:
	close_note()
	if sheet != null:
		_center.remove_child(sheet)
		sheet.queue_free()
		sheet = null
	if _kept != null:
		sheet = _kept
		_kept = null
		sheet.visible = true
		sheet.process_mode = Node.PROCESS_MODE_INHERIT
		if sheet.has_method("_build"):
			sheet._build()
		return
	if screen != null:
		screen.process_mode = Node.PROCESS_MODE_INHERIT
		screen.visible = true


## A small paper note that explains something, or asks one question. Any click outside closes it.
## `aloud` is for words somebody is saying, which get the comic lettering wherever they're in quotes.
func note(title: String, text: String, choices: Array = [], aloud := false) -> void:
	close_note()
	_note = Control.new()
	_note.size = Look.STAGE
	_note.gui_input.connect(func(event: InputEvent) -> void:
		# The wheel is a mouse button too, and scrolling isn't a click.
		if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			close_note())
	_center.add_child(_note)
	var body := Look.column([Look.wrapped(title.to_upper(), 28, Look.TITLE)], 12)
	if text != "":
		body.add_child(Look.Speech.lines(text) if aloud else Look.wrapped(text, 16))
	var foot := HFlowContainer.new()
	foot.add_theme_constant_override("h_separation", 12)
	foot.add_theme_constant_override("v_separation", 12)
	for choice: Dictionary in choices:
		foot.add_child(Look.button(choice["text"], func() -> void:
			close_note()
			choice["call"].call(), choice.get("fill", Look.CORAL), 21))
	foot.add_child(Look.button("Close" if choices.is_empty() else "Back", close_note, Look.PAPER, 21))
	body.add_child(foot)
	var paper := Look.box(body, Look.PAPER, 22)
	paper.custom_minimum_size.x = 600
	paper.mouse_filter = Control.MOUSE_FILTER_STOP
	var middle := CenterContainer.new()
	middle.size = Look.STAGE
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.add_child(paper)
	_note.add_child(middle)
	for under: Control in [screen, sheet]:
		if under != null:
			under.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	Look.focus((foot.get_child(0) as Button))


func close_note() -> void:
	if _note != null:
		_note.queue_free()
		_note = null
		for under: Control in [screen, sheet]:
			if under != null:
				under.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED


func has_note() -> bool:
	return _note != null


func _unhandled_input(event: InputEvent) -> void:
	if _note != null and event.is_action_pressed("ui_cancel"):
		close_note()
		get_viewport().set_input_as_handled()
