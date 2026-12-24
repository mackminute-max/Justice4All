extends RefCounted
## Reads the timeline and works out what can be found: traces, records, what people saw and what they say.
## An item says who it points at through `fits` (what it shows about them) or `about` (a person it names).

const Timeline := preload("res://src/casegen/timeline.gd")
const Words := preload("res://src/casegen/words.gd")
const WEIGHT := {"print": 4, "hand": 4, "tail": 3, "vehicle": 2, "firm": 2, "initials": 2, "mark": 2, "blood": 2, "shoe": 2, "sex": 1, "height": 1, "build": 1, "hair": 1, "clothes": 1, "smoke": 1, "haunt": 1, "paint": 1}

var items: Array[Dictionary] = []
var _case: Dictionary
var _crime: Dictionary
var _data: Dictionary
var _rng: RefCounted
var _facts: Array
var _told := {}  # who has already mentioned whose link to the place
var _said := {}  # speech lines already used in this case
var _suspects: Array  # everybody who can be looked at hard


func _init(rng: RefCounted, data: Dictionary, crime: Dictionary, case: Dictionary) -> void:
	_rng = rng
	_data = data
	_crime = crime
	_case = case
	_facts = crime["facts"].map(func(fact: Dictionary) -> String: return fact["id"])
	# Money kept out of the register never shows on its tape.
	case["slots"]["drawer"] = case["cash"] - (case["hoard"] if case["tags"].has("hoard") else 0)
	_suspects = case["people"].keys().filter(func(role: String) -> bool: return role not in ["victim", "witness"])
	for event: Dictionary in case["events"]:
		for trace: Dictionary in data["actions"][event["act"]].get("traces", []):
			if Timeline.tags_match(trace.get("if", []), case["tags"]):
				_trace(event, trace)
	_sightings()
	_familiar()
	_people()
	_photos()
	_view()
	_breaks()
	case["items"] = items


# --- Items ---


func _add(item: Dictionary) -> Dictionary:
	item["id"] = "i%d" % items.size()
	item["shows"] = item.get("shows", []).filter(func(fact: String) -> bool: return fact in _facts)
	for key: String in ["needs", "gives"]:
		item.get_or_add(key, [])
	item.get_or_add("view", "first")
	item.get_or_add("fits", {})
	item.get_or_add("about", "")
	item.get_or_add("strength", 0)
	items.append(item)
	return item


## How strongly an item points at one person: 0 to 2, or below 0 if it speaks against them.
static func strength(item: Dictionary, person: Dictionary) -> int:
	if item["about"] == person["role"]:
		return item["strength"]
	if item["fits"].is_empty() or item["about"] != "":
		return 0
	var total := 0
	for key: String in item["fits"]:
		if value(person, key) != str(item["fits"][key]):
			return 0
		total += WEIGHT[key]
	return 2 if total >= 4 else 1 if total >= 2 else 0


static func value(person: Dictionary, key: String) -> String:
	match key:
		"mark":
			return person["mark"]["id"]
		"haunt":
			return person["haunt"]["name"]
		"vehicle":
			return Words.vehicle(person["vehicle"]) if not person["vehicle"].is_empty() else ""
		"paint":
			return person["vehicle"].get("color", "")
		"tail":
			return person["vehicle"]["plate"].right(3) if not person["vehicle"].is_empty() else ""
	return str(person[key])


func _slots(role: String, event := {}) -> Dictionary:
	var slots: Dictionary = _case["slots"].duplicate()
	var person: Dictionary = _case["people"][role]
	slots.merge(Words.person_slots(person), true)
	if not event.is_empty():
		var t: int = event["t"]
		slots.merge({"clock": Words.clock(t), "short_clock": Words.short_clock(t), "clock_after": Words.clock(t + 6), "end_clock": Words.clock(event["end"]), "around": Words.around(t), "weekday": Words.weekday(_case, t)}, true)
		if event["with"] != "":
			slots["W"] = _case["people"][event["with"]]["name"]
	if person.has("need"):
		var need: Dictionary = person["need"]
		slots.merge({"need": need["text"], "need_record": need["record"], "need_paid": need["paid"], "sum": Words.money(need["sum"])}, true)
	return slots


