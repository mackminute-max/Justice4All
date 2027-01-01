extends Control
## Help, in the pause menu: every tutorial by topic, an index that can be searched, and the player's own bookmarks.

signal done

const Look := preload("res://ui/look/look.gd")
const Tutorials := preload("res://ui/look/tutorials.gd")

const TABS := ["Topics", "Index", "Bookmarks"]

static var _tab := 0
static var _open := "basics"  # the page it was left on

var _find: LineEdit
var _list: VBoxContainer
var _page: Control
var _rows := {}  # article -> its row in the list


func _init() -> void:
	size = Look.STAGE


func _ready() -> void:
	_build()
	Look.focus(_rows.get(_open, _find))


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var dark := ColorRect.new()
	dark.color = Color(Look.INK, 0.92)
	dark.size = size
	add_child(dark)
	add_child(Look.place(Look.box(Look.title("Help", 34 / Look.text_scale), Look.TEAL, 12), 24, 20, 370, 56))
	_find = LineEdit.new()
	_find.placeholder_text = "Search"
	_find.accessibility_name = "Search the help pages"
	_find.clear_button_enabled = true
	_find.add_theme_font_override("font", Look.TYPED)
	_find.add_theme_font_size_override("font_size", 20)
	_find.add_theme_color_override("font_color", Look.INK)
	_find.add_theme_color_override("font_placeholder_color", Color(Look.INK, 0.6))
	_find.add_theme_color_override("caret_color", Look.INK)
	_find.add_theme_color_override("clear_button_color", Look.INK)
	for state: String in ["normal", "focus"]:
		var paper := StyleBoxFlat.new()
		paper.bg_color = Look.PAPER
		paper.border_color = Look.INK if state == "normal" else Look.CORAL
		paper.set_border_width_all(3)
		paper.set_content_margin_all(9)
		_find.add_theme_stylebox_override(state, paper)
	_find.text_changed.connect(func(_text: String) -> void: _fill())
	_find.text_submitted.connect(func(_text: String) -> void:
		if not _rows.is_empty():
			_show(_rows.keys()[0])
			Look.focus(_rows[_open]))
	add_child(Look.place(_find, 24, 90, 370, 46))
	var tabs := Look.row([], 8)
	for i in TABS.size():
		var tab := Look.button(TABS[i], func() -> void:
			_tab = i
			_find.text = ""
			_build()
			Look.focus(tabs_()[i]), Look.TEAL if i == _tab else Look.PAPER, 19 / Look.text_scale)
		tab.name = "Tab%d" % i
		tabs.add_child(tab)
	tabs.name = "Tabs"
	add_child(Look.place(tabs, 24, 148, 370, 40))
	_list = Look.column([], 6)
	add_child(Look.place(Look.box(Look.scroll(_list), Look.PAPER, 10), 24, 200, 370, 496))
	var top := Look.row([Look.box(Look.label("Pop-ups", 16 / Look.text_scale), Look.PAPER, 8, 0),
		_switch(true), _switch(false), Look.button("Show them all again", func() -> void:
			Tutorials.forget()
			_build(), Look.PAPER, 19 / Look.text_scale)], 10)
	add_child(Look.place(top, 414, 24))
	var back := Look.button("Back", done.emit, Look.CORAL, 24 / Look.text_scale)
	add_child(Look.place(back, 1116, 20, 140, 52))
	_page = Control.new()
	add_child(Look.place(_page, 414, 90, 842, 606))
	_fill()
	_show(_open)


func tabs_() -> Array:
	return get_node("Tabs").get_children()


func _switch(to: bool) -> Button:
	var pick := Look.button("On" if to else "Off", func() -> void:
		Tutorials.turn(to)
		_build(), Look.TEAL if Tutorials.on == to else Look.PAPER, 19 / Look.text_scale)
	pick.accessibility_name = "Tutorial pop-ups %s" % ("on" if to else "off")
	return pick


## The left side: what the search found, or whichever of the three lists is open.
func _fill() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_rows = {}
	if _find.text.strip_edges() != "":
		for one: Dictionary in Tutorials.search(_find.text):
			_row(one["title"], one["id"])
		if _rows.is_empty():
			_list.add_child(Look.wrapped("Nothing has those words in it.", 15))
		return
	match _tab:
		0:
			for group: String in Tutorials.groups():
				_list.add_child(Look.title(group, 21))
				for one: Dictionary in Tutorials.all():
					if one["group"] == group:
						_row(one["title"], one["id"])
		1:
			var letter := ""
			for entry: Array in Tutorials.index():
				if entry[0].left(1).to_upper() != letter:
					letter = entry[0].left(1).to_upper()
					_list.add_child(Look.title(letter, 21))
				_row(entry[0], entry[1])
		2:
			for id: String in Tutorials.bookmarks:
				if not Tutorials.article(id).is_empty():
					_row(Tutorials.article(id)["title"], id)
			if _rows.is_empty():
				_list.add_child(Look.wrapped("Bookmark a page, and it will be here.", 15))


func _row(words: String, id: String) -> void:
	var line := Look.label(words, 15)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.x = 270
	var row := Look.card(Look.row([line] + ([Look.symbol("star", 16)] if id in Tutorials.bookmarks else []), 6), func() -> void: _show(id), Look.TEAL if id == _open else Look.PAPER, 6)
	row.accessibility_name = words
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.set_meta("article", id)
	_list.add_child(row)
	if not _rows.has(id):
		_rows[id] = row


func _show(id: String) -> void:
	_open = id
	for row in _list.get_children():
		if row.has_meta("article"):
			Look.dress(row, Look.TEAL if row.get_meta("article") == id else Look.PAPER, 4.0, 6.0)
	for child in _page.get_children():
		_page.remove_child(child)
		child.queue_free()
	var one := Tutorials.article(id)
	var kept: bool = id in Tutorials.bookmarks
	var mark := Look.button("Remove the bookmark" if kept else "Bookmark", func() -> void:
		Tutorials.bookmark(id, not kept)
		_fill()
		_show(id)
		for node: Node in _page.find_children("*", "Button", true, false):
			Look.focus(node), Look.GOLD if kept else Look.PAPER, 19 / Look.text_scale)
	mark.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var body := article(one, true)
	_page.add_child(Look.place(Look.box(Look.column([Look.scroll(body), mark], 12), Look.PAPER, 22), 0, 0, _page.size.x, _page.size.y))


## What both the pop-up and the help page show. The page has everything.
static func article(one: Dictionary, whole := false) -> VBoxContainer:
	var title := Look.wrapped(str(one["title"]).to_upper(), 32, Look.TITLE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var page := Look.column([Look.row([Look.symbol(one["icon"], 34), title], 14), Look.line()], 12)
	for words: String in one["lines"]:
		page.add_child(Look.wrapped(words, 17))
	if one.get("cost", "") != "":
		var cost := Look.wrapped(one["cost"], 16)
		cost.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.add_child(Look.box(Look.row([Look.symbol("clock", 24), cost], 12), Look.GOLD, 10, 0, 2))
	if whole:
		for words: String in one.get("more", []):
			var line := Look.wrapped(words, 15)
			line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			page.add_child(Look.row([Look.symbol("next", 15), line], 10))
	return page
