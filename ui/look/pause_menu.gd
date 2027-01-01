extends Control
## The pause menu. Esc opens it over any page and closes it again, and the game waits behind it.
## Its second page holds the saves.

signal closed

const HelpPage := preload("res://ui/look/help_page.gd")
const Look := preload("res://ui/look/look.gd")
const Settings := preload("res://ui/look/settings.gd")
const Slots := preload("res://src/io/slots.gd")

var _host: Control
var _word := ""  # what became of the last thing done with a save
var _saves := false  # the saves page is showing
var _closing := false  # in a browser, the page that says it's safe to close
var _helping: Control  # the help pages, while they're open
var _ask := {}  # {words, yes}: something to be sure of first


func _init(on: Control) -> void:
	_host = on
	size = Look.STAGE


func _ready() -> void:
	_build()


func _build(at := 0) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var page := Look.column([], 10)
	var spots: Array = _closed_page(page) if _closing else _question(page) if not _ask.is_empty() else _save_page(page) if _saves else _front(page)
	Settings.over(self, page, 520)
	Look.focus(spots[clampi(at, 0, spots.size() - 1)])


## Draws the page again, keeping the keyboard where it was.
func _again() -> void:
	var at := 0
	var owner_ := get_viewport().gui_get_focus_owner()
	var all := find_children("*", "Button", true, false)
	if owner_ in all:
		at = all.find(owner_)
	_build.call_deferred(at)


func _front(page: VBoxContainer) -> Array:
	page.add_child(Look.title("Paused", 40 / Look.text_scale))
	page.add_child(Look.line())
	var spots := [Settings.wide("Resume", closed.emit, Look.CORAL), Settings.wide("Save and load", func() -> void:
		_saves = true
		_word = ""
		_build(), Look.PAPER), Settings.wide("Help", _help, Look.PAPER)]
	page.add_child(spots[0])
	page.add_child(spots[2])
	page.add_child(spots[1])
	page.add_child(Look.label("The game also saves after everything you do." if _host.can_save() else "There's nothing to save before the case begins.", 13 / Look.text_scale))
	page.add_child(Look.line())
	spots.append_array(Settings.choices(page, _size, _again))
	page.add_child(Look.line())
	spots.append(Settings.wide("Main menu", _host.left.emit, Look.PAPER))
	page.add_child(spots.back())
	spots.append(Settings.wide("Close Game", _close_game, Look.PAPER))
	page.add_child(spots.back())
	spots.append_array(Settings.radio(page, _again))
	page.add_child(Look.label("Version %s" % ProjectSettings.get_setting("application/config/version"), 13 / Look.text_scale))
	return spots


## Every tutorial, over the menu.
func _help() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_helping = HelpPage.new()
	_helping.done.connect(back)
	add_child(_helping)


## Esc goes back from the help pages to the menu, and from the menu to the game.
func back() -> void:
	if _helping == null:
		closed.emit()
		return
	_helping = null
	_build(1)


## Keeps the game, then closes it. A browser won't let a game close its own tab, so there it says it's safe to.
func _close_game() -> void:
	if _host.can_save():
		_host.save()
	if not OS.has_feature("web"):
		get_tree().quit()
		return
	_closing = true
	_build()


func _closed_page(page: VBoxContainer) -> Array:
	page.add_child(Look.title("Close Game", 36 / Look.text_scale))
	page.add_child(Look.line())
	page.add_child(Look.wrapped("Your game is saved. It's safe to close this tab.", 16 / Look.text_scale))
	var back := Settings.wide("Back", func() -> void:
		_closing = false
		_build(), Look.CORAL)
	page.add_child(back)
	return [back]


func _save_page(page: VBoxContainer) -> Array:
	page.add_child(Look.title("Save and load", 36 / Look.text_scale))
	page.add_child(Look.line())
	var spots := Settings.slots(page, _load, _save if _host.can_save() else Callable())
	if _word != "":
		page.add_child(Look.label(_word, 14 / Look.text_scale))
	page.add_child(Look.line())
	var wipe := Settings.wide("Delete all saves", func() -> void:
		_ask = {"words": "Delete every save, including the one the game keeps by itself? This can't be undone.", "yes": "Delete them all", "call": func() -> void:
			Slots.delete_all()
			_word = "All saves are deleted."}
		_build(), Look.PAPER)
	var back := Settings.wide("Back", func() -> void:
		_saves = false
		_build(), Look.CORAL)
	page.add_child(wipe)
	page.add_child(back)
	return [back] + spots + [wipe]


func _question(page: VBoxContainer) -> Array:
	page.add_child(Look.title("Are you sure?", 36 / Look.text_scale))
	page.add_child(Look.line())
	page.add_child(Look.wrapped(_ask["words"], 16 / Look.text_scale))
	var no := Settings.wide("Keep them", func() -> void:
		_ask = {}
		_build(), Look.CORAL)
	var yes := Settings.wide(_ask["yes"], func() -> void:
		var act: Callable = _ask["call"]
		_ask = {}
		act.call()
		_build(), Look.PAPER)
	page.add_child(no)
	page.add_child(yes)
	return [no, yes]


func _save(number: int) -> void:
	var keep := func() -> void:
		var shot: Dictionary = _host.snapshot()
		_word = "Saved in slot %d." % (number + 1) if Slots.write(number, shot["kind"], shot["data"], shot["label"]) and _host.save() else "It couldn't be saved on this computer."
	if Slots.read(number).is_empty():
		keep.call()
		_build(0)
	else:
		_ask = {"words": "Slot %d already has a game in it. Replace it?" % (number + 1), "yes": "Replace it", "call": keep}
		_build()


func _load(number: int) -> void:
	var kind := Slots.restore(number)
	if kind == "":
		_word = "That save couldn't be opened."
		_build()
		return
	_host.reopen.emit(kind)


func _size(step: int) -> void:
	_host.text_size(step)
	_again()
