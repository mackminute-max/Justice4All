extends "res://ui/investigation/base_screen.gd"
## How it ended, what was left at the scene, and what a trial inherits. The truth waits behind a door.

const Affidavit := preload("res://src/investigation/affidavit.gd")
const Catalog := preload("res://src/io/catalog.gd")
const SceneView := preload("res://ui/investigation/scene_view.gd")

var _tab := "result"
var _area := ""
var _opened := false


func _init(main: Control) -> void:
	super(main)
	_area = _game.data["scene"]["areas"].keys()[0]


func _page() -> Control:
	var who: String = _game.ending["arrested"]
	var tabs := []
	for id: String in ["result", "photos", "court", "door"]:
		var tab := Kit.button({"result": "The case", "photos": "Scene photos", "court": "For the trial", "door": "The closed door"}[id], func() -> void:
			_tab = id
			_build(), _tab == id, 16)
		tab.set_meta("key", "tab:" + id)
		tabs.append(tab)
	tabs.append(Kit.button("Back to the start", _main.show_start, false, 16))
	if who != "":
		var court := Kit.button("Go to court", _main.go_to_court, true, 16)
		court.set_meta("key", "court")
		tabs.append(court)
	var body: Control
	match _tab:
		"photos": body = _photos()
		"court": body = _court()
		"door": body = _door()
		_: body = _result(who)
	return Kit.column([_bar("Nobody charged" if who == "" else "%s is under arrest" % _entries.title(who), "%s. %s." % [_game.data["title"], _game.time_name()], tabs), _fill(body)], 12)


func _result(who: String) -> Control:
	var parts := []
	if who == "":
		parts = [Kit.wrapped("The file goes in a drawer", 26, Kit.INK, Kit.HEAD), _text(_game.data["closed_text"], 18)]
	else:
		var last: Dictionary = _game.submitted.back()
		parts = [Kit.wrapped("The affidavit was approved", 26, Kit.INK, Kit.HEAD), _text("\n".join(last["words"]), 19)]
		for line: Dictionary in last["draft"]["lines"]:
			if line["in"]:
				parts.append(_text(Affidavit.sentence(_game, last["draft"]["subject"], line), 15))
	parts.append(Kit.wrapped("Nobody has told you if you were right." + ("" if who == "" else " The case goes to court from here, whoever it is."), 16, Kit.INK_SOFT))
	return _long_sheet(parts)


func _long_sheet(parts: Array) -> Control:
	var sheet := Kit.panel(_kept(Kit.column(parts, 12), "end:" + _tab), Kit.PAPER, 26)
	sheet.custom_minimum_size.x = 820
	sheet.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var row := Kit.row([Kit.spacer(), sheet, Kit.spacer()])
	return row


## The photos show everything that was there. The list says what was left behind, and not if it mattered.
func _photos() -> Control:
	var areas := Kit.row([], 8)
	for id: String in _game.data["scene"]["areas"]:
		var tab := Kit.button(_game.data["scene"]["areas"][id]["name"], func() -> void:
			_area = id
			_build(), _area == id, 15)
		tab.set_meta("key", "area:" + id)
		areas.add_child(tab)
	var picture := SceneView.new(_game, _area, "", [], Callable())
	picture.size_flags_stretch_ratio = 2.3
	var side := Kit.column([Kit.wrapped("Left behind here", 18, Kit.WHITE, Kit.BOLD)], 6)
	for id: String in _game.missed():
		if _game.data["items"][id]["area"] == _area:
			side.add_child(Kit.wrapped("%s. %s" % [_game.data["items"][id]["title"], "Nobody noticed it." if id not in _game.looked else "You looked at it and moved on."], 15, Kit.MUTED))
	if side.get_child_count() == 1:
		side.add_child(Kit.wrapped("Nothing.", 15, Kit.MUTED))
	return Kit.column([areas, _fill(Kit.row([picture, _kept(side, "missed")], 14))], 8)


func _court() -> Control:
	var court: Dictionary = _game.court
	var parts := [Kit.wrapped("What the trial inherits", 26, Kit.INK, Kit.HEAD)]
	var add := func(title: String, lines: Array) -> void:
		if not lines.is_empty():
			parts.append(Kit.column([Kit.wrapped(title, 17, Kit.INK, Kit.BOLD)] + lines.map(func(line: String) -> Control: return _text(line, 16, Kit.INK, Kit.BODY)), 3))
	var name_ := func(id: String) -> String: return _entries.title(id)
	add.call("On the witness list", court["witnesses"].map(name_))
	add.call("Threats", court["threats"].map(func(t: Dictionary) -> String: return "%s leaned on %s.%s" % [_name_of(t["by"]), name_.call(t["person"]), " A judge will ask about what it got you: %s." % ", ".join(t["gave"].filter(func(id: String) -> bool: return _entries.card(id)["kind"] == "statement").map(name_)) if t["gave"].any(func(id: String) -> bool: return _entries.card(id)["kind"] == "statement") else ""]))
	add.call("Bluffs", court["bluffs"].map(func(b: Dictionary) -> String:
		var after := "Nobody ever found out if it was true." if b["true"] == null else "It turned out to be true." if b["true"] else "It wasn't true."
		return "%s told %s: \"%s\" %s" % [_name_of(b["by"]), name_.call(b["person"]), b["said"].replace("\"", "'"), after]))
	var sworn := {}
	for over: Dictionary in court["overstated"]:
		sworn["%s, as \"%s\"." % [name_.call(over["card"]), _game.rules["relations"][over["rel"]]["name"].to_lower()]] = true
	add.call("Sworn, and not backed up", sworn.keys())
	add.call("Exculpatory, and left out of an affidavit", court["left_out"].map(name_))
	if parts.size() == 1:
		parts.append(Kit.wrapped("Nothing the defense could use, and nobody to call.", 16, Kit.INK_SOFT))
	return _long_sheet(parts)


func _door() -> Control:
	if not _opened:
		return _sheet([Kit.wrapped("What really happened", 26, Kit.INK, Kit.HEAD), Kit.wrapped("Behind this door is the truth, minute by minute. If you want to play it again without knowing, leave it shut.", 17, Kit.INK),
			Kit.row([_action("look", "Open the door", func() -> void:
				_opened = true
				_build())])])
	var truth: Dictionary = Catalog.load_json("res://data/investigation/%s_truth.json" % _game.setup["case"])
	var parts := [Kit.wrapped("What really happened", 26, Kit.INK, Kit.HEAD), Kit.wrapped(truth["line"], 18, Kit.INK, Kit.BOLD)]
	for entry: Array in truth["timeline"]:
		var time := Kit.label(entry[0], 15, Kit.INK_SOFT, Kit.BOLD)
		time.custom_minimum_size.x = 80
		time.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		parts.append(Kit.row([time, Kit.wrapped(entry[1], 16, Kit.INK, Kit.TYPED)], 10))
	for note: String in truth["notes"]:
		parts.append(Kit.wrapped(note, 16, Kit.INK_SOFT))
	return _long_sheet(parts)
