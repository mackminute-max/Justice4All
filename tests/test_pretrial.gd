extends "res://tests/suite.gd"
## Between the arrest and the first witness: that every choice can be saved and undone where it should be, that nothing is spent twice,
## that the judge, the defense and the plea talks are fair, and that none of it knows who did it.

const Catalog := preload("res://src/io/catalog.gd")
const Player := preload("res://tools/prosecution_player.gd")
const Trial := preload("res://src/prosecution/trial.gd")


static var _files: Array = []


func _trial(which: int) -> Trial:
	if _files.is_empty():
		_files = Catalog.load_json("res://data/prosecution/starlite_ready.json")
	return Trial.new(Trial.Investigation.restore(_files[which].duplicate(true)))


## A trial in the State Attorney's Office, with the charge filed.
func _office(which: int, charge := "armed", sent := false) -> Trial:
	var trial := _trial(which)
	_do(trial, [{"type": "charge", "charge": charge}, {"type": "team", "team": ["cole", "grant"]}])
	if sent:
		_do(trial, [{"type": "serve", "hold": []}])
	return trial


func _do(trial: Trial, commands: Array) -> void:
	for command: Dictionary in commands:
		equal(trial.dispatch(command), "", "%s is allowed" % [command])


func _state(trial: Trial) -> String:
	var pre: Trial.Pretrial = trial.pre
	return JSON.stringify([trial.stage, trial.charge, trial.team, trial.plan, trial.order, trial.promises, trial.ready, trial.ready_cross, trial.kept_out, trial.limited, trial.case_file, trial.log, trial.links, trial.outcome,
		trial.heard, trial.standing, trial.nerves, trial.trust, trial.asked, trial.moments, pre.spent, pre.served, pre.unsent, pre.held, pre.sworn, pre.deposed, pre.errands, pre.motions, pre.ruled, pre.tries, pre.limit, pre.talks, pre.agreed, pre.deal, pre.news])


func test_pretrial_plays_to_the_end() -> void:
	var endings := {}
	for which in 15:
		for skill: String in ["good", "plain", "random"]:
			for deals: String in ["never", "fair", "cheap"]:
				var trial := _trial(which)
				Player.new(trial, skill, which + deals.length(), true, deals).play()
				equal(trial.stage, "over", "file %d, %s, %s" % [which, skill, deals])
				endings[trial.outcome] = true
				ok(trial.pre.spent.size() <= 2, "never more than two half days")
	ok(endings.has("plea") and endings.has("guilty") and endings.has("acquitted"), "it ends in different ways: %s" % [endings.keys()])


func test_pretrial_save_after_every_step() -> void:
	for run: Array in [[1, "random", "fair"], [5, "random", "never"], [0, "good", "never"]]:
		var trial := _trial(run[0])
		Player.new(trial, run[1], 3, true, run[2]).play(func(_command: Dictionary) -> void:
			if trial.called.is_empty():
				var again: Trial = Trial.restore(Catalog.integers(JSON.parse_string(JSON.stringify(trial.to_save()))))
				ok(again != null and _state(again) == _state(trial), "the save opens as it was, at %s" % trial.stage))


func test_pretrial_refusals_change_nothing() -> void:
	for which: int in [1, 5]:
		for run in 4:
			var trial := _office(which)
			var player := Player.new(trial, "random", run, true, "fair")
			for step in 60:
				if trial.stage != "office":
					break
				var command: Dictionary = player._anything()
				var was := _state(trial)
				if not command.is_empty() and trial.dispatch(command) != "":
					equal(_state(trial), was, "%s was refused and changed nothing" % [command])


func test_pretrial_double_click() -> void:
	var trial := _office(1, "armed", true)
	var spend := {"type": "ready_cross", "witness": "dutton", "at": trial.commands.size()}
	_do(trial, [spend])
	ok(trial.dispatch(spend) != "", "the second click is refused")
	equal(trial.pre.half_days(), 1, "and one half day is gone")
	var offer := {"type": "offer", "charge": "armed", "rec": "none", "at": trial.commands.size()}
	_do(trial, [offer])
	ok(trial.dispatch(offer) != "", "an offer is made once")
	equal(trial.pre.talks.size(), 1, "and heard once")


func test_pretrial_never_reads_the_truth() -> void:
	var code := FileAccess.get_file_as_string("res://src/prosecution/pretrial.gd")
	ok(not code.contains("_truth") and not code.contains("\"account\""), "it doesn't look at who did it")
	for deals: String in ["never", "fair"]:
		var one := _trial(3)
		var two := _trial(3)
		two.court = two.court.duplicate(true)
		two.court["defense"]["denny"]["account"]["true"] = not two.court["defense"]["denny"]["account"]["true"]
		Player.new(one, "plain", 5, true, deals).play()
		Player.new(two, "plain", 5, true, deals).play()
		equal(_state(one), _state(two), "the same trial either way")


