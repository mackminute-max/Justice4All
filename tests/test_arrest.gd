extends "res://tests/suite.gd"
## The arrest and what follows it, search warrants at the door, and the radio in the car.

const Catalog := preload("res://src/io/catalog.gd")
const CaseHost := preload("res://ui/case/host.gd")
const Investigation := preload("res://src/investigation/investigation.gd")
const Trial := preload("res://src/prosecution/trial.gd")

## Enough to hold Cal Dutton.
const AGAINST_DUTTON := ["dutton", "s_denny_van", "s_dutton_swap", "s_dutton_closet", "r_dutton_debt", "s_dutton_van", "s_dutton_alone", "s_dutton_drive"]


func _do(game: Investigation, steps: Array) -> void:
	for step: Dictionary in steps:
		equal(game.dispatch(step), "", str(step))
		answer(game)


func _say(verb: String, card: String) -> Dictionary:
	return {"type": "talk", "by": "cruz", "verb": verb, "card": card, "statement": ""}


## At the desk on the first afternoon, with some things collected and some cards in the file.
func _desk(gains := [], marks := []) -> Investigation:
	var game := Investigation.new({"case": "starlite", "detectives": ["cruz", "price"], "seed": 1})
	_do(game, [{"type": "roles", "roles": {"cruz": "canvass", "price": "search"}}])
	for area: String in game.data["scene"]["areas"]:
		_do(game, [{"type": "inventory", "area": area}])
	for item: String in marks:
		_do(game, [{"type": "mark", "item": item, "on": true}])
	_do(game, [{"type": "release"}])
	game._gain(gains)
	return game


func _wait(game: Investigation, until: int) -> void:
	while game.block < until:
		_do(game, [{"type": "wait"}])


func _finish_talk(person: String) -> Array:
	return [{"type": "end_talk", "person": person, "witness": false}, {"type": "finish_talks"}]


func test_arrest_takes_a_slot_and_leaves_two() -> void:
	var game := _desk(AGAINST_DUTTON, ["i_tape"])
	_do(game, [{"type": "lab", "item": "i_tape", "tests": [{"test": "violet"}]}, {"type": "arrest", "person": "dutton", "how": "go"}])
	equal([game.phase, game.block, game.blocks_left()], ["desk", 2, 2], "the arrest and the booking take one half day, and two are left")
	equal(game.cards["dutton"]["how"], "the arrest", "he's fingerprinted at booking")
	ok(game.results.has("i_tape"), "so a print the lab already has is his at the start of the first one")
	ok(game.dispatch({"type": "arrest", "person": "denny", "how": "go"}) != "", "one arrest")
	ok(game.dispatch({"type": "close"}) != "", "the case can't be dropped into a drawer now")
	ok("dutton" not in game.reachable() and "dutton" not in game.callable(), "nobody visits him at his shop")
	ok(game.dispatch({"type": "go", "plan": {"cruz": "dutton"}}) != "", "not even by mistake")
	_do(game, [{"type": "go", "plan": {"cruz": "dutton", "price": "dutton"}, "custody": true}])
	equal(game.talk_problem("cruz", "ask", "t_prints"), "their fingerprints were taken at booking", "nobody asks for what they have")
	_do(game, _finish_talk("dutton") + [{"type": "wait"}])
	equal([game.phase, game.blocks_left()], ["desk", 0], "the last news can still be read")
	ok(game.dispatch({"type": "wait"}) != "", "but the time is up")
	_do(game, [{"type": "hand_over"}])
	equal([game.ending["arrested"], game.ending["block"], game.ending["handed_over"]], ["dutton", 1, 4], "and the file goes to the State Attorney")


