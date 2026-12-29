extends RefCounted
## The front page of the Dade Courier, set in type by the game so the headline can follow the story.
## {date, headline, below, by, picture: a panel picture's name, see, text, side}

const Look := preload("res://ui/look/look.gd")

const PAPER_NAME := "The Dade Courier"


## Everything is a share of the page, so the same paper fits a comic panel or a whole screen.
static func make(page: Dictionary, area: Vector2) -> Control:
	var node := ColorRect.new()
	node.color = Color("F1ECDF")
	node.size = area
	node.custom_minimum_size = area
	node.clip_contents = true
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var print_ := Look.texture("res://art/interface/front-page.png")
	if print_ != null:
		var sheet := TextureRect.new()
		sheet.texture = print_
		sheet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sheet.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node.add_child(Look.place(sheet, 0, 0, area.x, area.y))
	var edge := area.x * 0.05
	var wide := area.x - edge * 2
	var put := func(text: String, y: float, tall: float, font: Font, x := 0.0, w := 1.0, center := true) -> void:
		node.add_child(Look.place(_fit(text, Vector2(wide * w, area.y * tall), font, center), edge + wide * x, area.y * y))
	var rule := func(y: float) -> void:
		node.add_child(Look.place(_bar(Vector2(wide, maxf(1.5, area.y * 0.006))), edge, area.y * y))
	if area.y > area.x:
		_tall(node, page, area, edge, put, rule)
		return node
	put.call(PAPER_NAME.to_upper(), 0.015, 0.12, Look.TITLE)
	rule.call(0.14)
	put.call(page["date"], 0.15, 0.05, Look.TYPED)
	put.call(str(page["headline"]).to_upper(), 0.205, 0.2, Look.TITLE)
	put.call(page["below"], 0.41, 0.06, Look.TYPED)
	rule.call(0.485)
	var photo := Vector2(wide * 0.5, area.y * 0.47)
	node.add_child(Look.place(Look.picture(Look.texture("res://art/panels/%s.png" % page["picture"]), page["see"], photo), edge, area.y * 0.505))
	put.call(page["by"], 0.505, 0.05, Look.TYPED, 0.53, 0.47, false)
	put.call(page["text"], 0.56, 0.27, Look.TYPED, 0.53, 0.47, false)
	put.call(page["side"], 0.85, 0.13, Look.TITLE, 0.53, 0.47, false)
	return node


## A page held upright has room for a photo right across it.
static func _tall(node: Control, page: Dictionary, area: Vector2, edge: float, put: Callable, rule: Callable) -> void:
	put.call(PAPER_NAME.to_upper(), 0.015, 0.075, Look.TITLE)
	rule.call(0.095)
	put.call(page["date"], 0.105, 0.03, Look.TYPED)
	rule.call(0.14)
	put.call(str(page["headline"]).to_upper(), 0.15, 0.185, Look.TITLE)
	put.call(page["below"], 0.38, 0.032, Look.TYPED)
	var photo := Vector2(area.x - edge * 2, area.y * 0.33)
	node.add_child(Look.place(Look.picture(Look.texture("res://art/panels/%s.png" % page["picture"]), page["see"], photo), edge, area.y * 0.425))
	put.call(page["by"], 0.77, 0.03, Look.TYPED, 0.0, 0.55, false)
	put.call(page["text"], 0.805, 0.16, Look.TYPED, 0.0, 0.55, false)
	put.call(page["side"], 0.77, 0.17, Look.TITLE, 0.6, 0.4, false)


static func _bar(area: Vector2) -> ColorRect:
	var node := ColorRect.new()
	node.color = Look.INK
	node.size = area
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


## The largest type that fits its space. Print doesn't grow with the text size, because the page can't.
static func _fit(text: String, area: Vector2, font: Font, center: bool) -> Label:
	var points := int(area.y * 0.95)
	while points > 6 and (font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, area.x, points).y > area.y * 1.15 or _widest(text, font, points) > area.x):
		points -= 1
	var node := Label.new()
	node.text = text
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.add_theme_font_override("font", font)
	node.add_theme_font_size_override("font_size", points)
	node.add_theme_color_override("font_color", Look.INK)
	node.add_theme_constant_override("line_spacing", 0)
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER if center else VERTICAL_ALIGNMENT_TOP
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.custom_minimum_size = area
	node.size = area
	return node


## A word is never broken in half.
static func _widest(text: String, font: Font, points: int) -> float:
	var most := 0.0
	for word in text.split(" "):
		most = maxf(most, font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x)
	return most