func test_pretrial_every_file_supports_a_charge() -> void:
	for which in 15:
		var trial := _trial(which)
		ok(trial.rules["charges"].keys().any(trial.pre.can_file), "file %d can be charged" % which)
		for charge: String in trial.rules["charges"]:
			if not trial.pre.can_file(charge):
				ok(trial.dispatch({"type": "charge", "charge": charge}) != "", "%s can't be filed on nothing" % charge)


## The strings on the board are on the pad, and it says nothing about them.
func test_pretrial_story_starts_from_the_board() -> void:
	var trial := _office(4)
	var placed := 0
	for part: String in trial.plan:
		for piece: Dictionary in trial.plan[part]:
			placed += 1
			equal(piece["witness"], "", "nobody has been chosen to tell it")
	ok(placed > 5, "what was on the board is there")
	equal(trial.pre.where("r_denny_1981"), "", "except what no jury may hear")
	equal(trial.pre.where("r_denny_evict"), "why", "a motive goes under why")


func test_pretrial_story() -> void:
	var trial := _office(0)
	_do(trial, [{"type": "place", "card": "s_nora_robbery", "part": "crime", "witness": "nora"}, {"type": "place", "card": "i_tape", "part": "in", "witness": "lab"}])
	equal(trial.order, ["nora", "lab"], "whoever brings something in is on the list")
	ok(trial.dispatch({"type": "place", "card": "s_nora_robbery", "part": "crime", "witness": "denny"}) != "", "only somebody who knows it can tell it")
	_do(trial, [{"type": "place", "card": "i_tape", "part": "away", "witness": trial.inv.setup["detectives"][0]}])
	equal([trial.pre.where("i_tape"), trial.order.size()], ["away", 3], "a card moves, and is only in one place")
	ok(trial.dispatch({"type": "place", "card": "s_denny_drawer", "part": "crime", "witness": "denny"}) != "", "three witnesses are the most")
	_do(trial, [{"type": "order", "witness": "nora", "to": 2}, {"type": "order", "witness": "lab", "to": -1}])
	equal(trial.order[-1], "nora", "the order is the player's")
	_do(trial, [{"type": "order", "witness": "nora", "to": -1}])
	equal(trial.pre.who_brings("s_nora_robbery"), "", "taking somebody off leaves their part open")


func test_pretrial_promises_say_only_what_is_in_the_story() -> void:
	for which: int in [0, 3]:
		for part: String in ["why", "in", "crime", "away", "after"]:
			var trial := _office(which)
			for other: String in trial.plan:
				trial.plan[other] = []
			var plain: String = trial.pre.promise_line(part)
			ok(plain != trial.court["parts"][part]["cole"][trial.defendant] and not plain.contains("{"), "%s is plain with nothing in it" % part)
			trial.plan["crime"] = [{"card": trial.pre.words["promise_needs"][part][trial.defendant][0], "witness": ""}]
			equal(trial.pre.promise_line(part), trial.court["parts"][part]["cole"][trial.defendant], "and says more when it can")


func test_pretrial_half_days_run_out() -> void:
	var trial := _office(0, "armed", true)
	_do(trial, [{"type": "prepare", "witness": "nora", "subjects": trial.pre.subjects_for("nora").slice(0, 2)}, {"type": "ready_cross", "witness": "dutton"}])
	equal(trial.ready["nora"].size(), 2, "ready on two subjects")
	for command: Dictionary in [{"type": "prepare", "witness": "denny", "subjects": ["s_denny_key"]}, {"type": "errand", "by": trial.inv.setup["detectives"][0], "see": "nora", "card": "i_cash"}]:
		ok(trial.dispatch(command) != "", "no time for %s" % command["type"])
	_do(trial, [{"type": "place", "card": "s_nora_robbery", "part": "crime", "witness": "nora"}, {"type": "sit_in", "witness": "nora"}])


func test_pretrial_errand_can_bring_something_new() -> void:
	var trial := _office(2, "armed", true)
	var fresh := ""
	var again := _office(2, "armed", true)  # a refused errand changes nothing, so a new office is only needed after one that went ahead
	for who: String in trial.pre.can_see():
		for id: String in trial.case_file:
			var had := again.case_file.size()
			if again.dispatch({"type": "errand", "by": again.inv.setup["detectives"][0], "see": who, "card": id}) == "":
				ok(again.pre.news[-1]["text"].length() > 20, "%s about %s is written down" % [who, id])
				if again.case_file.size() > had:
					fresh = again.case_file[-1]
					ok(not again.pre.is_paper(fresh) or again.pre.unsent.has(fresh), "the defense hasn't seen it")
				again = _office(2, "armed", true)
	ok(fresh != "", "somebody has something to add")
	ok(trial.dispatch({"type": "errand", "by": trial.inv.setup["detectives"][0], "see": trial.defendant, "card": "i_tape"}) != "", "the defendant has a lawyer")


