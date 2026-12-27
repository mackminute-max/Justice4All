extends Control
## Out on a visit: play cards on people. There is no list of questions.

const Hand := preload("res://ui/inquiry/hand.gd")
const Kit := preload("res://ui/kit.gd")

const VERBS := {
	"ask": ["Ask about", "Pick any card. Subjects and people give nothing away. Evidence and other people's statements show them what you have."],
	"pin": ["Pin down", "Pick a subject or person to get one exact detail, or one of their own statements to ask how they know."],
	"confront": ["Confront", "Pick something they told you, then the card that contradicts it. If it doesn't, you lose patience and they learn what you have."],
}

var _main: Control
var _game: RefCounted
var _person := ""
var _verb := "ask"
var _card := ""
var _statement := ""
var _filter := "all"
var _hand_scroll := 0
var _talk: ScrollContainer


func _init(main: Control) -> void:
	_main = main
	_game = main.inquiry


func _ready() -> void:
	var here: Array = _game.present()
	_person = here[0] if not here.is_empty() else ""
	_build()


func _build() -> void:
	var old := find_child("HandScroll", true, false) as ScrollContainer
	if old != null:
		_hand_scroll = old.scroll_vertical
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var place: Dictionary = _game.data["places"][_game.visit["place"]]
	var who: String = _game.DETECTIVES[_game.visit["detective"]]["name"]
	var header := Kit.row([Kit.column([Kit.label(place["name"], 28, Kit.WHITE, Kit.HEAD),
			Kit.label("%s, %s" % [_game.shift_name(), who], 15, Kit.MUTED)], 0), Kit.spacer(),
			Kit.button("Leave", func() -> void: _main.send_inquiry({"type": "leave"}), false, 18)])
	var body := Kit.row([_left(), _middle(), Hand.build(_game, {
		"filter": _filter, "picked": [_card, _statement], "note": _note, "usable": _usable,
		"on_pick": _pick, "on_filter": func(id: String) -> void:
			_filter = id
			_hand_scroll = 0
			_rebuild(true)})], 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(Kit.page(Kit.column([header, body], 12)))
	_settle.call_deferred()


func _rebuild(top := false) -> void:
	_build()
	if top:
		_hand_scroll = 0


## Containers need a frame to lay out before they can scroll.
func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree():
		return
	var hand := find_child("HandScroll", true, false) as ScrollContainer
	if hand != null:
		hand.scroll_vertical = _hand_scroll
	if is_instance_valid(_talk):
		_talk.scroll_vertical = int(_talk.get_v_scroll_bar().max_value)


func _left() -> Control:
	var list := Kit.column([], 8)
	if _game.present().is_empty():
		list.add_child(Kit.wrapped("Nobody here to talk to.", 15, Kit.MUTED))
	for id: String in _game.present():
		var state: Dictionary = _game.people[id]
		var parts := [Kit.wrapped(_game.card(id)["title"], 17, Kit.INK, Kit.TYPED), Kit.wrapped(_game.data["people"][id]["look"], 14, Kit.INK_SOFT)]
		if state["lawyer"]:
			parts.append(Kit.label("Asked for a lawyer", 14, Color("a33a28"), Kit.BOLD))
		elif state["patience"] <= 0:
			parts.append(Kit.label("Done talking for now", 14, Color("a33a28"), Kit.BOLD))
		else:
			parts.append(Kit.row([Kit.label("Patience", 14, Kit.INK_SOFT), _pips(state["patience"])], 6))
		list.add_child(Kit.card(Kit.column(parts, 3), _pick_person.bind(id), Kit.PAPER, id == _person))
	var detective: String = _game.visit["detective"]
	list.add_child(Kit.label("Techniques", 20, Kit.WHITE, Kit.HEAD))
	var usable := 0
	for id: String in _game.techniques[detective]:
		var info: Dictionary = _game.TECHNIQUES[id]
		if info["at"] == "office":
			continue
		usable += 1
		var problem: String = _game.technique_problem(detective, id, _person)
		list.add_child(Kit.card(Kit.column([Kit.wrapped(info["name"], 16, Kit.INK, Kit.BOLD),
				Kit.wrapped(info["text"] if problem == "" else _sentence(problem), 14, Kit.INK_SOFT)], 0),
				func() -> void: _send({"type": "technique", "detective": detective, "technique": id, "person": _person}),
				Kit.GOLD.lightened(0.35) if problem == "" else Kit.PAPER_DIM.darkened(0.15), false, problem == ""))
	list.add_child(Kit.wrapped("Each one works once in the case." if usable > 0 else "None left for visits.", 14, Kit.MUTED))
	var holder := Kit.scroll(list)
	holder.custom_minimum_size.x = 240
	holder.size_flags_horizontal = Control.SIZE_FILL
	return holder


func _pips(count: int) -> Control:
	var line := Kit.row([], 3)
	for i in count:
		var dot := Panel.new()
		dot.add_theme_stylebox_override("panel", Kit.box(Color("a33a28"), 5, 0))
		dot.custom_minimum_size = Vector2(10, 10)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(dot)
	return line


func _middle() -> Control:
	var talk := Kit.column([], 14)
	for entry: Dictionary in _game.transcript:
		var parts := []
		if entry["who"] == "":
			if entry["said"] != "":
				parts.append(Kit.wrapped(entry["said"], 15, Kit.INK_SOFT, Kit.BOLD))
		else:
			parts.append(Kit.wrapped("You: " + entry["said"], 15, Kit.INK_SOFT))
			parts.append(Kit.label(_game.card(entry["who"])["title"], 15, Kit.INK, Kit.BOLD))
		parts.append(Kit.wrapped(entry["text"], 17, Kit.INK, Kit.TYPED))
		if entry["tag"] != "":
			parts.append(Kit.wrapped(entry["tag"] + ".", 15, Color("a33a28"), Kit.BOLD))
		if not entry["gives"].is_empty():
			parts.append(Kit.wrapped("New: " + Hand.gained(_game, entry["gives"]), 14, Color("1f6f66"), Kit.BOLD))
		talk.add_child(Kit.column(parts, 3))
	_talk = Kit.scroll(talk)
	var sheet := Kit.panel(_talk, Kit.PAPER, 16)
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var middle := Kit.column([sheet], 10)
	if _person != "":
		middle.add_child(_compose())
	return Kit.wide(middle)


func _compose() -> Control:
	var verbs := Kit.row([], 8)
	for id: String in VERBS:
		var pick := Kit.button(VERBS[id][0], _pick_verb.bind(id), false, 17)
		if id == _verb:
			pick.add_theme_stylebox_override("normal", Kit.box(Kit.RAISED, 6, 8, Kit.CORAL))
		verbs.add_child(pick)
	var text: String = VERBS[_verb][1]
	var problem := "choose a card"
	if _game.is_done(_person):
		text = "%s won't say any more. Come back in a later shift with something new." % _game.card(_person)["title"]
		if _game.people[_person]["lawyer"]:
			text = "%s has a lawyer now. Work around them." % _game.card(_person)["title"]
	elif _verb == "confront":
		if _game.standing_statements(_person).is_empty():
			text = "They haven't told you anything to challenge yet."
		elif _statement != "":
			text = "You told me: %s" % _game.card(_statement)["text"]
			if _card != "":
				text += " Then explain this. " + _game.card(_card)["title"] + "."
				problem = _game.check_confront(_person, _statement, _card)
			else:
				text += " Now pick the card that contradicts it."
	elif _card != "":
		text = _game.line(_verb, _person, _card)
		problem = _game.check_talk(_verb, _person, _card)
		if problem == "" and _verb == "ask" and _game.reveals(_person, _card):
			text += "  (This shows them what you have.)"
	var go := Kit.button("Play", _play, true, 18)
	go.disabled = problem != ""
	var line := Kit.wrapped(text, 16, Kit.WHITE)
	line.custom_minimum_size.y = 66
	return Kit.panel(Kit.column([Kit.row([verbs, Kit.spacer(), go]), line], 8), Kit.PANEL, 12)


func _note(id: String) -> String:
	if _person == "":
		return ""
	var played: Array = _game.people[_person]["played"]
	if _verb == "confront":
		return "Shown to them" if id in _game.people[_person]["shown"] else ""
	return "Already played" if "%s:%s" % [_verb, id] in played else ""


func _usable(id: String) -> bool:
	if _person == "" or _game.is_done(_person):
		return false
	if _verb != "confront":
		return _game.check_talk(_verb, _person, id) == ""
	if id in _game.standing_statements(_person):
		return true
	return _statement != "" and _game.check_confront(_person, _statement, id) == ""


# --- Input ---


func _pick_person(id: String) -> void:
	_person = id
	_card = ""
	_statement = ""
	_build()


func _pick_verb(id: String) -> void:
	_verb = id
	_statement = ""
	if _card != "" and not _usable(_card):
		_card = ""
	if id == "confront":
		_card = ""
	_build()


func _pick(id: String) -> void:
	if _verb == "confront" and id in _game.standing_statements(_person):
		_statement = id
		_card = ""
	else:
		_card = id
	_build()


func _play() -> void:
	if _verb == "confront":
		_send({"type": "confront", "person": _person, "statement": _statement, "card": _card})
	else:
		_send({"type": _verb, "person": _person, "card": _card})


func _send(command: Dictionary) -> void:
	_main.send_inquiry(command, false)
	_card = ""
	_statement = ""
	_hand_scroll = 0
	var old := find_child("HandScroll", true, false)
	if old != null:
		old.scroll_vertical = 0  # New cards arrive at the top.
	_build()


func _sentence(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1) + "."
