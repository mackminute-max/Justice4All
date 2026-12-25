extends Control
## The first page: choose two detectives and open the case, or go to the earlier version.

const Art := preload("res://ui/inquiry/art.gd")
const Inquiry := preload("res://src/inquiry/inquiry.gd")
const Kit := preload("res://ui/kit.gd")
const Signs := preload("res://ui/inquiry/signs.gd")

var _main: Control
var _squad: Array = ["cruz", "price"]


func _init(main: Control) -> void:
	_main = main


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var people := Kit.row([], 12)
	for id: String in Inquiry.DETECTIVES:
		var info: Dictionary = Inquiry.DETECTIVES[id]
		var parts := [Art.portrait(id, "calm", 190, info["name"]), Kit.wrapped(info["name"], 19, Kit.INK, Kit.BOLD), Kit.wrapped(info["eye"], 15, Kit.INK_SOFT)]
		for technique: String in info["techniques"]:
			parts.append(Kit.row([Signs.icon("technique", 15, Color("8a5a00")), Kit.wrapped(Inquiry.TECHNIQUES[technique]["name"], 15, Kit.INK, Kit.BOLD)], 6))
		var tile := Kit.card(Kit.column(parts, 4), _toggle.bind(id), Kit.PAPER if id in _squad else Kit.PAPER_DIM, id in _squad)
		var hit := tile.get_child(0) as Button
		hit.accessibility_name = info["name"]
		hit.tooltip_text = "\n".join(info["techniques"].map(func(t: String) -> String: return "%s: %s" % [Inquiry.TECHNIQUES[t]["name"], Inquiry.TECHNIQUES[t]["text"]]))
		people.add_child(Kit.wide(tile))
	var begin := Kit.button("Open the case", func() -> void: _main.start_inquiry({"case": "blue_marlin", "detectives": _squad.duplicate(), "panel": randi() % 1000}), false, 20)
	begin.disabled = _squad.size() != 2
	var footer := Kit.row([Kit.button("Closed door", _main.show_records, false, 15), Kit.button("Skip to the Blue Marlin trial", _main.start_in_court, false, 15), Kit.button("Version 2", _main.show_setup, false, 15), Kit.button("Case generator (development tool)", _main.show_casegen, false, 15), Kit.spacer()])
	if _main.has_inquiry():
		footer.add_child(Kit.button("Continue", _main.resume_inquiry, false, 20))
	footer.add_child(begin)
	var test := Kit.panel(Kit.row([Kit.column([Kit.label("New rules test: The Starlite Rink", 20, Kit.WHITE, Kit.BOLD),
		Kit.label("One small robbery, from the report to the verdict.", 15, Kit.MUTED)], 0), Kit.spacer(), Kit.button("Play the test", _main.show_investigation, true, 20)]), Kit.PANEL, 12)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(Kit.page(Kit.column([
		Kit.row([Kit.label("Dade 84", 48, Kit.WHITE, Kit.HEAD), Kit.spacer(), Kit.label("Metro-Dade, 1984", 18, Kit.CORAL, Kit.TYPED)]),
		test,
		Kit.wrapped("The Blue Marlin Payroll", 24, Kit.WHITE, Kit.TYPED),
		Kit.wrapped("Find out who took it, then prove it to six strangers. Choose two detectives.", 17, Kit.MUTED),
		people, gap, footer], 14)))


func _toggle(id: String) -> void:
	if id in _squad:
		_squad.erase(id)
	else:
		if _squad.size() == 2:
			_squad.pop_front()
		_squad.append(id)
	_build()
