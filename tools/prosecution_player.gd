extends RefCounted
## Plays the courtroom by itself, to check the odds and to walk the screens.
## "good" knows what answers what. "plain" plays the way a first-time player might: it asks what's ready and guesses at the rest. "random" does anything the rules allow.

const Trial := preload("res://src/prosecution/trial.gd")
const RngStream := preload("res://src/core/rng_stream.gd")

var trial: Trial
var skill: String
var dice: RngStream


func _init(on: Trial, how: String, seed_: int) -> void:
	trial = on
	skill = how
	dice = RngStream.new(seed_, "player:" + how)


## Plays to the end. `after` is called after every step.
func play(after := Callable()) -> void:
	for step in 400:
		if trial.stage == "over":
			return
		var command := next()
		var error := trial.dispatch(command)
		if error != "":
			push_error("%s refused %s in %s: %s" % [skill, command, trial.stage, error])
			return
		if after.is_valid():
			after.call(command)
	push_error("the trial never ended")


func pick(list_: Array) -> Variant:
	return list_[dice.below(list_.size())]


func next() -> Dictionary:
	match trial.stage:
		"office":
			var four: Array = trial.rules["prosecutors"].keys()
			var first: String = four.pop_at(dice.below(4))
			return {"type": "begin", "team": [first, pick(four)]}
		"openings": return {"type": "openings_done"}
		"state": return _between()
		"stand": return _ours()
		"cross", "direct": return _objection()
		"repair": return {"type": "repair", "card": _repair()}
		"recess": return _recess()
		"chambers": return {"type": "answer", "card": pick(trial.heard.keys()) if not trial.heard.is_empty() else ""}
		"theirs": return _theirs()
		"rebuttal": return _rebuttal()
		"closing": return _closing()
		"closings": return {"type": "closings_done"}
		"deliberation": return {"type": "verdict"}
	return {"type": "finish"}


func _between() -> Dictionary:
	var left: Array = trial.order.filter(func(id: String) -> bool: return id not in trial.called)
	if skill == "random":
		var pool: Array = trial.could_call().filter(func(id: String) -> bool: return id not in trial.called)
		if trial.can_call_more() and not pool.is_empty() and (trial.called.is_empty() or dice.below(5) > 0):
			return {"type": "call", "witness": pick(pool), "by": pick(trial.team)}
	elif trial.can_call_more() and not left.is_empty():
		return {"type": "call", "witness": left[0], "by": trial.team[0]}
	return {"type": "rest"}


func _said(verb: String, id: String, with := "") -> bool:
	return trial.asked.has("%s:%s:%s:%s" % [trial.witness, verb, id, with])


func _ours() -> Dictionary:
	if trial.say_problem("small", "") != "" or dice.below(12) == 0 and skill != "good":
		return {"type": "pass"}
	if skill == "random":
		return _any(["basic"] + trial.case_file) if dice.below(8) > 0 else {"type": "pass"}
	if not _said("ask", "basic"):
		return _say("ask", "basic")
	var who := trial.witness
	if trial.changed.has(who):
		var id: String = trial.changed[who]
		if skill == "good" or dice.below(2) == 0:
			return _say("confront", id, id)
	for id: String in trial.subjects(who):
		if not trial.can_bring(who, id) or trial.kept_out.has(id) or trial.changed.get(who, "") == id:
			continue
		if not trial.heard.has(id) and not _said("ask", id):
			return _say("ask", id)
		if trial.heard.has(id) and not trial.heard[id].get("pinned", false) and not _said("pin", id) and (skill == "plain" and dice.below(2) == 0 or skill == "good" and not trial.court["unsure"].has(id) and trial.nerves[who] > 4):
			return _say("pin", id)
	if skill == "good" and trial.nerves[who] > 4:
		for spot: Dictionary in trial.court["weak"].get("detective" if trial.is_detective(who) else who, []):
			for with: String in spot["with"]:
				if with in trial.case_file and not trial.kept_out.has(with) and not spot["blunts"].all(func(b: String) -> bool: return b in trial.blunted) and trial.defense.questions(who).any(func(q: Dictionary) -> bool: return q["id"] in spot["blunts"]):
					return _say("confront", "basic", with)
	return {"type": "pass"}


func _say(verb: String, subject: String, with := "") -> Dictionary:
	return {"type": "say", "verb": verb, "subject": subject, "with": with}


func _any(subjects: Array) -> Dictionary:
	var verb: String = pick(["ask", "ask", "pin", "confront", "small"])
	if verb == "small":
		return _say(verb, "")
	var with: String = pick(trial.case_file + trial.standing.keys()) if verb == "confront" else ""
	return _say(verb, pick(subjects), with)


func _objection() -> Dictionary:
	var ground: String = trial.pending().get("objection", "")
	var allowed: bool = trial.warnings < trial.rules["warnings"]
	if skill == "good" and ground != "" and allowed:
		return {"type": "object", "ground": ground}
	if allowed and dice.below(4) == 0:
		return {"type": "object", "ground": ground if ground != "" and skill == "plain" and dice.below(2) == 0 else pick(trial.rules["objections"].keys())}
	return {"type": "allow"}


