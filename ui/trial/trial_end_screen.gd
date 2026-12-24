extends "res://ui/investigation/end_screen.gd"
## How the trial ended, what the investigation did to it, and the closed door. It never says if the verdict was right.

const Votes := preload("res://ui/trial/base_screen.gd")
const TITLES := {"guilty": "Guilty", "acquitted": "Not guilty", "plea": "A guilty plea", "dropped": "Nolle prosequi", "dismissed": "Directed verdict"}

var _trial: RefCounted


func _init(main: Control) -> void:
	super(main)
	_trial = main.trial
	_accent = Signs.COURT


func _page() -> Control:
	var tabs := []
	for id: String in ["result", "links", "photos", "door"]:
		var tab := Kit.button({"result": "The verdict", "links": "What the investigation did here", "photos": "Scene photos", "door": "The closed door"}[id], func() -> void:
			_tab = id
			_build(), _tab == id, 16)
		tab.set_meta("key", "tab:" + id)
		tabs.append(tab)
	tabs.append(Kit.button("Back to the start", _main.show_start, false, 16))
	var body: Control
	match _tab:
		"links": body = _carried()
		"photos": body = _photos()
		"door": body = _door()
		_: body = _ending()
	return Kit.column([_bar(TITLES[_trial.outcome], "The State v. %s" % _entries.title(_trial.defendant), tabs), _fill(body)], 12)


func _ending() -> Control:
	var who: String = _entries.title(_trial.defendant)
	var charge: Dictionary = _trial.rules["charges"].get(_trial.charge, {})
	var words: String = {
		"guilty": "%s is found guilty of %s." % [who, charge.get("name", "").to_lower()],
		"plea": "%s stands up and pleads guilty to %s. It takes four minutes." % [who, charge.get("name", "").to_lower()],
		"acquitted": "%s walks out through the front doors. Nobody can be tried twice for the same crime." % who,
		"dropped": "The State files a single page, and %s goes home." % who,
		"dismissed": "%s doesn't let it go to the jury. %s is free to leave." % [_trial.court["judge"], who]}[_trial.outcome]
	var parts := [_text(words, 20)]
	if _trial.outcome in ["guilty", "plea"]:
		parts.append(_text(charge["sentence"], 18))
	if _trial.outcome == "dismissed":
		for entry: Dictionary in _trial.log:
			parts.append(_text(entry["text"], 17))
			parts.append(Kit.wrapped(entry["tag"] + ".", 16, Votes.DARK_RED, Kit.BOLD))
	for vote: Dictionary in _trial.votes:
		var info: Dictionary = _trial.juror(vote["juror"])
		parts.append(Kit.row([Signs.icon("heard" if vote["final"] else "out", 15, Votes.DARK_GREEN if vote["final"] else Votes.DARK_RED), Kit.wrapped("%s: \"%s\"" % [info["name"], vote["reason"]], 15, Kit.INK, Kit.TYPED)], 8))
	parts.append(Kit.wrapped("Nobody has told you if they were right.", 16, Kit.INK_SOFT))
	return _long_sheet(parts)


func _carried() -> Control:
	var parts := [Kit.wrapped("What the investigation did here", 26, Kit.INK, Kit.HEAD)]
	for link: Dictionary in _trial.links:
		var color: Color = Votes.DARK_GREEN if link["good"] else Votes.DARK_RED
		parts.append(Kit.row([Signs.icon("heard" if link["good"] else "out", 16, color), _text(link["text"], 16, Kit.INK, Kit.BODY)], 9))
	if parts.size() == 1:
		parts.append(Kit.wrapped("Nothing your detectives did came back, for better or worse.", 16, Kit.INK_SOFT))
	return _long_sheet(parts)
