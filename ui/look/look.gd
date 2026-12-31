extends RefCounted
## The look of the rebuilt game: colors, lettering and the small paper parts every screen is made of.
## Every screen is laid out on a stage of 1280 by 720, and the whole stage scales. Text can be made larger from any screen.

const PaperBox := preload("res://ui/look/paper_box.gd")

const INK := Color("14111C")
const PAPER := Color("FFFBF0")
const TEAL := Color("75C3B3")
const CORAL := Color("EE8189")
const HOVER := Color("206170")  # whatever is being pointed at, and nothing else
const GOLD := Color("F5B31B")
const MARKER := Color("FFE814")  # numbered evidence markers, and nothing else
const GRAY := Color("A9A6A1")  # where a picture is still missing

const TITLE := preload("res://ui/fonts/barlow-condensed-italic.woff2")
const TYPED := preload("res://ui/fonts/courier-prime-bold.woff2")

## Comic pages: balloons and captions.
const LETTERER := preload("res://ui/fonts/vtc-letterer-pro.ttf")
## The detectives' handwriting, only in their notebook.
const CRUZ_HAND := preload("res://ui/fonts/caveat.woff2")
const PRICE_HAND := preload("res://ui/fonts/architects-daughter.woff2")

const Speech := preload("res://ui/look/speech.gd")
const STAGE := Vector2(1280, 720)
const SIZES := [1.0, 1.15, 1.3]

static var text_scale := 1.0


static func size(points: float) -> int:
	return roundi(points * text_scale)


static func theme() -> Theme:
	var look := Theme.new()
	look.default_font = TYPED
	look.default_font_size = 15
	for part: String in ["scroll", "scroll_focus"]:
		look.set_stylebox(part, "VScrollBar", PaperBox.make(PAPER, 5, 0, 2))
	for part: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
		look.set_stylebox(part, "VScrollBar", PaperBox.make(INK, 5, 0, 0))
	# What shows when something is pointed at is a slip of the same paper.
	look.set_stylebox("panel", "TooltipPanel", PaperBox.make(PAPER, 9, 3, 2))
	look.set_color("font_color", "TooltipLabel", INK)
	look.set_font("font", "TooltipLabel", TYPED)
	look.set_font_size("font_size", "TooltipLabel", 15)
	return look


## Words for a tooltip, broken into short lines. The engine doesn't wrap them by itself.
static func tip(text: String, most := 44) -> String:
	var lines: Array[String] = [""]
	for word: String in text.split(" "):
		if lines[-1] != "" and lines[-1].length() + word.length() + 1 > most:
			lines.append("")
		lines[-1] += word if lines[-1] == "" else " " + word
	return "\n".join(lines)


# --- Lettering ---


static func label(text: String, points: float, font: Font = TYPED, color := INK) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_override("font", font)
	node.add_theme_font_size_override("font_size", size(points))
	node.add_theme_color_override("font_color", color)
	node.add_theme_constant_override("line_spacing", 0)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func title(text: String, points: float, color := INK) -> Label:
	return label(text.to_upper(), points, TITLE, color)


static func wrapped(text: String, points: float, font: Font = TYPED, color := INK) -> Label:
	var node := label(text, points, font, color)
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return node


## Text for a box of a fixed size. It starts at the wanted size and shrinks only as far as it has to.
static func fitted(text: String, points: float, box: Vector2, font: Font = TYPED, color := INK, center := false) -> Label:
	var node := wrapped(text, points, font, color)
	var now := size(points)
	while now > 9 and font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, box.x, now).y > box.y:
		now -= 1
	node.add_theme_font_size_override("font_size", now)
	node.custom_minimum_size = box
	node.size = box
	if center:
		node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return node


## How big a block of wrapped text will be, for balloons that grow with their words.
static func measure(text: String, points: float, width: float, font: Font = TYPED) -> Vector2:
	return font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, size(points))


# --- Boxes ---


static func box(content: Control, fill := PAPER, padding := 12.0, shadow := 5.0, border := 3.0) -> PanelContainer:
	var node := PanelContainer.new()
	node.add_theme_stylebox_override("panel", PaperBox.make(fill, padding, shadow, border))
	if content != null:
		node.add_child(content)
	return node


