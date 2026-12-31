extends "res://tests/suite.gd"
## The rebuilt courtroom: that every route can be played and saved, that nothing is random or missing, and the rules a player relies on.

const Catalog := preload("res://src/io/catalog.gd")
const Player := preload("res://tools/prosecution_player.gd")
const SafeSave := preload("res://src/io/safe_save.gd")
const Pages := preload("res://ui/court/pages.gd")
const Trial := preload("res://src/prosecution/trial.gd")


func _cases() -> Array:
	return Catalog.load_json("res://data/prosecution/starlite_ready.json")


func _trial(which: int) -> Trial:
	return Trial.new(Trial.Investigation.restore(_cases()[which]))


## A trial with the first witness on the stand.
func _in_court(which: int, who := "nora") -> Trial:
	var trial := _trial(which)
	for command: Dictionary in [{"type": "begin", "team": ["cole", "grant"]}, {"type": "openings_done"}, {"type": "call", "witness": who, "by": "cole"}]:
		equal(trial.dispatch(command), "", "start of the trial")
	return trial


func _state(trial: Trial) -> String:
	return JSON.stringify([trial.stage, trial.witness, trial.heard, trial.standing, trial.broken, trial.nerves, trial.attention, trial.trust, trial.asked, trial.log, trial.face, trial.outcome, trial.moments, trial.case_file])


func test_counsel_table_requires_a_real_witness_and_question() -> void:
	var trial := _trial(0)
	for command: Dictionary in [{"type": "begin", "team": ["cole", "grant"]}, {"type": "openings_done"}]:
		equal(trial.dispatch(command), "", "open the trial")
	var call_price := {"type": "call", "by": "grant", "witness": "price"}
	ok("price" not in trial.order, "Price was not on this list")
	ok(trial.dispatch(call_price.merged({"subject": "s_nora_robbery"})) != "", "he can't repeat Nora's story")
	ok(trial.called.is_empty() and trial.first_question.is_empty(), "no slot lost on refusal")
	equal(trial.dispatch(call_price.merged({"subject": "i_tape"})), "", "call someone off the list")
	var again: Trial = Trial.restore(trial.to_save())
	equal(again.subjects("price")[0], "i_tape", "the question is on the clipboard after loading")
	ok(not again.is_ready("i_tape") and not again.heard.has("i_tape"), "neither prepared nor in evidence")
	equal(again.dispatch({"type": "say", "verb": "ask", "subject": "i_tape"}), "", "ask the question")
	ok(again.heard.has("i_tape") and not again.heard["i_tape"]["lab"], "the detective can't give the lab result")


func test_counsel_table_tracks_heard_proof() -> void:
	var trial := _in_court(0)
	ok(not trial.covered("taking") and trial.on_record("taking").is_empty(), "the plan alone proves nothing")
	equal(trial.dispatch({"type": "say", "verb": "ask", "subject": "s_nora_robbery"}), "", "hear Nora")
	for part: String in ["taking", "fear", "firearm"]:
		ok(trial.covered(part) and "s_nora_robbery" in trial.on_record(part), "her account covers " + part)
	ok(not trial.covered("identity") and trial._missing_part() == "identity", "the record still needs a link")


func test_prosecution_plays_to_the_end() -> void:
	var endings := {}
	for which in 12:
		for skill: String in ["good", "plain", "random"]:
			for run in 3:
				var trial := _trial(which)
				Player.new(trial, skill, run).play()
				equal(trial.stage, "over", "file %d, %s %d" % [which, skill, run])
				endings[trial.outcome] = true
	ok(endings.has("guilty") and endings.has("acquitted") and endings.has("dismissed"), "trials end in different ways: %s" % [endings.keys()])


func test_prosecution_save_after_every_step() -> void:
	for which: int in [0, 4]:
		var trial := _trial(which)
		Player.new(trial, "plain", 7 + which).play(func(_command: Dictionary) -> void:
			var saved: Variant = Catalog.integers(JSON.parse_string(JSON.stringify(trial.to_save())))
			var again: Trial = Trial.restore(saved)
			ok(again != null and _state(again) == _state(trial), "the save opens as it was, at %s" % trial.stage))


