extends "res://tests/suite.gd"

const Catalog := preload("res://src/io/catalog.gd")
const Policy := preload("res://src/court/policy.gd")
const RngStream := preload("res://src/core/rng_stream.gd")
const Trial := preload("res://src/court/trial.gd")
const Verdict := preload("res://src/court/verdict.gd")

const CASES := ["airtight", "solid", "mixed", "thin", "one_source", "wrong_suspect", "wrong_suspect_no_alibi"]

var rules := Catalog.court_rules("tuned")


func _trial(id: String, run_seed: int, ruleset := "tuned", mode := "standard") -> Trial:
	var all := Catalog.attorneys()
	return Trial.new(Catalog.trial_case(id), Catalog.court_rules(ruleset),
			{"reyes": all["state"]["reyes"], "cole": all["state"]["cole"]},
			{"cross_specialist": all["defense"]["cross_specialist"]}, mode, run_seed)


func _claim(origin: String, weight: int, polarity := 1) -> Dictionary:
	return {"origin": origin, "issues": ["identity"], "polarity": polarity, "weight": weight}


func _proved(claims: Array, persuasion := 0) -> bool:
	return Verdict.evaluate(claims, ["identity"], rules, {"identity": persuasion})["convict"]


func test_trial_files_are_valid() -> void:
	for id: String in CASES:
		equal(Catalog.validate_trial_case(Catalog.trial_case(id)), [] as Array[String], id)
	var broken := Catalog.trial_case("solid")
	broken["state_sources"][0]["claims"][0]["issues"] = ["motive"]
	equal(Catalog.validate_trial_case(broken).size(), 1, "an unknown issue is reported")


func test_verdict_needs_two_origins() -> void:
	ok(not _proved([_claim("clerk", 2), _claim("clerk", 2)], 1), "one origin repeated")
	ok(_proved([_claim("clerk", 1), _claim("film", 1)]), "two origins")
	ok(not _proved([]), "empty record")


func test_contrary_evidence_raises_the_bar() -> void:
	var pair := [_claim("clerk", 2), _claim("film", 2)]
	ok(_proved(pair), "uncontradicted")
	ok(not _proved(pair + [_claim("employer", 1, -1)]), "a standing alibi")
	ok(_proved(pair + [_claim("clerk", 1, -1)]), "doubt within one origin only nets out")


func test_wrongful_conviction_is_possible() -> void:
	# The verdict sees the record, never the truth.
	ok(_proved([_claim("dock", 2), _claim("doorman", 1)]), "two independent mistakes")


func test_same_seed_same_trial() -> void:
	var logs := []
	for attempt in 2:
		var trial := _trial("solid", 77)
		while not trial.is_over():
			trial.play(Policy.choose(trial))
		logs.append(trial.log)
	equal(logs[0], logs[1], "log")


func test_illegal_play_changes_nothing() -> void:
	var trial := _trial("solid", 1)
	equal(trial.play({"type": "argue", "issue": "identity", "attorney": "reyes"}), false, "refused")
	equal([trial.phase, trial.log.size()], ["pretrial", 0], "unchanged")


func test_random_play_always_reaches_a_verdict() -> void:
	for ruleset: String in ["document", "tuned"]:
		for id: String in CASES:
			for run_seed in 60:
				var trial := _trial(id, run_seed, ruleset, ["story", "standard", "expert"][run_seed % 3])
				var rng := RngStream.new(run_seed, "fuzz")
				var steps := 0
				while not trial.is_over() and steps < 300:
					var plays := trial.legal_plays()
					if plays.is_empty() or not trial.play(plays[rng.below(plays.size())]):
						break
					steps += 1
				if not trial.is_over() or not _sane(trial):
					ok(false, "%s %s seed %d stopped in %s" % [ruleset, id, run_seed, trial.phase])
	checks += 1


func _sane(trial: Trial) -> bool:
	for claim: Dictionary in trial.claims.values():
		if claim["weight"] < 0 or claim["weight"] > claim["original"] or claim["original"] > claim["cap"]:
			return false
	for side: String in trial.uses:
		for left: int in trial.uses[side].values():
			if left < 0:
				return false
	return true


func test_defense_must_locate_its_alibi() -> void:
	var found := 0
	for run_seed in 100:
		var trial := _trial("wrong_suspect", run_seed)
		ok(not trial.sources.has("timecard"), "hidden at the start")
		while not trial.is_over():
			trial.play(Policy.choose(trial))
		var located := trial.log.any(func(entry: Dictionary) -> bool:
			return entry["type"] == "investigate" and entry["margin"] > 0)
		equal(trial.sources.has("timecard"), located, "known only when located")
		found += int(located)
	ok(found > 50, "usually located, %d of 100" % found)


func test_preparation_only_fixes_nerves() -> void:
	var trial := _trial("wrong_suspect", 1)
	for id: String in ["cashier", "dock"]:
		trial.play({"type": "prepare", "source": id, "attorney": "reyes"})
		if trial.side_to_act() == Trial.DEFENSE:
			trial.play({"type": "pass"})
	equal(trial.sources["cashier"]["weaknesses"].size(), 0, "frightened witness steadied")
	equal(trial.sources["dock"]["weaknesses"].size(), 1, "poor view remains")
