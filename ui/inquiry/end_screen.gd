extends "res://ui/inquiry/screen.gd"
## How the case ended and what went into it. It never says who did it.

const TrialScreen := preload("res://ui/inquiry/trial_screen.gd")

var _tab := "case"


func _page() -> Control:
	var trial: RefCounted = _game.trial
	var result: Dictionary = _game.data["debrief"][_game.ending["result"]] if trial == null else trial.data["endings"][trial.outcome]
	_accent = Signs.INVESTIGATION if trial == null else Signs.COURT
	var tabs := []
	if trial != null and not trial.votes.is_empty():
		for id: String in ["case", "jury"]:
			var pick := Kit.button({"case": "The case", "jury": "The jury"}[id], func() -> void:
				_tab = id
				_build(), _tab == id, 16)
			tabs.append(pick)
	var body: Control = TrialScreen.jury_list(self, trial) if _tab == "jury" else _case(trial, result)
	return Kit.column([_header(result["title"], "%s. %s" % [_game.data["title"], Signs.long_date(_game.date())], tabs), _kept(body, "end"),
		Kit.row([Kit.spacer(), Kit.button("Close the file", _main.show_title, true, 18)])], 12)


func _case(trial: RefCounted, result: Dictionary) -> Control:
	var record: Dictionary = _game.record()
	var left := Kit.column([_text(result["text"], 19)], 12)
	if trial != null:
		if trial.outcome in ["guilty", "plea"]:
			left.add_child(Kit.wrapped("%s. %s" % [trial.data["charges"][trial.charge]["name"], trial.data["charges"][trial.charge]["sentence"]], 17, Kit.INK, Kit.BOLD))
		if trial.outcome == "overturned":
			left.add_child(Kit.wrapped("You held back: %s." % ", ".join(trial.hidden.map(_entries.title)), 16, Kit.INK, Kit.BOLD))
		if trial.outcome == "dismissed":
			left.add_child(_text(trial.log.back()["text"], 16))
			left.add_child(Kit.wrapped(trial.log.back()["tag"] + ".", 16, Kit.INK, Kit.BOLD))
		for link: Dictionary in trial.links():
			if link["good"] and trial.outcome == "dismissed":
				continue  # the jury never got to use it
			var color := Color("1d6b3c") if link["good"] else Color("a33a28")
			left.add_child(Kit.row([Signs.icon("heard" if link["good"] else "doubt", 17, color), Kit.wrapped(link["text"], 16, Kit.INK)], 10))
	var right := Kit.column([], 6)
	_list(right, "What was proved" if record["convictions"] > 0 else "What the jury accepted", record["proved"].map(func(id: String) -> String: return trial.data["strands"][id]["name"]), "heard", "Nothing the jury could rely on.")
	_list(right, "What was lost", record["lost"].map(_entries.title), "doubt", "Nothing.")
	right.add_child(Kit.label("For the record", 20, Kit.WHITE, Kit.HEAD))
	right.add_child(Kit.wrapped("%s: %s." % [record["department"], "an arrest" if record["arrests"] > 0 else "no arrest"], 16))
	right.add_child(Kit.wrapped("%s's Office: %s." % [record["office"], "a conviction, later thrown out" if record["outcome"] == "overturned" else "a conviction" if record["convictions"] > 0 else "no conviction"], 16))
	if record["outcome"] in ["guilty", "acquitted", "overturned"] and record["attempts"] > 1:
		right.add_child(Kit.wrapped("It took two juries.", 16))
	right.custom_minimum_size.x = 380
	return Kit.row([Kit.wide(Kit.panel(left, Kit.PAPER, 22)), right], 18)


func _list(into: Control, title: String, names: Array, icon: String, none: String) -> void:
	into.add_child(Kit.label(title, 20, Kit.WHITE, Kit.HEAD))
	for text: String in names:
		into.add_child(Kit.row([Signs.icon(icon, 15), Kit.wrapped(text, 16)], 8))
	if names.is_empty():
		into.add_child(Kit.wrapped(none, 16, Kit.MUTED))
