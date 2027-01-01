extends RefCounted
## The county crime lab. The player ticks the tests on a request form, and each section works through its own pile.
## The lab says only what a test can show. A print is compared with somebody once their fingerprints are on file, and never before.


static func sections(game: RefCounted) -> Array:
	return game.rules["lab"]["sections"]


static func section_of(game: RefCounted, test: String) -> Dictionary:
	for section: Dictionary in sections(game):
		if section["tests"].has(test):
			return section
	return {}


static func info(game: RefCounted, test: String) -> Dictionary:
	return section_of(game, test)["tests"][test]


## What can be sent, or laid beside something that was sent: whatever Forensics collected, and whatever a warrant turned up.
static func collected(game: RefCounted) -> Array:
	return game.case_file.filter(func(id: String) -> bool: return game.marked.has(id))


## Why a test can't be asked for now, or nothing.
static func problem(game: RefCounted, item: String, test: String, with := "") -> String:
	if section_of(game, test).is_empty():
		return "the lab doesn't do that"
	if info(game, test).get("with", false):
		if with == "" or with == item or with not in collected(game):
			return "choose something to compare it with"
	elif with != "":
		return "that test looks at one thing"
	for entry: Dictionary in game.lab.filter(func(e: Dictionary) -> bool: return e["item"] == item) + game.reports.get(item, []):
		if entry.get("test", "") == test and entry.get("with", "") == with:
			return "they've already been asked"
	return ""


## Sends one form. The tests on it are done one after another, in the order they were ticked.
static func request(game: RefCounted, item: String, tests: Array) -> String:
	if game.phase != "desk" or game.blocks_left() <= 0:
		return "fill in the form at the detectives' desk"
	if not game.marked.has(item) or not game.is_item(item):
		return "Forensics never collected that"
	if tests.is_empty():
		return "tick a test first"
	for i in tests.size():
		var why := problem(game, item, tests[i]["test"], tests[i].get("with", ""))
		if why != "":
			return why
		for j in i:
			if tests[j]["test"] == tests[i]["test"] and tests[j].get("with", "") == tests[i].get("with", ""):
				return "that's on the form twice"
	var free: int = game.block
	for entry: Dictionary in game.lab:
		if entry["item"] == item:
			free = maxi(free, entry["due"])
	for wanted: Dictionary in tests:
		var section := section_of(game, wanted["test"])
		var due: int = maxi(free, game.Events.due(game, maxi(free, game.block) + int(section["wait"]) + waiting_in(game, section["id"]) / int(section["load"]), "lab", section["id"]))
		# Whatever isn't back by the last evening comes too late, unless a favor moves it up or an arrest gives the lab more time.
		free = due
		game.lab.append({"item": item, "test": wanted["test"], "with": wanted.get("with", ""), "due": free, "late": game.too_late(due)})
	return ""


static func waiting_in(game: RefCounted, section: String) -> int:
	return game.lab.filter(func(entry: Dictionary) -> bool: return entry.has("test") and section_of(game, entry["test"])["id"] == section).size()


## How a section answers the phone, or what is holding it up. Never a date.
static func mood(game: RefCounted, section: Dictionary) -> String:
	var event: Dictionary = game.Events.at(game, "lab", section["id"])
	if not event.is_empty():
		return event["sign"]
	var pile := waiting_in(game, section["id"]) / int(section["load"]) + int(section["wait"]) - 1
	return game.rules["lab"]["moods"][mini(pile, 2)]


# --- What comes back ---


## The words of one finished test.
static func finding(game: RefCounted, item: String, test: String, with: String) -> Dictionary:
	for old: Dictionary in game.reports.get(item, []):
		if test in info(game, old["test"]).get("spoils", []):
			return {"text": info(game, old["test"])["spoiled"]}
	if with != "":
		for pair: Dictionary in game.data["compares"]:
			if pair["test"] == test and item in pair["cards"] and with in pair["cards"]:
				return pair
	var written: Dictionary = game.data["items"][item].get("tests", {}).get(test, {})
	return written if not written.is_empty() else {"text": info(game, test)["none"]}


