extends RefCounted
## The Case File: everything the player knows, as cards. Used by the visit, squad room and court screens.

const Kit := preload("res://ui/kit.gd")

const FILTERS := {"all": "All", "topic": "Subjects", "person": "People", "evidence": "Evidence", "statement": "Statements"}
const FILLS := {"topic": Color("dfe8e6"), "person": Color("f3dccb"), "evidence": Kit.PAPER, "statement": Color("f7f3e8")}
const WIDTH := 430


## options: filter, picked (ids), note (id -> text), usable (id -> bool), on_pick(id), on_filter(name), only_usable (optional)
static func build(game: RefCounted, options: Dictionary) -> Control:
	var tabs := Kit.row([], 4)
	for id: String in FILTERS:
		var tab := Kit.button(FILTERS[id], options["on_filter"].bind(id), false, 14)
		if options["filter"] == id:
			tab.add_theme_stylebox_override("normal", Kit.box(Kit.RAISED, 6, 7, Kit.CORAL))
		tabs.add_child(tab)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	var ids: Array = game.hand.duplicate()
	ids.reverse()  # Newest first.
	for id: String in ids:
		if options.get("only_usable", false) and not options["usable"].call(id):
			continue
		if options["filter"] in ["all", game.card(id)["kind"]]:
			grid.add_child(_card(game, id, options))
	var scroll := Kit.scroll(grid)
	scroll.name = "HandScroll"
	var side := Kit.column([Kit.row([Kit.label("Case File", 22, Kit.WHITE, Kit.HEAD), Kit.label("%d cards" % ids.size(), 15, Kit.MUTED)]), tabs, scroll], 8)
	side.custom_minimum_size.x = WIDTH
	side.size_flags_horizontal = Control.SIZE_SHRINK_END
	return side


static func _card(game: RefCounted, id: String, options: Dictionary) -> Control:
	var info: Dictionary = game.card(id)
	var usable: bool = options["usable"].call(id)
	var parts := [Kit.wrapped(info["title"], 15, Kit.INK, Kit.TYPED), Kit.wrapped(info["text"], 14, Kit.INK if usable else Kit.INK_SOFT)]
	var note: String = options["note"].call(id)
	if note != "":
		parts.append(Kit.wrapped(note, 13, Color("1f6f66") if note == "In evidence" else Color("a33a28"), Kit.BOLD))
	var fill: Color = FILLS[info["kind"]]
	var node := Kit.card(Kit.column(parts, 2), options["on_pick"].bind(id), fill if usable else fill.darkened(0.2), id in options["picked"], usable)
	node.custom_minimum_size.x = (WIDTH - 24) / 2.0
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return node


## Names of new cards and places, for a report or an answer.
static func gained(game: RefCounted, ids: Array) -> String:
	var names := ids.map(func(id: String) -> String:
		return game.data["places"][id]["name"] if game.data["places"].has(id) else game.card(id)["title"])
	return ", ".join(names)
