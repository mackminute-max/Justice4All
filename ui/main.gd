extends Control
## Owns the current run, the save file and which screen is showing.

const Catalog := preload("res://src/io/catalog.gd")
const CourtScreen := preload("res://ui/court_screen.gd")
const DebriefScreen := preload("res://ui/debrief_screen.gd")
const FieldScreen := preload("res://ui/field_screen.gd")
const Kit := preload("res://ui/kit.gd")
const ReviewScreen := preload("res://ui/review_screen.gd")
const Run := preload("res://src/run/run.gd")
const SetupScreen := preload("res://ui/setup_screen.gd")

const SAVE_PATH := "user://run.json"
const CAREER_PATH := "user://career.json"

var run: Run
var career := {"cards": [], "rewarded": {}}  # rewarded: case key -> cards already taken for it
var _screen: Control


func _ready() -> void:
	theme = Kit.theme()
	var backdrop := ColorRect.new()
	backdrop.color = Kit.NIGHT
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var saved: Variant = _read(CAREER_PATH)
	if saved is Dictionary and saved.has("cards") and saved.has("rewarded"):
		career = Catalog.integers(saved)
	show_setup()


func show_setup() -> void:
	run = null
	_show(SetupScreen.new(self))


func start(setup: Dictionary) -> void:
	run = Run.new(setup)
	_save()
	refresh()


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func resume() -> void:
	var data: Variant = _read(SAVE_PATH)
	run = Run.restore(Catalog.integers(data)) if data is Dictionary else null
	if run == null:
		DirAccess.remove_absolute(SAVE_PATH)
		show_setup()
	else:
		refresh()


## Sends a command to the run, saves, and redraws. Returns false if the rules refused it.
func send(command: Dictionary, redraw := true) -> bool:
	var error := run.dispatch(command)
	if error != "":
		push_warning(error)
		return false
	_save()
	if redraw:
		refresh()
	return true


func refresh() -> void:
	match run.phase:
		"scene":
			_show(FieldScreen.new(self))
		"review":
			_show(ReviewScreen.new(self))
		"trial":
			_show(CourtScreen.new(self))
		"debrief":
			_show(DebriefScreen.new(self))


func _show(screen: Control) -> void:
	if _screen != null:
		_screen.queue_free()
	_screen = screen
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_screen)


## Career cards still owed for the finished case. Each case number pays out once.
func unlocks_left() -> int:
	return run.unlocks_earned() - int(career["rewarded"].get(_case_key(), 0))


func take_unlock(card: String) -> void:
	if unlocks_left() <= 0 or card not in run.unlock_offers(career["cards"]):
		return
	career["cards"].append(card)
	career["rewarded"][_case_key()] = career["rewarded"].get(_case_key(), 0) + 1
	_write(CAREER_PATH, career)
	refresh()


func reset_career() -> void:
	career = {"cards": [], "rewarded": {}}
	_write(CAREER_PATH, career)
	show_setup()


func _case_key() -> String:
	return "%s:%d" % [run.setup["case"], run.setup["seed"]]


func _save() -> void:
	_write(SAVE_PATH, run.to_save())


func _write(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data))


func _read(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
