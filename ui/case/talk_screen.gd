extends "res://ui/case/case_screen.gd"
## An interview at the scene, at somebody's place, or in the interrogation room.
## The person is in the middle, both detectives' readings are on the left, the clipboard holds what to ask about, and the six actions are along the bottom.

const VERBS := {"ask": "talk", "pin": "pin", "confront": "confront", "bluff": "bluff", "intimidate": "intimidate", "small": "small"}
const Flags := preload("res://ui/look/flags.gd")
const RoomView := preload("res://ui/case/room_view.gd")

const REPLY := "reply:"  # an action's name, when they're waiting for the detective to say something back
const STORY := "story:"  # an action's name, when the player is choosing which statement to confront

var _person := ""
var _picking := false
var _popup: Control  # what the subject being pointed at is
var _scroller: Control  # the list of subjects, and how far down it is
var _at := 0
var _filter := ""
var _sorting := {}


func _ready() -> void:
	_person = inv.talks[view["who"]]
	_listen()
	for item: String in inv.looked:
		view["finds"][item] = true
	_build()


func _build() -> void:
	if is_instance_valid(_scroller):
		_at = _scroller.scroll_vertical
	_clear()
	if view["topic"] == _person or view["topic"] not in inv.topics():
		view["topic"] = inv.data["people"][_person].get("first", "t_robbery")
	view["read"][_person] = true
	add_child(_place())
	add_child(Look.title_card(_where(), "On the telephone" if inv.phoning else "Interrogation" if inv.custody else "Polygraph" if inv.testing != "" else "Voluntary interview" if inv.station else "Canvassing Witnesses" if inv.phase == "scene" else "Interview", host.when()))
	_partners(_radio(host.signs(self, "End interview", _finish, "done")))
	if inv.phase == "scene":
		_interview_marks()
	_the_place()
	_readings()
	_speaker("telephone" if inv.phoning else _person, "calm" if inv.phoning else inv.expression(_person), host.title_of(_person))
	var heard := _exchange()
	if heard and inv.is_silent(_person):
		_say_caption("", "They're leaving. Nobody is under arrest, so nobody can stop them." if inv.walked_out(_person) else "They've said all they're going to say for now.")
	elif heard and not inv.waiting(_person).is_empty():
		_replies()
	elif heard:
		_subjects()
		_actions()
	if _focus != null:
		Look.focus(_focus)


func _place() -> Control:
	if inv.in_room():
		return Look.backdrop("res://art/rooms/interview-room.png", "")
	if inv.phoning:
		return Look.backdrop("res://art/rooms/district_%s.png" % ("day" if inv.first_half() else "night"), "")
	var at: Array = inv.data["sits"][_person]
	var room := "res://art/rooms/%s.png" % at[0]
	# At Lanier's the things in the picture differ from telling to telling, so the searched picture stands in.
	if str(at[0]).begins_with("lanier"):
		room = RoomView.versioned("res://art/rooms/%s-scene" % at[0], inv.setup.get("version", ""), room)
	return Look.backdrop(room, "")  # the title card already says where this is


func _where() -> String:
	return "The District" if inv.phoning else "Interview room" if inv.in_room() else str(inv.data["people"][_person]["place"])


## What the answer about looking around has opened: a search with permission, or somebody at the door while the other goes for a warrant.
func _the_place() -> void:
	var x := 290.0
	if _can_ask_in():
		x += _top_button("Ask them in", "recorder", Look.PAPER, func() -> void: host.open_sheet(host.AskInSheet.new(host, _person)), x) + 10
	for place: String in inv.data["sites"]:
		var name_: String = inv.data["places"][place]["name"]
		var text := ""
		var ask := Callable()
		if inv.can_search_now(place):
			text = "Search it now"
			ask = func() -> void: host.note("Search %s?" % name_, "They've said you may. It ends the interview, and there's time for it this %s." % ("First Half" if inv.first_half() else "Second Half"), [{"text": "Search it", "call": func() -> void: host.send({"type": "consent_search", "place": place})}])
		elif inv.can_secure(place):
			text = "Get a warrant"
			ask = func() -> void: host.note("Hold %s?" % name_, "One of you stays and makes sure nothing is moved. The other takes an affidavit to the judge, who answers right away.", [{"text": "Hold it", "call": func() -> void: host.send({"type": "secure", "place": place})}])
		if text != "":
			_top_button(text, "search" if inv.can_search_now(place) else "seal", Look.CORAL, ask, x)
			return