func _one(from: Variant) -> String:
	return from if from is String else from[_rng.below(from.size())]


## One trace of one event. Physical marks can lead on to a lab result, a comparison with a person or a list of names.
func _trace(event: Dictionary, trace: Dictionary) -> void:
	var actor: Dictionary = _case["people"][event["who"]]
	var slots := _slots(event["who"], event)
	var about: String = event["with"] if trace.get("about", "") == "with" else event["who"]
	var item := {
		"channel": trace["in"], "event": event["id"], "label": Words.fill(trace["label"], slots), "shows": trace.get("shows", []),
		"needs": trace.get("needs", []).map(func(key: String) -> Array: return [key]), "gives": trace.get("gives", []).duplicate(),
	}
	for key: String in trace.get("fits", []):
		item["fits"] = item.get("fits", {})
		item["fits"][key] = value(actor, key)
	if trace.has("strength"):
		item["strength"] = trace["strength"]
		item["about"] = about
	if trace.has("breaks_on"):
		item["breaks_on"] = trace["breaks_on"]
	match trace["in"]:
		"place":
			var place: String = event["place"] if _case["places"][event["place"]]["near"] != "site" else "site"
			item.merge({"visit": "place:" + place, "source": event["id"], "section": place, "text": Words.fill(_one(trace["text"]), slots)})
		"records":
			var of: String = event["with"] if trace.get("of", "") == "with" else event["who"]
			item.merge({"visit": "records:%s:%s" % [event["id"], trace["office"]], "source": trace.get("source", event["id"] + trace["office"]), "text": Words.fill(_one(trace["text"]), slots)})
			if not trace.get("general", false):
				item["needs"].append(["name:" + of])
				if about != of or trace.get("about", "") == "with" and of == event["who"]:
					item["needs"].append(["name:" + about])
				item["view"] = "focus:" + of
		"search":
			item.merge({"visit": "search:" + event["who"], "source": "search:" + event["who"], "view": "focus:" + event["who"], "text": Words.fill(_one(trace["text"]), slots)})
			item["needs"].append(["grounds:" + event["who"]])
		"talk":
			_talk(event, trace, item, slots)
			return
	if trace.get("puts", false):
		item.merge({"puts": {"who": event["who"], "place": event["place"], "from": event["t"], "to": event["end"]}, "about": event["who"]})
		if "lie" in _facts:
			item.merge({"shows": ["lie"], "strength": 1}, true)
	if trace.has("lab") or trace.has("compare") or trace.has("lookup"):
		item["gives"].append("mark:" + event["id"] + trace["label"])
	_add(item)
	var needs := [["mark:" + event["id"] + trace["label"]]]
	if trace.has("lab"):
		var result := {"channel": "lab", "visit": "lab:" + event["id"], "source": item["source"], "needs": needs, "label": item["label"], "shows": item["shows"] if trace["lab"].has("fits") else [], "text": Words.fill(trace["lab"]["text"], slots), "fits": {}}
		for key: String in trace["lab"].get("fits", []):
			result["fits"][key] = value(actor, key)
		_add(result)
	if trace.has("lookup"):
		_lookup(event, trace["lookup"], needs, slots)
	if trace.has("compare"):
		var compare: Dictionary = trace["compare"]
		var attr: String = compare["attr"]
		for role: String in _suspects:
			var person: Dictionary = _case["people"][role]
			var same := value(person, attr) == value(actor, attr)
			var own := _slots(role, event)
			own["mark"] = value(actor, attr)
			_add({
				"channel": "lab", "visit": "lab:%s:%s" % [event["id"], role], "source": item["source"], "needs": needs + [["name:" + role]], "view": "focus:" + role, "label": item["label"], "shows": item["shows"],
				"text": Words.fill(compare["yes"] if same else compare["no"], own), "about": role, "strength": (2 if WEIGHT[attr] >= 4 else 1 if WEIGHT[attr] >= 2 else 0) if same else 0, "against": WEIGHT[attr] if not same else 0,
			})


