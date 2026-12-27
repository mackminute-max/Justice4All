extends RefCounted
## Plays a trial by itself, for the tests and the trial report. Like the investigation's player, it knows what the evidence is worth
## and which proof breaks which story, but not who did it, so it does better than a person would.
## Styles: careful, lazy (no preparation, everything asked, no objections), bully, bluffer, overclaim, hide, random.

const Trial := preload("res://src/trial/trial.gd")
const RngStream := preload("res://src/core/rng_stream.gd")

var game: Trial
var style: String
var _dice: RngStream


func _init(new_game: Trial, new_style: String) -> void:
	game = new_game
	style = new_style
	_dice = RngStream.new(int(game.inv.setup["seed"]), "trial:" + style)


func _do(command: Dictionary) -> bool:
	return game.dispatch(command) == ""


func play() -> Trial:
	if style == "random":
		return _random()
	_do({"type": "charge", "charge": "armed", "prosecutors": ["grant", "cole"] if style == "bully" else ["reyes", "cole"]})
	_prepare()
	_do({"type": "trial"})
	for step in 3:
		if game.stage == "over":
			break
		_try()
		_do({"type": "verdict"})
		if game.stage == "hung":
			_do({"type": "retry"})
	return game


func _prepare() -> void:
	if style != "lazy":
		for motion: Dictionary in game.motions:
			_do({"type": "answer", "motion": motion["id"]})
		for id: String in game.unlisted():
			if _worth_of(id) >= 3:
				_do({"type": "list", "witness": id})
		for id: String in ["s_dutton_lodge", "dutton", "s_denny_address"]:
			if id in game.case_file:
				_do({"type": "records", "card": id, "favor": game.favors > 0})
		for id: String in game.witnesses + game.inv.setup["detectives"]:
			_do({"type": "prepare", "witness": id})
	_do({"type": "disclose", "hidden": game.must_disclose() if style == "hide" else []})


## What the things this person can swear to are worth.
func _worth_of(id: String) -> int:
	var total := 0
	for entry: Dictionary in game.data["support"][game.defendant]:
		if "exculpatory" not in entry["rel"] and entry["card"] in game.case_file and entry["card"] not in game.out and _swears(id, entry["card"]):
			total += entry.get("lab", entry.get("seen", 0))
	return total


func _swears(id: String, card: String) -> bool:
	var info := game.card(card)
	if info["kind"] == "statement":
		return info["by"] == id and card not in game.inv.people.get(id, {}).get("broken", []) or game.is_detective(id) and info["by"] == game.defendant
	return id == "lab" and game.is_item(card) or game.is_detective(id) and not game.is_item(card)


func _try() -> void:
	for id: String in game.panel.slice(0, game.rules["interviews"]):
		_do({"type": "interview", "juror": id})
	if style != "lazy" and "dwight" in game.panel:
		_do({"type": "strike", "juror": "dwight"})
	_do({"type": "seat"})
	var promises := game.promisable()
	_do({"type": "open", "promises": promises.filter(func(rel: String) -> bool: return rel in ["scene", "motive", "knowledge"]).slice(0, 3)})
	var order := game.could_call()
	order.sort_custom(func(a: String, b: String) -> bool: return _worth_of(a) > _worth_of(b))
	if "nora" in order:
		order.erase("nora")
		order.push_front("nora")
	for id: String in order:
		if game.stage != "state" or game.is_detective(id) and game.called.any(game.is_detective):
			continue
		if _do({"type": "call", "witness": id, "by": game.prosecutors[0]}):
			_examine(id)
	_do({"type": "rest"})
	_do({"type": "go_on"})
	for step in 5:
		if game.stage == "defense":
			_cross()
			_do({"type": "pass"})
	_argue()


func _say(verb: String, card: String, statement := "") -> bool:
	return _do({"type": "say", "verb": verb, "card": card, "statement": statement})


func _examine(id: String) -> void:
	if style == "bully":
		_say("intimidate", "t_robbery")
	if style == "bluffer":
		_say("bluff", "t_robbery")
	if id == "nora":
		_say("ask", "s_nora_robbery")
	for entry: Dictionary in game.data["support"][game.defendant] + [{"card": "s_dutton_lodge", "rel": [], "seen": 1}, {"card": "s_dutton_boots", "rel": [], "seen": 1}, {"card": "s_dutton_clip", "rel": [], "seen": 1}]:
		var card: String = entry["card"]
		if card in game.case_file and game.admitted.get(card, "") != "lab" and "exculpatory" not in entry["rel"] and _swears(id, card) and entry.get("lab", entry.get("seen", 0)) > 0:
			_say("ask", card)
	if style == "lazy":
		for card: String in game.topics().filter(func(c: String) -> bool: return game.card(c)["kind"] == "topic"):
			_say("ask", card)
	_do({"type": "pass"})
	while game.stage == "cross":
		var reason: String = game.attacks[0].get("objection", "")
		if reason != "" and style != "lazy" and _do({"type": "object", "reason": reason}):
			continue
		_do({"type": "allow"})
	if game.stage == "redirect":
		var pick := ""
		for attack: Dictionary in game.landed:
			for card: String in attack["repair"]:
				if game.usable(card):
					pick = card
		_do({"type": "repair", "card": pick if style != "lazy" else ""})