func test_arrest_needs_probable_cause() -> void:
	for how: String in ["go", "apb"]:
		var game := _desk(["dutton", "s_dutton_swap"])
		_do(game, [{"type": "arrest", "person": "dutton", "how": how}])
		if how == "apb":
			_do(game, [{"type": "wait"}])
		equal([game.phase, game.arrest["strength"], game.blocks_left()], ["desk", "", 2], "nobody says there wasn't enough")
		ok(not JSON.stringify(game.news).contains("robable cause"), "not even in the messages")
		_do(game, [{"type": "wait"}, {"type": "wait"}])
		equal([game.phase, game.arrest.is_empty(), game.hearings.back()["held"], game.block, game.blocks_left()], ["desk", true, false, 4, 4], "the judge lets him go, and the case goes on")
		ok(game.people["dutton"]["lawyer"] and "dutton" not in game.reachable(), "he has a lawyer now, so nobody can just ask him things")
		equal(game.record()["released"][0]["person"], "dutton", "and the record says so")
		game._gain(AGAINST_DUTTON)
		_do(game, [{"type": "arrest", "person": "dutton", "how": "go"}, {"type": "hand_over"}])
		equal([game.phase, game.ending["arrested"], game.arrest["strength"] != ""], ["over", "dutton", true], "he can be arrested again")
	var game := _desk(["dutton"], ["i_tape"])
	ok(game.dispatch({"type": "arrest", "person": "pruitt", "how": "go"}) != "", "nobody arrests a witness")


## The judge looks at everything there is by the first appearance, whenever it came in.
func test_arrest_is_judged_on_what_is_known_by_the_hearing() -> void:
	for early: bool in [false, true]:
		var game := _desk(["nora", "s_nora_robbery", "s_nora_money", "dutton", "s_dutton_swap", "s_dutton_van", "s_denny_van"], ["i_tape"])
		_do(game, [{"type": "lab", "item": "i_tape", "tests": [{"test": "violet"}]}, {"type": "arrest", "person": "dutton", "how": "go"}])
		equal(game.arrest["strength"], "", "there wasn't enough when the cuffs went on")
		_do(game, ([] if early else [{"type": "wait"}, {"type": "wait"}]) + [{"type": "hand_over"}])
		equal([game.phase, game.ending["arrested"], game.hearings.size()], ["over", "dutton", 1], "the tape is enough to hold him")
		# His prints were only taken because of the arrest, so the defense fights over the match.
		for answered: bool in [false, true]:
			var trial := Trial.new(game)
			equal(trial.from_bad_arrests(), {"i_tape": "prints"}, "what came from the arrest")
			for step: Dictionary in [{"type": "charge", "charge": "theft"}, {"type": "team", "team": ["cole", "grant"]}, {"type": "serve", "hold": []}]:
				equal(trial.dispatch(step), "", str(step))
			ok(trial.pre.motions[0]["kind"] == "arrest", "the defense brings it up then")
			if answered:
				equal(trial.dispatch({"type": "answer_motion", "motion": "arrest"}), "", "the State can answer")
			equal(trial.dispatch({"type": "hearing"}), "", "the judge rules")
			equal(trial.kept_out.has("i_tape"), not answered, "and prints can be taken again")


## Sent early without enough, the time passes and the judge lets them go. The file doesn't.
func test_arrest_sent_early_without_enough() -> void:
	var game := _desk(["dutton", "s_dutton_swap"])
	_do(game, [{"type": "arrest", "person": "dutton", "how": "go"}, {"type": "hand_over"}])
	equal([game.phase, game.block, game.arrest.is_empty()], ["desk", 4, true], "two half days are gone and so is he")
	ok(game.dispatch({"type": "hand_over"}) != "", "there's nobody to charge")


