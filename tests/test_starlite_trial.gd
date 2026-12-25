extends "res://tests/suite.gd"
## The rules of the trial that follows the Starlite investigation.

const Catalog := preload("res://src/io/catalog.gd")
const Investigation := preload("res://src/investigation/investigation.gd")
const Player := preload("res://tools/trial_player.gd")
const Trial := preload("res://src/trial/trial.gd")


func _ready_case(who: String, skip := 0) -> Investigation:
	for saved: Dictionary in Catalog.load_json("res://data/trial/starlite_ready.json"):
		var game: Investigation = Investigation.restore(saved)
		if game.ending["arrested"] == who:
			if skip == 0:
				return game
			skip -= 1
	return null


func _do(trial: Trial, steps: Array) -> void:
	for step: Dictionary in steps:
		equal(trial.dispatch(step), "", str(step))


func _filed(game: Investigation, team := ["reyes", "cole"]) -> Trial:
	var trial := Trial.new(game)
	_do(trial, [{"type": "charge", "charge": "armed", "prosecutors": team}])
	return trial


func _seated(trial: Trial, promises := [], hidden := []) -> Trial:
	_do(trial, [{"type": "disclose", "hidden": hidden}, {"type": "trial"}, {"type": "seat"}, {"type": "open", "promises": promises}])
	return trial


func _say(verb: String, card: String, statement := "") -> Dictionary:
	return {"type": "say", "verb": verb, "card": card, "statement": statement}


func _finish_witness(trial: Trial) -> void:
	if trial.stage == "stand":
		_do(trial, [{"type": "pass"}])
	while trial.stage == "cross":
		_do(trial, [{"type": "allow"}])
	if trial.stage == "redirect":
		_do(trial, [{"type": "repair", "card": ""}])


## Dutton's defense, with the State's case behind it.
func _against_dutton(team := ["reyes", "cole"]) -> Trial:
	var trial := _filed(_ready_case("dutton"), team)
	trial = _seated(trial)
	_do(trial, [{"type": "call", "witness": "nora", "by": team[0]}, _say("ask", "s_nora_robbery")])
	_finish_witness(trial)
	_do(trial, [{"type": "call", "witness": trial.inv.setup["detectives"][0], "by": team[0]}])
	# What the search found, then the records, then what he told them.
	for kind: String in ["evidence", "record", "statement"]:
		for entry: Dictionary in trial.data["support"]["dutton"]:
			var id: String = entry["card"]
			if trial.usable(id) and trial.card(id)["kind"] == kind and trial.card(id).get("by", "dutton") == "dutton" and not trial.is_item(id) and "exculpatory" not in entry["rel"] and trial.composure[trial.witness] > 2:
				_do(trial, [_say("ask", id)])
	_finish_witness(trial)
	_do(trial, [{"type": "call", "witness": "lab", "by": team[0]}])
	for id: String in trial.case_file.filter(trial.is_item):
		if trial.composure["lab"] > 2:
			_do(trial, [_say("ask", id)])
	_finish_witness(trial)
	_do(trial, [{"type": "rest"}, {"type": "go_on"}])
	return trial


func test_starlite_trial_charge() -> void:
	var trial := Trial.new(_ready_case("dutton"))
	ok(trial.dispatch({"type": "charge", "charge": "armed", "prosecutors": ["reyes"]}) != "", "it takes two prosecutors")
	ok(trial.dispatch({"type": "charge", "charge": "armed", "prosecutors": ["reyes", "reyes"]}) != "", "and not the same one twice")
	ok(trial.dispatch({"type": "charge", "charge": "arson", "prosecutors": ["reyes", "cole"]}) != "", "only the charges there are")
	_do(trial, [{"type": "charge", "charge": "theft", "prosecutors": ["reyes", "cole"]}])
	equal(trial.offers(), [], "there's nothing below grand theft to offer")
	equal(trial.watcher(), "cole", "the one not asking watches")


