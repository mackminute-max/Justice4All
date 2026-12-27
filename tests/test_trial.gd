extends "res://tests/inquiry_suite.gd"
## The trial that follows the investigation: the rules of court, and what the investigation does to them.

const PLAN := {"taking": "rosa", "fear": "rosa", "firearm": "rosa", "identity": "e_stub"}
const CLOSING := ["e_envelope", "e_spike", "s_ines_call", "s_walter_bell", "s_joey_stub", "s_rosa_stoop"]


func _trial(charge := "robbery", team := ["reyes", "grant"], warrant := ["e_stub", "s_walter_bell"]) -> Inquiry:
	var game := _solve(warrant)
	_do(game, [{"type": "arrest"}, {"type": "charge", "charge": charge, "plan": PLAN, "prosecutors": team}])
	return game


func _to_jury(game: Inquiry, hidden := []) -> void:
	_do(game, [{"type": "disclose", "hidden": hidden}, {"type": "trial"}, {"type": "seat"}])


func _testify(game: Inquiry, who: String, cards: Array) -> void:
	_do(game, [{"type": "call", "witness": who}])
	for id: String in cards:
		_do(game, [{"type": "question", "card": id}])
	_do(game, [{"type": "pass"}])
	while game.trial.stage == "cross":
		var attack: Dictionary = game.trial.attacks[0]
		_do(game, [{"type": "object", "reason": attack["objection"]} if attack.has("objection") else {"type": "allow"}])
	if game.trial.stage == "redirect":
		var fix: Array = game.trial.landed[0]["repair"].filter(func(id: String) -> bool: return id in game.trial.case_file)
		_do(game, [{"type": "repair", "card": fix[0] if not fix.is_empty() else ""}])


func _state_case(game: Inquiry) -> void:
	_testify(game, "rosa", ["t_robbery", "s_rosa_robber", "t_ink"])
	_testify(game, "walter", ["s_walter_bell"])
	_testify(game, "otis", ["s_otis_lost", "e_spike", "leo", "s_otis_face"])
	_testify(game, "ines", ["s_ines_call", "s_ines_kerb"])
	_testify(game, "det", ["s_joey_stub", "s_joey_lost", "s_joey_booth"] + ([] if game.trial.suppressed else ["e_envelope"]))


func _defense_case(game: Inquiry) -> void:
	var trial := game.trial
	_do(game, [{"type": "go_on"}])
	while trial.stage == "defense":
		for line: String in trial.current_lines():
			for id: String in trial.defense_line(line)["contradicts"]:
				if trial.lines[line] == "" and trial.questions > 1 and trial.challenge_problem(line, id) == "":
					_do(game, [{"type": "pin_line", "line": line}, {"type": "challenge", "line": line, "card": id}])
		_do(game, [{"type": "done"}])


func _close(game: Inquiry) -> void:
	_do(game, [{"type": "close_case", "cards": CLOSING.filter(func(id: String) -> bool: return id in game.trial.admitted)}])


func _whole_trial(game: Inquiry, hidden := []) -> void:
	_to_jury(game, hidden)
	_do(game, [{"type": "open", "promises": ["keys", "knew", "away"]}])
	_state_case(game)
	_do(game, [{"type": "rest"}])
	_defense_case(game)
	_close(game)


func test_trial_good_work_convicts() -> void:
	var game := _trial()
	_do(game, [{"type": "check_alibi"}, {"type": "prepare", "witness": "walter"}, {"type": "prepare", "witness": "ines"}])
	_whole_trial(game)
	equal(game.trial.outcome, "guilty", str(game.trial.votes))
	_do(game, [{"type": "retry"}])
	equal(game.ending["result"], "court", "the case ends with the verdict")
	ok(not game.trial.links().is_empty(), "the last screen connects the investigation to the trial")


func test_trial_overcharging_costs_trust() -> void:
	var game := _trial("armed")
	_to_jury(game)
	_do(game, [{"type": "open", "promises": []}])
	_state_case(game)
	var trust: int = game.trial.trust
	_do(game, [{"type": "rest"}])
	equal(game.trial.charge, "robbery", "nobody saw a gun")
	ok(game.trial.trust < trust, "the jury notices")


func test_trial_hiding_a_card_undoes_the_conviction() -> void:
	var game := _trial()
	_do(game, [{"type": "check_alibi"}])
	_whole_trial(game, ["s_otis_reed"])
	equal(game.trial.outcome, "overturned", "the conviction doesn't last")