## Gives back how wide it is.
func _top_button(text: String, icon: String, fill: Color, action: Callable, x: float) -> float:
	var go := Look.button("", action, fill, 21)
	var inside := Look.row([Look.symbol(icon, 24), Look.label(text.to_upper(), 21 / Look.text_scale, Look.TITLE)], 8)
	go.add_child(Look.place(inside, 12, 9))
	go.accessibility_name = text
	var wide := inside.get_combined_minimum_size().x + 26
	add_child(Look.place(go, x, 16, wide, 46))
	return wide


## Anybody who might be a suspect, until they've given an answer.
func _can_ask_in() -> bool:
	return not inv.in_room() and not inv.is_silent(_person) and inv.waiting(_person).is_empty() and not inv.data["people"][_person].get("minor", false) and not inv.coming.has(_person) and not inv.answered_today(_person)


# --- What the detectives see ---


func _readings() -> void:
	# They stand on top of the words about to be said, so they're near the actions that change them.
	var y := 490.0
	var here: Array = inv.talks.keys()
	here.reverse()
	for by: String in here:
		if inv.talks[by] != _person:
			continue
		var read: Dictionary = inv.reading(by, _person)
		var head := Look.row([Look.title("What %s sees" % host.first_name(by), 19 / Look.text_scale)], 8)
		var able := _ability(by, _person)
		if able != null:
			able.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
			head.add_child(able)
		var inside := Look.column([head], 5)
		for key: String in ["patience", "law"]:
			inside.add_child(Look.row([Look.label("Patience" if key == "patience" else "Lawyer threshold", 12.5 / Look.text_scale), Look.button("?", host.explain.bind("patience" if key == "patience" else "lawyer threshold"), Look.PAPER, 11 / Look.text_scale, Look.TYPED)], 7))
			inside.add_child(Look.dots(read[key], 7, 15))
		var paper := Look.box(inside, Look.PAPER, 10)
		paper.custom_minimum_size.x = 256
		add_child(paper)
		paper.reset_size()
		y -= paper.size.y
		paper.position = Vector2(16, y)
		y -= 10


# --- What was said ---


func _exchange() -> bool:
	const AREA := Rect2(536, 84, 382, 408)
	var most := AREA.size.y - 48
	var log: Array = inv.people[_person]["log"].filter(func(entry: Dictionary) -> bool: return entry["block"] == inv.block)
	var first := []
	if inv.custody:
		first = _rights(most)
	else:
		first.append_array(Look.Speech.shown(_first_look(), 366, most))
	return _talk([first] + log.map(_answer.bind(most)), AREA)


## The warning, out loud, before the first question. The second time it's shorter.
func _rights(most: float) -> Array:
	var by: String = inv.talks.keys()[0]
	var time := "first" if inv.court["custody"].filter(func(visit: Dictionary) -> bool: return visit["person"] == _person).size() < 2 else "again"
	var out := Look.Speech.shown(_first_look(), 366, most)
	for words: String in inv.rules["warning"]["price" if by == "price" else "cruz"][time]:
		out.append_array(_asked(by, words, most))
	var said: Dictionary = inv.data["people"][_person].get("rights", {}).get(time, {"lines": []})
	for line: Array in inv.Exchanges.spoken(said, by, "", _person):
		out.append_array(_asked(line[0], line[1], most) if inv.rules["detectives"].has(line[0]) else Look.Speech.says(line[1], 366, most) if line[0] == _person else [Look.Speech.told(line[1], 366)])
	if time == "first":
		out.append(Look.Speech.told("The card is signed.", 366))
	return out


