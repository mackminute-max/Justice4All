extends "res://ui/look/stage.gd"
## The first page.

var _main: Control
var _host := preload("res://ui/court/host.gd")


func _init(main: Control) -> void:
	super()
	_main = main


func _ready() -> void:
	super()
	_front()


func _front() -> void:
	var page := Control.new()
	page.add_child(Look.backdrop("res://art/rooms/district_day.png", "The squad room"))
	page.add_child(Look.place(Look.box(null, Look.PAPER, 0), 60, 60, 470, 132))
	page.add_child(Look.place(Look.title("Dade '84", 92 / Look.text_scale), 84, 62))
	var saved: bool = _host.new().has_save()
	var first: Button
	var y := 236.0
	var choices := [["Courtroom test", "One day in court on the Starlite robbery, in the new design.", _files, Look.CORAL],
		["The investigation", "The Starlite robbery from the report to the arrest. This is the last build, and it's being rebuilt next.", _main.show_investigation, Look.PAPER],
		["Case generator", "A development tool.", _main.show_casegen, Look.PAPER]]
	if saved:
		choices.push_front(["Back to court", "Go on with the trial you were in.", _main.resume_court, Look.CORAL])
		choices[1][3] = Look.PAPER
	for choice: Array in choices:
		var card := Look.card(Look.column([Look.title(choice[0], 28), Look.wrapped(choice[1], 14)], 3), choice[2], choice[3], 14)
		page.add_child(Look.place(card, 60, y, 470, 96))
		y += 112
		if first == null:
			first = card
	show_screen(page)
	Look.focus(first)


## The finished investigations to try the case from. Nothing here says if the arrest was right.
func _files() -> void:
	var page := Control.new()
	page.add_child(Look.backdrop("res://art/rooms/district_day.png", "The squad room"))
	page.add_child(Look.title_card("Courtroom test", "Choose a file", "Starlite, March 1984", Look.GOLD))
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
