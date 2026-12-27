extends RefCounted
## Picks the parts of a case: date, places, people and things. Everything comes from data; nothing here knows what kind of crime it is.

const Words := preload("res://src/casegen/words.gd")
const FIRST_DAY := 5083  # December 1, 1983, in days since 1970
const LAST_DAY := 5422  # November 4, 1984
const HOLIDAYS := ["12-22", "12-23", "12-24", "12-25", "12-26", "12-29", "12-30", "12-31", "1-1", "1-2", "5-28", "7-3", "7-4", "7-5", "9-3"]

var case: Dictionary
var _data: Dictionary
var _crime: Dictionary
var _rng: RefCounted
var _tie := ""  # whose home the person with a tie shares


## `crime` already includes whatever the complication adds.
func _init(rng: RefCounted, data: Dictionary, crime: Dictionary, base: Dictionary) -> void:
	_rng = rng
	_data = data
	_crime = crime
	case = base
	case["tags"] = {}
	_pick_date()
	_pick_places()
	_pick_people()
	_pick_things()
	_set_slots()


func pick(from: Array) -> Variant:
	return from[_rng.below(from.size())]


func chance(percent: int) -> bool:
	return _rng.below(100) < percent


func between(low: int, high: int) -> int:
	return low + _rng.below(high - low + 1)


func _pick_date() -> void:
	while true:
		case["day"] = between(FIRST_DAY, LAST_DAY)
		var date := Words.date_of(case)
		if date["weekday"] in _crime["weekdays"] and "%d-%d" % [date["month"], date["day"]] not in HOLIDAYS:
			return


# --- Places ---


func _pick_places() -> void:
	case["places"] = {}
	for id: String in _crime["places"]:
		var spec: Dictionary = _crime["places"][id]
		var place: Dictionary = pick(_data["places"][spec["from"]]).duplicate(true) if spec.has("from") else {"name": spec["name"]}
		if place.has("names"):
			place["name"] = pick(place["names"])
		# What it is called in the report, and what everybody calls it after that.
		place["first"] = place["name"]
		place["name"] = place.get("called", place["name"])
		if spec.has("beside"):
			var beside: Dictionary = case["places"][spec["beside"]]
			place.merge({"x": beside["x"], "y": beside["y"], "near": beside["near"]})
			place["name"] = Words.fill(place["name"], {"site": beside["name"]})
		else:
			_put(place, id)
		place["sees"] = spec.get("sees", [])
		if spec.has("fair"):
			var poor: bool = _crime.get("poor_view", false) or chance(30)
			place["bad_view"] = poor
			place["view"] = place["poor"] if poor else Words.fill(pick(_data["places"][spec["fair"]]), {"view": place["name"]})
		case["places"][id] = place
	var site: Dictionary = case["places"]["site"]
	var street: Dictionary = pick(_data["places"]["streets"])
	site["address"] = "%d %s" % [between(101, street["to"]) * 10 + between(1, 9), street["name"]]
	for id: String in ["hospital", "school", "payee"]:
		case["places"][id] = _put({"name": {"hospital": "the emergency room", "school": "the adult center", "payee": "the payment window"}[id], "sees": []}, id)


## Places are points on a map measured in minutes by car.
func _put(place: Dictionary, group: String, nearest := 7) -> Dictionary:
	place["x"] = between(nearest, 14) * (1 if chance(50) else -1) if group != "site" else 0
	place["y"] = between(0, 8) * (1 if chance(50) else -1) if group != "site" else 0
	place["near"] = group
	return place


# --- People ---


func _pick_people() -> void:
	case["people"] = {}
	var roles: Dictionary = _crime["roles"]
	var limit: int = _crime["people"][1]
	var must := roles.keys().filter(func(role: String) -> bool: return not roles[role].has("chance") or role in _crime.get("requires", []))
	var room := limit - must.size()
	for role: String in roles:
		if role not in must:
			var joins := chance(roles[role]["chance"])
			if roles[role].has("tie_to"):
				_tie = pick(roles[role]["tie_to"].filter(func(other: String) -> bool: return case["people"].has(other)))
			if not joins or room <= 0:
				continue
			room -= 1
		case["people"][role] = _person(role, roles[role])
	for role: String in case["people"]:
		_connect(role, roles[role])