## What the detectives notice before anybody speaks. On the telephone it's only what they can hear.
func _first_look() -> String:
	var info: Dictionary = inv.data["people"][_person]
	if inv.custody:
		return info["look_custody"]
	if inv.station:
		return info["asked_in"]["look"]
	return info["look_phone"] if inv.phoning else info["look"]


func _answer(entry: Dictionary, most: float) -> Array:
	var out := []
	var lines: Array = entry.get("lines", [])
	if lines.is_empty():
		if entry["said"] != "":
			out.append_array(_asked(entry["by"], entry["said"], most))
		out.append_array(Look.Speech.shown(entry["text"], 366, most))
	for line: Array in lines:
		out.append_array(_asked(line[0], line[1], most) if inv.rules["detectives"].has(line[0]) else Look.Speech.says(line[1], 366, most) if line[0] == _person else [Look.Speech.told(line[1], 366)])
	if entry["cue"] != "":
		out.append_array(Look.Speech.shown(entry["cue"], 366, most))
	if entry.get("yes", false):
		out.append(Look.box(Look.title("They'll come in", 18), Look.TEAL, 9, 0, 3))
	if entry["tag"] == "broke":
		out.append(Look.box(Look.title("They've changed their story", 18), Look.PAPER, 9, 0, 3))
	if not entry["gives"].is_empty():
		var chips := Look.column([Look.title("Worth asking about" if entry["tag"] == "ability" else "New in the %s" % host.file_name(), 16)], 6)
		for id: String in entry["gives"]:
			var name_: String = host.title_of(id)
			var words := Look.fitted(name_, 13, Vector2(322, Look.measure(name_, 13, 322).y))
			chips.add_child(Look.card(words, host.peek.bind(id) if inv.data["places"].has(id) else _take.bind(id), Look.PAPER, 7))
		out.append(Look.box(chips, Look.TEAL, 9, 0, 3))
	return out


func _asked(by: String, words: String, most: float) -> Array:
	return Look.Speech.voice(host.first_name(by), words, 366, most)


# --- What to ask about ---


## What a subject is, while it's being pointed at. With a finger it shows once the subject is chosen, and stays until the next thing happens.
func _about(id: String) -> void:
	_hide_about()
	var info: Dictionary = inv.card(id)
	var words := "\"%s\"" % info["text"] if info["kind"] == "statement" else str(inv.text_of(id))
	var head := Look.row([Look.wrapped(info["title"].to_upper(), 21 / Look.text_scale, Look.TITLE)], 8)
	if inv.number(id) > 0:
		head.add_child(Look.tag(inv, id, 24))
	_popup = Look.box(Look.column([head, Look.fitted(words, 13.5, Vector2(306, 86))], 3), Look.PAPER, 12)
	_popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(Look.place(_popup, 930, 80, 334, 142))


func _hide_about() -> void:
	if is_instance_valid(_popup):
		_popup.queue_free()
	_popup = null


