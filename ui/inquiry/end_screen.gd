extends Control
## What happened after the arrest, what really happened, and what was missed.

const Kit := preload("res://ui/kit.gd")
const TrialScreen := preload("res://ui/inquiry/trial_screen.gd")

var _main: Control
var _game: RefCounted
var _open := false  # the solution stays closed until the player asks for it


func _init(main: Control) -> void:
	_main = main
	_game = main.inquiry


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		child.queue_free()
	var info: Dictionary = _game.data["debrief"]
	var trial: RefCounted = _game.trial
	var result: Dictionary = info[_game.ending["result"]] if trial == null else trial.data["endings"][trial.outcome]
	var left := Kit.column([Kit.label(result["title"], 36, Kit.INK, Kit.HEAD), Kit.wrapped(result["text"], 18, Kit.INK, Kit.TYPED)], 12)
	if trial != null:
		_add_trial(left, trial)
	if _open:
		left.add_child(Kit.label("What really happened", 24, Kit.INK, Kit.HEAD))
		left.add_child(Kit.wrapped(info["truth"], 17, Kit.INK))
	else:
		left.add_child(Kit.wrapped("You can try the case again without seeing the solution.", 17, Kit.INK_SOFT))
		left.add_child(Kit.row([Kit.button("Show what really happened", func() -> void:
			_open = true
			_build(), false, 18)]))
	var right := Kit.column([Kit.label("How you worked it", 24, Kit.WHITE, Kit.HEAD)], 8)
	var stats: Dictionary = _game.stats
	right.add_child(Kit.wrapped("Visits: %d. Cards played on people: %d. Plays that told you something new: %d." % [stats["visits"], stats["plays"], stats["useful"]], 16))
	right.add_child(Kit.wrapped("%d confrontation%s with the wrong card." % [stats["bad"], "" if stats["bad"] == 1 else "s"], 16))
	if _open:
		right.add_child(Kit.label("What you never found", 24, Kit.WHITE, Kit.HEAD))
		for id: String in _game.ending["missed"]:
			var card: Dictionary = _game.card(id)
			right.add_child(Kit.panel(Kit.column([Kit.wrapped(card["title"], 16, Kit.INK, Kit.TYPED), Kit.wrapped(card["text"], 15, Kit.INK)], 1), Kit.PAPER, 10))
		if _game.ending["missed"].is_empty():
			right.add_child(Kit.wrapped("Nothing that mattered.", 16, Kit.MUTED))
	var side := Kit.scroll(right)
	side.custom_minimum_size.x = 400
	side.size_flags_horizontal = Control.SIZE_SHRINK_END
	var sheet := Kit.panel(Kit.scroll(left), Kit.PAPER, 24)
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var body := Kit.row([sheet, side], 16)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(Kit.page(Kit.column([body, Kit.row([Kit.spacer(), Kit.button("Back to the start", _main.show_title, true, 18)])], 12)))


## The sentence, what the judge said if the case ended early, and what the investigation did to the trial.
func _add_trial(left: Control, trial: RefCounted) -> void:
	if trial.outcome in ["guilty", "plea"]:
		left.add_child(Kit.wrapped("%s. %s" % [trial.data["charges"][trial.charge]["name"], trial.data["charges"][trial.charge]["sentence"]], 18, Kit.INK, Kit.BOLD))
	if trial.outcome == "overturned":
		left.add_child(Kit.wrapped("You held back: %s." % ", ".join(trial.hidden.map(func(id: String) -> String: return trial.card(id)["title"])), 17, Kit.INK, Kit.BOLD))
	if trial.outcome == "dismissed":
		var last: Dictionary = trial.log.back()
		left.add_child(Kit.wrapped(last["text"], 17, Kit.INK, Kit.TYPED))
		left.add_child(Kit.wrapped(last["tag"] + ".", 17, Kit.INK, Kit.BOLD))
	left.add_child(Kit.label("What the investigation did to the case", 24, Kit.INK, Kit.HEAD))
	for link: Dictionary in trial.links():
		left.add_child(Kit.row([Kit.label("Helped" if link["good"] else "Hurt", 16, TrialScreen.GREEN if link["good"] else TrialScreen.RED, Kit.BOLD), Kit.wrapped(link["text"], 17, Kit.INK)], 12))
	if not trial.votes.is_empty():
		left.add_child(Kit.label("The jury", 24, Kit.INK, Kit.HEAD))
		left.add_child(TrialScreen.jury_list(trial))
