extends RefCounted
## Decides whether a case is fair. It works the case the way a player could, shift by shift, once with everything
## and once for each source of evidence taken away. If every key fact survives every loss, it has two independent ways to be found.

const Clues := preload("res://src/casegen/clues.gd")
const Timeline := preload("res://src/casegen/timeline.gd")
const START := ["name:victim", "name:witness"]
const FAR := 1 << 30

var problems: Array[String] = []
var report := {}
var _case: Dictionary
var _crime: Dictionary
var _items: Array
var _visits := {}  # visit -> bit
var _points: Array[Dictionary] = []  # per item: role -> strength


func _init(case: Dictionary, crime: Dictionary) -> void:
	_case = case
	_crime = crime
	_items = case["items"]
	for item: Dictionary in _items:
		if not _visits.has(item["visit"]):
			_visits[item["visit"]] = 1 << _visits.size()
		var points := {}
		for role: String in case["people"]:
			points[role] = Clues.strength(item, case["people"][role])
		_points.append(points)
	if _visits.size() > 62:
		problems.append("too many places to look")
		return
	_check_timeline()
	_check_text()
	if problems.is_empty():
		_check_fit()
	if problems.is_empty():
		_check_routes()


## Nobody is in two places at once, and everybody has time to travel.
func _check_timeline() -> void:
	for role: String in _case["people"]:
		var last := {}
		for event: Dictionary in _case["events"]:
			if event["who"] != role and event["with"] != role:
				continue
			# Someone else's event only fixes where this person is at that minute.
			var trip := 0 if last.is_empty() else Timeline.travel(_case, role, last["place"], event["place"])
			if trip > 0 and event["t"] < last["end"] + trip:
				problems.append("no time to travel")
				return
			if last.is_empty() or event["end"] >= last["end"] or event["place"] != last["place"]:
				last = event
	if _case["events"][-1]["end"] > _opens() and _case["events"].any(func(event: Dictionary) -> bool: return event["t"] > _opens()):
		problems.append("something happens after the case opens")


func _opens() -> int:
	return _crime["opens"]["day"] * 1440 + Timeline.Words.minutes(_crime["opens"]["at"])


func _check_text() -> void:
	for item: Dictionary in _items:
		if "{" in item["text"] or "{" in item["label"]:
			problems.append("unfilled text: %s" % item["text"])


## Nobody else may match the evidence nearly as well as the offender.
func _check_fit() -> void:
	report["fit"] = {}
	for role: String in _case["people"]:
		var total := 0
		for fact: Dictionary in _crime["facts"]:
			if fact.get("grounds", false):
				total += _known(range(_items.size()), fact, role)
		for item: Dictionary in _items:
			if item["about"] == role and item.get("against", 0) >= 4:
				total -= 2
		report["fit"][role] = total
	for role: String in _case["people"]:
		if role != "offender" and report["fit"][role] > report["fit"]["offender"] - 3:
			problems.append("somebody else fits as well")
			return
	for role: String in suspects():
		if clearing(range(_items.size()), role).size() < 2:
			problems.append("an innocent person can't be cleared")
			return


## Innocent people the file points at.
func suspects() -> Array:
	return _case["people"].keys().filter(func(role: String) -> bool: return role == "wrong" or role != "offender" and report["fit"][role] >= 2)


## Sources that show a person was somewhere else when it happened.
func clearing(found: Array, role: String) -> Array:
	var sources := {}
	for index: int in found:
		var puts: Dictionary = _items[index].get("puts", {})
		if puts.is_empty() or puts["who"] != role:
			continue
		var gap := maxi(0, maxi(puts["from"] - _case["anchor"], _case["anchor"] - puts["to"]))
		if _case["places"][puts["place"]]["near"] != "site" and Timeline.travel(_case, role, puts["place"], "site") > gap + 3:
			sources[_items[index]["source"]] = true
	return sources.keys()


func _subject(fact: Dictionary) -> String:
	return "offender" if fact.get("person", false) else fact.get("about", "")


func _worth(index: int, fact: Dictionary, role: String) -> int:
	var item: Dictionary = _items[index]
	if fact["id"] not in item["shows"] or item.get("lie", false):
		return 0
	if role != "":
		return _points[index][role]
	return maxi(item["strength"], 1 if not item["fits"].is_empty() else 0)


## How well a set of items supports a fact about somebody. Items from one source count once, at the strongest.
func _known(found: Array, fact: Dictionary, role: String) -> int:
	var best := {}
	for index: int in found:
		var worth := _worth(index, fact, role)
		if worth > 0:
			best[_items[index]["source"]] = maxi(best.get(_items[index]["source"], 0), worth)
	return best.values().reduce(func(a: int, b: int) -> int: return a + b, 0)


## The items that help with a fact, for the truth page.
func ways(fact: Dictionary) -> Array:
	return range(_items.size()).filter(func(index: int) -> bool: return _worth(index, fact, _subject(fact)) > 0)


func _check_routes() -> void:
	var result := _work("")
	report["shifts"] = result["shifts"]
	report["actions"] = result["actions"]
	if result["missing"] != "":
		problems.append("can't find: " + result["missing"])
		return
	var sources := {}
	for index in _items.size():
		if _crime["facts"].any(func(fact: Dictionary) -> bool: return _worth(index, fact, _subject(fact)) > 0) or not _items[index]["gives"].is_empty() or _items[index].has("puts"):
			sources[_items[index]["source"]] = true
	for source: String in sources:
		result = _work(source)
		if result["missing"] != "":
			problems.append("only one way to find: " + result["missing"])
			return
		report["shifts"] = maxi(report["shifts"], result["shifts"])