func test_trial_thin_warrant_loses_the_payroll() -> void:
	var weak := _trial("robbery", ["reyes", "grant"], ["s_joey_none", "s_walter_bell"])
	_to_jury(weak)
	ok(weak.trial.suppressed, "one solid card isn't enough when nobody answers the motion")
	var answered := _trial("robbery", ["reyes", "grant"], ["s_joey_none", "s_walter_bell"])
	_do(answered, [{"type": "answer_motion"}])
	_to_jury(answered)
	ok(not answered.trial.suppressed, "answering the motion saves it")


func test_trial_rules_of_evidence() -> void:
	var game := _trial()
	_to_jury(game)
	_do(game, [{"type": "open", "promises": []}, {"type": "call", "witness": "walter"}, {"type": "question", "card": "s_ines_call"}, {"type": "question", "card": "e_envelope"}])
	ok("s_ines_call" not in game.trial.admitted, "no hearsay")
	ok("e_envelope" not in game.trial.admitted, "Walter can't identify the payroll")
	_do(game, [{"type": "question", "card": "s_walter_bell"}])
	ok("s_walter_bell" in game.trial.admitted, "Walter can say what he did himself")
	ok(game.dispatch({"type": "question", "card": "s_walter_bell"}) != "", "a question can't be repeated")


func test_trial_no_case_is_dismissed() -> void:
	var game := _trial()
	_to_jury(game)
	_do(game, [{"type": "open", "promises": []}])
	_testify(game, "rosa", ["t_robbery"])
	_do(game, [{"type": "rest"}])
	equal(game.trial.outcome, "dismissed", "nothing pointed at Joey")
	equal(game.phase, "debrief", "the case is over")


func test_trial_pinning_matters_on_the_stand() -> void:
	var game := _trial()
	_to_jury(game)
	_do(game, [{"type": "open", "promises": []}])
	_state_case(game)
	_do(game, [{"type": "rest"}, {"type": "go_on"}, {"type": "challenge", "line": "d_time", "card": "s_walter_bell"}])
	equal(game.trial.lines["d_time"], "slipped", "an unpinned witness changes the answer")
	_do(game, [{"type": "done"}, {"type": "box_in"}, {"type": "challenge", "line": "d_stub", "card": "s_joey_stub"}])
	equal(game.trial.lines["d_stub"], "broken", "Joey's own words, pinned down in the investigation, catch him")


func test_trial_plea_needs_a_strong_file() -> void:
	var strong := _trial()
	_do(strong, [{"type": "offer", "charge": "theft"}])
	equal(strong.trial.outcome, "plea", "a strong file gets a plea")
	var thin := _thin()
	_do(thin, [{"type": "charge", "charge": "robbery", "plan": {"taking": "rosa", "fear": "rosa", "identity": "joey"}, "prosecutors": ["reyes", "cole"]}, {"type": "offer", "charge": "theft"}])
	equal(thin.trial.stage, "pretrial", "a thin one doesn't")


func test_trial_save_replays() -> void:
	var game := _trial()
	_whole_trial(game)
	var again: Inquiry = Inquiry.restore(preload("res://src/io/catalog.gd").integers(JSON.parse_string(JSON.stringify(game.to_save()))))
	ok(again != null, "the save loads")
	equal(again.trial.votes, game.trial.votes, "same votes")


func test_trial_save_reloads_mid_trial() -> void:
	for start: Callable in [_against_dana, _against_leo, _solve]:
		var game: Inquiry = start.call()
		_do(game, [{"type": "arrest"}])
		var dice := RandomNumberGenerator.new()
		dice.seed = 3
		while game.phase == "court":
			var again: Inquiry = Inquiry.restore(preload("res://src/io/catalog.gd").integers(JSON.parse_string(JSON.stringify(game.to_save()))))
			ok(again != null and again.trial.stage == game.trial.stage and again.trial.admitted == game.trial.admitted, "the save loads at %s" % game.trial.stage)
			_random_court(game, dice)


func test_trial_skip_to_court_loads() -> void:
	var files: Array = preload("res://src/io/catalog.gd").load_json("res://data/inquiry/blue_marlin_solved.json")
	equal(files.size(), 3, "one finished investigation for each person who can be tried")
	for commands: Array in files:
		var game: Inquiry = Inquiry.restore({"setup": {"case": "blue_marlin", "detectives": ["cruz", "price"]}, "commands": commands})
		ok(game != null and game.phase == "court", "the finished investigation still plays through to the charge")


