extends "res://tests/suite.gd"
## Generated cases. A larger run is in tools/casegen_report.gd.

const Check := preload("res://src/casegen/check.gd")
const Clues := preload("res://src/casegen/clues.gd")
const Generator := preload("res://src/casegen/generator.gd")
const Writer := preload("res://src/casegen/writer.gd")
const COUNT := 40


func test_casegen_every_case_is_fair() -> void:
	for crime: String in Generator.CRIMES:
		for run_seed in range(1, COUNT + 1):
			var case := Generator.generate(crime, run_seed)
			ok(case.has("items"), "%s %d has a case" % [crime, run_seed])
			ok(case["discarded"].size() < 100, "%s %d didn't take too many tries" % [crime, run_seed])


func test_casegen_same_seed_same_case() -> void:
	for crime: String in Generator.CRIMES:
		for asked: String in ["random", "none"] + Generator.data()["complications"].keys():
			equal(JSON.stringify(Generator.generate(crime, 7, asked)), JSON.stringify(Generator.generate(crime, 7, asked)), "%s with %s" % [crime, asked])


## Written down so that a change to old seeds is noticed. If it is meant, raise Generator.VERSION and update the numbers.
func test_casegen_known_cases() -> void:
	var known := {"robbery": "6f19d414b7cd07d1", "burglary": "c0289c2663e891b6"}
	for crime: String in known:
		var text := ""
		for run_seed in range(1, 6):
			text += _everything(Generator.generate(crime, run_seed))
		equal(text.sha256_text().left(16), known[crime], crime)


func test_casegen_complications_can_be_chosen() -> void:
	for crime: String in Generator.CRIMES:
		for id: String in Generator.data()["complications"]:
			for run_seed in range(1, 9):
				var case := Generator.generate(crime, run_seed, id)
				equal(case["complication"], id, "%s %d" % [crime, run_seed])
				equal(Writer.truth(case)[1]["lines"][0].begins_with(Generator.data()["complications"][id]["name"]), true, "the truth names it")
		equal(Generator.generate(crime, 3, "none")["complication"], "none", "none means none")


func test_casegen_text_is_complete() -> void:
	for crime: String in Generator.CRIMES:
		for run_seed in range(1, COUNT + 1):
			var text := _everything(Generator.generate(crime, run_seed))
			for bad: String in ["{", "}", "..", "<null>", "  ", " a a ", " the the ", "with with"]:
				ok(not text.contains(bad), "%s %d contains \"%s\"" % [crime, run_seed, bad])


## The player's first page must not say or hint that a case has a complication, or who did it.
func test_casegen_first_view_keeps_the_secret() -> void:
	for crime: String in Generator.CRIMES:
		for id: String in Generator.data()["complications"]:
			var case := Generator.generate(crime, 11, id)
			var text := Writer.plain(Writer.first_view(case))
			ok(not text.contains(Generator.data()["complications"][id]["name"]), "no complication named")
			for item: Dictionary in case["items"]:
				if item["view"] != "first":
					ok(not text.contains(item["text"]) or item["text"].length() < 12, "hidden until somebody is named: " + item["text"])


## Every piece of evidence comes from an event on the timeline and shows its actor as they are.
func test_casegen_evidence_matches_the_truth() -> void:
	for crime: String in Generator.CRIMES:
		for run_seed in range(1, COUNT + 1):
			var case := Generator.generate(crime, run_seed)
			var events := {}
			for event: Dictionary in case["events"]:
				events[event["id"]] = event
			for item: Dictionary in case["items"]:
				if item["fits"].is_empty():
					continue
				if item.has("event"):
					var actor: Dictionary = case["people"][events[item["event"]]["who"]]
					for key: String in item["fits"]:
						equal(str(item["fits"][key]), Clues.value(actor, key), "%s %d: %s" % [crime, run_seed, key])


## Taking the offender's strongest evidence away must be noticed.
func test_casegen_check_refuses_a_thin_case() -> void:
	var case := Generator.generate("robbery", 1)
	var crime: Dictionary = Generator.data()["crimes"]["robbery"]
	ok(Check.new(case, crime).problems.is_empty(), "the whole case passes")
	case["items"] = case["items"].filter(func(item: Dictionary) -> bool: return "goods" not in item["shows"])
	ok(not Check.new(case, crime).problems.is_empty(), "without the goods it fails")


## Crime types are data. If one is named in the engine, something belongs in its file instead.
func test_casegen_engine_knows_no_crime() -> void:
	for file: String in DirAccess.get_files_at("res://src/casegen"):
		if not file.ends_with(".gd") or file == "generator.gd":
			continue
		var text := FileAccess.get_file_as_string("res://src/casegen/" + file).to_lower()
		for word: String in ["robber", "burglar"]:
			ok(not text.contains(word), "%s mentions \"%s\"" % [file, word])


## Names come from the same lists for everybody, whatever part they play.
func test_casegen_names_are_blind_to_role() -> void:
	var groups: Array = Generator.data()["people"]["names"]
	var counts := {"offender": [], "victim": []}
	for role: String in counts:
		counts[role].resize(groups.size())
		counts[role].fill(0)
	for run_seed in range(1, 181):
		var case := Generator.generate("robbery", run_seed, "none")
		for role: String in counts:
			for index in groups.size():
				if case["people"][role]["last"] in groups[index]["last"]:
					counts[role][index] += 1
	for role: String in counts:
		for index in groups.size():
			ok(counts[role][index] > 12 and counts[role][index] < 52, "%s, list %d: %d of 180, about 30 expected" % [role, index, counts[role][index]])


func test_casegen_complications_are_uncommon() -> void:
	var count := 0
	for run_seed in range(1, 201):
		if Generator.generate("robbery", run_seed)["complication"] != "none":
			count += 1
	ok(count > 32 and count < 70, "%d of 200 have a complication, about 50 expected" % count)


func _everything(case: Dictionary) -> String:
	var text := Writer.plain(Writer.first_view(case)) + Writer.plain(Writer.truth(case))
	for role: String in Writer.suspects(case):
		text += Writer.plain(Writer.focus(case, role))
	return text