## A list that turns a mark into names: a staff list, a plate search.
func _lookup(event: Dictionary, lookup: Dictionary, needs: Array, slots: Dictionary) -> void:
	var actor: Dictionary = _case["people"][event["who"]]
	var found := _suspects.filter(func(role: String) -> bool: return value(_case["people"][role], lookup["attr"]) == value(actor, lookup["attr"]))
	found = _by_name(found)
	slots = slots.duplicate()
	slots["names"] = Words.listing(found.map(func(role: String) -> String: return _case["people"][role]["name"]))
	var text := Words.fill(lookup["text"], slots)
	if found.size() > 1:
		text = text.replace(" is one of them", " are both there").replace(" is on the list", " are both on the list")
	_add({"channel": "records", "visit": "records:%s:list" % event["id"], "source": event["id"], "needs": needs, "label": lookup["label"], "text": Words.capital(text), "gives": found.map(func(role: String) -> String: return "name:" + role)})


func _by_name(roles: Array) -> Array:
	var out := roles.duplicate()
	out.sort_custom(func(a: String, b: String) -> bool: return _case["people"][a]["last"] + _case["people"][a]["first"] < _case["people"][b]["last"] + _case["people"][b]["first"])
	return out


# --- Speech ---


## A line for this kind of fact in this person's manner, never the same line twice in a case.
func _line(kind: String, speaker: String, slots: Dictionary) -> String:
	var lines: Array = _data["speech"][kind][_case["people"][speaker]["manner"]]
	var fresh := range(lines.size()).filter(func(index: int) -> bool: return not _said.has(lines[index]))
	var line: String = lines[fresh[_rng.below(fresh.size())]] if not fresh.is_empty() else lines[0]
	_said[line] = true
	return Words.fill(line, slots)


func _say(kind: String, speaker: String, slots: Dictionary, extra: Dictionary) -> Dictionary:
	var item := {"channel": "talk", "visit": "person:" + speaker, "source": "person:" + speaker, "speaker": speaker, "kind": kind, "text": _line(kind, speaker, slots), "label": "what %s says" % _case["people"][speaker]["name"]}
	item.merge(extra, true)
	item["needs"] = item.get("needs", []) + [["name:" + speaker]]
	return _add(item)


func _talk(event: Dictionary, trace: Dictionary, item: Dictionary, slots: Dictionary) -> void:
	var speaker: String = {"actor": event["who"], "with": event["with"]}.get(trace["who"], trace["who"])
	if not _case["people"].has(speaker):
		return
	for key: String in ["left", "found"]:
		slots[key] = Words.short_clock(_named_time(key))
	if event["act"] == "quarrel":
		slots["quarrel"] = _case["people"][event["who"]]["quarrel"]
		slots["when"] = _when(event["t"])
	item.erase("channel")
	if trace.get("names", false):
		_told[speaker + event["who"]] = true
		item["gives"].append("name:" + event["who"])
	if speaker not in ["victim", "witness"]:
		var subject: String = "offender" if event["who"] == speaker else event["who"]
		item["view"] = "focus:" + subject
		item["needs"].append(["name:" + subject])
	if trace.get("lie", false):
		item["lie"] = true
	if item.has("breaks_on"):
		item["visit"] = "press:" + speaker
		item["pressed"] = true
	_say(trace["kind"], speaker, slots, item)
	if trace["kind"] == "press_insider":
		_say("denies", speaker, slots, {"view": item["view"], "needs": [["name:offender"]], "lie": true})
		var last: Dictionary = items.pop_back()
		items.insert(items.size() - 1, last)


func _named_time(id: String) -> int:
	for event: Dictionary in _case["events"]:
		if event["step"].get("id", "") == id:
			return event["t"]
	return 0


func _when(t: int) -> String:
	var day := floori(t / float(Words.DAY))
	var hour := posmod(t, Words.DAY)
	var part := "morning" if hour < 720 else "afternoon" if hour < 1050 else "evening"
	return "that same %s" % part if day == 0 else "the %s before" % part if day == -1 else "on %s" % Words.weekday(_case, t)


