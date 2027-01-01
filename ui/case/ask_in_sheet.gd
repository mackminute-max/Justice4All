extends Control
## Asking somebody to come in and talk, on the telephone or face to face. Both ways of asking show the exact words first.
## They can say no, and they answer once in a half shift.

const Look := preload("res://ui/look/look.gd")

var host: Control
var inv: RefCounted
var _person: String
var _by := ""
var _reply := ""


func _init(on: Control, person: String) -> void:
	host = on
	inv = host.inv
	_person = person
	size = Look.STAGE


func _ready() -> void:
	_by = _askers()[0]
	_build()


func _calling() -> bool:
	return inv.phase == "desk"


## Whoever is talking to them, or either partner at the District.
func _askers() -> Array:
	return inv.setup["detectives"].filter(func(by: String) -> bool: return _calling() or inv.talks.get(by, "") == _person)


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var room := "district_%s" % ("day" if inv.first_half() else "night") if _calling() else str(inv.data["sits"][_person][0])
	add_child(Look.backdrop("res://art/rooms/%s.png" % room, ""))
	add_child(Look.title_card("Ask them in", "On the telephone" if _calling() else "Face to face", host.when()))
	var close := Look.sign_button("Back" if _reply != "" else "Never mind", "back", _done, Look.PAPER, 19)
	add_child(close)
	Look.focus(close)
	add_child(Look.place(Look.portrait(_person, inv.expression(_person), host.title_of(_person), Vector2(240, 352)), 16, 146))
	add_child(Look.place(Look.box(Look.title(host.title_of(_person), 25 / Look.text_scale), Look.PAPER, 10, 4), 28, 478))
	var page := Look.column([], 14)
	if _reply != "":
		_answered(page)
	else:
		_ways(page)
	add_child(Look.place(Look.box(Look.scroll(page), Look.PAPER, 18, 8), 290, 146, 720, 540 if _reply == "" else 300))


func _ways(page: VBoxContainer) -> void:
	page.add_child(Look.wrapped("Nobody is under arrest, so they can say no. They'll answer once this half shift.%s" % (" It takes one call." if _calling() else ""), 15))
	var askers := _askers()
	if askers.size() > 1:
		var who := Look.row([], 10)
		for by: String in askers:
			var inside := Look.row([Look.portrait(by, "calm", host.title_of(by), Vector2(48, 62)), Look.title("%s asks" % host.first_name(by), 21)], 10)
			var pick := Look.card(inside, func() -> void:
				_by = by
				_build(), Look.TEAL if by == _by else Look.PAPER, 8)
			pick.custom_minimum_size.x = 230
			pick.accessibility_name = "%s asks" % host.first_name(by)
			who.add_child(pick)
		page.add_child(who)
	for how: String in ["persuade", "pressure"]:
		var way: Dictionary = inv.rules["ask_in"][how]
		var words := Look.column([Look.row([Look.symbol(way["icon"], 26), Look.title(way["name"], 25)], 10),
			Look.wrapped("\"%s\"" % inv.ask_in_line(_by, how, _person), 20, Look.LETTERER), Look.wrapped(way["text"], 13.5)], 6)
		var card := Look.card(words, _ask.bind(how), Look.PAPER, 14)
		card.accessibility_name = way["name"]
		page.add_child(card)


func _ask(how: String) -> void:
	if not host.send({"type": "ask_in", "by": _by, "person": _person, "how": how}, true):
		return
	if _calling():
		_reply = inv.answer["text"]
		_build()
	else:
		_done()  # the answer is in the conversation


func _answered(page: VBoxContainer) -> void:
	page.add_child(Look.row([Look.Speech.balloon(_reply, 640)]))
	if not inv.coming.has(_person):
		page.add_child(Look.wrapped("That's a no for this half shift. You can still go and see them.", 16))
		return
	page.add_child(Look.wrapped("They'll come in now, or in the next half shift. The interview takes both partners and the half shift.", 16))
	var now := Look.button("Sit down with them", func() -> void:
		host.close_sheet()
		host.send({"type": "sit_down", "person": _person}), Look.CORAL, 22)
	page.add_child(Look.row([now, Look.button("Later", _done, Look.PAPER, 22)], 12))
	Look.focus(now)


func _done() -> void:
	host.close_sheet()
	host.refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not host.has_note():
		get_viewport().set_input_as_handled()
		_done()


## What's here that may be new to the player. See tutorials.gd.
func lessons() -> Array:
	return ["ask_in"]
