extends RefCounted
## What the six jurors make of it. They weigh two stories, part by part, and know only what was said in the courtroom.
## Everything here reads the trial and changes nothing, so asking twice gives the same answer.

var game: RefCounted


func _init(trial: RefCounted) -> void:
	game = trial


## How much one thing the jury heard is worth. An answer that came out badly, or late in a long day, is worth less.
func worth(id: String, base: int) -> int:
	var heard: Dictionary = game.heard[id]
	if base <= 0 or heard.get("shaken", false) and not heard.get("pinned", false) or heard.get("limited", false):
		return 0
	var value := base
	if heard.get("loose", false) and not heard.get("pinned", false):
		value -= 1
	if heard.get("pinned", false):
		value += 1
	if heard.get("tired", false):
		value /= 2
	return maxi(1, value)


## {fact: {part, value, cards}} for one side. Several things about the same fact count once, at the best of them.
func facts(against: bool) -> Dictionary:
	var found := {}
	for entry: Dictionary in game.data["support"][game.defendant]:
		var id: String = entry["card"]
		if not game.heard.has(id) or ("exculpatory" in entry["rel"]) == against:
			continue
		if entry.has("needs") and not entry["needs"].any(func(need: String) -> bool: return game.heard.has(need)):
			continue
		var base: int = entry.get("lab", entry.get("seen", 0)) if game.heard[id].get("lab", false) else entry.get("seen", 0)
		for other: String in entry.get("undercut", {}):
			if game.heard.has(other):
				base -= int(entry["undercut"][other])
		var value := worth(id, base)
		if value > 0:
			_keep(found, entry.get("same", id), game.part_of(id), value, id)
	if against:
		for id: String in game.broken:
			_keep(found, "broken:" + id, game.claim(id)["part"], 2 if game.broken[id] == game.defendant else 1, id)
		return found
	for id: String in game.standing:
		if game.broken.has(id):
			continue
		var value: int = int(game.claim(id)["worth"]) + int(game.standing[id].get("firm", 0)) - (1 if game.standing[id].get("weak", false) else 0)
		if game.standing[id].get("answered", false):
			value /= 2
		if value > 0:
			_keep(found, game.claim(id).get("like", id), game.claim(id)["part"], value, id)
	return found


func _keep(found: Dictionary, fact: String, part: String, value: int, id: String) -> void:
	var entry: Dictionary = found.get_or_add(fact, {"part": part, "value": 0, "cards": []})
	entry["value"] = maxi(entry["value"], value)
	entry["cards"].append(id)


## How well each part of a side's story is told. The best thing counts in full and the rest count for half.
func story(against: bool) -> Dictionary:
	var lists := {}
	for part: String in game.rules["order"]:
		lists[part] = []
	for fact: Dictionary in facts(against).values():
		lists[fact["part"]].append(fact["value"])
	var told := {}
	for part: String in lists:
		var values: Array = lists[part]
		values.sort()
		var total: int = values.pop_back() if not values.is_empty() else 0
		for value: int in values:
			total += value / 2
		told[part] = mini(total, game.rules["cap"])
		if against and total > 0 and part in game.argued_well:
			told[part] += 2
	return told


## Proof that ties the defendant to it, for the judge. It takes no account of whether anyone believes it.
func tie() -> int:
	var most := 0
	for entry: Dictionary in game.data["support"][game.defendant]:
		if game.heard.has(entry["card"]) and "exculpatory" not in entry["rel"] and entry["rel"].any(func(rel: String) -> bool: return rel in game.rules["tie_relations"]):
			if entry.has("needs") and not entry["needs"].any(func(need: String) -> bool: return game.heard.has(need)):
				continue
			most = maxi(most, entry.get("lab", entry.get("seen", 0)) if game.heard[entry["card"]].get("lab", false) else entry.get("seen", 0))
	return most


func answered(doubt: String) -> bool:
	match doubt:
		"tested":
			return game.heard.keys().any(func(id: String) -> bool: return game.is_item(id) and game.heard[id].get("lab", false) and worth(id, 1) > 0)
		"police":
			return game.called.any(game.is_detective) and game.marks_left().is_empty()
	return game.court["doubts"][doubt][game.defendant].any(func(id: String) -> bool: return game.heard.has(id) and worth(id, 2) > 0)


## Above zero, this juror would convict.
func lean(info: Dictionary, ours: Dictionary, theirs: Dictionary) -> int:
	var total: int = -int(game.rules["bar"]) + 2 * int(game.trust) - 2 * game.marks_left().size()
	for part: String in game.rules["order"]:
		total += (int(ours[part]) - int(theirs[part])) * (3 if part == info["part"] else 2)
		if ours[part] == 0 and info["gap"] == "against":
			total -= 2
	if not answered(info["doubt"]):
		total -= 2 * int(game.rules["doubt"])
	return total


func leans() -> Dictionary:
	var ours := story(true)
	var theirs := story(false)
	var all := {}
	for info: Dictionary in game.jury:
		all[info["id"]] = lean(info, ours, theirs)
	return all


## Whether the jury believes there was a gun, when that is what the defense disputes.
func gun_proved() -> bool:
	var against := 0
	for id: String in game.standing:
		if game.claim(id).get("gun", false) and not game.broken.has(id):
			against += 1 if game.standing[id].get("answered", false) else 2
	var proof := 0
	for id: String in game.court["parts_of_charge"]["firearm"]:
		if game.heard.has(id):
			proof += worth(id, 2)
	return proof > against


## The first vote, then two rounds of talking. The larger group pulls the smaller one a little each time.
func deliberate() -> Dictionary:
	var now := leans()
	var first := now.duplicate()
	for step in int(game.rules["rounds"]):
		var guilty: int = now.values().filter(func(value: int) -> bool: return value > 0).size()
		for id: String in now:
			now[id] += int(game.rules["sway"]) * (2 * guilty - now.size())
	var last: int = now.values().filter(func(value: int) -> bool: return value > 0).size()
	var outcome := "hung"
	if last == now.size():
		outcome = "guilty"
	elif last == 0:
		outcome = "acquitted"
	if outcome == "guilty" and game.charge == "armed" and not gun_proved():
		outcome = "lesser"
	return {"first": first, "last": now, "outcome": outcome}


## The thing that weighs most with somebody, from one side: {id, value}.
func strongest(against: bool, part := "") -> Array:
	var all: Array = facts(against).values().filter(func(fact: Dictionary) -> bool: return part == "" or fact["part"] == part)
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["value"] > b["value"] or a["value"] == b["value"] and str(a["cards"]) < str(b["cards"]))
	return all.map(func(fact: Dictionary) -> String: return fact["cards"][0])
