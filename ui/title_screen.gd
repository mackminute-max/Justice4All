extends "res://ui/look/stage.gd"
## The title screen, and the main menu behind it.

var _main: Control
var _partners := []  # the two picked in Test tools. Empty is the usual pair
var _cover := false  # the title screen is showing
var _host := preload("res://ui/court/host.gd")
const Options := preload("res://ui/look/options.gd")
const Settings := preload("res://ui/look/settings.gd")
const Slots := preload("res://src/io/slots.gd")
const Catalog := preload("res://src/io/catalog.gd")
const CaseHost := preload("res://ui/case/host.gd")
var _panel: Control  # the options or the saves, over the main menu
var _case := preload("res://ui/case/host.gd")


func _init(main: Control) -> void:
	super()
	_main = main


func _ready() -> void:
	super()
	_front()


## The cover, with nothing on it but its own lettering. Any key, click or tap opens the main menu.
func _front() -> void:
	var page := Control.new()
	page.add_child(Look.backdrop("res://art/interface/title.png", "Dade '84: the cover"))
	var on := Button.new()
	on.accessibility_name = "Main menu"
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		on.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	on.pressed.connect(menu)
	page.add_child(Look.place(on, 0, 0, Look.STAGE.x, Look.STAGE.y))
	show_screen(page)
	Look.focus(on)
	_cover = true


func _unhandled_key_input(event: InputEvent) -> void:
	if _cover and event.is_pressed() and not event.is_echo():
		get_viewport().set_input_as_handled()
		menu()


## The main menu, on a picture of its own.
func menu() -> void:
	_cover = false
	var page := Control.new()
	page.add_child(Look.backdrop("res://art/interface/main-menu.png", "The main menu picture goes here"))
	var in_case: bool = _case.new().has_save()
	var in_court: bool = _host.new().has_save()
	var choices := []
	if in_case:
		choices.append(["Continue" if not in_court else "Back to the case", _main.resume_case])
	if in_court:
		choices.append(["Continue" if not in_case else "Back to court", _main.resume_court])
	choices.append(["New Game", _new_game.bind(in_case or in_court)])
	if Slots.any():
		choices.append(["Load Game", _open_panel.bind("load")])
	choices.append(["Options", _open_panel.bind("options")])
	choices.append(["Test tools", _tools])
	choices.append(["Close Game", _close_game])
	# The picture leaves a patch of sky on the right for these.
	var list := Look.column([], 8)
	for choice: Array in choices:
		var button := Look.button(choice[0], choice[1], Look.CORAL if list.get_child_count() == 0 else Look.PAPER, 25 / Look.text_scale)
		button.custom_minimum_size.y = 46
		list.add_child(button)
	page.add_child(Look.place(list, 1056, 24, 208, 0))
	show_screen(page)
	Look.focus(list.get_child(0))


## A browser won't let a game close its own tab, so there it only says so. The game has saved after every action.
func _close_game() -> void:
	if OS.has_feature("web"):
		note("Close Game", "Your game is saved. It's safe to close this tab.")
	else:
		get_tree().quit()


## The options or the saves, over the main menu. Esc closes them.
func _open_panel(which: String, at := 0) -> void:
	_close_panel(false)
	_panel = Control.new()
	_panel.size = Look.STAGE
	var page := Look.column([Look.title("Options" if which == "options" else "Load game", 38 / Look.text_scale), Look.line()], 10)
	var spots := []
	if which == "options":
		spots = Settings.choices(page, func(step: int) -> void:
			Options.text_size(step)
			theme = Look.theme()
			menu()
			_open_panel("options", step), _open_panel.bind("options", 0))
		spots.append_array(Settings.radio(page, _open_panel.bind("options", 0)))
	else:
		spots = Settings.slots(page, func(number: int) -> void:
			var kind := Slots.restore(number)
			if kind != "":
				_main.open_saved(kind))
	page.add_child(Look.line())
	var back := Settings.wide("Back", _close_panel, Look.CORAL)
	page.add_child(back)
	Settings.over(_panel, page, 520)
	screen.add_child(_panel)
	for button: Button in screen.get_child(1).get_children():
		button.focus_mode = Control.FOCUS_NONE
	Look.focus(spots[mini(at, spots.size() - 1)] if not spots.is_empty() else back)


