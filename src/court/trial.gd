extends RefCounted
## Courtroom state machine shared by the game and the simulator.
## Ask side_to_act() and legal_plays(), then submit one of them with play().
## The case data given to a trial says nothing about who is really guilty.

const Contest := preload("res://src/core/contest.gd")
const RngStream := preload("res://src/core/rng_stream.gd")
const Verdict := preload("res://src/court/verdict.gd")

const STATE := "state"
const DEFENSE := "defense"

var rules: Dictionary
var issues: Array
var phase := "pretrial"
var sources := {}  # source id -> source, plus side and courtroom status
var claims := {}  # claim id -> claim, plus source, side and courtroom status
var attorneys := {}  # side -> attorney id -> ratings
var uses := {}  # side -> attorney id -> assignments left
var scene := {}
var openings := {}  # side -> {issue, spent}
var persuasion := {}
var verdict := {}
var log: Array[Dictionary] = []

var _rng: RngStream
var _mode: Dictionary
var _turn := STATE
var _passed := {}
var _pending := {}  # the examination waiting on an objection or an answer
var _calls_left := {}
var _routes_tried := {}
var _hidden_sources := {}  # defense sources not located yet
var _closing_step := 0
var _defense_closing_issue := ""


func _init(case_data: Dictionary, court_rules: Dictionary, state_team: Dictionary,
		defense_team: Dictionary, mode: String, run_seed: int) -> void:
	rules = court_rules
	issues = case_data["issues"]
	attorneys = {STATE: state_team, DEFENSE: defense_team}
	_mode = rules["modes"][mode]
	_rng = RngStream.new(run_seed, "court.v1")
	for source: Dictionary in case_data["state_sources"]:
		_register(source, STATE)
	for source: Dictionary in case_data["defense_sources"]:
		_hidden_sources[source["id"]] = source
		_routes_tried[source["id"]] = 0
	_calls_left = {STATE: rules["state_calls"], DEFENSE: rules["defense_calls"]}
	_refresh_uses(rules["state_preparation_per_attorney"], _mode["defense_preparation"])


func is_over() -> bool:
	return phase == "verdict"


func side_to_act() -> String:
	return "" if is_over() else _turn


## Every play the acting side may make now. Always holds at least one play until the verdict.
func legal_plays() -> Array[Dictionary]:
	var plays: Array[Dictionary] = []
	match phase:
		"pretrial":
			plays = _pretrial_plays()
		"openings":
			for issue: String in issues:
				plays.append({"type": "frame", "issue": issue})
		"call":
			plays = _call_plays()
		"direct":
			plays = _with_attorneys(_ask_targets(), "ask")
		"cross":
			plays = _with_attorneys(_test_targets(), "test")
		"redirect":
			plays = _with_attorneys(_clarify_targets(), "clarify")
		"recross":
			plays = _with_attorneys([scene["reopened"]], "retest")
		"objection":
			plays = _with_attorneys([_pending["claim"]], "object")
		"answer":
			plays = _with_attorneys([_pending["claim"]], "answer")
		"closing":
			plays = _closing_plays()
	if phase != "openings" and not is_over():
		plays.append({"type": "pass"})
	return plays


## Applies one legal play. An illegal play returns false, rolls nothing and changes nothing.
func play(action: Dictionary) -> bool:
	if is_over() or action not in legal_plays():
		return false
	match action["type"]:
		"pass": _pass()
		"prepare", "authenticate", "challenge", "investigate": _prepare(action)
		"frame": _frame(action["issue"])
		"call": _open_scene(action["source"])
		"ask": _ask(action)
		"object": _object(action)
		"answer": _answer(action)
		"test", "retest": _test(action)
		"clarify": _clarify(action)
		"argue": _argue(action)
	return true


func score(issue: String) -> Dictionary:
	return Verdict.score_issue(claims.values(), issue, rules, persuasion.get(issue, 0))


