extends Control
## The time has moved on: one picture of Miami over the whole stage, with the day and the time of day on it. A click anywhere goes on.
##
## data/transitions.json lists the pictures, each with its light, "day" or "night". A night one is taken for a night as soon as there are any.
## None comes back until the player has seen all the others. What they've seen is kept between games, with the options.

signal finished

const Catalog := preload("res://src/io/catalog.gd")
const Look := preload("res://ui/look/look.gd")
const Options := preload("res://ui/look/options.gd")

const PATH := "res://data/transitions.json"

static var seen: Array = []
static var _read := false

var when := ""
var _below := ""
var _picture := {}


## `when_` is large, like "Thursday, Morning", and `below` is a line in small type.
func _init(when_: String, below: String) -> void:
	size = Look.STAGE
	when = when_
	_below = below
	_picture = draw_one("night" if when_.ends_with("Night") else "day")


## The next picture with this light that hasn't been seen, and any light if there are none with it.
static func draw_one(light: String) -> Dictionary:
	if not _read:
		_read = true
		seen = Options.read("transitions", "seen", [])
	var all: Array = Catalog.load_json(PATH)["pictures"]
	var lit := all.filter(func(one: Dictionary) -> bool: return one["light"] == light)
	if lit.is_empty():
		lit = all
	var fresh := lit.filter(func(one: Dictionary) -> bool: return one["picture"] not in seen)
	if fresh.is_empty():
		# They've all been by. Start over, with anything but the last one.
		var last: String = seen.back()
		seen = seen.filter(func(id: String) -> bool: return not lit.any(func(one: Dictionary) -> bool: return one["picture"] == id))
		fresh = lit.filter(func(one: Dictionary) -> bool: return one["picture"] != last)
	var chosen: Dictionary = fresh.pick_random()
	seen.append(chosen["picture"])
	Options.keep("transitions", {"seen": seen})
	return chosen


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var picture := Look.backdrop("res://art/transitions/%s.png" % _picture["picture"], _picture["see"])
	add_child(picture)
	var page := Look.column([Look.title(when, 54 / Look.text_scale)], 2)
	if _below != "":
		page.add_child(Look.line())
		var words := Look.label(_below, 18 / Look.text_scale)
		page.add_child(words)
	var paper := Look.box(page, Look.PAPER, 20, 7)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(paper)
	paper.reset_size()
	paper.position = Vector2(34, Look.STAGE.y - 34 - paper.get_combined_minimum_size().y)
	# The whole picture is the button.
	var on := Button.new()
	on.flat = true
	on.focus_mode = Control.FOCUS_ALL
	on.accessibility_name = "%s. Proceed" % when
	on.size = Look.STAGE
	on.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state: String in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		on.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	on.pressed.connect(finished.emit)
	add_child(on)
	Look.focus(on)