func _close_panel(redraw := true) -> void:
	if _panel != null and is_instance_valid(_panel):
		_panel.get_parent().remove_child(_panel)
		_panel.queue_free()
		_panel = null
		if redraw:
			menu()


func _unhandled_input(event: InputEvent) -> void:
	if _panel != null and is_instance_valid(_panel) and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close_panel()
	else:
		super(event)


func _new_game(saved: bool) -> void:
	if not saved:
		_main.new_game()
		return
	note("Start over?", "There's a game in progress. A new one takes its place.", [{"text": "New Game", "call": _main.new_game}])


## Ways into the parts of the game that are still being tested by themselves.
func _tools() -> void:
	var two: Array = _partners if not _partners.is_empty() else CaseHost.opening()["report"]["detectives"]
	var choices := [{"text": "Detectives: %s" % _pair(two), "call": _choose_partners, "fill": Look.GOLD},
		{"text": "Starlite, no opening", "call": _main.start_case.bind("any", _partners), "fill": Look.TEAL}]
	for i in CaseHost.NUMBERED.size():
		if CaseHost.NUMBERED[i] in CaseHost.VERSIONS:
			choices.append({"text": "Starlite, culprit %d" % (i + 1), "call": _main.start_case.bind(CaseHost.NUMBERED[i], _partners), "fill": Look.TEAL})
	note("Test tools", "Shortcuts for trying one part at a time.", choices + [
		{"text": "Trial test", "call": _files, "fill": Look.TEAL},
		{"text": "Case generator", "call": _main.show_casegen, "fill": Look.TEAL}])


## Any two of the four can have the case. The next one started from Test tools goes to whoever is picked here.
func _choose_partners() -> void:
	var ids: Array = CaseHost.opening()["roll_call"]["on_duty"]
	var choices := []
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var two := [ids[i], ids[j]]
			choices.append({"text": _pair(two), "call": func() -> void:
				_partners = two
				_tools(), "fill": Look.TEAL})
	note("Who takes the case?", "Each detective asks in their own words. Each pair has its own talk at the District, and in the car.", choices)


func _pair(two: Array) -> String:
	var rules: Dictionary = Catalog.load_json("res://data/investigation/rules.json")["detectives"]
	return " and ".join(two.map(func(id: String) -> String: return str(rules[id]["name"]).get_slice(" ", 1)))


## The finished investigations to try the case from. Nothing here says if the arrest was right.
func _files() -> void:
	var page := Control.new()
	page.add_child(Look.backdrop("res://art/rooms/district_day.png", "The squad room"))
	page.add_child(Look.title_card("Trial test", "Choose a file", "Starlite, December 1983", Look.GOLD))
	page.add_child(Look.place(Look.box(Look.wrapped("Investigations of the same robbery, worked by different detectives. Each one found different things. You can try the same file again and argue it differently.", 15), Look.PAPER, 12), 300, 20, 700, 66))
	var cases: Array = _host.ready_cases()
	# However many there are, they stay on the screen.
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 14)
	for i in cases.size():
		var game = _host.Trial.Investigation.restore(cases[i])
		var count := func(kind: String) -> int: return game.case_file.filter(func(id: String) -> bool: return game.card(id)["kind"] == kind).size()
		var who: String = game.ending["arrested"]
		var side := Look.column([Look.title("File %d" % (i + 1), 20), Look.wrapped(("State v. %s" % game.card(who)["title"]).to_upper(), 25, Look.TITLE),
			Look.wrapped("Detectives %s." % " and ".join(game.setup["detectives"].map(func(id: String) -> String: return str(game.detective(id)["name"]).get_slice(" ", 1))), 14),
			Look.wrapped("%d statements, %d pieces of evidence, %d records." % [count.call("statement"), count.call("evidence"), count.call("record")], 14)], 6)
		var card := Look.card(Look.row([Look.portrait(who, "calm", game.card(who)["title"], Vector2(120, 180)), side], 12), _main.start_court.bind(i), Look.PAPER, 14)
		card.set_meta("least", 246.0)
		card.custom_minimum_size = Vector2(398, 246)
		grid.add_child(card)
		if i == 0:
			Look.focus.call_deferred(card)
	page.add_child(Look.place(Look.scroll(grid), 8, 130, 1264, 586))
	page.add_child(Look.place(Look.button("Back", menu, Look.PAPER, 24), 1150, 24, 110, 48))
	show_screen(page)
