extends RefCounted
## Chooses plays from public courtroom information. The defense uses it in the game,
## and the simulator uses it for both sides.

const Contest := preload("res://src/core/contest.gd")
const Trial := preload("res://src/court/trial.gd")


static func choose(trial: Trial) -> Dictionary:
	var best := {}
	var best_value := -INF
	for action in trial.legal_plays():
		var value := _value(trial, action)
		if value > best_value:
			best = action
			best_value = value
	return best


static func _value(trial: Trial, action: Dictionary) -> float:
	match action["type"]:
		"pass":
			return 0.05
		"investigate":
			return 5.0
		"challenge":
			return 4.0 + _skill(trial, action, "evidence")
		"authenticate":
			return 20.0  # Before the defense can challenge it.
		"prepare":
			return 1.0 + _source_value(trial, action["source"])
		"frame":
			return _framing_value(trial, action["issue"])
		"call":
			return _source_value(trial, action["source"])
		"ask":
			return _ask_value(trial, action)
		"object", "answer":
			var source: Dictionary = trial.sources[trial.claims[action["claim"]]["source"]]
			return 1.0 + _skill(trial, action, "evidence" if source["objection_ground"] == "foundation" else "argument")
		"test", "retest":
			return _test_value(trial, action)
		"clarify":
			return _urgency(trial, trial.claims[action["claim"]]) * Contest.chance_at_least(trial.advantage(action), 1)
		"argue":
			return _argue_value(trial, action)
	return 0.0


static func _skill(trial: Trial, action: Dictionary, skill: String) -> float:
	return 0.1 * trial.attorneys[trial.side_to_act()][action["attorney"]][skill]


## How much one point on this claim's issues matters. Issues near the line matter most.
static func _urgency(trial: Trial, claim: Dictionary) -> float:
	var total := 0.0
	for issue: String in claim["issues"]:
		var standing := trial.score(issue)
		var gap: int = standing["total"] - standing["needed"]
		total += 3.0 if gap <= 0 else 3.0 / (1 + gap)
	return total


static func _expected_weight(trial: Trial, claim_id: String, net: int) -> float:
	var cap := trial.ask_cap(claim_id)
	var source: Dictionary = trial.sources[trial.claims[claim_id]["source"]]
	var floor_weight: int = trial.rules["strong_finding_floor"] if source["finding"] == "strong" else 0
	var one := 1.0 if floor_weight > 0 else Contest.chance_at_least(net, trial.rules["weight_one_margin"])
	return one + (Contest.chance_at_least(net, 3) if cap >= 2 else 0.0)


static func _ask_value(trial: Trial, action: Dictionary) -> float:
	var claim: Dictionary = trial.claims[action["claim"]]
	return _urgency(trial, claim) * _expected_weight(trial, action["claim"], trial.advantage(action))


static func _test_value(trial: Trial, action: Dictionary) -> float:
	var claim: Dictionary = trial.claims[action["claim"]]
	var net := trial.advantage(action)
	var breaking := trial.test_margin(action["claim"])
	var points := Contest.chance_at_least(net, breaking)
	if claim["weight"] >= 2:
		points += Contest.chance_at_least(net, breaking + 2)
	return _urgency(trial, claim) * points


static func _source_value(trial: Trial, source_id: String) -> float:
	var value := 0.0
	for claim: Dictionary in trial.sources[source_id]["claims"]:
		if not trial.claims[claim["id"]]["asked"]:
			value += _urgency(trial, claim) * _expected_weight(trial, claim["id"], 2)
	# Witnesses first: a scene with a witness can also introduce an exhibit.
	return value * (0.5 if trial.sources[source_id]["kind"] == "exhibit" else 1.0)


## Frame the issue with the fewest sources behind it.
static func _framing_value(trial: Trial, issue: String) -> float:
	var count := 0
	for claim: Dictionary in trial.claims.values():
		if claim["side"] == trial.side_to_act() and issue in claim["issues"]:
			count += 1
	return 1.0 if count == 0 else 10.0 / count


static func _argue_value(trial: Trial, action: Dictionary) -> float:
	var standing := trial.score(action["issue"])
	var total: int = standing["total"]
	var needed: int = standing["needed"]
	# The state gains most just under the line. The defense gains most on it.
	var decisive := total == needed - 1 if trial.side_to_act() == Trial.STATE else total == needed
	return (3.0 if decisive else 1.0) * trial.argued_issues(action["issue"]).size() + _skill(trial, action, "argument")
