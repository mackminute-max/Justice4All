extends Control
## The scene as it was left. The photos show what was there, with markers where they stood.

const Look := preload("res://ui/look/look.gd")
const RoomView := preload("res://ui/case/room_view.gd")

var host: Control
var _area := ""
var _back: Callable
var _place := ""


func _init(on: Control, back: Callable, place := "") -> void:
	host = on
	_back = back
	_place = place if place != "" else str(on.inv.data["scene"]["place"])
	size = Look.STAGE
	_area = host.inv.scene(_place)["areas"].keys()[0]


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var inv = host.inv
	add_child(RoomView.new(inv, _area, [], inv.visible_items(_area), host.title_of, func(id: String) -> void:
		host.note(host.title_of(id), inv.card(id)["text"] if id in inv.case_file else "It's in the photo. Nobody examined it, and nobody collected it.")))
	add_child(Look.title_card(inv.scene(_place)["areas"][_area]["name"], "Scene photos", _when()))
	var y := 144.0
	for id: String in inv.scene(_place)["areas"]:
		var door := Look.button(inv.scene(_place)["areas"][id]["name"], func() -> void:
			_area = id
			_build(), Look.TEAL if id == _area else Look.PAPER, 20 / Look.text_scale)
		door.alignment = HORIZONTAL_ALIGNMENT_LEFT
		add_child(Look.place(door, 16, y, 172, 40))
		y += 48
	var close := Look.sign_button("Close", "back", _back, Look.CORAL, 19)
	add_child(close)
	Look.focus(close)


func _when() -> String:
	for search: Dictionary in host.inv.court["searches"]:
		if search["place"] == _place:
			return host.inv.data["times"][search["block"]]
	return host.inv.data["times"][0]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not host.has_note():
		get_viewport().set_input_as_handled()
		_back.call()