func test_prosecution_never_reads_the_truth() -> void:
	for path: String in ["trial", "jury", "defense", "selection"]:
		var code := FileAccess.get_file_as_string("res://src/prosecution/%s.gd" % path)
		ok(not code.contains("_truth") and not code.contains("\"account\""), "%s doesn't look at who did it" % path)
	# Turning the client's account around changes nothing.
	var one := _trial(3)
	var two := _trial(3)
	two.court = two.court.duplicate(true)
	two.court["defense"]["denny"]["account"]["true"] = not two.court["defense"]["denny"]["account"]["true"]
	Player.new(one, "plain", 5).play()
	Player.new(two, "plain", 5).play()
	equal(_state(one), _state(two), "the same trial either way")


func test_prosecution_double_click() -> void:
	var trial := _in_court(0)
	var ask := {"type": "say", "verb": "ask", "subject": "basic", "at": trial.commands.size()}
	equal(trial.dispatch(ask), "", "first click")
	var after := _state(trial)
	ok(trial.dispatch(ask) != "", "the second click is refused")
	equal(_state(trial), after, "and changes nothing")


func test_prosecution_shown_line_is_said() -> void:
	var trial := _in_court(0)
	for command: Array in [["ask", "s_nora_knew", ""], ["pin", "s_nora_knew", ""], ["confront", "basic", "s_nora_kneeling"], ["small", "", ""]]:
		var shown := trial.line(command[0], command[1], command[2])
		trial.dispatch({"type": "say", "verb": command[0], "subject": command[1], "with": command[2]})
		equal(trial.log[0]["said"], shown, "%s says what it showed" % command[0])


## Everybody answers every action on every card in the file, with words.
func test_prosecution_everyone_answers() -> void:
	for which: int in [1, 3]:
		var first := _trial(which)
		for who: String in first.could_call():
			var trial := _in_court(which, who)
			for id: String in ["basic"] + first.case_file:
				if trial.stage != "stand" or trial.nerves[who] < 3:
					trial = _in_court(which, who)
				trial.warnings = 0
				for verb: String in ["ask", "pin", "small"]:
					if trial.say_problem(verb, id) == "":
						trial.dispatch({"type": "say", "verb": verb, "subject": id})
						ok(trial.stage == "over" or trial.log.any(func(entry: Dictionary) -> bool: return entry["text"].length() > 3 or entry["from"] == "judge") and not str(trial.log).contains("{who") and not str(trial.log).contains("{lawyer"), "%s answers %s about %s" % [who, verb, id])


func test_prosecution_hearsay_and_warnings() -> void:
	var trial := _in_court(0)
	var other: String = trial.case_file.filter(func(id: String) -> bool: return trial.card(id).get("by", "") == "denny")[0]
	trial.dispatch({"type": "say", "verb": "ask", "subject": other})
	ok(not trial.heard.has(other), "one witness can't repeat another")
	equal(trial.warnings, 1, "and the judge says so")


func test_prosecution_kept_out() -> void:
	var trial := _in_court(0)
	trial.kept_out["s_nora_knew"] = "It was ruled out."
	trial.dispatch({"type": "say", "verb": "ask", "subject": "s_nora_knew"})
	ok(not trial.heard.has("s_nora_knew") and trial.stage == "chambers", "the first time is a warning")
	equal(trial.dispatch({"type": "leave_chambers"}), "", "in the judge's office")
	trial.dispatch({"type": "say", "verb": "pin", "subject": "s_nora_knew"})
	trial.dispatch({"type": "leave_chambers"})
	equal([trial.outcome, trial.stage], ["mistrial", "split"], "the second time ends the trial")


