extends RefCounted
## The player's own flags on things in the lists, what color and symbol each one is, and the sorting and filtering built on them.
## Flags are notes. Nothing in the rules reads them, apart from the statement stances that were already there.

const Look := preload("res://ui/look/look.gd")

## A flag is one of these keys, whatever it's called on a particular kind of thing. "lab" and "back" aren't set by anybody: they're where a piece of evidence stands.
const COLORS := {"yes": Color("75BF85"), "no": Color("B8ACCB"), "bad": Color("DE282C"), "witness": Color("7A9BC7"), "lab": Color("F6B86E"), "back": Color("75C7E1")}
const SYMBOLS := {"yes": "check", "no": "no", "bad": "bang", "witness": "eye", "lab": "hourglass", "back": "flask"}
const ORDER := ["bad", "yes", "witness", "back", "lab", "", "no"]  # by relevance
const STANCES := {"believed": "yes", "doubted": "no", "contradicted": "bad"}
const SORTS := {"usual": "Suggested", "by": "Who said it", "old": "Oldest first", "new": "Newest first", "abc": "A to Z", "flag": "Relevance"}


## What each flag is called on one kind of card. Empty for a kind that can't be flagged.
static func choices(kind: String) -> Dictionary:
	match kind:
		"statement": return {"yes": "Believed", "no": "Doubted", "bad": "Contradicted"}
		"person": return {"yes": "Involved", "no": "Not involved", "witness": "Witness"}
		"evidence", "topic", "personal": return {"yes": "Relevant", "no": "Irrelevant"}
	return {}


static func name_of(key: String, kind: String) -> String:
	if key == "lab":
		return "At the lab"
	if key == "back":
		return "Lab results back"
	return choices(kind).get(key, "")


static func _kind(inv: RefCounted, id: String) -> String:
	return "" if inv.data["places"].has(id) or not inv.data["cards"].has(id) else str(inv.card(id)["kind"])


## The player's flag on a card, or "".
static func of(inv: RefCounted, id: String) -> String:
	if _kind(inv, id) == "statement":
		return STANCES.get(inv.stances.get(id, ""), "")
	return inv.flags.get(id, "")


static func lab_of(inv: RefCounted, id: String) -> String:
	if not inv.is_item(id):
		return ""
	if id in inv.waiting_at_lab():
		return "lab"
	return "back" if inv.reports.has(id) or inv.results.has(id) else ""


## {kind, flag, lab} of a card.
static func state(inv: RefCounted, id: String) -> Dictionary:
	return {"kind": _kind(inv, id), "flag": of(inv, id), "lab": lab_of(inv, id)}


## The command that flags a card, or takes the flag off if it's already the one.
static func command(inv: RefCounted, id: String, key: String) -> Dictionary:
	var value := "" if of(inv, id) == key else key
	if _kind(inv, id) == "statement":
		return {"type": "stance", "statement": id, "value": "" if value == "" else STANCES.find_key(value)}
	return {"type": "flag", "card": id, "value": value}


## The color something is painted: the player's flag, and until there is one, where the lab is with it.
static func fill(state_: Dictionary) -> Color:
	var key: String = state_["flag"] if state_["flag"] != "" else state_["lab"]
	return COLORS.get(key, Look.PAPER)


static func matches(state_: Dictionary, filter: String) -> bool:
	return state_["lab" if filter in ["lab", "back"] else "flag"] == filter


## A symbol in a circle.
static func badge(key: String, side := 20.0, fill_ := Look.PAPER) -> Control:
	var circle := StyleBoxFlat.new()
	circle.bg_color = fill_
	circle.border_color = Look.INK
	circle.set_border_width_all(2)
	circle.set_corner_radius_all(int(side / 2) + 1)
	circle.set_content_margin_all(side * 0.18)
	var node := PanelContainer.new()
	node.add_theme_stylebox_override("panel", circle)
	node.add_child(Look.symbol(SYMBOLS[key], side * 0.64))
	node.custom_minimum_size = Vector2(side, side)
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	node.size_flags_horizontal = Control.SIZE_SHRINK_END
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