## Names are drawn the same way for every role, so a name never says anything about guilt.
func _person(role: String, spec: Dictionary) -> Dictionary:
	var lists: Dictionary = _data["people"]
	var like: Dictionary = spec.get("like", {})
	var model: Dictionary = case["people"].get(like.get("role", ""), {})
	var shared: Array = like.get("share", []) + _crime.get("share", {}).get(role, [])
	for key: String in like.get("maybe", {}):
		if key not in shared and chance(like["maybe"][key]):
			shared.append(key)
	var person := {"role": role, "sex": pick(["m", "m", "f"]) if model.is_empty() else pick(["m", "f"])}
	if "sex" in shared:
		person["sex"] = model["sex"]
	person.merge(_name(person["sex"], spec, model))
	for key: String in ["height", "build", "smokes", "blood"]:
		person[key.trim_suffix("s")] = pick(lists[key])
	person["hair"] = pick(lists["hair"][person["sex"]])
	var month: int = Words.date_of(case)["month"]
	person["clothes"] = _unused("clothes", lists["clothes"].filter(func(item: String) -> bool: return month < 5 or month > 9 or item not in lists["heavy"]))
	person["mark"] = _unused("mark", lists["marks"])
	person["shoe"] = "size %d, with %s" % [between(8, 12) if person["sex"] == "m" else between(5, 9), pick(lists["soles"])]
	var job: Dictionary = _unused("firm", lists["jobs"], "firm")
	person.merge({"job": job["does"], "firm": job["firm"], "firm_has": job["has"], "print": role, "hand": role})
	person["haunt"] = _unused("haunt", _data["places"]["haunts"])
	person["vehicle"] = {} if chance(25) else {"kind": _unused_kind(), "color": pick(lists["colors"]), "plate": "%s %03d" % [pick(["JRK", "TBN", "LKD", "PWG", "RXC", "BMF", "DHT", "GVS"]), between(100, 999)]}
	person["bandage"] = chance(12) and not case["people"].values().any(func(other: Dictionary) -> bool: return other["bandage"])
	person["life"] = _unused("life", lists["lives"])
	# The two people who tell the most should not sound alike.
	person["manner"] = pick(lists["manners"].filter(func(manner: String) -> bool: return role != "witness" or manner != case["people"]["victim"]["manner"]))
	for key: String in shared:
		if key == "vehicle":
			if not model["vehicle"].is_empty():
				person["vehicle"] = {"kind": model["vehicle"]["kind"], "color": model["vehicle"]["color"], "plate": "%s %03d" % [pick(["KLM", "SDB", "WTR"]), between(100, 999)]}
		else:
			person[key] = model[key]
	if spec.get("job", "") == "site":
		person["job"] = case["places"]["site"]["job"]
	person["home"] = pick(_data["places"]["homes"]).duplicate()
	person["known_by"] = []
	return person


func _name(sex: String, spec: Dictionary, model: Dictionary) -> Dictionary:
	var out := {}
	var tie := {}
	if spec.has("tie_to"):
		tie = pick(_data["people"]["ties"])
	var used := []
	for other: Dictionary in case["people"].values():
		used += [other["first"], other["last"], other["initials"], other["first"].left(2)]
	while true:
		var group: Dictionary = pick(_data["people"]["names"])
		out = {"first": pick(group[sex]), "last": pick(group["last"])}
		var initials: String = out["first"].left(1) + "." + out["last"].left(1) + "."
		if out["first"] in used or out["last"] in used or initials in used or out["first"].left(2) in used:
			continue
		out["initials"] = initials
		break
	if tie.has("same_last"):
		var kin: Dictionary = case["people"][_tie]
		out["last"] = kin["last"]
		out["initials"] = out["first"].left(1) + "." + out["last"].left(1) + "."
		if out["initials"] == kin["initials"]:
			out["first"] = _data["people"]["names"][0][sex].filter(func(name: String) -> bool: return name.left(1) != kin["first"].left(1) and name not in used)[0]
			out["initials"] = out["first"].left(1) + "." + out["last"].left(1) + "."
	out["name"] = out["first"] + " " + out["last"]
	if not tie.is_empty():
		out["tie"] = "%s's %s" % [case["people"][_tie]["name"], tie[sex]]
		out["tie_to"] = _tie
		case["tags"]["tie_" + _tie] = true
	return out


