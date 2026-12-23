extends Control
## The outcome, what really happened, what was missed, and the score.

const Kit := preload("res://ui/kit.gd")

var _main: Control
var _run: RefCounted


func _init(main: Control) -> void:
	_main = main
	_run = main.run


func _ready() -> void:
	var headline := _headline()
	var body := Kit.row([_story(), _findings(), _score()], 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(Kit.page(Kit.column([
		Kit.label(headline[0], 40, Kit.WHITE, Kit.HEAD), Kit.wrapped(headline[1], 18, Kit.MUTED), body,
		Kit.row([Kit.label("Case number %d" % _run.setup["seed"], 15, Kit.MUTED), Kit.spacer(),
			Kit.button("Replay this case", func() -> void: _main.start(_run.setup.duplicate(true)), false, 18),
			Kit.button("New case", _main.show_setup, true, 18)]),
	], 12)))


func _headline() -> Array:
	var truth: Dictionary = _run.case_data["truth"]
	var guilty: bool = _run.defendant == truth["culprit"]
	var name: String = _run.case_data["suspects"].get(_run.defendant, {"name": ""})["name"]
	match _run.disposition:
		"convicted":
			return ["Guilty", "%s did it, and you proved it." % name if guilty else "%s was innocent. Leo Marsh took the payroll and was never charged." % name]
		"acquitted":
			return ["Not guilty", ("%s did it, but %s wasn't proved to the jury." % [name, _unproved()]) if guilty else "%s was innocent, and the jury got it right." % name]
		"withdrawn":
			return ["Charge dropped", "%s did it, and walks away." % name if guilty else "%s was innocent. You stopped in time." % name]
	return ["Unsolved", "Nobody was charged. Leo Marsh took the payroll."]


func _unproved() -> String:
	var missing := []
	var ledger: Dictionary = _run.trial.verdict["ledger"]
	for issue: String in ledger:
		if not ledger[issue]["proved"]:
			missing.append("\"%s\"" % _run.case_data["issue_names"][issue].to_lower())
	return " and ".join(missing)


func _story() -> Control:
	var list := Kit.column([], 10)
	for event: Array in _run.case_data["truth"]["timeline"]:
		var time := Kit.label(event[0], 16, Kit.CORAL, Kit.TYPED)
		time.custom_minimum_size.x = 54
		time.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		list.add_child(Kit.row([time, Kit.wrapped(event[1], 16, Kit.WHITE)]))
	return Kit.wide(Kit.column([Kit.label("What really happened", 22, Kit.WHITE, Kit.HEAD), Kit.scroll(list)], 8), 380)


func _findings() -> Control:
	var list := Kit.column([], 10)
	for item: Array in _run.case_data["truth"]["key_findings"]:
		var found: bool = _run.cards.has(item[0])
		list.add_child(Kit.column([Kit.wrapped("%s: %s" % ["Found" if found else "Missed", item[1]], 16, Kit.AQUA if found else Kit.GOLD, Kit.BOLD)]
				+ ([] if found else [Kit.wrapped(item[2], 15, Kit.MUTED)]), 0))
	return Kit.wide(Kit.column([Kit.label("Key evidence", 22, Kit.WHITE, Kit.HEAD), Kit.scroll(list)], 8), 340)


func _score() -> Control:
	var result: Dictionary = _run.score()
	var list := Kit.column([Kit.row([Kit.label("Score", 24, Kit.INK, Kit.HEAD), Kit.spacer(), Kit.label("%d of 100" % result["total"], 24, Kit.INK, Kit.HEAD)])], 6)
	for part: String in result["parts"]:
		list.add_child(Kit.row([Kit.label(part, 16, Kit.INK_SOFT), Kit.spacer(), Kit.label(str(result["parts"][part]), 16, Kit.INK, Kit.BOLD)]))
	var sheet := Kit.panel(list, Kit.PAPER, 18)
	sheet.custom_minimum_size.x = 270
	sheet.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return sheet
