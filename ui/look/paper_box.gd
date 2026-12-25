extends StyleBox
## The one box in the game: flat color, an ink border, and a hard shadow with no blur.

const INK := Color("14111C")

var fill := Color("FFFBF0")
var border := 3.0
var shadow := 5.0
var push := 0.0  # a pressed button moves into its shadow
var ring := false  # a second line outside the first, for whatever the keyboard is on


static func make(color: Color, padding := 10.0, shadow_ := 5.0, border_ := 3.0, push_ := 0.0) -> StyleBox:
	var box: StyleBox = load("res://ui/look/paper_box.gd").new()
	box.fill = color
	box.shadow = shadow_
	box.border = border_
	box.push = push_
	box.content_margin_left = padding + push_
	box.content_margin_right = padding - push_
	box.content_margin_top = padding * 0.7 + push_
	box.content_margin_bottom = padding * 0.7 - push_
	return box


func _draw(to: RID, rect: Rect2) -> void:
	if ring:
		_frame(to, rect.grow(3), Color("FFFBF0"))
		_frame(to, rect.grow(6), INK)
		return
	var place := Rect2(rect.position + Vector2(push, push), rect.size)
	if shadow > 0:
		RenderingServer.canvas_item_add_rect(to, Rect2(rect.position + Vector2(shadow, shadow), rect.size), INK)
	if border > 0:
		RenderingServer.canvas_item_add_rect(to, place, INK)
	RenderingServer.canvas_item_add_rect(to, place.grow(-border), fill)


## Only the edge, because it is drawn over whatever it goes around.
func _frame(to: RID, rect: Rect2, color: Color) -> void:
	for side: Rect2 in [Rect2(rect.position, Vector2(rect.size.x, 3)), Rect2(rect.position + Vector2(0, rect.size.y - 3), Vector2(rect.size.x, 3)),
			Rect2(rect.position, Vector2(3, rect.size.y)), Rect2(rect.position + Vector2(rect.size.x - 3, 0), Vector2(3, rect.size.y))]:
		RenderingServer.canvas_item_add_rect(to, side, color)
