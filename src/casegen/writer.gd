extends RefCounted
## Lays a case out as text in three parts: what the player finds first, what looking hard at one person adds, and the truth.
## Every part is a list of {"head": "", "lines": []}.

const Generator := preload("res://src/casegen/generator.gd")
## The order in which one person tells things.
const ORDER := ["robbed", "burgled", "only_knew", "whereabouts", "saw_close", "sure", "saw", "saw_vehicle", "familiar", "familiar_no", "heard", "saw_nothing", "earlier", "earlier_same", "earlier_known", "link", "quarrel", "knows_victim", "visited", "visited_lie"]
const Words := preload("res://src/casegen/words.gd")


static func setting(case: Dictionary) -> String:
	return "%s / %d / %s / v%d" % [case["crime"], case["seed"], case["asked"], Generator.VERSION]


static func first_view(case: Dictionary) -> Array:
	var out := [{"head": "The report", "lines": [case["report_text"]]}]
	for role: String in _order(case):
		var person: Dictionary = case["people"][role]
		var lines := [profile(case, role)]
		var said := _items(case, "first").filter(func(item: Dictionary) -> bool: return item["channel"] == "talk" and item["speaker"] == role)
		for kind: String in ORDER:
			for item: Dictionary in said.filter(func(item: Dictionary) -> bool: return item["kind"] == kind):
				lines.append("“%s”" % item["text"].replace("\"", "'"))
		out.append({"head": person["name"], "lines": lines})
	for section: String in Generator.data()["crimes"][case["crime"]]["places"]:
		var lines := _items(case, "first").filter(func(item: Dictionary) -> bool: return item.get("section", "") == section).map(_text)
		if not lines.is_empty():
			var name: String = case["places"][section]["name"]
			out.append({"head": Words.capital(name), "lines": lines})
	for pair: Array in [["lab", "The lab"], ["records", "Records"]]:
		var lines := _items(case, "first").filter(func(item: Dictionary) -> bool: return item["channel"] == pair[0]).map(_text)
		out.append({"head": pair[1], "lines": lines if not lines.is_empty() else ["Nothing useful."]})
	return out


## Who can be looked at hard: everybody but the victim and the witness, by last name.
static func suspects(case: Dictionary) -> Array:
	return _order(case).slice(2)


static func focus(case: Dictionary, role: String) -> Array:
	var person: Dictionary = case["people"][role]
	var slots := Words.person_slots(person)
	var talk := []
	var records := []
	var lab := []
	var search := []
	for item in _items(case, "focus:" + role):
		match item["channel"]:
			"talk":
				var speaker: String = case["people"][item["speaker"]]["name"]
				talk.append("%s%s: “%s”" % [speaker, ", asked again" if item.get("pressed", false) else "", item["text"].replace("\"", "'")])
			"records":
				records.append(item["text"])
			"lab":
				lab.append(item["text"])
			"search":
				search.append(item["text"])
	# One home is searched once, whoever is asked about.
	if person.has("tie_to"):
		search = [Words.fill("{P} shares the place with %s. It gets searched once, under that name." % case["people"][person["tie_to"]]["name"], slots)]
	return [
		{"head": "Questions", "lines": talk},
		{"head": "Records", "lines": records if not records.is_empty() else [Words.fill("Nothing on file for {P} but an old parking ticket.", slots)]},
		{"head": "Lab comparisons", "lines": lab if not lab.is_empty() else ["Nothing to compare."]},
		{"head": "A search", "lines": search if not search.is_empty() else [Words.fill("A search of {his} home turns up nothing that belongs to anybody else.", slots)]},
	]


