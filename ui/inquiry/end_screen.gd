extends Control
## What happened after the arrest, what really happened, and what was missed.

const Kit := preload("res://ui/kit.gd")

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
	var result: Dictionary = info[_game.ending["result"]]
	var left := Kit.column([Kit.label(result["title"], 36, Kit.INK, Kit.HEAD), Kit.wrapped(result["text"], 18, Kit.INK, Kit.TYPED)], 12)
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
