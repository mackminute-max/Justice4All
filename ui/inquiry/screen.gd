extends Control
## What every case screen shares: rebuilding without losing the scroll position or the keyboard, the header, and sheets on top.

const Art := preload("res://ui/inquiry/art.gd")
const Entries := preload("res://ui/inquiry/entries.gd")
const Kit := preload("res://ui/kit.gd")
const LinkText := preload("res://ui/inquiry/link_text.gd")
const Notebook := preload("res://ui/inquiry/notebook.gd")
const Signs := preload("res://ui/inquiry/signs.gd")

var _main: Control
var _game: RefCounted
var _tips: Control
var _entries: Entries
var _seen: Dictionary  # ids the player has already looked at, kept by main
var _accent := Signs.INVESTIGATION
var _confirming := {}  # {title, text, yes, action}
var _book := {"section": "person", "id": ""}  # the Case File when opened over another screen
var _book_open := false


func _init(main: Control) -> void:
	_main = main
	_game = main.inquiry
	_tips = main.tips
	_entries = main.tips.entries
	_seen = main.seen


func _ready() -> void:
	_build()


## Each screen returns its page here.
func _page() -> Control:
	return Control.new()


func _build() -> void:
	var scrolls := {}
	for node in find_children("*", "ScrollContainer", true, false):
		if node.has_meta("keep"):
			scrolls[node.get_meta("keep")] = (node as ScrollContainer).scroll_vertical
	var focus := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var focused := _key(focus) if focus != null and is_ancestor_of(focus) else ""
	_tips.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	add_child(Kit.page(_page()))
	if _book_open:
		add_child(Kit.modal(_case_file(), 1080))
	if not _confirming.is_empty():
		add_child(Kit.modal(_confirm(), 540))
	_settle.call_deferred(scrolls, focused)


## Containers need a frame to lay out before they can scroll.
func _settle(scrolls: Dictionary, focused: String) -> void:
	if not is_inside_tree():
		return
	for i in 2:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	for node in find_children("*", "ScrollContainer", true, false):
		if scrolls.has(node.get_meta("keep", "")):
			(node as ScrollContainer).scroll_vertical = scrolls[node.get_meta("keep")]
	if focused == "" or get_viewport().gui_get_focus_owner() != null:
		return
	for node in find_children("*", "Button", true, false):
		if _key(node) == focused and not (node as Button).disabled:
			(node as Control).grab_focus()
			return


func _key(node: Node) -> String:
	return node.get_meta("key", (node as Button).text if node is Button else "")


# --- Pieces ---


## The name of the place or stage, one line under it, and the Case File always in the same corner.
func _header(title: String, line: String, extra: Array = []) -> Control:
	var fresh := _entries.file().any(func(id: String) -> bool: return not _seen.has(id))
	var right := Kit.row(extra, 10)
	right.add_child(_case_file_button(fresh))
	for node: Control in right.get_children():
		node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bar := ColorRect.new()
	bar.color = _accent
	bar.custom_minimum_size.y = 3
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return Kit.column([Kit.row([Kit.column([Kit.label(title, 28, Kit.WHITE, Kit.HEAD), Kit.label(line, 15, Kit.MUTED)], 0), Kit.spacer(), right]), bar], 6)


func _case_file_button(fresh: bool) -> Control:
	var open := Kit.button("Case File", func() -> void:
		_book_open = true
		_build(), false, 17)
	return Kit.row(([Signs.icon("new", 16)] if fresh else []) + [open], 6)


func _case_file() -> Control:
	var close := Kit.button("Close", func() -> void:
		_book_open = false
		_build(), true, 17)
	var body := Notebook.build(self, _book, {"kinds": Signs.SECTIONS.keys(), "height": 480})
	return Kit.column([Kit.row([Kit.label("Case File", 28, Kit.INK, Kit.HEAD), Kit.spacer(), close]), body], 10)


func _confirm() -> Control:
	return Kit.column([Kit.label(_confirming["title"], 28, Kit.INK, Kit.HEAD), Kit.wrapped(_confirming["text"], 17, Kit.INK),
		Kit.row([Kit.button(_confirming["yes"], func() -> void:
			var action: Callable = _confirming["action"]
			_confirming = {}
			action.call(), true, 18), Kit.button("Not yet", func() -> void:
			_confirming = {}
			_build(), false, 18)])], 14)


func _ask_first(title: String, text: String, yes: String, action: Callable) -> void:
	_confirming = {"title": title, "text": text, "yes": yes, "action": action}
	_build()


func _text(text: String, size := 17, color := Kit.INK, font: Font = Kit.TYPED, skip := "") -> Control:
	return LinkText.make(_tips, text, size, color, font, skip)


## One thing the player can do. The icon says what sort of thing it is.
func _action(icon: String, label: String, action: Callable, primary := false, extra: Array = []) -> Control:
	var hit := Kit.button("", action, primary, 16)
	hit.set_meta("key", label)
	hit.accessibility_name = label
	var ink := Kit.INK if primary else Kit.WHITE
	var line := Kit.row([Signs.icon(icon, 17, ink if icon != "technique" else Color.TRANSPARENT), Kit.label(label, 16, ink, Kit.BOLD)] + extra, 8)
	return _over(hit, line)


## Puts content on a button and lets the content set its size.
func _over(hit: Button, content: Control) -> Control:
	var holder := PanelContainer.new()
	holder.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	holder.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	holder.add_child(hit)
	var margin := MarginContainer.new()
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	for side: String in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 7)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(content)
	holder.add_child(margin)
	return holder


## Patience is the one thing shown as a count, always as dots.
func _dots(count: int, color := Color("d8503c"), hollow := false) -> Control:
	var line := Kit.row([], 4)
	for i in count:
		var dot := Panel.new()
		dot.add_theme_stylebox_override("panel", Kit.box(Color.TRANSPARENT if hollow else color, 6, 0, color))
		dot.custom_minimum_size = Vector2(12, 12)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(dot)
	return line


func _chips(ids: Array, action: Callable) -> Control:
	var line := Kit.flow([], 6)
	for id: String in ids:
		var chip := Kit.button(_entries.title(id), action.bind(id), false, 14)
		line.add_child(chip)
	return line


func _fill(node: Control) -> Control:
	node.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return node


func _kept(content: Control, name_: String) -> ScrollContainer:
	var node := Kit.scroll(content)
	node.set_meta("keep", name_)
	return node
