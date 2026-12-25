extends Control
## The charge sheets. Each one lists what would have to be proved, and what the file has for it.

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
	host.signs(self)
	add_child(Look.place(Look.box(Look.fitted("Choose what to file against %s. A heavier charge has more to prove. If it fails, the jury may still agree on the lighter one." % trial.title_of(trial.defendant), 15, Vector2(560, 40), Look.TYPED, Look.INK, true), Look.PAPER, 8, 0), 290, 84, 580, 52))
	var charges: Dictionary = trial.rules["charges"]
	var x := 16.0
	var first := true
	for id: String in charges:
		var info: Dictionary = charges[id]
		var can: bool = trial.pre.can_file(id)
		var page := Look.column([Look.wrapped("The State must show", 13)], 9)
		for part: String in info["parts"]:
			var proof: Array = trial.pre.proof(part)
			var words := Look.column([Look.wrapped(trial.rules["part_names"][part].to_upper(), 20, Look.TITLE)], 2)
			words.add_child(Look.wrapped("Nothing in the file shows this." if proof.is_empty() else "The arrest was approved on this." if part == "identity" else "In the file: %s." % ", ".join(proof.map(func(one: String) -> String: return "\"%s\"%s" % [trial.card(one)["title"], ", from %s" % trial.title_of(trial.card(one)["by"]) if trial.card(one).has("by") else ""])), 13.5))
			page.add_child(Look.row([Look.symbol("no" if proof.is_empty() else "file", 18), words], 9))
		page.add_child(Look.line())
		page.add_child(Look.wrapped("If the jury convicts: %s." % info["range"], 14))
		page.add_child(Look.wrapped("The jury can fall back on %s." % charges[info["lighter"]]["short"] if info.has("lighter") else "There's nothing lighter to fall back on.", 14))
		var file := Look.button("File this charge" if can else "Not enough to file", func() -> void:
			host.note("File %s?" % info["short"], "The charge can't be changed after this, except in a plea.", [{"text": "File it", "call": host.send.bind({"type": "charge", "charge": id})}]), Look.CORAL, 23)
		file.disabled = not can
		var sheet := Look.column([Look.wrapped(info["name"].to_upper(), 34, Look.TITLE), Look.line(), Look.scroll(page), file], 9)
		add_child(Look.place(Look.box(sheet, Look.PAPER, 16), x, 150, 408, 552))
		if can and first:
			first = false
			Look.focus(file)
		x += 418
