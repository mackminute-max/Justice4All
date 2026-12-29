extends RefCounted
## Plays the courtroom by itself, to check the odds and to walk the screens.
## With "full" it plays the pretrial stages too. Without it, the office goes straight to court.
## "good" knows what answers what. "plain" plays the way a first-time player might: it asks what's ready and guesses at the rest. "random" does anything the rules allow.

const Trial := preload("res://src/prosecution/trial.gd")
const RngStream := preload("res://src/core/rng_stream.gd")

const PREPARING := ["place", "unplace", "order", "promise", "serve", "prepare", "ready_cross", "errand", "offer", "plead", "sit_in", "answer_motion"]

var trial: Trial
var skill: String
var dice: RngStream
var full := false
var deals := "never"  # never, fair or cheap: what kind of plea it offers


func _init(on: Trial, how: String, seed_: int, pretrial := false, offers := "never") -> void:
	full = pretrial
	deals = offers
	trial = on
	skill = how
	dice = RngStream.new(seed_, "player:" + how)


## Plays to the end. `after` is called after every step.
func play(after := Callable()) -> void:
	for step in 600:
		if trial.stage == "over":
			return
		var command := next()
		var error := trial.dispatch(command)
		if error != "" and skill == "random" and command["type"] in PREPARING:
			continue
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
		"handoff":
			return {"type": "team", "team": _two()}
		"charge":
			if not full:
				return {"type": "begin", "team": _two()}
			var can: Array = trial.rules["charges"].keys().filter(trial.pre.can_file)
			return {"type": "charge", "charge": pick(can) if skill == "random" else can[0]}
		"office": return _office()
		"hearing": return {"type": "hearing_done"}
		"selection": return _selection()
		"openings": return {"type": "openings_done"}
		"their_opening": return {"type": "their_opening_done"}
		"state": return _between()
		"stand": return _ours()
		"cross", "direct": return _objection()
		"repair": return {"type": "repair", "card": _repair()}
		"recess": return _recess()
		"chambers": return {"type": "leave_chambers"} if trial.chamber["ruling"] != "" else {"type": "answer", "card": _point_to()}
		"split": return _last_offer()
		"theirs": return _theirs()
		"rebuttal": return _rebuttal()
		"closing": return _closing()
		"closings": return {"type": "closings_done"}
		"deliberation": return {"type": "verdict"}
	return {"type": "finish"}


func _two() -> Array:
	var four: Array = trial.rules["prosecutors"].keys()
	var first: String = four.pop_at(dice.below(4))
	return [first, pick(four)]


## "good" asks whoever sounds hardest to convince, and sends home the ones who would never fill a gap.
func _selection() -> Dictionary:
	var picking: Trial.Selection = trial.selection
	var six: Array = picking.chairs.slice(0, picking.seats())
	if skill == "random":
		if picking.asks["state"] > 0 and dice.below(3) > 0:
			var ask := {"type": "ask_juror", "juror": pick(picking.chairs), "question": pick(trial.rules["selection"]["ask"].keys())}
			if picking.ask_problem(ask["juror"], ask["question"]) == "":
				return ask
		return {"type": "send_home", "juror": pick(picking.chairs)} if picking.strikes["state"] > 0 and dice.below(3) == 0 else {"type": "accept_jury"}
	if skill == "good":
		for id: String in six:
			if picking.asks["state"] > 0 and "gap" not in picking.answers.get(id, []):
				return {"type": "ask_juror", "juror": id, "question": "gap"}
		for id: String in six:
			if picking.strikes["state"] > 0 and "gap" in picking.answers.get(id, []) and picking.info(id)["gap"] == "against":
				return {"type": "send_home", "juror": id}
	return {"type": "accept_jury"}


func _point_to() -> String:
	if trial.heard.is_empty():
		return ""
	if skill == "good":
		for id: String in trial.heard:
			if trial._comes_close(trial.lacking, id):
				return id
	return pick(trial.heard.keys())


func _last_offer() -> Dictionary:
	var pre: Trial.Pretrial = trial.pre
	if not pre.agreed.is_empty():
		return {"type": "plead"}
	if deals == "never" or pre.talk_open() != "":
		return {"type": "drop"}
	if not pre.last_word.is_empty():
		return {"type": "offer"}.merged(pre.last_word)
	var kinds := pre.pleadable()
	for rec: String in ["low", "middle", "none"]:
		var offer := {"charge": kinds[0] if deals == "fair" else kinds[-1], "rec": rec}
		if not pre.talks.any(func(old: Dictionary) -> bool: return old["offer"] == offer):
			return {"type": "offer"}.merged(offer)
	return {"type": "drop"}