func _subjects() -> void:
	_lifted = true
	var tools: Control
	var list := Look.column([], 7)
	if _picking:
		for id: String in _stories():
			list.add_child(_story_card(inv.card(id)["text"], id))
		if inv.talk_problem(view["who"], "confront", view["topic"]) == "":
			list.add_child(_story_card("Nothing in particular. Just tell them it isn't true.", ""))
		list.add_child(Look.button("Never mind", func() -> void:
			_picking = false
			_verb = ""
			_build(), Look.PAPER, 18))
	else:
		var flagged: Array = inv.flagged.get(_person, [])
		var ids: Array = flagged.duplicate()
		# Choosing a subject must not move the list under the pointer, so the chosen one only goes on top when it isn't here already.
		for id: String in _fresh() + inv.topics().filter(func(id: String) -> bool: return inv.card(id)["kind"] in ["topic", "person"]):
			if id not in ids and id != _person and _worth_showing(id):
				ids.append(id)
		if view["topic"] not in ids:
			ids.push_front(view["topic"])
		# Everything that could be asked about is counted, and a filter looks through all of it.
		var all: Array = ids.duplicate()
		for id: String in inv.topics():
			if id not in all and id != _person and _worth_showing(id):
				all.append(id)
		var how: String = view["sorts"].get("Interview", "usual")
		tools = _sorting_tools(all, how)
		if _filter != "":
			ids = all.filter(func(id: String) -> bool: return Flags.matches(Flags.state(inv, id), _filter))
		if how != "usual":
			var added: Array = inv.topics()
			ids.sort_custom(func(a: String, b: String) -> bool: return added.find(a) < added.find(b))
			ids = Flags.sorted(ids, how, func(id: String) -> Dictionary: return Flags.state(inv, id).merged({"title": inv.card(id)["title"], "by": ""}))
		for id: String in ids:
			var state := Flags.state(inv, id)
			var words := Look.row([], 8)
			if inv.number(id) > 0:
				words.add_child(Look.tag(inv, id, 24))
			words.add_child(Look.wrapped(inv.card(id)["title"], 13.5))
			if id in flagged:
				words.add_child(Look.symbol("star", 16))
			elif ["ask", "pin"].all(func(verb: String) -> bool: return _used_up(verb, id)):
				words.add_child(Look.symbol("check", 16))
			if state["flag"] != "" or state["lab"] != "":
				words.add_child(Flags.badges(state, 19))
			var card := Look.card(words, _take.bind(id), Flags.fill(state), 9)
			card.accessibility_name = inv.card(id)["title"]
			card.mouse_entered.connect(_about.bind(id))
			card.focus_entered.connect(_about.bind(id))
			card.mouse_exited.connect(_hide_about)
			card.focus_exited.connect(_hide_about)
			list.add_child(Flags.slid(card, id == view["topic"]))
			if id == view["topic"]:
				_stay(card, _at)
		if ids.is_empty():
			list.add_child(Look.wrapped("Nothing flagged that way.", 12.5))
	add_child(Look.place(Look.clipboard("Which doesn't fit?" if _picking else "Subjects", list, Vector2(340, 486), 352 if _picking else 276, tools), 924, 234))
	if not _picking:
		var more := Look.button("Something else", func() -> void:
			host.choose("Ask about", func(id: String) -> bool: return not inv.data["places"].has(id) and id != _person, "Ask about this", _take, view["topic"]), Look.PAPER, 19 / Look.text_scale)
		add_child(Look.place(more, 960, 652, 200, 42))


## The sort button and filters on the clipboard.
func _sorting_tools(ids: Array, how: String) -> Control:
	var states: Array = ids.map(func(id: String) -> Dictionary: return Flags.state(inv, id))
	var filters := []
	for key: String in Flags.COLORS:
		var found: Array = states.filter(Flags.matches.bind(key))
		if found.is_empty() and key != _filter:
			continue
		var names := []
		for state: Dictionary in found:
			var word := Flags.name_of(key, state["kind"])
			if word not in names:
				names.append(word)
		filters.append({"key": key, "count": found.size(), "name": " / ".join(names)})
	return Flags.tools(_sorting, how, ["usual", "old", "new", "abc", "flag"], filters, _filter, func(to: String) -> void:
		view["sorts"]["Interview"] = to
		host.save()
		_at = 0
		_build(), func(key: String) -> void:
		_filter = key
		_at = 0
		_build(), _build)