# --- Working the case ---


func _missing(found: Array, keys: Dictionary) -> String:
	for fact: Dictionary in _crime["facts"]:
		# What an innocent person is hiding only matters once somebody has brought them up.
		if fact.get("moot", false) and not keys.has("name:wrong"):
			continue
		if _known(found, fact, _subject(fact)) < fact["enough"]:
			return fact["id"]
	for role: String in suspects():
		if keys.has("name:" + role) and clearing(found, role).is_empty():
			return "clearing"
	return ""


func _keys_from(index: int) -> Array:
	var keys: Array = _items[index]["gives"] + ["item:" + _items[index]["id"]]
	for fact: Dictionary in _crime["facts"]:
		if fact.get("grounds", false):
			for role: String in _case["people"]:
				if _worth(index, fact, role) > 0:
					keys.append("grounds:" + role)
	return keys


## Plays the case without one source: first a plan for reaching everything cheaply, then the plan shift by shift.
## Visits to a lab give their results at the start of the next shift.
func _work(without: String) -> Dictionary:
	var usable := range(_items.size()).filter(func(index: int) -> bool: return _items[index]["source"] != without)
	var given: Array = usable.map(_keys_from)
	var cost := _plan(usable, given)
	var plan := _choose(cost)
	var keys := {}
	for key: String in START:
		keys[key] = true
	var found := []
	var got := {}
	var visited := 0
	var actions := 0
	for shift: int in _crime["shifts"]:
		var results := []
		for action: int in _crime["actions_per_shift"]:
			var best := ""
			var rank := 0
			for position in usable.size():
				var item: Dictionary = _items[usable[position]]
				var bit: int = _visits[item["visit"]]
				if got.has(usable[position]) or not plan & bit or not _open(item, keys):
					continue
				var score := (4 if item["visit"].begins_with("lab:") else 0) + (2 if not visited & bit else 1)
				if score > rank:
					rank = score
					best = item["visit"]
			if best == "":
				break
			actions += 1
			visited |= _visits[best]
			var fresh := range(usable.size()).filter(func(position: int) -> bool: return _items[usable[position]]["visit"] == best and not got.has(usable[position]) and _open(_items[usable[position]], keys))
			for position: int in fresh:
				got[usable[position]] = true
			if best.begins_with("lab:"):
				results.append_array(fresh)
			else:
				_learn(fresh, usable, given, keys, found)
			if _missing(found, keys) == "":
				return {"missing": "", "shifts": shift + 1, "actions": actions}
		_learn(results, usable, given, keys, found)
		if shift + 1 < _crime["shifts"] and _missing(found, keys) == "":
			return {"missing": "", "shifts": shift + 2, "actions": actions}
	return {"missing": _missing(found, keys), "shifts": 0, "actions": actions}


func _learn(positions: Array, usable: Array, given: Array, keys: Dictionary, found: Array) -> void:
	for position: int in positions:
		found.append(usable[position])
		for key: String in given[position]:
			keys[key] = true


func _open(item: Dictionary, keys: Dictionary) -> bool:
	for group: Array in item["needs"]:
		if not group.any(func(key: String) -> bool: return keys.has(key)):
			return false
	return true


## For every item, a small set of visits that is enough to reach it.
func _plan(usable: Array, given: Array) -> Dictionary:
	var keys := {}
	for key: String in START:
		keys[key] = 0
	var cost := {}
	var changed := true
	while changed:
		changed = false
		for position in usable.size():
			var index: int = usable[position]
			var plan: int = _visits[_items[index]["visit"]]
			var reachable := true
			for group: Array in _items[index]["needs"]:
				var best := -1
				for key: String in group:
					if keys.has(key) and (best < 0 or _size(keys[key] | plan) < _size(best | plan)):
						best = keys[key]
				if best < 0:
					reachable = false
					break
				plan |= best
			if not reachable or cost.has(index) and _size(cost[index]) <= _size(plan):
				continue
			cost[index] = plan
			changed = true
			for key: String in given[position]:
				if not keys.has(key) or _size(plan) < _size(keys[key]):
					keys[key] = plan
	return cost


## Adds the cheapest useful item until every fact has enough.
func _choose(cost: Dictionary) -> int:
	var plan := 0
	for fact: Dictionary in _crime["facts"]:
		var role := _subject(fact)
		var have := []
		while _known(have, fact, role) < fact["enough"]:
			var best := -1
			var price := FAR
			for index: int in cost:
				var gain := _worth(index, fact, role)
				if gain == 0 or index in have or _known(have + [index], fact, role) == _known(have, fact, role):
					continue
				var extra := (_size(plan | cost[index]) - _size(plan)) * 4 - gain * 3
				if extra < price:
					price = extra
					best = index
			if best < 0:
				break
			have.append(best)
			plan |= cost[best]
	for role: String in suspects():
		var best := -1
		for index: int in cost:
			if not clearing([index], role).is_empty() and (best < 0 or _size(plan | cost[index]) < _size(plan | cost[best])):
				best = index
		if best >= 0:
			plan |= cost[best]
	return plan


static func _size(bits: int) -> int:
	var count := 0
	while bits:
		bits &= bits - 1
		count += 1
	return count