## What somebody says in a cell after an arrest like that can be fought over, and so can a lineup they couldn't refuse. What they said before can't.
func test_arrest_without_cause_spoils_what_came_of_it() -> void:
	var game := _desk(["dutton", "s_dutton_swap", "nora", "t_robbery", "s_nora_robbery"])
	_do(game, [{"type": "arrest", "person": "dutton", "how": "go"}, {"type": "go", "plan": {"cruz": "dutton", "price": "dutton"}, "custody": true}, _say("ask", "t_robbery"), _say("pin", "t_robbery")] + _finish_talk("dutton"))
	var said: Array = game.people["dutton"]["log"].reduce(func(all: Array, entry: Dictionary) -> Array: return all + entry["gives"], []).filter(func(id: String) -> bool: return game.card(id).get("by", "") == "dutton")
	ok(not said.is_empty(), "he said something")
	_do(game, [{"type": "showup", "witness": "nora", "suspect": "dutton"}])
	game._gain(AGAINST_DUTTON)
	if game.arrest.is_empty():
		_do(game, [{"type": "arrest", "person": "dutton", "how": "go"}])
	_do(game, [{"type": "hand_over"}])
	var trial := Trial.new(game)
	var out: Dictionary = trial.from_bad_arrests()
	for id: String in said:
		equal(out.get(id, ""), "statement", "%s came from it" % id)
	ok(not out.has("s_dutton_swap"), "what he said at his shop didn't")
	equal(trial.rule_on_arrest(out, false), "arrest_out", "it stays out")
	ok(said.all(func(id: String) -> bool: return trial.kept_out.has(id)), "all of it")
	trial = Trial.new(game)
	ok(trial.rule_on_arrest(out, true) in ["arrest_limited", "arrest_some"], "or is only good for testing him")
	ok(said.all(func(id: String) -> bool: return trial.limited.has(id) and not trial.kept_out.has(id)), "if the State answers")
	# An arrest with probable cause has nothing like this to fight over.
	var good := _desk(AGAINST_DUTTON)
	_do(good, [{"type": "arrest", "person": "dutton", "how": "go"}, {"type": "hand_over"}])
	ok(Trial.new(good).from_bad_arrests().is_empty(), "a good arrest leaves nothing to fight over")


## The week can only be stretched so far.
func test_arrest_cannot_go_on_forever() -> void:
	var game := _desk(["dutton", "denny"])
	_wait(game, 8)
	for who: String in ["dutton", "denny"]:
		_do(game, [{"type": "arrest", "person": who, "how": "go"}, {"type": "wait"}, {"type": "wait"}])
		ok(game.time_name().ends_with("Night"), "the time is up: %s" % game.time_name())
	equal([game.released_from.size(), game.time_name()], [2, "Tuesday, Night"], "both let go")
	ok(game.dispatch({"type": "arrest", "person": "dutton", "how": "go"}).contains("lieutenant"), "nobody signs for a third")
	_do(game, [{"type": "close"}])
	equal([game.phase, game.ending["arrested"]], ["over", ""], "and the file goes in the drawer")


func test_arrest_by_bulletin() -> void:
	var game := _desk(AGAINST_DUTTON)
	_do(game, [{"type": "arrest", "person": "dutton", "how": "apb"}])
	equal([game.block, game.apb, game.arrest.is_empty()], [1, "dutton", true], "it takes none of the detectives' time")
	ok(game.dispatch({"type": "close"}) != "", "nobody walks away from it")
	_do(game, [{"type": "go", "plan": {"cruz": "denny"}}] + _finish_talk("denny"))
	equal([game.arrest["person"], game.arrest["how"], game.blocks_left()], ["dutton", "apb", 2], "patrol has him by the next half day, and the two come after it")


