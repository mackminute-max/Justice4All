extends Control
## A page of comic panels. They come by themselves, one every two seconds. The button, or a click anywhere, shows the rest of the page at once, and then turns it.
## The whole thing can be skipped, and played again from the Case File.

signal finished

const Look := preload("res://ui/look/look.gd")
const Panel_ := preload("res://ui/look/panel.gd")

## How the panels share the page: rows, and how wide each panel in a row is next to the others.
const LAYOUTS := {
	1: [[1.0]], 2: [[1.0, 1.15]], 3: [[1.5, 1.0], [1.0]], 4: [[1.15, 1.0], [1.0, 1.3]],
	5: [[1.0, 1.0, 1.0], [1.0, 1.3]], 6: [[1.0, 1.2, 1.0], [1.15, 1.0, 1.0]],
}

const PACE := 2.0  # seconds between panels
const SETTLE := 0.35  # a press this soon after the last panel arrived was meant to bring it up, not to turn the page

var _pages: Array  # {title, note, panels, frames: only if the usual layout won't do. A [x, y, width, height] on the screen for each panel}
var _page := 0
var _shown := 0
var _clock := 0.0
var _on: Button
var _last_words := ""


func _init(pages: Array, done := "Proceed") -> void:
	_pages = pages
	_last_words = done
	size = Look.STAGE


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var paper := ColorRect.new()
	paper.color = Look.PAPER
	paper.size = Look.STAGE
	paper.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			next())
	add_child(paper)
	var page: Dictionary = _pages[_page]
	_clock = 0.0
	add_child(Look.place(Look.title(page["title"], 34), 24, 12))
	if page.get("note", "") != "":
		add_child(Look.place(Look.fitted(page["note"], 15, Vector2(1230, 40)), 24, 60))
	_on = Look.button("Next", next, Look.CORAL, 24)
	add_child(_on)
	if _page < _pages.size() - 1 or page["panels"].size() > 1:
		var skip := Look.button("Skip", func() -> void: finished.emit(), Look.PAPER, 24)
		skip.name = "Skip"
		add_child(skip)
		skip.position = Vector2(24, 662)
	var already := maxi(_shown, 1)
	_shown = 0
	_reveal(already)
	Look.focus(_on)


func _process(delta: float) -> void:
	_clock += delta
	if _clock >= PACE and not _whole():
		_clock = 0.0
		_reveal(_shown + 1)


func _whole() -> bool:
	return _shown >= _pages[_page]["panels"].size()


## Adds panels to the page until this many are showing. Whatever is there already stays as it is.
func _reveal(many: int) -> void:
	var page: Dictionary = _pages[_page]
	var frames := _frames(page)
	while _shown < mini(many, page["panels"].size()):
		var at := frames[_shown]
		add_child(Look.place(Panel_.make(page["panels"][_shown], at.size), at.position.x, at.position.y))
		_shown += 1
	var last := _whole() and _page == _pages.size() - 1
	_on.text = _last_words.to_upper() if last else "NEXT"
	_on.reset_size()
	_on.position = Vector2(Look.STAGE.x - 30 - _on.get_combined_minimum_size().x, 662)
	if last and has_node("Skip"):
		get_node("Skip").hide()


## Where each panel goes. A page can place its own, and any other shares the page out in rows.
func _frames(page: Dictionary) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if page.has("frames"):
		for at: Array in page["frames"]:
			out.append(Rect2(at[0], at[1], at[2], at[3]))
		return out
	var top := 104.0 if page.get("note", "") != "" else 66.0
	var rows: Array = LAYOUTS[page["panels"].size()]
	var tall := (Look.STAGE.y - top - 72 - 12 * (rows.size() - 1)) / rows.size()
	for r in rows.size():
		var total: float = rows[r].reduce(func(sum: float, w: float) -> float: return sum + w, 0.0)
		var x := 24.0
		var room: float = Look.STAGE.x - 48 - 12 * (rows[r].size() - 1)
		for share: float in rows[r]:
			out.append(Rect2(x, top + r * (tall + 12), room * share / total, tall))
			x += room * share / total + 12
	return out


func next() -> void:
	if not _whole():
		_reveal(_pages[_page]["panels"].size())
		_clock = SETTLE
	elif _clock < SETTLE and _pages[_page]["panels"].size() > 1:
		return
	elif _page < _pages.size() - 1:
		_page += 1
		_shown = 0
		_build()
	else:
		finished.emit()
