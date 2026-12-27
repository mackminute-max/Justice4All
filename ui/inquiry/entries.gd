extends RefCounted
## Turns an id into what a summary or a notebook page shows. Works for people, places, evidence, statements,
## subjects, jurors, lawyers, techniques and words of the trade. Only knows what the player knows.

const Signs := preload("res://ui/inquiry/signs.gd")

var game: RefCounted
var _links: RegEx
var _targets := {}  # phrase in lower case -> id
var _size := -1


func _init(inquiry: RefCounted) -> void:
	game = inquiry


func trial() -> RefCounted:
	return game.trial


func file() -> Array:
	return trial().case_file if trial() != null else game.case_file


func card(id: String) -> Dictionary:
	return trial().card(id) if trial() != null else game.card(id)


func number(id: String) -> int:
	return int(game.numbers.get(id, 0))


## {kind, title, text, rows, ids}. Rows are extra lines, and names in them are links. Ids are links to related pages.
func summary(id: String) -> Dictionary:
	if id.begins_with("term:"):
		var term: Array = Signs.TERMS[id.trim_prefix("term:")]
		return {"kind": "", "title": term[0], "text": term[1], "rows": []}
	if id.begins_with("sign:"):
		var kind := id.trim_prefix("sign:")
		return {"kind": kind, "title": Signs.MEANING[kind][1], "text": "", "rows": []}
	if game.data["places"].has(id):
		var place: Dictionary = game.data["places"][id]
		var here: Array = place["people"].filter(func(person: String) -> bool: return person in file())
		return {"kind": "place", "title": place["name"], "text": place["text"] if game.visited.has(id) else "You haven't been there yet.",
			"rows": ["Here: %s." % _titles(here)] if not here.is_empty() else []}
	if game.DETECTIVES.has(id):
		var info: Dictionary = game.DETECTIVES[id]
		var left: Array = game.techniques.get(id, info["techniques"])
		return {"kind": "person", "title": info["name"], "text": info["eye"],
			"rows": left.map(func(t: String) -> String: return "%s: %s" % [game.TECHNIQUES[t]["name"], game.TECHNIQUES[t]["text"]])}
	if trial() != null:
		if trial().data["prosecutors"].has(id):
			var info: Dictionary = trial().data["prosecutors"][id]
			return {"kind": "person", "title": info["name"], "text": "%s: %s" % [info["technique"], info["text"]], "rows": []}
		if not trial().juror(id).is_empty():
			var info: Dictionary = trial().juror(id)
			return {"kind": "person", "title": info["name"], "text": info["job"], "rows": [info["asked"]] if id in trial().asked else []}
		if trial().data["special"].has(id):
			return {"kind": "person", "title": trial().data["special"][id]["title"], "text": trial().data["special"][id]["text"], "rows": []}
		if trial().data["defense_witnesses"].has(id) and not game.data["cards"].has(id):
			return {"kind": "person", "title": trial().witness_title(id), "text": trial().data["defense_witnesses"][id]["look"], "rows": []}
	var info := card(id)
	var rows := []
	match info["kind"]:
		"person":
			if game.people.has(id):
				rows.append(game.data["people"][id]["look"])
		"statement":
			if game.people.has(info["by"]) and id in game.people[info["by"]]["broken"]:
				rows.append("%s has taken this back." % card(info["by"])["title"])
		"evidence":
			if game.found_at.has(id):
				rows.append("Found at: %s." % game.data["places"][game.found_at[id]]["name"])
	return {"kind": info["kind"], "title": info["title"], "text": info["text"], "rows": rows, "ids": said_by(id) if info["kind"] == "person" else []}


## Everything the player knows of one kind, newest first.
func of_kind(kind: String) -> Array:
	if kind == "place":
		return game.places.duplicate()
	var ids := file().filter(func(id: String) -> bool: return card(id)["kind"] == kind)
	ids.reverse()
	return ids


## What a person has told the detectives.
func said_by(person: String) -> Array:
	return file().filter(func(id: String) -> bool: return card(id).get("by", "") == person)


func title(id: String) -> String:
	return summary(id)["title"]


func _titles(ids: Array) -> String:
	return ", ".join(ids.map(func(id: String) -> String: return card(id)["title"]))


## Marks the first mention of each known name, place and trade word as a link. The text is BBCode-safe afterward.
func linked(text: String, skip := "") -> String:
	_refresh()
	var out := ""
	var from := 0
	var done := {skip: true}
	for found: RegExMatch in _links.search_all(text):
		var id: String = _targets[found.get_string().to_lower()]
		if done.has(id):
			continue
		done[id] = true
		out += _plain(text.substr(from, found.get_start() - from)) + "[url=%s]%s[/url]" % [id, _plain(found.get_string())]
		from = found.get_end()
	return out + _plain(text.substr(from))


func _plain(text: String) -> String:
	return text.replace("[", "[lb]")


func _refresh() -> void:
	var size: int = file().size() + game.places.size()
	if size == _size:
		return
	_size = size
	_targets = {}
	for id: String in Signs.TERMS:
		_targets[id] = "term:" + id
	for phrase: String in game.data["terms"]:
		var id: String = game.data["terms"][phrase]
		if id in file() or id in game.places:
			_targets[phrase.to_lower()] = id
	for id: String in file():
		if card(id)["kind"] == "person":
			_targets[card(id)["title"].to_lower()] = id
	for id: String in game.places:
		_targets[game.data["places"][id]["name"].to_lower()] = id
	var phrases := _targets.keys()
	phrases.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
	_links = RegEx.create_from_string("(?i)\\b(%s)\\b" % "|".join(phrases.map(func(p: String) -> String: return p.replace(".", "\\."))))
