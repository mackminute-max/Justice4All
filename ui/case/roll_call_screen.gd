extends Control
## The sheet Lieutenant Park reads out at the start of a shift: who is on duty, and what the District should know.

const Look := preload("res://ui/look/look.gd")

var host: Control
var _sheet: Dictionary
var _next: Callable


func _init(on: Control, sheet: Dictionary, next: Callable) -> void:
	host = on
	_sheet = sheet
	_next = next


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	add_child(Look.backdrop("res://art/rooms/district_day.png", "The squad room"))
	add_child(Look.title_card("Roll Call", _sheet["station"], "Thursday / First Half"))
	host.signs(self, "Dismissed", _next, "next")
	add_child(Look.place(Look.portrait(_sheet["lieutenant"], "calm", _sheet["name"], Vector2(220, 300)), 34, 330))
	add_child(Look.place(Look.balloon(_sheet["says"], 256, Vector2(0, 1)), 16, 172))
	var page := Look.column([
		Look.label("METRO-DADE POLICE / %s" % str(_sheet["station"]).to_upper(), 13), Look.line(),
		Look.wrapped(str(_sheet["date"]).to_upper(), 34, Look.TITLE),
		Look.label(_sheet["by"], 15), Look.line(),
		Look.title("On duty", 21),
	], 9)
	var people: Dictionary = host._rules()["detectives"]
	var row := Look.row([], 12)
	for id: String in _sheet["on_duty"]:
		var info: Dictionary = people[id]
		var one := Look.card(Look.column([Look.portrait(id, "calm", info["name"], Vector2(148, 176)), Look.wrapped(info["name"], 14)], 6), host.note.bind(info["name"], info["profile"]), Look.PAPER, 9)
		one.accessibility_name = info["name"]
		one.custom_minimum_size.x = 170
		row.add_child(one)
	page.add_child(row)
	# Somebody has been up all night.
	var remark: Dictionary = _sheet["remark"]
	for piece: Control in Look.Speech.voice(remark["who"], remark["words"], 520, 200):
		page.add_child(piece)
	page.add_child(Look.title("Read out", 21))
	for words: String in _sheet["notes"]:
		page.add_child(Look.wrapped("- " + words, 15))
	add_child(Look.place(Look.box(Look.scroll(page), Look.PAPER, 20, 8), 330, 84, 790, 616))
	Look.focus(row.get_child(0))
