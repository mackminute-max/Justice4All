extends "res://ui/look/stage.gd"
## The first page.

var _main: Control
var _host := preload("res://ui/court/host.gd")
var _case := preload("res://ui/case/host.gd")


func _init(main: Control) -> void:
	super()
	_main = main


func _ready() -> void:
	super()
	_front()


## Mack's cover has its own lettering, so the menu is one row of paper along the bottom edge.
func _front() -> void:
	var page := Control.new()
	page.add_child(Look.backdrop("res://art/interface/title.png", "Dade '84: the cover"))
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
	var row := Look.row([], 14)
	for choice: Array in choices:
		row.add_child(Look.button(choice[0], choice[1], Look.CORAL if row.get_child_count() == 0 else Look.PAPER, 28 / Look.text_scale))
	page.add_child(row)
	row.reset_size()
	row.position = Vector2((Look.STAGE.x - row.get_combined_minimum_size().x) / 2, 650)
	show_screen(page)
	Look.focus(row.get_child(0))


func _new_game(saved: bool) -> void:
	if not saved:
		_main.new_game()
		return
	note("Start over?", "There's a game in progress. A new one takes its place.", [{"text": "New Game", "call": _main.new_game}])


## Ways into the parts of the game that are still being tested by themselves.
func _tools() -> void:
	note("Test tools", "Shortcuts for trying one part at a time.", [
		{"text": "Starlite, no opening", "call": _main.start_case, "fill": Look.TEAL},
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
	page.add_child(Look.place(Look.button("Back", _front, Look.PAPER, 24), 1150, 24, 110, 48))
	show_screen(page)