func _repair() -> String:
	var good := []
	for ask: Dictionary in trial.landed:
		good.append_array(ask["repair"].filter(func(id: String) -> bool: return id in trial.case_file and not trial.kept_out.has(id)))
	if not good.is_empty() and (skill == "good" or skill == "plain" and dice.below(2) == 0):
		return good[0]
	var any: Array = trial.case_file.filter(func(id: String) -> bool: return not trial.kept_out.has(id))
	return "" if skill == "good" or dice.below(3) == 0 else pick(any)


func _recess() -> Dictionary:
	var left: Array = trial.order.filter(func(id: String) -> bool: return id not in trial.called)
	var what := dice.below(4) if skill != "good" else 1
	if what == 1:
		return {"type": "recess", "task": "cross", "witness": trial.defendant if skill == "good" and trial.defense.client_testifies() else pick(trial.expected())}
	if what == 2 and not left.is_empty():
		var can: Array = trial.case_file.filter(func(id: String) -> bool: return trial.can_bring(left[0], id) and not trial.kept_out.has(id))
		if not can.is_empty():
			return {"type": "recess", "task": "prepare", "witness": left[0], "subjects": can.slice(0, 2)}
	if what == 3:
		var leads: Array = trial.case_file.filter(func(id: String) -> bool: return trial.records_problem(id) == "")
		if not leads.is_empty():
			return {"type": "recess", "task": "records", "card": pick(leads)}
	return {"type": "recess", "task": "none"}


func _theirs() -> Dictionary:
	if trial.say_problem("small", "") != "" or skill != "good" and dice.below(10) == 0:
		return {"type": "pass"}
	if skill == "random":
		return _any(trial.claims_made) if dice.below(8) > 0 else {"type": "pass"}
	for id: String in trial.claims_made:
		if trial.broken.has(id):
			continue
		var info := trial.claim(id)
		var proof: Array = info["breaks"]["cards"].filter(_usable)
		if skill == "plain" and dice.below(2) == 0:
			var usable: Array = trial.case_file.filter(func(c: String) -> bool: return _usable(c) and not _said("confront", id, c))
			if not usable.is_empty():
				return _say("confront", id, pick(proof) if not proof.is_empty() and dice.below(2) == 0 else pick(usable))
		if not proof.is_empty() and trial.outs[id] > 0:
			if not trial.guard_down and trial.witness not in trial.ready_cross and not _said("small", "") and skill == "good" and trial.outs[id] > 1:
				return _say("small", "")
			return _say("pin", id)
		var ready: Array = proof.filter(func(c: String) -> bool: return not _said("confront", id, c))
		if not ready.is_empty():
			return _say("confront", id, ready[0])
		var counter: Array = info["counter"].filter(func(c: String) -> bool: return _usable(c) and not _said("confront", id, c))
		if not counter.is_empty() and not trial.standing[id].get("answered", false):
			return _say("confront", id, counter[0])
	return {"type": "pass"}


func _usable(id: String) -> bool:
	if trial.is_claim(id):
		return trial.standing.has(id)
	return id in trial.case_file and not trial.kept_out.has(id) and (trial.heard.has(id) or trial.card(id)["kind"] == "record" or trial.card(id).get("by", "") == trial.witness)


func _rebuttal() -> Dictionary:
	if skill == "good" or dice.below(2) == 0:
		for list_: String in ["breaks", "counter"]:
			for id: String in trial.rebuttal_claims():
				if trial.standing[id].get("answered", false) and list_ == "counter":
					continue
				var proof: Array = trial.claim(id)["breaks"]["cards"] if list_ == "breaks" else trial.claim(id)["counter"]
				for with: String in proof:
					if trial.is_claim(with) or with not in trial.case_file or trial.kept_out.has(with):
						continue
					for who: String in trial.could_call():
						if trial.can_bring(who, with):
							return {"type": "rebut", "claim": id, "card": with, "witness": who}
	return {"type": "no_rebuttal"}


func _closing() -> Dictionary:
	if trial.arguments.size() < 3:
		var free := func(side: String, part: String) -> bool: return not trial.arguments.any(func(old: Dictionary) -> bool: return old["side"] == side and old["part"] == part)
		var parts: Array = trial.rules["order"].filter(func(part: String) -> bool: return free.call("ours", part))
		if skill == "random":
			return {"type": "argue", "side": "ours", "part": pick(parts), "card": pick(trial.heard.keys())} if not trial.heard.is_empty() else {"type": "argue", "side": "theirs", "part": pick(trial.rules["order"].filter(func(part: String) -> bool: return free.call("theirs", part))), "card": ""}
		for id: String in trial.minds.strongest(true):
			if not trial.heard.has(id):
				continue
			var part := trial.part_of(id)
			if skill == "plain" and dice.below(4) == 0:
				part = pick(parts)
			if part in parts:
				return {"type": "argue", "side": "ours", "part": part, "card": id}
		if trial.arguments.is_empty():
			var side := "ours" if not trial.heard.is_empty() else "theirs"
			return {"type": "argue", "side": side, "part": "crime", "card": trial.heard.keys()[0] if side == "ours" else ""}
	return {"type": "close"}
