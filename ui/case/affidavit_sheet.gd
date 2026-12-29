extends Control
## The form in the typewriter. A committed board becomes sworn lines, and the player decides which ones stay.
## An arrest goes to the State Attorney's Office. A search, or an order for somebody's fingerprints, goes to a judge.

const Affidavit := preload("res://src/investigation/affidavit.gd")
const Look := preload("res://ui/look/look.gd")

var host: Control
var inv: RefCounted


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
	add_child(Look.backdrop("res://art/rooms/district_%s.png" % ("day" if inv.block % 2 == 0 and inv.blocks_left() > 0 else "night"), ""))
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
	var page := Look.column([Look.label("STATE OF FLORIDA / COUNTY OF DADE", 13), Look.line(), Look.title("Affidavit", 34)], 10)
	var draft: Dictionary = inv.draft
	if draft.is_empty():
		page.add_child(host.linked("The page is blank. Commit a board, and each of its strings becomes a sworn line.", 17))
		return page
	page.add_child(Look.wrapped("The affiant swears that the following concerns %s:" % Affidavit.name_of(inv, draft["subject"]), 16))
	for i in draft["lines"].size():
		var line: Dictionary = draft["lines"][i]
		var words := Look.wrapped("%d. %s" % [i + 1, Affidavit.sentence(inv, draft["subject"], line)], 15)
		if not line["in"]:
			words.modulate = Color(1, 1, 1, 0.55)
		var toggle := Look.button("Leave out" if line["in"] else "Put it in", func() -> void:
			var at := (get_child(3).get_child(0) as ScrollContainer).scroll_vertical
			if host.send({"type": "include", "line": i, "on": not line["in"]}, true):
				_build(at), Look.PAPER, 15)
		toggle.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var side := Look.column([words] + ([] if line["in"] else [Look.wrapped("Left out.", 13)]), 1)
		page.add_child(Look.row([side, toggle], 10))
	return page


func _side() -> Control:
	var list := Look.column([], 9)
	var draft: Dictionary = inv.draft
	if not draft.is_empty():
		var who := Affidavit.name_of(inv, draft["subject"])
		list.add_child(Look.title("Swear to it", 24))
		list.add_child(host.linked("The page is locked once it goes in, and the defense can use every word of it.", 13))
		list.add_child(_wide("Arrest %s" % who, func() -> void:
			host.note("Arrest %s?" % who, "%s reads it for the State Attorney. If the answer is yes, the investigation ends here. If it's no, you lose half a day." % inv.rules["decisions"]["da"], [{"text": "Send it", "call": _submit.bind("arrest", "")}]), Look.CORAL))
		if inv.blocks_left() > 0 and draft["subject"] != "" and not inv.cards.has(draft["subject"]):
			list.add_child(_wide("Fingerprint %s" % who, func() -> void:
				host.note("Fingerprint %s?" % who, "%s reads it. A judge asks for less here than for an arrest. Either way it takes half a day." % inv.rules["decisions"]["judge"], [{"text": "Take it to the judge", "call": _submit.bind("prints", "")}]), Look.PAPER))
		if inv.blocks_left() > 0:
			for place: String in inv.places:
				if inv.data["places"][place]["search"] and place not in inv.finished:
					list.add_child(_wide("Search %s" % inv.data["places"][place]["short"], func() -> void:
						host.note("Search %s?" % inv.data["places"][place]["name"], "%s reads it. If the answer is yes, you go the same half day, and the place is worked like the first scene. If it's no, you lose the half day." % inv.rules["decisions"]["judge"], [{"text": "Take it to the judge", "call": _submit.bind("search", place)}]), Look.PAPER))
		list.add_child(Look.line())
	list.add_child(Look.title("Boards", 24))
	var any := false
	for i in inv.boards.size():
		if not inv.boards[i]["pins"].is_empty():
			any = true
			list.add_child(_wide("%s the board on %s" % ["Type up" if draft.is_empty() else "Start again from", Affidavit.name_of(inv, inv.boards[i]["subject"])], func() -> void:
				if host.send({"type": "commit", "board": i}, true):
					_build(), Look.CORAL if draft.is_empty() else Look.PAPER))
	if not any:
		list.add_child(Look.wrapped("There's nothing on a board yet. Open the Case File and pin something.", 14))
	list.add_child(_wide("Open the Case File", host.open_file, Look.TEAL))
	if not inv.submitted.is_empty():
		list.add_child(Look.line())
		list.add_child(Look.title("Already sworn", 24))
		for old: Dictionary in inv.submitted:
			var what := "%s %s" % ["Arrest" if old["kind"] == "arrest" else "Fingerprint", Affidavit.name_of(inv, old["draft"]["subject"])] if old["kind"] != "search" else "Search %s" % inv.data["places"][old["place"]]["short"]
			list.add_child(Look.Speech.lines("%s. %s: %s. %s" % [inv.data["times"][old["block"]], what, "approved" if old["approved"] else "refused", " ".join(old["words"])], 13))
	return list


func _wide(text: String, action: Callable, fill: Color) -> Button:
	var button := Look.button(text, action, fill, 19)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	return button


func _submit(kind: String, place: String) -> void:
	host.send({"type": "submit", "kind": kind, "place": place})


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not host.has_note():
		get_viewport().set_input_as_handled()
		host.close_sheet()
