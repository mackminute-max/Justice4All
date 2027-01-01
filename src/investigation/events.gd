extends RefCounted
## What else is going on in the county. An outside event slows a desk down for a while, or now and then speeds it up.
## Which ones come, and when, depends only on the game's seed: never on the telling, and never on what anybody did.
## A game is set up with "events" to have them. One without it, like an older save, runs as it always has.

const Catalog := preload("res://src/io/catalog.gd")
const RngStream := preload("res://src/core/rng_stream.gd")
const PATH := "res://data/investigation/events.json"


## [{..., from, until}] in the order they happen. Two never come close together.
static func plan(setup: Dictionary) -> Array:
	if not setup.get("events", false):
		return []
	var data: Dictionary = Catalog.load_json(PATH)
	var dice := RngStream.new(int(setup["seed"]), "events")
	var left: Array = data["events"].duplicate()
	var out := []
	while out.size() < int(data["count"]) and not left.is_empty():
		var event: Dictionary = left.pop_at(dice.below(left.size()))
		var open: Array = range(int(event["blocks"][0]), int(event["blocks"][1]) + 1).filter(func(from: int) -> bool:
			return out.all(func(other: Dictionary) -> bool: return from > other["until"] or other["from"] > from + int(event["lasts"])))
		if not open.is_empty():
			var start: int = open[dice.below(open.size())]
			out.append(event.merged({"from": start, "until": start + int(event["lasts"])}))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["from"] < b["from"])
	return out


## What is holding a desk up now, or nothing. The lab's sections can have their own trouble.
static func at(game: RefCounted, desk: String, section := "") -> Dictionary:
	for event: Dictionary in game.events:
		if event["from"] <= game.block and game.block < event["until"] and _reaches(event, desk, section):
			return event
	return {}


static func _reaches(event: Dictionary, desk: String, section: String) -> bool:
	return event["desk"] == desk and (not event.has("sections") or section in event["sections"])


## When something asked for now comes back, with whatever is going on. Never before the next half shift.
static func due(game: RefCounted, normal: int, desk: String, section := "") -> int:
	return maxi(game.block + 1, normal + int(at(game, desk, section).get("delay", 0)))


## An event that starts now: somebody calls about it, and whatever was already waiting there moves. What a favor has moved up stays put.
static func begin(game: RefCounted) -> void:
	for event: Dictionary in game.events:
		if event["from"] != game.block:
			continue
		game.news.append({"title": event["title"], "text": event["text"], "gives": [], "event": event["id"]})
		for entry: Dictionary in game.lab + game.requests:
			if entry.has("favor") or not _reaches(event, _desk_of(entry), _section_of(game, entry)):
				continue
			entry["due"] = maxi(game.block + 1, int(entry["due"]) + int(event["delay"]))
		# The tests on one thing are still done in the order they were asked for.
		var free := {}
		for entry: Dictionary in game.lab:
			if not entry.has("favor"):
				entry["due"] = maxi(entry["due"], free.get(entry["item"], 0))
			free[entry["item"]] = entry["due"]
			if not entry.has("favor"):
				entry["late"] = game.too_late(entry["due"])
		for entry: Dictionary in game.requests:
			if entry.has("late") and not entry.has("favor"):
				entry["late"] = game.too_late(entry["due"])


static func _desk_of(entry: Dictionary) -> String:
	return "lab" if entry.has("test") else "patrol" if entry.get("desk", "") == "patrol" else "records" if entry.get("card", "") != "" else ""


static func _section_of(game: RefCounted, entry: Dictionary) -> String:
	return game.Forensics.section_of(game, entry["test"])["id"] if entry.has("test") else ""
