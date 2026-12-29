extends Control
## The Case File, laid out as in the mockup: a big sheet on the left, the open folder in the middle and the list on the right.
## It draws whatever it's given, so the investigation and the courtroom share it.
##
## lines: three typed lines for the header. tabs: [{name, ids}]. entry: id -> {kicker, title, number, panel, picture: area -> a Control, text, notes: [String], from: a few words under its name in the list}.
## mark: id -> "" or a symbol's name. actions: id -> [{text, fill, call, why}], where a reason means it can't be used. left: a Control about 600 by 570.

signal closed

const Look := preload("res://ui/look/look.gd")
const Panel_ := preload("res://ui/look/panel.gd")

var title := "Case File"
var lines: Array = []
var tabs: Array = []
var entry: Callable
var mark: Callable
var actions: Callable
var left: Control
var left_title := ""
var words: Callable  # (id, text) -> a Control, where names in the text can be opened
var opened: Callable  # told which page is showing
var extra: Array = []  # buttons under the list: {text, call}
var empty := "There's nothing here yet."
var close_text := "Close"

var _tab := 0
var _open := ""


func _init() -> void:
	size = Look.STAGE
	set_meta("file", true)


func show_tab(index: int, id := "") -> void:
	_tab = index
	_open = id


func _ready() -> void:
	if _open == "":
		for i in tabs.size():
			if not tabs[(_tab + i) % tabs.size()]["ids"].is_empty():
				_tab = (_tab + i) % tabs.size()
				break
	_build()


func _build() -> void:
	for child in get_children():
		if child != left:
			remove_child(child)
			child.queue_free()
	var back := ColorRect.new()
	back.color = Look.INK
	back.size = Look.STAGE
	add_child(back)
	move_child(back, 0)
	_header()
	if left != null:
		add_child(Look.place(Look.box(null, Look.PAPER, 0), 14, 102, 616, 604))
		add_child(Look.place(Look.title(left_title, 26 / Look.text_scale), 32, 108))
		if left.get_parent() == null:
			add_child(Look.place(left, 26, 146, 592, 552))
		move_child(left, -1)
	var ids: Array = tabs[_tab]["ids"]
	if _open not in ids:
		_open = ids[0] if not ids.is_empty() else ""
	_folder()
	_list(ids)


func _header() -> void:
	add_child(Look.place(Look.box(null, Look.PAPER, 0, 0), 14, 12, 1252, 78))
	add_child(Look.place(Look.title(title, 34 if title.length() < 12 else 26 if title.length() < 15 else 22), 28, 24 if title.length() < 12 else 32))
	var typed := Look.fitted("\n".join(lines), 12.5, Vector2(270, 60))
	add_child(Look.place(typed, 214, 20))
	var shelf := Look.row([], 7)
	for i in tabs.size():
		var tab := Look.button(tabs[i]["name"], func() -> void:
			_tab = i
			_open = ""
			_build(), Look.TEAL if i == _tab else Look.PAPER, 19 / Look.text_scale)
		tab.disabled = tabs[i]["ids"].is_empty()
		shelf.add_child(tab)
	var close := Look.button(close_text, func() -> void: closed.emit(), Look.CORAL, 19 / Look.text_scale)
	shelf.add_child(close)
	add_child(shelf)
	shelf.reset_size()
	shelf.position = Vector2(1252 - shelf.get_combined_minimum_size().x, 30)


func _folder() -> void:
	var folder := Look.picture(Look.texture("res://art/interface/folder.png"), "", Vector2(416, 610))
	(folder.get_child(0) as TextureRect).size = Vector2(416, 610)
	(folder.get_child(0) as TextureRect).position = Vector2.ZERO
	add_child(Look.place(folder, 632, 98))
	if _open == "":
		add_child(Look.place(Look.fitted(empty, 16, Vector2(320, 200)), 692, 150))
		return
	if opened.is_valid():
		opened.call(_open)
	var info: Dictionary = entry.call(_open)
	var page := Look.column([], 8)
	page.add_child(Look.label("CASE FILE / %s" % info["kicker"].to_upper(), 11.5))
	page.add_child(Look.line())
	var head := Look.row([Look.wrapped(info["title"].to_upper(), 26, Look.TITLE)], 8)
	if int(info.get("number", 0)) > 0:
		head.add_child(Look.marker(info["number"], 30, info.get("floor", false)))
	page.add_child(head)
	if not info.get("panel", {}).is_empty():
		page.add_child(Panel_.make(info["panel"], Vector2(331, 170)))
	if info.has("picture"):
		page.add_child(info["picture"].call(Vector2(331, 170)))
	page.add_child(words.call(_open, info["text"]) if words.is_valid() else Look.wrapped(info["text"], 15))
	for note: String in info.get("notes", []):
		if note != "":
			page.add_child(Look.line())
			page.add_child(Look.wrapped(note, 13.5))
	for action: Dictionary in actions.call(_open):
		var button := Look.button(action["text"], action.get("call", func() -> void: pass), action.get("fill", Look.PAPER), 20)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.disabled = action.get("why", "") != ""
		page.add_child(button)
		if action.get("why", "") != "":
			page.add_child(Look.wrapped(action["why"], 12.5))
	add_child(Look.place(Look.scroll(page), 672, 134, 346, 520))


func _list(ids: Array) -> void:
	add_child(Look.place(Look.box(null, Look.PAPER, 0), 1052, 102, 210, 604))
	add_child(Look.place(Look.title(tabs[_tab]["name"], 26 / Look.text_scale), 1064, 106))
	var list := Look.column([], 7)
	var chosen: Button
	for id: String in ids:
		var info: Dictionary = entry.call(id)
		var words := Look.row([], 7)
		if int(info.get("number", 0)) > 0:
			words.add_child(Look.marker(info["number"], 24, info.get("floor", false)))
		var name_ := Look.column([Look.wrapped(info["title"], 12.5)], 1)
		if info.get("from", "") != "":
			name_.add_child(Look.label(info["from"], 10.5))
		words.add_child(name_)
		var sign_: String = mark.call(id)
		if sign_ != "":
			words.add_child(Look.symbol(sign_, 15))
		var card := Look.card(words, func() -> void:
			_open = id
			_build(), Look.TEAL if id == _open else Look.PAPER, 7)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_child(card)
		if id == _open:
			chosen = card
	for more: Dictionary in extra:
		list.add_child(Look.button(more["text"], more["call"], Look.CORAL, 18))
	var scroller := Look.scroll(list)
	add_child(Look.place(scroller, 1055, 140, 203, 560))
	if chosen != null:
		Look.focus(chosen)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()
