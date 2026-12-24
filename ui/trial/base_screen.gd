extends "res://ui/investigation/base_screen.gd"
## What the courtroom screens share: the header, the record of what was just said, and the jury along the bottom.

const DARK_GREEN := Color("1d6b3c")
const DARK_RED := Color("a33a28")

var _choosing_juror := ""  # the prosecutor about to read the room


func _init(main: Control) -> void:
	super(main)
	_game = main.trial
	_accent = Signs.COURT


func _last_name(id: String) -> String:
	return _entries.title(id).get_slice(" ", 1)


func _defense() -> String:
	return "Mr. " + _game.court["defense"].get_slice(" ", 1)


func _case_name() -> String:
	var line := "The State v. %s" % _entries.title(_game.defendant)
	return line if _game.charge == "" else line + ". " + _game.rules["charges"][_game.charge]["name"]


func _mood(icon: String, text: String, good: bool) -> Control:
	var color: Color = Kit.WHITE if good else Kit.GOLD
	return Kit.row([Signs.icon(icon, 16, color), Kit.label(text, 15, color)], 6)


func _side(parts: Array, width := 340) -> Control:
	var sheet := Kit.panel(_kept(Kit.column(parts, 10), "side"), Kit.PANEL, 16)
	sheet.custom_minimum_size.x = width
	return sheet


func _question(title: String, text: String) -> Control:
	return Kit.column([Kit.wrapped(title, 24, Kit.WHITE, Kit.HEAD), _text(text, 15, Kit.MUTED, Kit.BODY)], 2)


## A row of dots that explains itself.
func _count(icon: String, label: String, count: int, term: String, color := Kit.GOLD) -> Control:
	var line := PanelContainer.new()
	line.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	line.add_child(Kit.row([Signs.icon(icon, 16, Kit.WHITE), Kit.label(label, 15, Kit.MUTED), _dots(count, color) if count > 0 else Kit.label("None", 15, Kit.MUTED)], 7))
	_tips.attach(line, "term:" + term)
	return line


## The record of the last step, on paper.
func _record(entries: Array, name_ := "record") -> Control:
	var words := Kit.column(entries.map(_entry), 12)
	var sheet := Kit.panel(_kept(words, name_), Kit.PAPER, 16)
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return sheet


func _entry(entry: Dictionary) -> Control:
	var parts := []
	if entry["title"] != "":
		var lawyer: bool = entry["who"] == _game.witness and entry["who"] != "" and _game.stage in ["stand", "defense"]
		parts.append(Kit.wrapped("%s: \"%s\"" % [_last_name(_game.by), entry["title"].replace("\"", "'")] if lawyer and not entry["title"].begins_with(_game.court["defense"]) else entry["title"], 15, Kit.INK_SOFT))
	if entry["text"] != "":
		parts.append(_text(entry["text"], 17))
	if entry["tag"] != "":
		var icon := "new" if entry["tone"] == "" else "heard" if entry["tone"] == "good" else "out"
		var color := Kit.INK if entry["tone"] == "" else DARK_GREEN if entry["tone"] == "good" else DARK_RED
		parts.append(Kit.row([Signs.icon(icon, 15, color if entry["tone"] != "" else Color("c8412b")), Kit.wrapped(entry["tag"] + ".", 15, color, Kit.BOLD)], 7))
	return Kit.column(parts, 4)


# --- The jury ---


## The six, as the prosecutor who isn't on their feet sees them. That prosecutor may be wrong, and nothing here says so.
func _jury_row() -> Control:
	var who: String = _game.watcher()
	var side := Kit.column([Kit.label("What %s sees" % _last_name(who), 14, Kit.MUTED), Kit.wrapped(_game.cue if _game.cue != "" else "Six faces, giving nothing away yet.", 14, Kit.WHITE)], 2)
	side.custom_minimum_size.x = 215
	side.size_flags_horizontal = Control.SIZE_FILL
	var row := Kit.row([side], 8)
	for id: String in _game.jury:
		var doubt: int = _game.doubt_seen(who, id)
		var dots := _dots(doubt, Color("d8503c"))
		dots.add_theme_constant_override("separation", 3)
		for dot: Control in dots.get_children():
			dot.custom_minimum_size = Vector2(10, 10)
		if doubt == 0:
			dots.add_child(Kit.label("Convinced", 13, Signs.GOOD))
		dots.custom_minimum_size.y = 12
		var name_ := Kit.label(_entries.title(id).get_slice(" ", 0), 14, Kit.WHITE, Kit.BOLD)
		var words := Kit.column([Kit.row([name_] + ([Signs.icon("technique", 13)] if _game.insight.get("juror", "") == id else []), 5), dots], 5)
		words.alignment = BoxContainer.ALIGNMENT_CENTER
		var body := Kit.row([Art.portrait(id, "calm", 60, _entries.title(id)), words], 8)
		var tile: Control
		if _choosing_juror != "":
			var hit := Kit.button("", func() -> void:
				var by := _choosing_juror
				_choosing_juror = ""
				if _send({"type": "ability", "by": by, "juror": id}):
					_tips.pin(id, 0, Vector2(640, 420)), true)
			hit.set_meta("key", "juror:" + id)
			hit.accessibility_name = _entries.title(id)
			tile = _over(hit, body)
		else:
			tile = Kit.panel(body, Kit.PANEL, 6)
			_tips.attach(tile, id)
		row.add_child(Kit.wide(tile))
	return row


