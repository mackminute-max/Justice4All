extends Control
## The report, and the choice of two partners out of four.

const Art := preload("res://ui/inquiry/art.gd")
const Catalog := preload("res://src/io/catalog.gd")
const Kit := preload("res://ui/kit.gd")
const Signs := preload("res://ui/inquiry/signs.gd")

var _host: Control
var _rules: Dictionary = Catalog.load_json("res://data/investigation/rules.json")
var _case: Dictionary = Catalog.load_json("res://data/investigation/starlite.json")
var _squad: Array = []


func _init(host: Control) -> void:
	_host = host


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var report := Kit.column([Kit.wrapped("Robbery, Thursday, March 8, 1984", 18, Kit.INK, Kit.BOLD)], 8)
	for line: String in _case["report"]:
		report.add_child(Kit.wrapped(line, 17, Kit.INK, Kit.TYPED))
	var people := Kit.row([], 12)
	for id: String in _rules["detectives"]:
		var info: Dictionary = _rules["detectives"][id]
		var ability: Dictionary = _rules["abilities"][info["ability"]]
		var tile := Kit.card(Kit.column([
			Kit.row([Art.portrait(id, "calm", 108, info["name"]), Kit.wide(Kit.column([Kit.wrapped(info["name"], 19, Kit.INK, Kit.BOLD), Kit.wrapped(Signs.capital(info["personality"]), 15, Kit.INK_SOFT, Kit.BOLD)], 2))], 10),
			Kit.wrapped(info["profile"], 15, Kit.INK),
			Kit.row([Signs.icon("technique", 15, Color("8a5a00")), Kit.wrapped(ability["name"], 15, Kit.INK, Kit.BOLD)], 6),
			Kit.wrapped(ability["text"], 14, Kit.INK_SOFT)], 6), _toggle.bind(id), Kit.PAPER if id in _squad else Kit.PAPER_DIM, id in _squad)
		(tile.get_child(0) as Button).accessibility_name = info["name"]
		(tile.get_child(0) as Button).set_meta("key", "pick:" + id)
		people.add_child(Kit.wide(tile))
	var begin := Kit.button("Drive to the scene", func() -> void: _host.start(_squad.duplicate()), true, 20)
	begin.disabled = _squad.size() != 2
	var foot := Kit.row([Kit.button("Back to the title", _host.leave, false, 15), Kit.spacer()])
	foot.add_child(Kit.button("Skip to the Starlite trial", _host.skip_to_trial, false, 18))
	if _host.has_save():
		foot.add_child(Kit.button("Continue the last game", _host.resume, false, 18))
	foot.add_child(begin)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(Kit.page(Kit.column([Kit.row([Kit.label(_case["title"], 36, Kit.WHITE, Kit.HEAD), Kit.spacer(), Kit.label(_case["number"], 18, Kit.CORAL, Kit.TYPED)]),
		Kit.panel(report, Kit.PAPER, 18), Kit.wrapped("Choose two partners. The captain gives you three days.", 17, Kit.MUTED), people, gap, foot], 12)))


func _toggle(id: String) -> void:
	if id in _squad:
		_squad.erase(id)
	else:
		if _squad.size() == 2:
			_squad.pop_front()
		_squad.append(id)
	_build()
