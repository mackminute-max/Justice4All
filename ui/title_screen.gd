extends Control
## The first page: start the prototype, or go to the earlier version.

const Inquiry := preload("res://src/inquiry/inquiry.gd")
const Kit := preload("res://ui/kit.gd")

const HOW := [
	["The Case File is what you know.", "Every person, place, object and statement you find becomes a card. There are no dice."],
	["You make the questions.", "Play a card on someone to ask about it, pin down a detail, or confront them with proof."],
	["People run out of patience.", "The same question gets the same answer, so think about what to ask and what to show."],
	["Then prove it in court.", "Six shifts, two detectives, one arrest. What you found, and how you got it, is all the State has at trial."],
]

var _main: Control
var _squad: Array = ["cruz", "price"]


func _init(main: Control) -> void:
	_main = main


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		child.queue_free()
	var rules := Kit.row([], 12)
	for rule: Array in HOW:
		rules.add_child(Kit.wide(Kit.panel(Kit.column([Kit.wrapped(rule[0], 18, Kit.WHITE, Kit.BOLD), Kit.wrapped(rule[1], 16, Kit.MUTED)], 4))))
	var people := Kit.row([], 10)
	for id: String in Inquiry.DETECTIVES:
		var info: Dictionary = Inquiry.DETECTIVES[id]
		var parts := [Kit.wrapped(info["name"], 18, Kit.INK, Kit.TYPED), Kit.wrapped(info["eye"], 15, Kit.INK_SOFT)]
		for technique: String in info["techniques"]:
			parts.append(Kit.wrapped(Inquiry.TECHNIQUES[technique]["name"], 15, Kit.INK, Kit.BOLD))
			parts.append(Kit.wrapped(Inquiry.TECHNIQUES[technique]["text"], 14, Kit.INK_SOFT))
		var chosen: bool = id in _squad
		people.add_child(Kit.wide(Kit.card(Kit.column(parts, 3), _toggle.bind(id), Kit.PAPER if chosen else Kit.PAPER_DIM, chosen)))
	var begin := Kit.button("Open the case", func() -> void: _main.start_inquiry({"case": "blue_marlin", "detectives": _squad.duplicate(), "panel": randi() % 1000}), true, 20)
	begin.disabled = _squad.size() != 2
	var footer := Kit.row([Kit.button("Play version 2 instead", _main.show_setup, false, 16), Kit.button("Skip to court (shows who did it)", _main.start_in_court, false, 16), Kit.spacer()])
	if _main.has_inquiry():
		footer.add_child(Kit.button("Continue", _main.resume_inquiry, false, 20))
	footer.add_child(begin)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(Kit.page(Kit.column([
		Kit.row([Kit.label("Dade 86", 40, Kit.WHITE, Kit.HEAD), Kit.spacer(), Kit.label("Miami, 1986", 18, Kit.CORAL, Kit.TYPED)]),
		Kit.wrapped("The Blue Marlin Payroll, from the crime scene to the verdict. If you've played this case before, don't trust what you remember.", 18, Kit.MUTED),
		rules, Kit.row([Kit.label("Two detectives", 24, Kit.WHITE, Kit.HEAD), Kit.label("%d of 2 chosen" % _squad.size(), 15, Kit.MUTED)]),
		people, gap, footer], 16)))


func _toggle(id: String) -> void:
	if id in _squad:
		_squad.erase(id)
	else:
		if _squad.size() == 2:
			_squad.pop_front()
		_squad.append(id)
	_build()
