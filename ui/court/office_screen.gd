extends Control
## The State Attorney's Office on the morning of the trial: the charge, the promises, and who tries the case.

const Look := preload("res://ui/look/look.gd")

var host: Control
var _team: Array = []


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
	add_child(Look.title_card("Ready for trial", "State Attorney", host.when(), Look.GOLD))
	host.signs(self, "Go to court" if _team.size() == 2 else "", func() -> void: host.send({"type": "begin", "team": _team}), "next")
	var brief := Look.column([
		Look.wrapped(("The State v. %s" % trial.title_of(trial.defendant)).to_upper(), 32, Look.TITLE),
		Look.wrapped("Charge: %s." % trial.charge_name(), 17),
		Look.line(), Look.title("What you promise the jury", 22),
	], 8)
	for part: String in trial.promises:
		brief.add_child(Look.wrapped(trial.court["parts"][part][trial.defendant], 15))
	brief.add_child(Look.line())
	brief.add_child(Look.title("From the defense", 22))
	var names: Array = trial.defense.witnesses.map(func(info: Dictionary) -> String: return trial.title_of(info["id"]))
	brief.add_child(Look.wrapped("%s is for the defense. %s" % [trial.lawyer()["name"], "Witness list: %s." % ", ".join(names) if not names.is_empty() else "There's nobody on the witness list."], 15))
	if trial.defense.notice != "":
		brief.add_child(Look.wrapped(trial.defense.notice, 15))
	brief.add_child(Look.wrapped("%s doesn't have to testify, and nobody has to say if it will happen." % trial.title_of(trial.defendant), 15))
	var sheet := Look.box(Look.scroll(brief), Look.PAPER, 14)
	add_child(Look.place(sheet, 16, 146, 520, 556))
	add_child(Look.place(Look.box(Look.wrapped("CHOOSE TWO PROSECUTORS" if _team.size() < 2 else "%s ASKS FIRST. %s WATCHES THE JURY." % [trial.title_of(_team[0]).to_upper(), trial.title_of(_team[1]).to_upper()], 24 / Look.text_scale, Look.TITLE), Look.PAPER, 12), 556, 84, 706, 50))
	var index := 0
	for id: String in trial.rules["prosecutors"]:
		var info: Dictionary = trial.rules["prosecutors"][id]
		var side := Look.column([Look.wrapped(info["name"].to_upper(), 27, Look.TITLE), Look.wrapped(info["profile"], 14)], 8)
		var card := Look.card(Look.row([Look.portrait(id, "calm", info["name"], Vector2(130, 190)), side], 14), _pick.bind(id), Look.TEAL if id in _team else Look.PAPER, 14)
		add_child(Look.place(card, 556 + (index % 2) * 358, 150 + (index / 2) * 280, 346, 268))
		if index == 0 and _team.is_empty():
			Look.focus(card)
		index += 1


func _pick(id: String) -> void:
	if id in _team:
		_team.erase(id)
	else:
		if _team.size() == 2:
			_team.pop_back()
		_team.append(id)
	_build()