func test_starlite_trial_leaves_the_investigation_alone() -> void:
	var game := _ready_case("dutton")
	var before := JSON.stringify([game.to_save(), game.case_file, game.court])
	Player.new(Trial.new(game), "careful").play()
	equal(JSON.stringify([game.to_save(), game.case_file, game.court]), before, "a trial only reads the investigation")


func test_starlite_trial_preparation() -> void:
	var trial := _filed(_ready_case("dutton"))
	var who: String = trial.could_call()[0]
	ok(trial.dispatch({"type": "trial"}) != "", "the defense gets the file first")
	_do(trial, [{"type": "prepare", "witness": who}])
	ok(trial.dispatch({"type": "prepare", "witness": who}) != "", "nobody is prepared twice")
	equal(trial.prep_left(), 3, "each job takes half a day")
	for id: String in trial.could_call().slice(1, 4):
		_do(trial, [{"type": "prepare", "witness": id}])
	ok(trial.dispatch({"type": "prepare", "witness": "lab"}) != "", "the time runs out")
	trial = _seated(trial)
	_do(trial, [{"type": "call", "witness": who, "by": "reyes"}])
	var fresh := _seated(_filed(_ready_case("dutton")))
	_do(fresh, [{"type": "call", "witness": who, "by": "reyes"}])
	ok(trial.composure[who] > fresh.composure[who], "a prepared witness lasts longer")


func test_starlite_trial_threats_become_motions() -> void:
	var found := 0
	for saved: Dictionary in Catalog.load_json("res://data/trial/starlite_ready.json"):
		var game: Investigation = Investigation.restore(saved)
		var clean := Trial.new(game)
		ok(not clean.motions.any(func(motion: Dictionary) -> bool: return motion["id"] == "statements") or game.court["threats"].size() > 0, "no threat, no motion about statements")
		# The same record, with the first interview of the defendant opened by a threat.
		var log: Array = game.people[game.ending["arrested"]]["log"]
		log.push_front({"by": game.setup["detectives"][0], "verb": "intimidate", "card": "t_robbery", "said": "", "text": "", "cue": "", "tag": "", "gives": [], "block": log[0]["block"]})
		var trial := Trial.new(game)
		var motion: Array = trial.motions.filter(func(m: Dictionary) -> bool: return m["id"] == "statements")
		if motion.is_empty():
			continue
		found += 1
		ok(motion[0]["cards"].all(func(id: String) -> bool: return trial.card(id)["by"] == trial.defendant), "it is about what the defendant said")
		_do(trial, [{"type": "charge", "charge": "armed", "prosecutors": ["reyes", "cole"]}, {"type": "disclose", "hidden": []}, {"type": "trial"}])
		ok(motion[0]["cards"].all(func(id: String) -> bool: return id in trial.out), "nobody answered, so the jury won't hear it")
	ok(found > 0, "at least one case had statements to lose")


func test_starlite_trial_warrant_is_read_again() -> void:
	var trial := _filed(_ready_case("dutton"))
	var motion: Dictionary = trial.motions.filter(func(m: Dictionary) -> bool: return m["id"] == "search")[0]
	var strong := trial._warrant_strength(motion["place"])
	ok(strong > 0, "the affidavit still says something")
	var sworn: Array = trial.inv.submitted.filter(func(old: Dictionary) -> bool: return old["kind"] == "search" and old["approved"] and old["place"] == motion["place"])[0]["draft"]["lines"]
	for line: Dictionary in sworn:
		line["in"] = false
	_do(trial, [{"type": "answer", "motion": "search"}, {"type": "disclose", "hidden": []}, {"type": "trial"}])
	ok(motion["lost"], "a warrant with nothing behind it falls")
	ok(motion["cards"].all(func(id: String) -> bool: return id in trial.out and not trial.usable(id)), "and what it found goes with it")