## A drawn sheet of paper behind something, with its corners kept and its middle stretched. Plain paper stands in if it's missing.
static func sheet_of(content: Control, path: String, padding: float, edge: float, top := 0.0) -> PanelContainer:
	var image := texture(path)
	var node := box(content, PAPER, padding)
	if image == null:
		return node
	var paper := StyleBoxTexture.new()
	paper.texture = image
	paper.set_texture_margin_all(edge)
	paper.set_content_margin_all(padding)
	paper.content_margin_top = top if top > 0 else padding
	node.add_theme_stylebox_override("panel", paper)
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return node


static func button(text: String, action: Callable, fill := PAPER, points := 20.0, font: Font = TITLE) -> Button:
	var node := Button.new()
	node.text = text.to_upper() if font == TITLE else text
	node.add_theme_font_override("font", font)
	node.add_theme_font_size_override("font_size", size(points))
	dress(node, fill)
	node.pressed.connect(action)
	return node


## Ink on flat color in every state. Pointing at a button turns it dark with light lettering, and pressing it moves it into its shadow. The line around it never changes.
static func dress(node: Button, fill: Color, shadow := 4.0, padding := 11.0) -> void:
	for state: String in ["font_color", "font_focus_color", "icon_normal_color"]:
		node.add_theme_color_override(state, INK)
	for state: String in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		node.add_theme_color_override(state, PAPER)
	node.add_theme_color_override("font_disabled_color", Color("7A7570"))
	node.add_theme_stylebox_override("normal", PaperBox.make(fill, padding, shadow, 3))
	node.add_theme_stylebox_override("hover", PaperBox.make(HOVER, padding, shadow, 3))
	node.add_theme_stylebox_override("pressed", PaperBox.make(HOVER, padding, shadow, 3, shadow * 0.7))
	node.add_theme_stylebox_override("hover_pressed", PaperBox.make(HOVER, padding, shadow, 3, shadow * 0.7))
	node.add_theme_stylebox_override("disabled", PaperBox.make(Color("DDD8CE"), padding, 0, 3))
	node.add_theme_stylebox_override("focus", _keys(PaperBox.make(HOVER, padding, shadow, 3)))
	if not node.has_meta("dressed"):
		node.set_meta("dressed", true)
		node.set_meta("light", false)
		node.draw.connect(_letter.bind(node))


## Lettering and symbols on a button go light while it's dark. A button is redrawn whenever that changes.
static func _letter(node: Button) -> void:
	var by_keys: bool = PaperBox.by_keys and node.has_focus()
	var light: bool = not node.disabled and (by_keys or node.get_draw_mode() in [BaseButton.DRAW_HOVER, BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED])
	if light == node.get_meta("light"):
		return
	node.set_meta("light", light)
	node.add_theme_color_override.call_deferred("font_focus_color", PAPER if by_keys else INK)
	_recolor(node, PAPER if light else INK)


## Portraits, pictures, markers and signs are pieces of paper of their own, and keep their ink.
static func _recolor(under: Node, color: Color) -> void:
	for child in under.get_children():
		if child is PanelContainer or child is Control and child.clip_contents and child is not Label:
			continue
		if child is Label:
			child.add_theme_color_override("font_color", color)
		elif child is ColorRect:
			child.color = color
		elif child.has_meta("ink"):
			child.set_meta("ink", color)
			child.queue_redraw()
		_recolor(child, color)


## Something in a picture that can be pressed. Pointing at it washes it dark, and the picture shows through.
static func hotspot(title_: String, action: Callable, chosen := false) -> Button:
	var node := Button.new()
	node.accessibility_name = title_
	var wash := func(color: Color) -> StyleBox: return PaperBox.make(Color(color, 0.5), 0, 0, 0)
	node.add_theme_stylebox_override("normal", wash.call(TEAL) if chosen else StyleBoxEmpty.new())
	for state: String in ["hover", "pressed", "hover_pressed"]:
		node.add_theme_stylebox_override(state, wash.call(HOVER))
	node.add_theme_stylebox_override("focus", _keys(wash.call(HOVER)))
	node.pressed.connect(action)
	return node


static func _keys(paper: StyleBox) -> StyleBox:
	paper.for_keys = true
	return paper


