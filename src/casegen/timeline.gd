extends RefCounted
## Plays the crime out. Turns the steps in the data into events with a minute, a place and an actor. The list of events is the truth.

const Words := preload("res://src/casegen/words.gd")

var _case: Dictionary
var _rng: RefCounted
var _actions: Dictionary
var _order := 0


func _init(rng: RefCounted, case: Dictionary, crime: Dictionary, actions: Dictionary) -> void:
	_rng = rng
	_case = case
	_actions = actions
	var steps: Array[Dictionary] = []
	for step: Dictionary in crime["steps"]:
		steps.append_array(_expand(step))
	var events: Array[Dictionary] = []
	var anchor := _place_chain(steps, crime, events)
	case["anchor"] = anchor
	for step: Dictionary in steps:
		if not step.has("after") and not step.has("follows"):
			events.append(_event(step, _start(step, anchor)))
	# Something done while another event is going on, such as dropping a thing during a visit.
	for step: Dictionary in steps:
		for other: Dictionary in events.filter(func(event: Dictionary) -> bool: return step.has("follows") and event["step"].get("id", "") == step["follows"]):
			events.append(_event(step, other["t"] + 1))
	for event: Dictionary in events:
		if event["step"].has("until"):
			event["end"] = _until(event["step"]["until"], anchor)
	events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["order"] < b["order"] if a["t"] == b["t"] else a["t"] < b["t"])
	case["events"] = events



## Chooses among alternatives and drops steps whose conditions or people are missing.
func _expand(step: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not _possible(step) or step.has("chance") and _rng.below(100) >= step["chance"]:
		return out
	if not step.has("pick"):
		for tag: String in _actions[step["act"]].get("sets", []):
			_case["tags"][tag] = true
		for tag: String in step.get("sets", []):
			_case["tags"][tag] = true
		return [step]
	var options: Array = step["of"].filter(_possible)
	var count: int = mini(step["pick"][0] + _rng.below(step["pick"][1] - step["pick"][0] + 1), options.size())
	var chosen := {}
	while chosen.size() < count:
		chosen[_rng.below(options.size())] = true
	for index in options.size():
		if chosen.has(index):
			out.append_array(_expand(options[index]))
	return out


func _possible(step: Dictionary) -> bool:
	for key: String in ["who", "with"]:
		if step.has(key) and not _case["people"].has(step[key]):
			return false
	return tags_match(step.get("if", []), _case["tags"])


static func tags_match(wanted: Array, tags: Dictionary) -> bool:
	return wanted.all(func(tag: String) -> bool: return not tags.has(tag.substr(1)) if tag.begins_with("!") else tags.has(tag))


## The offender's steps follow each other, travel included. The whole chain is then moved so that the anchor step lands in the crime's hours.
func _place_chain(steps: Array[Dictionary], crime: Dictionary, events: Array[Dictionary]) -> int:
	var t := 0
	var at := ""
	var anchor := 0
	for step: Dictionary in steps:
		if not step.has("after"):
			continue
		if at != "":
			t += travel(_case, step["who"], at, step["place"]) + _roll(step["after"])
		at = step["place"]
		if step.get("anchor", false):
			anchor = t
		var event := _event(step, t)
		events.append(event)
		t = event["end"]
	var wanted := _roll([Words.minutes(crime["anchor"]["from"]), Words.minutes(crime["anchor"]["to"])])
	for event in events:
		event["t"] += wanted - anchor
		event["end"] += wanted - anchor
	return wanted


func _event(step: Dictionary, t: int) -> Dictionary:
	_order += 1
	var action: Dictionary = _actions[step["act"]]
	var with: String = step.get("with", "")
	# Somebody who may be there is there if this is their home.
	if step.has("maybe_with") and is_same(_case["places"].get("home:" + step["maybe_with"]), _case["places"][step["place"]]):
		with = step["maybe_with"]
	return {
		"id": "ev%d" % _order, "order": _order, "who": step["who"], "act": step["act"], "place": step["place"], "t": t, "end": t + int(step.get("lasts", action.get("lasts", 0))),
		"with": with if _case["people"].has(with) else "", "masked": step.get("masked", false), "step": step,
	}


func _start(step: Dictionary, anchor: int) -> int:
	if step.has("rel"):
		return anchor + _roll(step["rel"])
	var at: Dictionary = step["at"]
	return at["day"] * Words.DAY + _roll([Words.minutes(at["from"]), Words.minutes(at["to"])])


func _until(until: Dictionary, anchor: int) -> int:
	return anchor + _roll(until["rel"]) if until.has("rel") else until["day"] * Words.DAY + Words.minutes(until["at"])


func _roll(span: Array) -> int:
	return span[0] + _rng.below(span[1] - span[0] + 1)


## Minutes between two places. Without a car it takes twice as long.
static func travel(case: Dictionary, role: String, from: String, to: String) -> int:
	var a: Dictionary = case["places"][from]
	var b: Dictionary = case["places"][to]
	if a["near"] == b["near"]:
		return 0
	var minutes := maxi(3, absi(a["x"] - b["x"]) + absi(a["y"] - b["y"]))
	return minutes * (2 if case["people"][role]["vehicle"].is_empty() else 1)


## The event a person is in the middle of, or an empty dictionary.
static func during(case: Dictionary, role: String, t: int) -> Dictionary:
	for event: Dictionary in case["events"]:
		if event["who"] == role and event["t"] <= t and event["end"] >= t and event["end"] > event["t"]:
			return event
	return {}