## Two half days even if the arrest comes at the very end, and both of them count.
func test_arrest_at_the_end_of_the_week() -> void:
	for at: int in [6, 7, 8]:
		for how: String in ["go", "apb"]:
			var game := _desk(AGAINST_DUTTON)
			_wait(game, at)
			_do(game, [{"type": "arrest", "person": "dutton", "how": how}])
			if how == "apb" and at < 8:
				_do(game, [{"type": "wait"}])
			equal([game.phase, game.blocks_left()], ["desk", 2], "arrested in half day %d by %s" % [at, how])
			ok(game.time_name() != "Sunday, Night", "the week goes on: %s" % game.time_name())
			_do(game, [{"type": "records", "card": "nora"}, {"type": "wait"}, {"type": "wait"}])
			ok(game.requested.has("nora") and game.requests.is_empty(), "and Records still answers")
			equal(game.time_name().get_slice(",", 0), "Monday", "it ends on Monday")
			_do(game, [{"type": "hand_over"}])
			var trial := Trial.new(game)
			ok(trial.record()["arrested"] != "", "and the court knows when")
	var early := _desk(AGAINST_DUTTON)
	_wait(early, 3)
	_do(early, [{"type": "arrest", "person": "dutton", "how": "go"}, {"type": "hand_over"}])
	equal([early.ending["block"], early.ending["handed_over"]], [3, 4], "the file can go early")


## Something sent too late for the last evening gets done after all if there's an arrest.
func test_arrest_gives_the_lab_more_time() -> void:
	var game := _desk(AGAINST_DUTTON, ["i_shards"])
	_wait(game, 7)
	_do(game, [{"type": "lab", "item": "i_shards", "tests": [{"test": "materials"}]}])
	_do(game, [{"type": "arrest", "person": "dutton", "how": "go"}, {"type": "wait"}])
	ok(game.reports.has("i_shards"), "it's back on Monday")


func test_arrest_lineup_and_polygraph() -> void:
	var game := _desk(AGAINST_DUTTON + ["nora", "skip", "s_skip_met", "s_skip_owed", "s_skip_drawer", "s_skip_tape", "r_truck", "r_skip_record", "s_skip_inside"])
	ok(game.dispatch({"type": "showup", "witness": "nora", "suspect": "dutton"}).contains("won't stand in it"), "he can refuse before")
	ok(game.dispatch({"type": "lineup", "person": "dutton"}) != "", "and there's no booking picture of him")
	_do(game, [{"type": "arrest", "person": "dutton", "how": "go"}])
	_do(game, [{"type": "lineup", "person": "dutton"}, {"type": "showup", "witness": "nora", "suspect": "dutton"}])
	equal([game.blocks_left(), game.court["lineups"].size()], [1, 1], "afterward he can't, and it takes one of the two")
	game = _desk(["skip", "s_skip_met", "s_skip_owed", "s_skip_drawer", "s_skip_tape", "r_truck", "r_skip_record", "s_skip_inside", "s_skip_booth"])
	_do(game, [{"type": "arrest", "person": "skip", "how": "go"}, {"type": "book_polygraph"}, {"type": "wait"}, {"type": "polygraph", "person": "skip"}])
	ok(game.custody and game.court["custody"].size() == 1, "a test in a cell is an interrogation, rights and all")
	_do(game, _finish_talk("skip"))
	ok("poly_skip" in game.case_file and game.blocks_left() == 0, "called in the first of the two, and used in the second")


func _papers(game: Investigation) -> Array:
	var steps := [{"type": "board_subject", "board": 0, "subject": "dutton"}]
	for pin: Array in [["s_dutton_closet", "subject", "knowledge"], ["s_dutton_swap", "subject", "means"], ["s_denny_van", "subject", "scene"], ["s_dutton_van", "subject", "means"], ["r_dutton_debt", "subject", "motive"], ["s_dutton_van", "shop", "location"]]:
		if pin[0] in game.case_file:
			steps.append({"type": "pin", "board": 0, "card": pin[0], "to": pin[1], "rel": pin[2]})
	return steps + [{"type": "commit", "board": 0}, {"type": "want", "thing": "vehicle", "card": "s_denny_van"}]