## A whole piece of paper that can be pressed.
static func card(content: Control, action: Callable, fill := PAPER, padding := 9.0, enabled := true) -> Button:
	var node := Button.new()
	dress(node, fill, 3, padding)
	node.disabled = not enabled
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, int(padding))
	node.add_child(content)
	var fit := func() -> void: node.custom_minimum_size.y = maxf(node.get_meta("least", 0.0), content.get_combined_minimum_size().y + padding * 2)
	content.minimum_size_changed.connect(fit)
	content.resized.connect(fit)
	fit.call()
	if action.is_valid():
		node.pressed.connect(action)
	return node


static func column(children: Array = [], gap := 8) -> VBoxContainer:
	var node := VBoxContainer.new()
	node.add_theme_constant_override("separation", gap)
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Control in children:
		node.add_child(child)
	return node


static func row(children: Array = [], gap := 10) -> HBoxContainer:
	var node := HBoxContainer.new()
	node.add_theme_constant_override("separation", gap)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Control in children:
		node.add_child(child)
	return node


static func scroll(content: Control) -> ScrollContainer:
	var node := ScrollContainer.new()
	node.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	node.follow_focus = true
	node.size_flags_vertical = Control.SIZE_EXPAND_FILL
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 7)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(content)
	node.add_child(margin)
	return node


static func place(node: Control, x: float, y: float, w := -1.0, h := -1.0) -> Control:
	node.position = Vector2(x, y)
	if w >= 0:
		node.custom_minimum_size = Vector2(w, maxf(h, 0))
		node.size = Vector2(w, maxf(h, 0))
	return node


## Gives something the keyboard once the screen it's on is really showing.
static func focus(node: Control) -> void:
	if Engine.get_main_loop() is not SceneTree:
		return
	var id := node.get_instance_id()
	(Engine.get_main_loop() as SceneTree).process_frame.connect(func() -> void:
		var found := instance_from_id(id) as Control
		if found != null and found.is_visible_in_tree() and found.get_focus_mode_with_override() != Control.FOCUS_NONE:
			found.grab_focus(), CONNECT_ONE_SHOT)


static func line() -> ColorRect:
	var node := ColorRect.new()
	node.color = INK
	node.custom_minimum_size.y = 2
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


# --- The paper signs every screen shares ---


## "counts" is a row of small counters along the bottom of the card, which makes it taller.
static func title_card(name_: String, unit: String, when: String, bar := TEAL, counts: Control = null) -> Control:
	var node := box(null, PAPER, 0)
	place(node, 16, 14, 256, 116 if counts == null else 148)
	var inside := Control.new()
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_child(inside)
	inside.add_child(place(_exactly(name_.to_upper(), 36, 224, TITLE), 16, 5))
	var strip := box(null, bar, 0, 0, 2)
	inside.add_child(place(strip, 16, 50, 224, 32))
	inside.add_child(place(_exactly(unit.to_upper(), 24, 212, TITLE), 23, 50))
	inside.add_child(place(_exactly(when.to_upper(), 15.5, 224, TYPED), 16, 89))
	if counts != null:
		var rule := line()
		inside.add_child(place(rule, 16, 112, 224, 2))
		inside.add_child(place(counts, 16, 118))
	return node


## Signs keep their size when the text is made larger, and shrink to fit a long name.
static func _exactly(text: String, points: float, width: float, font: Font) -> Label:
	var node := label(text, points, font)
	var now := points
	while now > 9 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(now)).x > width:
		now -= 1
	node.add_theme_font_size_override("font_size", int(now))
	return node


