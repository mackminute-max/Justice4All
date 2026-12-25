extends Control
## The judge's chambers. The defense says one part of the charge was never proved, and the State gets one answer.

const Look := preload("res://ui/look/look.gd")

var host: Control


func _init(on: Control) -> void:
	host = on


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var trial = host.trial
	add_child(Look.backdrop("res://art/rooms/chambers.png", "Judge's chambers: a heavy desk, a flag, shelves of law reports"))
	add_child(Look.title_card("In chambers", "Trial Division", host.when(), Look.GOLD))
	host.signs(self)
	add_child(Look.place(Look.portrait(trial.court["judge_id"], "calm", trial.court["judge"], Vector2(250, 375)), 120, 170))
	add_child(Look.place(Look.balloon("Mr. Salas says the State has rested without proving one thing. %s. I've read the record. Show me where it is." % trial.rules["part_names"][trial.lacking], 470, Vector2(-1, 0), 19), 410, 180))
	var ask := Look.button("Point to something the jury heard", func() -> void:
		host.choose("Your answer", func(id: String) -> bool: return trial.heard.has(id), "Point to this", _answer), Look.CORAL, 24)
	add_child(Look.place(ask, 410, 420, 470, 58))
	add_child(Look.place(Look.button("Say nothing", _answer.bind(""), Look.PAPER, 22), 410, 496, 470, 50))
	Look.focus(ask)


func _answer(id: String) -> void:
	host.send({"type": "answer", "card": id})
