extends Control
## The form in the typewriter. A committed board becomes sworn lines, and the player decides which ones stay.
## Above them go up to three things to look for, each with the card that says why. A judge reads it, and may strike some of the list.

const Affidavit := preload("res://src/investigation/affidavit.gd")
const Look := preload("res://ui/look/look.gd")

const ANYTHING := "?"

var host: Control
var inv: RefCounted
var _choosing := ""  # the thing on the list that still needs a card behind it, or ANYTHING while the thing itself is being chosen


func _init(on: Control) -> void:
	host = on
	inv = host.inv
	size = Look.STAGE


func _ready() -> void:
	_build()


func _build(from := 0) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	add_child(Look.backdrop("res://art/rooms/district_%s.png" % ("day" if inv.first_half() and inv.blocks_left() > 0 else "night"), ""))
	add_child(Look.title_card("Affidavit", "Robbery Division", host.when()))
	var close := Look.sign_button("Leave it for now", "back", host.close_sheet, Look.PAPER, 19)
	add_child(close)
	Look.focus(close)
	var form := Look.scroll(_form())
	add_child(Look.place(Look.sheet_of(form, "res://art/interface/form-sheet.png", 34, 80, 56), 290, 84, 640, 620))
	add_child(Look.place(Look.box(Look.scroll(_side()), Look.PAPER, 12), 946, 84, 318, 620))
	if from > 0:
		await get_tree().process_frame
		if is_instance_valid(form):
			form.scroll_vertical = from


func _form() -> Control:
	var page := Look.column([Look.label("STATE OF FLORIDA / COUNTY OF DADE", 13), Look.line(), Look.title("Affidavit for search warrant", 34)], 10)
	var draft: Dictionary = inv.draft
	if draft.is_empty():
		page.add_child(host.linked("The page is blank. Commit a board, and each of its strings becomes a sworn line.", 17))
		return page
	page.add_child(Look.title("What you're looking for", 24))
	for thing: String in draft["wants"]:
		var words := Look.column([Look.wrapped(inv.data["wants"][thing]["name"], 15), Look.row([Look.symbol("pin", 15), Look.wrapped(host.title_of(draft["wants"][thing]), 13)], 6)], 2)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var off := Look.button("Take it off", _drop.bind(thing), Look.PAPER, 15)
		off.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		page.add_child(Look.row([words, off], 10))
	if draft["wants"].size() < int(inv.rules["search"]["wants"]):
		page.add_child(Look.row([Look.button("Add something", _pick_from.bind(ANYTHING), Look.CORAL if draft["wants"].is_empty() else Look.PAPER, 17)]))
	page.add_child(Look.line())
	page.add_child(Look.wrapped("The affiant swears that the following concerns %s:" % Affidavit.name_of(inv, draft["subject"]), 16))
	for i in draft["lines"].size():
		var line: Dictionary = draft["lines"][i]
		var words := Look.wrapped("%d. %s" % [i + 1, Affidavit.sentence(inv, draft["subject"], line)], 15)
		if not line["in"]:
			words.modulate = Color(1, 1, 1, 0.55)
		var toggle := Look.button("Leave out" if line["in"] else "Put it in", func() -> void:
			var at := _down()
			if host.send({"type": "include", "line": i, "on": not line["in"]}, true):
				_build(at), Look.PAPER, 15)
		toggle.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var side := Look.column([words] + ([] if line["in"] else [Look.wrapped("Left out.", 13)]), 1)
		page.add_child(Look.row([side, toggle], 10))
	return page


func _down() -> int:
	return (get_child(3).get_child(0) as ScrollContainer).scroll_vertical


func _drop(thing: String) -> void:
	var at := _down()
	if host.send({"type": "want", "thing": thing, "card": ""}, true):
		_build(at)


func _pick_from(what: String) -> void:
	_choosing = what
	_build(_down())