# --- What people saw and heard ---


## Everybody who was somewhere with a view of a visible event tells what they could make out from there.
func _sightings() -> void:
	for viewer: String in ["victim", "witness"]:
		var spec: Dictionary = _crime["roles"][viewer]
		var looks: bool = _crime.get("must_look", "") == viewer or _rng.below(100) < spec.get("looks", 100)
		var now: Array[Dictionary] = []
		var before: Array[Dictionary] = []
		var heard := {}
		for event: Dictionary in _case["events"]:
			if event["who"] in [viewer, "victim", "witness"]:
				continue
			var action: Dictionary = _data["actions"][event["act"]]
			var here := Timeline.during(_case, viewer, event["t"])
			if here.is_empty():
				continue
			var near: bool = here["place"] == event["place"]
			var far: bool = event["place"] in _case["places"][here["place"]]["sees"]
			if action.has("loud") and not near and _case["places"][here["place"]]["near"] == _case["places"][event["place"]]["near"]:
				heard = {"event": event, "sound": action["loud"]}
			if not near and not far or not (action.get("visible", false) or event["step"].has("sight")):
				continue
			if action.get("says", "") == "earlier":
				before.append(event)
			elif looks:
				now.append(event)
		if not now.is_empty():
			_tell_sight(viewer, now)
		for event in before:
			_tell_earlier(viewer, event)
		if not heard.is_empty():
			var slots := _slots(viewer, heard["event"])
			slots["sound"] = heard["sound"]
			_say("heard", viewer, slots, {"shows": ["when"], "strength": 1, "event": heard["event"]["id"], "label": "the noise %s heard" % _case["people"][viewer]["name"]})
		if viewer == "witness" and now.is_empty() and heard.is_empty():
			var slots := _slots(viewer)
			slots["me_doing"] = _case["places"]["view"]["doing"]
			_say("saw_nothing", viewer, slots, {})
	_staff_sightings()


## What can be made out: everything close by, less at a distance, little from a bad spot, and nothing that was covered up.
func _seen(event: Dictionary, near: bool, poor: bool, everything := false, viewer := "") -> Dictionary:
	var person: Dictionary = _case["people"][event["who"]]
	var hidden: Array = _case["kit"].get("cover", {}).get("hides", []) if event["masked"] else []
	var out := {"sex": person["sex"]}
	# By the next day people have changed.
	for key: String in ["build", "clothes"] if poor else ["height", "build"] if everything else ["height", "build", "clothes"]:
		if person[key] not in ["average", "medium"] and (poor or everything or _rng.below(100) < 75):
			out[key] = person[key]
	if near and "hair" not in hidden and _rng.below(100) < 60:
		out["hair"] = person["hair"]
	var spot: String = person["mark"]["at"]
	var visible: bool = spot == "walk" or near and spot not in hidden and (spot != "hand" or _case["tags"].has("bare"))
	# Anybody who knew the person would have known that mark. It must have been covered.
	if event["masked"] and viewer in person["known_by"]:
		visible = false
	if visible and not poor and _rng.below(100) < 45:
		out["mark"] = person["mark"]["id"]
	return out


