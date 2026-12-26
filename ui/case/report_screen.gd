extends Control
## The report Lieutenant Park hands over, and then two detectives out of four, who stay partners for the whole case.

const Look := preload("res://ui/look/look.gd")

var host: Control
var _calling := false
var _pair: Array = []


func _init(on: Control) -> void:
	host = on


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	add_child(Look.backdrop("res://art/rooms/district_day.png", "The squad room"))
	add_child(Look.title_card("The District", "Robbery Division", "%s / AM" % str(host.data["times"][0]).get_slice(" ", 0)))
	if _calling:
		_roll_call()
	else:
		_report()


func _report() -> void:
	host.signs(self, "Pick detectives", func() -> void:
		_calling = true
		_build(), "next")
	var page := Look.column([
		Look.label("METRO-DADE POLICE / ROBBERY DIVISION", 13), Look.line(),
		Look.wrapped(str(host.data["title"]).to_upper(), 38, Look.TITLE),
		Look.label("CASE %s" % host.data["number"], 15), Look.line(),
	], 10)
	for words: String in host.data["report"]:
		page.add_child(host.linked(words, 18))
	var from: Dictionary = host.opening()["report"]
	add_child(Look.place(Look.balloon(from["says"], 256, Vector2(0, 1), 17), 30, 172))
	add_child(Look.place(Look.portrait(from["lieutenant"], "calm", from["name"], Vector2(220, 300)), 48, 330))
	add_child(Look.place(Look.box(Look.scroll(page), Look.PAPER, 22, 8), 330, 92, 620, 590))


func _roll_call() -> void:
	host.signs(self, "Send them out" if _pair.size() == 2 else "", func() -> void: host.send_out(_pair), "next")
	add_child(Look.place(Look.box(Look.wrapped("CHOOSE TWO DETECTIVES. THEY'LL WORK THE WHOLE CASE TOGETHER." if _pair.size() < 2 else "%s AND %s." % _pair.map(func(id: String) -> String: return _all()[id]["name"].to_upper()), 24 / Look.text_scale, Look.TITLE), Look.PAPER, 12), 16, 146, 1248, 50))
	var index := 0
	for id: String in _all():
		var info: Dictionary = _all()[id]
		var skill: Dictionary = host._rules()["abilities"][info["ability"]]
		var words := Look.column([Look.wrapped(info["name"].to_upper(), 27, Look.TITLE), Look.wrapped(info["profile"], 14), Look.line(),
			Look.wrapped("%s. %s" % [skill["name"], skill["text"]], 13)], 6)
		var card := Look.card(Look.row([Look.portrait(id, "calm", info["name"], Vector2(140, 206)), words], 14), _pick.bind(id), Look.TEAL if id in _pair else Look.PAPER, 14)
		card.accessibility_name = info["name"]
		add_child(Look.place(card, 16 + (index % 2) * 630, 210 + (index / 2) * 252, 618, 240))
		if index == 0 and _pair.is_empty():
			Look.focus(card)
		index += 1


func _all() -> Dictionary:
	return host._rules()["detectives"]


func _pick(id: String) -> void:
	if id in _pair:
		_pair.erase(id)
	else:
		if _pair.size() == 2:
			_pair.pop_back()
		_pair.append(id)
	_build()
