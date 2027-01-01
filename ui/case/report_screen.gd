extends Control
## The report Lieutenant Park hands over, and the two detectives who take it. They stay partners for the whole case.

const Look := preload("res://ui/look/look.gd")

var host: Control


func _init(on: Control) -> void:
	host = on


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var from: Dictionary = host.opening()["report"]
	var two: Array = host.taking_it()
	add_child(Look.backdrop("res://art/rooms/district_night.png", "The squad room"))
	add_child(Look.title_card("The District", "Robbery Division", str(host.data["times"][0]).replace(", ", " / ")))
	host.signs(self, "Send them out", func() -> void: host.send_out(two), "next")
	var page := Look.column([
		Look.label("METRO-DADE POLICE / ROBBERY DIVISION", 13), Look.line(),
		Look.wrapped(str(host.data["title"]).to_upper(), 38, Look.TITLE),
		Look.label("CASE %s" % host.data["number"], 15), Look.line(),
	], 10)
	for words: String in host.data["report"]:
		page.add_child(host.linked(words, 18))
	page.add_child(Look.line())
	for id: String in two:
		var info: Dictionary = host._rules()["detectives"][id]
		var skill: Dictionary = host._rules()["abilities"][info["ability"]]
		page.add_child(Look.row([Look.portrait(id, "calm", info["name"], Vector2(76, 100)),
			Look.column([Look.wrapped(info["name"].to_upper(), 27, Look.TITLE), Look.wrapped(info["profile"], 14), Look.wrapped("%s. %s" % [skill["name"], skill["text"]], 13)], 5)], 14))
	add_child(Look.place(Look.balloon(host.with_names(from["says"], two), 256, Vector2(0, 1)), 30, 172))
	add_child(Look.place(Look.portrait(from["lieutenant"], "calm", from["name"], Vector2(220, 300)), 48, 330))
	add_child(Look.place(Look.box(Look.scroll(page), Look.PAPER, 22, 8), 330, 92, 680, 612))


## What's here that may be new to the player. See tutorials.gd.
func lessons() -> Array:
	return ["basics", "detectives"]