func test_starlite_trial_hearsay_and_foundation() -> void:
	var trial := _seated(_filed(_ready_case("dutton")))
	_do(trial, [{"type": "call", "witness": "nora", "by": "reyes"}])
	var judge := trial.judge
	var his: String = trial.case_file.filter(func(id: String) -> bool: return trial.card(id).get("by", "") == "dutton")[0]
	_do(trial, [_say("ask", his)])
	ok(not trial.heard(his) and trial.judge < judge, "Nora can't repeat what Dutton told the police")
	var item: String = trial.case_file.filter(trial.is_item)[0]
	_do(trial, [_say("ask", item)])
	ok(not trial.heard(item), "and can't identify something she never saw")
	_finish_witness(trial)
	_do(trial, [{"type": "call", "witness": trial.inv.setup["detectives"][0], "by": "reyes"}, _say("ask", his), _say("ask", item)])
	ok(trial.heard(his), "a detective can say what the defendant told the police")
	equal(trial.admitted[item], "seen", "and can bring the thing in, but not say what the lab made of it")
	_finish_witness(trial)
	_do(trial, [{"type": "call", "witness": "lab", "by": "reyes"}, _say("ask", item)])
	equal(trial.admitted[item], "lab", "the lab can")


func test_starlite_trial_surprises() -> void:
	var trial := _seated(_filed(_ready_case("dutton")))
	_do(trial, [{"type": "call", "witness": "nora", "by": "reyes"}])
	for topic: String in trial.data["people"]["nora"]["answers"]:
		for verb: String in ["ask", "pin"]:
			for id: String in trial._knows(verb, topic):
				if id not in trial.case_file:
					_do(trial, [_say(verb, topic if topic in trial.case_file else "t_robbery")])
					if topic in trial.case_file:
						ok(trial.heard(id) and id in trial.case_file, "the jury hears it when the player does")
						ok(trial.links.any(func(link: Dictionary) -> bool: return not link["good"]), "and the last screen says so")
						return
	ok(true, "nothing was left to be surprised by")


func test_starlite_trial_pinning() -> void:
	var trial := _against_dutton()
	if "dutton" != trial.witness:
		_do(trial, [{"type": "pass"}])
	equal(trial.witness, "dutton", "he takes the stand")
	var breaks: Dictionary = trial.data["people"]["dutton"]["breaks"]
	var told := 0
	for statement: String in trial.claims.duplicate():
		var proof: Array = breaks.get(statement, {}).get("cards", []).filter(func(id: String) -> bool: return trial.usable(id) and trial.confront_ready(id) and (not trial.is_item(id) or trial.admitted[id] == "lab"))
		if proof.is_empty():
			continue
		told += 1
		var before := trial.caught.size()
		var known: bool = statement in trial.inv.case_file
		_do(trial, [_say("confront", proof[0], statement)])
		equal(trial.caught.size() > before, known, "a story breaks at once only if the detectives have it in the notebook")
		if not known:
			_do(trial, [_say("pin", statement), _say("confront", proof[0], statement)])
			ok(trial.tried.size() > 0, "pinning it first is always allowed")
		break
	ok(told > 0, "something he says can be broken: %s, with %s" % [trial.claims, trial.admitted])


func test_starlite_trial_box_them_in() -> void:
	var trial := _against_dutton(["grant", "cole"])
	_do(trial, [{"type": "ability", "by": "grant"}])
	ok(trial.claims.all(func(id: String) -> bool: return trial.pinned.has(id)), "everything is fixed at once")
	ok(trial.dispatch({"type": "ability", "by": "grant"}) != "", "once in the trial")


func test_starlite_trial_police_methods_come_back() -> void:
	var game := _ready_case("dutton")
	var by: String = game.setup["detectives"][0]
	game.court["threats"].append({"by": by, "person": "denny", "personal": false, "gave": []})
	game.court["bluffs"].append({"by": by, "person": "denny", "card": "i_shards", "said": "We have it all.", "true": false})
	var trial := _seated(_filed(game))
	_do(trial, [{"type": "call", "witness": by, "by": "reyes"}, {"type": "pass"}])
	equal(trial.stage, "cross", "the defense has questions")
	var ids: Array = trial.attacks.map(func(attack: Dictionary) -> String: return attack["id"])
	ok("police:threat" in ids or "police:left_out" in ids, "and starts with what hurts most: %s" % [ids])
	var hurt := trial.hurt
	_finish_witness(trial)
	ok(trial.hurt > hurt and trial.police_marks() > 0, "the jury remembers")
	ok(trial.links.any(func(link: Dictionary) -> bool: return not link["good"]), "and the last screen says where it came from")


