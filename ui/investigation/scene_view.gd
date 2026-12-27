extends Control
## One area of the scene as a picture: labelled blocks until the art arrives. Nothing says whether a thing matters.

const Art := preload("res://ui/inquiry/art.gd")
const Kit := preload("res://ui/kit.gd")
const Notebook := preload("res://ui/inquiry/notebook.gd")

const SHAPE := Vector2(16, 9)

var _frame := Control.new()
var _name := Label.new()


## game, area, the chosen item, items to outline, and what to call when a thing is clicked. on_item can be empty for a photo.
func _init(game: RefCounted, area: String, chosen: String, outlined: Array, on_item: Callable) -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	clip_contents = true
	add_child(_frame)
	_frame.clip_contents = true
	var info: Dictionary = game.data["scene"]["areas"][area]
	var wall := ColorRect.new()
	wall.color = Art.GRAYS[0]
	_at(wall, [0, 0, 1, 1])
	var ground := ColorRect.new()
	ground.color = Art.GRAYS[0].darkened(0.25)
	_at(ground, [0, 0.64, 1, 0.36])
	for fixture: Array in info["fixtures"]:
		_at(_block(fixture[0], Art.GRAYS[0].lightened(0.09), Art.GRAYS[3], VERTICAL_ALIGNMENT_TOP), fixture.slice(1))
	var photo := not on_item.is_valid()
	for id: String in game.data["items"] if photo else game.visible_items():
		var item: Dictionary = game.data["items"][id]
		if item["area"] != area:
			continue
		_at(_block(item["title"], Art.GRAYS[1] if id not in game.looked else Art.GRAYS[1].darkened(0.25), Kit.WHITE), item["box"])
		if not photo:
			_at(_hit(id, item["title"], id == chosen, id in outlined, on_item.bind(id)), item["box"])
		if game.number(id) > 0:
			_marker(game.number(id), item["box"])
	_name = Kit.label("", 16, Kit.WHITE, Kit.BOLD)
	_name.add_theme_stylebox_override("normal", Kit.box(Color(0, 0, 0, 0.75), 0, 8))
	_name.visible = false
	_frame.add_child(_name)
	resized.connect(_fit)


func _fit() -> void:
	var unit := minf(size.x / SHAPE.x, size.y / SHAPE.y)
	_frame.size = SHAPE * unit
	_frame.position = Vector2((size.x - _frame.size.x) / 2, 0)


func _at(node: Control, box: Array) -> void:
	node.anchor_left = box[0]
	node.anchor_top = box[1]
	node.anchor_right = box[0] + box[2]
	node.anchor_bottom = box[1] + box[3]
	_frame.add_child(node)


func _block(text: String, fill: Color, ink: Color, align := VERTICAL_ALIGNMENT_CENTER) -> Label:
	var node := Kit.label(text, 13, ink)
	node.add_theme_stylebox_override("normal", Kit.box(fill, 2, 3))
	node.vertical_alignment = align
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.clip_text = true
	return node


func _marker(number: int, box: Array) -> void:
	var tent := Notebook.marker(number, 17)
	_frame.add_child(tent)
	tent.anchor_left = box[0] + box[2]
	tent.anchor_top = box[1]
	tent.anchor_right = tent.anchor_left
	tent.anchor_bottom = tent.anchor_top
	tent.grow_horizontal = Control.GROW_DIRECTION_BOTH
	tent.grow_vertical = Control.GROW_DIRECTION_BOTH


func _hit(id: String, title: String, chosen: bool, outlined: bool, action: Callable) -> Button:
	var hit := Button.new()
	hit.set_meta("key", "item:" + id)
	hit.accessibility_name = title
	var edge := Kit.AQUA if chosen else Kit.GOLD if outlined else Color.TRANSPARENT
	hit.add_theme_stylebox_override("normal", Kit.box(Color.TRANSPARENT, 2, 0, edge))
	for state: String in ["hover", "pressed", "focus"]:
		hit.add_theme_stylebox_override(state, Kit.box(Color(1, 1, 1, 0.14), 2, 0, Kit.WHITE))
	hit.pressed.connect(action)
	return hit