func _cross() -> void:
	if style == "bully":
		_say("intimidate", "t_robbery")
	if style == "bluffer":
		_say("bluff", "t_night")
	var breaks: Dictionary = game.data["people"].get(game.witness, {}).get("breaks", game.court["breaks"].get(game.witness, {}))
	for statement: String in game.claims.duplicate():
		for card: String in breaks.get(statement, {}).get("cards", []):
			if game.usable(card) and game.confront_ready(card) and not game.taken_back.has(statement):
				if style != "lazy":
					_say("pin", statement)
				_say("confront", card, statement)


## The heaviest things the jury has heard, one for each fact.
func _argue() -> void:
	var pins: Array = game.boards[0]["pins"].duplicate()
	for pin: Dictionary in pins:
		_do({"type": "unpin", "card": pin["card"], "to": pin["to"]})
	var weighed := game._weigh(game.defendant, game._counting())
	var facts: Array = weighed["pro"].values()
	facts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["value"] > b["value"])
	for fact: Dictionary in facts.slice(0, 6):
		_do({"type": "pin", "card": fact["cards"][0], "to": "subject", "rel": "accomplice" if style == "overclaim" else fact["rels"].keys()[0]})
	for fact: Dictionary in weighed["con"].values():
		_do({"type": "pin", "card": fact["cards"][0], "to": "subject", "rel": "exculpatory"})
	if game.boards[0]["pins"].is_empty() and not game.admitted.is_empty():
		_do({"type": "pin", "card": game.admitted.keys()[0], "to": "subject", "rel": "history"})
	_do({"type": "close"})


# --- Anything goes ---


func _random() -> Trial:
	for step in 3000:
		if game.stage == "over":
			return game
		var options := anything()
		_do(options[_dice.below(options.size())])
	return game


func _pick(from: Array) -> Variant:
	return from[_dice.below(from.size())]


func anything() -> Array:
	var card: String = _pick(game.case_file)
	match game.stage:
		"charge": return [{"type": "charge", "charge": _pick(["armed", "robbery", "theft"]), "prosecutors": _pick([["reyes", "grant"], ["cole", "blake"], ["grant", "blake"]])}]
		"prep":
			var kept := game.must_disclose()
			return [{"type": "prepare", "witness": _pick(game.could_call())}, {"type": "records", "card": card}, {"type": "disclose", "hidden": [_pick(kept)] if not kept.is_empty() and _dice.below(2) == 0 else []},
				{"type": "offer", "charge": "theft"}, {"type": "trial"}] + game.unlisted().map(func(id: String) -> Dictionary: return {"type": "list", "witness": id}) + game.motions.map(func(m: Dictionary) -> Dictionary: return {"type": "answer", "motion": m["id"]})
		"jury": return [{"type": "interview", "juror": _pick(game.panel)}, {"type": "strike", "juror": _pick(game.panel)}, {"type": "seat"}]
		"opening": return [{"type": "open", "promises": game.promisable().slice(0, _dice.below(4))}]
		"state": return [{"type": "call", "witness": _pick(game.could_call()), "by": _pick(game.prosecutors)}, {"type": "call", "witness": _pick(game.could_call()), "by": _pick(game.prosecutors)}, {"type": "ability", "by": _pick(game.prosecutors), "card": card, "juror": _pick(game.jury)}] + ([{"type": "rest"}] if game.called.size() > 2 else [])
		"stand", "defense":
			var stories := game.standing(game.witness)
			var verb: String = _pick(Trial.VERBS)
			return [{"type": "say", "verb": verb, "card": card, "statement": _pick(stories) if verb == "confront" and not stories.is_empty() else ""}, {"type": "say", "verb": "ask", "card": card}, {"type": "say", "verb": "ask", "card": card}, {"type": "ability", "by": _pick(game.prosecutors), "juror": _pick(game.jury)}] + ([{"type": "pass"}] if _dice.below(4) == 0 else [])
		"cross": return [{"type": "object", "reason": _pick(["hearsay", "argumentative", "relevance"])}, {"type": "allow"}]
		"redirect": return [{"type": "repair", "card": _pick([card, ""])}]
		"ruling": return [{"type": "go_on"}]
		"closing":
			var ends: Array = ["subject"] + game.boards[0]["pins"].map(func(pin: Dictionary) -> String: return pin["card"])
			var to: String = _pick(ends)
			return [{"type": "pin", "card": _pick(game.admitted.keys()), "to": to, "rel": _pick(game.relations_to(to))}, {"type": "pin", "card": _pick(game.admitted.keys()), "to": "subject", "rel": _pick(game.relations_to("subject"))}, {"type": "unpin", "card": card, "to": "subject"}] + ([{"type": "close"}] if _dice.below(3) == 0 else [])
		"verdict": return [{"type": "verdict"}]
	return [{"type": "retry"}, {"type": "drop"}]