## Somebody whose interview is written has things they know nothing about. Those stay off the list, and can still be found under Something else.
func _worth_showing(id: String) -> bool:
	if not inv.Exchanges.written_for(inv, _person):
		return true
	return ["ask", "pin"].any(func(verb: String) -> bool: return inv.talk_problem(view["who"], verb, id) == "" or inv.people[_person]["played"].has("%s:%s:" % [verb, id]))


## Puts the list back where it was, with the chosen subject in sight.
func _stay(card: Control, at: int) -> void:
	await get_tree().process_frame
	if is_instance_valid(card):
		_scroller = card.get_parent()
		while _scroller is not ScrollContainer:
			_scroller = _scroller.get_parent()
		_scroller.scroll_vertical = at
		_scroller.ensure_control_visible(card)


## What has come in lately, newest first.
func _fresh() -> Array:
	var all: Array = inv.topics().filter(func(id: String) -> bool: return inv.card(id)["kind"] not in ["topic", "person"])
	all.reverse()
	return all.slice(0, 4)


func _story_card(text: String, id: String) -> Button:
	var key := STORY + id
	var state := Flags.state(inv, id) if id != "" else {"flag": "", "lab": ""}
	var words := Look.row([Look.wrapped(text, 13)], 8)
	if state["flag"] != "":
		words.add_child(Flags.badges(state, 19))
	var card := Look.card(words, _press.bind(key), Flags.fill(state), 9)
	card.mouse_entered.connect(_arm.bind(key))
	card.focus_entered.connect(_arm.bind(key))
	if _focus == null:
		_focus = card
	return card


func _take(id: String) -> void:
	view["topic"] = id
	view["read"][id] = true
	_picking = false
	_verb = "ask"
	_build()
	if host.by_touch:
		_about(id)


# --- When they ask something back ---


## They want to hear something before they go on. The exact words are on the cards, and nothing says which is better.
func _replies() -> void:
	_lifted = true
	view["who"] = inv.people[_person]["pending"]["by"]
	var list := Look.column([], 9)
	var options: Array = inv.waiting(_person)
	for i in options.size():
		var key := REPLY + str(i)
		var card := Look.card(Look.wrapped("\"%s\"" % options[i]["say"], 15, Look.LETTERER), _press.bind(key), Look.PAPER, 11)
		card.accessibility_name = options[i]["say"]
		card.mouse_entered.connect(_arm.bind(key))
		card.focus_entered.connect(_arm.bind(key))
		if _focus == null:
			_focus = card
		list.add_child(card)
	add_child(Look.place(Look.clipboard("Your answer", list, Vector2(340, 486), 352), 924, 234))
	_arm(REPLY + "0")


# --- Saying it ---


func _actions() -> void:
	var x := 16.0
	var open: Array = inv.VERBS.filter(func(verb: String) -> bool: return _problem(verb) == "")
	var first: String = _verb if _verb in open else "ask" if "ask" in open or open.is_empty() else open[0]
	for verb: String in inv.VERBS:
		var button := _action(verb, VERBS[verb], inv.rules["verbs"][verb]["name"], verb in open, verb == "confront" and _picking, 19)
		add_child(Look.place(button, x, 640, 142, 62))
		x += 150
		if not _picking and verb == first and verb in open:
			_focus = button
	_arm(STORY + str((_stories() + [""])[0]) if _picking else first)


## Why an action can't be used on this subject, or nothing.
func _problem(verb: String) -> String:
	if verb == "confront" and not _stories().is_empty():
		return ""
	return inv.talk_problem(view["who"], verb, view["topic"])


## What they've said that the subject can still be held up against.
func _stories() -> Array:
	return inv.standing(_person).filter(func(id: String) -> bool: return inv.talk_problem(view["who"], "confront", view["topic"], id) == "")


## Nothing new comes of saying this again.
func _used_up(verb: String, id: String) -> bool:
	return inv.talk_problem(view["who"], verb, id) != "" or not inv.Exchanges.written_for(inv, _person) and inv.people[_person]["played"].has("%s:%s:" % [verb, id])


