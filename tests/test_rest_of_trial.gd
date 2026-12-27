extends "res://tests/suite.gd"
## Jury selection, a defense that waits, chambers, a jury that can't agree, sentencing and the wrap-up.

const Catalog := preload("res://src/io/catalog.gd")
const Pages := preload("res://ui/court/pages.gd")
const Player := preload("res://tools/prosecution_player.gd")
const Trial := preload("res://src/prosecution/trial.gd")


func _trial(which: int) -> Trial:
	return Trial.new(Trial.Investigation.restore(Catalog.load_json("res://data/prosecution/starlite_ready.json")[which]))


func _do(trial: Trial, commands: Array) -> void:
	for command: Dictionary in commands:
		equal(trial.dispatch(command), "", "%s is allowed" % [command])


func _panel(which: int) -> Trial:
	var trial := _trial(which)
	_do(trial, [{"type": "team", "team": ["cole", "grant"]}, {"type": "charge", "charge": "armed"}, {"type": "serve", "hold": []}, {"type": "order", "witness": "nora", "to": 0}])
	if not trial.pre.motions.is_empty():
		_do(trial, [{"type": "hearing"}, {"type": "hearing_done"}])
	_do(trial, [{"type": "go"}])
	return trial


func _court(which: int, who := "nora") -> Trial:
	var trial := _trial(which)
	_do(trial, [{"type": "begin", "team": ["cole", "grant"]}, {"type": "openings_done"}, {"type": "call", "witness": who, "by": "cole"}])
	return trial


func _state(trial: Trial) -> String:
	var picking := trial.selection
	return JSON.stringify([trial.stage, trial.log, trial.chamber, trial.let_through, trial.their_broken, trial.defense_closing, trial.split, trial.outcome, trial.charge, trial.votes, trial.moments, trial.trust, trial.heard, trial.standing,
		trial.jury.map(func(info: Dictionary) -> String: return info["id"]), [picking.chairs, picking.benches, picking.answers, picking.gone, picking.asks, picking.strikes] if picking != null else [], trial.pre.talks, trial.pre.last_word, trial.pre.tries, trial.pre.deal])


func test_rest_selection_seats_six() -> void:
	for which in 10:
		var trial := _panel(which)
		var picking := trial.selection
		equal([trial.stage, picking.chairs.size(), picking.benches.size()], ["selection", 10, 4], "ten in the box and four waiting")
		equal(_panel(which).selection.chairs, picking.chairs, "the same people come for the same case")
		var first: String = picking.chairs[0]
		_do(trial, [{"type": "ask_juror", "juror": first, "question": "gap"}])
		equal(trial.log[0]["text"], picking.info(first)["answers"]["gap"], "they answer out loud")
		ok(trial.dispatch({"type": "ask_juror", "juror": first, "question": "gap"}) != "", "and only once")
		for i in 3:
			_do(trial, [{"type": "send_home", "juror": picking.chairs[0]}])
			ok(first not in picking.chairs, "whoever is sent home is gone")
		ok(trial.dispatch({"type": "send_home", "juror": picking.chairs[0]}) != "", "three is the most")
		for i in 5:
			if trial.stage == "selection":
				_do(trial, [{"type": "accept_jury"}])
		equal([trial.stage, trial.jury.size()], ["openings", 6], "six are sworn")
		ok(picking.gone.filter(func(one: Dictionary) -> bool: return one["by"] == "defense").size() <= 3, "the defense has three too")


func test_rest_straight_to_court_picks_a_jury() -> void:
	var trial := _trial(2)
	_do(trial, [{"type": "begin", "team": ["cole", "grant"], "choose": true}])
	equal([trial.stage, trial.jury.size()], ["selection", 0], "the office lays out the case, and the jury is still to be picked")
	while trial.stage == "selection":
		_do(trial, [{"type": "accept_jury"}])
	_do(trial, [{"type": "openings_done"}])
	equal([trial.stage, trial.jury.size()], ["state", 6], "and then the trial starts")


func test_rest_selection_questions_run_out() -> void:
	var trial := _panel(1)
	var picking := trial.selection
	for i in 5:
		_do(trial, [{"type": "ask_juror", "juror": picking.chairs[i], "question": "need"}])
	ok(trial.dispatch({"type": "ask_juror", "juror": picking.chairs[6], "question": "need"}) != "", "five questions")
	var before := _state(trial)
	for wrong: Dictionary in [{"type": "ask_juror", "juror": "nobody", "question": "need"}, {"type": "send_home", "juror": "nobody"}, {"type": "openings_done"}]:
		ok(trial.dispatch(wrong) != "", "%s is refused" % [wrong])
	equal(_state(trial), before, "and nothing changes")


## The defense strikes by what was said and by the file. Its strikes never come from anything about who somebody is.
func test_rest_selection_reads_only_what_was_said() -> void:
	var code := FileAccess.get_file_as_string("res://src/prosecution/selection.gd")
	for word: String in ["_truth", "\"account\"", "\"job\"", "\"sex\"", "\"race\"", "\"age\""]:
		ok(not code.contains(word), "it doesn't look at %s" % word)


