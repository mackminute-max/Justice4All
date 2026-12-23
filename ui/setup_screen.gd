extends Control
## Pick a desk, two detectives, two prosecutors and a difficulty before seeing the case.

const Catalog := preload("res://src/io/catalog.gd")
const Kit := preload("res://ui/kit.gd")

## Each desk has one case so far, and a pair of detectives that suits it.
const DESKS := {"blue_marlin": ["bell", "cruz"], "coral_court": ["price", "cruz"]}
const MODES := {
	"story": "10 scenes. Rolls lean your way.",
	"standard": "8 scenes.",
	"expert": "7 scenes. Rolls lean against you.",
}

var _main: Control
var _detectives: Dictionary = Catalog.load_json("res://data/detectives.json")
var _prosecutors: Dictionary = Catalog.attorneys()["state"]
var _actions: Dictionary = Catalog.load_json("res://data/actions.json")
var _case := "blue_marlin"
var _squad: Array = DESKS["blue_marlin"].duplicate()
var _team: Array = ["reyes", "cole"]
var _mode := "standard"
var _seed := ""


func _init(main: Control) -> void:
	_main = main


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		child.queue_free()
	var seed_field := LineEdit.new()
	seed_field.placeholder_text = "Random"
	seed_field.text = _seed
	seed_field.custom_minimum_size.x = 130
	seed_field.text_changed.connect(func(text: String) -> void: _seed = text)
	var begin := Kit.button("Open the case", _begin, true, 20)
	begin.disabled = _squad.size() != 2 or _team.size() != 2
	var footer := Kit.row([Kit.label("Case number", 15, Kit.MUTED), seed_field,
			Kit.label("The same number and choices replay the same dice.", 15, Kit.MUTED), Kit.spacer(),
			Kit.button("Back", _main.show_title)])
	if _main.has_save():
		footer.add_child(Kit.button("Continue last case", _main.resume, false, 20))
	footer.add_child(begin)
	var modes := Kit.row([], 10)
	for id: String in MODES:
		modes.add_child(Kit.wide(Kit.card(Kit.column([Kit.label(id.capitalize(), 20, Kit.INK, Kit.HEAD),
				Kit.wrapped(MODES[id], 15, Kit.INK_SOFT)], 0), _pick_mode.bind(id), _fill(_mode == id), _mode == id)))
	add_child(Kit.page(Kit.column([
		Kit.row([Kit.label("Crime & Justice", 40, Kit.WHITE, Kit.HEAD), Kit.spacer(), Kit.label("Miami, 1986", 18, Kit.CORAL, Kit.TYPED)]),
		Kit.wrapped("Investigate with four detective assignments per scene. Arrest someone when your file supports it. Then prove it: the jury sees only what you get into evidence.", 17, Kit.MUTED),
		_heading("Two detectives", _squad.size()),
		_people(_detectives.keys().filter(func(id: String) -> bool: return not _detectives[id]["sergeant"]), _squad, _detective_card),
		_heading("Two prosecutors", _team.size()),
		_people(_prosecutors.keys(), _team, _prosecutor_card),
		Kit.row([Kit.wide(Kit.column([Kit.label("Desk", 22, Kit.WHITE, Kit.HEAD), _desks()])),
			Kit.wide(Kit.column([Kit.label("Difficulty", 22, Kit.WHITE, Kit.HEAD), modes]))], 24),
		_career(), _stretch(), footer,
	], 10)))


func _desks() -> Control:
	var line := Kit.row([], 10)
	for id: String in DESKS:
		var info: Dictionary = Catalog.load_json("res://data/cases/%s.json" % id)
		line.add_child(Kit.wide(Kit.card(Kit.column([Kit.label(info["desk"], 20, Kit.INK, Kit.HEAD),
				Kit.wrapped(info["blurb"], 15, Kit.INK_SOFT)], 0), _pick_desk.bind(id), _fill(_case == id), _case == id)))
	return line


## Cards earned in earlier cases. They join the starting deck.
func _career() -> Control:
	var cards: Array = _main.career["cards"]
	if cards.is_empty():
		return Kit.wrapped("Score 60 or more on a case to earn a permanent card for later ones.", 15, Kit.MUTED)
	var names := cards.map(func(id: String) -> String: return _actions[id]["name"])
	return Kit.row([Kit.wrapped("Career cards in your deck: %s" % ", ".join(names), 15, Kit.AQUA), Kit.button("Reset career", _main.reset_career, false, 14)])


func _pick_desk(id: String) -> void:
	_case = id
	_squad = DESKS[id].duplicate()
	_build()


func _heading(text: String, chosen: int) -> Control:
	return Kit.row([Kit.label(text, 22, Kit.WHITE, Kit.HEAD), Kit.label("%d of 2 chosen" % chosen, 15, Kit.MUTED)])


func _people(ids: Array, chosen: Array, build: Callable) -> Control:
	var line := Kit.row([], 10)
	for id: String in ids:
		line.add_child(Kit.wide(Kit.card(build.call(id), _toggle.bind(chosen, id), _fill(id in chosen), id in chosen)))
	return line


func _detective_card(id: String) -> Control:
	var person: Dictionary = _detectives[id]
	return Kit.column([Kit.label(person["name"], 18, Kit.INK, Kit.TYPED), _skills(person["skills"], 4)], 2)


func _prosecutor_card(id: String) -> Control:
	var person: Dictionary = _prosecutors[id]
	var skills := person.duplicate()
	skills.erase("name")
	return Kit.column([Kit.label(person["name"], 18, Kit.INK, Kit.TYPED), _skills(skills, 3)], 2)


## The strongest skills, highest first.
func _skills(skills: Dictionary, shown: int) -> Control:
	var names := skills.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return skills[a] > skills[b])
	var list := Kit.column([], 0)
	for skill: String in names.slice(0, shown):
		list.add_child(Kit.row([Kit.label(skill.capitalize(), 15, Kit.INK_SOFT), Kit.spacer(), Kit.label(str(skills[skill]), 15, Kit.INK, Kit.BOLD)]))
	return list


func _toggle(chosen: Array, id: String) -> void:
	if id in chosen:
		chosen.erase(id)
	else:
		if chosen.size() == 2:
			chosen.pop_front()
		chosen.append(id)
	_build()


func _pick_mode(id: String) -> void:
	_mode = id
	_build()


func _begin() -> void:
	var number := absi(_seed.hash()) if _seed != "" and not _seed.is_valid_int() else _seed.to_int()
	if _seed == "":
		number = randi_range(1000, 999999)
	_main.start({"case": _case, "extras": _main.career["cards"].duplicate(), "seed": number, "mode": _mode, "detectives": _squad.duplicate(), "attorneys": _team.duplicate()})


func _fill(selected: bool) -> Color:
	return Kit.PAPER if selected else Kit.PAPER_DIM


func _stretch() -> Control:
	var node := Control.new()
	node.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return node
