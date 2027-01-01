extends Control
## The report Lieutenant Park hands over, and the choice of which two detectives take it. They stay partners for the whole case.

const Look := preload("res://ui/look/look.gd")

var host: Control
var _picked: Array = []  # up to two, in the order they were picked


func _init(on: Control) -> void:
	host = on


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var from: Dictionary = host.opening()["report"]
	add_child(Look.backdrop("res://art/rooms/district_night.png", "The squad room"))
	add_child(Look.title_card("The District", "Robbery Division", str(host.data["times"][0]).replace(", ", " / ")))
	host.signs(self, "Send them out", _send, "next")
	var page := Look.column([
		Look.label("METRO-DADE POLICE / ROBBERY DIVISION / CASE %s" % host.data["number"], 13), Look.line(),
		Look.wrapped(str(host.data["title"]).to_upper(), 34, Look.TITLE),
	], 8)
	for words: String in host.data["report"]:
		page.add_child(host.linked(words, 16))
	page.add_child(Look.line())
	page.add_child(Look.title("Who takes it? Choose two", 21))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	for id: String in host.opening()["roll_call"]["on_duty"]:
		grid.add_child(_detective(id))
	page.add_child(grid)
	var says: String = from["says"][_picked.size()]
	add_child(Look.place(Look.balloon(says if _picked.is_empty() else host.with_names(says, _picked), 256, Vector2(0, 1)), 30, 172))
	add_child(Look.place(Look.portrait(from["lieutenant"], "calm", from["name"], Vector2(220, 300)), 48, 330))
	add_child(Look.place(Look.box(Look.scroll(page), Look.PAPER, 20, 8), 314, 84, 950, 626))


func _detective(id: String) -> Control:
	var rules: Dictionary = host._rules()
	var info: Dictionary = rules["detectives"][id]
	var skill: Dictionary = rules["abilities"][info["ability"]]
	var going: bool = id in _picked
	var words := [Look.wrapped(str(info["name"]).to_upper() + (" / GOING" if going else ""), 22, Look.TITLE), Look.wrapped(info["profile"], 13), Look.wrapped("%s. %s" % [skill["name"], skill["text"]], 12)]
	for informant: Dictionary in rules["informants"].values():
		if informant["handler"] == id:
			words.append(Look.wrapped("Informant: %s." % informant["name"], 12))
	var card := Look.card(Look.row([Look.portrait(id, "calm", info["name"], Vector2(84, 110)), Look.column(words, 3)], 12), _pick.bind(id), Look.TEAL if going else Look.PAPER, 9)
	card.custom_minimum_size.x = 440
	card.accessibility_name = "%s%s" % [info["name"], ", going" if going else ""]
	card.set_meta("detective", id)
	return card


## A third pick takes the place of the first.
func _pick(id: String) -> void:
	if id in _picked:
		_picked.erase(id)
	else:
		_picked.append(id)
		if _picked.size() > 2:
			_picked.pop_front()
	var at: int = _paper().scroll_vertical
	_build()
	_paper().set_deferred.call_deferred("scroll_vertical", at)
	for card: Node in find_children("*", "Button", true, false):
		if card.get_meta("detective", "") == id:
			Look.focus(card)


func _paper() -> ScrollContainer:
	return find_children("*", "ScrollContainer", true, false)[0]


func _send() -> void:
	if _picked.size() == 2:
		host.send_out(_picked)
	else:
		host.note("Two go", "Choose two detectives for this one. They'll be partners until it's over.")


## What's here that may be new to the player. See tutorials.gd.
func lessons() -> Array:
	return ["basics", "detectives"]
