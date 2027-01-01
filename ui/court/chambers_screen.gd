extends Control
## The judge's chambers: what the jury shouldn't hear. If the State has rested without proving something, it gets one answer.
## For anything else, the judge has heard enough already.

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
	var chamber: Dictionary = trial.chamber
	add_child(Look.backdrop("res://art/rooms/chambers.png", "Judge's chambers: a heavy desk, a flag, shelves of law reports"))
	add_child(Look.title_card("In chambers", "Away from the jury", host.when(), Look.GOLD))
	host.signs(self)
	var judge: String = trial.court["judge_id"]
	var lawyer: Dictionary = trial.lawyer()
	var raised: bool = chamber["from"] == "lawyer"
	add_child(Look.place(Look.portrait(lawyer["art"], "calm", lawyer["name"], Vector2(170, 235)), 60, 160))
	add_child(Look.place(Look.portrait(judge, "calm", trial.court["judge"], Vector2(170, 235)), 1050, 330))
	add_child(Look.place(Look.balloon(chamber["said"], 640, Vector2(-1, 0) if raised else Vector2(1, 0)), 260 if raised else 380, 166))
	if chamber["ruling"] == "":
		add_child(Look.place(Look.balloon(chamber["judge"], 640, Vector2(1, 0)), 380, 350))
		var ask := Look.button("Point to something the jury heard", func() -> void:
			host.choose("Your answer", func(id: String) -> bool: return trial.heard.has(id), "Point to this", _answer), Look.CORAL, 24)
		add_child(Look.place(ask, 380, 520, 470, 58))
		add_child(Look.place(Look.button("Say nothing", _answer.bind(""), Look.PAPER, 22), 380, 594, 470, 50))
		Look.focus(ask)
		return
	add_child(Look.place(Look.balloon(chamber["ruling"], 640, Vector2(1, 0)), 380, 350))
	var next := Look.button("Proceed", host.send.bind({"type": "leave_chambers"}), Look.CORAL, 26)
	add_child(Look.place(next, 1050, 600, 212, 58))
	Look.focus(next)


func _answer(id: String) -> void:
	host.send({"type": "answer", "card": id})


## What's here that may be new to the player. See tutorials.gd.
func lessons() -> Array:
	return ["chambers"]