## A choice nobody else in the case has.
func _unused(key: String, from: Array, field := "") -> Variant:
	var taken: Array = case["people"].values().map(func(person: Dictionary) -> Variant: return person[key])
	return pick(from.filter(func(item: Variant) -> bool: return (item[field] if field != "" else item) not in taken))


func _unused_kind() -> String:
	var taken: Array = case["people"].values().map(func(person: Dictionary) -> Variant: return person["vehicle"].get("kind", ""))
	return pick(_data["people"]["vehicles"].filter(func(kind: String) -> bool: return kind not in taken))


## Links to the scene, money trouble and who knows them. Also gives them a home, a workplace and a haunt on the map.
func _connect(role: String, spec: Dictionary) -> void:
	var person: Dictionary = case["people"][role]
	var site := {"site": case["places"]["site"]["name"]}
	if spec.get("link", false):
		var taken: Array = case["people"].values().map(func(other: Dictionary) -> String: return other.get("link", {}).get("id", ""))
		person["link"] = pick(_data["links"][_crime["links"]].filter(func(link: Dictionary) -> bool: return link["id"] not in taken)).duplicate()
	elif spec.get("insider", false):
		person["link"] = {"id": "insider", "text": pick(_data["links"]["insiders"][_crime["links"]])}
	if person.has("link"):
		person["link"]["text"] = Words.fill(person["link"]["text"], site)
		person["errand"] = pick(_data["links"]["errands"][_crime["links"]])
	if spec.get("need", false):
		var others: Array = case["people"].values().map(func(other: Dictionary) -> String: return other.get("need", {}).get("id", ""))
		var need: Dictionary = pick(_data["links"]["needs"].filter(func(option: Dictionary) -> bool: return option["id"] not in others and (not option.has("car") or not person["vehicle"].is_empty()))).duplicate()
		need["text"] = Words.fill(need["text"], {"V": case["people"]["victim"]["name"], "him": "him" if person["sex"] == "m" else "her"})
		need["sum"] = between(26, 118) * 10
		person["need"] = need
	if spec.get("quarrel", false):
		var had: Array = case["people"].values().map(func(other: Dictionary) -> String: return other.get("quarrel", ""))
		person["quarrel"] = pick(_data["links"]["quarrels"][_crime["links"]].filter(func(quarrel: String) -> bool: return quarrel not in had))
	for other: String in spec.get("known_by", {}):
		if chance(spec["known_by"][other]):
			person["known_by"].append(other)
	var near: bool = person.get("link", {}).get("id", "") == "near"
	person["home"]["name"] = "%s's %s" % [person["name"], person["home"]["name"]]
	if spec.has("tie_to"):
		person["home"] = case["people"][_tie]["home"]
		case["places"]["home:" + role] = case["places"]["home:" + _tie]
	else:
		case["places"]["home:" + role] = _put({"name": person["home"]["name"], "sees": []}, "home:" + role)
		# Nobody walks across the county.
		if near or person["vehicle"].is_empty():
			case["places"]["home:" + role]["x"] = 3 if near else between(3, 6)
			case["places"]["home:" + role]["y"] = between(0, 2)
		if role == "offender" and person["vehicle"].is_empty():
			case["places"]["dump"]["x"] = between(2, 6)
			case["places"]["dump"]["y"] = between(0, 2)
	case["places"]["job:" + role] = _put({"name": person["firm"], "sees": []}, "job:" + role)
	case["places"]["haunt:" + role] = _put({"name": person["haunt"]["name"], "sees": []}, "haunt:" + role)


# --- Things ---


