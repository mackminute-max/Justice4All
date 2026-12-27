extends Control
## A development tool for reading generated cases. The truth stays closed until it is asked for.

const Generator := preload("res://src/casegen/generator.gd")
const Kit := preload("res://ui/kit.gd")
const Writer := preload("res://src/casegen/writer.gd")
const MAX_SEED := 999999

var case := {}
var page := "case"  # "case", "truth" or the role being looked at
var _main: Control
var _crime := "robbery"
var _seed := 1
var _asked := "random"
var _seed_box: LineEdit
var _notice := ""


func _init(main: Control) -> void:
	_main = main


func _ready() -> void:
	_load()


## Makes the case for the current settings and shows its first page.
func _load() -> void:
	case = Generator.generate(_crime, _seed, _asked)
	page = "case"
	_notice = ""
	# For comparing what two machines made from the same settings.
	print("%s: %s" % [Writer.setting(case), JSON.stringify(case).sha256_text().left(16)])
	_build()


func set_case(crime: String, run_seed: int, asked := "random") -> void:
	_crime = crime
	_seed = clampi(run_seed, 1, MAX_SEED)
	_asked = asked
	_load()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	add_child(Kit.page(Kit.column([_settings(), _pages(), _body()], 12)))


func _settings() -> Control:
	var crimes: Array = Generator.CRIMES.map(func(id: String) -> Control: return Kit.button(Generator.data()["crimes"][id]["name"], set_case.bind(id, _seed, _asked), id == _crime))
	_seed_box = LineEdit.new()
	_seed_box.text = str(_seed)
	_seed_box.custom_minimum_size.x = 120
	_seed_box.select_all_on_focus = true
	_seed_box.accessibility_name = "Seed"
	_seed_box.tooltip_text = "Type a seed from 1 to %d and press Enter. You can also paste a copied case." % MAX_SEED
	_seed_box.text_submitted.connect(enter)
	var choice := OptionButton.new()
	choice.accessibility_name = "Complication"
	var ids: Array = ["random", "none"] + Generator.data()["complications"].keys()
	for id: String in ids:
		choice.add_item({"random": "Complication: left to chance", "none": "No complication"}.get(id, Generator.data()["complications"].get(id, {}).get("name", id)))
	choice.select(ids.find(_asked))
	choice.item_selected.connect(func(index: int) -> void: set_case(_crime, _seed, ids[index]))
	var top := Kit.row([Kit.label("Case generator", 28, Kit.WHITE, Kit.HEAD), Kit.label("Development tool", 15, Kit.CORAL, Kit.TYPED), Kit.spacer(), Kit.button("Back", _main.show_title)])
	var row := Kit.flow(crimes + [
		Kit.label("Seed", 16, Kit.MUTED), _seed_box, Kit.button("Open", func() -> void: enter(_seed_box.text)),
		Kit.button("Previous", func() -> void: set_case(_crime, _seed - 1, _asked)), Kit.button("Next", func() -> void: set_case(_crime, _seed + 1, _asked)),
		Kit.button("Random seed", func() -> void: set_case(_crime, randi_range(1, MAX_SEED), _asked)), choice,
		Kit.button("Copy this case's settings", _copy)])
	var parts := [top, row]
	if _notice != "":
		parts.append(Kit.label(_notice, 15, Kit.GOLD, Kit.TYPED))
	return Kit.column(parts, 8)


## Takes a seed, or a whole line made by the copy button.
func enter(text: String) -> void:
	var parts := Array(text.split("/")).map(func(part: String) -> String: return part.strip_edges())
	if parts.size() >= 3 and parts[0] in Generator.CRIMES and parts[1].is_valid_int() and (parts[2] in ["random", "none"] or parts[2] in Generator.data()["complications"]):
		set_case(parts[0], int(parts[1]), parts[2])
		if parts.size() > 3 and parts[3] != "v%d" % Generator.VERSION:
			_tell("That was copied from another version of the generator, so the case may be different now.")
	elif text.strip_edges().is_valid_int():
		set_case(_crime, int(text), _asked)
	else:
		_tell("A seed is a whole number from 1 to %d." % MAX_SEED)


func _tell(notice: String) -> void:
	_notice = notice
	_build()


func _copy() -> void:
	DisplayServer.clipboard_set(Writer.setting(case))
	_tell("Copied. If a paste comes up empty, your browser refused it: copy the line from the seed box instead.")
	_seed_box.text = Writer.setting(case)
	_seed_box.custom_minimum_size.x = 330
	_seed_box.grab_focus()
	_seed_box.select_all()


func _pages() -> Control:
	var tabs := [Kit.button("The case", _turn.bind("case"), page == "case"), Kit.label("Look hard at:", 16, Kit.MUTED)]
	for role: String in Writer.suspects(case):
		tabs.append(Kit.button(case["people"][role]["name"], _turn.bind(role), page == role))
	tabs.append(Kit.button("Show the truth", _turn.bind("truth"), page == "truth"))
	return Kit.flow(tabs)


func _turn(to: String) -> void:
	page = to
	_notice = ""
	_build()


func _body() -> Control:
	var left := []
	var right := []
	match page:
		"case":
			var sections := Writer.first_view(case)
			var people: int = case["people"].size()
			left = sections.slice(0, people + 1)
			right = sections.slice(people + 1)
		"truth":
			var sections := Writer.truth(case)
			left = sections.slice(0, 3)
			right = sections.slice(3)
		_:
			var sections := Writer.focus(case, page)
			left = [{"head": case["people"][page]["name"], "lines": [Writer.profile(case, page)]}] + sections.slice(0, 1)
			right = sections.slice(1)
	var columns := Kit.row([Kit.wide(_sheet(left)), Kit.wide(_sheet(right))], 14)
	return Kit.scroll(columns)


func _sheet(sections: Array) -> Control:
	var parts := []
	for section: Dictionary in sections:
		parts.append(Kit.wrapped(section["head"], 20, Kit.INK, Kit.BOLD))
		for line: String in section["lines"]:
			parts.append(Kit.wrapped(line, 17, Kit.INK))
		var gap := Control.new()
		gap.custom_minimum_size.y = 8
		parts.append(gap)
	var sheet := Kit.panel(Kit.column(parts, 7), Kit.PAPER, 18)
	sheet.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return sheet