static func deliver(game: RefCounted) -> void:
	var back := {}
	for entry: Dictionary in game.lab.duplicate():
		if entry["due"] > game.block or entry.get("late", false):
			continue
		game.lab.erase(entry)
		var item: String = entry["item"]
		var found := finding(game, item, entry["test"], entry["with"])
		game.reports[item] = game.reports.get(item, []) + [{"test": entry["test"], "with": entry["with"], "block": game.block, "text": found["text"]}]
		if found.has("prints"):
			game.lifts[item] = found["prints"]
		if found.get("solid", false):
			game.results[item] = game.block
		back[item] = back.get(item, []) + ["%s: %s" % [info(game, entry["test"])["name"], found["text"]]]
	var fresh := _compare(game)
	for item: String in back:
		var words: Array = back[item]
		if fresh.has(item):
			words.append(whose(game, item))
			fresh.erase(item)
		elif game.lifts.has(item) and words.any(func(text: String) -> bool: return game.lifts[item].size() > 0 and "print" in text.to_lower()):
			words.append(whose(game, item))
		game.news.append({"title": "Forensics: %s" % game.card(item)["title"], "text": "\n".join(words), "gives": [item]})
	for item: String in fresh:
		game.news.append({"title": "Fingerprints: %s" % game.card(item)["title"], "text": whose(game, item), "gives": [item]})
	for person: String in game.cards:
		var card: Dictionary = game.cards[person]
		if card["due"] == game.block and not game.lifts.is_empty() and not game.matches.values().any(func(found: Dictionary) -> bool: return found.has(person)):
			game.news.append({"title": "Fingerprints: %s" % game.card(person)["title"], "text": "None of the prints the lab has so far belong to %s." % game.card(person)["title"], "gives": []})


## Lays every print the lab has beside every set of fingerprints on file. Returns the items with a new match.
static func _compare(game: RefCounted) -> Dictionary:
	var fresh := {}
	for item: String in game.lifts:
		for person: String in game.cards:
			if game.cards[person]["due"] <= game.block and person in game.lifts[item] and not game.matches.get(item, {}).has(person):
				game.matches[item] = game.matches.get(item, {}).merged({person: game.block})
				fresh[item] = true
				if game.data["items"][item].get("points_to", "") == person:
					game.results[item] = game.block
	return fresh


## Whose prints are on something, as far as anybody can say.
static func whose(game: RefCounted, item: String) -> String:
	var known: Dictionary = game.matches.get(item, {})
	var words := []
	for person: String in known:
		words.append("%s's prints are on it." % game.card(person)["title"])
	if known.size() < game.lifts[item].size():
		var others: Array = game.cards.keys().filter(func(person: String) -> bool: return cleared(game, item, person)).map(func(person: String) -> String: return "%s's" % game.card(person)["title"])
		words.append("The rest are nobody's on file." if not known.is_empty() else "They aren't %s." % " or ".join(others) if not others.is_empty() else "There's nobody on file to compare them with yet.")
	return " ".join(words)


## The lab has a print from this thing and a set from this person, and they don't match.
static func cleared(game: RefCounted, item: String, person: String) -> bool:
	return not game.lifts.get(item, []).is_empty() and person not in game.lifts[item] and game.cards.has(person) and game.cards[person]["due"] <= game.block


## Everything the lab has said about one thing. "all" adds what it's still working on, for after an arrest.
static func text(game: RefCounted, item: String, all := false) -> String:
	var words: Array = game.reports.get(item, []).map(func(report: Dictionary) -> String: return report["text"])
	if all:
		for entry: Dictionary in game.lab:
			if entry["item"] == item:
				words.append(finding(game, item, entry["test"], entry["with"])["text"] if entry.has("test") else game.data["items"][item]["lab"])
	if not game.lifts.get(item, []).is_empty():
		words.append(whose(game, item))
	return " ".join(words)


## Whether what the lab still has will settle this thing once it's done. Used after an arrest, when nobody is counting half days any more.
static func will_finish(game: RefCounted, item: String) -> bool:
	for entry: Dictionary in game.lab:
		if entry["item"] != item:
			continue
		if not entry.has("test"):
			return true
		var found := finding(game, item, entry["test"], entry["with"])
		if found.get("solid", false) or game.data["items"][item].get("points_to", "?") in found.get("prints", []) and game.cards.has(game.data["items"][item]["points_to"]):
			return true
	return false


## Somebody's fingerprints go on file. Nothing is compared before the next half day.
static func take(game: RefCounted, person: String, how: String, due: int) -> void:
	if not game.cards.has(person):
		game.cards[person] = {"how": how, "due": due}