## Chance that a play achieves anything: a point established, a point taken, or an argument won.
func chance(action: Dictionary) -> float:
	match action["type"]:
		"ask":
			if sources[claims[action["claim"]]["source"]]["finding"] == "strong" and rules["strong_finding_floor"] > 0:
				return 1.0
			return Contest.chance_at_least(advantage(action), rules["weight_one_margin"])
		"test":
			return Contest.chance_at_least(advantage(action), test_margin(action["claim"]))
		"retest", "clarify":
			return Contest.chance_at_least(advantage(action), 1)
		"argue":
			return Contest.chance_at_least(_rating(_turn, action["attorney"], "argument")
					- _best_rating(_other(_turn), "argument") + _difficulty_for(_turn), 1)
	return 1.0


## Net roll advantage of an ask, test, retest or clarify, before the dice. Policies and the UI use it.
func advantage(action: Dictionary) -> int:
	var claim: Dictionary = claims[action["claim"]]
	var source: Dictionary = sources[claim["source"]]
	var rating := _rating(_turn, action["attorney"], _skill_for(action["type"], source))
	var bonus := 0
	var target: int = source["base"]
	match action["type"]:
		"ask":
			bonus = _ask_bonus(claim, source)
		"test", "retest":
			target = claim["defended_by"]
			if action["type"] == "test":
				bonus = _test_bonus(claim, source)
	return rating + Contest.capped(bonus) - target + _difficulty_for(_turn)


# --- Pretrial and openings ---


func _pretrial_plays() -> Array[Dictionary]:
	var plays: Array[Dictionary] = []
	for attorney in _available(_turn):
		for source: Dictionary in sources.values():
			var flagged: bool = source.has("objection_ground") and not source["cleared"]
			if source["side"] == _turn:
				if source["kind"] == "witness" and not source["prepared"]:
					plays.append({"type": "prepare", "source": source["id"], "attorney": attorney})
				if flagged and source.get("custodian", false):
					plays.append({"type": "authenticate", "source": source["id"], "attorney": attorney})
			elif flagged and not source["challenged"] and not source["excluded"]:
				plays.append({"type": "challenge", "source": source["id"], "attorney": attorney})
		if _turn == DEFENSE:
			for id: String in _hidden_sources:
				if _routes_tried[id] < _hidden_sources[id].get("routes", 1):
					plays.append({"type": "investigate", "source": id, "attorney": attorney})
	return plays


func _prepare(action: Dictionary) -> void:
	_spend(action["attorney"])
	var id: String = action["source"]
	match action["type"]:
		"prepare":
			sources[id]["prepared"] = true
			if rules["preparation_answers_weakness"]:
				_answer_weakness(sources[id])
			_record(action)
		"authenticate":
			sources[id]["cleared"] = true
			_record(action)
		"challenge":
			var source: Dictionary = sources[id]
			source["challenged"] = true
			var margin := _opposed(_rating(_turn, action["attorney"], "evidence"),
					_best_rating(_other(_turn), "evidence"))
			_record(action, margin)
			if margin > 0:
				source["excluded"] = true
			elif margin == 0:
				source["limit"] = 1
				source["cleared"] = true
			else:
				source["cleared"] = true
		"investigate":
			_routes_tried[id] += 1
			var source: Dictionary = _hidden_sources[id]
			var margin := _opposed(_rating(DEFENSE, action["attorney"], "preparation"),
					source.get("locate_base", source["base"]))
			_record(action, margin)
			if margin > 0:
				_hidden_sources.erase(id)
				_register(source, DEFENSE)
	if not _passed.get(_other(_turn), false):
		_turn = _other(_turn)
	_settle_pretrial()


## Preparation can steady a nervous witness. It cannot change what the witness saw.
func _answer_weakness(source: Dictionary) -> void:
	for weakness: Dictionary in source["weaknesses"]:
		if weakness["preparable"]:
			source["weaknesses"].erase(weakness)
			return