static func sign_button(text: String, icon: String, action: Callable, fill: Color, right: float) -> Button:
	var node := button("", action, fill, 28)
	var words := _exactly(text.to_upper(), 28, 300, TITLE)
	var inside := row([symbol(icon, 24), words], 9)
	inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	inside.offset_top = 0
	inside.offset_bottom = -2
	node.add_child(inside)
	var wide := TITLE.get_string_size(text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x + 24 + 9 + 26
	return place(node, STAGE.x - right - wide, 15, wide, 49) as Button


## Small ink drawings for buttons and marks.
static func symbol(kind: String, side := 22.0, color := INK) -> Control:
	var node := Control.new()
	node.custom_minimum_size = Vector2(side, side)
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.set_meta("ink", color)
	node.draw.connect(func() -> void: _ink(node, kind, side / 24.0, node.get_meta("ink")))
	return node


static func _ink(on: Control, kind: String, k: float, color: Color) -> void:
	var stroke := func(points: Array) -> void: on.draw_polyline(PackedVector2Array(points.map(func(p: Array) -> Vector2: return Vector2(p[0], p[1]) * k)), color, 2.6 * k, true)
	match kind:
		"file":
			stroke.call([[2, 21], [2, 4], [9, 4], [12, 8], [22, 8], [22, 21], [2, 21]])
			stroke.call([[2, 11], [22, 11]])
		"clock":
			on.draw_arc(Vector2(12, 12) * k, 9.5 * k, 0, TAU, 32, color, 2.6 * k, true)
			stroke.call([[12, 6.5], [12, 12], [16, 12]])
		"flag":
			stroke.call([[6, 22], [6, 3], [19, 3], [15, 8], [19, 13], [6, 13]])
		"bang":
			stroke.call([[12, 4], [12, 14]])
			on.draw_circle(Vector2(12, 19.5) * k, 2.2 * k, color)
		"eye":
			stroke.call([[2, 12], [7, 7], [12, 5.5], [17, 7], [22, 12], [17, 17], [12, 18.5], [7, 17], [2, 12]])
			on.draw_circle(Vector2(12, 12) * k, 3.4 * k, color)
		"hourglass":
			stroke.call([[5, 3], [19, 3], [5, 21], [19, 21], [5, 3]])
		"dot": on.draw_circle(Vector2(12, 12) * k, 6.5 * k, color)
		"done", "check": stroke.call([[3, 13], [9, 19], [21, 5]])
		"stop", "no":
			stroke.call([[5, 5], [19, 19]])
			stroke.call([[19, 5], [5, 19]])
		"next": stroke.call([[7, 4], [16, 12], [7, 20]])
		"back": stroke.call([[16, 4], [7, 12], [16, 20]])
		"up": stroke.call([[4, 15], [12, 7], [20, 15]])
		"down": stroke.call([[4, 8], [12, 16], [20, 8]])
		"talk": stroke.call([[3, 4], [21, 4], [21, 16], [11, 16], [6, 21], [6, 16], [3, 16], [3, 4]])
		"pin":
			on.draw_circle(Vector2(12, 8) * k, 5.5 * k, color)
			stroke.call([[12, 12], [12, 22]])
		"confront":
			stroke.call([[3, 3], [16, 3], [21, 8], [21, 21], [3, 21], [3, 3]])
			stroke.call([[12, 8], [12, 14]])
			on.draw_circle(Vector2(12, 17.5) * k, 1.6 * k, color)
		"bluff":
			stroke.call([[3, 6], [12, 6], [12, 21], [3, 21], [3, 6]])
			stroke.call([[12, 8], [12, 3], [21, 3], [21, 18], [12, 18]])
		"intimidate":
			stroke.call([[12, 3], [22, 21], [2, 21], [12, 3]])
			stroke.call([[12, 9], [12, 14.5]])
			on.draw_circle(Vector2(12, 17.8) * k, 1.5 * k, color)
		"small":
			stroke.call([[4, 8], [4, 19], [16, 19], [16, 8], [4, 8]])
			stroke.call([[16, 10], [21, 10], [21, 16], [16, 16]])
		"car":
			stroke.call([[2, 17], [2, 12], [5, 11], [8, 6], [16, 6], [19, 11], [22, 12], [22, 17], [2, 17]])
			on.draw_circle(Vector2(7, 18) * k, 2.6 * k, color)
			on.draw_circle(Vector2(17, 18) * k, 2.6 * k, color)
		"cuffs":
			on.draw_arc(Vector2(7, 15) * k, 5 * k, 0, TAU, 24, color, 2.4 * k, true)
			on.draw_arc(Vector2(17, 9) * k, 5 * k, 0, TAU, 24, color, 2.4 * k, true)
			stroke.call([[10, 12.5], [14, 11.5]])
		"recorder":
			stroke.call([[2, 5], [22, 5], [22, 20], [2, 20], [2, 5]])
			for x: float in [7.5, 16.5]:
				on.draw_arc(Vector2(x, 11) * k, 3.2 * k, 0, TAU, 20, color, 2.2 * k, true)
			stroke.call([[7, 17], [17, 17]])
		"scales":
			stroke.call([[12, 2], [12, 21]])
			stroke.call([[6, 21], [18, 21]])
			stroke.call([[4, 6], [20, 6]])
			for x: float in [4.5, 19.5]:
				stroke.call([[x, 6], [x - 3.5, 14], [x + 3.5, 14], [x, 6]])
		"search":
			on.draw_arc(Vector2(10, 10) * k, 6.5 * k, 0, TAU, 28, color, 2.6 * k, true)
			stroke.call([[15, 15], [21, 21]])
		"showup":
			for x: float in [5.0, 12.0, 19.0]:
				on.draw_circle(Vector2(x, 9) * k, 2.6 * k, color)
				stroke.call([[x - 2.5, 21], [x - 2.5, 14], [x + 2.5, 14], [x + 2.5, 21]])
		"polygraph":
			stroke.call([[1, 12], [5, 12], [7, 4], [10, 20], [13, 8], [15, 16], [17, 12], [23, 12]])
		"lineup":
			for x: float in [2.0, 9.0, 16.0]:
				for y: float in [4.0, 13.0]:
					stroke.call([[x, y], [x + 5, y], [x + 5, y + 7], [x, y + 7], [x, y]])
		"phone":
			stroke.call([[3, 9], [6, 5], [18, 5], [21, 9], [18, 11], [16, 8], [8, 8], [6, 11], [3, 9]])
			stroke.call([[8, 11], [4, 20], [20, 20], [16, 11]])
			on.draw_circle(Vector2(12, 15.5) * k, 2.4 * k, color)
		"hat":
			stroke.call([[2, 16], [22, 16]])
			stroke.call([[6, 16], [7, 6], [10, 8], [14, 8], [17, 6], [18, 16]])
			stroke.call([[6.5, 13], [17.5, 13]])
		"radio":
			stroke.call([[12, 10], [8, 22]])
			stroke.call([[12, 10], [16, 22]])
			on.draw_circle(Vector2(12, 9) * k, 2.2 * k, color)
			for r: float in [5.5, 9.0]:
				on.draw_arc(Vector2(12, 9) * k, r * k, -0.7, 0.7, 10, color, 2.0 * k, true)
				on.draw_arc(Vector2(12, 9) * k, r * k, PI - 0.7, PI + 0.7, 10, color, 2.0 * k, true)
		"paper":
			stroke.call([[3, 4], [21, 4], [21, 20], [3, 20], [3, 4]])
			stroke.call([[6, 8], [18, 8]])
			stroke.call([[6, 12], [11, 12]])
			stroke.call([[14, 12], [18, 12], [18, 16], [14, 16], [14, 12]])
			stroke.call([[6, 16], [11, 16]])
		"drawer":
			stroke.call([[4, 2], [20, 2], [20, 22], [4, 22], [4, 2]])
			stroke.call([[4, 12], [20, 12]])
			stroke.call([[9, 7], [15, 7]])
			stroke.call([[9, 17], [15, 17]])
		"box":
			stroke.call([[2, 8], [22, 8], [22, 4], [2, 4], [2, 8]])
			stroke.call([[4, 8], [4, 21], [20, 21], [20, 8]])
			stroke.call([[9, 12], [15, 12]])
		"seal":
			stroke.call([[4, 2], [18, 2], [18, 11]])
			stroke.call([[4, 2], [4, 22], [11, 22]])
			stroke.call([[7, 7], [15, 7]])
			stroke.call([[7, 11], [13, 11]])
			on.draw_circle(Vector2(17, 16) * k, 3.6 * k, color)
			stroke.call([[15, 18], [14, 23]])
			stroke.call([[19, 18], [20, 23]])
		"flask":
			stroke.call([[9, 2], [15, 2]])
			stroke.call([[10, 2], [10, 9], [3, 21], [21, 21], [14, 9], [14, 2]])
			stroke.call([[7, 15], [17, 15]])
		"form":
			stroke.call([[5, 12], [5, 2], [19, 2], [19, 12]])
			stroke.call([[2, 12], [22, 12], [22, 19], [2, 19], [2, 12]])
			for x: float in [6.0, 10.0, 14.0, 18.0]:
				on.draw_circle(Vector2(x, 15.5) * k, 1.2 * k, color)
		"envelope":
			stroke.call([[2, 5], [22, 5], [22, 19], [2, 19], [2, 5]])
			stroke.call([[2, 6], [12, 14], [22, 6]])
		"star":
			var points := PackedVector2Array()
			for i in 10:
				points.append(Vector2(12, 12.5) * k + Vector2.UP.rotated(i * TAU / 10) * (10.5 if i % 2 == 0 else 4.5) * k)
			on.draw_colored_polygon(points, color)


## The yellow clipboard with a title and something on it. "tall" is how much of the page can be seen.
## The drawing keeps its own shape, so its bottom edge runs off the screen. Its clip reaches well down, and the words start under it.
static func clipboard(title_: String, content: Control, area: Vector2, tall: float, tools: Control = null) -> Control:
	var node := Control.new()
	node.custom_minimum_size = area
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var image := texture("res://art/interface/clipboard.png")
	var back := TextureRect.new()
	back.texture = image
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_child(place(back, 0, 0, area.x, area.x * image.get_height() / image.get_width() if image != null else area.y))
	var k := area.x / 340.0
	node.add_child(place(title(title_, 25 / text_scale), 36 * k, 106 * k))
	var top := 106 * k + 32
	var end := top + minf(tall, 486 * k - top + 8)
	if tools != null:
		node.add_child(place(tools, 28 * k, top + 4))
		tools.reset_size()
		top += tools.get_combined_minimum_size().y + 8
	node.add_child(place(scroll(content), 24 * k, top, area.x - 46 * k, end - top))
	return node


## A yellow evidence marker with its number: a standing tent for something on the floor, and a flat square for everything else.
## The squares are taken in turn, one of five drawings.
static func marker(number: int, side := 26.0, floor_ := false) -> Control:
	var node := Control.new()
	node.custom_minimum_size = Vector2(side, side)
	node.size = node.custom_minimum_size
	node.clip_contents = true
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	node.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var image := texture("res://art/interface/evidence-marker.png" if floor_ else "res://art/interface/evidence-marker-c-%d.png" % (posmod(number - 1, 5) + 1))
	if image != null:
		var tall := side * image.get_height() / image.get_width()
		var show_ := TextureRect.new()
		show_.texture = image
		show_.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		show_.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		show_.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node.add_child(place(show_, 0, (side - tall) / 2, side, tall))
	var text := label(str(number), side * 0.66 / text_scale, TITLE)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# The tent's front face sits a little left of its middle.
	node.add_child(place(text, -side * 0.09 if floor_ else 0.0, 0, side, side))
	return node


## The marker of one item in an investigation.
static func tag(inv: RefCounted, id: String, side := 26.0) -> Control:
	return marker(inv.number(id), side, inv.data["items"].get(id, {}).get("floor", false))


## Six dots, some of them filled.
static func dots(filled: int, most := 6, side := 15.0) -> Control:
	var node := Control.new()
	node.custom_minimum_size = Vector2(most * (side + 4), side)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.draw.connect(func() -> void:
		for i in most:
			var at := Vector2(side / 2 + i * (side + 4), side / 2)
			node.draw_circle(at, side / 2, INK)
			if i >= filled:
				node.draw_circle(at, side / 2 - 2.5, PAPER))
	return node


## What somebody says out loud, in the comic lettering. The tail points at the speaker, or is left off for somebody who isn't in the picture.
## `width` is the most it may take. A short line gets a smaller balloon, unless the tail is on the right, where the balloon has to reach the speaker.
static func balloon(text: String, width: float, tail := Vector2(-1, 0), points := 21.0, tallest := 260.0) -> Control:
	var words := measure(text, points, width - 36, LETTERER)
	if tail.x <= 0 and words.y <= tallest:
		width = clampf(words.x + 39, 86, width)
	var inner := width - 36
	var tall := minf(words.y + 4, tallest)
	# Round corners tell somebody's own words from a caption, which has square ones.
	var shape := StyleBoxFlat.new()
	shape.bg_color = PAPER
	shape.border_color = INK
	shape.set_border_width_all(3)
	shape.set_corner_radius_all(18)
	shape.set_content_margin_all(0)
	var node := PanelContainer.new()
	node.add_theme_stylebox_override("panel", shape)
	node.custom_minimum_size = Vector2(width, tall + 28)
	node.size = node.custom_minimum_size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inside := Control.new()
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_child(inside)
	inside.add_child(place(fitted(text, points, Vector2(inner, tall), LETTERER), 18, 14))
	if tail == Vector2.ZERO:
		return node
	var point := Control.new()
	point.mouse_filter = Control.MOUSE_FILTER_IGNORE
	point.draw.connect(func() -> void:
		# The outline starts in the middle of the balloon's own line, and the paper reaches past it, so no line is left across the base.
		var tip := PackedVector2Array([Vector2(1.5, 18), Vector2(-18, 30), Vector2(1.5, 38)])
		var inward := Vector2(6, 0)
		if tail.x > 0:
			tip = PackedVector2Array([Vector2(width - 1.5, 18), Vector2(width + 18, 30), Vector2(width - 1.5, 38)])
			inward = Vector2(-6, 0)
		elif tail.y > 0:
			tip = PackedVector2Array([Vector2(40, tall + 26.5), Vector2(54, tall + 46), Vector2(62, tall + 26.5)])
			inward = Vector2(0, -6)
		point.draw_colored_polygon(PackedVector2Array([tip[0] + inward, tip[0], tip[1], tip[2], tip[2] + inward]), PAPER)
		point.draw_polyline(tip, INK, 3, true))
	inside.add_child(point)
	return node


# --- Pictures. A missing one is a gray box that says what belongs there. ---


static func texture(path: String) -> Texture2D:
	return load(path) if ResourceLoader.exists(path) else null


static func picture(image: Texture2D, missing: String, area: Vector2, crop := Rect2(0, 0, 1, 1), share := 1.0) -> Control:
	var node := Control.new()
	node.custom_minimum_size = area
	node.size = area
	node.clip_contents = true
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if image == null:
		var gray := ColorRect.new()
		gray.color = GRAY
		gray.size = area
		gray.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node.add_child(gray)
		var edge := Vector2(10, 8) if area.x >= 64 else Vector2(1, 1)
		node.add_child(place(fitted(missing, 14, Vector2(area.x, area.y * share) - edge * 2, TYPED, INK, true), edge.x, edge.y))
		return node
	var show_ := TextureRect.new()
	show_.texture = image
	show_.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	show_.stretch_mode = TextureRect.STRETCH_SCALE
	show_.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	show_.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Cover the area with the crop, keeping its middle in the middle.
	var from := image.get_size() * crop.size
	var scale_ := maxf(area.x / from.x, area.y / from.y)
	show_.size = image.get_size() * scale_
	show_.position = (area / 2 - image.get_size() * (crop.position + crop.size / 2) * scale_).clamp(area - show_.size, Vector2.ZERO)
	node.add_child(show_)
	return node


static func portrait(id: String, expression: String, name_: String, area: Vector2) -> Control:
	var image := texture("res://art/people/%s_%s.png" % [id, expression])
	if image == null:
		image = texture("res://art/people/%s_calm.png" % id)
	var missing := "%s\n%s" % [name_, expression] if area.x >= 110 else name_ if area.x >= 70 else "".join(Array(name_.split(" ")).map(func(part: String) -> String: return part.left(1)))
	var frame := box(null, PAPER, 0, 4 if area.x >= 70 else 0)
	frame.custom_minimum_size = area
	frame.size = area
	frame.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inside := Control.new()
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_child(place(picture(image, missing, area - Vector2(6, 6), Rect2(0.2, 0, 0.6, 0.8)), 3, 3))
	frame.add_child(inside)
	return frame


## A cut-out drawing, shown whole inside an area.
static func drawing(image: Texture2D, area: Vector2) -> TextureRect:
	var node := TextureRect.new()
	node.texture = image
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.custom_minimum_size = area
	node.size = area
	return node


## A picture that fills the stage behind everything else.
static func backdrop(path: String, missing: String) -> Control:
	var image := texture(path)
	if image != null:
		return picture(image, "", STAGE)
	var node := ColorRect.new()
	node.color = GRAY
	node.size = STAGE
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_child(place(fitted(missing, 13, Vector2(330, 60), TYPED, INK, true), 300, 14))
	return node