## Before the trial. "good" builds the story the office would, and prepares the witness and the cross-examination that matter most.
func _office() -> Dictionary:
	var pre: Trial.Pretrial = trial.pre
	if skill == "random" and dice.below(14) > 0:
		var command := _anything()
		if not command.is_empty():
			return command
	var target := _best_story()
	for piece: Dictionary in target if trial.order.size() < int(trial.rules["witnesses"]) or skill == "good" else []:
		if pre.usable(piece["card"]) and pre.who_brings(piece["card"]) == "" and (piece["witness"] in trial.order or trial.order.size() < int(trial.rules["witnesses"])) and piece["witness"] in pre.tellers(piece["card"]):
			return {"type": "place", "card": piece["card"], "part": trial.part_of(piece["card"]), "witness": piece["witness"]}
	for part: String in ["crime", "in", "why", "after", "away"]:
		if part not in trial.promises and trial.promises.size() < 3 and trial.plan[part].any(func(piece: Dictionary) -> bool: return piece["witness"] != ""):
			return {"type": "promise", "part": part}
	if not pre.served or not pre.waiting().is_empty():
		return {"type": "serve", "hold": []}
	for who: String in pre.to_depose():
		if not pre.deposed.has(who) and skill != "plain":
			return {"type": "sit_in", "witness": who}
	if pre.half_days() > 0:
		var open: Array = pre.motions.filter(func(motion: Dictionary) -> bool: return not motion["answered"])
		if not open.is_empty() and skill == "good":
			return {"type": "answer_motion", "motion": open[0]["id"]}
		for who: String in trial.order:
			var pieces: Array = trial.subjects(who).filter(func(id: String) -> bool: return id not in trial.court["basic_crime"] and not trial.kept_out.has(id) and trial.can_bring(who, id))
			if not trial.is_detective(who) and who != "lab" and not trial.ready.has(who) and not pieces.is_empty():
				return {"type": "prepare", "witness": who, "subjects": pieces.slice(0, 2)}
		if trial.defendant not in trial.ready_cross:
			return {"type": "ready_cross", "witness": trial.defendant}
	if deals != "never" and pre.talk_open() == "":
		var offer := _deal()
		if not offer.is_empty():
			return offer
	if not pre.agreed.is_empty():
		return {"type": "plead"}
	if not pre.motions.is_empty() and not pre.ruled:
		return {"type": "hearing"}
	return {"type": "go"}


## The support lists say what is worth showing, and who can show it.
func _best_story() -> Array:
	var found := []
	for id: String in trial.court["basic_crime"]:
		found.append({"card": id, "witness": trial.card(id)["by"], "value": 99})
	for entry: Dictionary in trial.data["support"][trial.defendant]:
		var id: String = entry["card"]
		if "exculpatory" in entry["rel"] or not trial.pre.usable(id):
			continue
		var tellers := trial.pre.tellers(id)
		if not tellers.is_empty():
			var who: String = trial.card(id).get("by", "") if trial.card(id).get("by", "") in tellers else "lab" if "lab" in tellers else tellers[0]
			found.append({"card": id, "witness": who, "value": int(entry.get("lab", entry.get("seen", 0)))})
	var worth := {}
	for piece: Dictionary in found:
		worth[piece["witness"]] = worth.get(piece["witness"], 0) + piece["value"]
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return worth[a["witness"]] > worth[b["witness"]] or worth[a["witness"]] == worth[b["witness"]] and (a["value"] > b["value"] or a["value"] == b["value"] and a["card"] < b["card"]))
	return found


func _deal() -> Dictionary:
	var pre: Trial.Pretrial = trial.pre
	if not pre.talks.is_empty() and not pre.talks[-1]["counter"].is_empty():
		return {"type": "offer"}.merged(pre.talks[-1]["counter"])
	var kinds := pre.pleadable()
	if deals == "cheap":
		kinds.reverse()
	for charge: String in kinds:
		for rec: String in ["low", "middle", "none"]:
			if not pre.talks.any(func(old: Dictionary) -> bool: return old["offer"] == {"charge": charge, "rec": rec}):
				return {"type": "offer", "charge": charge, "rec": rec}
	return {}


## Any one thing, whether or not the rules allow it.
func _anything() -> Dictionary:
	var pre: Trial.Pretrial = trial.pre
	var commands := [
		{"type": "place", "card": pick(trial.case_file), "part": pick(trial.rules["order"]), "witness": pick(trial.could_call() + [""])},
		{"type": "unplace", "card": pick(trial.case_file)},
		{"type": "order", "witness": pick(trial.could_call()), "to": dice.below(4) - 1},
		{"type": "promise", "part": pick(trial.rules["order"])},
		{"type": "serve", "hold": pre.waiting().filter(func(_id: String) -> bool: return dice.below(5) == 0)},
		{"type": "prepare", "witness": pick(trial.could_call()), "subjects": [pick(trial.case_file)]},
		{"type": "ready_cross", "witness": trial.defendant},
		{"type": "errand", "by": pick(trial.inv.setup["detectives"]), "see": pick(pre.can_see() + ["records"]), "card": pick(trial.case_file)},
		{"type": "offer", "charge": pick(pre.pleadable()), "rec": pick(["low", "middle", "none"])} if deals != "never" else {},
		{"type": "plead"} if deals != "never" else {},
		{"type": "sit_in", "witness": pick(pre.to_depose())} if not pre.to_depose().is_empty() else {},
		{"type": "answer_motion", "motion": pick(pre.motions)["id"]} if not pre.motions.is_empty() else {},
	]
	var one: Dictionary = pick(commands)
	return one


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