func _tell_sight(viewer: String, events: Array[Dictionary]) -> void:
	var event: Dictionary = events[0]
	for other in events:
		if _notice(other) > _notice(event):
			event = other
	var actor: Dictionary = _case["people"][event["who"]]
	var near: bool = Timeline.during(_case, viewer, event["t"])["place"] == event["place"]
	var poor: bool = not near and _case["places"]["view"]["bad_view"]
	var slots := _slots(event["who"], event)
	var action: Dictionary = _data["actions"][event["act"]]
	var shows: Array = event["step"].get("sight", {}).get("shows", action.get("seen_shows", []))
	slots["me_doing"] = _case["places"]["view"]["doing"]
	var mistake: Dictionary = _crime.get("mistake", {})
	if mistake.get("by", "") == viewer:
		slots.merge(Words.person_slots(_case["people"][mistake["names"]]), true)
		_told[viewer + mistake["names"]] = true
		_say("sure", viewer, slots, {"about": mistake["names"], "strength": 2, "shows": ["there", "reason"], "gives": ["name:" + mistake["names"]], "mistaken": true, "event": event["id"], "label": "%s's word that it was %s" % [_case["people"][viewer]["name"], slots["P"]]})
		return
	# Somebody who knows the offender may simply say who it was.
	if not near and viewer in actor["known_by"] and _rng.below(100) < 40:
		_say("sure", viewer, slots, {"about": event["who"], "strength": 1 if poor else 2, "shows": shows + ["reason"], "gives": ["name:" + event["who"]], "event": event["id"], "label": "%s's word that it was %s" % [_case["people"][viewer]["name"], actor["name"]]})
		_told[viewer + event["who"]] = true
		_say("press_mistaken" if poor else "press_sure", viewer, slots, {"view": "focus:" + event["who"], "needs": [["name:" + event["who"]]], "pressed": true, "visit": "press:" + viewer})
		return
	var seen := _seen(event, near, poor, false, viewer)
	var cover: String = _case["kit"].get("cover", {}).get("says", "") if event["masked"] else ""
	slots["desc"] = Words.describe(seen, actor, cover)
	slots["doing"] = action.get("seen", "")
	_say("saw_close" if near else "saw", viewer, slots, {"fits": seen, "shows": shows, "event": event["id"], "label": "%s's description" % _case["people"][viewer]["name"]})
	var cars := events.filter(func(other: Dictionary) -> bool: return _data["actions"][other["act"]].get("vehicle", false))
	if cars.is_empty() or near:
		return
	var car: Dictionary = actor["vehicle"]
	var fits := {"vehicle": Words.vehicle(car)}
	slots["vehicle"] = "a " + Words.vehicle(car)
	slots["plate"] = "I didn't get the plate."
	var got_plate: bool = not poor and _rng.below(100) < 45
	if not got_plate and _rng.below(100) < 50:
		fits = {"paint": car["color"]}
		slots["vehicle"] = "a %s car, I couldn't tell you what kind" % car["color"]
	var label := "the car %s saw" % _case["people"][viewer]["name"]
	if got_plate:
		fits["tail"] = value(actor, "tail")
		slots["plate"] = "The plate ended in %s." % fits["tail"]
	var mark: String = "mark:car:" + viewer
	_say("saw_vehicle", viewer, slots, {"fits": fits, "shows": shows, "event": cars[0]["id"], "label": label, "gives": [mark] if got_plate else []})
	if got_plate:
		_lookup(event, {"attr": "tail", "label": "the plate search", "text": "Motor Vehicles searches for plates that end in %s on that kind of car. {names} is on the list." % fits["tail"]}, [[mark]], slots)
		items[-1]["source"] = "person:" + viewer


func _notice(event: Dictionary) -> int:
	return event["step"].get("sight", {}).get("notice", _data["actions"][event["act"]].get("notice", 0))


func _tell_earlier(viewer: String, event: Dictionary) -> void:
	var actor: Dictionary = _case["people"][event["who"]]
	var near: bool = Timeline.during(_case, viewer, event["t"])["place"] == event["place"]
	var action: Dictionary = _data["actions"][event["act"]]
	var slots := _slots(event["who"], event)
	slots["earlier_when"] = _when(event["t"])
	slots["doing"] = action["seen"]
	if viewer in actor["known_by"]:
		_say("earlier_known", viewer, slots, {"about": event["who"], "strength": 1, "shows": action["seen_shows"], "gives": ["name:" + event["who"]], "event": event["id"], "label": "%s's earlier visit" % actor["name"]})
		return
	var seen := _seen(event, near, not near and _case["places"]["view"]["bad_view"])
	# Two visitors who look the same from there are one visitor to whoever saw them.
	if items.any(func(item: Dictionary) -> bool: return item.get("kind", "") in ["earlier", "earlier_same"] and item["speaker"] == viewer and item["fits"] == seen):
		return
	slots["desc"] = Words.describe(seen, actor)
	# Somebody dressed like the one they saw during the crime. It may or may not have been.
	var alike := items.any(func(item: Dictionary) -> bool:
		return item.get("kind", "") in ["saw", "saw_close"] and item["speaker"] == viewer and item["fits"].has("clothes") and item["fits"]["clothes"] == seen.get("clothes", "") and item["fits"]["sex"] == seen["sex"])
	_say("earlier_same" if alike else "earlier", viewer, slots, {"fits": seen, "shows": action["seen_shows"], "event": event["id"], "label": "the visitor %s noticed earlier" % _case["people"][viewer]["name"]})


