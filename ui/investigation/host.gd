extends Control
## Owns one playthrough of the Starlite test, from the report to the verdict: its save, its summaries and which screen is showing.
## The screens build on ui/inquiry/screen.gd, which looks for "inquiry", "tips" and "seen" here.

const Catalog := preload("res://src/io/catalog.gd")
const DeskScreen := preload("res://ui/investigation/desk_screen.gd")
const EndScreen := preload("res://ui/investigation/end_screen.gd")
const Entries := preload("res://ui/investigation/entries.gd")
const FieldScreen := preload("res://ui/investigation/field_screen.gd")
const Investigation := preload("res://src/investigation/investigation.gd")
const StartScreen := preload("res://ui/investigation/start_screen.gd")
const CourtScreen := preload("res://ui/trial/court_screen.gd")
const PrepScreen := preload("res://ui/trial/prep_screen.gd")
const Trial := preload("res://src/trial/trial.gd")
const TrialEndScreen := preload("res://ui/trial/trial_end_screen.gd")
const TrialEntries := preload("res://ui/trial/entries.gd")
const Tips := preload("res://ui/inquiry/tips.gd")

const SAVE_PATH := "user://investigation_test.json"
const READY_PATH := "res://data/trial/starlite_ready.json"

var inquiry: Investigation
var trial: Trial  # null until the case goes to court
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
	trial = null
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
	if saved is Dictionary and saved.has("investigation"):
		var court: Trial = Trial.restore(Catalog.integers(saved))
		if court != null:
			_open_trial(court)
			return
	var game: Investigation = Investigation.restore(Catalog.integers(saved)) if saved is Dictionary and not saved.has("investigation") else null
	if game == null:
		DirAccess.remove_absolute(SAVE_PATH)
		show_start()
		return
	_open(game)
	for id: String in game.topics():
		seen[id] = true
	view["news"] = game.block


## The same case goes on, with whoever was arrested in the dock.
func go_to_court() -> void:
	_open_trial(Trial.new(inquiry))
	_save()


## For testing the trial on its own: opens at the charge, with one of several finished investigations. It doesn't say if the arrest is right.
func skip_to_trial() -> void:
	var ready: Array = Catalog.load_json(READY_PATH)
	_open_trial(Trial.new(Investigation.restore(ready[randi() % ready.size()])))
	_save()


func _open_trial(court: Trial) -> void:
	trial = court
	inquiry = court.inv
	view = {}
	seen = {}
	for id: String in court.case_file:
		seen[id] = true
	tips.entries = TrialEntries.new(court)
	refresh()


func _open(game: Investigation) -> void:
	inquiry = game
	trial = null
	seen = {}
	view = {}
	for id: String in game.data["start"]:
		seen[id] = true
	tips.entries = Entries.new(game)
	refresh()


## Sends a command, saves, and moves to another screen if the phase changed. Returns false if the rules refused it.
func send(command: Dictionary) -> bool:
	var before := _place()
	var error: String = trial.dispatch(command) if trial != null else inquiry.dispatch(command)
	if error != "":
		push_warning(error)
		return false
	_save()
	if _place() != before:
		refresh()
	else:
		_screen._build()
	return true


func _place() -> Array:
	return [trial.stage, trial.witness] if trial != null else [inquiry.phase, inquiry.block]


func refresh() -> void:
	if trial != null:
		match trial.stage:
			"charge", "prep", "jury", "opening":
				_show(PrepScreen.new(self))
			"over":
				_show(TrialEndScreen.new(self))
			_:
				_show(CourtScreen.new(self))
		return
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
		file.store_string(JSON.stringify(trial.to_save() if trial != null else inquiry.to_save()))


func _show(screen: Control) -> void:
	tips.clear()
	if _screen != null:
		remove_child(_screen)
		_screen.queue_free()
	_screen = screen
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_screen)
	move_child(tips, -1)
