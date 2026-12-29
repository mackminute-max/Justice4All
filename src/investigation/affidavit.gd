extends RefCounted
## Turns a board into an affidavit for a search warrant, and decides what a judge makes of it. Also decides whether an arrest had probable cause.
## The decision depends on what the evidence supports, never on how many strings there are or on who did it.


## One line for each string. Statements the player doubts start left out.
static func draft(game: RefCounted, index: int) -> Dictionary:
	var board: Dictionary = game.boards[index]
	var lines := []
	for entry: Dictionary in board["pins"]:
		lines.append({"card": entry["card"], "to": entry["to"], "rel": entry["rel"], "in": game.stances.get(entry["card"], "") not in ["doubted", "contradicted"]})
	return {"board": index, "subject": board["subject"], "lines": lines, "wants": {}}


## The sentence a line adds. A doubted statement is worded as a claim.
static func sentence(game: RefCounted, subject: String, line: Dictionary) -> String:
	var info: Dictionary = game.card(line["card"])
	var words: String = game.text_of(line["card"])
	match info["kind"]:
		"statement":
			var verb := "claims" if game.stances.get(line["card"], "") in ["doubted", "contradicted"] else "states"
			words = "%s %s: \"%s\"" % [game.card(info["by"])["title"], verb, info["text"]]
		"person":
			words = info["title"] + "."
		"evidence":
			words = "%s. %s" % [info["title"], words]
			if game.is_item(line["card"]) and line["card"] in game.waiting_at_lab():
				words += " The lab has not reported on it."
	var to: String = line["to"]
	var who := name_of(game, subject)
	if to == "subject":
		to = subject
	elif game.data["places"].has(to):
		to = game.data["places"][to]["name"]
	elif game.card(to)["kind"] == "person":
		who = game.card(to)["title"]
	else:
		to = game.card(to)["title"] + "."
	return game.rules["sentences"][line["rel"]].format({"it": words, "who": who, "to": to})


static func name_of(game: RefCounted, subject: String) -> String:
	return "John Doe" if subject == "" else game.card(subject)["title"]


## {approved, words, wants, struck, overstated}. The judge first decides whether there's a reason to open the door at all, and then goes down the list.
static func judge(game: RefCounted, draft_: Dictionary, place: String) -> Dictionary:
	var words: Dictionary = game.rules["decisions"]
	var subject: String = draft_["subject"]
	var weighed := weigh(game, draft_)
	var out := {"approved": false, "words": [], "wants": [], "struck": [], "overstated": weighed["overstated"]}
	var who := name_of(game, subject)
	var fill := func(key: String, thing := "") -> String:
		return words[key].format({"who": who, "place": game.data["places"].get(place, {}).get("name", ""), "thing": thing})
	var strings: Array = draft_["lines"].filter(func(line: Dictionary) -> bool: return line["in"] and line["to"] == place and line["rel"] == "location")
	var tied: bool = strings.any(func(line: Dictionary) -> bool: return leads_to(game, line["card"], place))
	if strings.is_empty():
		out["words"].append(fill.call("no_place"))
	elif not tied or game.data["place_of"][place] != subject:
		out["words"].append(fill.call("bad_place"))
	elif weighed["tie"] < game.rules["search"]["tie"]:
		out["words"].append(fill.call("no_tie_search"))
	elif weighed["total"] < game.rules["search"]["needs"]:
		out["words"].append(fill.call("thin_search"))
	else:
		for thing: String in draft_["wants"]:
			out["wants" if backs(game, draft_, thing) else "struck"].append(thing)
		out["approved"] = not out["wants"].is_empty()
		out["words"].append(fill.call("search" if out["struck"].is_empty() else "search_some" if out["approved"] else "no_wants"))
		if out["approved"]:
			for thing: String in out["struck"]:
				out["words"].append(fill.call("struck", game.data["wants"][thing]["name"].to_lower()))
			return out
	for line: Dictionary in weighed["overstated"]:
		out["words"].append(words["pending" if line["pending"] else "unsupported"].format({"title": game.card(line["card"])["title"], "relation": game.rules["relations"][line["rel"]]["name"]}))
		break
	if not weighed["away"].is_empty():
		out["words"].append(words["away"].format({"title": game.card(weighed["away"][0])["title"]}))
	return out


## Whether the card the player pointed to is a reason to look for this, and is sworn to in the affidavit.
static func backs(game: RefCounted, draft_: Dictionary, thing: String) -> bool:
	var id: String = draft_["wants"][thing]
	return id in game.data["wants"][thing]["backs"] and draft_["lines"].any(func(line: Dictionary) -> bool: return line["card"] == id and line["in"])


