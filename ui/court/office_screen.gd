extends Control
## Who tries the case, once the charge is filed. A case can come with its two prosecutors, and then the choice is which of them asks the questions.

const Look := preload("res://ui/look/look.gd")

var host: Control
var _team: Array = []


func _init(on: Control) -> void:
	host = on


## Two people if the case names them, and otherwise everybody in the office.
func _who() -> Array:
	return host.trial.court.get("prosecutors", host.trial.rules["prosecutors"].keys())


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var trial = host.trial
	add_child(Look.backdrop("res://art/rooms/state-attorney-day.png", "State Attorney's office: tall windows with the courthouse outside, law books, wood paneling"))
	add_child(Look.title_card("A new case", "State Attorney", host.when(), Look.GOLD))
	host.signs(self, "Take the case" if _team.size() == 2 else "", func() -> void: host.send({"type": "team", "team": _team}), "next")
	var brief := Look.column([
		Look.wrapped(("The State v. %s" % trial.title_of(trial.defendant)).to_upper(), 32, Look.TITLE),
		Look.wrapped("Charged with %s." % str(trial.rules["charges"][trial.filed]["name"]).to_lower(), 15),
		Look.wrapped(trial.card(trial.defendant)["text"], 15),
		Look.line(), Look.title("From the detectives", 22),
	], 8)
	brief.add_child(Look.wrapped("%s made the arrest. The file has %s in it." % [" and ".join(trial.inv.setup["detectives"].map(trial.title_of)), _contents()], 15))
	brief.add_child(Look.line())
	brief.add_child(Look.title("What happens now", 22))
	brief.add_child(Look.wrapped(("%s will try this. One of them asks the questions, and the other watches the jury. You decide" % " and ".join(_who().map(trial.title_of)) if _who().size() == 2 else "Two of you will try this. The first usually asks the questions, and the second watches the jury. You decide") + " how to build the State's story and get ready. Then it goes to six people.", 15))
	if host.number != host.MINE:
		# The finished files are for trying the courtroom out, so there's a way past all this.
		brief.add_child(Look.line())
		brief.add_child(Look.wrapped("In a hurry? Choose %s, and the office can lay out the story and prepare the witnesses for you." % ("who asks" if _who().size() == 2 else "two prosecutors"), 14))
		if _team.size() == 2:
			var skip := Look.button("Straight to court", func() -> void: host.send({"type": "begin", "team": _team, "choose": true}), Look.PAPER, 20)
			skip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			brief.add_child(skip)
	add_child(Look.place(Look.box(Look.scroll(brief), Look.PAPER, 14), 16, 146, 520, 556))
	add_child(Look.place(Look.box(Look.wrapped(("WHO ASKS THE QUESTIONS?" if _who().size() == 2 else "CHOOSE TWO PROSECUTORS") if _team.size() < 2 else "%s ASKS FIRST. %s WATCHES THE JURY." % [trial.title_of(_team[0]).to_upper(), trial.title_of(_team[1]).to_upper()], 24 / Look.text_scale, Look.TITLE), Look.PAPER, 12), 556, 84, 706, 50))
	var index := 0
	for id: String in _who():
		var info: Dictionary = trial.rules["prosecutors"][id]
		var side := Look.column([Look.wrapped(info["name"].to_upper(), 27, Look.TITLE), Look.wrapped(info["profile"], 14)], 8)
		var card := Look.card(Look.row([Look.portrait(id, "calm", info["name"], Vector2(130, 190)), side], 14), _pick.bind(id), Look.TEAL if id in _team else Look.PAPER, 14)
		add_child(Look.place(card, 556 + (index % 2) * 358, 150 + (index / 2) * 280, 346, 268))
		if index == 0 and _team.is_empty():
			Look.focus(card)
		index += 1


func _contents() -> String:
	var counts := []
	for kind: Array in [["evidence", "piece of evidence", "pieces of evidence"], ["statement", "statement", "statements"], ["record", "record", "records"]]:
		var many: int = host.trial.case_file.filter(func(id: String) -> bool: return host.trial.card(id)["kind"] == kind[0]).size()
		if many > 0:
			counts.append("%d %s" % [many, kind[1] if many == 1 else kind[2]])
	return counts[0] if counts.size() == 1 else "%s and %s" % [", ".join(counts.slice(0, -1)), counts[-1]]


func _pick(id: String) -> void:
	if _who().size() == 2:
		_team = [id] + _who().filter(func(other: String) -> bool: return other != id)
	elif id in _team:
		_team.erase(id)
	else:
		if _team.size() == 2:
			_team.pop_back()
		_team.append(id)
	_build()


## What's here that may be new to the player. See tutorials.gd.
func lessons() -> Array:
	return ["team"]