## The symbols a list entry carries: its flag, and the lab's, which stays after it's been flagged.
static func badges(state_: Dictionary, side := 20.0) -> Control:
	var out := Look.column([], 2)
	out.size_flags_horizontal = Control.SIZE_SHRINK_END
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if state_["flag"] != "":
		out.add_child(badge(state_["flag"], side))
	if state_["lab"] != "":
		out.add_child(badge(state_["lab"], side if state_["flag"] == "" else side * 0.85))
	return out


## The open entry of a list slides toward where its details are, and the others stay back.
static func slid(node: Control, open: bool) -> Control:
	var holder := MarginContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.mouse_filter = Control.MOUSE_FILTER_PASS
	holder.add_theme_constant_override("margin_left", 0 if open else 12)
	holder.add_theme_constant_override("margin_right", 12 if open else 0)
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.add_child(node)
	return holder


## `how` is one of SORTS. `info` gives {flag, lab, title, by} for an id. The order the ids come in is the order they were added.
static func sorted(ids: Array, how: String, info: Callable, first_speaker := "") -> Array:
	var out := ids.duplicate()
	match how:
		"new": out.reverse()
		"abc", "flag":
			var rows := []
			for i in ids.size():
				var got: Dictionary = info.call(ids[i])
				var rank: int = ORDER.find(got["flag"] if got["flag"] != "" else got["lab"]) if how == "flag" else 0
				rows.append([rank, str(got["title"]).to_lower() if how == "abc" else "", i, ids[i]])
			rows.sort()
			out = rows.map(func(row: Array) -> String: return row[3])
		"by":
			var speakers := [first_speaker] if first_speaker != "" else []
			for id: String in ids:
				if info.call(id)["by"] not in speakers:
					speakers.append(info.call(id)["by"])
			out = []
			for who: String in speakers:
				out.append_array(ids.filter(func(id: String) -> bool: return info.call(id)["by"] == who))
	return out


## The sort button and the filters above a list.
## `memory` is {open} and is kept by the caller between redraws. `how` is the sort in use. `filters` is [{key, count, name}].
static func tools(memory: Dictionary, how: String, sorts: Array, filters: Array, filter: String, sort_to: Callable, filter_to: Callable, redraw: Callable, across := false) -> Control:
	var sort_button := Look.button("Sort: %s" % SORTS[how], func() -> void:
		memory["open"] = not memory.get("open", false)
		redraw.call(), Look.PAPER, 15 / Look.text_scale)
	var chips := Look.row([], 3)
	for one: Dictionary in filters:
		var key: String = one["key"]
		var chip := Look.button("", func() -> void: filter_to.call("" if filter == key else key), Look.TEAL if filter == key else Look.PAPER, 12 / Look.text_scale)
		var inside := Look.row([badge(key, 18, COLORS[key]), Look.label(str(one["count"]), 13 / Look.text_scale, Look.TITLE)], 2)
		chip.add_child(Look.place(inside, 4, 4))
		chip.custom_minimum_size = Vector2(41, 27)
		chip.disabled = one["count"] == 0 and filter != key
		chip.tooltip_text = "%s: %d" % [one["name"], one["count"]]
		chip.accessibility_name = chip.tooltip_text
		chips.add_child(chip)
	var out: BoxContainer = Look.row([], 14) if across else Look.column([], 5)
	out.add_child(sort_button)
	if memory.get("open", false):
		# Two to a row where there's only room down the side, so the list stays in view.
		var options := GridContainer.new()
		options.columns = sorts.size() if across else 2
		for one: String in sorts:
			options.add_child(Look.button(SORTS[one], func() -> void:
				memory["open"] = false
				sort_to.call(one), Look.TEAL if one == how else Look.PAPER, 13 / Look.text_scale))
		out.add_child(options)
	if not filters.is_empty() and not memory.get("open", false):
		out.add_child(chips)
	return out