func test_pretrial_the_lab_finishes() -> void:
	var trial := _office(1)
	var out: Array = trial.case_file.filter(func(id: String) -> bool: return trial.is_item(id) and trial.still_out(id))
	ok(not out.is_empty() and not trial.text_of(out[0]).contains(trial.data["items"][out[0]]["lab"]), "nobody reads a result before it's back")
	_do(trial, [{"type": "prepare", "witness": "nora", "subjects": trial.pre.subjects_for("nora").slice(0, 1)}])
	ok(trial.text_of(out[0]).contains(trial.data["items"][out[0]]["lab"]), "and then they can")


func test_pretrial_motions() -> void:
	var plain := _office(5, "armed", true)
	equal(plain.pre.motions.map(func(motion: Dictionary) -> String: return motion["kind"]), ["threat"], "what followed a threat is challenged, and a search that found nothing isn't")
	_do(plain, [{"type": "order", "witness": "nora", "to": 0}])
	ok(plain.dispatch({"type": "go"}) != "", "the judge comes first")
	var answered := _office(5, "armed", true)
	_do(answered, [{"type": "answer_motion", "motion": answered.pre.motions[0]["id"]}, {"type": "hearing"}])
	_do(plain, [{"type": "place", "card": "s_denny_stayed", "part": "in", "witness": plain.inv.setup["detectives"][0]}, {"type": "hearing"}])
	equal([plain.pre.motions[0]["ruling"], answered.pre.motions[0]["ruling"]], ["threat_out", "threat_limited"], "being ready helps")
	equal(plain.pre.where("s_denny_stayed"), "", "what was kept out is out of the story")
	ok("s_denny_stayed" in plain.case_file and plain.note("s_denny_stayed").contains("Kept out"), "and is marked in the Case File")
	_do(plain, [{"type": "hearing_done"}])
	ok(plain.dispatch({"type": "ready_cross", "witness": "denny"}) != "", "there's no more preparation")
	_do(plain, [{"type": "place", "card": "s_nora_robbery", "part": "crime", "witness": "nora"}, {"type": "promise", "part": "crime"}, {"type": "go"}])
	equal(plain.stage, "selection", "and then the trial")


func test_pretrial_searches() -> void:
	var worth: int = _trial(0).warrant_strength("shop")
	for want: Array in [[worth + 9, true, "search_out"], [worth + 1, false, "search_out"], [worth + 1, true, "search_in"], [worth, false, "search_in"]]:
		var trial := _office(0, "armed", true)
		equal(trial.pre.motions.map(func(motion: Dictionary) -> String: return motion["id"]), ["search:shop", "plain_view:shop"], "the shop is challenged, and so is what wasn't on the list")
		trial.inv.rules["search"]["needs"] = want[0]
		_do(trial, [{"type": "place", "card": "w_bag", "part": "after", "witness": trial.inv.setup["detectives"][0]}] + ([{"type": "answer_motion", "motion": "search:shop"}] if want[1] else []) + [{"type": "hearing"}])
		equal(trial.pre.motions[0]["ruling"], want[2], "a search that needs %d, answered %s" % [want[0], want[1]])
		equal(trial.pre.where("w_bag") == "", want[2] == "search_out", "and the bag goes with it")


func test_pretrial_what_was_held_back() -> void:
	var trial := _office(3)
	_do(trial, [{"type": "serve", "hold": ["i_skates", "s_nora_keys"]}, {"type": "place", "card": "s_nora_robbery", "part": "crime", "witness": "nora"}])
	ok(trial.note("i_skates").contains("Held back") and trial.court["defense"].has("denny"), "it's marked")
	if not trial.pre.motions.is_empty():
		_do(trial, [{"type": "hearing"}, {"type": "hearing_done"}])
	_do(trial, [{"type": "go"}])
	while trial.stage == "selection":
		_do(trial, [{"type": "accept_jury"}])
	_do(trial, [{"type": "openings_done"}])
	ok(trial.kept_out.has("i_skates") and trial.kept_out.has("s_nora_keys"), "the State can't use what it never sent")
	var by: String = trial.inv.setup["detectives"][0]
	_do(trial, [{"type": "call", "witness": by, "by": "cole"}, {"type": "pass"}])
	equal(trial.questions_left[0]["id"], "police:held", "a detective is asked about it first")
	var trust := trial.trust
	_do(trial, [{"type": "allow"}])
	ok(trial.trust < trust and trial.marks.has("held") and not trial.kept_out.has("i_skates"), "it costs the jury's trust, and it's out in the open")


