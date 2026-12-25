extends "res://ui/inquiry/entries.gd"
## The same summaries and links as the Blue Marlin screens, for the investigation test.

const SECTION := {"record": "evidence", "personal": "statement"}  # kinds that share a section


func trial() -> RefCounted:
	return null


## At the scene this includes what has been looked at and not marked.
func file() -> Array:
	return game.topics()


func card(id: String) -> Dictionary:
	return game.card(id)


func at_lab(id: String) -> bool:
	return game.is_item(id) and game.released and not game.results.has(id)


func number(id: String) -> int:
	return game.number(id)


func summary(id: String) -> Dictionary:
	if id.begins_with("term:"):
		var term: Array = game.rules["terms"][id.trim_prefix("term:")]
		return {"kind": "", "title": term[0], "text": term[1], "rows": []}
	if game.data["places"].has(id):
		var place: Dictionary = game.data["places"][id]
		return {"kind": "place", "title": place["name"], "text": place["text"], "rows": []}
	if game.rules["detectives"].has(id):
		var info: Dictionary = game.detective(id)
		var ability: Dictionary = game.rules["abilities"][info["ability"]]
		return {"kind": "person", "title": info["name"], "text": info["profile"], "rows": ["%s: %s" % [ability["name"], ability["text"]]]}
	var info := card(id)
	var rows := []
	var ids := []
	match info["kind"]:
		"person":
			ids = said_by(id)
		"statement":
			rows.append("Said by %s." % card(info["by"])["title"])
			if id in game.people.get(info["by"], {}).get("broken", []):
				rows.append("%s has taken this back." % card(info["by"])["title"])
		"evidence":
			if at_lab(id):
				rows.append("The lab has it.")
	return {"kind": SECTION.get(info["kind"], info["kind"]), "title": info["title"], "text": game.text_of(id), "rows": rows, "ids": ids}


func of_kind(kind: String) -> Array:
	if kind == "place":
		return game.places.duplicate()
	var ids := file().filter(func(id: String) -> bool: return SECTION.get(card(id)["kind"], card(id)["kind"]) == kind)
	if kind != "topic":
		ids.reverse()
	return ids


func _refresh() -> void:
	var size: int = file().size() + game.places.size()
	if size == _size:
		return
	_size = size
	_targets = {}
	for term: String in game.rules["terms"]:
		_targets[term] = "term:" + term
	for id: String in file():
		if card(id)["kind"] == "person":
			_targets[card(id)["title"].to_lower()] = id
	for id: String in game.places:
		_targets[game.data["places"][id]["name"].to_lower()] = id
	var phrases := _targets.keys()
	phrases.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
	_links = RegEx.create_from_string("(?i)\\b(%s)\\b" % "|".join(phrases.map(func(p: String) -> String: return p.replace(".", "\\."))))