func _settle_pretrial() -> void:
	# A side stops when it passes or has nothing left to do.
	for attempt in 2:
		if not _passed.get(_turn, false) and not _pretrial_plays().is_empty():
			return
		_passed[_turn] = true
		_turn = _other(_turn)
	phase = "openings"
	_turn = STATE


func _frame(issue: String) -> void:
	openings[_turn] = {"issue": issue, "spent": false}
	_record({"type": "frame", "issue": issue})
	if _turn == STATE:
		_turn = DEFENSE
	else:
		_begin_calls(STATE)


# --- Witness scenes ---


func _begin_calls(side: String) -> void:
	phase = "call"
	scene = {"caller": side, "rebuttal": false}
	_turn = side
	if _call_plays().is_empty():
		_pass()


func _call_plays() -> Array[Dictionary]:
	var plays: Array[Dictionary] = []
	if _calls_left[_turn] <= 0:
		return plays
	for source: Dictionary in sources.values():
		if source["side"] == _turn and not source["called"] and not source["excluded"] and _has_unasked(source):
			plays.append({"type": "call", "source": source["id"]})
	return plays


func _open_scene(id: String) -> void:
	var source: Dictionary = sources[id]
	source["called"] = true
	_calls_left[_turn] -= 1
	_record({"type": "call", "source": id})
	var standalone: bool = source["kind"] == "exhibit"
	scene = {
		"caller": _turn, "rebuttal": scene["rebuttal"], "witness": id, "standalone": standalone,
		"direct_left": 1 if standalone else int(rules["direct_plays"]),
		"cross_left": 1 if standalone else int(rules["cross_plays"]),
		"exhibit_offered": false, "objected": {}, "answered": {}, "raised": [], "reopened": "",
	}
	_refresh_uses(rules["uses_per_attorney"], rules["defense_uses"])
	phase = "direct"
	_settle_scene()


func _ask_targets() -> Array:
	var targets := []
	if scene["direct_left"] <= 0:
		return targets
	for claim: Dictionary in claims.values():
		var source: Dictionary = sources[claim["source"]]
		if claim["side"] != scene["caller"] or source["excluded"]:
			continue
		if claim["asked"] and not _can_follow_up(claim):
			continue
		var in_witness: bool = source["id"] == scene["witness"]
		var offered: bool = source["kind"] == "exhibit" and not scene["standalone"] and not scene["exhibit_offered"]
		if in_witness or offered or claim["asked"]:
			targets.append(claim["id"])
	return targets


## A question that established nothing may be put once more, in the same scene, by the other attorney.
func _can_follow_up(claim: Dictionary) -> bool:
	return rules["follow_up_questions"] and claim["id"] in scene["raised"] \
			and claim["weight"] == 0 and not claim["followed_up"]


func _test_targets() -> Array:
	var targets := []
	if scene["cross_left"] <= 0:
		return targets
	for id: String in scene["raised"]:
		var claim: Dictionary = claims[id]
		var limit := maxi(rules["tests_per_claim"], sources[claim["source"]]["weaknesses"].size())
		if claim["weight"] > 0 and claim["tests"] < limit:
			targets.append(id)
	return targets


func _clarify_targets() -> Array:
	return scene["raised"].filter(func(id: String) -> bool: return claims[id]["lost"] > 0)


func _ask(action: Dictionary) -> void:
	_spend(action["attorney"])
	var claim: Dictionary = claims[action["claim"]]
	var source: Dictionary = sources[claim["source"]]
	claim["followed_up"] = claim["asked"]
	claim["asked"] = true
	claim["asked_by"] = action["attorney"]
	scene["direct_left"] -= 1
	if source["kind"] == "exhibit":
		scene["exhibit_offered"] = true
	_pending = action
	var flagged: bool = source.has("objection_ground") and not source["cleared"]
	var opponent := _other(_turn)
	if flagged and not scene["objected"].has(opponent) and not _available(opponent).is_empty():
		phase = "objection"
		_turn = opponent
	else:
		_resolve_ask(false)


