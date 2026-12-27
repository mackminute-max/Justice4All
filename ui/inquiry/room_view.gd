extends Control
## A room as a picture, put together from an empty room, the things in it, the people and the markers.
## Every part can be replaced by a file. Hovering names a thing plainly, whether it matters or not.

const Art := preload("res://ui/inquiry/art.gd")
const Kit := preload("res://ui/kit.gd")
const Notebook := preload("res://ui/inquiry/notebook.gd")

const SHAPE := Vector2(16, 9)

var _screen: Control
var _place: Dictionary
var _props: Array
var _chosen := ""
var _frame := Control.new()
var _name := Label.new()


## on_prop(prop) and on_person(id) are called with what was clicked.
func _init(screen: Control, place_id: String, chosen: String, on_prop: Callable, on_person: Callable) -> void:
	_screen = screen
	_place = screen._game.data["places"][place_id]
	_props = screen._game.props(place_id)
	_chosen = chosen
	var room: Dictionary = Art.room(_place["room"]["base"])
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	clip_contents = true
	add_child(_frame)
	_frame.clip_contents = true
	_add_base(room)
	for prop: Dictionary in _props:
		_add_prop(prop, room["spots"][prop["spot"]], on_prop)
	for person: String in _place["room"]["people"]:
		_add_person(person, room["spots"][_place["room"]["people"][person]], on_person)
	for prop: Dictionary in _props:
		_add_marker(prop, room["spots"][prop["spot"]])
	_name = Kit.label("", 16, Kit.WHITE, Kit.BOLD)
	_name.add_theme_stylebox_override("normal", Kit.box(Color(0, 0, 0, 0.75), 0, 8))
	_name.visible = false
	_frame.add_child(_name)
	resized.connect(_fit)


func _fit() -> void:
	var scale_ := minf(size.x / SHAPE.x, size.y / SHAPE.y)
	_frame.size = SHAPE * scale_
	_frame.position = Vector2((size.x - _frame.size.x) / 2, 0)


func _at(node: Control, box: Array) -> void:
	node.anchor_left = box[0]
	node.anchor_top = box[1]
	node.anchor_right = box[0] + box[2]
	node.anchor_bottom = box[1] + box[3]
	_frame.add_child(node)


func _add_base(room: Dictionary) -> void:
	var picture := Art.texture(Art.ROOMS % _place["room"]["base"])
	if picture != null:
		var image := TextureRect.new()
		image.texture = picture
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_at(image, [0, 0, 1, 1])
		return
	var wall := ColorRect.new()
	wall.color = Art.GRAYS[0]
	_at(wall, [0, 0, 1, 1])
	var ground := ColorRect.new()
	ground.color = Art.GRAYS[0].darkened(0.25)
	_at(ground, [0, 0.64, 1, 0.36])
	for fixture: Array in room["fixtures"]:
		_at(_block(fixture[0], Art.GRAYS[0].lightened(0.09), Art.GRAYS[2], VERTICAL_ALIGNMENT_TOP), fixture.slice(1))


func _block(text: String, fill: Color, ink: Color, align := VERTICAL_ALIGNMENT_CENTER) -> Label:
	var node := Kit.label(text, 13, ink)
	node.add_theme_stylebox_override("normal", Kit.box(fill, 2, 4))
	node.vertical_alignment = align
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.clip_text = true
	return node


func _add_prop(prop: Dictionary, spot: Array, on_prop: Callable) -> void:
	var picture := Art.texture(Art.PROPS % Art.prop_name(prop))
	if picture == null:
		picture = Art.texture(Art.PROPS % prop["id"])
	if picture != null:
		var image := TextureRect.new()
		image.texture = picture
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_at(image, spot)
	else:
		_at(_block(prop["name"], Art.GRAYS[1], Kit.WHITE), spot)
	_at(_hit("prop:" + prop["id"], prop["name"], prop["id"] == _chosen, on_prop.bind(prop)), spot)


func _add_marker(prop: Dictionary, spot: Array) -> void:
	var number: int = _screen._entries.number(prop["card"])
	if number == 0:
		return
	var tent := Notebook.marker(number, 19)
	_frame.add_child(tent)
	tent.anchor_left = spot[0] + spot[2]
	tent.anchor_top = spot[1] + spot[3]
	tent.anchor_right = tent.anchor_left
	tent.anchor_bottom = tent.anchor_top
	tent.grow_horizontal = Control.GROW_DIRECTION_BOTH
	tent.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _add_person(id: String, spot: Array, on_person: Callable) -> void:
	var title: String = _screen._entries.title(id)
	var figure := Art.portrait(id, _screen._game.expression(id), 100, title)
	figure.custom_minimum_size = Vector2.ZERO
	figure.add_theme_stylebox_override("panel", Kit.box(Art.GRAYS[1].darkened(0.1), 2, 0, Art.GRAYS[3]))
	if figure.find_children("*", "TextureRect", true, false).is_empty():
		_at(figure, spot)
		_at(_block(title, Color.TRANSPARENT, Kit.WHITE, VERTICAL_ALIGNMENT_TOP), spot)
	else:
		# The spot is tall enough for a standing figure. A head and shoulders fills the lower part.
		var tall: float = minf(spot[2] * 16 / 9 * 3 / 2, spot[3])
		spot = [spot[0], spot[1] + spot[3] - tall, spot[2], tall]
		_at(figure, spot)
	_at(_hit("person:" + id, title, false, on_person.bind(id)), spot)


## Everything in the picture can be reached with the mouse, a finger or the Tab key.
func _hit(key: String, title: String, chosen: bool, action: Callable) -> Button:
	var hit := Button.new()
	hit.set_meta("key", key)
	hit.accessibility_name = title
	var edge: Color = _screen._accent if chosen else Color.TRANSPARENT
	hit.add_theme_stylebox_override("normal", Kit.box(Color.TRANSPARENT, 2, 0, edge))
	hit.add_theme_stylebox_override("hover", Kit.box(Color(1, 1, 1, 0.12), 2, 0, Kit.WHITE))
	hit.add_theme_stylebox_override("pressed", Kit.box(Color(1, 1, 1, 0.2), 2, 0, Kit.WHITE))
	hit.add_theme_stylebox_override("focus", Kit.box(Color(1, 1, 1, 0.12), 2, 0, Kit.WHITE))
	hit.pressed.connect(action)
	for shown: Signal in [hit.mouse_entered, hit.focus_entered]:
		shown.connect(_say.bind(title, hit))
	for gone: Signal in [hit.mouse_exited, hit.focus_exited]:
		gone.connect(func() -> void: _name.visible = false)
	return hit


func _say(title: String, over: Control) -> void:
	_name.text = title
	_name.visible = true
	_name.reset_size()
	var spot := over.position + Vector2(0, -_name.size.y - 4)
	if spot.y < 0:
		spot.y = over.position.y + over.size.y + 4
	_name.position = spot.clamp(Vector2.ZERO, (_frame.size - _name.size).max(Vector2.ZERO))
