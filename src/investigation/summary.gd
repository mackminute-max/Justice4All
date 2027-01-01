extends RefCounted
## What somebody has told the detectives, as one page of plain sentences. It only repeats what they said, and never whether it's true.
##
## data/investigation/<case>_summaries.json has one sentence for each statement, the order a page puts them in, by paragraph,
## and the sentences that are different in another telling of the case. Only the people listed there get a page.

const Catalog := preload("res://src/io/catalog.gd")

static var _files := {}


static func _file(inv: RefCounted) -> Dictionary:
	var id: String = inv.setup["case"]
	if not _files.has(id):
		var path := "res://data/investigation/%s_summaries.json" % id
		_files[id] = Catalog.load_json(path) if FileAccess.file_exists(path) else {"order": {}, "lines": {}, "versions": {}}
	return _files[id]


static func has(inv: RefCounted, person: String) -> bool:
	return _file(inv)["order"].has(person)


static func sentence(inv: RefCounted, statement: String) -> String:
	return _file(inv)["versions"].get(inv.setup.get("version", ""), {}).get(statement, _file(inv)["lines"].get(statement, ""))


## Where this person's interviews stand now. Kept after each page, so the next one starts from there.
static func mark(inv: RefCounted, person: String) -> Dictionary:
	return {"log": inv.people[person]["log"].size(), "broken": inv.people[person]["broken"].size()}


## The whole story, in their newest words and without what they've taken back.
static func whole(inv: RefCounted, person: String) -> Dictionary:
	return since(inv, person, {"log": 0, "broken": 0})


## Only what is new since a mark:
## {paragraphs, changed: [{before, now}], back: [sentence], learned: [id], by: [detective], blocks: [half shift]}
static func since(inv: RefCounted, person: String, from: Dictionary) -> Dictionary:
	var state: Dictionary = inv.people.get(person, {"log": [], "broken": []})
	var fresh := []
	var out := {"paragraphs": [], "changed": [], "back": [], "learned": [], "by": [], "blocks": []}
	for entry: Dictionary in state["log"].slice(int(from["log"])):
		if entry["verb"] == "ask_in":
			continue
		if entry["by"] not in out["by"]:
			out["by"].append(entry["by"])
		if entry["block"] not in out["blocks"]:
			out["blocks"].append(entry["block"])
		if entry["tag"] == "ability":
			continue
		for id: String in entry["gives"]:
			if inv.data["cards"].get(id, {}).get("kind", "") == "statement":
				fresh.append(id)
			elif id not in out["learned"]:
				out["learned"].append(id)
	# What somebody told them in an earlier interview and says differently now is put side by side.
	var changed := []
	for old: String in inv.replaced:
		var now: String = inv.replaced[old]
		if now in fresh and old not in fresh and not inv.replaced.has(now) and sentence(inv, old) != "" and sentence(inv, now) != "":
			out["changed"].append({"before": sentence(inv, old), "now": sentence(inv, now)})
			changed.append(now)
	for old: String in state["broken"].slice(int(from["broken"])):
		if old not in fresh and not inv.replaced.has(old) and sentence(inv, old) != "":
			out["back"].append(sentence(inv, old))
	for part: Array in _file(inv)["order"].get(person, []):
		var said: Array = part.filter(func(id: String) -> bool: return id in fresh and id not in changed and not inv.replaced.has(id) and id not in state["broken"])
		if not said.is_empty():
			out["paragraphs"].append(" ".join(said.map(func(id: String) -> String: return sentence(inv, id))))
	return out


static func is_empty(page: Dictionary) -> bool:
	return page["paragraphs"].is_empty() and page["changed"].is_empty() and page["back"].is_empty()
