extends RichTextLabel
## Wrapped text whose names, places and trade words open a summary. Hover, click or tap a link.
## With the keyboard: Tab to the text, left and right to choose a link, Enter to open it.

const Kit := preload("res://ui/kit.gd")

var _tips: Control
var _depth := 0
var _source := ""
var _ids: Array[String] = []
var _chosen := -1


static func make(tips: Control, text: String, size := 17, color := Kit.INK, font: Font = Kit.TYPED, skip := "", depth := 0) -> RichTextLabel:
	return _from_source(tips, tips.entries.linked(text, skip), size, color, font, depth)


## A list of things from the Case File, each a link to itself.
static func items(tips: Control, ids: Array, size := 15, color := Kit.INK, font: Font = Kit.BOLD, depth := 0) -> RichTextLabel:
	return _from_source(tips, ", ".join(ids.map(func(id: String) -> String: return "[url=%s]%s[/url]" % [id, tips.entries.title(id)])) + ".", size, color, font, depth)


static func _from_source(tips: Control, source: String, size: int, color: Color, font: Font, depth: int) -> RichTextLabel:
	var node: RichTextLabel = load("res://ui/inquiry/link_text.gd").new()
	node._tips = tips
	node._depth = depth
	node._source = source
	for part: String in node._source.split("[url=").slice(1):
		node._ids.append(part.get_slice("]", 0))
	node.bbcode_enabled = true
	node.fit_content = true
	node.scroll_active = false
	node.meta_underlined = true
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.add_theme_font_override("normal_font", font)
	node.add_theme_font_size_override("normal_font_size", size)
	node.add_theme_color_override("default_color", color)
	node.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	node.focus_mode = Control.FOCUS_ALL if not node._ids.is_empty() else Control.FOCUS_NONE
	node.mouse_filter = Control.MOUSE_FILTER_PASS
	node.meta_hover_started.connect(func(id: Variant) -> void: tips.hover(str(id), node._depth, node))
	node.meta_hover_ended.connect(func(_id: Variant) -> void: tips.unhover(node))
	node.meta_clicked.connect(func(id: Variant) -> void: tips.pin(str(id), node._depth, node.get_global_mouse_position()))
	node.focus_entered.connect(func() -> void: node._choose(0))
	node.focus_exited.connect(func() -> void: node._choose(-1))
	node.text = node._source
	return node


func _choose(index: int) -> void:
	# A click also gives focus. Redrawing the text then would drop the click on the link.
	if index >= 0 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	if index == _chosen:
		return
	_chosen = index
	if index < 0:
		text = _source
		return
	var mark := "[url=%s]" % _ids[index]
	var at := _source.find(mark)
	var end := _source.find("[/url]", at)
	text = _source.left(at) + "[bgcolor=#%s]" % Kit.CORAL.to_html(false) + _source.substr(at, end + 6 - at) + "[/bgcolor]" + _source.substr(end + 6)


func _gui_input(event: InputEvent) -> void:
	if _ids.is_empty() or not has_focus():
		return
	if event.is_action_pressed("ui_right") or event.is_action_pressed("ui_left"):
		var step := 1 if event.is_action_pressed("ui_right") else -1
		_choose(posmod(maxi(_chosen, 0) + step, _ids.size()))
		accept_event()
	elif event.is_action_pressed("ui_accept") and _chosen >= 0:
		_tips.pin(_ids[_chosen], _depth, global_position + Vector2(40, minf(size.y, 60)), true)
		accept_event()