func test_prosecution_objections() -> void:
	var trial := _in_court(1)
	trial.dispatch({"type": "say", "verb": "ask", "subject": "basic"})
	trial.dispatch({"type": "pass"})
	equal(trial.stage, "cross", "the defense asks")
	trial.questions_left = [{"id": "t", "text": "Guess.", "answer": "\"Yes.\"", "objection": "speculation", "repair": [], "repaired": "", "admits": ["x_face"]}]
	trial.dispatch({"type": "object", "ground": "speculation"})
	ok(not trial.standing.has("x_face"), "a good objection comes before the answer")
	trial = _in_court(1)
	trial.dispatch({"type": "pass"})
	trial.questions_left = [{"id": "t", "text": "Guess.", "answer": "\"Yes.\"", "repair": [], "repaired": "", "admits": ["x_face"]}]
	trial.dispatch({"type": "object", "ground": "leading"})
	ok(trial.standing.has("x_face") and trial.warnings == 1, "a bad one costs a warning, and the answer is heard")


func test_prosecution_proof_works_once_closed_off() -> void:
	var results := []
	for pins in 3:
		var trial := _in_court(1)
		trial.stage = "theirs"
		trial.rested = true
		trial.witness = "dutton"
		trial.nerves["dutton"] = 12
		trial.nerves_before["dutton"] = 12
		trial.claims_made = ["x_dutton_fine"]
		trial.standing["x_dutton_fine"] = {}
		trial.outs["x_dutton_fine"] = 2
		for i in pins:
			trial.dispatch({"type": "say", "verb": "pin", "subject": "x_dutton_fine"})
		trial.dispatch({"type": "say", "verb": "confront", "subject": "x_dutton_fine", "with": trial.claim("x_dutton_fine")["breaks"]["cards"][0]})
		results.append("broken" if trial.broken.has("x_dutton_fine") else "dented" if trial.standing["x_dutton_fine"].get("answered", false) else "slipped")
	equal(results, ["slipped", "dented", "broken"], "closing off the ways out first")


func test_prosecution_last_word() -> void:
	var trial := _trial(0)
	equal(trial.state_speaks_last(), false, "the defense speaks last if it calls nobody else")
	trial.defense_evidence = true
	equal(trial.state_speaks_last(), true, "and gives that up when it does")


func test_prosecution_one_source_counts_once() -> void:
	var trial := _in_court(1)
	trial.heard["i_shards"] = {"lab": true}
	var alone: int = trial.minds.story(true)["away"]
	trial.heard["i_paint"] = {"lab": true}
	equal(trial.minds.story(true)["away"], alone, "the lamp and the paint say the same thing about the same van")


## Every piece of writing and every picture a trial can ask for is in the data, or has a line saying what belongs there.
func test_prosecution_data_is_complete() -> void:
	for which in [1, 7, 10]:
		_check_court_data(_trial(which))


func _check_court_data(trial: Trial) -> void:
	var court := trial.court
	var ids: Dictionary = trial.data["cards"]
	for id: String in court["claims"]:
		var claim: Dictionary = court["claims"][id]
		ok(court["parts"].has(claim["part"]) and claim["text"] != "" and claim["short"] != "", "%s has its words" % id)
		if claim.has("outs"):
			ok(claim["outs"].size() == 2 and claim["ask"] != "" and claim["lead"].ends_with("?") and claim["open"].size() == 3 and claim["slip"] != "" and (claim["breaks"]["cards"].is_empty() or claim["breaks"]["text"] != ""), "%s can be questioned" % id)
			for with: String in claim["breaks"]["cards"] + claim["counter"]:
				ok(ids.has(with), "%s uses %s" % [id, with])
	for who: String in court["defense"]:
		for version: Dictionary in court["defense"][who]["versions"]:
			for part: String in trial.rules["order"]:
				ok(version["parts"][part]["say"] != "", "%s, %s tells %s" % [who, version["id"], part])
				ok(court["parts"][part][who] != "", "the State can promise %s" % part)
		for doubt: String in trial.rules["doubts"]:
			ok(doubt in ["tested", "police"] or court["doubts"][doubt].has(who), "%s has an answer to %s" % [who, doubt])
		for role: String in court["cross"][who]:
			for ask: Dictionary in court["cross"][who][role]:
				ok(ask["text"] != "" and ask["answer"] != "" and (ask["repair"].is_empty() or ask["repaired"] != ""), "%s is a whole question" % ask["id"])
				ok(ask.get("objection", "") in [""] + trial.rules["objections"].keys(), "%s names a real objection" % ask["id"])
	for id: String in court["panels"]:
		ok(court["panels"][id].get("see", "") != "", "the picture for %s has a description" % id)
	for info: Dictionary in trial.rules["jurors"]:
		ok(trial.rules["doubts"].has(info["doubt"]), "%s has a doubt with words" % info["name"])