## First the thing, and then the card on the board that says why it would be there. Whether it does is for the judge to say.
func _choices() -> Control:
	var things: bool = _choosing == ANYTHING
	var list := Look.column([Look.wrapped("WHAT ARE YOU LOOKING FOR?" if things else ("Why would you find %s there?" % str(inv.data["wants"][_choosing]["name"]).to_lower()).to_upper(), 22, Look.TITLE)], 7)
	if things:
		for thing: String in inv.data["wants"]:
			if not inv.draft["wants"].has(thing):
				list.add_child(_choice(inv.data["wants"][thing]["name"], _pick_from.bind(thing)))
	var seen := {}
	for line: Dictionary in inv.draft["lines"] if not things else []:
		var id: String = line["card"]
		if seen.has(id):
			continue
		seen[id] = true
		list.add_child(_choice(host.title_of(id), _back_up.bind(id)))
	list.add_child(_wide("Never mind", _pick_from.bind(""), Look.PAPER))
	return list


func _choice(text: String, action: Callable) -> Button:
	var card := Look.card(Look.wrapped(text, 14), action, Look.PAPER, 9)
	card.accessibility_name = text
	return card


func _back_up(id: String) -> void:
	host.send({"type": "want", "thing": _choosing, "card": id}, true)
	_pick_from("")


func _side() -> Control:
	if _choosing != "" and not inv.draft.is_empty():
		return _choices()
	var list := Look.column([], 9)
	var here: bool = inv.phase == "warrant"
	if not inv.draft.is_empty():
		list.add_child(Look.title("Swear to it", 24))
		list.add_child(host.linked("The page is locked once it goes in, and the defense can use every word of it.", 13))
		var places: Array = [inv.securing] if here else inv.places.filter(func(id: String) -> bool: return inv.data["places"][id]["search"] and id not in inv.finished)
		for place: String in places:
			list.add_child(_wide("Search %s" % inv.data["places"][place]["short"], _ask.bind(place), Look.CORAL))
		if places.is_empty():
			list.add_child(Look.wrapped("There's no place in the Case File to search.", 14))
		list.add_child(Look.line())
	list.add_child(Look.title("Boards", 24))
	var any := false
	for i in inv.boards.size():
		if not inv.boards[i]["pins"].is_empty():
			any = true
			list.add_child(_wide("%s the board on %s" % ["Type up" if inv.draft.is_empty() else "Start again from", Affidavit.name_of(inv, inv.boards[i]["subject"])], func() -> void:
				if host.send({"type": "commit", "board": i}, true):
					_build(), Look.CORAL if inv.draft.is_empty() else Look.PAPER))
	if not any:
		list.add_child(Look.wrapped("There's nothing on a board yet. Open the Case File and pin something.", 14))
	list.add_child(_wide("Open the Case File", host.open_file, Look.TEAL))
	if not inv.submitted.is_empty():
		list.add_child(Look.line())
		list.add_child(Look.title("Already sworn", 24))
		for old: Dictionary in inv.submitted:
			list.add_child(Look.Speech.lines("%s. Search %s: %s. %s" % [inv.name_of_time(old["block"]), inv.data["places"][old["place"]]["short"], "approved" if old["approved"] else "refused", " ".join(old["words"])], 13))
	return list


func _wide(text: String, action: Callable, fill: Color) -> Button:
	var button := Look.button(text, action, fill, 19)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	return button


func _ask(place: String) -> void:
	var why: String = inv.search_problem(place)
	if why == "" and inv.draft["wants"].is_empty():
		why = "say what you're looking for first"
	if why != "":
		host.note("Not now", why.left(1).to_upper() + why.substr(1) + ".")
		return
	var here: bool = inv.phase == "warrant"
	host.note("Ask to search %s?" % inv.data["places"][place]["name"], "%s reads it. %s" % [inv.rules["decisions"]["judge"], "If it's yes, you go in now. If it's no, the visit is over." if here else "The answer comes with the next half shift, and asking takes none of your time. If it's no, you can't ask again until you have something new."],
		[{"text": "Take it to the judge", "call": func() -> void:
			if here:
				host.send({"type": "submit", "place": place})
			elif host.send({"type": "submit", "place": place}, true):
				_build()
				host.note("With the judge", "The answer comes with the next half shift.")}])


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not host.has_note():
		get_viewport().set_input_as_handled()
		host.close_sheet()


## What's here that may be new to the player. See tutorials.gd.
func lessons() -> Array:
	return ["affidavit"]