func _object(action: Dictionary) -> void:
	_spend(action["attorney"])
	scene["objected"][_turn] = true
	_pending["objector"] = action["attorney"]
	_record(action)
	_turn = _other(_turn)
	phase = "answer"
	if scene["answered"].has(_turn) or _available(_turn).is_empty():
		_cancel_ask()


func _answer(action: Dictionary) -> void:
	_spend(action["attorney"])
	scene["answered"][_turn] = true
	var source: Dictionary = sources[claims[_pending["claim"]]["source"]]
	var skill := "evidence" if source["objection_ground"] == "foundation" else "argument"
	var margin := _opposed(_rating(_turn, action["attorney"], skill),
			_rating(_other(_turn), _pending["objector"], skill))
	_record(action, margin)
	if margin < 0:
		_cancel_ask()
	else:
		_resolve_ask(margin == 0)


func _cancel_ask() -> void:
	_record({"type": "excluded", "claim": _pending["claim"]})
	_pending = {}
	phase = "direct"
	_turn = scene["caller"]
	_settle_scene()


func _resolve_ask(narrowed: bool) -> void:
	phase = "direct"
	_turn = scene["caller"]
	var claim: Dictionary = claims[_pending["claim"]]
	var source: Dictionary = sources[claim["source"]]
	var margin := _roll_margin(advantage(_pending))
	if _opening_applies(claim):
		openings[_turn]["spent"] = true
	source["prepared"] = false
	var weight := 2 if margin >= 3 else (1 if margin >= rules["weight_one_margin"] else 0)
	if source["finding"] == "strong":
		weight = maxi(weight, rules["strong_finding_floor"])
	weight = mini(weight, ask_cap(claim["id"]))
	if narrowed:
		weight = mini(weight, 1)
	claim["weight"] = weight
	claim["original"] = weight
	claim["defended_by"] = _rating(_turn, _pending["attorney"], _skill_for("ask", source))
	if claim["id"] not in scene["raised"]:
		scene["raised"].append(claim["id"])
	_record(_pending, margin)
	log.back()["weight"] = weight
	_pending = {}
	_settle_scene()


func _test(action: Dictionary) -> void:
	_spend(action["attorney"])
	var claim: Dictionary = claims[action["claim"]]
	var margin := _roll_margin(advantage(action))
	var breaking := test_margin(claim["id"])
	if action["type"] == "test":
		claim["tests"] += 1
		scene["cross_left"] -= 1
	var loss := mini(claim["weight"], 2 if margin >= breaking + 2 else (1 if margin >= breaking else 0))
	claim["weight"] -= loss
	claim["lost"] += loss
	_record(action, margin)
	log.back()["loss"] = loss
	if action["type"] == "retest":
		_close_scene()
	else:
		_settle_scene()


func _clarify(action: Dictionary) -> void:
	_spend(action["attorney"])
	var claim: Dictionary = claims[action["claim"]]
	var margin := _roll_margin(advantage(action))
	_record(action, margin)
	if margin <= 0:
		_close_scene()
		return
	claim["weight"] += 1
	claim["lost"] -= 1
	scene["reopened"] = claim["id"]
	phase = "recross"
	_turn = _other(scene["caller"])
	if _available(_turn).is_empty():
		_close_scene()


## Skips segments in which the acting side has nothing to do.
func _settle_scene() -> void:
	if phase == "direct" and _with_attorneys(_ask_targets(), "ask").is_empty():
		phase = "cross"
		_turn = _other(scene["caller"])
	if phase == "cross" and (_test_targets().is_empty() or _available(_turn).is_empty()):
		_end_cross()


func _end_cross() -> void:
	phase = "redirect"
	_turn = scene["caller"]
	if scene["standalone"] or _clarify_targets().is_empty() or _available(_turn).is_empty():
		_close_scene()


func _close_scene() -> void:
	var caller: String = scene["caller"]
	if scene["rebuttal"]:
		_begin_closings()
		return
	phase = "call"
	_turn = caller
	if _call_plays().is_empty():
		_pass()


