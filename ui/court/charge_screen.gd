extends Control
## The State Attorney's Office reviews what the police brought in, and files charges. Each sheet lists what would have to be proved, and what the file has for it.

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
	add_child(Look.backdrop("res://art/rooms/state-attorney-day.png", "State Attorney's office: tall windows with the courthouse outside, law books, wood paneling"))
	add_child(Look.title_card("The charge", "State Attorney", host.when(), Look.GOLD))
	var charges: Dictionary = trial.rules["charges"]
	if charges.keys().any(trial.pre.can_file):
		host.signs(self)
	else:
		host.signs(self, "Decline to file", func() -> void: host.send({"type": "drop"}), "stop")
	add_child(Look.place(Look.portrait("reyes", "calm", trial.title_of("reyes"), Vector2(58, 72)), 290, 74))
	add_child(Look.place(Look.balloon(trial.pre.review(), 480, Vector2(-1, 0)), 368, 80))
	var x := 16.0
	var first := true
	for id: String in charges:
		var info: Dictionary = charges[id]
		var can: bool = trial.pre.can_file(id)
		var page := Look.column([Look.wrapped("The State must show", 13)], 9)
		for part: String in info["parts"]:
			var proof: Array = trial.pre.proof(part)
			var words := Look.column([Look.wrapped(trial.rules["part_names"][part].to_upper(), 20, Look.TITLE)], 2)
			words.add_child(Look.wrapped("Nothing in the file shows this." if proof.is_empty() else "In the file: %s%s." % [", ".join(proof.slice(0, 5).map(func(one: String) -> String: return "\"%s\"%s" % [trial.card(one)["title"], ", from %s" % trial.title_of(trial.card(one)["by"]) if trial.card(one).has("by") else ""])), " and %d more" % (proof.size() - 5) if proof.size() > 5 else ""], 13.5))
			page.add_child(Look.row([Look.symbol("no" if proof.is_empty() else "file", 18), words], 9))
		page.add_child(Look.line())
		page.add_child(Look.wrapped("If the jury convicts: %s." % info["range"], 14))
		page.add_child(Look.wrapped("The jury can fall back on %s." % charges[info["lighter"]]["short"] if info.has("lighter") else "There's nothing lighter to fall back on.", 14))
		var file := Look.button("File this charge" if can else "Not enough to file", func() -> void:
			host.note("File %s?" % info["short"], "A heavier charge has more to prove. The charge can't be changed after this, except in a plea.", [{"text": "File it", "call": host.send.bind({"type": "charge", "charge": id})}]), Look.CORAL, 23)
		file.disabled = not can
		var sheet := Look.column([Look.wrapped(info["name"].to_upper(), 34, Look.TITLE), Look.line(), Look.scroll(page), file], 9)
		add_child(Look.place(Look.box(sheet, Look.PAPER, 16), x, 150, 408, 552))
		if can and first:
			first = false
			Look.focus(file)
		x += 418


## What's here that may be new to the player. See tutorials.gd.
func lessons() -> Array:
	return ["charge"]
