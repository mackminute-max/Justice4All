extends RefCounted
## The short notes that explain a screen or a mechanic the first time the player meets it, and that the pause menu keeps under Help.
## They say how something works and what it costs. They never say what matters in a case.
##
## What the player has seen and bookmarked belongs to the player and not to a case, so it's kept with the options.

const Catalog := preload("res://src/io/catalog.gd")
const Options := preload("res://ui/look/options.gd")

const PATH := "res://data/tutorials.json"
const WORDS := ["res://data/investigation/rules.json", "res://data/prosecution/rules.json"]
const GLOSSARY := "Words"

static var on := true  # whether they pop up
static var seen: Array = []
static var bookmarks: Array = []
static var _all: Array = []


static func restore() -> void:
	on = Options.read("tutorials", "on", true)
	seen = Options.read("tutorials", "seen", [])
	bookmarks = Options.read("tutorials", "bookmarks", [])
	# A script that's driving the game presses buttons, and turns these on itself if it wants them.
	if Engine.get_main_loop().get_script() != null:
		on = false


static func _keep() -> void:
	Options.keep("tutorials", {"on": on, "seen": seen, "bookmarks": bookmarks})


## Every article, with the terms the game explains at the end: {id, group, icon, title, lines, cost, more, index}.
static func all() -> Array:
	if _all.is_empty():
		_all = Catalog.load_json(PATH)["tutorials"].duplicate()
		var terms := {}
		for path: String in WORDS:
			for entry: Array in Catalog.load_json(path)["terms"].values():
				terms[entry[0]] = entry[1]
		var names := terms.keys()
		names.sort()
		for name_: String in names:
			_all.append({"id": "word:" + name_, "group": GLOSSARY, "icon": "paper", "title": name_, "lines": [terms[name_]], "index": []})
	return _all


static func groups() -> Array:
	return Catalog.load_json(PATH)["groups"] + [GLOSSARY]


static func article(id: String) -> Dictionary:
	for one: Dictionary in all():
		if one["id"] == id:
			return one
	return {}


## The first of these the player hasn't seen, or nothing.
static func next(ids: Array) -> String:
	if on:
		for id: String in ids:
			if id not in seen:
				return id
	return ""


static func mark_seen(id: String) -> void:
	if id not in seen:
		seen.append(id)
		_keep()


static func turn(to: bool) -> void:
	on = to
	_keep()


static func forget() -> void:
	seen = []
	on = true
	_keep()


static func bookmark(id: String, to: bool) -> void:
	bookmarks.erase(id)
	if to:
		bookmarks.append(id)
	_keep()


## [[entry, article id]] in the order of the alphabet.
static func index() -> Array:
	var out := {}
	for one: Dictionary in all():
		for words: String in [one["title"]] + one.get("index", []):
			# The same word can lead to more than one place.
			out["%s|%s" % [words, one["id"]]] = [words, one["id"]]
	var rows := out.values()
	var times := {}
	for row: Array in rows:
		times[row[0]] = times.get(row[0], 0) + 1
	for row: Array in rows:
		if times[row[0]] > 1:
			row[0] = "%s: %s" % [row[0], article(row[1])["title"] if article(row[1])["group"] != GLOSSARY else "what it means"]
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0].naturalnocasecmp_to(b[0]) < 0)
	return rows


## Articles that have every word somewhere. The ones with it in their name or the index come first.
static func search(text: String) -> Array:
	var wanted := text.to_lower().strip_edges().split(" ", false)
	var found := []
	for one: Dictionary in all():
		var names: String = " ".join([one["title"]] + one.get("index", [])).to_lower()
		var body: String = names + " " + " ".join(one["lines"] + [one.get("cost", "")] + one.get("more", [])).to_lower()
		var hit := Array(wanted).all(func(word: String) -> bool: return body.contains(word))
		if hit:
			found.append([Array(wanted).filter(func(word: String) -> bool: return not names.contains(word)).size() + (0.0 if one["title"].to_lower().contains(text.to_lower().strip_edges()) else 0.5), found.size(), one])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or a[0] == b[0] and a[1] < b[1])
	return found.map(func(row: Array) -> Dictionary: return row[2])
