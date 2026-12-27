extends RefCounted
## Pictures, found by file name. Where a file is missing, a labelled gray placeholder stands in.
## Adding art means adding a file. See art/README.md for the names.

const Catalog := preload("res://src/io/catalog.gd")
const Kit := preload("res://ui/kit.gd")

const PEOPLE := "res://art/people/%s_%s.png"
const ROOMS := "res://art/rooms/%s.png"
const PROPS := "res://art/props/%s.png"

const GRAYS := [Color("3b4146"), Color("565d63"), Color("767d83"), Color("9aa0a5")]


static func texture(path: String) -> Texture2D:
	return load(path) if ResourceLoader.exists(path) else null


static func room(base: String) -> Dictionary:
	return Catalog.load_json("res://data/inquiry/rooms.json")[base]


static func prop_name(prop: Dictionary) -> String:
	return prop["id"] + ("_" + prop["state"] if prop.has("state") else "")


## A head and shoulders. The word under a placeholder says which expression belongs there.
static func portrait(id: String, expression: String, height: float, title := "") -> Control:
	var node := PanelContainer.new()
	node.custom_minimum_size = Vector2(height * 2 / 3, height)
	node.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	node.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	node.clip_contents = true
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_stylebox_override("panel", Kit.box(GRAYS[0], 2, 0))
	var picture := texture(PEOPLE % [id, expression])
	if picture == null:
		picture = texture(PEOPLE % [id, "calm"])
	if picture != null:
		node.add_theme_stylebox_override("panel", Kit.box(GRAYS[2], 2, 0))
		var image := TextureRect.new()
		image.texture = picture
		image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node.add_child(image)
		return node
	var words := Kit.column([], 0)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	var initials := "".join(Array(title.split(" ")).slice(0, 2).map(func(part: String) -> String: return part.left(1)))
	var big := Kit.label(initials, int(height * 0.26), GRAYS[3], Kit.HEAD)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.add_child(big)
	if height >= 110:
		var face := Kit.label(expression, 14, GRAYS[3])
		face.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		words.add_child(face)
	node.add_child(words)
	return node
