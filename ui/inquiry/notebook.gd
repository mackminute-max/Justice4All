extends RefCounted
## The Case File as a notebook: sections on the left, titles in the middle, one page open on the right.
## The same notebook is used to read, to choose what to ask about, and to choose what to show a jury.

const Art := preload("res://ui/inquiry/art.gd")
const Kit := preload("res://ui/kit.gd")
const Signs := preload("res://ui/inquiry/signs.gd")


## state: {section, id}, kept by the screen.
## options: kinds, usable (id -> bool, others aren't listed), marks (id -> icon names), actions (id -> Array of controls),
## height, dark (on a dark panel), picked (ids), page (false hides the open page), on_pick (id)
static func build(screen: Control, state: Dictionary, options: Dictionary) -> Control:
	var entries: RefCounted = screen._entries
	var usable: Callable = options.get("usable", func(_id: String) -> bool: return true)
	var lists := {}
	for kind: String in options["kinds"]:
		lists[kind] = entries.of_kind(kind).filter(usable)
	if not lists.has(state["section"]) or lists[state["section"]].is_empty():
		for kind: String in lists:
			if not lists[kind].is_empty():
				state["section"] = kind
				break
	if not lists.has(state["section"]):
		state["section"] = options["kinds"][0]
	var ids: Array = lists[state["section"]]
	if state["id"] not in ids:
		state["id"] = ""
	var dark: bool = options.get("dark", false)
	var side := Kit.column([], 4)
	for kind: String in lists:
		if not lists[kind].is_empty():
			side.add_child(_tab(screen, state, kind, lists[kind]))
	side.custom_minimum_size.x = 128
	var rows := Kit.column([], 3)
	for id: String in ids:
		rows.add_child(_row(screen, state, id, options, dark))
	if ids.is_empty():
		rows.add_child(Kit.wrapped("Nothing here yet.", 15, Kit.MUTED if dark else Kit.INK_SOFT))
	var list := Kit.scroll(rows)
	list.set_meta("keep", "notebook:" + state["section"])
	var parts := [side, list]
	if options.get("page", true):
		list.size_flags_stretch_ratio = 0.8
		parts.append(_page(screen, state, options))
	var book := Kit.row(parts, 12)
	book.custom_minimum_size.y = options.get("height", 0)
	book.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return book


static func _tab(screen: Control, state: Dictionary, kind: String, ids: Array) -> Control:
	var hit := Kit.button("", func() -> void:
		state["section"] = kind
		state["id"] = ""
		screen._build(), false, 15)
	hit.set_meta("key", "section:" + kind)
	hit.accessibility_name = Signs.SECTIONS[kind]
	if state["section"] == kind:
		hit.add_theme_stylebox_override("normal", Kit.box(Kit.RAISED, 6, 7, screen._accent))
	var line := [Signs.icon(kind, 16), Kit.label(Signs.SECTIONS[kind], 15, Kit.WHITE, Kit.BOLD)]
	if kind != "place" and ids.any(func(id: String) -> bool: return not screen._seen.has(id)):
		line.append_array([Kit.spacer(), Signs.icon("new", 13)])
	var tab: Control = screen._over(hit, Kit.row(line, 7))
	tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return tab


static func _row(screen: Control, state: Dictionary, id: String, options: Dictionary, dark: bool) -> Control:
	var entries: RefCounted = screen._entries
	var line := []
	if entries.number(id) > 0:
		line.append(marker(entries.number(id)))
	line.append(Kit.wrapped(entries.title(id), 15, Kit.INK, Kit.TYPED))
	for kind: String in options.get("marks", func(_id: String) -> Array: return []).call(id):
		line.append(Signs.icon(kind, 14, _on_paper(kind)))
	if not screen._seen.has(id) and entries.summary(id)["kind"] != "place":
		line.append(Signs.icon("new", 14, Color("c8412b")))
	var picked: bool = id == state["id"] or id in options.get("picked", [])
	var row := Kit.card(Kit.row(line, 7), func() -> void:
		state["id"] = id
		screen._seen[id] = true
		if options.has("on_pick"):
			options["on_pick"].call(id)
		screen._build(), Kit.PAPER if not dark else Kit.PAPER_DIM, picked)
	row.get_child(0).set_meta("key", "row:" + id)
	row.get_child(0).accessibility_name = entries.title(id)
	return row


## Icons on paper need darker colors than icons on the dark screen.
static func _on_paper(kind: String) -> Color:
	return {"broken": Color("a33a28"), "doubt": Color("a33a28"), "out": Color("a33a28"), "heard": Color("1d6b3c"), "pinned": Color("1f6f66"), "clock": Color("8a5a00"), "judge": Color("8a5a00")}.get(kind, Kit.INK_SOFT)


## The numbered tent that stands beside a thing in the picture.
static func marker(number: int, size := 15) -> Control:
	var tent := Kit.label(str(number), size, Color.BLACK, Kit.BOLD)
	tent.add_theme_stylebox_override("normal", _tent())
	return tent


static func _tent() -> StyleBoxFlat:
	var style := Kit.box(Color("ffd84d"), 2, 0, Color.BLACK)
	style.content_margin_left = 6
	style.content_margin_right = 6
	return style


static func _page(screen: Control, state: Dictionary, options: Dictionary) -> Control:
	var id: String = state["id"]
	var parts := []
	if id == "":
		parts.append(Kit.wrapped(options.get("empty", "Choose a page."), 16, Kit.INK_SOFT))
	else:
		parts = page(screen, id, options.get("marks", func(_id: String) -> Array: return []).call(id))
		var actions: Array = options.get("actions", func(_id: String) -> Array: return []).call(id)
		if not actions.is_empty():
			parts.append(Kit.flow(actions, 8))
	var scroll := Kit.scroll(Kit.column(parts, 10))
	var sheet := Kit.panel(scroll, Kit.PAPER, 16)
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet.size_flags_stretch_ratio = 1.15
	return sheet


## One page of the notebook, without its actions.
static func page(screen: Control, id: String, marks: Array = []) -> Array:
	var entries: RefCounted = screen._entries
	var info: Dictionary = entries.summary(id)
	var head := Kit.row([Signs.icon(info["kind"], 20, Kit.INK_SOFT), Kit.wrapped(info["title"], 20, Kit.INK, Kit.BOLD)], 8)
	if entries.number(id) > 0:
		head.add_child(marker(entries.number(id), 18))
	var words := Kit.column([head, screen._text(info["text"], 17, Kit.INK, Kit.TYPED, id)], 6)
	for text: String in info["rows"]:
		words.add_child(screen._text(text, 15, Kit.INK_SOFT, Kit.BODY, id))
	for kind: String in marks:
		words.add_child(Kit.row([Signs.icon(kind, 15, _on_paper(kind)), Kit.wrapped(Signs.MEANING[kind][1] + ".", 15, _on_paper(kind), Kit.BOLD)], 7))
	var parts := []
	if info["kind"] == "person":
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		parts.append(Kit.row([Art.portrait(id, screen._game.expression(id), 135, info["title"]), words], 14))
		var said: Array = entries.said_by(id)
		for statement: String in said:
			var gone: bool = screen._game.people.has(id) and statement in screen._game.people[id]["broken"]
			parts.append(Kit.row([Signs.icon("broken" if gone else "statement", 15, _on_paper("broken") if gone else Kit.INK_SOFT), screen._text(entries.card(statement)["text"], 15, Kit.INK_SOFT if gone else Kit.INK, Kit.TYPED, id)], 7))
	else:
		parts.append(words)
	return parts
