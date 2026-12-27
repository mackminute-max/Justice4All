extends RefCounted
## Draws one comic panel from a line of data. Nothing about a panel is written in code.
##
## {room | mood | moment: a picture's name, crop: [x, y, width, height] from 0 to 1, figure: a silhouette's pose, at: [x, height] from 0 to 1,
##  prop: a thing shown large, color: a flat color for a panel with no picture, see: what the picture is meant to show,
##  person: [id, expression] for a portrait, cast: several people side by side until the panel has its picture, top: its words go at the top, beside: how wide a balloon at the left can be before it covers the speaker, front_page: a newspaper set in type, words: a caption, says: somebody's own words, who: whose version it is}

const FrontPage := preload("res://ui/look/front_page.gd")
const Look := preload("res://ui/look/look.gd")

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
	if spec.get("who", "") != "":
		var tag := Look.box(Look.title(spec["who"], 16), Look.PAPER, 7, 0, 3)
		inside.add_child(Look.place(tag, 0, 0))
	var said: String = spec.get("says", spec.get("words", ""))
	if said != "":
		_words(inside, said, spec.has("says"), area, spec.get("top", false), spec.get("beside", 0))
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
		return Look.picture(null, spec.get("see", ""), area, Rect2(0, 0, 1, 1), 0.6 if area.y > 200 and not spec.get("top", false) else 1.0)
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


## Panels are black and white. A picture with no ink version of its own is used as it is.
static func _ink(name_: String) -> Texture2D:
	var ink := Look.texture("res://art/%s_ink.png" % name_)
	return ink if ink != null else Look.texture("res://art/%s.png" % name_)


static func _face(id: String, expression: String, see: String, area: Vector2, crop := Rect2(0, 0, 1, 0.8)) -> Control:
	var face := _ink("people/%s_%s" % [id, expression])
	# In a wide panel, somebody stands at the left with their head and shoulders in, and their words go beside them.
	if face != null and area.x > area.y * 1.4:
		var wide := area.y * 1.25
		var stand := _face(id, expression, see, Vector2(wide, area.y))
		var whole := ColorRect.new()
		whole.color = BEHIND
		whole.size = area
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


## Captions sit in a square corner box. Somebody's own words get a balloon with a tail.
static func _words(inside: Control, said: String, spoken: bool, area: Vector2, top := false, beside := 0) -> void:
	var wide := minf(area.x - 28, beside if beside > 0 else 460)
	# Words at the top stay above the faces. Large text shrinks before it covers one.
	var tallest := area.y * (0.2 if top and beside == 0 else 0.55)
	var points := 16.0
	# A box at the top is only as wide as its words, so it covers as little of the picture as it can.
	if top:
		wide = minf(wide, Look.measure(said, points, wide - 40).x + 44)
	if spoken:
		var balloon := Look.balloon(said, wide, Vector2(1, 0) if beside > 0 else Vector2(0, 1), points, tallest)
		inside.add_child(Look.place(balloon, 12 if top else area.x - wide - 14, 10 if top else area.y - balloon.size.y - 40))
		return
	var tall := minf(Look.measure(said, points, wide - 24).y + 4, tallest)
	var strip := Look.box(Look.fitted(said, points, Vector2(wide - 24, tall)), Look.PAPER, 12, 0, 3)
	inside.add_child(Look.place(strip, 8 if top else area.x - wide - 6, 8 if top else area.y - tall - 23))
