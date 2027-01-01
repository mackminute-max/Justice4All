extends Control
## One page on what somebody has said: after an interview, only what was new in it, and in the Case File the whole of it.
## Along the bottom is a tag for everything the detectives learned about from them. A tag opens what it names.

signal finished

const Look := preload("res://ui/look/look.gd")
const Investigation := preload("res://src/investigation/investigation.gd")

const PAPER := Rect2(300, 84, 952, 618)
const ICONS := {"person": "hat", "place": "pin", "topic": "talk", "personal": "star", "record": "paper", "evidence": "search"}

var host: Control
var person := ""
var _page: Dictionary  # see since() in summary.gd
var _first := true  # nothing was known from them before this
var _on := ""


func _init(on: Control, person_: String, page: Dictionary, first: bool, proceed := "Proceed") -> void:
	host = on
	person = person_
	_page = page
	_first = first
	_on = proceed
	size = Look.STAGE


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var inv: Investigation = host.inv
	var name_: String = host.title_of(person)
	add_child(Look.backdrop("res://art/rooms/district_%s.png" % ("day" if inv.daylight() else "night"), ""))
	add_child(Look.title_card("Interview", "Summary", host.when()))
	add_child(Look.place(Look.portrait(person, inv.expression(person), name_, Vector2(240, 352)), 24, 150))
	var sign_ := Look.box(Look.title(name_, 25 / Look.text_scale), Look.PAPER, 10, 4)
	add_child(sign_)
	sign_.reset_size()
	sign_.position = Vector2(144 - sign_.get_combined_minimum_size().x / 2, 504)
	var on := Look.sign_button(_on, "next", finished.emit, Look.CORAL, 19)
	add_child(on)
	var page := Look.column([
		Look.label("METRO-DADE POLICE / INTERVIEW SUMMARY", 12.5), Look.line(),
		Look.title(name_ if _first else "%s, since last time" % name_, 32),
		Look.wrapped(_heading(), 13.5), Look.line(),
	], 8)
	page.add_child(Look.scroll(_words()))
	if not _page["learned"].is_empty():
		page.add_child(Look.line())
		page.add_child(Look.label("LEARNED FROM THEM" if _on != "Proceed" else "LEARNED IN THIS INTERVIEW", 12.5))
		var tags := _tags()
		# A long list of tags scrolls by itself, so the words keep most of the page.
		if _page["learned"].size() > 14:
			var few := Look.scroll(tags)
			few.size_flags_vertical = Control.SIZE_FILL
			few.custom_minimum_size.y = 128
			page.add_child(few)
		else:
			page.add_child(tags)
	add_child(Look.place(Look.box(page, Look.PAPER, 20, 7), PAPER.position.x, PAPER.position.y, PAPER.size.x, PAPER.size.y))
	Look.focus(on)


## Who asked, and when.
func _heading() -> String:
	var two: Array = _page["by"].map(func(by: String) -> String: return str(host.title_of(by)).get_slice(" ", 1))
	var times: Array = _page["blocks"].map(func(block: int) -> String: return host.inv.name_of_time(block))
	return "%s %s. %s." % ["Detective" if two.size() == 1 else "Detectives", " and ".join(two), "; ".join(times)]


func _words() -> Control:
	var body := Look.column([], 12)
	for words: String in _page["paragraphs"]:
		body.add_child(Look.wrapped(words, 16.5))
	for change: Dictionary in _page["changed"]:
		body.add_child(Look.box(Look.column([Look.title("Changed", 20), Look.wrapped("Before: %s" % change["before"], 15), Look.wrapped("Now: %s" % change["now"], 15)], 5), Look.PAPER, 11, 0, 2))
	for words: String in _page["back"]:
		body.add_child(Look.box(Look.column([Look.title("Taken back", 20), Look.wrapped(words, 15)], 5), Look.PAPER, 11, 0, 2))
	return body


func _tags() -> HFlowContainer:
	var inv: Investigation = host.inv
	var tags := HFlowContainer.new()
	tags.add_theme_constant_override("h_separation", 9)
	tags.add_theme_constant_override("v_separation", 9)
	for id: String in _page["learned"]:
		var kind: String = "place" if inv.data["places"].has(id) else inv.card(id)["kind"]
		var words := Look.row([Look.tag(inv, id, 20) if inv.number(id) > 0 else Look.symbol(ICONS.get(kind, "paper"), 17), Look.label(host.title_of(id), 14)], 7)
		var tag := Look.card(words, host.peek.bind(id), Look.PAPER, 7)
		var fit := func() -> void: tag.custom_minimum_size.x = words.get_combined_minimum_size().x + 22
		words.minimum_size_changed.connect(fit)
		fit.call()
		tag.accessibility_name = host.title_of(id)
		tags.add_child(tag)
	return tags


func lessons() -> Array:
	return ["summary"] if _on == "Proceed" else []