## The prosecutors' abilities that apply now.
func _abilities() -> Array:
	var ways := []
	for by: String in _game.prosecutors:
		if _game.ability_problem(by) != "":
			continue
		var kind: String = _game.rules["prosecutors"][by]["ability"]
		var info: Dictionary = _game.rules["court_abilities"][kind]
		var act := _action("technique", info["name"], _use_ability.bind(by, kind))
		_hit(act).tooltip_text = "%s. %s" % [_entries.title(by), info["text"]]
		ways.append(act)
	return ways


func _use_ability(by: String, kind: String) -> void:
	if kind == "read_room":
		_choosing_juror = by if _choosing_juror == "" else ""
		_build()
	else:
		_send({"type": "ability", "by": by})


## Everyone who could be called, as tiles.
func _people_grid(ids: Array, chosen: String, note: Callable, pick: Callable, columns := 5) -> Control:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	for id: String in ids:
		var said: Array = note.call(id)  # [icon, words, color] or nothing
		var words := Kit.column([Art.portrait(id, "calm", 118, _game.title_of(id)), Kit.wrapped(_game.title_of(id), 15, Kit.INK, Kit.BOLD)], 4)
		if not said.is_empty():
			words.add_child(Kit.row([Signs.icon(said[0], 13, said[2]), Kit.wrapped(said[1], 14, said[2])], 5))
		var tile := Kit.card(words, pick.bind(id), Kit.PAPER, id == chosen)
		_hit(tile).set_meta("key", "person:" + id)
		_hit(tile).accessibility_name = _game.title_of(id)
		grid.add_child(Kit.wide(tile))
	for i in range(ids.size(), columns):
		grid.add_child(Kit.wide(Control.new()))
	return grid


## How each juror voted and why, in their own words.
func _votes() -> Control:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	for vote: Dictionary in _game.votes:
		var info: Dictionary = _game.juror(vote["juror"])
		var word := "Guilty" if vote["final"] else "Not guilty"
		if vote["first"] != vote["final"]:
			word += ", after an argument"
		var color := DARK_GREEN if vote["final"] else DARK_RED
		var words := Kit.column([Kit.wrapped(info["name"], 16, Kit.INK, Kit.BOLD), Kit.row([Signs.icon("heard" if vote["final"] else "out", 15, color), Kit.label(word, 15, color, Kit.BOLD)], 6),
			Kit.wrapped("\"%s\"" % vote["reason"], 16, Kit.INK, Kit.TYPED)], 3)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(Kit.wide(Kit.panel(Kit.row([Art.portrait(vote["juror"], "calm", 90, info["name"]), words], 12), Kit.PAPER, 12), 300))
	return grid


# --- Pleas and dropping the charge ---


func _drop_button(text: String) -> Control:
	return _action("out", text, _ask_first.bind("Drop the charge?", "The State files a nolle prosequi. %s goes home, and nobody goes to trial." % _entries.title(_game.defendant), "Drop it", func() -> void: _send({"type": "drop"})))


func _plea_buttons() -> Array:
	if _game.offered:
		return []
	return _game.offers().map(func(id: String) -> Control:
		var info: Dictionary = _game.rules["charges"][id]
		return _action("talk", "Offer %s" % info["name"].to_lower(), _ask_first.bind("Make an offer?", "%s pleads guilty to %s, and there's no trial. You get one offer, and %s will read your file before answering." % [_entries.title(_game.defendant), info["name"].to_lower(), _defense()], "Make the offer", func() -> void:
			_send({"type": "offer", "charge": id}))))
