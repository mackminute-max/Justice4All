extends Control
## The motions hearing. The judge goes through what the defense wants kept out, one thing at a time, and rules on each.

const Look := preload("res://ui/look/look.gd")

var host: Control
var _at := 0


func _init(on: Control) -> void:
	host = on


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var trial = host.trial
	var motion: Dictionary = trial.pre.motions[_at]
	add_child(Look.backdrop("res://art/rooms/courtroom.png", "The courtroom with nobody in the jury box: the judge's bench, and two lawyers' tables"))
	add_child(Look.title_card("Motions", "Before the trial", host.when(), Look.GOLD))
	host.signs(self)
	add_child(Look.place(Look.portrait(trial.lawyer()["art"], "calm", trial.lawyer()["name"], Vector2(170, 235)), 60, 170))
	add_child(Look.place(Look.balloon(motion["text"], 640, Vector2(-1, 0)), 260, 176))
	add_child(Look.place(Look.portrait(trial.court["judge_id"], "calm", trial.court["judge"], Vector2(170, 235)), 1050, 330))
	var ruling := "%s%s" % ["" if not motion["answered"] else "I have the State's answer. ", motion["said"]]
	add_child(Look.place(Look.balloon(ruling, 640, Vector2(1, 0)), 380, 386))
	var names: Array = motion["cards"].keys().filter(func(id: String) -> bool: return trial.kept_out.has(id)).map(func(id: String) -> String: return trial.card(id)["title"])
	var some: Array = motion["cards"].keys().filter(func(id: String) -> bool: return trial.limited.has(id)).map(func(id: String) -> String: return trial.card(id)["title"])
	var lines := []
	if not names.is_empty():
		lines.append("Kept out: %s." % ", ".join(names))
	if not some.is_empty():
		lines.append("Limited use: %s." % ", ".join(some))
	if lines.is_empty():
		lines.append("Everything stays in.")
	add_child(Look.place(Look.box(Look.fitted("\n".join(lines), 15, Vector2(616, 76)), Look.PAPER, 12), 380, 570, 640, 100))
	var last: bool = _at == trial.pre.motions.size() - 1
	var next := Look.button("Proceed", func() -> void:
		if last:
			host.send({"type": "hearing_done"})
		else:
			_at += 1
			_build(), Look.CORAL, 26)
	add_child(Look.place(next, 1050, 600, 212, 58))
	Look.focus(next)


## What's here that may be new to the player. See tutorials.gd.
func lessons() -> Array:
	return ["hearing"]
