extends Control
## Owns the current run, the save file and which screen is showing.

const Catalog := preload("res://src/io/catalog.gd")
const CourtScreen := preload("res://ui/court_screen.gd")
const DebriefScreen := preload("res://ui/debrief_screen.gd")
const EndScreen := preload("res://ui/inquiry/end_screen.gd")
const FieldScreen := preload("res://ui/field_screen.gd")
const Inquiry := preload("res://src/inquiry/inquiry.gd")
const Kit := preload("res://ui/kit.gd")
const OfficeScreen := preload("res://ui/inquiry/office_screen.gd")
const ReviewScreen := preload("res://ui/review_screen.gd")
const Run := preload("res://src/run/run.gd")
const SetupScreen := preload("res://ui/setup_screen.gd")
const TitleScreen := preload("res://ui/title_screen.gd")
const TrialScreen := preload("res://ui/inquiry/trial_screen.gd")
const VisitScreen := preload("res://ui/inquiry/visit_screen.gd")

const SAVE_PATH := "user://run.json"
const CAREER_PATH := "user://career.json"
const INQUIRY_PATH := "user://inquiry.json"

var run: Run
var inquiry: Inquiry
var desk := {}  # what the player has open in the squad room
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
	show_title()


# --- The investigation prototype ---


func show_title() -> void:
	inquiry = null
	run = null
	_show(TitleScreen.new(self))


func start_inquiry(setup: Dictionary) -> void:
	inquiry = Inquiry.new(setup)
	_write(INQUIRY_PATH, inquiry.to_save())
	refresh_inquiry(true)


## For testing the trial: plays a finished investigation and opens at the charge.
func start_in_court() -> void:
	var setup := {"case": "blue_marlin", "detectives": ["cruz", "price"], "panel": randi() % 1000}
	inquiry = Inquiry.restore({"setup": setup, "commands": Catalog.load_json("res://data/inquiry/blue_marlin_solved.json")})
	save_inquiry()
	refresh_inquiry(true)


func has_inquiry() -> bool:
	return FileAccess.file_exists(INQUIRY_PATH)


func resume_inquiry() -> void:
	var data: Variant = _read(INQUIRY_PATH)
	inquiry = Inquiry.restore(Catalog.integers(data)) if data is Dictionary else null
	if inquiry == null:
		DirAccess.remove_absolute(INQUIRY_PATH)
		show_title()
	else:
		refresh_inquiry(true)


func send_inquiry(command: Dictionary, redraw := true) -> bool:
	var error := inquiry.dispatch(command)
	if error != "":
		push_warning(error)
		return false
	save_inquiry()
	if redraw:
		refresh_inquiry()
	return true


func save_inquiry() -> void:
	_write(INQUIRY_PATH, inquiry.to_save())


func refresh_inquiry(fresh := false) -> void:
	if fresh:
		desk = {"tab": "places", "filter": "all", "detective": "", "request": "", "target": "", "grounds": [], "slot": "who", "shift": 0, "news": 0}
	match inquiry.phase:
		"office":
			_show(OfficeScreen.new(self))
		"visit":
			_show(VisitScreen.new(self))
		"court":
			_show(TrialScreen.new(self))
		"debrief":
			_show(EndScreen.new(self))


# --- Version 2: the full game, crime scene to verdict ---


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
