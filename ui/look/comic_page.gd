extends Control
## A page of comic panels. They come one at a time, with a click, a tap or a key. The page can be skipped, and played again from the Case File.

signal finished

const Look := preload("res://ui/look/look.gd")
const Panel_ := preload("res://ui/look/panel.gd")

## How the panels share the page: rows, and how wide each panel in a row is next to the others.
const LAYOUTS := {
	1: [[1.0]], 2: [[1.0, 1.15]], 3: [[1.5, 1.0], [1.0]], 4: [[1.15, 1.0], [1.0, 1.3]],
	5: [[1.0, 1.0, 1.0], [1.0, 1.3]], 6: [[1.0, 1.2, 1.0], [1.15, 1.0, 1.0]],
}

var _pages: Array  # {title, note, panels, frames: only if the usual layout won't do. A [x, y, width, height] on the screen for each panel}
var _page := 0
var _shown := 0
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
	_shown = clampi(_shown, 1, page["panels"].size())
	add_child(Look.place(Look.title(page["title"], 34), 24, 12))
	if page.get("note", "") != "":
		add_child(Look.place(Look.fitted(page["note"], 15, Vector2(1230, 40)), 24, 60))
	var frames := _frames(page)
	for i in _shown:
		add_child(Look.place(Panel_.make(page["panels"][i], frames[i].size), frames[i].position.x, frames[i].position.y))
	var whole: bool = _shown >= page["panels"].size()
	var last: bool = whole and _page == _pages.size() - 1
	var on := Look.button(_last_words if last else "Next page" if whole else "Next", next, Look.CORAL, 24)
	add_child(on)
	on.reset_size()
	on.position = Vector2(Look.STAGE.x - 30 - on.get_combined_minimum_size().x, 662)
	if not last:
		var skip := Look.button("Skip", func() -> void: finished.emit(), Look.PAPER, 24)
		add_child(skip)
		skip.position = Vector2(24, 662)
	Look.focus(on)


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
	if _shown < _pages[_page]["panels"].size():
		_shown += 1
	elif _page < _pages.size() - 1:
		_page += 1
		_shown = 1
	else:
		finished.emit()
		return
	_build()
