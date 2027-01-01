extends "res://tests/suite.gd"
## The tutorials: every screen's ids exist, every article can be found, and the numbers in them are the rules' own.

const Catalog := preload("res://src/io/catalog.gd")
const Tutorials := preload("res://ui/look/tutorials.gd")

const SCREENS := ["res://ui/case", "res://ui/court", "res://ui/look"]
const NUMBERS := {1: "one", 2: "two", 3: "three", 4: "four", 5: "five", 6: "six", 8: "eight"}


func test_tutorials_screens_name_real_ones() -> void:
	var used := {}
	var quoted := RegEx.create_from_string("\"([a-z_]+)\"")
	for folder: String in SCREENS:
		for file: String in DirAccess.get_files_at(folder):
			var code := FileAccess.get_file_as_string(folder.path_join(file)) if file.ends_with(".gd") else ""
			if not code.contains("func lessons()"):
				continue
			for line: String in code.get_slice("func lessons()", 1).split("\n"):
				if not line.contains("return [") and not line.contains("out") and not line.contains("else ["):
					continue
				for hit: RegExMatch in quoted.search_all(line):
					if not Tutorials.article(hit.get_string(1)).is_empty():
						used[hit.get_string(1)] = true
	for one: Dictionary in Tutorials.all():
		if one["group"] != Tutorials.GLOSSARY:
			ok(used.has(one["id"]), "some screen shows \"%s\"" % one["id"])
			ok(one["group"] in Tutorials.groups(), "%s has a topic" % one["id"])
			ok(one["lines"].size() >= 1 and " ".join(one["lines"]).length() < 420, "%s is short enough to read" % one["id"])


## Nothing in them is about this case.
func test_tutorials_give_nothing_away() -> void:
	var case: Dictionary = Catalog.load_json("res://data/investigation/starlite.json")
	var names := []
	for id: String in case["people"]:
		names.append_array(case["cards"][id]["title"].split(" ") if case["cards"].has(id) else [])
	names = names.filter(func(name_: String) -> bool: return name_.length() > 3)
	for one: Dictionary in Tutorials.all():
		if one["group"] == Tutorials.GLOSSARY:
			continue
		var text: String = " ".join([one["title"]] + one["lines"] + [one.get("cost", "")] + one.get("more", []))
		for name_: String in names:
			ok(not RegEx.create_from_string("\\b%s\\b" % name_).search(text), "%s doesn't name %s" % [one["id"], name_])
		ok(not text.contains("—") and not text.contains("half day") and not text.contains("block"), "%s uses the game's own words" % one["id"])


func test_tutorials_numbers_are_the_rules() -> void:
	var police: Dictionary = Catalog.load_json("res://data/investigation/rules.json")
	var court: Dictionary = Catalog.load_json("res://data/prosecution/rules.json")
	var says := func(id: String, words: String) -> void:
		var one := Tutorials.article(id)
		var text: String = " ".join(one["lines"] + [one.get("cost", "")] + one.get("more", [])).to_lower()
		ok(text.contains(words.to_lower()), "%s says \"%s\"" % [id, words])
	says.call("half_shifts", "%s half shifts" % NUMBERS[int(police["blocks"])])
	says.call("rush", "%d markers" % int(police["scene"]["rush_limit"]))
	says.call("canvass", "%s interviews" % NUMBERS[int(police["scene"]["interviews"])])
	says.call("calls", "%s calls" % NUMBERS[int(police["calls"])])
	says.call("records", "%s requests a day" % NUMBERS[int(police["records_per_shift"])])
	says.call("favors", "start with %s" % NUMBERS[int(police["favors"])])
	says.call("lab", "%s tests or fewer" % NUMBERS[int(police["lab"]["few"])])
	says.call("lab", "more than %d" % int(police["lab"]["many"]))
	says.call("appearance", "%s half shifts after" % NUMBERS[int(police["after_arrest"])])
	says.call("story", "%s witnesses" % NUMBERS[int(court["witnesses"])])
	says.call("plea", "%s offers" % NUMBERS[int(court["pretrial"]["plea"]["tries"])])


func test_tutorials_search_and_index() -> void:
	equal(Tutorials.search("rush")[0]["id"], "rush", "the name comes first")
	equal(Tutorials.search("lawyer patience")[0]["id"], "readings", "every word has to be there")
	ok(Tutorials.search("zzz").is_empty(), "and nothing is nothing")
	var rows := Tutorials.index()
	ok(rows.size() > 100, "the index has more in it than the titles")
	for i in range(1, rows.size()):
		ok(rows[i - 1][0].naturalnocasecmp_to(rows[i][0]) <= 0, "%s comes before %s" % [rows[i - 1][0], rows[i][0]])
	equal(Tutorials.search("hearsay").any(func(one: Dictionary) -> bool: return one["group"] == Tutorials.GLOSSARY), true, "the words the game explains are in it too")
