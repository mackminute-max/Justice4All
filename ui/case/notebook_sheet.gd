extends Control
## What the detectives have written down while they're away from the District. They share it, and it has no pictures.
## Price keeps the list of things on the left page. Cruz keeps the people and what they said on the right.
## It can be read, or used to choose something: `fits` says what may be chosen, and `picked` gets the card.

signal closed

const Look := preload("res://ui/look/look.gd")

const LINE := Color("A9C9C4")
const PAGE := Vector2(604, 606)

var host: Control
var inv: RefCounted
var title := "Notebook"
var fits: Callable
var picked: Callable
var _start := ""
var _start_row: Control


func _init(on: Control, start_at := "") -> void:
	host = on
	inv = host.inv
	_start = start_at
	size = Look.STAGE


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var back := ColorRect.new()
	back.color = Look.INK
	back.size = Look.STAGE
	add_child(back)
	add_child(Look.place(Look.title(title, 34 / Look.text_scale, Look.PAPER), 34, 18))
	add_child(Look.place(Look.label("%s / %s" % [inv.data["number"], inv.time_name()], 14 / Look.text_scale, Look.TYPED, Look.PAPER), 34, 62))
	var close := Look.sign_button("Close" if not picked.is_valid() else "Never mind", "back", closed.emit, Look.CORAL, 26)
	add_child(close)
	if not picked.is_valid():
		var letters := Look.button("", func() -> void:
			host.bigger()
			_build(), Look.PAPER)
		letters.tooltip_text = "Larger text"
		letters.accessibility_name = "Larger text"
		letters.add_child(Look.place(Look.symbol("letters", 28), 10, 10))
		add_child(Look.place(letters, close.position.x - 57, 15, 48, 49))
	var things: Array = inv.case_file.filter(func(id: String) -> bool: return inv.card(id)["kind"] in ["evidence", "record"] and _may(id))
	var left := Look.column([], 4)
	left.add_child(_heading("Things", Look.PRICE_HAND, 27))
	for id: String in things:
		left.add_child(_thing(id))
	if things.is_empty():
		left.add_child(_hand("Nothing yet.", 17, Look.PRICE_HAND))
	var right := Look.column([], 4)
	if picked.is_valid():
		_group(right, "Ask about", inv.topics().filter(func(id: String) -> bool: return inv.card(id)["kind"] in ["topic", "personal"] and _may(id)))
	for id: String in inv.case_file:
		if inv.card(id)["kind"] == "person":
			var said: Array = inv.case_file.filter(func(other: String) -> bool: return inv.card(other).get("by", "") == id and _may(other))
			if _may(id) or not said.is_empty():
				_person(right, id, said)
	if not picked.is_valid():
		_group(right, "Places", inv.places)
		_group(right, "Something personal", inv.case_file.filter(func(id: String) -> bool: return inv.card(id)["kind"] == "personal"))
	_page(left, 30)
	_page(right, 646)
	_rings()
	Look.focus(_start_row if _start_row != null else close)


func _may(id: String) -> bool:
	return not fits.is_valid() or fits.call(id)


func _page(content: Control, x: float) -> void:
	var paper := ColorRect.new()
	paper.color = Look.PAPER
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(Look.place(paper, x, 94, PAGE.x, PAGE.y))
	var lines := Control.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.draw.connect(func() -> void:
		for y in range(62, int(PAGE.y), 30):
			lines.draw_line(Vector2(0, y), Vector2(PAGE.x, y), LINE, 1.5))
	paper.add_child(lines)
	add_child(Look.place(Look.scroll(content), x + 22, 104, PAGE.x - 44, PAGE.y - 20))


## The wire that holds the two pages together.
func _rings() -> void:
	var wire := Control.new()
	wire.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wire.draw.connect(func() -> void:
		for y in range(122, 690, 34):
			wire.draw_circle(Vector2(626, y), 5, Look.INK)
			wire.draw_circle(Vector2(654, y), 5, Look.INK)
			wire.draw_line(Vector2(626, y), Vector2(654, y - 4), Look.GRAY, 4, true))
	add_child(wire)


func _hand(text: String, points: float, font: Font) -> Label:
	return Look.wrapped(text, points, font)


func _heading(text: String, font: Font, points: float) -> Control:
	return Look.column([_hand(text, points, font), Look.line()], 0)


## A line of handwriting. It can be pressed only while something is being chosen.
func _written(id: String, inside: Control) -> Control:
	if not picked.is_valid() or not _may(id):
		return inside
	var row := Look.hotspot(host.title_of(id), picked.bind(id), id == _start)
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
	row.add_child(inside)
	var fit := func() -> void: row.custom_minimum_size.y = inside.get_combined_minimum_size().y + 8
	inside.minimum_size_changed.connect(fit)
	fit.call()
	if id == _start:
		_start_row = row
	return row


func _thing(id: String) -> Control:
	var head := Look.row([Look.marker(inv.number(id), 22)] if inv.number(id) > 0 else [], 8)
	head.add_child(_hand(host.title_of(id), 20, Look.PRICE_HAND))
	return _written(id, Look.column([head, _hand(inv.text_of(id), 17, Look.PRICE_HAND)], 0))


func _person(page: VBoxContainer, id: String, said: Array) -> void:
	if _may(id):
		page.add_child(_written(id, Look.column([_hand(host.title_of(id), 28, Look.CRUZ_HAND), _hand(inv.card(id)["text"], 22, Look.CRUZ_HAND)], 0)))
	else:
		page.add_child(_hand(host.title_of(id), 28, Look.CRUZ_HAND))
	for statement: String in said:
		page.add_child(_written(statement, _hand("- %s%s" % [inv.card(statement)["text"], " (took it back)" if host.taken_back(statement) else ""], 23, Look.CRUZ_HAND)))
	page.add_child(Look.line())


func _group(page: VBoxContainer, name_: String, ids: Array) -> void:
	if ids.is_empty():
		return
	page.add_child(_hand(name_, 28, Look.CRUZ_HAND))
	for id: String in ids:
		page.add_child(_written(id, _hand("- %s" % host.title_of(id), 23, Look.CRUZ_HAND)))
	page.add_child(Look.line())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not host.has_note():
		get_viewport().set_input_as_handled()
		closed.emit()
