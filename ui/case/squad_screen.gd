extends "res://ui/look/talking.gd"
## The start or the end of a half shift at the District: somebody on the squad has a question for the two detectives.
## Sometimes the player picks who answers and how. It never touches the case.
## On the way somewhere it's only the two of them, and they never talk about the case.

var _scene: Dictionary
var _picked := -1
var _next: Callable


func _init(on: Control, scene: Dictionary, next: Callable) -> void:
	super(on)
	_scene = scene
	_next = next


func _ready() -> void:
	_listen()
	_hear()
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_focus = null
	_buttons = {}
	var block := int(_scene["block"])
	# By the end of an afternoon it's dark out.
	var night: bool = not host.inv.daylight(block) or _scene["at"] == "end" and not host.inv.first_half(block)
	var when: String = host.inv.name_of_time(int(_scene["block"])).replace(", ", " / ")
	if _scene["at"] == "car":
		add_child(Look.backdrop("res://art/panels/open-1-1-district.png", "The street, through the windshield"))
		add_child(Look.title_card("In the car", "On the way", when))
		for i in 2:
			_rider(host.inv.setup["detectives"][i], 24 + 256 * i)
	else:
		add_child(Look.backdrop("res://art/rooms/district_%s.png" % ("night" if night else "day"), "The squad room"))
		add_child(Look.title_card("The front desk" if _scene["from"] == "varney" else "The squad room", "Tamiami District", when))
		_speaker(_scene["from"], "calm", host.squad(_scene["from"])["name"])
	var said := [_spoken(_scene["lines"])]
	if _picked >= 0:
		var reply: Dictionary = _scene["replies"][_picked]
		said.append(_spoken([[reply["by"], reply["say"]]] + reply["lines"]))
	if _talk(said, Rect2(536, 84, 382, 560)) and _open():
		_choices()
	# After the talk has had its say, which is when it knows whether the end has been seen.
	host.signs(self, "Skip" if _open() else "Proceed", _done, "next")
	if _focus != null:
		Look.focus(_focus)


## One of the two in the front seat.
func _rider(id: String, left: float) -> void:
	var name_: String = host.squad(id)["name"]
	add_child(Look.place(Look.portrait(id, "calm", name_, Vector2(240, 352)), left, 104))
	var sign_ := Look.box(Look.title(name_, 20 / Look.text_scale), Look.PAPER, 8, 4)
	add_child(sign_)
	sign_.reset_size()
	sign_.position = Vector2(left + 120 - sign_.get_combined_minimum_size().x / 2, 462)


## Whether the squad is still waiting to hear something.
func _open() -> bool:
	return not _heard or _picked < 0 and _scene.has("replies")


func _spoken(lines: Array) -> Array:
	var out := []
	for line: Array in lines:
		if line[0] == "":
			out.append(Look.Speech.told(line[1], 366))
		elif line[0] == _scene["from"]:
			out.append_array(Look.Speech.says(line[1], 366, 500))
		else:
			out.append_array(Look.Speech.voice(str(host.squad(line[0])["name"]).get_slice(" ", 0), line[1], 366, 500))
	return out


func _choices() -> void:
	var list := Look.column([], 9)
	for i in _scene["replies"].size():
		var reply: Dictionary = _scene["replies"][i]
		var name_ := str(host.squad(reply["by"])["name"]).get_slice(" ", 0)
		var card := Look.card(Look.column([Look.title(name_, 17), Look.wrapped("\"%s\"" % reply["say"], 15, Look.LETTERER)], 3), _press.bind(str(i)), Look.PAPER, 11)
		card.accessibility_name = "%s: %s" % [name_, reply["say"]]
		list.add_child(card)
		if _focus == null:
			_focus = card
	add_child(Look.place(Look.clipboard("Who answers?", list, Vector2(340, 486), 372), 924, 200))


func _press(which: String) -> void:
	_picked = int(which)
	host.view["squad"][_scene["id"]] = _picked
	host.save()
	_hear()
	_build()


func _done() -> void:
	_next.call()