func test_starlite_trial_objections() -> void:
	var trial := _seated(_filed(_ready_case("dutton")))
	_do(trial, [{"type": "call", "witness": "nora", "by": "reyes"}, _say("ask", "s_nora_robbery"), {"type": "pass"}])
	equal(trial.stage, "cross", "the defense has questions")
	var bad: Array = trial.attacks.filter(func(attack: Dictionary) -> bool: return attack.has("objection"))
	ok(not bad.is_empty(), "one of them breaks a rule")
	while trial.stage == "cross":
		var attack: Dictionary = trial.attacks[0]
		var judge := trial.judge
		var hurt := trial.hurt
		if attack.has("objection"):
			_do(trial, [{"type": "object", "reason": attack["objection"]}])
			equal([trial.hurt, trial.judge], [hurt, judge], "the right objection costs nothing and stops the question")
		else:
			_do(trial, [{"type": "object", "reason": "hearsay"}])
			equal(trial.judge, judge - 1, "a wrong one costs the judge's patience")


func test_starlite_trial_hiding() -> void:
	var trial := _filed(_ready_case("denny"))
	var kept := trial.must_disclose()
	ok(not kept.is_empty(), "there's something the defense must see")
	ok(trial.dispatch({"type": "disclose", "hidden": ["t_robbery"]}) != "", "only what's owed can be held back")
	var spoken: Array = kept.filter(func(id: String) -> bool: return trial.card(id).get("by", "") in trial.witnesses)
	if spoken.is_empty():
		return
	trial = _seated(trial, [], [spoken[0]])
	var trust := trial.trust
	_do(trial, [{"type": "call", "witness": trial.card(spoken[0])["by"], "by": "reyes"}])
	_finish_witness(trial)
	equal(trial.found_out, [spoken[0]], "it comes out when the person who said it is sworn")
	ok(trial.trust < trust and trial.heard(spoken[0]), "and it costs more than telling would have")


func test_starlite_trial_directed_verdict() -> void:
	var trial := _seated(_filed(_ready_case("dutton")))
	_do(trial, [{"type": "rest"}])
	equal([trial.stage, trial.outcome], ["over", "dismissed"], "no evidence, no case")
	trial = _seated(_filed(_ready_case("dutton")))
	_do(trial, [{"type": "call", "witness": "nora", "by": "reyes"}, _say("ask", "s_nora_robbery")])
	_finish_witness(trial)
	_do(trial, [{"type": "rest"}])
	equal(trial.outcome, "dismissed", "a robbery with nothing to tie him to it isn't enough")


func test_starlite_trial_closing() -> void:
	var trial := _against_dutton()
	while trial.stage == "defense":
		_do(trial, [{"type": "pass"}])
	equal(trial.stage, "closing", "the defense rests")
	ok(trial.boards[0]["pins"].all(func(pin: Dictionary) -> bool: return trial.heard(pin["card"])), "the board holds only what the jury heard")
	ok(trial.dispatch({"type": "pin", "card": "r_denny_evict", "to": "subject", "rel": "motive"}) != "" or trial.heard("r_denny_evict"), "nothing else can be argued")
	for pin: Dictionary in trial.boards[0]["pins"].duplicate():
		if not trial.boards[0]["pins"].has(pin):
			continue
		_do(trial, [{"type": "unpin", "card": pin["card"], "to": pin["to"]}])
	ok(trial.dispatch({"type": "close"}) != "", "an empty board isn't an argument")
	var saved := trial.to_save().duplicate(true)
	var honest: Trial = Trial.restore(saved)
	var facts: Array = trial._weigh("dutton", trial._counting())["pro"].values().slice(0, 4)
	for fact: Dictionary in facts:
		_do(trial, [{"type": "pin", "card": fact["cards"][0], "to": "subject", "rel": "accomplice"}])
		_do(honest, [{"type": "pin", "card": fact["cards"][0], "to": "subject", "rel": fact["rels"].keys()[0]}])
	_do(trial, [{"type": "close"}])
	_do(honest, [{"type": "close"}])
	ok(honest.strength() > trial.strength() and honest.trust > trial.trust, "a string the evidence doesn't bear out costs trust")