func test_warrant_at_the_door() -> void:
	for good: bool in [true, false]:
		var game := _desk(AGAINST_DUTTON + ["shop"] if good else ["dutton", "s_denny_van", "s_dutton_van"])
		_do(game, [{"type": "go", "plan": {"cruz": "dutton"}}])
		ok(game.dispatch({"type": "secure", "place": "shop"}) != "", "nobody has said no yet")
		_do(game, [_say("ask", "t_look")])
		ok(not game.consents.has("shop") and game.can_secure("shop"), "he says no")
		_do(game, [{"type": "secure", "place": "shop"}, {"type": "let_go"}])
		equal(game.phase, "talk", "they can think better of it")
		_do(game, [{"type": "secure", "place": "shop"}] + _papers(game))
		ok(game.dispatch({"type": "submit", "place": "apartment"}) != "", "this affidavit is for this place")
		var block := game.block
		_do(game, [{"type": "submit", "place": "shop"}])
		if good:
			equal([game.phase, game.site, game.block], ["briefing", "shop", block], "the judge answers now, and the search is the same half day")
			ok("dutton" in game.here(), "he can still be asked things while they look")
			_do(game, [{"type": "roles", "roles": {"cruz": "canvass", "price": "search"}}, {"type": "approach", "detective": "cruz", "person": "dutton"}, {"type": "release"}])
			equal(game.block, block + 1, "one half day for all of it")
		else:
			equal([game.phase, game.block, game.news[0]["title"]], ["desk", block + 1, "The judge: no"], "a no ends the visit")
			_do(game, _papers(game))
			ok(game.dispatch({"type": "submit", "place": "shop"}).contains("nothing new") or game.news.any(func(item: Dictionary) -> bool: return not item["gives"].is_empty()), "and can't be asked again")


func test_consent_on_the_spot() -> void:
	var game := _desk(["carol"])
	_do(game, [{"type": "go", "plan": {"cruz": "carol"}}, _say("ask", "t_look")])
	ok(game.can_search_now("apartment"), "she says yes")
	var block := game.block
	_do(game, [{"type": "consent_search", "place": "apartment"}])
	equal([game.phase, game.block, game.outside("w_dbox")], ["briefing", block, false], "they start right away, and nothing is off the list")


func test_warrant_with_the_owner_in_a_cell() -> void:
	var game := _desk(AGAINST_DUTTON + ["shop"])
	_do(game, [{"type": "arrest", "person": "dutton", "how": "go"}] + _papers(game) + [{"type": "submit", "place": "shop"}, {"type": "wait"}, {"type": "serve", "place": "shop"}])
	ok(game.alone() and game.here().is_empty(), "there's nobody in the shop")
	_do(game, [{"type": "roles", "roles": {"cruz": "search", "price": "search"}}, {"type": "inventory", "area": "bay"}, {"type": "inventory", "area": "desk"}, {"type": "inventory", "area": "yard"}])
	for item: String in ["w_van", "w_bag", "w_letters", "w_fuses"]:
		_do(game, [{"type": "mark", "item": item, "on": true}])
	_do(game, [{"type": "release"}, {"type": "hand_over"}])
	equal(game.court["searches"][0]["outside"], ["w_bag", "w_letters", "w_fuses"], "three of them weren't on the warrant")
	for answered: bool in [false, true]:
		var trial := Trial.new(game)
		equal(trial.dispatch({"type": "charge", "charge": "armed"} if trial.pre.can_file("armed") else {"type": "charge", "charge": "theft"}), "", "the review comes first")
		equal(trial.dispatch({"type": "team", "team": ["cole", "grant"]}), "", "and then who tries it")
		equal(trial.dispatch({"type": "serve", "hold": []}), "", "the defense gets the file")
		var mine: Array = trial.pre.motions.filter(func(motion: Dictionary) -> bool: return motion["kind"] == "plain_view")
		equal(mine.size(), 1, "the defense fights over it")
		if answered:
			equal(trial.dispatch({"type": "answer_motion", "motion": mine[0]["id"]}), "", "the State can answer")
		equal(trial.dispatch({"type": "hearing"}), "", "the judge rules")
		equal([trial.kept_out.has("w_fuses"), trial.kept_out.has("w_bag"), trial.kept_out.has("w_letters")], [false, true, not answered], "in the open, hidden, and papers somebody had to read")