func test_rest_plays_and_saves() -> void:
	var seen := {}
	for run: Array in [[0, "good", "never"], [3, "random", "fair"], [4, "plain", "fair"], [5, "good", "never"]]:
		var trial := _trial(run[0])
		Player.new(trial, run[1], 11, true, "never").play(func(_command: Dictionary) -> void:
			seen[trial.stage] = true
			if trial.stage in ["selection", "chambers", "split", "their_opening", "closings", "deliberation", "verdict", "over"]:
				var again: Trial = Trial.restore(Catalog.integers(JSON.parse_string(JSON.stringify(trial.to_save()))))
				ok(again != null and _state(again) == _state(trial), "the save opens as it was, at %s" % trial.stage))
	ok(seen.has("selection") and seen.has("verdict"), "the stages were reached: %s" % [seen.keys()])


## A defense that can't yet choose between two versions waits, and then only calls people it had already named.
func test_rest_defense_waits() -> void:
	var trial := _trial(1)
	_do(trial, [{"type": "begin", "team": ["cole", "grant"]}])
	trial.defense.waits = true
	equal(Pages.openings(trial)[-1]["title"], "The defense waits", "it says so")
	_do(trial, [{"type": "openings_done"}, {"type": "call", "witness": "nora", "by": "cole"}, {"type": "say", "verb": "ask", "subject": "basic"}])
	var named: Array = trial.witnesses_of_theirs()
	trial.witness = ""
	trial.stage = "state"
	trial.heard["i_tape"] = {"lab": true}
	trial.heard["w_gun"] = {"lab": true}
	trial.charge = "robbery"
	_do(trial, [{"type": "rest"}])
	equal(trial.stage, "their_opening", "and speaks before its first witness")
	ok(trial.witnesses_of_theirs().all(func(id: String) -> bool: return id in named), "nobody new is on its list")
	ok(not Pages.their_opening(trial)[0]["panels"].is_empty(), "it has something to say")
	_do(trial, [{"type": "their_opening_done"}])
	equal(trial.stage, "direct", "and its case begins")


func _rested(heard: Array, charge := "armed") -> Trial:
	var trial := _court(1)
	for id: String in heard:
		trial.heard[id] = {"lab": true}
	trial.witness = ""
	trial.stage = "state"
	trial.charge = charge
	trial.defense.waits = false
	trial.their_opening_waits = false
	_do(trial, [{"type": "rest"}])
	return trial


func test_rest_chambers_after_the_state_rests() -> void:
	# Everything was proved except the gun. Something close to it is enough to let the jury decide.
	var close := _rested(["s_nora_money", "s_dutton_closet", "i_tape", "s_nora_kneeling"])
	equal([close.stage, close.lacking], ["chambers", "firearm"], "nobody proved a gun")
	ok(close.dispatch({"type": "leave_chambers"}) != "", "the judge wants an answer first")
	_do(close, [{"type": "answer", "card": "s_nora_kneeling"}])
	equal(close.charge, "armed", "the charge stands")
	_do(close, [{"type": "leave_chambers"}])
	ok(close.stage in ["direct", "closing", "rebuttal"], "and the trial goes on")
	# Something that doesn't get there brings the charge down.
	var lower := _rested(["s_nora_money", "s_dutton_closet", "i_tape"])
	_do(lower, [{"type": "answer", "card": "i_tape"}])
	equal([lower.charge, lower.chamber["then"]], ["robbery", "defense"], "the jury gets the lighter charge")
	# And with nothing tying the defendant to it, there's no case.
	var gone := _rested(["s_nora_robbery"], "robbery")
	equal(gone.lacking, "identity", "nobody said who")
	_do(gone, [{"type": "answer", "card": ""}, {"type": "leave_chambers"}])
	equal([gone.stage, gone.outcome], ["over", "dismissed"], "the case is dismissed")


func test_rest_chambers_for_what_was_kept_out() -> void:
	var trial := _court(0)
	trial.kept_out["s_nora_knew"] = "It was ruled out."
	_do(trial, [{"type": "say", "verb": "ask", "subject": "s_nora_knew"}])
	equal(trial.stage, "chambers", "everybody goes to the judge's office")
	ok(trial.chamber["ruling"].contains("It was ruled out."), "the judge says why")
	_do(trial, [{"type": "leave_chambers"}])
	equal([trial.stage, trial.witness], ["stand", "nora"], "and the witness is still there afterward")


## What was held back comes out while a detective is on the stand, and the judge hears about it away from the jury.
func test_rest_chambers_for_what_was_held_back() -> void:
	var trial := _court(0, _trial(0).inv.setup["detectives"][0])
	var away: Array = trial.case_file.filter(func(id: String) -> bool: return trial.points_away(id) and trial.pre.is_paper(id))
	trial.pre.unsent[away[0]] = true
	_do(trial, [{"type": "pass"}])
	for i in 6:
		if trial.stage == "cross":
			_do(trial, [{"type": "allow"}])
	if trial.stage == "chambers":
		equal(trial.chamber["kind"], "held", "it's about what was held back")
	else:
		ok(trial.asked.has("cross:police:held") == false, "or it never came up")
	ok(trial.asked.has("cross:police:held"), "the defense asked about it")