func _arm(verb: String) -> void:
	_now(verb)
	if verb.begins_with(REPLY):
		_say_caption(host.title_of(view["who"]), inv.waiting(_person)[int(verb.trim_prefix(REPLY))]["say"], "%s is waiting for an answer." % host.title_of(_person), 128, true)
		return
	var action := "confront" if verb.begins_with(STORY) else verb
	if not verb.begins_with(STORY) and _problem(verb) != "":
		var why := _problem(verb)
		_say_caption(host.title_of(view["who"]), why.left(1).to_upper() + why.substr(1) + ".")
		return
	var words: String = inv.line(view["who"], action, view["topic"], verb.trim_prefix(STORY) if verb.begins_with(STORY) else "", _person)
	if verb == "confront" and not _stories().is_empty():
		_say_caption(host.title_of(view["who"]), "Choose which of the things they've said this doesn't fit.", inv.rules["verbs"][action]["text"])
		return
	var help: String = inv.rules["verbs"][action]["text"]
	if not inv.Exchanges.written_for(inv, _person) and inv.people[_person]["played"].has("%s:%s:" % [action, view["topic"]]):
		help = "You've already said this to them. Saying it again only wears them out."
	_say_caption(host.title_of(view["who"]), words, help, 128, true)


func _press(verb: String) -> void:
	if _only_shown(verb):
		return
	if verb.begins_with(REPLY):
		if host.send({"type": "reply", "person": _person, "choice": int(verb.trim_prefix(REPLY))}, true):
			_verb = ""
			_hear()
			_build()
		return
	if verb == "confront" and not _stories().is_empty():
		_picking = not _picking
		_verb = ""
		_build()
		return
	_picking = false
	var story := verb.begins_with(STORY)
	if host.send({"type": "talk", "by": view["who"], "verb": "confront" if story else verb, "card": view["topic"], "statement": verb.trim_prefix(STORY) if story else ""}, true):
		_verb = "" if story else verb
		_hear()
		_build()


## The detectives say what they made of the person, never of one statement. Then the player decides about the witness list.
func _finish() -> void:
	var words := []
	for by: String in inv.talks:
		if inv.talks[by] == _person:
			words.append("%s: %s" % [host.first_name(by), inv.opinion(by, _person)])
	words.append("Put %s on the witness list? They'd be told to expect a follow-up. The defense can question anyone on the list before a trial." % host.title_of(_person))
	host.note(host.title_of(_person), "\n\n".join(words), [{"text": "List them", "call": _end.bind(true)}, {"text": "Leave them off", "fill": Look.PAPER, "call": _end.bind(false)}], true)


func _end(witness: bool) -> void:
	if not host.send({"type": "end_talk", "person": _person, "witness": witness}, true):
		return
	if inv.phase == "talk" and inv.talks.values().all(func(person: String) -> bool: return person in inv.closed):
		host.send({"type": "finish_talks"})
	elif host.screen == self:
		host.refresh()


## What's here that may be new to the player. See tutorials.gd.
func lessons() -> Array:
	var said: Array = inv.people.get(_person, {}).get("log", []).filter(func(entry: Dictionary) -> bool: return entry["verb"] != "open")
	if not _heard:
		return []
	if not inv.waiting(_person).is_empty():
		return ["replies"]
	if inv.is_silent(_person):
		return []
	var out := ["calls"] if inv.phoning else ["polygraph"] if inv.testing != "" else ["interrogation"] if inv.custody else ["voluntary"] if inv.station else []
	out += ["talk"]
	if not said.is_empty():
		out.append("readings")
	if said.size() > 2:
		out.append("confronting")
	if said.size() > 4 and inv.ability_problem(view["who"], _person) == "":
		out.append("ability")
	if inv.data["sites"].keys().any(inv.can_secure):
		out.append("hold_place")
	return out