## People behind a counter somewhere else remember who they dealt with.
func _staff_sightings() -> void:
	for event: Dictionary in _case["events"]:
		var action: Dictionary = _data["actions"][event["act"]]
		var place: Dictionary = _case["places"][event["place"]]
		if not action.get("visible", false) or not place.has("staff"):
			continue
		var seen := _seen(event, true, false, true)
		_add({
			"channel": "place", "visit": "place:" + event["place"], "source": "shop", "section": event["place"], "needs": [["place:shop"]], "event": event["id"], "fits": seen, "shows": action["seen_shows"],
			"label": "the description from %s" % place["name"], "text": "%s remembers it. It was %s, %s." % [place["staff"], Words.describe(seen, _case["people"][event["who"]]), Words.around(event["t"])],
		})


# --- What people say about themselves and each other ---


func _people() -> void:
	for role: String in _by_name(_suspects):
		var person: Dictionary = _case["people"][role]
		for other: String in person["known_by"]:
			if _told.has(other + role) or not _case["people"].has(other):
				continue
			_say("link", other, _slots(role), {"about": role, "strength": 1, "shows": ["reason"], "gives": ["name:" + role], "label": "%s's link to the place" % person["name"]})
		var slots := _slots(role)
		slots["claim"] = _claim(role)
		_say("whereabouts", role, slots, {"lie": role == "offender" or _crime.get("lie", {}).get("by", "") == role, "needs": [["name:" + person["tie_to"]]] if person.has("tie_to") else [], "label": "where %s was" % person["name"]})
		var visit := _visit(role)
		if visit.is_empty():
			if person.has("link"):
				_say("knows_victim", role, slots, {})
			continue
		# Innocent people hide a visit too. It looks bad.
		slots["when"] = _when(visit["t"])
		var hides: bool = _rng.below(100) < (50 if role == "offender" else 35)
		_say("visited_lie" if hides else "visited", role, slots, {"lie": hides})


## Their visit to the place before the crime, if they made one.
func _visit(role: String) -> Dictionary:
	for event: Dictionary in _case["events"]:
		if event["who"] == role and event["step"].get("id", "") in ["visit", "cased"]:
			return event
	return {}


## Somebody robbed face to face by a person they know may half recognize them, or somebody else.
func _familiar() -> void:
	for sight: Dictionary in items.filter(func(item: Dictionary) -> bool: return item.get("kind", "") == "saw_close"):
		var viewer: String = sight["speaker"]
		var known := _suspects.filter(func(role: String) -> bool: return viewer in _case["people"][role]["known_by"] and _case["people"][role]["sex"] == _case["people"]["offender"]["sex"] and _case["people"][role].has("quarrel"))
		var roll: int = _rng.below(100)
		if known.is_empty() or roll < 35:
			_say("familiar_no", viewer, _slots("offender"), {"label": "whether it was somebody they knew"})
			continue
		var role: String = known[_rng.below(known.size())]
		_say("familiar", viewer, _slots(role), {"about": role, "strength": 1, "shows": ["there"], "gives": ["name:" + role], "event": sight["event"], "label": "%s's feeling that it was %s" % [_case["people"][viewer]["name"], _case["people"][role]["name"]]})