## "strong", "enough", or nothing if an arrest wouldn't stand. It rests on everything the detectives know, whatever is on the board.
static func probable_cause(game: RefCounted, person: String) -> String:
	var lines := []
	for entry: Dictionary in game.data["support"].get(person, []):
		if entry["card"] in game.case_file:
			for rel: String in entry["rel"]:
				if rel != "exculpatory":
					lines.append({"card": entry["card"], "to": "subject", "rel": rel, "in": true})
	# Two things that only mean something together count if somebody has put them together.
	for board: Dictionary in game.boards:
		if board["subject"] == person:
			for entry: Dictionary in board["pins"]:
				if entry["to"] != "subject" and entry["rel"] != "location":
					lines.append({"card": entry["card"], "to": entry["to"], "rel": entry["rel"], "in": true})
	var known := {"subject": person, "lines": lines}
	var weighed := weigh(game, known)
	var needs: Dictionary = game.rules["arrest"]
	if weighed["total"] < needs["needs"] or weighed["tie"] < needs["tie"]:
		return ""
	return "strong" if weighed["total"] - omitted(game, known) >= needs["strong"] else "enough"


## Adds up what the included lines support. Several lines about the same fact count once, at the best of them.
static func weigh(game: RefCounted, draft_: Dictionary) -> Dictionary:
	var subject: String = draft_["subject"]
	var best := {}  # fact -> {value, tie}
	var overstated := []
	var away := []
	var count := 0
	for line: Dictionary in draft_["lines"]:
		if not line["in"] or line["rel"] == "location":
			continue
		var worth := _worth(game, subject, line)
		if worth["value"] == null:
			if worth["checked"]:
				overstated.append({"card": line["card"], "to": line["to"], "rel": line["rel"], "pending": worth["pending"]})
			continue
		count += 1
		if worth["value"] < 0:
			away.append(line["card"])
		var tie: bool = line["rel"] in game.rules["tie_relations"] and worth["value"] > 0
		var old: Dictionary = best.get(worth["fact"], {"value": 0, "tie": 0})
		if absi(worth["value"]) > absi(old["value"]):
			old["value"] = worth["value"]
		if tie:
			old["tie"] = maxi(old["tie"], worth["value"])
		best[worth["fact"]] = old
	var total := 0
	var tied := 0
	for fact: String in best:
		total += best[fact]["value"]
		tied += best[fact]["tie"]
	return {"total": total, "tie": tied, "overstated": overstated, "away": away, "count": count}


## {value, fact, checked, pending}. The value is null when the evidence doesn't say what the string claims.
static func _worth(game: RefCounted, subject: String, line: Dictionary) -> Dictionary:
	var none := {"value": null, "fact": "", "checked": true, "pending": false}
	if line["to"] == "subject":
		for entry: Dictionary in game.data["support"].get(subject, []):
			if entry["card"] != line["card"] or line["rel"] not in entry["rel"]:
				continue
			if entry.has("needs") and not entry["needs"].any(func(id: String) -> bool: return id in game.case_file):
				return none
			var solid: bool = not game.is_item(line["card"]) or game.results.has(line["card"]) or line["rel"] == "exculpatory" and game.cleared(line["card"], subject)
			if not entry.has("seen") and not solid:
				none["pending"] = true
				return none
			var value: int = entry.get("lab", entry.get("seen", 0)) if solid else entry["seen"]
			for id: String in entry.get("undercut", {}):
				if id in game.case_file:
					value -= int(entry["undercut"][id])
			return {"value": -value if line["rel"] == "exculpatory" else value, "fact": entry.get("same", entry["card"]), "checked": true, "pending": false}
		# Knowing somebody, or having been there, is harmless to say, and John Doe can't be checked against anything.
		none["checked"] = line["rel"] not in ["history", "witnessed"] and subject != ""
		none["pending"] = game.is_item(line["card"]) and not game.results.has(line["card"])
		return none
	for pair: Dictionary in game.data["pairs"]:
		if line["card"] in pair["cards"] and line["to"] in pair["cards"] and line["rel"] == pair["rel"] and pair["for"] == subject:
			return {"value": pair["value"], "fact": pair.get("same", "+".join(pair["cards"])), "checked": true, "pending": false}
	none["checked"] = false
	return none


## Whether a card gives a reason to look in a place.
static func leads_to(game: RefCounted, id: String, place: String) -> bool:
	return game.data["nexus"].get(place, []).any(func(entry: Dictionary) -> bool:
		return entry["card"] == id and (not entry.get("lab", false) or game.results.has(id)))


## How much the left out things weigh, counted the way the lines are.
static func omitted(game: RefCounted, draft_: Dictionary) -> int:
	var lines := left_out(game, draft_).map(func(id: String) -> Dictionary: return {"card": id, "to": "subject", "rel": "exculpatory", "in": true})
	return -int(weigh(game, {"subject": draft_["subject"], "lines": lines})["total"])


## Things in the Case File that point away from the subject, and that the affidavit doesn't mention.
static func left_out(game: RefCounted, draft_: Dictionary) -> Array:
	var said: Array = draft_["lines"].filter(func(line: Dictionary) -> bool: return line["in"] and line["rel"] == "exculpatory").map(func(line: Dictionary) -> String: return line["card"])
	return game.data["support"].get(draft_["subject"], []).filter(func(entry: Dictionary) -> bool:
		return "exculpatory" in entry["rel"] and entry["card"] in game.case_file and entry["card"] not in said \
			and (entry.get("seen", 0) > 0 or game.results.has(entry["card"]) or game.is_item(entry["card"]) and game.cleared(entry["card"], draft_["subject"]))).map(func(entry: Dictionary) -> String: return entry["card"])
