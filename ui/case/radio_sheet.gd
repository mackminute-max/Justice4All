extends Control
## The radio in the car: one call to the District on each trip, for something the desk can do while the detectives are out.

const Look := preload("res://ui/look/look.gd")

# request, name, icon
const CALLS := [["records", "Records", "drawer"], ["broadcast", "Patrol broadcast", "radio"], ["favor", "Call in a favor", "star"], ["book_polygraph", "Book the polygraph examiner", "polygraph"], ["arrest", "Put out a BOLO", "cuffs"]]

var host: Control
var inv: RefCounted
var _what := ""


func _init(on: Control) -> void:
	host = on
	inv = host.inv
	size = Look.STAGE


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	add_child(Look.backdrop("res://art/rooms/district_%s.png" % ("day" if inv.block % 2 == 0 else "night"), ""))
	add_child(Look.title_card("The radio", "One call to the District", host.when()))
	var close := Look.sign_button("Never mind", "back", host.close_sheet, Look.PAPER, 19)
	add_child(close)
	Look.focus(close)
	var kinds := Look.column([], 10)
	for call_: Array in CALLS + ([["patrol", "Car at closing", "radio"]] if inv.needs_patrol() else []):
		var words := Look.row([Look.symbol(call_[2], 30), Look.wrapped(call_[1].to_upper(), 21, Look.TITLE)], 12)
		var card := Look.card(words, _choose.bind(call_[0]), Look.TEAL if call_[0] == _what else Look.PAPER, 12)
		card.accessibility_name = call_[1]
		kinds.add_child(card)
	add_child(Look.place(Look.box(kinds, Look.PAPER, 16, 8), 16, 146, 330))
	var calls: Dictionary = inv.rules["varney"]
	add_child(Look.place(Look.portrait("varney", "calm", inv.rules["squad"]["varney"]["name"], Vector2(200, 280)), 1050, 420))
	add_child(Look.place(Look.balloon(calls["open"][inv.block % calls["open"].size()] if _what == "" else calls["ask"][_what], 232, Vector2(0, 1), 19.0), 1022, 220))
	if _what == "":
		return
	var list := Look.column([], 8)
	for entry: Array in _targets():
		list.add_child(Look.card(Look.wrapped(entry[0], 14.5), _send.bind(entry[1]), Look.PAPER, 10))
	if list.get_child_count() == 0:
		list.add_child(Look.wrapped("There's nothing to ask for.", 16))
	add_child(Look.place(Look.box(Look.scroll(list), Look.PAPER, 16, 8), 362, 146, 640, 556))


func _choose(what: String) -> void:
	if what == "book_polygraph":
		_send({"type": "book_polygraph"})
		return
	_what = what
	_build()


## What each call can be about: [words, request].
func _targets() -> Array:
	var kind := func(id: String) -> String: return "place" if inv.data["places"].has(id) else str(inv.card(id)["kind"])
	var known: Array = inv.case_file + inv.places
	match _what:
		"patrol": return [["Starlite on Bird Road", {"type": "patrol"}]]
		"records":
			return known.filter(func(id: String) -> bool: return kind.call(id) in ["person", "place", "statement"] and not inv.requested.has(id)).map(func(id: String) -> Array:
				return [host.title_of(id) if kind.call(id) != "statement" else "%s: \"%s\"" % [host.title_of(inv.card(id)["by"]), inv.card(id)["text"]], {"type": "records", "card": id}])
		"broadcast":
			return known.filter(func(id: String) -> bool: return kind.call(id) in ["person", "topic"] and not inv.asked.has("broadcast:" + id)).map(func(id: String) -> Array: return [host.title_of(id), {"type": "broadcast", "target": id}])
		"favor":
			var records: Array = inv.requests.filter(func(entry: Dictionary) -> bool: return entry["card"] != "").map(func(entry: Dictionary) -> Array: return ["Records: %s" % host.title_of(entry["card"]), {"type": "favor", "desk": "records", "card": entry["card"]}])
			return inv.waiting_at_lab().map(func(id: String) -> Array: return ["The lab: %s" % host.title_of(id), {"type": "favor", "desk": "lab", "card": id}]) + records
		"arrest":
			return known.filter(func(id: String) -> bool: return kind.call(id) == "person" and inv.data["people"].has(id) and not inv.data["people"][id].get("minor", false)).map(func(id: String) -> Array: return [host.title_of(id), {"type": "arrest", "person": id, "how": "apb"}])
	return []


func _send(request: Dictionary) -> void:
	var why: String = inv.radio_problem()
	if why != "":
		host.note("Not now", why.left(1).to_upper() + why.substr(1) + ".")
		return
	if request["type"] == "arrest":
		host.note("Put out a BOLO on %s?" % host.title_of(request["person"]), "Every patrol car gets the name, and they'll be under arrest by the start of the next half shift. If a judge finds no probable cause, the case is thrown out for good.", [{"text": "Put it out", "call": _call.bind(request)}])
	else:
		_call(request)


func _call(request: Dictionary) -> void:
	if not host.send({"type": "radio", "request": request}, true):
		return
	var reply: Dictionary = inv.answer
	host.close_sheet()
	host.refresh()
	for id: String in reply.get("gives", []):
		host.view["read"][id] = true
	host.note(reply["title"], reply["text"])


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not host.has_note():
		get_viewport().set_input_as_handled()
		host.close_sheet()
