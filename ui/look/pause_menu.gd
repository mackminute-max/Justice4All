extends Control
## The pause menu. Esc opens it over any page and closes it again, and the game waits behind it.

signal closed

const Look := preload("res://ui/look/look.gd")
const Options := preload("res://ui/look/options.gd")

var _host: Control
var _word := ""  # what became of the save
var _focus: Control


func _init(on: Control) -> void:
	_host = on
	size = Look.STAGE


func _ready() -> void:
	_build()


func _build(at := 0) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var dark := ColorRect.new()
	dark.color = Color(Look.INK, 0.7)
	dark.size = Look.STAGE
	add_child(dark)
	var page := Look.column([Look.title("Paused", 44 / Look.text_scale), Look.line()], 14)
	var spots := [_wide("Resume", closed.emit, Look.CORAL), _wide("Save game", _save, Look.PAPER)]
	spots[1].disabled = not _host.can_save()
	page.add_child(spots[0])
	page.add_child(spots[1])
	page.add_child(Look.label(_word if _word != "" else "The game also saves after everything you do." if _host.can_save() else "There's nothing to save before the case begins.", 13 / Look.text_scale))
	page.add_child(Look.line())
	var sizes := []
	for i in Look.SIZES.size():
		var pick := Look.button(["Small", "Medium", "Large"][i], _size.bind(i), Look.TEAL if Look.SIZES[i] == Look.text_scale else Look.PAPER, 20 / Look.text_scale)
		pick.accessibility_name = "%s text" % ["Small", "Medium", "Large"][i]
		sizes.append(pick)
	page.add_child(_line("Text size", sizes))
	spots.append_array(sizes)
	var full := []
	for on: bool in [false, true]:
		full.append(Look.button("On" if on else "Off", _full.bind(on), Look.TEAL if Options.is_full() == on else Look.PAPER, 20 / Look.text_scale))
		full.back().accessibility_name = "Full screen %s" % ("on" if on else "off")
	page.add_child(_line("Full screen", full))
	spots.append_array(full)
	page.add_child(_line("Radio", [Look.label("No music yet", 15 / Look.text_scale)]))
	page.add_child(Look.line())
	page.add_child(_wide("Main menu", _host.left.emit, Look.PAPER))
	var paper := Look.box(page, Look.PAPER, 26, 8)
	paper.custom_minimum_size.x = 480
	add_child(paper)
	paper.reset_size()
	paper.position = ((Look.STAGE - paper.size) / 2).floor()
	Look.focus(spots[at])


func _wide(words: String, action: Callable, fill: Color) -> Button:
	var button := Look.button(words, action, fill, 25 / Look.text_scale)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return button


func _line(name_: String, side: Array) -> Control:
	var words := Look.title(name_, 23 / Look.text_scale)
	words.custom_minimum_size.x = 150
	return Look.row([words] + side, 10)


func _save() -> void:
	_word = "Saved." if _host.save() else "It couldn't be saved on this computer."
	_build(1)


func _size(step: int) -> void:
	_host.text_size(step)
	_build(2 + step)


func _full(on: bool) -> void:
	Options.full_screen(on)
	# The window changes a moment later.
	await get_tree().create_timer(0.2).timeout
	_build(5 + int(on))