func test_trial_data_names_real_cards() -> void:
	for game: Inquiry in [_against_dana(), _against_leo(), _solve()]:
		_do(game, [{"type": "arrest"}])
		var court: Dictionary = game.trial.data
		var groups := [court["foundation"].keys(), court["helps_defense"], court["forbidden"], court.get("search", {}).get("strong", [])]
		for strand: Dictionary in court["strands"].values():
			groups.append(strand["worth"].keys())
		for pair: Array in court["lie_pairs"]:
			groups.append([pair[0]] + pair[1])
		for rival: Dictionary in court["clears"].values():
			groups.append(rival.keys())
		for info: Dictionary in court["witnesses"].values():
			for topic: Dictionary in info["topics"].values():
				groups.append(topic["gives"])
			for attack: Dictionary in info["cross"]:
				groups.append(attack["repair"] + attack.get("shakes", []) + attack["unless"].filter(func(id: String) -> bool: return id != "prep"))
				var when: Dictionary = attack.get("if", {})
				groups.append(when.get("or", []) + [when.get("known", "e_cap"), when.get("admitted", "e_cap"), when.get("lacks", "e_cap")])
				if attack.has("raises"):
					ok(court["clears"].has(attack["raises"]) and court["rivals"].has(attack["raises"]), "%s is someone else" % attack["raises"])
				if attack.has("objection"):
					ok(court["objections"].has(attack["objection"]), "a real objection")
		for info: Dictionary in court["defense_witnesses"].values():
			for line: Dictionary in info["lines"].values():
				groups.append(line["contradicts"])
				ok(line["strand"] == "" or court["strands"].has(line["strand"]), "a real point")
		for info: Dictionary in court["jurors"]:
			groups.append(info["want"].get("cards", []))
		for group: Array in groups:
			for id: String in group:
				ok(game.data["cards"].has(id) or court["extra_cards"].has(id), "%s is a card" % id)


## An innocent person can be convicted, and the trial runs through the same stages.
func test_trial_innocent_people_can_be_convicted() -> void:
	var plays := {
		"dana": [_against_dana, "e_timecard", [["rosa", ["t_robbery", "s_rosa_robber", "dana", "t_envelope"]], ["otis", ["t_sedan"]], ["pruitt", ["t_sedan"]], ["marge", ["dana", "e_timecard"]],
			["det", ["s_dana_work", "s_dana_nobody", "r_sedan"]]], ["r_sedan", "dana", "s_marge_gap", "s_otis_reed", "s_dana_work", "s_walter_grudge"]],
		"leo": [_against_leo, "e_carbon", [["rosa", ["t_robbery", "s_rosa_robber", "leo", "t_envelope"]], ["ines", ["leo", "t_cap", "e_cap"]], ["otis", ["e_carbon"]], ["joey", ["t_sedan"]],
			["det", ["s_leo_room", "s_leo_car", "r_leo"]]], ["s_joey_cap", "leo", "s_ines_leo", "s_ines_cap", "s_leo_room", "r_leo"]],
	}
	for who: String in plays:
		var convicted := 0
		for panel in 30:
			var game: Inquiry = plays[who][0].call()
			game.setup["panel"] = panel
			_do(game, [{"type": "arrest"}, {"type": "charge", "charge": "robbery", "plan": {"taking": "rosa", "fear": "rosa", "identity": plays[who][1]}, "prosecutors": ["blake", "grant"]},
				{"type": "check_alibi"}])
			for id: String in ["otis", "pruitt", "ines", "joey", "rosa"]:
				game.dispatch({"type": "prepare", "witness": id})
			_to_jury(game)
			_do(game, [{"type": "open", "promises": ["keys", "knew", "away"]}])
			for step: Array in plays[who][2]:
				_testify(game, step[0], step[1].filter(func(id: String) -> bool: return id not in game.trial.admitted))
			_do(game, [{"type": "rest"}])
			if game.phase == "debrief":
				continue
			_defense_case(game)
			_do(game, [{"type": "close_case", "cards": plays[who][3].filter(func(id: String) -> bool: return id in game.trial.admitted)}])
			convicted += int(game.trial.outcome == "guilty")
		ok(convicted > 0, "%s can be convicted" % who)


func test_trial_good_faith_depends_on_the_date() -> void:
	for before: bool in [true, false]:
		var game := _solve(["s_joey_none", "s_walter_bell"])
		game.setup["date"] = "1984-07-04" if before else "1984-07-05"
		_do(game, [{"type": "arrest"}, {"type": "charge", "charge": "robbery", "plan": PLAN, "prosecutors": ["reyes", "grant"]}, {"type": "answer_motion"}])
		_to_jury(game)
		equal(game.trial.suppressed, before, "before July 5, 1984 the evidence is lost")


