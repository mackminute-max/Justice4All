extends Control
## The Case File, laid out as in the mockup: a big sheet on the left, the open folder in the middle and the list on the right.
## It draws whatever it's given, so the investigation and the courtroom share it.
##
## lines: three typed lines for the header. tabs: [{name, ids}]. entry: id -> {kicker, title, number, panel, picture: area -> a Control, text, notes: [String], from: a few words under its name in the list}.
## The ids of a tab come in the order they were added.
## flags: id -> {kind, flag, lab}, see flags.gd. mark: id -> "" or a symbol's name. actions: id -> [{text, fill, call, why}], where a reason means it can't be used. left: a Control about 600 by 570.

signal closed

const Flags := preload("res://ui/look/flags.gd")
const Look := preload("res://ui/look/look.gd")
const Panel_ := preload("res://ui/look/panel.gd")

var title := "Case File"
var lines: Array = []
var tabs: Array = []
var entry: Callable
var mark: Callable
var flags: Callable
var flag_to := Callable()  # (id, key): the player pressed one of the flags on a page
var sorts := {}  # tab name -> the sort last used on it. The caller saves it.
var sorts_changed := Callable()
var memory := {}  # {filters: {tab: key}, only: whose statements, open}. The caller keeps it while the file stays open.
var first_speaker := ""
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
	var ids: Array = _shown()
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
			memory["only"] = ""
			memory["open"] = false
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
	var state: Dictionary = flags.call(_open)
	if state["flag"] != "" or state["lab"] != "":
		var said := Look.row([], 6)
		for key: String in [state["flag"], state["lab"]]:
			if key != "":
				said.add_child(Flags.badge(key, 20, Flags.COLORS[key]))
				said.add_child(Look.label(Flags.name_of(key, state["kind"]), 12.5))
		page.add_child(said)
	if not info.get("panel", {}).is_empty():
		page.add_child(Panel_.make(info["panel"], Vector2(331, 170)))
	if info.has("picture"):
		page.add_child(info["picture"].call(Vector2(331, 214)))
	page.add_child(words.call(_open, info["text"]) if words.is_valid() else Look.wrapped(info["text"], 15))
	for note: String in info.get("notes", []):
		if note != "":
			page.add_child(Look.line())
			page.add_child(Look.wrapped(note, 13.5))
	var said := _said_by(_open)
	if state["kind"] == "person" and said > 0:
		var who := _open
		page.add_child(_action({"text": "See their statements", "call": func() -> void: _only(who)}))
	if flag_to.is_valid():
		var choices := Flags.choices(state["kind"])
		for key: String in choices:
			var shown: String = {"yes": "I believe it", "no": "I doubt it", "bad": "It's contradicted"}[key] if state["kind"] == "statement" else choices[key]
			var id := _open
			var button: Button = _action({"text": shown, "fill": Flags.COLORS[key] if state["flag"] == key else Look.PAPER, "call": func() -> void: flag_to.call(id, key)})
			var sign_ := Flags.badge(key, 24, Flags.COLORS[key])
			button.add_child(Look.place(sign_, 290, 6, 24, 24))
			page.add_child(button)
	for action: Dictionary in actions.call(_open):
		var button := _action(action)
		button.disabled = action.get("why", "") != ""
		page.add_child(button)
		if action.get("why", "") != "":
			page.add_child(Look.wrapped(action["why"], 12.5))
	add_child(Look.place(Look.scroll(page), 672, 134, 346, 520))


func _action(action: Dictionary) -> Button:
	var button := Look.button(action["text"], action.get("call", func() -> void: pass), action.get("fill", Look.PAPER), 20)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return button


# --- Sorting and filtering ---


func _info(id: String) -> Dictionary:
	var state: Dictionary = flags.call(id)
	var info: Dictionary = entry.call(id)
	return state.merged({"title": info["title"], "by": info.get("from", "")})


func _how() -> String:
	var name_: String = tabs[_tab]["name"]
	return sorts.get(name_, "by" if name_ == "Statements" else "old")


func _filter() -> String:
	return memory.get("filters", {}).get(tabs[_tab]["name"], "")


## The tab's ids, sorted and filtered. The open page stays on the list even if it no longer fits the filter.
func _shown() -> Array:
	var ids: Array = tabs[_tab]["ids"]
	var only: String = memory.get("only", "")
	if only != "" and tabs[_tab]["name"] == "Statements":
		ids = ids.filter(func(id: String) -> bool: return entry.call(id).get("from", "") == only)
	var filter := _filter()
	if filter != "":
		ids = ids.filter(func(id: String) -> bool: return id == _open or Flags.matches(flags.call(id), filter))
	return Flags.sorted(ids, _how(), _info, first_speaker)


