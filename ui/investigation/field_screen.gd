extends "res://ui/investigation/base_screen.gd"
## Away from the desk: the roles, the search and the interviews. The tabs switch between the two partners at any time.

const SceneView := preload("res://ui/investigation/scene_view.gd")

var _who := ""  # the partner the player is looking through
var _area := ""
var _item := ""
var _topic := "t_robbery"
var _list := {"section": "topic", "id": ""}
var _picking := false  # choosing which statement to confront
var _earlier := false
var _ending := ""  # the person whose interview is being wrapped up
var _wrapping := false  # looking over the marked items before leaving
var _roles := {}
var _shown_leads := {}
var _shown_finds := {}
var _line_label: Label


func _init(main: Control) -> void:
	super(main)
	_who = _game.setup["detectives"][0]
	if _game.phase == "scene":
		for by: String in _game.roles:
			if _game.roles[by] == "canvass":
				_who = by
	elif _game.phase == "talk":
		_who = _game.talks.keys()[0]
	_area = _game.data["scene"]["areas"].keys()[0]


func _page() -> Control:
	if _game.phase in ["briefing", "scene"] and _game.roles.is_empty():
		return _choose_roles()
	if _wrapping:
		return _wrap_up()
	if _ending != "":
		return _wrap_interview()
	var title: String
	var extra := []
	if _game.phase == "scene":
		title = _game.data["places"][_game.data["scene"]["place"]]["name"]
		extra = [_action("done", "Wrap up the scene", func() -> void:
			_wrapping = true
			_build())]
	else:
		title = "Interrogation room" if _game.custody else _game.data["people"][_game.talks[_who]]["place"]
	return Kit.column([_bar(title, _game.time_name(), extra), _tabs(), _fill(_body())], 10)


func _body() -> Control:
	if _game.phase == "scene" and _game.roles[_who] == "search":
		return _search()
	var person: String = _game.talks.get(_who, "")
	return _choose_person() if person == "" else _interview(person)


# --- The partners ---


func _choose_roles() -> Control:
	var tiles := Kit.row([], 16)
	for id: String in _game.setup["detectives"]:
		var picks := Kit.column([], 6)
		for role: String in ["canvass", "search"]:
			var pick := Kit.button("Canvassing Witnesses" if role == "canvass" else "Working the Scene", func() -> void:
				_roles[id] = role
				_build(), _roles.get(id, "") == role, 17)
			pick.set_meta("key", "role:%s:%s" % [id, role])
			picks.add_child(pick)
		tiles.add_child(Kit.wide(Kit.panel(Kit.row([Art.portrait(id, "calm", 130, _name_of(id)), Kit.wide(Kit.column([Kit.wrapped(_name_of(id), 20, Kit.INK, Kit.BOLD), Kit.wrapped(Signs.capital(_game.detective(id)["personality"]), 15, Kit.INK_SOFT), picks], 6))], 14), Kit.PAPER_DIM, 14)))
	var begin := Kit.button("Go in", func() -> void: _send({"type": "roles", "roles": _roles.duplicate()}), true, 20)
	begin.disabled = _roles.size() < 2
	var first: bool = _game.phase == "briefing"
	return Kit.column([_bar(_game.data["places"][_game.data["scene"]["place"]]["name"], _game.time_name()), _sheet([
		Kit.wrapped("The scene" if first else "The scene, held for the afternoon", 24, Kit.INK, Kit.HEAD), _text(_game.data["scene"]["arrival"], 18),
		Kit.wrapped("Give each partner a role. One talks to the people here, the other goes over the place. Both can do the same.", 16, Kit.INK_SOFT),
		tiles, Kit.row([begin])], 940)], 10)