## A question never gives away its answer, and every subject has words of its own for whoever can tell it.
func test_prosecution_questions_and_answers() -> void:
	for which in 12:
		var first := _trial(which)
		for who: String in first.could_call():
			var trial := _in_court(which, who)
			for id: String in first.case_file:
				if not first.can_bring(who, id):
					continue
				trial.heard = {}
				var words: Dictionary = trial.talk(who, id)
				ok(["ask", "say", "pin", "firm"].all(func(part: String) -> bool: return words.get(part, "") != ""), "%s has words for %s" % [who, id])
				trial.heard[id] = {"lab": true}
				for verb: String in ["ask", "pin"]:
					for answer: String in [words["say"], words["firm"], trial.card(id)["text"]]:
						ok(not trial.line(verb, id).contains(answer.replace("\"", "")), "%s about %s doesn't say the answer" % [verb, id])
				ok(trial._plain(id) == trial.court["talk"]["own"].get(id, trial.court["talk"]["things"].get(id, {}))["close"], "%s has words for the closing argument" % id)


func test_prosecution_judge_excuses_the_witness() -> void:
	var seen := [0]
	for which in 12:
		var trial := _trial(which)
		var on := [""]
		Player.new(trial, "plain", which).play(func(_command: Dictionary) -> void:
			if on[0] != "" and trial.witness == "" and trial.stage in ["state", "recess"] and not trial.log.is_empty() and trial.log.any(func(entry: Dictionary) -> bool: return entry["from"] == "judge" and str(entry["said"]).ends_with("You're excused.")):
				seen[0] += 1
				equal(trial.log[-1]["from"], "judge", "the judge has the last word")
			for entry: Dictionary in trial.log:
				ok(entry["from"] != "judge" or entry["text"] == "", "the judge's words are never the witness's answer")
			on[0] = trial.witness)
	ok(seen[0] > 6, "witnesses are excused")


## Openings and closings stay in the courtroom.
func test_prosecution_speeches_show_the_courtroom() -> void:
	for which in 12:
		var trial := _trial(which)
		Player.new(trial, "good", 1).play()
		for page: Dictionary in Pages.openings(trial) + Pages.closings(trial):
			for panel: Dictionary in page["panels"]:
				ok(str(panel.get("moment", "")).begins_with("court-") and not panel.has("prop") and not panel.has("room"), "%s shows the courtroom" % page["title"])


func test_prosecution_same_file_two_ways() -> void:
	var ends := {}
	for skill: String in ["good", "plain", "random"]:
		var trial := _trial(3)
		Player.new(trial, skill, 1).play()
		ends[trial.outcome] = true
	ok(ends.size() > 1, "how it's tried changes how it ends")


func test_safe_save_falls_back() -> void:
	var saves := SafeSave.new("test_slot")
	saves.clear()
	equal(saves.exists(), false, "empty at first")
	for turn in 3:
		saves.write({"turn": turn})
	equal(saves.read(func(data: Variant) -> Variant: return int(data["turn"])), 2, "the newest opens")
	for number in 2:
		var text := FileAccess.get_file_as_string(saves._slot(number))
		if saves._slot_data(number)["turn"] == 3:
			var file := FileAccess.open(saves._slot(number), FileAccess.WRITE)
			file.store_string(text.left(text.length() - 9))
			file.close()
	equal(saves.read(func(data: Variant) -> Variant: return int(data["turn"])), 1, "a damaged one gives way to the one before it")
	saves.write({"turn": 9})
	equal(saves.read(func(data: Variant) -> Variant: return int(data["turn"])), 9, "and the damaged one is replaced")
	saves.clear()
