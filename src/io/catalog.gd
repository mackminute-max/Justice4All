extends RefCounted
## Loads authored JSON. JSON numbers arrive as floats, so whole numbers become ints here.


static func load_json(path: String) -> Variant:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("Cannot read %s" % path)
		return null
	var json := JSON.new()
	if json.parse(text) != OK:
		push_error("%s line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return null
	return integers(json.data)


## Returns the named court ruleset, "document" or "tuned".
static func court_rules(ruleset: String) -> Dictionary:
	var all: Dictionary = load_json("res://data/court_rules.json")
	var rules: Dictionary = all["shared"].duplicate(true)
	rules.merge(all["rulesets"][ruleset], true)
	return rules


static func attorneys() -> Dictionary:
	return load_json("res://data/attorneys.json")


static func trial_case(id: String) -> Dictionary:
	return load_json("res://data/trials/%s.json" % id)


## Lists problems in a trial file. An empty list means the file is valid.
static func validate_trial_case(data: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var issues: Array = data.get("issues", [])
	if issues.is_empty() or issues.size() > 3:
		errors.append("a charge needs one to three issues")
	var seen := {}
	for source: Dictionary in data.get("state_sources", []) + data.get("defense_sources", []):
		if seen.has(source["id"]):
			errors.append("duplicate source %s" % source["id"])
		seen[source["id"]] = true
		if String(source.get("origin", "")).is_empty():
			errors.append("%s has no origin" % source["id"])
		if source.get("kind") not in ["witness", "exhibit"]:
			errors.append("%s has an unknown kind" % source["id"])
		if source.get("finding") not in ["strong", "probable", "uncertain"]:
			errors.append("%s has an unknown finding" % source["id"])
		for claim: Dictionary in source.get("claims", []):
			if seen.has(claim["id"]):
				errors.append("duplicate claim %s" % claim["id"])
			seen[claim["id"]] = true
			if claim["issues"].is_empty():
				errors.append("%s supports no issue" % claim["id"])
			for issue: String in claim["issues"]:
				if issue not in issues:
					errors.append("%s names unknown issue %s" % [claim["id"], issue])
	return errors


## Turns whole floats back into ints, because JSON has only one number type.
static func integers(value: Variant) -> Variant:
	if value is float and value == floorf(value):
		return int(value)
	if value is Array:
		return value.map(integers)
	if value is Dictionary:
		var out := {}
		for key: Variant in value:
			out[key] = integers(value[key])
		return out
	return value