func _tabs() -> Control:
	var line := Kit.row([], 10)
	for id: String in _game.setup["detectives"]:
		if _game.phase == "talk" and not _game.talks.has(id):
			continue
		var doing := ""
		var note := ""
		if _game.phase == "scene" and _game.roles[id] == "search":
			doing = "Working the Scene"
			var fresh: Array = _game.leads.keys().filter(func(item: String) -> bool: return item not in _game.looked and not _shown_leads.has(item))
			if not fresh.is_empty() and id != _who:
				note = "Somewhere to look: %s" % _game.data["items"][fresh.back()]["where"]
		else:
			var person: String = _game.talks.get(id, "")
			doing = "Canvassing Witnesses" if person == "" else "With %s" % _entries.title(person)
			if _game.phase == "scene" and id != _who and _game.looked.any(func(item: String) -> bool: return not _shown_finds.has(item)):
				note = "Something new to ask about"
		var hit := Kit.button("", func() -> void:
			_who = id
			_picking = false
			_build(), false, 15)
		hit.set_meta("key", "partner:" + id)
		hit.accessibility_name = _name_of(id)
		if id == _who:
			hit.add_theme_stylebox_override("normal", Kit.box(Kit.RAISED, 6, 7, _accent))
		var words := Kit.column([Kit.label(_name_of(id), 16, Kit.WHITE, Kit.BOLD), Kit.label(doing, 14, Kit.MUTED)], 0)
		var parts := [Art.portrait(id, "calm", 42, _name_of(id)), words]
		if note != "":
			parts.append(Kit.row([Signs.icon("new", 16), Kit.label(note, 14, Signs.NEW, Kit.BOLD)], 6))
		line.add_child(_over(hit, Kit.row(parts, 10)))
	return line


func _ability(person := "") -> Array:
	if _game.ability_problem(_who, person) != "":
		return []
	var kind: String = _game.detective(_who)["ability"]
	var info: Dictionary = _game.rules["abilities"][kind]
	var act := _action("technique", info["name"], func() -> void:
		if not _send({"type": "ability", "by": _who}):
			_toast(_first_name(_who) + (" doesn't see anything out of place right now." if info["at"] == "scene" else " has nothing to go on yet.")))
	_hit(act).tooltip_text = info["text"]
	return [act]


func _toast(text: String) -> void:
	var note := Kit.label(text, 16, Kit.INK, Kit.BOLD)
	note.add_theme_stylebox_override("normal", Kit.box(Kit.GOLD, 4, 10))
	note.position = Vector2(size.x / 2 - 180, 74)
	add_child(note)
	var fade := note.create_tween()
	fade.tween_interval(2.5)
	fade.tween_callback(note.queue_free)


# --- Working the scene ---


func _search() -> Control:
	var areas := Kit.row([], 8)
	for id: String in _game.data["scene"]["areas"]:
		var fresh: bool = _game.leads.keys().any(func(item: String) -> bool: return item not in _game.looked and _game.data["items"][item]["area"] == id)
		var tab := Kit.button("", func() -> void:
			_area = id
			_item = ""
			_build(), false, 16)
		tab.set_meta("key", "area:" + id)
		if id == _area:
			tab.add_theme_stylebox_override("normal", Kit.box(Kit.RAISED, 6, 7, _accent))
		areas.add_child(_over(tab, Kit.row([Kit.label(_game.data["scene"]["areas"][id]["name"], 16, Kit.WHITE, Kit.BOLD)] + ([Signs.icon("new", 14)] if fresh else []), 6)))
	for item: String in _game.leads:
		_shown_leads[item] = true
	var opened: Array = _game.leads.keys().filter(func(item: String) -> bool: return item not in _game.looked)
	var pointed: Array = _game.flagged.get("scene", [])
	var picture := SceneView.new(_game, _area, _item, opened + pointed.filter(func(id: String) -> bool: return not _game.marked.has(id)), func(id: String) -> void:
		_item = id
		if id not in _game.looked:
			_send({"type": "look", "item": id})
		else:
			_build())
	picture.size_flags_stretch_ratio = 2.5
	var side := Kit.column([], 10)
	if _item == "":
		if opened.is_empty():
			side.add_child(Kit.wrapped("Click a thing to look at it closely.", 16, Kit.MUTED))
		for id: String in opened:
			side.add_child(Kit.row([Signs.icon("new", 16), Kit.wrapped("%s gives you somewhere to look: %s." % [_source(_game.leads[id]), _game.data["items"][id]["where"]], 16, Kit.WHITE)], 8))
		for id: String in pointed:
			side.add_child(Kit.wrapped("%s stops by the %s. \"That doesn't belong.\"" % [_first_name(_who), _entries.title(id).to_lower()], 16, Kit.GOLD))
	else:
		side.add_child(_closer())
	for act: Control in _ability():
		side.add_child(act)
	var sheet := _kept(side, "side")
	return Kit.column([areas, _fill(Kit.row([picture, sheet], 14))], 8)


func _source(id: String) -> String:
	var by: String = _entries.card(id).get("by", "")
	return "What %s said" % _entries.title(by) if by != "" else _entries.title(id)