func test_starlite_trial_promises() -> void:
	var trial := _filed(_ready_case("dutton"))
	_seated(trial, trial.promisable().slice(0, 3))
	equal(trial.promises.size(), 3, "three promises")
	ok(_filed(_ready_case("dutton")).dispatch({"type": "open", "promises": []}) != "", "not before the jury is seated")


func test_starlite_trial_misread_dots() -> void:
	var trial := _seated(_filed(_ready_case("dutton"), ["reyes", "grant"]))
	var id: String = trial.jury[0]
	var truth := trial.dots_of_doubt(id)
	ok(truth > 1, "a juror starts with doubts")
	equal(trial.doubt_seen("reyes", id), mini(6, truth + 1), "one sees more than there is")
	equal(trial.doubt_seen("grant", id), truth - 1, "one sees less")
	equal(trial.doubt_seen("cole", id), truth, "one sees it as it is")


func test_starlite_trial_never_stuck_and_same_after_loading() -> void:
	var ends := {}
	for i in 6:
		var saved: Dictionary = Catalog.load_json("res://data/trial/starlite_ready.json")[i]
		for style: String in ["careful", "lazy", "bully", "random"]:
			var trial: Trial = Player.new(Trial.new(Investigation.restore(saved)), style).play()
			equal(trial.stage, "over", "%s, case %d reaches an end" % [style, i])
			ends[trial.outcome] = true
			var again: Trial = Trial.restore(Catalog.integers(JSON.parse_string(JSON.stringify(trial.to_save()))))
			ok(again != null and again.record() == trial.record(), "%s, case %d loads as it was" % [style, i])
	ok(ends.size() >= 4, "trials end in different ways: %s" % [ends.keys()])


func test_starlite_trial_new_jury_after_a_hung_one() -> void:
	for i in 6:
		for style: String in ["careful", "bluffer", "hide", "overclaim", "lazy"]:
			var trial: Trial = Player.new(Trial.new(Investigation.restore(Catalog.load_json("res://data/trial/starlite_ready.json")[i])), style).play()
			if trial.attempt == 2:
				ok(trial.outcome != "hung", "a second trial is the last")
				ok(trial.panel.size() == 10 and trial.jury.size() == 6, "with six new people")
				return
	ok(false, "no jury ever hung")


## Everything the player could be shown in the trial's data points at something that exists.
func test_starlite_trial_data() -> void:
	var trial := Trial.new(_ready_case("dutton"))
	var cards: Dictionary = trial.data["cards"]
	var bad := []
	var check := func(ids: Array) -> void:
		for id: String in ids:
			if not cards.has(id):
				bad.append(id)
	for part: String in trial.court["parts"]:
		check.call(trial.court["parts"][part])
	for id: String in trial.court["draws"]:
		check.call([id] + trial.court["draws"][id]["repair"])
	for who: String in trial.court["cross"]:
		for role: String in trial.court["cross"][who]:
			for attack: Dictionary in trial.court["cross"][who][role]:
				check.call(attack.get("repair", []) + attack.get("shakes", []) + attack.get("admits", []))
				ok(not attack.has("objection") or trial.rules["objections"].has(attack["objection"]), "a real objection")
	equal(bad, [], "no broken references")
	for info: Dictionary in trial.rules["jurors"]:
		ok(info.has("yes") and info.has("no") and info.has("asked"), "%s has reasons" % info["name"])
