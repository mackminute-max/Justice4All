extends Control
## The floor plan, drawn the way one is drawn for a courtroom: plain walls, doors and street names, and not to scale.
## Each room is a button. Markers show in the room they were put down in.

const Look := preload("res://ui/look/look.gd")

const AREA := Vector2(624, 620)
const SHIFT := Vector2(-68, 0)  # from the drawing's own numbers to this sheet

var _plan: Dictionary


## "names" gives a room's name, and "pick" gets the room.
func _init(inv: RefCounted, here: String, pick: Callable) -> void:
	size = AREA
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plan = inv.data["scene"]["plan"]
	add_child(Look.place(Look.box(null, Look.PAPER, 0), 0, 0, AREA.x, AREA.y))
	for area: String in _plan["rooms"]:
		var where := _at(_plan["rooms"][area])
		var name_: String = inv.data["scene"]["areas"][area]["name"]
		var listed: bool = area in inv.inventoried
		var hit := Look.hotspot("%s%s" % [name_, ", listed" if listed else ""], pick.bind(area), area == here)
		add_child(Look.place(hit, where.position.x, where.position.y, where.size.x, where.size.y))
		var inside := Look.column([], 3)
		var narrow: bool = where.size.x < 100
		var words := Look.wrapped(name_.to_upper(), (17.0 if narrow else 21.0) / Look.text_scale, Look.TITLE)
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		inside.add_child(words)
		if listed:
			var tick := Look.symbol("check", 16)
			tick.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			inside.add_child(tick)
		var here_: Array = inv.marked.keys().filter(func(id: String) -> bool: return inv.data["items"][id]["area"] == area)
		if not here_.is_empty():
			var flags := HFlowContainer.new()
			flags.alignment = FlowContainer.ALIGNMENT_CENTER
			flags.mouse_filter = Control.MOUSE_FILTER_IGNORE
			flags.add_theme_constant_override("h_separation", 3)
			flags.add_theme_constant_override("v_separation", 3)
			var side := 22.0 if here_.size() <= (6 if narrow else 14) else 17.0
			for id: String in here_:
				flags.add_child(Look.marker(inv.number(id), side))
			inside.add_child(flags)
		add_child(Look.place(inside, where.position.x + 6, where.position.y + 7, where.size.x - 12))
	var walls := Control.new()
	walls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	walls.draw.connect(_walls.bind(walls))
	add_child(walls)
	for open: Array in _plan["open"]:
		var where := _at(open.slice(1))
		add_child(Look.place(Look.fitted(open[0], 12, where.size - Vector2(10, 10), Look.TYPED, Look.INK, true), where.position.x + 5, where.position.y + 5))
	for street: Array in _plan["streets"]:
		var words := Look.label(str(street[0]).to_upper(), 13 / Look.text_scale)
		add_child(words)
		words.reset_size()
		words.position = Vector2(street[1], street[2]) + SHIFT - Vector2(words.size.x / 2, 14)
	add_child(Look.place(Look.label("NOT TO SCALE", 10 / Look.text_scale), 14, AREA.y - 24))


func _at(box: Array) -> Rect2:
	return Rect2(Vector2(box[0], box[1]) + SHIFT, Vector2(box[2], box[3]))


func _walls(on: Control) -> void:
	for box: Array in _plan["rooms"].values():
		on.draw_rect(_at(box), Look.INK, false, 4)
	for open: Array in _plan["open"]:
		on.draw_rect(_at(open.slice(1)), Look.INK, false, 2)
	for door: Array in _plan["doors"]:
		# A door is a gap in the wall, with a thin line across it.
		var gap := _at(door)
		on.draw_rect(gap, Look.PAPER)
		if gap.size.x > gap.size.y:
			on.draw_line(Vector2(gap.position.x, gap.get_center().y), Vector2(gap.end.x, gap.get_center().y), Look.INK, 1.5)
		else:
			on.draw_line(Vector2(gap.get_center().x, gap.position.y), Vector2(gap.get_center().x, gap.end.y), Look.INK, 1.5)