## Pictures of the people who have come up, shown to whoever got a look. They can pick the wrong one.
func _photos() -> void:
	var shown := _by_name(_suspects.filter(func(role: String) -> bool: return role in ["offender", "wrong"]))
	for sight: Dictionary in items.filter(func(item: Dictionary) -> bool: return item.get("kind", "") in ["saw_close", "saw"]):
		var viewer: String = sight["speaker"]
		if shown.any(func(role: String) -> bool: return viewer in _case["people"][role]["known_by"]):
			continue
		var roll: int = _rng.below(100)
		var picked := "offender" if roll < 45 else "wrong" if roll < 65 else ""
		if picked != "" and strength(sight, _case["people"].get(picked, {"role": "", "vehicle": {}, "mark": {"id": ""}, "haunt": {"name": ""}, "sex": "", "height": "", "build": "", "hair": "", "clothes": ""})) == 0:
			picked = ""
		for role: String in shown:
			var name: String = _case["people"][role]["name"]
			# Somebody they noticed on an earlier day is a face they know, whoever it was at the time of the crime.
			var before := items.filter(func(item: Dictionary) -> bool: return item.get("kind", "") in ["earlier", "earlier_same"] and item["speaker"] == viewer and _event_by(item["event"])["who"] == role)
			if role != picked and not before.is_empty():
				var slots := _slots(role)
				slots["earlier_when"] = _when(_event_by(before[0]["event"])["t"])
				_say("photo_visitor", viewer, slots, {
					"visit": "photos:" + viewer, "view": "focus:" + role, "needs": [["name:" + role]], "about": role, "strength": 1, "shows": before[0]["shows"], "event": before[0]["event"],
					"label": "%s's visitor in the photographs" % _case["people"][viewer]["name"]})
				continue
			_say("photo_pick" if role == picked else "photo_pass", viewer, _slots(role), {
				"visit": "photos:" + viewer, "view": "focus:" + role, "needs": [["name:" + role]], "about": role, "strength": 1 if role == picked else 0, "shows": ["there"], "event": sight["event"],
				"label": "%s's pick from the photographs" % _case["people"][viewer]["name"] if role == picked else "%s and the photograph of %s" % [_case["people"][viewer]["name"], name]})


func _event_by(id: String) -> Dictionary:
	return _case["events"].filter(func(event: Dictionary) -> bool: return event["id"] == id)[0]


func _claim(role: String) -> String:
	var lie: Dictionary = _crime.get("lie", {})
	if lie.get("by", "") == role:
		var doing := Timeline.during(_case, role, _case["anchor"])
		if not doing["place"].begins_with("home:"):
			_check_claim(role, _one(lie["check"]))
		return _one(lie["claims"])
	if role == "offender":
		if _case["tags"].has("covered_for"):
			return "at home. Ask %s" % _case["people"]["associate"]["first"]
		var claim: Variant = _crime["claims"][_rng.below(_crime["claims"].size())]
		if claim is String:
			return claim
		# Some stories can't be tested either way.
		if _rng.below(100) < 25:
			_unconfirmed(role)
		else:
			_check_claim(role, claim["check"])
		return Words.fill(claim["text"], _slots(role))
	if role == "wrong" and _rng.below(100) < 40:
		_unconfirmed(role)
		return _one(_crime["vague"])
	var event := Timeline.during(_case, role, _case["anchor"])
	if _case["tags"].has("tie_" + role) and event.get("place", "") == "home:" + role:
		return "at home. Ask %s" % _case["people"]["associate"]["first"]
	return Words.fill(_data["actions"][event["act"]]["claim"], _slots(role, event)) if not event.is_empty() else "at home"


## Somebody who isn't where they said they were has some explaining to do, guilty or not.
func _check_claim(role: String, text: String) -> void:
	var slots := _slots(role)
	slots["around"] = Words.around(_case["anchor"])
	_add({"channel": "records", "visit": "records:claim:" + role, "source": "claim:" + role, "view": "focus:" + role, "needs": [["name:" + role]], "about": role, "strength": 1, "shows": ["there", "lie"] if role != "offender" else ["there"], "label": "the claim that didn't check out", "text": Words.fill(text, slots)})


func _unconfirmed(role: String) -> void:
	var slots := _slots(role)
	slots["around"] = Words.around(_case["anchor"])
	_add({"channel": "records", "visit": "records:claim:" + role, "source": "claim:" + role, "view": "focus:" + role, "needs": [["name:" + role]], "label": "the claim nobody can confirm", "text": Words.fill(_one(_crime["unconfirmed"]), slots)})