func _closer() -> Control:
	var on: bool = _game.marked.has(_item)
	var head := Kit.row([Kit.wrapped(_entries.title(_item), 20, Kit.INK, Kit.BOLD)], 8)
	if on:
		head.add_child(Notebook.marker(_game.number(_item), 17))
	return Kit.panel(Kit.column([head, _text(_entries.card(_item)["text"], 18),
		_action("evidence", "Take the marker away" if on else "Mark it as evidence", func() -> void: _send({"type": "mark", "item": _item, "on": not on}), not on)], 10), Kit.PAPER, 16)


## Before leaving, the player goes over what is marked. The lab says roughly how long, and nothing else.
func _wrap_up() -> Control:
	var areas := Kit.row([], 14)
	for area: String in _game.data["scene"]["areas"]:
		var list := Kit.column([Kit.label(_game.data["scene"]["areas"][area]["name"], 17, Kit.INK, Kit.BOLD)], 5)
		for id: String in _game.looked:
			if _game.data["items"][id]["area"] != area:
				continue
			var on: bool = _game.marked.has(id)
			var tile := Kit.card(Kit.row(([Notebook.marker(_game.number(id), 14)] if on else []) + [Kit.wrapped(_entries.title(id), 15, Kit.INK if on else Kit.INK_SOFT)], 6),
				func() -> void: _send({"type": "mark", "item": id, "on": not on}), Kit.PAPER.lightened(0.3) if on else Kit.PAPER_DIM)
			_hit(tile).set_meta("key", "wrap:" + id)
			list.add_child(tile)
		if list.get_child_count() == 1:
			list.add_child(Kit.wrapped("Nobody has looked at anything here.", 14, Kit.INK_SOFT))
		areas.add_child(Kit.wide(list))
	var parts := [Kit.wrapped("Before you go", 26, Kit.INK, Kit.HEAD), _text("Forensics collects what has a marker. The rest is swept up and gone. Click a thing to change your mind.", 16, Kit.INK, Kit.BODY), areas,
		Kit.row([Signs.icon("lab", 20, Kit.INK), Kit.wrapped(_game.lab_word(), 17, Kit.INK, Kit.TYPED)], 8)]
	for person: String in _game.data["scene"]["people"]:
		if not _game.people.has(person):
			parts.append(Kit.row([Signs.icon("person", 16, Kit.INK_SOFT), Kit.wrapped("Nobody has talked to %s." % _entries.title(person), 15, Kit.INK_SOFT)], 7))
		elif person in _game.talks.values():
			parts.append(Kit.row([Signs.icon("person", 16, Kit.INK_SOFT), Kit.wrapped("You're still in the middle of talking to %s." % _entries.title(person), 15, Kit.INK_SOFT)], 7))
	var ways := [_action("done", "Release the scene", func() -> void: _send({"type": "release"}), true)]
	if _game.block % 2 == 0:
		var hold := _action("clock", "Hold it for the afternoon", func() -> void: _send({"type": "hold"}))
		_hit(hold).tooltip_text = "Stay for another block. You can give out the roles again."
		ways.append(hold)
	ways.append(Kit.button("Keep working", func() -> void:
		_wrapping = false
		_build(), false, 16))
	parts.append(Kit.row(ways, 10))
	return Kit.column([_bar("Wrap up the scene", _game.time_name()), _sheet(parts, 1080)], 10)


# --- Talking ---


func _choose_person() -> Control:
	var tiles := Kit.row([], 14)
	for id: String in _game.data["scene"]["people"]:
		var over: bool = id in _game.closed or _game.people.has(id) and _game.people[id]["lawyer"]
		var parts := [Art.portrait(id, _game.expression(id), 220, _entries.title(id)), Kit.wrapped(_entries.title(id), 20, Kit.INK, Kit.BOLD), Kit.wrapped(_entries.card(id)["text"], 15, Kit.INK_SOFT)]
		if over:
			parts.append(Kit.wrapped("You've finished with them for now.", 15, Kit.INK, Kit.BOLD))
		var tile := Kit.card(Kit.column(parts, 6), func() -> void:
			_seen[id] = true
			_send({"type": "approach", "detective": _who, "person": id}), Kit.PAPER_DIM if over else Kit.PAPER, false, not over)
		_hit(tile).set_meta("key", "person:" + id)
		_hit(tile).accessibility_name = _entries.title(id)
		tile.custom_minimum_size.x = 300
		tiles.add_child(tile)
	return Kit.column([Kit.wrapped("Who does %s talk to?" % _first_name(_who), 18, Kit.WHITE, Kit.BOLD), tiles], 12)


