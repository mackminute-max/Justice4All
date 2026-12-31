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
		add_child(Look.backdrop(room, ""))
		if Look.texture(room) == null:
			for fixture: Array in inv.area_info(area)["fixtures"]:
				_block(fixture[0], fixture.slice(1), DARK, true)
	for id: String in items:
		var info: Dictionary = inv.data["items"][id]
		if info["area"] != area:
			continue
		if scene != null and info.get("loose", false):
			var slip := Look.box(Look.fitted("REYES 0841\n_____  ___", 8, Vector2(75, 30), Look.TYPED, Look.INK, true), Color("EBCD67"), 1, 2, 1)
			var rect := _where(info["box"])
			slip.rotation = -0.14
			slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(Look.place(slip, rect.position.x, rect.position.y + 8, rect.size.x, rect.size.y - 10))
		if scene == null:
			_block(names.call(id), info["box"], LIGHT if id not in inv.looked else SEEN, false)
		if pick.is_valid():
			_hit(names.call(id), info["box"], pick.bind(id), id in outlined, scene != null)
		if inv.number(id) > 0:
			var at := marker_at(info)
			add_child(Look.place(Look.tag(inv, id, 28), clampf(at.x - 14, 4, Look.STAGE.x - 32), clampf(at.y - 14, 4, Look.STAGE.y - 32)))


## Somebody who was warned has cleaned up, and in the second telling a few things differ. Both have pictures of their own.
static func scene_picture(inv: RefCounted, area: String) -> Texture2D:
	var room: String = "res://art/rooms/%s-scene" % inv.data["rooms"][area][0]
	if inv.site_of(area) in inv.cleaned and Look.texture(room + "-warned.png") != null:
		return Look.texture(room + "-warned.png")
	var version: String = inv.setup.get("version", "")
	if version != "" and Look.texture(room + "-" + version + ".png") != null:
		return Look.texture(room + "-" + version + ".png")
	var fallback: String = inv.data["sites"].get(inv.site_of(area), {}).get("art_variant", "")
	if fallback != "" and Look.texture(room + "-" + fallback + ".png") != null:
		return Look.texture(room + "-" + fallback + ".png")
	return Look.texture(room + ".png")


## A drawn photograph of an item, if there is one. "i_ash" is ash.png and "w_ash" is w-ash.png, and the second telling may have its own.
static func own_photo(id: String, version := "") -> Texture2D:
	var name_ := id.trim_prefix("i_")
	if id.begins_with("w_"):
		name_ = "w-" + id.trim_prefix("w_") if id in ["w_ash", "w_tape"] else id.trim_prefix("w_")
	if version != "" and Look.texture("res://art/photos/%s-%s.png" % [name_, version]) != null:
		return Look.texture("res://art/photos/%s-%s.png" % [name_, version])
	return Look.texture("res://art/photos/%s.png" % name_)


## The photograph a detective took of something: its own picture, or that part of the scene, or a gray box until either is drawn.
static func photo(inv: RefCounted, id: String, name_: String, area: Vector2) -> Control:
	var own := own_photo(id, inv.setup.get("version", ""))
	var scene: Texture2D = scene_picture(inv, inv.data["items"][id]["area"]) if own == null and inv.is_item(id) else null
	if scene != null and not inv.data["items"][id].get("loose", false):
		var box: Array = inv.data["items"][id]["box"]
		return Look.picture(scene, "", area, Rect2(box[0], box[1], box[2], box[3]).grow(0.03).intersection(Rect2(0, 0, 1, 1)))
	return Look.picture(own, "Photograph\n%s" % name_, area)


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
