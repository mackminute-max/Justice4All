extends Control
## One room of the scene, full screen. The picture of the scene shows everything that is there.
## Until that picture is drawn, labeled gray boxes stand where things are, over the empty room or a gray one.
## Things in the room can be reached with the mouse, a finger or the keyboard, in the order they're listed.

const Look := preload("res://ui/look/look.gd")

const DARK := Color("8F8C87")
const LIGHT := Color("C4C1BB")
const SEEN := Color("DBD8D1")  # somebody has examined it


## "names" gives an item's name, and "pick" gets an item. Leave "items" empty for a room nobody has listed yet.
func _init(inv: RefCounted, area: String, outlined: Array, items: Array, names: Callable, pick: Callable) -> void:
	size = Look.STAGE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var scene := scene_picture(inv, area)
	var room := "res://art/rooms/%s.png" % inv.data["rooms"][area][0]
	if scene != null:
		add_child(Look.picture(scene, "", Look.STAGE))
	else:
		add_child(Look.backdrop(room, str(inv.data["rooms"][area][1])))
		if Look.texture(room) == null:
			for fixture: Array in inv.area_info(area)["fixtures"]:
				_block(fixture[0], fixture.slice(1), DARK, true)
	for id: String in items:
		var info: Dictionary = inv.data["items"][id]
		if info["area"] != area:
			continue
		if scene == null:
			_block(names.call(id), info["box"], LIGHT if id not in inv.looked else SEEN, false)
		if pick.is_valid():
			_hit(names.call(id), info["box"], pick.bind(id), id in outlined, scene != null)
		if inv.number(id) > 0:
			var at := marker_at(info)
			add_child(Look.place(Look.tag(inv, id, 28), clampf(at.x - 14, 4, Look.STAGE.x - 32), clampf(at.y - 14, 4, Look.STAGE.y - 32)))


## A telling of the case may have its own drawing of something: <name>-<version>.png. Anything without one uses `otherwise`.
static func versioned(name_: String, version: String, otherwise: String) -> String:
	var own := "%s-%s.png" % [name_, version]
	return own if version != "" and Look.texture(own) != null else otherwise


## Somebody who was warned has cleaned up, and in some tellings a few things differ. Both have pictures of their own.
static func scene_picture(inv: RefCounted, area: String) -> Texture2D:
	var room: String = "res://art/rooms/%s-scene" % inv.data["rooms"][area][0]
	if inv.site_of(area) in inv.cleaned and Look.texture(room + "-warned.png") != null:
		return Look.texture(room + "-warned.png")
	return Look.texture(versioned(room, inv.setup.get("version", ""), room + ".png"))


## A drawn photograph of an item, if there is one. "i_ash" is ash.png and "w_ash" is w-ash.png, and a telling may have its own.
static func own_photo(id: String, version := "") -> Texture2D:
	var name_ := id.trim_prefix("i_")
	if id == "i_ticket":
		name_ = "carbon"  # "ticket" is the pawn ticket's
	if id.begins_with("w_"):
		name_ = "w-" + id.trim_prefix("w_") if id in ["w_ash", "w_tape"] else id.trim_prefix("w_")
	return Look.texture(versioned("res://art/photos/%s" % name_, version, "res://art/photos/%s.png" % name_))


## The photograph a detective took of something, whole and with its white edge. Until there is one it's that part of the scene, or a gray box.
static func photo(inv: RefCounted, id: String, name_: String, area: Vector2) -> Control:
	var own := own_photo(id, inv.setup.get("version", ""))
	var scene: Texture2D = scene_picture(inv, inv.data["items"][id]["area"]) if own == null and inv.is_item(id) else null
	if scene != null:
		var box: Array = inv.data["items"][id]["box"]
		return Look.picture(scene, "", area, Rect2(box[0], box[1], box[2], box[3]).grow(0.03).intersection(Rect2(0, 0, 1, 1)))
	return whole(own, area) if own != null else Look.picture(null, "Photograph\n%s" % name_, area)


## A photographic print as big as it fits, with nothing cut off.
static func whole(print_: Texture2D, area: Vector2) -> Control:
	var tall := minf(area.y, area.x * print_.get_height() / print_.get_width())
	var paper := Look.box(Look.picture(print_, "", Vector2(tall * print_.get_width() / print_.get_height(), tall)), Look.PAPER, 0, 3, 1)
	paper.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	paper.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return paper


## Where an item's marker goes, at its middle. A tent stands on the floor at the item's foot, and a flat square sits by
## its top corner. An item whose box doesn't say enough has its own spot, "tag", in parts of the picture.
static func marker_at(info: Dictionary) -> Vector2:
	if info.has("tag"):
		return Vector2(info["tag"][0], info["tag"][1]) * Look.STAGE
	var where := _where(info["box"])
	return Vector2(where.end.x + 4, where.end.y - 16) if info.get("floor", false) else Vector2(where.end.x, where.position.y)


static func _where(box: Array) -> Rect2:
	return Rect2(Vector2(box[0], box[1]) * Look.STAGE, Vector2(box[2], box[3]) * Look.STAGE)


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


## A dark wash when something is pointed at, teal when it's chosen, and its name if there's a picture instead of a label.
func _hit(title: String, box: Array, action: Callable, outlined: bool, named: bool) -> void:
	var where := _where(box)
	var hit := Look.hotspot(title, action, outlined)
	add_child(Look.place(hit, where.position.x, where.position.y, where.size.x, where.size.y))
	if named:
		var tag := Look.box(Look.label(title, 13), Look.PAPER, 6, 2, 2)
		tag.visible = outlined
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(tag)
		tag.reset_size()
		tag.position = Vector2(minf(where.position.x, Look.STAGE.x - tag.size.x - 8), minf(where.end.y + 4, Look.STAGE.y - tag.size.y - 8))
		for on: Signal in [hit.mouse_entered, hit.focus_entered]:
			on.connect(tag.show)
		for off: Signal in [hit.mouse_exited, hit.focus_exited]:
			off.connect(func() -> void: tag.visible = outlined)