func _interview(person: String) -> Control:
	for item: String in _game.looked:
		_shown_finds[item] = true
	var silent: bool = _game.is_silent(person)
	var left := Kit.column([Art.portrait(person, _game.expression(person), 236, _entries.title(person)), Kit.wrapped(_entries.title(person), 20, Kit.WHITE, Kit.BOLD)], 8)
	for by: String in _game.talks:
		if _game.talks[by] == person:
			left.add_child(_reading(by, person))
	for act: Control in _ability(person):
		left.add_child(act)
	left.add_child(_action("done", "End the interview", func() -> void:
		_ending = person
		_build(), silent))
	var side := _kept(left, "person")
	side.custom_minimum_size.x = 220
	side.size_flags_horizontal = Control.SIZE_FILL
	var middle := Kit.column([_answers(person)] + ([] if silent else [_ways(person)]), 10)
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := [side, middle]
	if not silent:
		var flagged: Array = _game.flagged.get(person, [])
		var book := Notebook.build(self, _list, {"kinds": ["topic", "person", "evidence", "statement"], "dark": true, "page": false, "picked": [_topic],
			"usable": func(id: String) -> bool: return id != person,
			"marks": func(id: String) -> Array: return _marks(id, flagged), "on_pick": func(id: String) -> void:
			_topic = id
			_picking = false})
		book.custom_minimum_size.x = 400
		row.append(book)
	return Kit.row(row, 14)


func _marks(id: String, flagged: Array) -> Array:
	var out := []
	if id in flagged:
		out.append("technique")
	if _game.is_item(id) and _game.released and not _game.results.has(id):
		out.append("sent")
	var played: Dictionary = _game.people[_game.talks[_who]]["played"]
	if ["ask", "pin"].all(func(verb: String) -> bool: return played.has("%s:%s:" % [verb, id])):
		out.append("asked")
	var by: String = _entries.card(id).get("by", "")
	if by != "" and id in _game.people.get(by, {}).get("broken", []):
		out.append("broken")
	return out


## What one detective believes. It may be wrong, and nothing here says so.
func _reading(by: String, person: String) -> Control:
	var read: Dictionary = _game.reading(by, person)
	var parts := [Kit.label("What %s sees" % _first_name(by), 14, Kit.MUTED)]
	for key: String in ["patience", "law"]:
		var line := PanelContainer.new()
		line.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		line.add_child(Kit.row([Signs.icon("clock" if key == "patience" else "judge", 17, Kit.WHITE), _dots(read[key], Color("d8503c") if key == "patience" else Kit.GOLD)], 7))
		_tips.attach(line, "term:patience" if key == "patience" else "term:lawyer threshold")
		parts.append(line)
	return Kit.panel(Kit.column(parts, 5), Kit.PANEL, 9)


func _answers(person: String) -> Control:
	var words := Kit.column([], 12)
	var log: Array = _game.people[person]["log"].filter(func(entry: Dictionary) -> bool: return entry["block"] == _game.block)
	if log.is_empty():
		if _game.custody:
			words.add_child(_text("%s reads them their rights, one line at a time. They sign the card." % _first_name(_game.talks.keys()[0]), 17, Kit.INK_SOFT, Kit.BODY))
		words.add_child(_text(_game.data["people"][person]["look_custody" if _game.custody else "look"], 18, Kit.INK, Kit.TYPED, person))
	else:
		for entry: Dictionary in log if _earlier else [log.back()]:
			words.add_child(_entry(entry))
	if log.size() > 1:
		words.add_child(Kit.row([Kit.button("Only the latest" if _earlier else "Earlier answers", func() -> void:
			_earlier = not _earlier
			_build(), false, 14)]))
	var sheet := Kit.panel(_kept(words, "answers"), Kit.PAPER, 18)
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return sheet


func _entry(entry: Dictionary) -> Control:
	var parts := []
	if entry["said"] != "":
		parts.append(Kit.wrapped("%s: \"%s\"" % [_first_name(entry["by"]), entry["said"].replace("\"", "'")], 15, Kit.INK_SOFT))
	parts.append(_text(entry["text"], 18))
	if entry["cue"] != "":
		parts.append(_text(entry["cue"], 18))
	if entry["tag"] == "broke":
		parts.append(Kit.row([Signs.icon("broken", 16, Color("1d6b3c")), Kit.wrapped("They've changed their story.", 15, Color("1d6b3c"), Kit.BOLD)], 7))
	if not entry["gives"].is_empty():
		parts.append(_new_things(entry["gives"]) if entry["tag"] != "ability" else LinkText.items(_tips, entry["gives"], 16, Color("8a5a00")))
	return Kit.column(parts, 7)


