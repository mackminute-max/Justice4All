extends Control
## One room of the scene, full screen. Until its picture is drawn, a gray room shows labeled boxes where things stand.
## Things in the room can be reached with the mouse, a finger or the keyboard, in the order they're listed.

const Look := preload("res://ui/look/look.gd")

const DARK := Color("8F8C87")
const LIGHT := Color("C4C1BB")
const SEEN := Color("DBD8D1")  # somebody has looked at it closely


## "pick" gets an item. "outlined" are things somebody has pointed out. Leave "pick" empty for a photo nobody can touch.
func _init(inv: RefCounted, area: String, chosen: String, outlined: Array, items: Array, pick: Callable) -> void:
	size = Look.STAGE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var room: Array = inv.data["rooms"][area]
	var drawn := Look.texture("res://art/rooms/%s.png" % room[0]) != null
	add_child(Look.backdrop("res://art/rooms/%s.png" % room[0], ""))
	if not drawn:
		for fixture: Array in inv.data["scene"]["areas"][area]["fixtures"]:
			_block(fixture[0], fixture.slice(1), DARK, true)
	for id: String in items:
		var info: Dictionary = inv.data["items"][id]
		if info["area"] != area:
			continue
		var prop := Look.texture("res://art/props/%s.png" % id.trim_prefix("i_"))
		if prop != null:
			var where := _where(info["box"])
			add_child(Look.place(_prop(prop, where.size), where.position.x, where.position.y))
		else:
			_block(info["title"], info["box"], LIGHT if id not in inv.looked else SEEN, false)
		if pick.is_valid():
			_hit(info["title"], info["box"], pick.bind(id), id == chosen or id in outlined, prop != null)
		if inv.number(id) > 0:
			var corner := _where(info["box"])
			add_child(Look.place(Look.marker(inv.number(id), 28), corner.end.x - 14, corner.position.y - 14))


static func _where(box: Array) -> Rect2:
	return Rect2(Vector2(box[0], box[1]) * Look.STAGE, Vector2(box[2], box[3]) * Look.STAGE)


func _prop(image: Texture2D, area: Vector2) -> TextureRect:
	var node := TextureRect.new()
	node.texture = image
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.custom_minimum_size = area
	return node


func _block(text: String, box: Array, fill: Color, high: bool) -> void:
	var where := _where(box)
	var node := Look.box(null, fill, 0, 0, 2)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var words := Look.fitted(text, 13, Vector2(where.size.x - 10, where.size.y - 8), Look.TYPED, Look.INK, true)
	if high:
		words.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	var inside := Control.new()
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_child(Look.place(words, 5, 4))
	node.add_child(inside)
	add_child(Look.place(node, where.position.x, where.position.y, where.size.x, where.size.y))


## An ink outline when something is pointed at, and its name if there's a picture instead of a label.
func _hit(title: String, box: Array, action: Callable, outlined: bool, named: bool) -> void:
	var where := _where(box)
	var hit := Button.new()
	hit.accessibility_name = title
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = Look.INK
	ring.set_border_width_all(5)
	hit.add_theme_stylebox_override("normal", ring if outlined else StyleBoxEmpty.new())
	for state: String in ["hover", "pressed", "focus"]:
		hit.add_theme_stylebox_override(state, ring)
	hit.pressed.connect(action)
	add_child(Look.place(hit, where.position.x, where.position.y, where.size.x, where.size.y))
	if named:
		var tag := Look.box(Look.label(title, 13), Look.PAPER, 6, 2, 2)
		tag.visible = outlined
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(tag)
		tag.position = Vector2(where.position.x, where.end.y + 4)
		for on: Signal in [hit.mouse_entered, hit.focus_entered]:
			on.connect(tag.show)
		for off: Signal in [hit.mouse_exited, hit.focus_exited]:
			off.connect(func() -> void: tag.visible = outlined)
