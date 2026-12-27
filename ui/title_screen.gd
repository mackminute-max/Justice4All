extends "res://ui/look/stage.gd"
## The title screen, and the main menu behind it.

var _main: Control
var _cover := false  # the title screen is showing
var _host := preload("res://ui/court/host.gd")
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
	choices.append(["Test tools", _tools])
	if not OS.has_feature("web"):
		choices.append(["Quit", func() -> void: get_tree().quit()])
	var list := Look.column([], 16)
	for choice: Array in choices:
		var button := Look.button(choice[0], choice[1], Look.CORAL if list.get_child_count() == 0 else Look.PAPER, 34 / Look.text_scale)
		button.custom_minimum_size.y = 62
		list.add_child(button)
	page.add_child(Look.place(list, 90, 210, 320, 0))
	show_screen(page)
	Look.focus(list.get_child(0))


func _new_game(saved: bool) -> void:
	if not saved:
		_main.new_game()
		return
	note("Start over?", "There's a game in progress. A new one takes its place.", [{"text": "New Game", "call": _main.new_game}])


## Ways into the parts of the game that are still being tested by themselves.
func _tools() -> void:
	note("Test tools", "Shortcuts for trying one part at a time.", [
		{"text": "Starlite, no opening", "call": _main.start_case, "fill": Look.TEAL},
		{"text": "Starlite, culprit 1", "call": _main.start_case.bind(""), "fill": Look.TEAL},
		{"text": "Starlite, culprit 2", "call": _main.start_case.bind("b"), "fill": Look.TEAL},
		{"text": "Trial test", "call": _files, "fill": Look.TEAL},
		{"text": "Case generator", "call": _main.show_casegen, "fill": Look.TEAL}])


## The finished investigations to try the case from. Nothing here says if the arrest was right.
func _files() -> void:
	var page := Control.new()
	page.add_child(Look.backdrop("res://art/rooms/district_day.png", "The squad room"))
	page.add_child(Look.title_card("Trial test", "Choose a file", "Starlite, December 1983", Look.GOLD))
	page.add_child(Look.place(Look.box(Look.wrapped("Six investigations of the same robbery, worked by different detectives. Each one found different things. You can try the same file again and argue it differently.", 15), Look.PAPER, 12), 300, 20, 700, 66))
	var cases: Array = _host.ready_cases()
	for i in cases.size():
		var game = _host.Trial.Investigation.restore(cases[i])
		var count := func(kind: String) -> int: return game.case_file.filter(func(id: String) -> bool: return game.card(id)["kind"] == kind).size()
		var who: String = game.ending["arrested"]
		var side := Look.column([Look.title("File %d" % (i + 1), 20), Look.wrapped(("State v. %s" % game.card(who)["title"]).to_upper(), 25, Look.TITLE),
			Look.wrapped("Detectives %s." % " and ".join(game.setup["detectives"].map(func(id: String) -> String: return str(game.detective(id)["name"]).get_slice(" ", 1))), 14),
			Look.wrapped("%d statements, %d pieces of evidence, %d records." % [count.call("statement"), count.call("evidence"), count.call("record")], 14)], 6)
		var card := Look.card(Look.row([Look.portrait(who, "calm", game.card(who)["title"], Vector2(120, 180)), side], 12), _main.start_court.bind(i), Look.PAPER, 14)
		page.add_child(Look.place(card, 16 + (i % 3) * 418, 150 + (i / 3) * 262, 406, 246))
		if i == 0:
			Look.focus(card)
	page.add_child(Look.place(Look.button("Back", menu, Look.PAPER, 24), 1150, 24, 110, 48))
	show_screen(page)