## The six actions, always all of them. Pointing at one shows the exact words.
func _ways(person: String) -> Control:
	if _topic not in _game.topics() or _topic == person:
		_topic = "t_robbery"
	_line_label = Kit.wrapped("", 16, Kit.WHITE, Kit.TYPED)
	_line_label.custom_minimum_size.y = 62
	var info: Dictionary = _entries.card(_topic)
	var about := Kit.row([Signs.icon(_entries.summary(_topic)["kind"], 17), Kit.wrapped(info["title"], 17, Kit.WHITE, Kit.BOLD)], 8)
	if _picking:
		var stories := Kit.column([], 5)
		for id: String in _game.standing(person):
			stories.add_child(_speaking(_line_button(_entries.card(id)["text"], _confront.bind(id), "story:" + id), "confront", id))
		stories.add_child(_speaking(_line_button("Nothing in particular. Just tell them they're lying.", _confront.bind(""), "story:"), "confront", ""))
		var list := _kept(stories, "stories")
		list.custom_minimum_size.y = 150
		_say("confront", "")
		return Kit.panel(Kit.column([Kit.wrapped("Which thing they said doesn't fit?", 16, Signs.INVESTIGATION, Kit.BOLD), list, _line_label, Kit.row([Kit.button("Never mind", func() -> void:
			_picking = false
			_build(), false, 15)])], 8), Kit.PANEL, 14)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for verb: String in _game.VERBS:
		var act: Dictionary = _game.rules["verbs"][verb]
		var button := _action(act["icon"], act["name"], _act.bind(verb, person))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_hit(button).set_meta("key", "verb:" + verb)
		_hit(button).tooltip_text = act["text"]
		grid.add_child(_speaking(button, verb, ""))
	_say("ask", "")
	return Kit.panel(Kit.column([about, _text(_game.text_of(_topic), 15, Kit.MUTED, Kit.BODY, _topic), _line_label, grid], 8), Kit.PANEL, 14)


func _speaking(control: Control, verb: String, statement: String) -> Control:
	var hit := _hit(control)
	hit.mouse_entered.connect(_say.bind(verb, statement))
	hit.focus_entered.connect(_say.bind(verb, statement))
	return control


func _say(verb: String, statement: String) -> void:
	_line_label.text = "\"%s\"" % _game.line(_who, verb, _topic, statement, _game.talks[_who]).replace("\"", "'")


func _act(verb: String, person: String) -> void:
	if verb == "confront" and not _game.standing(person).is_empty():
		_picking = true
		_build()
		return
	_earlier = false
	_send({"type": "talk", "by": _who, "verb": verb, "card": _topic, "statement": ""})


func _confront(statement: String) -> void:
	_picking = false
	_earlier = false
	_send({"type": "talk", "by": _who, "verb": "confront", "card": _topic, "statement": statement})


## The detectives say what they made of the person, never of one statement. Then the player decides about the witness list.
func _wrap_interview() -> Control:
	var person := _ending
	var parts := [Kit.wrapped(_entries.title(person), 24, Kit.INK, Kit.HEAD)]
	for by: String in _game.talks:
		if _game.talks[by] == person:
			parts.append(Kit.row([Art.portrait(by, "calm", 72, _name_of(by)), Kit.wide(Kit.column([Kit.wrapped(_name_of(by), 15, Kit.INK_SOFT, Kit.BOLD), Kit.wrapped(_game.data["people"][person]["opinions"][by], 17, Kit.INK, Kit.TYPED)], 2))], 12))
	parts.append(Kit.wrapped("Put them on the witness list? They'd be told to expect a follow-up. The defense can question anyone on the list before a trial.", 16, Kit.INK))
	parts.append(Kit.row([_action("person", "List them as a witness", _finish_interview.bind(person, true), true), _action("out", "Leave them off", _finish_interview.bind(person, false)),
		Kit.button("Keep talking", func() -> void:
			_ending = ""
			_build(), false, 16) if not _game.is_silent(person) else Kit.spacer()], 10))
	return Kit.column([_bar("After the interview", _game.time_name()), _sheet(parts, 760)], 10)


func _finish_interview(person: String, witness: bool) -> void:
	_ending = ""
	_topic = "t_robbery"
	if not _send({"type": "end_talk", "person": person, "witness": witness}) or _game.phase != "talk":
		return
	for by: String in _game.talks:
		if _game.talks[by] not in _game.closed:
			_who = by
			_build()
			return
	_send({"type": "finish_talks"})