static func truth(case: Dictionary) -> Array:
	var all := Generator.data()
	var slots: Dictionary = case["slots"]
	var offender: Dictionary = case["people"]["offender"]
	var why := "{O} did it. {O_he_cap} was %s, and {O_he} %s." % [offender["need"]["text"], offender["link"]["text"]]
	var out := [{"head": "Who and why", "lines": [Words.fill(why, slots.merged({"O_he_cap": Words.capital(slots["O_he"])}))]}]
	var extra: Dictionary = all["complications"].get(case["complication"], {})
	out.append({"head": "Complication", "lines": ["%s. %s" % [extra["name"], Words.fill(extra["truth"], slots)] if not extra.is_empty() else "None. A routine case."]})
	var lines := []
	for event: Dictionary in case["events"]:
		var own: Dictionary = slots.merged(Words.person_slots(case["people"][event["who"]]), true)
		own["place"] = case["places"][event["place"]]["name"]
		own["need"] = case["people"][event["who"]].get("need", {}).get("text", "")
		own["quarrel"] = case["people"][event["who"]].get("quarrel", "")
		if event["with"] != "":
			own["W"] = case["people"][event["with"]]["name"]
		var action: Dictionary = all["actions"][event["act"]]
		var until := " Until %s" % Words.clock(event["end"]) if event["end"] - event["t"] > 14 else ""
		lines.append("%s, %s: %s%s%s" % [Words.short_date(case, event["t"]), Words.clock(event["t"]), Words.fill(action["text"], own), _why(case, event), until])
	out.append({"head": "What happened", "lines": lines})
	for way: Dictionary in case["ways"]:
		var labels := {}
		for index: int in way["items"]:
			labels[case["items"][index]["label"]] = true
		out.append({"head": way["name"], "lines": [Words.capital("; ".join(labels.keys())) + "."]})
	return out


## One or two lines on what anybody can see or look up about a person.
static func profile(case: Dictionary, role: String) -> String:
	var person: Dictionary = case["people"][role]
	var all := {"mark": person["mark"]["id"], "hair": person["hair"]}
	for key: String in ["height", "build"]:
		if person[key] not in ["average", "medium"]:
			all[key] = person[key]
	var text := Words.capital(Words.describe(all, person)) + "."
	var slots := Words.person_slots(person)
	if person.has("tie"):
		text += " %s." % Words.capital(person["tie"])
	text += Words.fill(" {He} {job}." if role == "victim" and person["job"] == case["places"]["site"].get("job", "") else " {He} {job} at {firm}." if not person["job"].begins_with("drives a school") else " {He} {job} out of {firm}.", slots)
	if role not in ["victim", "witness"]:
		if not person["vehicle"].is_empty():
			text += Words.fill(" Drives a {vehicle}.", slots)
		else:
			text += " Has no car."
		if person["smoke"] != "":
			text += Words.fill(" Smokes {smoke}s.", slots)
		if person["bandage"] or role == "offender" and case["tags"].has("cut"):
			text += " A fresh bandage on one hand."
		text += Words.fill(" Spends time at {haunt}.", slots)
	if role == "victim" and case.has("household"):
		text += " " + case["household"]
	return text + " " + person["life"]


## Why somebody innocent was there, for the truth page.
static func _why(case: Dictionary, event: Dictionary) -> String:
	if event["step"].get("id", "") != "visit" or event["act"] == "quarrel" or event["who"] == "offender":
		return ""
	return " (The reason: %s.)" % case["people"][event["who"]]["errand"].replace("I'm", "they're").replace(" I ", " they ").replace(" my ", " their ").replace(" me", " them")


static func _order(case: Dictionary) -> Array:
	var others: Array = case["people"].keys().filter(func(role: String) -> bool: return role not in ["victim", "witness"])
	others.sort_custom(func(a: String, b: String) -> bool: return case["people"][a]["last"] + case["people"][a]["first"] < case["people"][b]["last"] + case["people"][b]["first"])
	return ["victim", "witness"] + others


static func _items(case: Dictionary, view: String) -> Array:
	return case["items"].filter(func(item: Dictionary) -> bool: return item["view"] == view)


static func _text(item: Dictionary) -> String:
	return item["text"]


static func plain(sections: Array, mark := "## ") -> String:
	var out := ""
	for section: Dictionary in sections:
		out += mark + section["head"] + "\n\n" + "\n\n".join(section["lines"]) + "\n\n"
	return out