func _view() -> void:
	var place: Dictionary = _case["places"]["view"]
	_add({"channel": "place", "visit": "place:view", "source": "view", "section": "view", "text": place["view"], "label": "the view from %s" % place["name"], "shows": ["mistake"], "strength": 1 if "mistake" in _facts else 0, "about": "witness"})


## A lie gives way to anything that contradicts it. Everybody also gets an answer for being asked twice.
func _breaks() -> void:
	for role: String in _by_name(_suspects):
		var slots := _slots(role)
		var extra := {"view": "focus:" + role, "visit": "press:" + role, "pressed": true, "label": "%s, asked again" % _case["people"][role]["name"]}
		if role == "offender":
			var proof := items.filter(func(item: Dictionary) -> bool: return item["channel"] not in ["talk", "search"] and strength(item, _case["people"][role]) > 0 and ("goods" in item["shows"] or "there" in item["shows"] and item["channel"] != "records"))
			var shown: Dictionary = proof[_rng.below(proof.size())] if not proof.is_empty() else {"label": "the rest of it", "channel": ""}
			slots["proof"] = shown["label"]
			if shown["label"].begins_with("what was found at"):
				slots["proof"] = "what was in %s" % slots["the_container"]
			_say({"lab": "press_guilty_lab", "records": "press_guilty_paper"}.get(shown["channel"], "press_guilty"), role, slots, extra.merged({"breaks_on": ["there", "goods"]}))
		elif _crime.get("lie", {}).get("by", "") == role:
			var event := Timeline.during(_case, role, _case["anchor"])
			var secret: String = _data["actions"][event["act"]]["secret"]
			_case["slots"]["secret"] = Words.fill(secret, slots)
			slots["secret"] = Words.fill(secret, {"he": "I", "his": "my"})
			_say("press_unrelated", role, slots, extra.merged({"about": role, "strength": 1, "shows": ["lie"], "breaks_on": ["lie"]}))
		elif _visit(role).is_empty():
			_say("press_clean", role, slots, extra)
		if role != "offender" and not _visit(role).is_empty():
			_explain(role, slots, extra)
	var mistake: Dictionary = _crime.get("mistake", {})
	if not mistake.is_empty():
		var names: String = mistake["names"]
		_say("press_mistaken", mistake["by"], _slots(names), {"view": "focus:" + names, "visit": "press:" + mistake["by"], "pressed": true, "about": mistake["by"], "strength": 1, "shows": ["mistake"], "breaks_on": ["mistake"], "clears": names, "label": "%s, asked again" % _case["people"][mistake["by"]]["name"]})
	for item in items:
		if not item.has("breaks_on"):
			continue
		var subject: String = item["about"] if item["about"] != "" else "offender"
		var group := []
		for other in items:
			if other == item or other.has("breaks_on"):
				continue
			var hits: bool = item["breaks_on"].any(func(fact: String) -> bool: return fact in other["shows"]) and strength(other, _case["people"][subject]) > 0
			if hits or item.has("clears") and other.get("puts", {}).get("who", "") == item["clears"]:
				group.append("item:" + other["id"])
		item["needs"].append(group)


## An innocent visitor explains the visit, and anything they left behind.
func _explain(role: String, slots: Dictionary, extra: Dictionary) -> void:
	var visit := _visit(role)
	slots["when"] = _when(visit["t"])
	slots["visit_why"] = _data["actions"][visit["act"]]["why"]
	var left := items.filter(func(item: Dictionary) -> bool: return item["channel"] == "place" and _case["events"].any(func(event: Dictionary) -> bool: return event["id"] == item.get("event", "") and event["who"] == role and event["step"].has("follows")))
	if left.is_empty():
		_say("press_visit", role, slots, extra)
		return
	slots["left"] = left[0]["label"]
	_say("press_left", role, slots, extra.merged({"needs": [["item:" + left[0]["id"]]], "label": "how %s explains %s" % [_case["people"][role]["name"], left[0]["label"]]}, true))