func _split(which: int, guilty: int) -> Trial:
	var trial := _court(which)
	trial.jury = trial.rules["jurors"].slice(0, 6)
	trial.witness = ""
	trial.votes = {"first": {}, "last": {}, "outcome": "hung"}
	for i in 6:
		for vote: String in ["first", "last"]:
			trial.votes[vote][trial.jury[i]["id"]] = 5 if i < guilty else -5
	trial.stage = "deliberation"
	_do(trial, [{"type": "verdict"}, {"type": "finish"}])
	return trial


func test_rest_a_split_jury_opens_one_round() -> void:
	var trial := _split(1, 3)
	equal([trial.stage, trial.split], ["split", "hung"], "nobody won")
	_do(trial, [{"type": "offer", "charge": "armed", "rec": "none"}])
	if not trial.pre.last_word.is_empty():
		ok(trial.dispatch({"type": "offer", "charge": "robbery", "rec": "none"} if trial.pre.last_word != {"charge": "robbery", "rec": "none"} else {"type": "offer", "charge": "theft", "rec": "none"}) != "", "only the figure they named is still open")
		_do(trial, [{"type": "offer"}.merged(trial.pre.last_word), {"type": "plead"}, {"type": "finish"}])
		equal([trial.stage, trial.outcome], ["over", "plea"], "and it can end there")
	ok(_split(1, 5).swing() > _split(1, 1).swing(), "how the jury split changes what they'd take")
	var let_go := _split(3, 2)
	_do(let_go, [{"type": "drop"}])
	equal([let_go.stage, let_go.outcome, let_go.record()["split"]], ["over", "hung", "hung"], "or the State lets it go")


func test_rest_verdict_pages() -> void:
	for guilty: int in [0, 1, 3, 5, 6]:
		var trial := _split(1, guilty)
		for outcome: String in ["guilty", "lesser", "acquitted", "hung"]:
			trial.outcome = outcome
			trial.charge = "robbery" if outcome == "lesser" else "armed"
			trial.votes["outcome"] = outcome
			for page: Dictionary in Pages.deliberation(trial) + Pages.verdict(trial) + Pages.last_look(trial):
				ok(page["panels"].size() in range(1, 7), "%s fits on a page" % page["title"])
				for panel: Dictionary in page["panels"]:
					ok(panel.get("see", "") != "" and (panel.has("words") or panel.has("says")), "every panel has a picture and words")
					ok(not JSON.stringify(panel).contains("{"[0] + "h") and not str(panel.get("words", panel.get("says", ""))).contains("{"), "nothing is left to fill in: %s" % [panel])
	var heard := _split(1, 6)
	heard.outcome = "guilty"
	ok(heard.sentencing_words().contains(heard.sentence()), "the judge gives the sentence")


func test_rest_closings_have_their_own_words() -> void:
	for which in 10:
		var trial := _trial(which)
		Player.new(trial, "good", 1).play()
		if trial.defense_closing.is_empty():
			continue
		var opening: String = str(Pages._their_side(trial))
		for point: Dictionary in trial.defense_closing:
			ok(point["words"].length() > 20 and not point["words"].contains("{"), "the defense has words for %s" % point["part"])
			ok(not opening.contains(point["words"].trim_prefix("\"").trim_suffix("\"")) or trial.minds.strongest(false, point["part"]).filter(trial.is_claim).is_empty(), "and they aren't its opening again")


func test_rest_the_record() -> void:
	for skill: String in ["good", "plain", "random"]:
		var trial := _trial(3)
		Player.new(trial, skill, 2, true, "never").play()
		var record := trial.record()
		ok(trial.rules["record"]["office"].has(record["outcome"]), "the office has a word for %s" % record["outcome"])
		ok(record["people"][trial.defendant] == "defendant" and record["shifts"] > 0 and (record["sentence"] != "") == record["conviction"], "the record is whole")
		for moment: Dictionary in trial.moments:
			ok(moment["card"] == "" or trial.data["cards"].has(moment["card"]), "a reason opens something real")


func test_rest_data_is_complete() -> void:
	var trial := _trial(1)
	for info: Dictionary in trial.rules["jurors"]:
		for question: String in trial.rules["selection"]["ask"]:
			ok(info["answers"][question].begins_with("\""), "%s answers %s" % [info["name"], question])
	for id: String in trial.court["claims"]:
		ok(trial.claim(id)["close"].length() > 20, "the defense can argue %s" % id)
	for part: String in trial.court["inferred"]:
		for id: String in trial.court["inferred"][part]:
			ok(trial.data["cards"].has(id) and id not in trial.court["parts_of_charge"][part], "%s comes close to %s, and doesn't prove it" % [id, part])
	for outcome: String in ["guilty", "lesser"]:
		equal(trial.court["victim"]["words"][outcome].size(), 2, "the victim speaks")
