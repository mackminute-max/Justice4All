extends Control
## The trial: the issues to prove, the plays available now, and the transcript.

const Kit := preload("res://ui/kit.gd")
const CourtText := preload("res://ui/court_text.gd")

var _main: Control
var _run: RefCounted
var _trial: RefCounted
var _text: CourtText
var _confirming := false


func _init(main: Control) -> void:
	_main = main
	_run = main.run
	_trial = main.run.trial
	_text = CourtText.new(main.run)


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		child.queue_free()
	var body := Kit.row([_issues(), _plays(), _transcript()], 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(Kit.page(Kit.column([_header(), body], 12)))
	if _confirming:
		add_child(Kit.modal(Kit.column([
			Kit.label("Drop the charge?", 28, Kit.INK, Kit.HEAD),
			Kit.wrapped("%s goes free and there is no trial. This ends the case." % _text.defendant(), 17, Kit.INK),
			Kit.row([Kit.button("Drop it", func() -> void: _main.send({"type": "withdraw"}), true, 18), Kit.button("Go on", _confirm.bind(false), false, 18)]),
		], 14), 460))


func _header() -> Control:
	var line := Kit.row([Kit.column([
		Kit.label("The State v. %s" % _text.defendant(), 28, Kit.WHITE, Kit.HEAD),
		Kit.label("For the defense: %s" % _trial.attorneys["defense"].values()[0]["name"], 15, Kit.MUTED)], 0), Kit.spacer()], 12)
	if _trial.phase not in ["openings", "call", "closing"]:
		for id: String in _trial.uses["state"]:
			var left: int = _trial.uses["state"][id]
			line.add_child(Kit.panel(Kit.column([Kit.label(_trial.attorneys["state"][id]["name"], 15, Kit.WHITE, Kit.BOLD),
					Kit.label("%d play%s left" % [left, "" if left == 1 else "s"], 14, Kit.AQUA if left > 0 else Kit.MUTED)], 0), Kit.PANEL, 8))
	if _trial.phase == "pretrial":
		line.add_child(Kit.button("Drop the charge", _confirm.bind(true)))
	return line


func _issues() -> Control:
	var list := Kit.column([], 10)
	for issue: String in _run.case_data["issues"]:
		var standing: Dictionary = _trial.score(issue)
		var status := "Proved" if standing["proved"] else "Not proved yet"
		var parts := [Kit.wrapped(_run.case_data["issue_names"][issue], 18, Kit.WHITE, Kit.TYPED),
				Kit.label("%s: %d of %d points" % [status, maxi(standing["total"], 0), standing["needed"]], 16, Kit.AQUA if standing["proved"] else Kit.GOLD, Kit.BOLD)]
		for claim: Dictionary in _trial.claims.values():
			if issue in claim["issues"] and claim["original"] > 0:
				var value: int = claim["weight"] * claim["polarity"]
				parts.append(Kit.row([Kit.label("%+d" % value, 15, Kit.AQUA if value > 0 else Kit.CORAL if value < 0 else Kit.MUTED, Kit.BOLD),
						Kit.wrapped(_trial.sources[claim["source"]]["name"], 15, Kit.MUTED)], 8))
		if standing["persuasion"] != 0:
			parts.append(Kit.label("%+d from closing arguments" % standing["persuasion"], 15, Kit.MUTED))
		list.add_child(Kit.panel(Kit.column(parts, 3)))
	list.add_child(Kit.wrapped("Each needs at least 2 points, from two different sources. Evidence for the defense counts against you and raises the total you need.", 15, Kit.MUTED))
	var side := Kit.scroll(list)
	side.custom_minimum_size.x = 290
	side.size_flags_horizontal = Control.SIZE_FILL
	return side


func _plays() -> Control:
	var heading: Array = _text.phase_heading()
	var list := Kit.column([], 9)
	var news := _news()
	if not news.is_empty():
		var lines := news.map(func(entry: Dictionary) -> Control: return Kit.wrapped(_text.describe(entry), 15, Kit.WHITE))
		list.add_child(Kit.panel(Kit.column(lines, 6)))
	var groups := {}
	var passing := false
	for play: Dictionary in _trial.legal_plays():
		if play["type"] == "pass":
			passing = true
			continue
		var key := [play["type"], play.get("claim", play.get("source", play.get("issue", "")))]
		if play["type"] == "argue":
			key[1] = _trial.argued_issues(play["issue"])[0]  # Linked issues are one argument.
			if play["issue"] != key[1]:
				continue
		if not groups.has(key):
			groups[key] = []
		groups[key].append(play)
	for key: Array in groups:
		list.add_child(_group(groups[key]))
	if groups.is_empty():
		list.add_child(Kit.wrapped("Nothing left to do here.", 16, Kit.MUTED))
	var middle := Kit.column([Kit.wrapped(heading[0], 24, Kit.WHITE, Kit.HEAD), Kit.wrapped(heading[1], 16, Kit.MUTED), Kit.scroll(list)], 8)
	if passing:
		middle.add_child(Kit.row([Kit.spacer(), Kit.button(_text.pass_label(), _send.bind({"type": "pass"}), false, 17)]))
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return middle


## One thing to do, with a button for each prosecutor who could do it.
func _group(plays: Array) -> Control:
	var first: Dictionary = plays[0]
	var detail: Array = _text.play_detail(first)
	var parts := [Kit.wrapped(detail[0], 17, Kit.INK, Kit.BOLD)]
	if detail[1] != "":
		parts.append(Kit.wrapped(detail[1], 15, Kit.INK_SOFT))
	var buttons := Kit.flow()
	for play: Dictionary in plays:
		if not play.has("attorney"):
			buttons.add_child(Kit.button("Choose", _send.bind(play)))
			continue
		var name: String = _trial.attorneys["state"][play["attorney"]]["name"]
		var odds := ""
		if play["type"] in ["test", "retest", "clarify", "argue"]:
			odds = "  %s" % Kit.percent(_trial.chance(play))
		elif play["type"] == "ask":
			odds = "  " + _text.ask_odds(play)
		buttons.add_child(Kit.button(name + odds, _send.bind(play)))
	parts.append(buttons)
	return Kit.panel(Kit.column(parts, 5), Kit.PAPER, 12)


## What happened after the player's last move, including that move.
func _news() -> Array:
	var from: int = _trial.log.size()
	while from > 0 and _trial.log[from - 1]["side"] == "defense":
		from -= 1
	return _trial.log.slice(maxi(from - 1, 0))


func _transcript() -> Control:
	var list := Kit.column([], 8)
	var entries: Array = _trial.log.duplicate()
	entries.reverse()
	for entry: Dictionary in entries:
		list.add_child(Kit.wrapped(_text.describe(entry), 15, Kit.WHITE if entry["side"] == "state" else Kit.CORAL.lightened(0.35)))
	if entries.is_empty():
		list.add_child(Kit.wrapped("The court record starts here.", 15, Kit.MUTED))
	var side := Kit.column([Kit.label("Transcript, newest first", 22, Kit.WHITE, Kit.HEAD), Kit.scroll(list)], 8)
	side.custom_minimum_size.x = 290
	return side


func _send(play: Dictionary) -> void:
	_main.send({"type": "court", "play": play})


func _confirm(open: bool) -> void:
	_confirming = open
	_build()
