extends "res://ui/inquiry/screen.gd"
## What the investigation test's screens share, on top of the pieces the Blue Marlin screens already have.


func _send(command: Dictionary) -> bool:
	return _main.send(command)


func _name_of(detective: String) -> String:
	return _game.detective(detective)["name"]


func _first_name(detective: String) -> String:
	return _name_of(detective).split(" ")[1]


## A heading, one line under it, and buttons on the right.
func _bar(title: String, line: String, extra: Array = []) -> Control:
	var right := Kit.row(extra, 10)
	for node: Control in extra:
		node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var rule := ColorRect.new()
	rule.color = _accent
	rule.custom_minimum_size.y = 3
	return Kit.column([Kit.row([Kit.column([Kit.label(title, 28, Kit.WHITE, Kit.HEAD), Kit.label(line, 15, Kit.MUTED)], 0), Kit.spacer(), right]), rule], 6)


## A sheet in the middle of the page.
func _sheet(parts: Array, width := 680) -> Control:
	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sheet := Kit.panel(Kit.column(parts, 14), Kit.PAPER, 26)
	sheet.custom_minimum_size.x = width
	center.add_child(sheet)
	return center


func _new_things(ids: Array, size := 15) -> Control:
	return Kit.row([Signs.icon("new", 15, Color("c8412b")), LinkText.items(_tips, ids, size, Color("1f6f66"))], 7)


## A button whose text wraps, for a line of speech or a long choice.
func _line_button(text: String, action: Callable, key := "", size := 15) -> Control:
	var tile := Kit.card(Kit.wrapped(text, size, Kit.INK), action, Kit.PAPER_DIM)
	(tile.get_child(0) as Button).set_meta("key", key if key != "" else text)
	(tile.get_child(0) as Button).accessibility_name = text
	return tile


func _hit(control: Control) -> Button:
	return control as Button if control is Button else control.get_child(0) as Button