func _begin_rebuttal() -> void:
	var answered := claims.values().any(func(claim: Dictionary) -> bool:
		return claim["side"] == DEFENSE and claim["weight"] > 0)
	_calls_left[STATE] = 1 if answered else 0
	scene = {"caller": STATE, "rebuttal": true}
	phase = "call"
	_turn = STATE
	if _call_plays().is_empty():
		_begin_closings()


# --- Closings and verdict ---


func _begin_closings() -> void:
	phase = "closing"
	_closing_step = 0
	_settle_closing()


func _closing_plays() -> Array[Dictionary]:
	var plays: Array[Dictionary] = []
	var targets := []
	if rules["closing_persuasion"]:
		match _closing_step:
			0:  # The state ties together two sources that already agree.
				targets = issues.filter(func(issue: String) -> bool:
					return score(issue)["positive_origins"] >= rules["origins_needed"])
			1:  # The defense presses testimony that was damaged and never repaired, or contradicted.
				targets = issues.filter(_has_open_doubt)
			2:  # The state answers the point the defense just won.
				if _defense_closing_issue != "":
					targets = [_defense_closing_issue]
	for issue: String in targets:
		for attorney: String in attorneys[_turn]:
			plays.append({"type": "argue", "issue": issue, "attorney": attorney})
	return plays


func _argue(action: Dictionary) -> void:
	var margin := _opposed(_rating(_turn, action["attorney"], "argument"),
			_best_rating(_other(_turn), "argument"))
	_record(action, margin)
	if margin > 0:
		for issue in argued_issues(action["issue"]):
			persuasion[issue] = persuasion.get(issue, 0) + (-1 if _closing_step == 1 else 1)
		if _closing_step == 1:
			_defense_closing_issue = action["issue"]
	_closing_step += 1
	_settle_closing()


func _settle_closing() -> void:
	while _closing_step < 3:
		_turn = DEFENSE if _closing_step == 1 else STATE
		if not _closing_plays().is_empty():
			return
		_closing_step += 1
	phase = "verdict"
	verdict = Verdict.evaluate(claims.values(), issues, rules, persuasion)


## Issues resting on the same claims stand or fall together in a closing argument.
func argued_issues(issue: String) -> Array[String]:
	var basis := _claims_on(issue)
	var linked: Array[String] = []
	for other: String in issues:
		if _claims_on(other) == basis:
			linked.append(other)
	return linked


func _claims_on(issue: String) -> Array:
	return claims.keys().filter(func(id: String) -> bool:
		return issue in claims[id]["issues"] and claims[id]["asked"])


func _has_open_doubt(issue: String) -> bool:
	return claims.values().any(func(claim: Dictionary) -> bool:
		if issue not in claim["issues"]:
			return false
		var damaged: bool = claim["side"] == STATE and claim["lost"] > 0
		var contradicted: bool = claim["polarity"] < 0 and claim["weight"] > 0
		return damaged or contradicted)


# --- Shared helpers ---


func _pass() -> void:
	match phase:
		"pretrial":
			_passed[_turn] = true
			_settle_pretrial()
		"call":
			if scene["rebuttal"]:
				_begin_closings()
			elif scene["caller"] == STATE:
				_begin_calls(DEFENSE)
			else:
				_begin_rebuttal()
		"direct":
			phase = "cross"
			_turn = _other(scene["caller"])
			_settle_scene()
		"cross":
			_end_cross()
		"redirect", "recross":
			_close_scene()
		"objection":
			_resolve_ask(false)
		"answer":
			_cancel_ask()
		"closing":
			_closing_step += 1
			_settle_closing()