func test_radio_once_a_trip() -> void:
	var game := _desk(AGAINST_DUTTON + ["carol", "denny"])
	ok(game.dispatch({"type": "radio", "request": {"type": "records", "card": "dutton"}}) != "", "the radio is in the car")
	_do(game, [{"type": "go", "plan": {"cruz": "denny"}}])
	ok(game.dispatch({"type": "radio", "request": {"type": "wait"}}) != "", "it can't do everything")
	equal([game.radioed, game.calls_left], [false, 2], "and a no costs nothing")
	_do(game, [{"type": "radio", "request": {"type": "records", "card": "denny"}}])
	equal([game.calls_left, game.requests.size()], [1, 1], "it counts as a call")
	ok(game.dispatch({"type": "radio", "request": {"type": "records", "card": "nora"}}) != "", "once")
	_do(game, _finish_talk("denny") + [{"type": "go", "plan": {"cruz": "carol"}}, {"type": "radio", "request": {"type": "arrest", "person": "dutton", "how": "apb"}}] + _finish_talk("carol"))
	equal(game.arrest["person"], "dutton", "a bulletin can go out from the car")
	_do(game, [{"type": "go", "plan": {"cruz": "denny"}}, {"type": "radio", "request": {"type": "book_polygraph"}}])
	equal(game.calls_left, 1, "calling the examiner is the call, and isn't counted twice")


## The things to look for name only what exists, and every search place can be searched with a good list.
func test_warrant_data_is_complete() -> void:
	for version: String in CaseHost.VERSIONS:
		var data := Investigation.load_case("starlite", version)
		for thing: String in data["wants"]:
			for id: String in data["wants"][thing]["backs"]:
				ok(CaseHost.VERSIONS.any(func(other: String) -> bool: return Investigation.load_case("starlite", other)["cards"].has(id)), "%s backs %s" % [id, thing])
		for id: String in data["items"]:
			if data["items"][id].get("points_to", "") != "" and id.begins_with("w_"):
				ok(data["wants"].values().any(func(want: Dictionary) -> bool: return id in want["covers"]), "%s can be named in a warrant" % id)


## Everything new replays from a save.
func test_arrest_saves() -> void:
	var game := Investigation.new({"case": "starlite", "detectives": ["cruz", "price"], "seed": 1})
	var player: RefCounted = load("res://tools/investigation_player.gd").new(game, "careful")
	player.play()
	ok(game.commands.any(func(c: Dictionary) -> bool: return c["type"] == "arrest") and game.commands.any(func(c: Dictionary) -> bool: return c["type"] == "serve"), "a warrant and an arrest")
	var again: Investigation = Investigation.restore(Catalog.integers(JSON.parse_string(JSON.stringify(game.to_save()))))
	ok(again != null and JSON.stringify(again.record()) == JSON.stringify(game.record()), "and it's the same case after loading")


## A place can change by itself after a certain half shift, with nobody having been warned.
func test_arrest_places_change_with_time() -> void:
	var game := Investigation.new({"case": "starlite", "detectives": ["cruz", "price"], "seed": 1})
	var shared: Dictionary = game.data
	for late: bool in [false, true]:
		# The loaded case is shared, so this one changes a copy.
		game.data = shared.duplicate(true)
		game.data["sites"]["shop"]["cleans_from"] = 4
		game.cleaned.clear()
		game.court["searches"] = []
		game.block = 4 if late else 3
		game._serve("shop", "")
		equal("shop" in game.cleaned, late, "changed from Saturday First Half on")
		equal(game.court["searches"][0]["warned"], false, "and it's held against nobody")
		equal(game.is_there("w_lamp"), late, "so what's there goes with it")
