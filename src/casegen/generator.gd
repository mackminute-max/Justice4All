extends RefCounted
## Makes a complete case from a crime type, a seed and a choice of complication. The same three always give the same case.
## The engine knows people, places, objects, time and traces. What a crime consists of is in data/casegen.

const Cast := preload("res://src/casegen/cast.gd")
const Catalog := preload("res://src/io/catalog.gd")
const Check := preload("res://src/casegen/check.gd")
const Clues := preload("res://src/casegen/clues.gd")
const RngStream := preload("res://src/core/rng_stream.gd")
const Timeline := preload("res://src/casegen/timeline.gd")

## Raise this whenever a change to the engine or its data gives old seeds new cases.
const VERSION := 2
const FOLDER := "res://data/casegen/"
const CRIMES := ["robbery", "burglary"]
const COMPLICATED := 25  # cases in a hundred that get a complication when it is left to chance
const ATTEMPTS := 400

static var _data := {}


static func data() -> Dictionary:
	if _data.is_empty():
		for id: String in ["people", "places", "things", "links", "actions", "speech", "complications"]:
			_data[id] = Catalog.load_json(FOLDER + id + ".json")
		_data["crimes"] = {}
		for id: String in CRIMES:
			_data["crimes"][id] = Catalog.load_json(FOLDER + "crimes/%s.json" % id)
	return _data


## `complication` is "random", "none" or an id from complications.json.
## The case has a "discarded" list with the reason for every attempt that failed a check.
static func generate(crime_id: String, run_seed: int, complication := "random") -> Dictionary:
	var all := data()
	var chosen := complication
	if complication == "random":
		var dice := RngStream.new(run_seed, "casegen/%s/complication" % crime_id)
		var ids: Array = all["complications"].keys()
		chosen = "none"
		if dice.below(100) < COMPLICATED:
			chosen = ids[dice.below(ids.size())]
	var crime := _with_complication(all["crimes"][crime_id], all["complications"].get(chosen, {}))
	var discarded: Array[String] = []
	for attempt in ATTEMPTS:
		var rng := RngStream.new(run_seed, "casegen/%s/%s/%d" % [crime_id, chosen, attempt])
		var case := {"crime": crime_id, "seed": run_seed, "asked": complication, "complication": chosen, "attempt": attempt}
		Cast.new(rng, all, crime, case)
		Timeline.new(rng, case, crime, all["actions"])
		Clues.new(rng, all, crime, case)
		case["report_text"] = Timeline.Words.fill(_report(rng, case, crime), _report_slots(case))
		var check := Check.new(case, crime)
		if check.problems.is_empty():
			case["discarded"] = discarded
			case["check"] = check.report
			case["ways"] = _ways(case, crime, check)
			return case
		discarded.append(check.problems[0])
	push_error("No fair case for %s seed %d (%s)" % [crime_id, run_seed, chosen])
	return {"discarded": discarded}


static func _report(rng: RefCounted, case: Dictionary, crime: Dictionary) -> String:
	var fitting: Array = crime["report"].filter(func(option: Variant) -> bool: return option is String or Timeline.tags_match(option["if"], case["tags"]))
	var chosen: Variant = fitting[rng.below(fitting.size())]
	return chosen if chosen is String else chosen["text"]


static func _with_complication(crime: Dictionary, extra: Dictionary) -> Dictionary:
	var out := crime.duplicate(true)
	for key: String in extra:
		if key in ["name", "truth"]:
			continue
		if extra[key] is Array:
			out[key] = out.get(key, []) + extra[key]
		elif extra[key] is Dictionary:
			out[key] = out.get(key, {}).merged(extra[key], true)
		else:
			out[key] = extra[key]
	return out


static func _report_slots(case: Dictionary) -> Dictionary:
	var Words := Timeline.Words
	var t: int = case["anchor"]
	var slots: Dictionary = case["slots"].duplicate()
	slots.merge({"date": Words.date_text(case, t), "weekday": Words.weekday(case, t), "clock": Words.clock(t), "clock_after": Words.clock(t + 12), "job": case["people"]["victim"]["job"]})
	for event: Dictionary in case["events"]:
		if event["step"].has("id"):
			slots[event["step"]["id"] + "_clock"] = Words.clock(event["t"])
	return slots


## For each key fact, the items that help to prove it.
static func _ways(case: Dictionary, crime: Dictionary, check: RefCounted) -> Array:
	var out := []
	for fact: Dictionary in crime["facts"]:
		out.append({"name": Timeline.Words.fill(fact["name"], case["slots"]), "items": check.ways(fact)})
	for role: String in check.suspects():
		out.append({"name": "It wasn't %s" % case["people"][role]["name"], "items": range(case["items"].size()).filter(func(index: int) -> bool: return not check.clearing([index], role).is_empty())})
	return out
