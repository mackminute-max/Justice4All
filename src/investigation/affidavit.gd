extends RefCounted
## Turns a board into an affidavit, and decides whether the State Attorney's Office or a judge accepts it.
## The decision depends on what the evidence supports, never on how many strings there are or on who did it.


## One line for each string. Statements the player doubts start left out.
static func draft(game: RefCounted, index: int) -> Dictionary:
	var board: Dictionary = game.boards[index]
	var lines := []
	for entry: Dictionary in board["pins"]:
		lines.append({"card": entry["card"], "to": entry["to"], "rel": entry["rel"], "in": game.stances.get(entry["card"], "") not in ["doubted", "contradicted"]})
	return {"board": index, "subject": board["subject"], "lines": lines}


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


## {approved, words, strength, overstated}
static func judge(game: RefCounted, draft_: Dictionary, kind: String, place: String) -> Dictionary:
	var words: Dictionary = game.rules["decisions"]
	var subject: String = draft_["subject"]
	var weighed := weigh(game, draft_)
	var out := {"approved": false, "words": [], "strength": "", "overstated": weighed["overstated"]}
	var who := name_of(game, subject)
	var fill := func(key: String) -> String:
		return words[key].format({"who": who, "place": game.data["places"].get(place, {}).get("name", "")})
	if kind == "arrest":
		var needs: Dictionary = game.rules["arrest"]
		if subject == "":
			out["words"] = [fill.call("no_name")]
			return out
		if weighed["total"] >= needs["needs"] and weighed["tie"] >= needs["tie"]:
			out["approved"] = true
			# A case that leaves out what points the other way isn't as strong as it reads.
			out["strength"] = "strong" if weighed["total"] - omitted(game, draft_) >= needs["strong"] else "enough"
			out["words"] = [fill.call("arrest_strong" if out["strength"] == "strong" else "arrest")]
			return out
		if weighed["count"] == 0:
			out["words"].append(fill.call("empty"))
		else:
			out["words"].append(fill.call("no_tie" if weighed["tie"] < needs["tie"] else "thin"))
	elif kind == "prints":
		if subject == "":
			out["words"] = [fill.call("no_prints_name")]
			return out
		if weighed["total"] >= game.rules["prints"]["needs"]:
			out["approved"] = true
			out["words"] = [fill.call("prints")]
			return out
		out["words"].append(fill.call("empty" if weighed["count"] == 0 else "thin_prints"))
	else:
		var strings: Array = draft_["lines"].filter(func(line: Dictionary) -> bool: return line["in"] and line["to"] == place and line["rel"] == "location")
		var tied: bool = strings.any(func(line: Dictionary) -> bool: return leads_to(game, line["card"], place))
		var owner: String = game.data["place_of"][place]
		if strings.is_empty():
			out["words"].append(fill.call("no_place"))
		elif not tied or owner != subject:
			out["words"].append(fill.call("bad_place"))
		elif weighed["tie"] < game.rules["search"]["tie"]:
			out["words"].append(fill.call("no_tie_search"))
		elif weighed["total"] >= game.rules["search"]["needs"]:
			out["approved"] = true
			out["words"] = [fill.call("search")]
			return out
		else:
			out["words"].append(fill.call("thin_search"))
	for line: Dictionary in weighed["overstated"]:
		out["words"].append(words["pending" if line["pending"] else "unsupported"].format({"title": game.card(line["card"])["title"], "relation": game.rules["relations"][line["rel"]]["name"]}))
		break
	if not weighed["away"].is_empty():
		out["words"].append(words["away"].format({"title": game.card(weighed["away"][0])["title"]}))
	return out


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