func test_pretrial_depositions() -> void:
	for which: int in [0, 1, 3, 5]:
		var trial := _office(which, "armed", true)
		ok(not trial.pre.to_depose().is_empty(), "somebody is questioned")
		for who: String in trial.pre.to_depose():
			var asks: Array = trial.pre.deposition(who)
			ok(asks.size() >= 1, "%s is asked a few things" % who)
			_do(trial, [{"type": "sit_in", "witness": who}])
			for ask: Dictionary in asks:
				for id: String in ask["gives"]:
					ok(id in trial.case_file and trial.defense.known(id), "%s is in both files" % id)
			ok(trial.dispatch({"type": "sit_in", "witness": who}) != "", "once")


func test_pretrial_pleas() -> void:
	var first := _office(1)
	ok(first.dispatch({"type": "offer", "charge": "armed", "rec": "low"}) != "", "not before they've seen the file")
	for which in 15:
		var most := 99
		for charge: String in ["armed", "robbery", "theft"]:
			for rec: String in ["none", "middle", "low"]:
				var trial := _office(which, "armed", true)
				trial.pre.talks = [{"offer": {}, "answer": "refused", "text": "", "counter": {}, "strength": 0}]
				_do(trial, [{"type": "offer", "charge": charge, "rec": rec}])
				var yes := 1 if trial.pre.talks[-1]["answer"] == "accepted" else 0
				ok(yes == 1 or most == 99, "somebody who'd take a heavier deal takes this one")
				if yes == 1:
					most = trial.pre._burden({"charge": charge, "rec": rec})
				ok(not str(trial.pre.talks[-1]["text"]).contains("{"), "the answer is whole")
	var trial := _office(8, "armed", true)
	for i in 3:
		_do(trial, [{"type": "offer", "charge": "armed", "rec": ["none", "middle", "low"][i]}])
	ok(trial.dispatch({"type": "offer", "charge": "theft", "rec": "low"}) != "", "three tries")
	_do(trial, [{"type": "sit_in", "witness": "nora"}])
	equal(trial.pre.talk_open(), "", "and one more when something changes")


## The judge can go higher than the deal, and then the defendant can take it back.
func test_pretrial_the_judge_decides() -> void:
	var trial := _office(3, "armed", true)
	trial.pre.words = trial.pre.words.duplicate(true)
	trial.pre.words["plea"]["denny"]["accepts"] = [[-99, 0]]
	trial.pre.limit = -1
	trial.pre.agreed = {"charge": "theft", "rec": "low"}
	_do(trial, [{"type": "plead"}])
	equal([trial.stage, trial.pre.talks[-1]["answer"]], ["office", "withdrawn"], "it's off")
	trial.pre.words["plea"]["denny"]["accepts"] = [[-99, 30]]
	trial.pre.agreed = {"charge": "theft", "rec": "low"}
	_do(trial, [{"type": "plead"}])
	equal([trial.stage, trial.outcome, trial.charge], ["plea", "plea", "theft"], "it's done")
	ok(trial.pre.deal["sentence"] == trial.rules["pretrial"]["plea"]["sentence"]["theft"]["middle"], "at what the judge said")
	_do(trial, [{"type": "finish"}])
	equal(trial.stage, "over", "the case is closed")
	ok(trial.record()["conviction"] and trial.record()["deal"]["charge"] == "theft", "and the record says how")


func test_pretrial_dropping_the_case() -> void:
	var trial := _office(4)
	_do(trial, [{"type": "drop"}])
	equal([trial.stage, trial.record()["outcome"]], ["over", "dropped"], "the State can always stop")


func test_pretrial_goes_to_court_unprepared() -> void:
	for which in 15:
		var trial := _office(which, "theft", true)
		_do(trial, [{"type": "order", "witness": "nora", "to": 0}])
		if not trial.pre.motions.is_empty():
			_do(trial, [{"type": "hearing"}, {"type": "hearing_done"}])
		_do(trial, [{"type": "go"}])
		Player.new(trial, "plain", which).play()
		equal(trial.stage, "over", "file %d is tried with nothing ready" % which)


func test_pretrial_data_is_complete() -> void:
	var trial := _office(0)
	var words: Dictionary = trial.pre.words
	for who: String in words["depositions"]:
		for ask: Dictionary in words["depositions"][who]:
			ok(ask["q"].ends_with("?") and ask["a"] != "", "%s is asked and answers" % who)
			for id: String in ask["gives"]:
				equal(trial.card(id)["by"], who, "%s says %s" % [who, id])
	for who: String in words["plea"]:
		for answer: String in ["accepted", "refused", "countered", "holding"]:
			ok(not words["plea"][who]["replies"][answer].is_empty(), "%s has words for %s" % [who, answer])
	for part: String in words["promise_needs"]:
		for who: String in words["promise_needs"][part]:
			for id: String in words["promise_needs"][part][who]:
				ok(trial.data["cards"].has(id), "%s is a card" % id)