func _pick_things() -> void:
	var tags: Dictionary = case["tags"]
	var offender: Dictionary = case["people"]["offender"]
	var things: Dictionary = _data["things"]
	for tag: String in _crime["chances"]:
		if chance(_crime["chances"][tag]):
			tags[tag] = true
	for tag: String in _crime.get("tags", []):
		tags[tag] = true
	if not offender["vehicle"].is_empty():
		tags["vehicle"] = true
	if offender["smoke"] != "":
		tags["smokes"] = true
	if offender["link"].get("inside", false):
		tags["inside"] = true
	if not tags.has("tie_offender"):
		tags.erase("covered_for")
	var goods: String = pick(case["places"]["site"]["goods"])
	case["item"] = things["goods"][goods].duplicate()
	case["item"]["kind"] = goods
	case["kit"] = {}
	for key: String in _crime["kit"]:
		var from: Array = things[_crime["kit"][key]]
		# Somebody the victim knows covers their face, or the victim would simply name them.
		if from[0] is Dictionary and from[0].has("hides") and _crime.has("hide_from") and _crime["hide_from"] in offender["known_by"]:
			from = from.filter(func(cover: Dictionary) -> bool: return "face" in cover["hides"])
		if tags.has("item") and case["item"].has("big"):
			from = from.filter(func(thing: Variant) -> bool: return thing is String or not thing.has("small"))
		case["kit"][key] = pick(from)
	if tags.has("item"):
		tags["fate_" + case["item"]["fate"]] = true
		for tag: String in case["item"]["tags"]:
			tags[tag] = true
	if "victim" in offender["known_by"]:
		tags["victim_knows"] = true
	case["cash"] = between(_crime["cash"][0], _crime["cash"][1])
	case["left"] = case["cash"] * between(20, 45) / 100
	case["paid"] = mini(case["cash"] * between(30, 50) / 100, offender["need"]["sum"])
	case["hoard"] = case["cash"] * between(50, 75) / 100
	for person: Dictionary in case["people"].values():
		person["own_thing"] = pick(things["own_things"])
		person["own_price"] = between(9, 24) * 10
		person["paid"] = case["paid"] if person["role"] == "offender" else person["own_price"] - between(1, 5) * 5
	case["share"] = maxi(15, case["cash"] * between(18, 28) / 100 / 5 * 5)
	while true:
		var alias := _name("m" if offender["sex"] == "m" else "f", {}, {})
		if case["people"].values().all(func(person: Dictionary) -> bool: return person["last"] != alias["last"]):
			case["alias"] = alias["name"]
			break


func _set_slots() -> void:
	var site: Dictionary = case["places"]["site"]
	var slots := {
		"site": site["name"], "site_first": site["first"], "street_name": site["address"], "view": case["places"]["view"]["name"], "doing": case["places"]["view"]["doing"],
		"cash": case["cash"], "left": case["left"], "hoard": case["hoard"], "share": case["share"], "alias": case["alias"],
		"item": case["item"]["name"], "item_short": case["item"]["short"], "item_is": "are" if case["item"].has("plural") else "is", "item_was": "were" if case["item"].has("plural") else "was", "item_them": "them" if case["item"].has("plural") else "it", "item_id": case["item"]["id_text"],
		"the_container": "the " + case["kit"]["container"]["text"].trim_prefix("an ").trim_prefix("a "),
		"and_item": " and %s" % case["item"]["name"] if case["tags"].has("item") else "",
		"loot": "$%d in cash%s" % [case["cash"], " and %s" % case["item"]["name"] if case["tags"].has("item") else ""],
	}
	for key: String in ["counter", "door", "asked", "hides", "floor", "opening", "bed", "inside"]:
		if site.has(key):
			slots[key] = site[key]
	for id: String in _crime["places"]:
		slots.get_or_add(id, case["places"][id]["name"])
	slots.get_or_add("floor", "the side table")
	for key: String in case["kit"]:
		if case["kit"][key] is String:
			slots[key] = case["kit"][key]
		else:
			slots[key] = case["kit"][key]["text"]
	for pair: Array in [["V", "victim"], ["Wt", "witness"], ["O", "offender"], ["A", "associate"], ["Wr", "wrong"], ["I", "helper"]]:
		if case["people"].has(pair[1]):
			var person: Dictionary = case["people"][pair[1]]
			var own := Words.person_slots(person)
			slots[pair[0]] = person["name"]
			slots[pair[0] + "_him"] = own["him"]
			slots[pair[0] + "_he"] = own["he"]
			slots[pair[0] + "_first"] = person["first"]
			if pair[0] == "V":
				slots["V_job"] = person["job"]
	slots["freed"] = Words.fill(pick(_data["things"]["freed"]), slots)
	slots.merge(_crime["words"])
	if _crime.has("households"):
		case["household"] = pick(_crime["households"])
	case["slots"] = slots
