extends Control
## Owns the current run, the save file and which screen is showing.

const CasegenScreen := preload("res://ui/casegen/casegen_screen.gd")
const Catalog := preload("res://src/io/catalog.gd")
const CourtScreen := preload("res://ui/court_screen.gd")
const DebriefScreen := preload("res://ui/debrief_screen.gd")
const EndScreen := preload("res://ui/inquiry/end_screen.gd")
const FieldScreen := preload("res://ui/field_screen.gd")
const Inquiry := preload("res://src/inquiry/inquiry.gd")
const CaseHost := preload("res://ui/case/host.gd")
const CourtHost := preload("res://ui/court/host.gd")
const Options := preload("res://ui/look/options.gd")
const Kit := preload("res://ui/kit.gd")
const Music := preload("res://ui/look/music.gd")
const OfficeScreen := preload("res://ui/inquiry/office_screen.gd")
const ReviewScreen := preload("res://ui/review_screen.gd")
const Run := preload("res://src/run/run.gd")
const RecordsScreen := preload("res://ui/inquiry/records_screen.gd")
const SetupScreen := preload("res://ui/setup_screen.gd")
const Tips := preload("res://ui/inquiry/tips.gd")
const Tutorials := preload("res://ui/look/tutorials.gd")
const TitleScreen := preload("res://ui/title_screen.gd")
const TrialScreen := preload("res://ui/inquiry/trial_screen.gd")
const VisitScreen := preload("res://ui/inquiry/visit_screen.gd")

const SAVE_PATH := "user://run.json"
const CAREER_PATH := "user://career.json"
const INQUIRY_PATH := "user://dade84.json"
const RECORDS_PATH := "user://dade84_records.json"

var run: Run
var inquiry: Inquiry
var desk := {}  # what the player has open in the squad room
var seen := {}  # Case File pages the player has opened
var records: Array = []  # one per finished case, for the closed door and a later campaign
var tips: Tips
var career := {"cards": [], "rewarded": {}}  # rewarded: case key -> cards already taken for it
var _screen: Control


func _ready() -> void:
	theme = Kit.theme()
	add_child(Music.new())
	Options.restore()
	Options.take_f11()
	Tutorials.restore()
	var backdrop := ColorRect.new()
	backdrop.color = Kit.NIGHT
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	tips = Tips.new()
	add_child(tips)
	var saved: Variant = _read(CAREER_PATH)
	if saved is Dictionary and saved.has("cards") and saved.has("rewarded"):
		career = Catalog.integers(saved)
	var kept: Variant = _read(RECORDS_PATH)
	if kept is Array:
		records = Catalog.integers(kept)
	show_title()


## F11 turns the full screen on and off, whatever is showing. In a browser the page takes the key before it gets here.
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_F11 and not OS.has_feature("web"):
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:
			Options.full_screen(not Options.is_full())


# --- The Blue Marlin case, from the scene to the verdict ---


func show_title() -> void:
	inquiry = null
	run = null
	_show(TitleScreen.new(self))


func start_inquiry(setup: Dictionary) -> void:
	inquiry = Inquiry.new(setup)
	seen = {}
	_write(INQUIRY_PATH, inquiry.to_save())
	refresh_inquiry(true)


## For testing the trial: opens at the charge, with one of three finished investigations. It doesn't say if the arrest is right.
func start_in_court() -> void:
	var setup := {"case": "blue_marlin", "detectives": ["cruz", "price"], "panel": randi() % 1000}
	inquiry = Inquiry.restore({"setup": setup, "commands": Catalog.load_json("res://data/inquiry/blue_marlin_solved.json").pick_random()})
	_see_everything()
	save_inquiry()
	refresh_inquiry(true)


func show_records() -> void:
	inquiry = null
	_show(RecordsScreen.new(self))


## The player looked at the truth of this case.
func open_record(index: int) -> void:
	records[index]["opened"] = true
	_write(RECORDS_PATH, records)


func _see_everything() -> void:
	seen = {}
	for id: String in inquiry.case_file:
		seen[id] = true


func has_inquiry() -> bool:
	return FileAccess.file_exists(INQUIRY_PATH)


func resume_inquiry() -> void:
	var data: Variant = _read(INQUIRY_PATH)
	inquiry = Inquiry.restore(Catalog.integers(data)) if data is Dictionary else null
	if inquiry == null:
		DirAccess.remove_absolute(INQUIRY_PATH)
		show_title()
	else:
		_see_everything()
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


## Saves the case. A finished one moves to the records.
func save_inquiry() -> void:
	if inquiry.phase == "debrief":
		records.append(inquiry.record())
		_write(RECORDS_PATH, records)
		DirAccess.remove_absolute(INQUIRY_PATH)
	else:
		_write(INQUIRY_PATH, inquiry.to_save())


func refresh_inquiry(fresh := false) -> void:
	if fresh:
		desk = {"book": {"section": "place", "id": ""}, "shift": 0, "news": 0, "search": "", "grounds": [], "returned": false}
		tips.entries = Tips.Entries.new(inquiry)
	match inquiry.phase:
		"office":
			_show(OfficeScreen.new(self))
		"visit":
			_show(VisitScreen.new(self))
		"court":
			_show(TrialScreen.new(self))
		"debrief":
			_show(EndScreen.new(self))


## The whole game from its first page. Anything saved before is replaced.
func new_game() -> void:
	CourtHost.new().saves.clear()
	var case := _case()
	case.saves.clear()
	# The theme comes in with the first panel.
	Music.play()
	case.open_game()


## The rebuilt game: the Starlite robbery from the crime to the arrest, and then straight into court.
func start_case(telling := "any") -> void:
	var case := _case()
	case.telling = telling
	case.start()


func resume_case() -> void:
	if not _case().resume():
		show_title()


func _case() -> CaseHost:
	inquiry = null
	run = null
	var case := CaseHost.new()
	case.left.connect(show_title)
	case.reopen.connect(open_saved)
	case.to_court.connect(func(investigation: RefCounted) -> void: _court().take(investigation))
	_show(case)
	return case


## Opens whichever part of the game a loaded save belongs to.
func open_saved(kind: String) -> void:
	if kind == "case":
		resume_case()
	else:
		resume_court()


## The courtroom on its own, from one of the finished investigations.
func start_court(file: int) -> void:
	_court().start(file)


func resume_court() -> void:
	if not _court().resume():
		show_title()


func _court() -> CourtHost:
	inquiry = null
	run = null
	var court := CourtHost.new()
	court.left.connect(show_title)
	court.reopen.connect(open_saved)
	_show(court)
	return court


func show_casegen() -> void:
	_show(CasegenScreen.new(self))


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
	tips.clear()
	if _screen != null:
		_screen.queue_free()
	_screen = screen
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_screen)
	move_child(tips, -1)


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


func _write(path: String, data: Variant) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data))


func _read(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
