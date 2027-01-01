extends RefCounted
## Draws one comic panel from a line of data. Nothing about a panel is written in code.
##
## {room | mood | moment: a picture's name, crop: [x, y, width, height] from 0 to 1, figure: a silhouette's pose, at: [x, height] from 0 to 1,
##  prop: a thing shown large, color: a flat color for a panel with no picture, see: what the picture is meant to show,
##  person: [id, expression] for a portrait, cast: several people side by side until the panel has its picture, balloon: [x, y, the widest its words can be], tip: [x, y] the balloon points at, front_page: a newspaper set in type, words: a caption, says: somebody's own words, who: whose version it is}

const FrontPage := preload("res://ui/look/front_page.gd")
const Look := preload("res://ui/look/look.gd")

const LETTERS := 21.0
const BESIDE := 1.27  # a panel this much wider than it is tall has room for words next to a face
const BEHIND := Color("CFCAC0")  # behind somebody drawn without a room


static func make(spec: Dictionary, area: Vector2) -> Control:
	var frame := Look.box(null, Look.INK, 0, 0)
	frame.custom_minimum_size = area
	frame.size = area
	frame.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inside := Control.new()
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(inside)
	inside.add_child(Look.place(_scene(spec, area - Vector2(8, 8)), 4, 4))
	if spec.has("sheet"):
		_sheet(inside, spec["sheet"], area)
	if spec.get("who", "") != "":
		var tag := Look.box(Look.title(spec["who"], 16), Look.PAPER, 7, 0, 3)
		inside.add_child(Look.place(tag, 0, 0))
	var said: String = spec.get("says", spec.get("words", ""))
	if said != "":
		_words(inside, said, spec, area)
	return frame


static func _scene(spec: Dictionary, area: Vector2) -> Control:
	if spec.has("person"):
		return _face(spec["person"][0], spec["person"][1], spec.get("see", ""), area)
	if spec.has("cast") and _ink("panels/%s" % spec.get("moment", "")) == null:
		return _cast(spec["cast"], area)
	if spec.get("front_page") is Dictionary:
		return FrontPage.make(spec["front_page"], area)
	var folder := "rooms" if spec.has("room") else "panels"
	var picture := _ink("%s/%s" % [folder, spec.get("room", spec.get("mood", spec.get("moment", "")))])
	var figure := Look.texture("res://art/figures/%s.png" % spec["figure"]) if spec.has("figure") else null
	var prop := Look.texture("res://art/props/%s.png" % spec["prop"]) if spec.has("prop") else null
	# A flat color can stand behind a figure or a thing. Otherwise the panel waits for its picture.
	if picture == null and figure == null and prop == null:
		return Look.picture(null, spec.get("see", ""), area)
	var node: Control
	if picture != null:
		var crop: Array = spec.get("crop", [0, 0, 1, 1])
		node = Look.picture(picture, "", area, Rect2(crop[0], crop[1], crop[2], crop[3]))
	else:
		node = Control.new()
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var flat := ColorRect.new()
		flat.color = Color(spec.get("color", "FFFBF0"))
		flat.size = area
		node.add_child(flat)
	node.clip_contents = true
	node.size = area
	if figure != null:
		var at: Array = spec.get("at", [0.5, 0.86])
		var tall: float = area.y * at[1]
		var wide := figure.get_width() * tall / figure.get_height()
		node.add_child(_piece(figure, Rect2(area.x * at[0] - wide / 2, area.y - tall, wide, tall)))
	# The room is drawn but somebody or something in it isn't yet, so the description stands there.
	if spec.has("figure") and figure == null or spec.has("prop") and prop == null and not spec.has("figure"):
		var stand_in := Vector2(minf(area.x * 0.5, 230), minf(area.y * 0.4, 120))
		node.add_child(Look.place(Look.picture(null, spec.get("see", ""), stand_in), (area.x - stand_in.x) / 2, area.y * 0.16))
	if prop != null:
		var scale_ := minf(area.x * 0.7 / prop.get_width(), area.y * 0.6 / prop.get_height())
		var big := prop.get_size() * scale_
		node.add_child(_piece(prop, Rect2((area - big) / 2, big)))
	return node


## The heading typed on a sheet of paper that the picture holds up blank, across the upper middle of it.
static func _sheet(inside: Control, lines: Array, area: Vector2) -> void:
	var wide := area.x * 0.38
	var page := Look.column([], 4)
	for i in lines.size():
		var words := Look.fitted(str(lines[i]).to_upper(), 24 if i == 0 else 16, Vector2(wide, 58 if i == 0 else 22), Look.TITLE if i == 0 else Look.TYPED, Look.INK, true)
		page.add_child(words)
		if i == 0:
			page.add_child(Look.line())
	inside.add_child(Look.place(page, (area.x - wide) / 2, area.y * 0.34, wide, 0))


## Panels are black and white. A picture with no ink version of its own is used as it is.
static func _ink(name_: String) -> Texture2D:
	var ink := Look.texture("res://art/%s_ink.png" % name_)
	return ink if ink != null else Look.texture("res://art/%s.png" % name_)