func test_trial_record_for_a_campaign() -> void:
	var game := _trial()
	_whole_trial(game)
	_do(game, [{"type": "retry"}])
	var record := game.record()
	equal([record["arrests"], record["convictions"], record["votes"].size()], [1, 1, 6], "one arrest, one conviction, six votes")
	ok(JSON.parse_string(JSON.stringify(record)) is Dictionary, "it can be saved")


## A good file played at random should not be enough, and a thin file less so.
func test_trial_random_play_rarely_wins() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var wins := {"good": 0, "thin": 0}
	for kind: String in wins:
		for i in 40:
			var game := _thin() if kind == "thin" else _solve()
			game.dispatch({"type": "arrest"})
			while game.phase == "court":
				_random_court(game, dice)
			wins[kind] += int(game.trial.outcome in ["guilty", "overturned"])
	ok(wins["good"] <= 12, "random play convicted %d times in 40 with a good file" % wins["good"])
	for start: Callable in [_against_dana, _against_leo]:
		for i in 20:
			var game: Inquiry = start.call()
			game.dispatch({"type": "arrest"})
			while game.phase == "court":
				_random_court(game, dice)
	ok(wins["thin"] == 0, "random play convicted %d times in 40 with a thin file" % wins["thin"])


## Joey arrested on the first day, on a hunch.
func _thin() -> Inquiry:
	var game := _game()
	_do(game, [_visit("cruz", "p_lobby"), _ask("rosa", "t_robber"), _ask("walter", "t_time", "pin"), {"type": "leave"}, _visit("price", "p_drive"), _ask("joey", "t_sedan", "pin"), {"type": "leave"},
			{"type": "board", "slot": "who", "value": "joey"},
			{"type": "board", "slot": "window", "value": ["s_walter_bell"]}, {"type": "board", "slot": "car", "value": ["s_joey_stub"]}, {"type": "arrest"}])
	return game


func _random_court(game: Inquiry, dice: RandomNumberGenerator) -> void:
	var trial := game.trial
	var pick := func(from: Array) -> Variant: return from[dice.randi() % from.size()]
	match trial.stage:
		"charge":
			var plan := {}
			for part: String in trial.data["parts"]:
				ok(not trial.part_title(part).contains("%"), "the charge names the defendant")
				plan[part] = pick.call(trial.case_file)
			_do(game, [{"type": "charge", "charge": pick.call(["armed", "robbery", "theft"]), "plan": plan, "prosecutors": pick.call([["reyes", "grant"], ["cole", "blake"]])}])
		"pretrial":
			for i in 4:
				game.dispatch(pick.call([{"type": "prepare", "witness": pick.call(trial.witnesses())}, {"type": "check_alibi"}, {"type": "answer_motion"}]))
			_do(game, [{"type": "disclose", "hidden": []}, {"type": "trial"}])
		"jury":
			for i in 3:
				game.dispatch({"type": "strike", "juror": pick.call(trial.panel)})
			_do(game, [{"type": "seat"}])
		"opening":
			var able := trial.promisable()
			_do(game, [{"type": "open", "promises": [] if able.is_empty() else [pick.call(able)]}])
		"state":
			var free_to_call := trial.witnesses().filter(func(id: String) -> bool: return id not in trial.called)
			if trial.called.size() >= trial.WITNESSES or free_to_call.is_empty():
				_do(game, [{"type": "rest"}])
			else:
				_do(game, [{"type": "call", "witness": pick.call(free_to_call)}])
		"witness":
			var open := trial.case_file.filter(func(id: String) -> bool: return trial.question_problem(id) == "")
			_do(game, [{"type": "pass"} if open.is_empty() else {"type": "question", "card": pick.call(open)}])
		"cross":
			if game.dispatch({"type": "object", "reason": pick.call(trial.data["objections"].keys())}) != "":
				_do(game, [{"type": "allow"}])
		"redirect":
			_do(game, [{"type": "repair", "card": pick.call(trial.case_file)}])
		"ruling":
			_do(game, [{"type": "go_on"}])
		"defense":
			for i in 5:
				game.dispatch(pick.call([{"type": "pin_line", "line": pick.call(trial.current_lines())}, {"type": "challenge", "line": pick.call(trial.current_lines()), "card": pick.call(trial.case_file)}]))
			_do(game, [{"type": "done"}])
		"closing":
			var cards := trial.admitted.duplicate()
			while cards.size() > trial.closing_size():
				cards.erase(pick.call(cards))
			_do(game, [{"type": "close_case", "cards": cards}])
		"verdict":
			_do(game, [{"type": "retry"}])
		"hung":
			_do(game, [{"type": "drop"}])
