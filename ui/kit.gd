extends RefCounted
## Shared look: colors, fonts and small builders used by every screen.

const NIGHT := Color("10202b")
const PANEL := Color("1b323f")
const RAISED := Color("26424f")
const PAPER := Color("efe6d2")
const PAPER_DIM := Color("cfc6b2")
const INK := Color("26221c")
const INK_SOFT := Color("655c4d")
const WHITE := Color("f4f1ea")
const MUTED := Color("9db4bd")
const CORAL := Color("ff7a66")
const AQUA := Color("5cc8bd")
const GOLD := Color("e8b84a")

const BODY := preload("res://ui/fonts/barlow.woff2")
const BOLD := preload("res://ui/fonts/barlow-semibold.woff2")
const HEAD := preload("res://ui/fonts/barlow-condensed.woff2")
const TYPED := preload("res://ui/fonts/courier-prime.woff2")


static func theme() -> Theme:
	var look := Theme.new()
	look.default_font = BODY
	look.default_font_size = 16
	look.set_stylebox("panel", "TooltipPanel", box(INK, 4, 8))
	return look


static func box(color: Color, radius := 6, padding := 12, border := Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(padding)
	if border.a > 0:
		style.set_border_width_all(2)
		style.border_color = border
	return style


static func label(text: String, size := 16, color := WHITE, font: Font = BODY) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_override("font", font)
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func wrapped(text: String, size := 16, color := WHITE, font: Font = BODY) -> Label:
	var node := label(text, size, color, font)
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return node


static func button(text: String, action: Callable, primary := false, size := 16) -> Button:
	var node := Button.new()
	node.text = text
	node.add_theme_font_override("font", BOLD)
	node.add_theme_font_size_override("font_size", size)
	var fill := CORAL if primary else RAISED
	var ink := INK if primary else WHITE
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		node.add_theme_color_override(state, ink)
	node.add_theme_color_override("font_disabled_color", MUTED.darkened(0.25))
	node.add_theme_stylebox_override("normal", _pad(box(fill)))
	node.add_theme_stylebox_override("hover", _pad(box(fill.lightened(0.12))))
	node.add_theme_stylebox_override("pressed", _pad(box(fill.darkened(0.12))))
	node.add_theme_stylebox_override("disabled", _pad(box(PANEL)))
	node.add_theme_stylebox_override("focus", _focus())
	node.pressed.connect(action)
	return node


static func _pad(style: StyleBoxFlat) -> StyleBoxFlat:
	style.content_margin_top = 7
	style.content_margin_bottom = 7
	return style


static func _focus() -> StyleBoxFlat:
	var style := box(Color.TRANSPARENT, 6, 0, WHITE)
	style.draw_center = false
	return style


## A whole card that can be clicked or reached with the keyboard.
static func card(content: Control, action: Callable, fill := PAPER, selected := false, enabled := true) -> PanelContainer:
	var holder := PanelContainer.new()
	holder.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var hit := Button.new()
	hit.disabled = not enabled
	var edge := CORAL if selected else Color.TRANSPARENT
	hit.add_theme_stylebox_override("normal", box(fill, 5, 0, edge))
	hit.add_theme_stylebox_override("hover", box(fill.lightened(0.2), 5, 0, edge))
	hit.add_theme_stylebox_override("pressed", box(fill.darkened(0.08), 5, 0, edge))
	hit.add_theme_stylebox_override("disabled", box(fill, 5, 0, edge))
	hit.add_theme_stylebox_override("focus", _focus())
	hit.pressed.connect(action)
	holder.add_child(hit)
	var margin := MarginContainer.new()
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 11)
	for side: String in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(content)
	holder.add_child(margin)
	return holder


static func panel(content: Control, fill := PANEL, padding := 14) -> PanelContainer:
	var node := PanelContainer.new()
	node.add_theme_stylebox_override("panel", box(fill, 6, padding))
	node.add_child(content)
	return node


static func column(children: Array = [], gap := 8) -> VBoxContainer:
	var node := VBoxContainer.new()
	node.add_theme_constant_override("separation", gap)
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


static func flow(children: Array = [], gap := 8) -> HFlowContainer:
	var node := HFlowContainer.new()
	node.add_theme_constant_override("h_separation", gap)
	node.add_theme_constant_override("v_separation", gap)
	for child: Control in children:
		node.add_child(child)
	return node


static func scroll(content: Control) -> ScrollContainer:
	var node := ScrollContainer.new()
	node.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	node.size_flags_vertical = Control.SIZE_EXPAND_FILL
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.add_child(content)
	return node


static func spacer() -> Control:
	var node := Control.new()
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func wide(node: Control, minimum := 0) -> Control:
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.custom_minimum_size.x = minimum
	return node


## Page margin around a screen's content.
static func page(content: Control) -> MarginContainer:
	var node := MarginContainer.new()
	node.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		node.add_theme_constant_override("margin_" + side, 16)
	node.add_child(content)
	return node


## A sheet over the current screen that must be answered.
static func modal(content: Control, width := 640) -> Control:
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.07, 0.1, 0.78)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var sheet := panel(content, PAPER, 26)
	sheet.custom_minimum_size.x = width
	center.add_child(sheet)
	return shade


static func percent(chance: float) -> String:
	return "%d%%" % roundi(chance * 100)