func _register(source: Dictionary, side: String) -> void:
	var entry := source.duplicate(true)
	entry.merge({"side": side, "prepared": false, "cleared": false, "challenged": false,
			"excluded": false, "called": false, "limit": 2})
	sources[entry["id"]] = entry
	for claim: Dictionary in entry["claims"]:
		claim.merge({"source": entry["id"], "origin": entry["origin"], "side": side, "asked": false,
				"asked_by": "", "followed_up": false,
				"weight": 0, "original": 0, "lost": 0, "tests": 0, "defended_by": 0})
		claims[claim["id"]] = claim


## The margin a test needs before it takes anything away. Strongly investigated evidence is
## harder to shake once the opponent has no recorded weakness left to use against it.
func test_margin(claim_id: String) -> int:
	var claim: Dictionary = claims[claim_id]
	var source: Dictionary = sources[claim["source"]]
	var clean: bool = claim["tests"] >= source["weaknesses"].size()
	return rules["clean_break_margin"] if clean and source["finding"] == "strong" else 1


## The most weight this claim could be given if asked now.
func ask_cap(claim_id: String) -> int:
	var claim: Dictionary = claims[claim_id]
	var source: Dictionary = sources[claim["source"]]
	var finding_cap := 1 if source["finding"] == "uncertain" else 2
	return mini(finding_cap, mini(claim["cap"], source["limit"]))


func _has_unasked(source: Dictionary) -> bool:
	return source["claims"].any(func(claim: Dictionary) -> bool: return not claims[claim["id"]]["asked"])


func _skill_for(type: String, source: Dictionary) -> String:
	if source["kind"] == "exhibit":
		return "evidence"
	return "cross" if type in ["test", "retest"] else "direct"


func _opening_applies(claim: Dictionary) -> bool:
	return openings.has(_turn) and not openings[_turn]["spent"] and openings[_turn]["issue"] in claim["issues"]


func _ask_bonus(claim: Dictionary, source: Dictionary) -> int:
	return int(source["prepared"]) + int(_opening_applies(claim))


func _test_bonus(claim: Dictionary, source: Dictionary) -> int:
	# Each recorded weakness helps one test. After that the claim is clean.
	if claim["tests"] < source["weaknesses"].size():
		return rules["weakness_bonus"]
	return rules["clean_claim_test_penalty"]


func _rating(side: String, attorney: String, skill: String) -> int:
	return attorneys[side][attorney][skill]


func _best_rating(side: String, skill: String) -> int:
	var best := 0
	for attorney: String in attorneys[side]:
		best = maxi(best, _rating(side, attorney, skill))
	return best


## Difficulty always works against the player, who is the prosecution.
func _difficulty_for(side: String) -> int:
	return -_mode["difficulty"] if side == STATE else int(_mode["difficulty"])


func _opposed(rating: int, target: int) -> int:
	return _roll_margin(rating - target + _difficulty_for(_turn))


func _roll_margin(net: int) -> int:
	return _rng.d10() + net - _rng.d10()


func _with_attorneys(targets: Array, type: String) -> Array[Dictionary]:
	var plays: Array[Dictionary] = []
	for claim: String in targets:
		for attorney in _available(_turn):
			if type == "ask" and claims[claim]["asked_by"] == attorney:
				continue
			plays.append({"type": type, "claim": claim, "attorney": attorney})
	return plays


func _available(side: String) -> Array:
	return uses[side].keys().filter(func(id: String) -> bool: return uses[side][id] > 0)


func _spend(attorney: String) -> void:
	uses[_turn][attorney] -= 1


func _refresh_uses(state_each: int, defense_total: int) -> void:
	uses = {STATE: {}, DEFENSE: {}}
	for id: String in attorneys[STATE]:
		uses[STATE][id] = state_each
	for id: String in attorneys[DEFENSE]:
		uses[DEFENSE][id] = defense_total


func _other(side: String) -> String:
	return DEFENSE if side == STATE else STATE


func _record(action: Dictionary, margin: Variant = null) -> void:
	var entry := action.duplicate()
	entry["side"] = _turn
	entry["phase"] = phase
	if margin != null:
		entry["margin"] = margin
		entry["result"] = Contest.band(margin)
	log.append(entry)