static func _face(id: String, expression: String, see: String, area: Vector2, crop := Rect2(0, 0, 1, 0.8)) -> Control:
	var face := _ink("people/%s_%s" % [id, expression])
	# In a wide panel, somebody stands at the left with their head and shoulders in, and their words go beside them.
	if face != null and area.x > area.y * BESIDE:
		var wide := area.y * 1.25
		var stand := _face(id, expression, see, Vector2(wide, area.y))
		stand.position.x = -area.y * _aside(area)
		var whole := ColorRect.new()
		whole.color = BEHIND
		whole.size = area
		whole.clip_contents = true
		whole.mouse_filter = Control.MOUSE_FILTER_IGNORE
		whole.add_child(stand)
		return whole
	var shown := Look.picture(face, see, area, crop, 0.6 if area.y > 200 else 1.0)
	if face != null:
		var behind := ColorRect.new()
		behind.color = BEHIND
		behind.size = area
		behind.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shown.add_child(behind)
		shown.move_child(behind, 0)
	return shown


## How far somebody moves over in a panel that's barely wide enough, as a part of its height.
static func _aside(area: Vector2) -> float:
	return 0.27 if area.x < area.y * 1.8 else 0.0


static func _cast(people: Array, area: Vector2) -> Control:
	var node := Control.new()
	node.size = area
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var wide := (area.x - 4 * (people.size() - 1)) / people.size()
	for i in people.size():
		node.add_child(Look.place(_face(people[i], "calm", people[i], Vector2(wide, area.y), Rect2(0.25, 0, 0.5, 0.9)), i * (wide + 4), 0))
	return node


static func _piece(image: Texture2D, where: Rect2) -> TextureRect:
	var node := TextureRect.new()
	node.texture = image
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	node.position = where.position
	node.size = where.size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


## Captions sit in a square box. Somebody's own words get a round balloon, no bigger than its words, with a short pointer toward them.
## A panel can say where its balloon goes and what the pointer aims at. Beside a portrait it hangs next to the face, and anywhere else at the top left.
static func _words(inside: Control, said: String, spec: Dictionary, area: Vector2) -> void:
	var spoken: bool = spec.has("says")
	var placed: Array = spec.get("balloon", [])
	var tip: Array = spec.get("tip", [54, area.y])
	var side := 18.0 if spoken else 12.0
	var points := roundi(LETTERS * Look.text_scale)
	# Somebody in a wide panel stands at the left, and there's room beside them, unless it's too much to say in a narrow space.
	if spec.has("person") and area.x > area.y * BESIDE:
		var over := area.y * (1.05 - _aside(area))
		var beside := minf(300 * Look.text_scale, area.x - over - 8 - side * 2)
		if _aside(area) == 0.0 or _fit(said, points, beside, area.y * 0.68) >= points * 0.75:
			placed = [over, 14, 300]
			tip = [area.y * (0.9 - _aside(area)), area.y * 0.5]
	var left: float = placed[0] if not placed.is_empty() else 8.0
	var room: float = minf(placed[2] * Look.text_scale, area.x - left - 8 - side * 2) if not placed.is_empty() else minf(area.x - 28, 460) - side * 2
	points = _fit(said, points, room, area.y * (0.4 if placed.is_empty() else 0.68 if spec.has("person") else 0.6))
	var words := Look.wrapped(said, points, Look.LETTERER)
	words.add_theme_font_size_override("font_size", points)
	words.size = _measure(said, points, room) + Vector2(3, 0)
	words.custom_minimum_size = words.size
	var box := words.size + Vector2(side * 2, 28 if spoken else 24)
	# A name in the corner stays readable above the words.
	var at := Vector2(left, placed[1] if not placed.is_empty() else 34 if spec.get("who", "") != "" else 8)
	var shape := StyleBoxFlat.new()
	shape.bg_color = Look.PAPER
	shape.border_color = Look.INK
	shape.set_border_width_all(3)
	shape.set_corner_radius_all(18 if spoken else 0)
	var paper := Control.new()
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.size = box
	paper.draw.connect(func() -> void:
		paper.draw_style_box(shape, Rect2(Vector2.ZERO, box))
		if spoken:
			_pointer(paper, box, Vector2(tip[0], tip[1]) - at))
	paper.add_child(Look.place(words, side, 14 if spoken else 12))
	inside.add_child(Look.place(paper, at.x, at.y))


## At most 18 long and 22 wide, so it points at the speaker and stops well short of them.
static func _pointer(on: Control, box: Vector2, aim: Vector2) -> void:
	var from := clampf(aim.x + (36 if aim.x < 0 else -36), 30, maxf(30, box.x - 30))
	var way := (aim - Vector2(from, box.y)).limit_length(18)
	# The outline starts in the middle of the balloon's own line, and the paper reaches past it, so no line is left across the base.
	var shape := PackedVector2Array([Vector2(from - 11, box.y - 1.5), Vector2(from + way.x, box.y + maxf(way.y, 11)), Vector2(from + 11, box.y - 1.5)])
	on.draw_colored_polygon(PackedVector2Array([shape[0] + Vector2(0, -5), shape[0], shape[1], shape[2], shape[2] + Vector2(0, -5)]), Look.PAPER)
	on.draw_polyline(shape, Look.INK, 3, true)


## The largest letters that fit. Large text shrinks before it covers the picture, and no word is ever broken in two.
static func _fit(said: String, points: int, room: float, tallest: float) -> int:
	while points > 12 and (_measure(said, points, room).y > tallest or Array(said.split(" ")).any(func(word: String) -> bool: return Look.LETTERER.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > room)):
		points -= 1
	return points


static func _measure(said: String, points: int, room: float) -> Vector2:
	return Look.LETTERER.get_multiline_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, room, points)
