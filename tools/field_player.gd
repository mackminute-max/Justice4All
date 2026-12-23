extends RefCounted
## Plays a whole run automatically for tests and balance checks.
## random: any legal play. suspicious: chases Reed. informed: knows the way to Marsh.

const Policy := preload("res://src/court/policy.gd")
const RngStream := preload("res://src/core/rng_stream.gd")

const ROUTES := {
	"informed": ["valet", "studio", "depot", "marsh", "reed", "hotel"],
	"suspicious": ["reed", "dock", "hotel", "valet"],
}
## Answered first, in this order. Anything else is a filler play.
const GOALS := {
	"informed": ["cashier_handover", "handover", "canvass_lobby", "clerk_handover_q", "search_lobby", "cameras", "car",
			"signature", "frame", "custody", "recognise", "roster_q", "yard_q", "warrant_q", "room_q", "schedule",
			"collect_ticket", "marsh_where", "loan", "keys"],
	"suspicious": ["handover", "car", "keys", "dock_who", "canvass_lobby", "clerk_handover_q", "plate"],
}

var run: RefCounted
var style: String
var _rng: RngStream


func _init(target_run: RefCounted, play_style: String) -> void:
	run = target_run
	style = play_style
	_rng = RngStream.new(run.setup["seed"], "player." + play_style)


func finish() -> void:
	for step in 600:
		if run.phase == "debrief" or run.dispatch(_next()) != "":
			return


func _next() -> Dictionary:
	match run.phase:
		"scene": return _scene_move()
		"reward": return {"type": "reward", "action": run.offers[_rng.below(run.offers.size())] if not run.offers.is_empty() else ""}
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
						moves.append({"rank": _rank(question["id"]), "advantage": run.advantage(target, question, action, actors),
								"command": {"type": "act", "target": target["id"], "question": question["id"], "action": action, "actors": actors}})
	if moves.is_empty():
		return {"type": "end_scene"}
	if style == "random":
		return moves[_rng.below(moves.size())]["command"]
	moves.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return [a["rank"], -a["advantage"]] < [b["rank"], -b["advantage"]])
	return moves[0]["command"]


func _rank(question: String) -> int:
	var index: int = GOALS.get(style, []).find(question)
	return 99 if index < 0 else index


func _teams(size: int) -> Array:
	var ids: Array = run.setup["detectives"]
	return [ids] if size == 2 else ids.map(func(id: String) -> Array: return [id])


func _review_move() -> Dictionary:
	var leads: Array = run.open_leads()
	for suspect: String in run.known_suspects():
		var report: Dictionary = run.arrest_report(suspect)
		var ready: bool = report["allowed"] and (leads.is_empty() or style == "suspicious" or report["net"] >= 7)
		if ready or (style == "random" and report["allowed"] and _rng.below(3) == 0):
			return {"type": "arrest", "suspect": suspect}
	if leads.is_empty():
		return {"type": "suspend"}
	if style == "random":
		return {"type": "follow", "location": leads[_rng.below(leads.size())]["id"]}
	for wanted: bool in [false, true]:  # New places first, then returns.
		for id: String in ROUTES[style]:
			for lead: Dictionary in leads:
				if lead["id"] == id and lead["visited"] == wanted and (not wanted or _worth_returning(id)):
					return {"type": "follow", "location": id}
	return {"type": "follow", "location": leads[_rng.below(leads.size())]["id"]}


func _worth_returning(id: String) -> bool:
	return {"hotel": not run.facts.has("clerk_handover") or not run.facts.has("cashier_handover"),
			"studio": not run.facts.has("film_identity+"), "depot": not run.facts.has("courier_recognition+"),
			"valet": not run.facts.has("ticket_signature"), "marsh": not run.facts.has("envelope")}.get(id, false)
