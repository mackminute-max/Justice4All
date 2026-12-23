extends RefCounted
## Plays a whole run automatically for tests and balance checks.
## random: any legal play. suspicious: chases the wrong suspect. informed: knows the way to the culprit.

const Policy := preload("res://src/court/policy.gd")
const RngStream := preload("res://src/core/rng_stream.gd")

## Per case and style: where to go, and what to work on first. Anything else is a filler play.
const PLANS := {
	"blue_marlin": {
		"informed": {"routes": ["valet", "studio", "depot", "marsh", "reed", "hotel"],
			"goals": ["handover", "canvass_lobby", "clerk_handover_q", "search_lobby", "cameras", "car", "signature", "frame",
				"custody", "recognise", "roster_q", "yard_q", "warrant_q", "room_q", "schedule", "collect_ticket",
				"marsh_where", "marsh_story_q", "loan", "keys"]},
		"suspicious": {"routes": ["reed", "dock", "hotel", "valet"],
			"goals": ["handover", "car", "keys", "dock_who", "canvass_lobby", "clerk_handover_q", "plate"]},
	},
	"coral_court": {
		"informed": {"routes": ["morgue", "canal", "shop", "motel", "cab", "trailer", "lanes"],
			"goals": ["search12", "fall", "rooms", "lot", "wound_q", "diary", "find_lamp", "take_lamp", "sample", "policy_q", "fitch_q",
				"crane_where", "crane_break", "handwriting", "hartley_id", "lamp_print_q", "hold_lamp", "trip", "driver_q", "bag_glasses"]},
		"suspicious": {"routes": ["trailer", "bar", "morgue", "motel"],
			"goals": ["prints", "comings", "wound_q", "watch_q", "rusk_owed", "argument_q"]},
	},
}
## Places worth going back to while these facts are missing.
const RETURNS := {
	"hotel": ["clerk_handover", "cashier_handover"], "studio": ["film_identity"], "depot": ["courier_recognition"],
	"valet": ["ticket_signature"], "marsh": ["envelope"],
	"motel": ["hartley_crane", "register_match"], "canal": ["lamp_print"], "morgue": ["wound"],
	"shop": ["policy", "crane_sample", "fitch_threat"], "cab": ["cab_log"],
}

var run: RefCounted
var style: String
var _plan: Dictionary
var _rng: RngStream


func _init(target_run: RefCounted, play_style: String) -> void:
	run = target_run
	style = play_style
	_plan = PLANS[run.setup["case"]].get(style, {"routes": [], "goals": []})
	_rng = RngStream.new(run.setup["seed"], "player." + play_style)


func finish() -> void:
	for step in 600:
		if run.phase == "debrief" or run.dispatch(_next()) != "":
			return


func _next() -> Dictionary:
	match run.phase:
		"scene": return _scene_move()
		"review": return _review_move()
	if style == "random":
		var plays: Array = run.trial.legal_plays()
		return {"type": "court", "play": plays[_rng.below(plays.size())]}
	return {"type": "court", "play": Policy.choose(run.trial)}


func _scene_move() -> Dictionary:
	if not run.pending_item.is_empty():
		return {"type": "keep", "keep": true}
	var moves := []
	for target: Dictionary in run.visible_targets():
		for question: Dictionary in run.visible_questions(target):
			for action: String in run.usable_actions(question):
				for actors: Array in _teams(run.actions[action]["detectives"]):
					if run.check_act(target, question, action, actors) == "":
						moves.append({"rank": _rank(question["id"]), "learn": run.chances(target, question, action, actors)["learn"],
								"command": {"type": "act", "target": target["id"], "question": question["id"], "action": action, "actors": actors}})
	if moves.is_empty():
		return {"type": "end_scene"}
	if style == "random":
		return moves[_rng.below(moves.size())]["command"]
	moves.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return [a["rank"], -a["learn"]] < [b["rank"], -b["learn"]])
	return moves[0]["command"]


func _rank(question: String) -> int:
	var index: int = _plan["goals"].find(question)
	return 99 if index < 0 else index


func _teams(size: int) -> Array:
	var ids: Array = run.setup["detectives"]
	return [ids] if size == 2 else ids.map(func(id: String) -> Array: return [id])


func _review_move() -> Dictionary:
	var leads: Array = run.open_leads()
	var suspects: Array = run.known_suspects()
	if style == "informed":  # Goes after the strongest file, not the first one that qualifies.
		suspects.sort_custom(func(a: String, b: String) -> bool:
			return run.arrest_report(a)["net"] > run.arrest_report(b)["net"])
	for suspect: String in suspects:
		var report: Dictionary = run.arrest_report(suspect)
		var ready: bool = report["possible"] and (leads.is_empty() or style == "suspicious" or report["net"] >= 7)
		if ready or (style == "random" and report["allowed"] and _rng.below(3) == 0):
			return {"type": "arrest", "suspect": suspect}
	if leads.is_empty():
		return {"type": "suspend"}
	if style == "random":
		return {"type": "follow", "location": leads[_rng.below(leads.size())]["id"]}
	for wanted: bool in [false, true]:  # New places first, then returns.
		for id: String in _plan["routes"]:
			for lead: Dictionary in leads:
				if lead["id"] == id and lead["visited"] == wanted and (not wanted or _worth_returning(id)):
					return {"type": "follow", "location": id}
	return {"type": "follow", "location": leads[_rng.below(leads.size())]["id"]}


func _worth_returning(id: String) -> bool:
	return RETURNS.get(id, []).any(func(fact: String) -> bool: return not run.facts.has(fact))
