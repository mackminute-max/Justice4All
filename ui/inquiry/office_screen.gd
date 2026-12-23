extends Control
## The squad room between visits: where to go, what to send out, who to search and the theory board.

const Hand := preload("res://ui/inquiry/hand.gd")
const Kit := preload("res://ui/kit.gd")

const TABS := {"places": "Go somewhere", "requests": "Lab and Records", "warrant": "Search warrant", "board": "Theory board"}

var _main: Control
var _game: RefCounted
var _desk: Dictionary  # what the player was looking at, kept by main between screens
var _confirming := ""
var _hand_scroll := 0


func _init(main: Control) -> void:
	_main = main
	_game = main.inquiry
	_desk = main.desk


func _ready() -> void:
	_build()


func _build() -> void:
	var old := find_child("HandScroll", true, false) as ScrollContainer
	if old != null:
		_hand_scroll = old.scroll_vertical
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var left: int = _game.shifts_left()
	var end := Kit.button("End shift" if left > 0 else "Finish the case", _ask_end, _game.available.is_empty(), 18)
	var tabs := Kit.row([], 6)
	for id: String in TABS:
		var tab := Kit.button(TABS[id], _pick_tab.bind(id), false, 17)
		if _desk["tab"] == id:
			tab.add_theme_stylebox_override("normal", Kit.box(Kit.RAISED, 6, 8, Kit.CORAL))
		tabs.add_child(tab)
	var middle: Control
	match _desk["tab"]:
		"places":
			middle = _places()
		"requests":
			middle = _requests()
		"warrant":
			middle = _warrant()
		_:
			middle = _theory()
	var body := Kit.row([Kit.wide(Kit.column([tabs, middle], 12)), Hand.build(_game, {
		"filter": _desk["filter"], "picked": _picked(), "note": _note, "usable": _usable, "on_pick": _pick,
		"on_filter": func(id: String) -> void:
			_desk["filter"] = id
			_build()})], 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(Kit.page(Kit.column([
		Kit.row([Kit.column([Kit.label("The squad room", 28, Kit.WHITE, Kit.HEAD),
			Kit.label("%s. Shift %d of %d, %s after this one" % [_game.shift_name(), _game.shift, _game.data["shifts"].size(), "none" if left == 0 else str(left)], 15, Kit.MUTED)], 0),
			Kit.spacer(), end]),
		body], 12)))
	if _desk["shift"] != _game.shift:
		_desk["shift"] = _game.shift
		_desk["news"] = 0
	if _confirming != "":
		add_child(Kit.modal(_confirm(), 540))
	elif _desk["news"] < _game.news.size():
		add_child(Kit.modal(_news(), 680))
	_settle.call_deferred()


func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var hand := find_child("HandScroll", true, false) as ScrollContainer
	if hand != null:
		hand.scroll_vertical = _hand_scroll


# --- Go somewhere ---


func _places() -> Control:
	var squad := Kit.row([], 10)
	if _desk["detective"] not in _game.available:
		_desk["detective"] = _game.available[0] if not _game.available.is_empty() else ""
	for id: String in _game.setup["detectives"]:
		var info: Dictionary = _game.DETECTIVES[id]
		var ready: bool = id in _game.available
		var left: Array = _game.techniques[id].map(func(t: String) -> String: return _game.TECHNIQUES[t]["name"])
		squad.add_child(Kit.wide(Kit.card(Kit.column([
			Kit.label(info["name"], 18, Kit.INK, Kit.TYPED),
			Kit.wrapped(info["eye"] if ready else "Already out this shift.", 15, Kit.INK_SOFT),
			Kit.wrapped("Techniques left: " + (", ".join(left) if not left.is_empty() else "none"), 14, Kit.INK_SOFT)], 1),
			func() -> void:
				_desk["detective"] = id
				_build(), Kit.PAPER if ready else Kit.PAPER_DIM.darkened(0.15), id == _desk["detective"], ready)))
	var list := Kit.column([], 8)
	for id: String in _game.places:
		var info: Dictionary = _game.data["places"][id]
		var open: bool = _game.is_open(id)
		var parts := [Kit.label(info["name"], 18, Kit.INK, Kit.TYPED)]
		var notes := []
		if not open:
			notes.append(info["gone_text"])
		else:
			if _game.visited.has(id):
				notes.append("Visited.")
			if info.has("last_shift"):
				notes.append("Last chance: %s." % _game.data["shifts"][info["last_shift"] - 1])
		if not notes.is_empty():
			parts.append(Kit.wrapped(" ".join(notes), 15, Kit.INK_SOFT if not info.has("last_shift") else Color("a33a28")))
		var can: bool = open and _desk["detective"] != ""
		list.add_child(Kit.card(Kit.column(parts, 0), func() -> void: _main.send_inquiry({"type": "visit", "detective": _desk["detective"], "place": id}),
				Kit.PAPER if can else Kit.PAPER_DIM.darkened(0.15), false, can))
	var hint := "Choose a detective, then a place. Each detective makes one visit a shift."
	if _game.available.is_empty():
		hint = "Both detectives have been out. Send something to the lab, work on your theory or end the shift."
	return _fill(Kit.column([squad, Kit.wrapped(hint, 15, Kit.MUTED), Kit.scroll(list)], 10))


# --- Lab and Records ---


func _requests() -> Control:
	var id: String = _desk["request"]
	var parts := [Kit.wrapped("Pick a card and send it. The lab takes physical things. Records takes anything. Most answers come back next shift.", 16, Kit.MUTED),
		Kit.label("%d of %d requests left this shift" % [_game.requests_left, _game.REQUESTS_PER_SHIFT], 17, Kit.AQUA, Kit.BOLD)]
	if id != "":
		var card: Dictionary = _game.card(id)
		parts.append(Kit.panel(Kit.column([Kit.wrapped(card["title"], 18, Kit.INK, Kit.TYPED), Kit.wrapped(card["text"], 16, Kit.INK)], 3), Kit.PAPER))
		var buttons := Kit.row([], 10)
		for desk: String in ["lab", "records"]:
			var problem: String = _game.can_request(desk, id)
			var send := Kit.button("Send to the lab" if desk == "lab" else "Ask Records", func() -> void:
				_desk["request"] = ""
				_main.send_inquiry({"type": "request", "desk": desk, "card": id}), problem == "", 18)
			send.disabled = problem != ""
			send.tooltip_text = problem
			buttons.add_child(send)
		parts.append(buttons)
	parts.append(Kit.label("Out now", 20, Kit.WHITE, Kit.HEAD))
	for request: Dictionary in _game.pending:
		var wait: int = request["due"] - _game.shift
		parts.append(Kit.wrapped("%s: %s. Back %s." % ["Lab" if request["desk"] == "lab" else "Records", _game.card(request["card"])["title"],
				"next shift" if wait == 1 else "in %d shifts" % wait], 16))
	if _game.pending.is_empty():
		parts.append(Kit.wrapped("Nothing.", 16, Kit.MUTED))
	for detective: String in _game.setup["detectives"]:
		if "favor" in _game.techniques[detective]:
			var problem: String = _game.technique_problem(detective, "favor")
			var favor := Kit.button("Call in a favor", func() -> void: _main.send_inquiry({"type": "technique", "detective": detective, "technique": "favor"}), false, 17)
			favor.disabled = problem != ""
			parts.append(Kit.row([favor, Kit.wrapped(_game.TECHNIQUES["favor"]["text"], 15, Kit.MUTED)]))
	return _fill(Kit.scroll(Kit.column(parts, 12)))


# --- Search warrant ---


func _warrant() -> Control:
	var parts := [Kit.wrapped("Choose a place and up to three cards that connect it to the robbery. A judge hears you once a shift.", 16, Kit.MUTED)]
	var targets: Array = _game.search_targets()
	if _desk["target"] not in targets:
		_desk["target"] = ""
	for id: String in targets:
		parts.append(Kit.card(Kit.label(_game.data["warrants"][id]["name"], 17, Kit.INK, Kit.TYPED), func() -> void:
			_desk["target"] = id
			_build(), Kit.PAPER, id == _desk["target"]))
	parts.append(_slot(_desk["grounds"], 3, "Your grounds", "", func(id: String) -> void:
		_desk["grounds"].erase(id)
		_build()))
	var go := Kit.button("Ask the judge", func() -> void:
		var cards: Array = _desk["grounds"].duplicate()
		_desk["grounds"] = []
		_main.send_inquiry({"type": "warrant", "place": _desk["target"], "cards": cards}), true, 18)
	go.disabled = _desk["target"] == "" or _desk["grounds"].is_empty() or not _game.warrant_ready()
	parts.append(Kit.row([go]))
	if not _game.warrant_ready():
		parts.append(Kit.wrapped("The judge has already heard you this shift.", 15, Kit.GOLD))
	return _fill(Kit.scroll(Kit.column(parts, 10)))


# --- Theory board ---


func _theory() -> Control:
	var who: String = _game.board["who"]
	var parts := [Kit.wrapped("Pick a part of the board, then cards from the Case File. Click a pinned card to take it off. Nobody will tell you if you're right.", 15, Kit.MUTED)]
	var name_card := Kit.card(Kit.row([Kit.label("Who did it?", 16, Kit.INK, Kit.BOLD),
			Kit.label(_game.card(who)["title"] if who != "" else "Pick a person", 17, Kit.INK if who != "" else Kit.INK_SOFT, Kit.TYPED)]),
			_pick_slot.bind("who"), Kit.PAPER, _desk["slot"] == "who")
	parts.append(name_card)
	for slot: String in _game.data["board"]:
		var info: Dictionary = _game.data["board"][slot]
		parts.append(_slot(_game.board[slot], info["size"], info["name"], slot, func(id: String) -> void:
			var cards: Array = _game.board[slot].duplicate()
			cards.erase(id)
			_desk["slot"] = slot
			_send({"type": "board", "slot": slot, "value": cards})))
	var arrest := Kit.button("Arrest %s" % (_game.card(who)["title"] if who != "" else "someone"), _ask.bind("arrest"), true, 18)
	arrest.disabled = who == ""
	var ask := Kit.button("Show it to the prosecutor", func() -> void: _send({"type": "review"}), false, 17)
	ask.disabled = who == "" or not _game.review_ready()
	parts.append(Kit.row([ask, Kit.spacer(), arrest]))
	if not _game.review_ready():
		var words := Kit.column([Kit.label("Ana Reyes, for the State. She reads it once a shift.", 15, Kit.INK_SOFT, Kit.BOLD)], 6)
		for question: String in _game.review:
			words.add_child(Kit.wrapped("\"%s\"" % question, 16, Kit.INK, Kit.TYPED))
		if _game.review.is_empty():
			words.add_child(Kit.wrapped("\"I have no more questions. That doesn't mean a jury won't.\"", 16, Kit.INK, Kit.TYPED))
		parts.append(Kit.panel(words, Kit.PAPER))
	return _fill(Kit.scroll(Kit.column(parts, 10)))


## A titled group of pinned cards. slot is the board part it selects, or "" for the warrant.
func _slot(cards: Array, size: int, title: String, slot: String, on_remove: Callable) -> Control:
	var head := Kit.row([Kit.label(title, 16, Kit.INK, Kit.BOLD), Kit.spacer(), Kit.label("%d of %d" % [cards.size(), size], 14, Kit.INK_SOFT)])
	var body := Kit.column([Kit.card(head, _pick_slot.bind(slot) if slot != "" else func() -> void: pass, Kit.PAPER, slot != "" and _desk["slot"] == slot)], 4)
	var pinned := Kit.flow([], 6)
	for id: String in cards:
		pinned.add_child(Kit.button(_game.card(id)["title"], on_remove.bind(id), false, 15))
	if not cards.is_empty():
		body.add_child(pinned)
	return body


# --- The hand ---


func _picked() -> Array:
	match _desk["tab"]:
		"requests":
			return [_desk["request"]]
		"warrant":
			return _desk["grounds"]
		"board":
			return [_game.board["who"]] + _game.board["window"] + _game.board["car"] + _game.board["others"]
	return []


func _note(id: String) -> String:
	if _desk["tab"] == "requests" and (_game.requested.has("lab:" + id) or _game.requested.has("records:" + id)):
		return "Sent"
	return ""


func _usable(id: String) -> bool:
	var kind: String = _game.card(id)["kind"]
	match _desk["tab"]:
		"requests":
			return _game.can_request("lab", id) == "" or _game.can_request("records", id) == ""
		"warrant":
			return kind in ["evidence", "statement"]
		"board":
			return kind == "person" if _desk["slot"] == "who" else kind in ["evidence", "statement"]
	return true


func _pick(id: String) -> void:
	match _desk["tab"]:
		"requests":
			_desk["request"] = id
		"warrant":
			if id in _desk["grounds"]:
				_desk["grounds"].erase(id)
			elif _desk["grounds"].size() < 3:
				_desk["grounds"].append(id)
		"board":
			var slot: String = _desk["slot"]
			if slot == "who":
				_desk["slot"] = "window"
				_desk["filter"] = "all"
				_send({"type": "board", "slot": "who", "value": id})
				return
			var cards: Array = _game.board[slot].duplicate()
			if id in cards:
				cards.erase(id)
			elif cards.size() < _game.data["board"][slot]["size"]:
				cards.append(id)
			_send({"type": "board", "slot": slot, "value": cards})
			return
	_build()


func _pick_slot(slot: String) -> void:
	_desk["slot"] = slot
	_desk["filter"] = "person" if slot == "who" else "all"
	_build()


func _pick_tab(id: String) -> void:
	_desk["tab"] = id
	_build()


func _send(command: Dictionary) -> void:
	_main.send_inquiry(command, false)
	if _game.phase == "office":
		_build()
	else:
		_main.refresh_inquiry()


# --- Sheets over the screen ---


func _news() -> Control:
	var list := Kit.column([], 16)
	for item: Dictionary in _game.news.slice(_desk["news"]):
		var parts := [Kit.wrapped(item["title"], 20, Kit.INK, Kit.HEAD), Kit.wrapped(item["text"], 17, Kit.INK, Kit.TYPED)]
		if not item["gives"].is_empty():
			parts.append(Kit.wrapped("New: " + Hand.gained(_game, item["gives"]), 15, Color("1f6f66"), Kit.BOLD))
		list.add_child(Kit.column(parts, 4))
	var go := Kit.button("Continue", func() -> void:
		_desk["news"] = _game.news.size()
		_build(), true, 18)
	var holder := Kit.scroll(list)
	holder.custom_minimum_size.y = mini(440, 130 * (_game.news.size() - _desk["news"]) + 100)
	return Kit.column([Kit.label(_game.shift_name(), 16, Kit.INK_SOFT, Kit.BOLD), holder, Kit.row([go])], 12)


func _ask(what: String) -> void:
	_confirming = what
	_build()


func _ask_end() -> void:
	if _game.shifts_left() == 0:
		_ask("close")
	elif not _game.available.is_empty():
		_ask("end")
	else:
		_end()


func _end() -> void:
	_desk["tab"] = "places"
	_main.send_inquiry({"type": "end_shift"})


func _confirm() -> Control:
	var title := "End the shift?"
	var text := ""
	var label := "End shift"
	var action := _end
	match _confirming:
		"end":
			var names: Array = _game.available.map(func(id: String) -> String: return _game.DETECTIVES[id]["name"])
			text = "%s hasn't been out yet." % names[0] if names.size() == 1 else "Neither detective has been out yet."
		"arrest":
			title = "Arrest %s?" % _game.card(_game.board["who"])["title"]
			text = "The investigation ends here. Whatever is in the Case File is what the State takes to court."
			label = "Make the arrest"
			action = func() -> void: _main.send_inquiry({"type": "arrest"})
		"close":
			title = "Time is up"
			text = "This is the last shift. Make an arrest from the theory board, or close the case with nobody charged."
			label = "Close the case"
			action = func() -> void: _main.send_inquiry({"type": "close"})
	return Kit.column([Kit.label(title, 28, Kit.INK, Kit.HEAD), Kit.wrapped(text, 17, Kit.INK),
		Kit.row([Kit.button(label, action, true, 18), Kit.button("Not yet", _ask.bind(""), false, 18)])], 14)


func _fill(node: Control) -> Control:
	node.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return node
