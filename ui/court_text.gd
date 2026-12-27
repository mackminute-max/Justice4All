extends RefCounted
## Plain-language wording for courtroom plays and the transcript.

const Contest := preload("res://src/core/contest.gd")

var _run: RefCounted
var _trial: RefCounted


func _init(run: RefCounted) -> void:
	_run = run
	_trial = run.trial


func defendant() -> String:
	return _run.case_data["suspects"][_run.defendant]["name"]


## [title, instruction] for the current decision.
func phase_heading() -> Array:
	var witness: String = _source_name(_trial.scene["witness"]) if _trial.scene.has("witness") else ""
	match _trial.phase:
		"pretrial":
			return ["Before trial", "Two plays each. The defense is preparing too, and may challenge evidence you haven't secured."]
		"openings":
			return ["Opening statement", "Stress one point. Your first question about it gets +1."]
		"call":
			if _trial.scene["rebuttal"]:
				return ["Rebuttal", "The defense put on evidence. You may call one more source."]
			return ["Call a witness or exhibit", "You can call three. With a witness on the stand you can also introduce one exhibit."]
		"direct":
			return ["On the stand: %s" % witness, "Your questions. You get two in this scene."]
		"cross":
			return ["Cross-examine %s" % witness, "Attack what the jury just heard."]
		"redirect":
			return ["Redirect: %s" % witness, "Repair one point the defense damaged. They may get one more go at it."]
		"recross":
			return ["Recross: %s" % witness, "They repaired it. You get one more go."]
		"objection":
			return ["Object?", "The defense is offering something with a visible problem."]
		"answer":
			return ["The defense objects", "Answer, or the jury never hears it."]
		"closing":
			return ["Closing argument", "Tie together an issue that already has two sources. Winning adds a point."]
	return ["", ""]


func pass_label() -> String:
	match _trial.phase:
		"pretrial": return "Go to trial"
		"call": return "Rest"
		"objection", "answer": return "Let it go"
		"closing": return "Finish"
	return "No further questions" if _trial.phase in ["direct", "cross", "redirect", "recross"] else "Pass"


## [title, detail] for one available play.
func play_detail(play: Dictionary) -> Array:
	match play["type"]:
		"prepare":
			var fixes: Array = _trial.sources[play["source"]]["weaknesses"].filter(func(item: Dictionary) -> bool: return item["preparable"])
			var extra: String = ". Also settles: " + fixes[0]["text"] if not fixes.is_empty() else ""
			return ["Prepare %s" % _source_name(play["source"]), "+1 on the first question" + extra]
		"authenticate":
			return ["Authenticate %s" % _source_name(play["source"]), "The defense can no longer object to where it came from"]
		"challenge":
			return ["Challenge %s" % _source_name(play["source"]), "Win and it is kept out of the trial"]
		"frame":
			return [_run.case_data["issue_names"][play["issue"]], ""]
		"call":
			var source: Dictionary = _trial.sources[play["source"]]
			return [source["name"], _source_state(source)]
		"ask":
			var claim: Dictionary = _trial.claims[play["claim"]]
			var source: Dictionary = _trial.sources[claim["source"]]
			var kind := "Introduce" if source["kind"] == "exhibit" and not _trial.scene["standalone"] else "Establish"
			return ["%s: %s" % [kind, claim["text"]], "%s. %s. Worth up to %d" % [source["name"], _source_state(source), _trial.ask_cap(play["claim"])]]
		"test", "retest", "clarify", "object", "answer":
			var claim: Dictionary = _trial.claims[play["claim"]]
			return [claim["text"], "Worth %d now" % claim["weight"] if play["type"] in ["test", "retest", "clarify"] else _source_name(claim["source"])]
		"argue":
			var names: Array = _trial.argued_issues(play["issue"]).map(func(issue: String) -> String: return _run.case_data["issue_names"][issue])
			return ["; ".join(names), ""]
	return ["", ""]


func ask_odds(play: Dictionary) -> String:
	var one := roundi(_trial.chance(play) * 100)
	if _trial.ask_cap(play["claim"]) < 2:
		return "1 pt %d%%" % one
	return "1 pt %d%%, 2 pts %d%%" % [one, roundi(Contest.chance_at_least(_trial.advantage(play), 3) * 100)]


## One transcript line.
func describe(entry: Dictionary) -> String:
	var who: String = _trial.attorneys[entry["side"]][entry["attorney"]]["name"] if entry.has("attorney") else ("You" if entry["side"] == "state" else "The defense")
	var source: String = _source_name(entry["source"]) if entry.has("source") and _trial.sources.has(entry["source"]) else ""
	var claim: Dictionary = _trial.claims.get(entry.get("claim", ""), {})
	var margin: int = entry.get("margin", 0)
	match entry["type"]:
		"prepare": return "%s prepares %s." % [who, source]
		"authenticate": return "%s authenticates %s." % [who, source]
		"challenge":
			var result := "It is kept out." if margin > 0 else ("It comes in, for limited use." if margin == 0 else "The judge lets it in.")
			return "%s challenges %s. %s" % [who, source, result]
		"investigate": return "%s makes some inquiries%s." % [who, " and finds " + source if margin > 0 else ""]
		"frame": return "%s open%s on: %s." % [who, "" if entry["side"] == "state" else "s", _run.case_data["issue_names"][entry["issue"]].to_lower()]
		"call": return "%s call%s %s." % [who, "" if entry["side"] == "state" else "s", source]
		"ask":
			var weight: int = entry["weight"]
			return "%s: \"%s.\" %s" % [who, claim["text"], "It doesn't land." if weight == 0 else "The jury gives it %d point%s." % [weight, "" if weight == 1 else "s"]]
		"object": return "%s objects to: %s." % [who, claim["text"]]
		"answer":
			return "%s answers the objection. %s" % [who, "Overruled." if margin > 0 else ("Allowed, worth 1 point at most." if margin == 0 else "Sustained.")]
		"excluded": return "The jury does not hear: %s." % claim["text"]
		"test", "retest":
			var loss: int = entry["loss"]
			return "%s attacks: \"%s.\" %s" % [who, claim["text"], "It holds." if loss == 0 else "It loses %d point%s." % [loss, "" if loss == 1 else "s"]]
		"clarify": return "%s tries to repair: \"%s.\" %s" % [who, claim["text"], "One point is restored." if margin > 0 else "It doesn't help."]
		"argue":
			return "%s closes on: %s. %s" % [who, _run.case_data["issue_names"][entry["issue"]].to_lower(), "The jury is persuaded." if margin > 0 else "The jury isn't moved."]
	return ""


func _source_name(id: String) -> String:
	return _trial.sources[id]["name"]


func _source_state(source: Dictionary) -> String:
	var parts := ["%s in your file" % source["finding"].capitalize()] if source["side"] == "state" else []
	if not source["weaknesses"].is_empty():
		parts.append("weak point: %s" % source["weaknesses"][0]["text"])
	if source.has("objection_ground") and not source["cleared"]:
		parts.append("open to an objection")
	return ", ".join(parts)
