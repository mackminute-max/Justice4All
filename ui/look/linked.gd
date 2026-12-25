extends RichTextLabel
## Typed text whose known names and terms are underlined. A click on one explains it.
## The same names are always in the Case File, so nobody has to use a mouse to read them.

const Look := preload("res://ui/look/look.gd")


## "links" is phrase -> id, with the phrases in lower case. "open" gets the id.
static func make(text: String, points: float, links: Dictionary, open: Callable) -> Control:
	if links.is_empty():
		return Look.wrapped(text, points)
	var node: RichTextLabel = load("res://ui/look/linked.gd").new()
	node.bbcode_enabled = true
	node.fit_content = true
	node.scroll_active = false
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.mouse_filter = Control.MOUSE_FILTER_PASS
	node.add_theme_font_override("normal_font", Look.TYPED)
	node.add_theme_font_size_override("normal_font_size", Look.size(points))
	node.add_theme_color_override("default_color", Look.INK)
	node.add_theme_constant_override("line_separation", 0)
	node.meta_clicked.connect(func(id: Variant) -> void: open.call(str(id)))
	var phrases := links.keys()
	phrases.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
	var find := RegEx.create_from_string("(?i)\\b(%s)\\b" % "|".join(phrases.map(func(phrase: String) -> String: return phrase.replace(".", "\\."))))
	var out := ""
	var from := 0
	var linked := {}
	for hit: RegExMatch in find.search_all(text):
		var id: String = links[hit.get_string().to_lower()]
		out += text.substr(from, hit.get_start() - from).replace("[", "[lb]")
		# Once is enough in one piece of text.
		out += hit.get_string() if linked.has(id) else "[url=%s]%s[/url]" % [id, hit.get_string()]
		linked[id] = true
		from = hit.get_end()
	node.text = out + text.substr(from).replace("[", "[lb]")
	return node