func _statements() -> int:
	for i in tabs.size():
		if tabs[i]["name"] == "Statements":
			return i
	return -1


## How many statements the person on this page has on the Statements tab.
func _said_by(person: String) -> int:
	var i := _statements()
	if i < 0 or flags.call(person)["kind"] != "person":
		return 0
	var name_: String = entry.call(person)["title"]
	return tabs[i]["ids"].filter(func(id: String) -> bool: return entry.call(id).get("from", "") == name_).size()


func _only(person: String) -> void:
	memory["only"] = entry.call(person)["title"]
	memory.get("filters", {}).erase("Statements")
	_tab = _statements()
	_open = ""
	_build()


func _tools() -> Control:
	var name_: String = tabs[_tab]["name"]
	var all: Array = tabs[_tab]["ids"]
	var only: String = memory.get("only", "") if name_ == "Statements" else ""
	if only != "":
		all = all.filter(func(id: String) -> bool: return entry.call(id).get("from", "") == only)
	var states: Array = all.map(func(id: String) -> Dictionary: return flags.call(id))
	var filters := []
	var kinds := {}
	for state: Dictionary in states:
		kinds[state["kind"]] = true
	var keys := []
	for kind: String in kinds:
		for key: String in Flags.choices(kind):
			if key not in keys:
				keys.append(key)
	if "evidence" in kinds:
		keys.append_array(["lab", "back"])
	for key: String in keys:
		var names := []
		for kind: String in kinds:
			var word := Flags.name_of(key, kind)
			if word != "" and word not in names:
				names.append(word)
		filters.append({"key": key, "count": states.filter(Flags.matches.bind(key)).size(), "name": " / ".join(names)})
	var choices := ["old", "new", "abc"]
	if not keys.is_empty():
		choices.append("flag")
	if name_ == "Statements":
		choices.push_front("by")
	var tools := Flags.tools(memory, _how(), choices, filters, _filter(), func(how: String) -> void:
		sorts[name_] = how
		if sorts_changed.is_valid():
			sorts_changed.call()
		_build(), func(key: String) -> void:
		var chosen: Dictionary = memory.get("filters", {})
		chosen[name_] = key
		memory["filters"] = chosen
		_open = ""
		_build(), _build)
	if only != "":
		var clear := Look.button("Only %s  x" % only.get_slice(" ", 0), func() -> void:
			memory["only"] = ""
			_build(), Look.TEAL, 15 / Look.text_scale)
		clear.accessibility_name = "Show everybody's statements"
		tools.add_child(clear)
	return tools


func _list(ids: Array) -> void:
	add_child(Look.place(Look.box(null, Look.PAPER, 0), 1052, 102, 210, 604))
	add_child(Look.place(Look.title(tabs[_tab]["name"], 26 / Look.text_scale), 1064, 106))
	var tools := _tools()
	add_child(Look.place(tools, 1062, 144))
	tools.reset_size()
	var top := 144 + tools.get_combined_minimum_size().y + 2
	var list := Look.column([], 7)
	var chosen: Button
	for id: String in ids:
		var info: Dictionary = entry.call(id)
		var state: Dictionary = flags.call(id)
		var words := Look.row([], 5)
		if int(info.get("number", 0)) > 0:
			words.add_child(Look.marker(info["number"], 22, info.get("floor", false)))
		var name_ := Look.column([Look.wrapped(info["title"], 12)], 1)
		name_.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if info.get("from", "") != "":
			name_.add_child(Look.label(info["from"], 10.5))
		words.add_child(name_)
		var sign_: String = mark.call(id)
		if sign_ != "":
			words.add_child(Look.symbol(sign_, 12 if sign_ == "dot" else 15))
		if state["flag"] != "" or state["lab"] != "":
			words.add_child(Flags.badges(state, 19))
		var card := Look.card(words, func() -> void:
			_open = id
			_build(), Flags.fill(state), 6)
		card.accessibility_name = info["title"]
		list.add_child(Flags.slid(card, id == _open))
		if id == _open:
			chosen = card
	if ids.is_empty():
		list.add_child(Look.wrapped("Nothing flagged that way.", 12.5))
	for more: Dictionary in extra:
		list.add_child(Look.button(more["text"], more["call"], Look.CORAL, 18))
	var scroller := Look.scroll(list)
	add_child(Look.place(scroller, 1055, top, 203, 702 - top))
	if chosen != null:
		Look.focus(chosen)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


## What's here that may be new to the player. See tutorials.gd.
func lessons() -> Array:
	return ["case_file"] + (["board"] if left_title == "The board" else [])
