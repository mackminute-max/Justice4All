extends Control
## The end of the investigation, in three pages: how it ended, what was left at the scene, and what goes to court with the file.
## It never says if the arrest was right.

const Affidavit := preload("res://src/investigation/affidavit.gd")
const Look := preload("res://ui/look/look.gd")

var host: Control
var inv: RefCounted


func _init(on: Control) -> void:
	host = on
	inv = host.inv


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var who: String = inv.ending["arrested"]
	add_child(Look.backdrop("res://art/rooms/district_night.png", ""))
	var tossed: String = inv.ending.get("thrown_out", "")
	add_child(Look.title_card("Arrested" if who != "" else "Thrown out" if tossed != "" else "Unsolved", "Robbery Division", host.when()))
	if who != "":
		host.signs(self, "To the State", func() -> void: host.to_court.emit(inv), "next")
	else:
		host.signs(self, "Back to the start", host.left.emit, "next")
	var one := _page("%s is under arrest" % host.title_of(who) if who != "" else "No probable cause" if tossed != "" else "Nobody charged", 0)
	if tossed != "":
		_lines(one, ["%s was arrested on %s" % [host.title_of(tossed), inv.ending["when"]], "The judge found no probable cause at the first appearance. The case is lost, whoever did it", "What you knew that day is what counted"])
	elif who == "":
		_lines(one, [inv.data["closed_text"]])
	else:
		_lines(one, ["Arrested on %s%s" % [inv.arrest["when"], ", by the detectives" if inv.arrest["how"] == "go" else ", by patrol, on a bulletin"], "The file goes to the State Attorney's Office, which reviews it and files the charges"])
		var signed: Array = inv.submitted.filter(func(old: Dictionary) -> bool: return old["approved"])
		if not signed.is_empty():
			one.add_child(Look.title("What you swore to", 21))
			for old: Dictionary in signed:
				one.add_child(Look.wrapped("For the search of %s:" % inv.data["places"][old["place"]]["short"], 14))
				_lines(one, old["draft"]["lines"].filter(func(line: Dictionary) -> bool: return line["in"]).map(func(line: Dictionary) -> String: return Affidavit.sentence(inv, old["draft"]["subject"], line)))
		one.add_child(Look.wrapped("Nobody has told you if you're right.", 15))
	var two := _page("Left at the scene", 1)
	two.add_child(Look.wrapped("It's in the photos, for you and for the defense.", 14))
	var photos := HFlowContainer.new()
	photos.add_theme_constant_override("h_separation", 10)
	photos.add_theme_constant_override("v_separation", 8)
	for place: String in [inv.data["scene"]["place"]] + inv.finished:
		photos.add_child(Look.button("Scene photos" if place == inv.data["scene"]["place"] else "Photos of %s" % inv.data["places"][place]["short"], func() -> void: host.open_sheet(host.PhotoSheet.new(host, host.close_sheet, place)), Look.TEAL, 19))
	two.add_child(photos)
	for area: String in inv.data["scene"]["areas"]:
		var left: Array = inv.missed().filter(func(id: String) -> bool: return inv.data["items"][id]["area"] == area)
		if area not in inv.inventoried:
			two.add_child(Look.title(inv.data["scene"]["areas"][area]["name"], 21))
			two.add_child(Look.wrapped("Nobody went in.", 14.5))
		elif not left.is_empty():
			two.add_child(Look.title(inv.data["scene"]["areas"][area]["name"], 21))
			_lines(two, left.map(func(id: String) -> String: return "%s%s" % [host.title_of(id), "" if id in inv.looked else ". Nobody examined it"]))
	var three := _page("What goes with the file", 2)
	_court(three)


func _court(page: VBoxContainer) -> void:
	var court: Dictionary = inv.court
	var statement := func(id: String) -> bool: return inv.card(id)["kind"] == "statement"
	var sworn := {}
	for over: Dictionary in court["overstated"]:
		sworn["%s, as \"%s\"" % [host.title_of(over["card"]), inv.rules["relations"][over["rel"]]["name"].to_lower()]] = true
	var groups := [
		["On the witness list", court["witnesses"].map(host.title_of)],
		["Threats", court["threats"].map(func(t: Dictionary) -> String:
			var got: Array = t["gave"].filter(statement).map(host.title_of)
			return "%s leaned on %s%s" % [host.title_of(t["by"]), host.title_of(t["person"]), "" if got.is_empty() else ", and got: %s" % ", ".join(got)])],
		["Came in to talk, and read no rights", court["voluntary"].map(func(v: Dictionary) -> String: return "%s, %s by %s%s" % [host.title_of(v["person"]), "pressured" if v["how"] == "pressure" else "persuaded", host.title_of(v["by"]), ". Walked out" if v["walked"] else ""])],
		["Bluffs", court["bluffs"].map(func(b: Dictionary) -> String: return "%s to %s: \"%s\" %s" % [host.title_of(b["by"]), host.title_of(b["person"]), str(b["said"]).replace("\"", "'"), "Nobody ever found out if it was true." if b["true"] == null else "It turned out to be true." if b["true"] else "It wasn't true."])],
		["Sworn, and not backed up", sworn.keys()],
		["Taken, and not on the warrant", court["searches"].reduce(func(all: Array, search: Dictionary) -> Array: return all + search.get("outside", []), []).map(host.title_of)],
		["Exculpatory, and left out", court["left_out"].map(host.title_of)],
		["Statements that changed", inv.replaced.keys().map(func(id: String) -> String: return "%s: \"%s\" became \"%s\"" % [host.title_of(inv.card(id)["by"]), inv.card(id)["text"], inv.card(inv.replaced[id])["text"]])],
	]
	for group: Array in groups:
		if not group[1].is_empty():
			page.add_child(Look.title(group[0], 21))
			_lines(page, group[1])
	if page.get_child_count() == 2:
		page.add_child(Look.wrapped("Nothing the defense could use, and nobody to call.", 15))


func _page(title: String, index: int) -> VBoxContainer:
	var page := Look.column([Look.wrapped(title.to_upper(), 30, Look.TITLE), Look.line()], 9)
	add_child(Look.place(Look.box(Look.scroll(page), Look.PAPER, 14), 16 + index * 418, 146, 408, 556))
	return page


func _lines(page: VBoxContainer, texts: Array) -> void:
	for text: String in texts:
		page.add_child(Look.wrapped(text if text.right(1) in [".", "?", "\""] else text + ".", 14.5))
