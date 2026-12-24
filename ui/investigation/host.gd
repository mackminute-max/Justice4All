extends Control
## Owns one playthrough of the investigation test: its save, its summaries and which screen is showing.
## The screens build on ui/inquiry/screen.gd, which looks for "inquiry", "tips" and "seen" here.

const Catalog := preload("res://src/io/catalog.gd")
const DeskScreen := preload("res://ui/investigation/desk_screen.gd")
const EndScreen := preload("res://ui/investigation/end_screen.gd")
const Entries := preload("res://ui/investigation/entries.gd")
const FieldScreen := preload("res://ui/investigation/field_screen.gd")
const Investigation := preload("res://src/investigation/investigation.gd")
const StartScreen := preload("res://ui/investigation/start_screen.gd")
const Tips := preload("res://ui/inquiry/tips.gd")

const SAVE_PATH := "user://investigation_test.json"

var inquiry: Investigation
var seen := {}  # Case File pages the player has opened
var view := {}  # what the player has open, kept between screens
var tips: Tips
var _main: Control
var _screen: Control


func _init(main: Control) -> void:
	_main = main


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	tips = Tips.new()
	add_child(tips)
	show_start()


func show_start() -> void:
	inquiry = null
	_show(StartScreen.new(self))


func leave() -> void:
	_main.show_title()


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func start(detectives: Array) -> void:
	_open(Investigation.new({"case": "starlite", "detectives": detectives, "seed": randi() % 100000}))
	_save()


func resume() -> void:
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	var game: Investigation = Investigation.restore(Catalog.integers(saved)) if saved is Dictionary else null
	if game == null:
		DirAccess.remove_absolute(SAVE_PATH)
		show_start()
		return
	_open(game)
	for id: String in game.topics():
		seen[id] = true
	view["news"] = game.block


func _open(game: Investigation) -> void:
	inquiry = game
	seen = {}
	view = {}
	for id: String in game.data["start"]:
		seen[id] = true
	tips.entries = Entries.new(game)
	refresh()


## Sends a command, saves, and moves to another screen if the phase changed. Returns false if the rules refused it.
func send(command: Dictionary) -> bool:
	var before := [inquiry.phase, inquiry.block]
	var error := inquiry.dispatch(command)
	if error != "":
		push_warning(error)
		return false
	_save()
	if [inquiry.phase, inquiry.block] != before:
		refresh()
	else:
		_screen._build()
	return true


func refresh() -> void:
	match inquiry.phase:
		"briefing", "scene", "talk":
			_show(FieldScreen.new(self))
		"desk":
			_show(DeskScreen.new(self))
		"over":
			_show(EndScreen.new(self))


func _save() -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(inquiry.to_save()))


func _show(screen: Control) -> void:
	tips.clear()
	if _screen != null:
		remove_child(_screen)
		_screen.queue_free()
	_screen = screen
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_screen)
	move_child(tips, -1)
