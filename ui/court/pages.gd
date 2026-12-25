extends RefCounted
## Turns moments of the trial into comic pages. Each panel comes from the case's own data, so nothing here is about one case.

const Trial := preload("res://src/prosecution/trial.gd")


## The courtroom while somebody is speaking to the jury. The words carry the case, so the pictures stay in the room.
const COURT := {
	"state": [
		{"moment": "court-state-stands", "see": "The prosecutor on their feet, one hand on the table"},
		{"moment": "court-lectern", "see": "The lectern from behind, and the jury past it"},
		{"moment": "court-jury-front", "see": "The front row of the jury box, listening"},
	],
	"defense": [
		{"moment": "court-defense-stands", "see": "The defense lawyer, on his feet, with no notes"},
		{"moment": "court-defendant", "see": "The defendant at the table, looking straight ahead"},
		{"moment": "court-jury-back", "see": "The back row of the jury box, leaning in"},
	],
	"state_end": [
		{"moment": "court-state-close", "see": "The prosecutor, close to the jury rail"},
		{"moment": "court-exhibits", "see": "The exhibit table, with the clerk's hands folded beside it"},
		{"moment": "court-gallery", "see": "The public benches, full, and nobody whispering"},
	],
	"defense_end": [
		{"moment": "court-defense-close", "see": "The defense lawyer's back, and six faces past it"},
		{"moment": "court-witness-chair", "see": "The empty witness chair"},
		{"moment": "court-bench", "see": "The judge, chin on one hand, watching the jury"},
	],
}


static func _court(who: String, panels: Array) -> Array:
	var pages := []
	for i in panels.size():
		pages.append(COURT[who][i % 3].merged(panels[i]))
	return pages


## The file changes hands.
static func handoff(trial: Trial) -> Array:
	var words: Array = trial.pre.words["handoff"]
	return [{"title": "The State of Florida v. %s" % trial.title_of(trial.defendant), "note": "", "panels": [
		{"moment": "moment-file-lands", "see": "A thick case folder dropped on a clean desk, a few pages sliding out", "words": words[0].format({"who": trial.title_of(trial.defendant)})},
		{"moment": "court-building", "see": "The county courthouse, from the bottom of its steps", "words": words[1]}]}]


## A deal: the papers, the victim, and what the judge does with it.
static func plea(trial: Trial) -> Array:
	var deal: Dictionary = trial.pre.deal
	var who := trial.title_of(trial.defendant)
	var says := "\"Guilty,\" %s says. It's hard to hear." % who if deal["plea"] == "guilty" else "\"No contest,\" %s says. It isn't the same as saying it happened." % who
	var victim: String = trial.title_of(trial.court["victim"]["who"])
	return [{"title": "The plea", "note": "There won't be a jury.", "panels": [
		{"moment": "court-plea", "see": "A hand signing a form, very close", "who": trial.lawyer()["name"], "words": "\"To the charge of %s, Your Honor.\"" % trial.rules["charges"][deal["charge"]]["short"]},
		{"moment": "court-bench", "see": "The judge's bench, from far below", "words": says},
		{"person": [trial.court["victim"]["art"], "calm"], "see": victim, "who": victim, "words": "\n".join(trial.court["victim"]["words"]["plea"])},
		{"moment": "sentence-lectern", "see": "The judge's hands on a closed file", "who": trial.court["judge"], "words": "\"%s.\"" % (deal["sentence"].left(1).to_upper() + deal["sentence"].substr(1))}]}]


static func openings(trial: Trial) -> Array:
	var ours: Array = trial.promises.map(func(part: String) -> Dictionary: return {"words": trial.pre.promise_line(part), "who": trial.court["parts"][part]["name"]})
	if ours.is_empty():
		ours = [{"words": "I'm not going to promise you anything. I'm going to show you, and then you'll decide."}]
	return [
		{"title": "The State opens", "note": "%s tells the jury what they're going to hear. Whatever is promised here has to be proved." % trial.title_of(trial.team[0]),
			"panels": _court("state", ours)},
		{"title": "The defense opens", "note": "%s: %s" % [trial.lawyer()["name"], trial.defense.version["line"]],
			"panels": _court("defense", trial.defense.promises().map(func(part: String) -> Dictionary: return _theirs(trial, part)))},
	]


## What the player argued and what the defense argued. Whoever has the right to speak last is on the second page.
static func closings(trial: Trial) -> Array:
	var ours := {"title": "The State's closing argument", "note": "", "panels": _court("state_end", trial.arguments.map(func(argument: Dictionary) -> Dictionary:
		return {"words": trial.argument_line(argument), "who": trial.court["parts"][argument["part"]]["name"]}))}
	var parts: Array = trial.defense_closing
	var theirs := {"title": "The defense's closing argument", "note": "%s stands up slowly, and doesn't use notes." % trial.lawyer()["name"], "panels": _court("defense_end", parts.map(func(part: String) -> Dictionary: return _theirs(trial, part)))}
	if parts.is_empty():
		theirs["panels"] = [COURT["defense_end"][0].merged({"words": "\"The State has to prove it. My client doesn't have to prove a thing. Ask yourselves if they did.\""})]
	if trial.state_speaks_last():
		ours["note"] = "The defense called witnesses, so the State has the last word."
		return [theirs, ours]
	theirs["note"] += " The defense called nobody but its own client, so it has the last word."
	return [ours, theirs]


static func deliberation(trial: Trial) -> Array:
	var words: Dictionary = trial.rules["deliberation"]
	var turn := trial.commands.size()
	var panels := [{"moment": "jury-room-early", "see": "The jury room. Six coffee cups, and nobody's hands on them", "words": words["early"][turn % 2]}]
	for quote: Dictionary in trial.quotes().slice(0, 4):
		panels.append({"moment": "jury-room-%s" % ("early" if panels.size() < 3 else "late"), "crop": [[0.05, 0.1, 0.5, 0.5], [0.4, 0.3, 0.5, 0.5], [0.2, 0.4, 0.5, 0.5], [0.5, 0.05, 0.45, 0.5]][panels.size() - 1],
			"see": ["An ashtray, filling up", "A pencil, and a yellow pad with a line down the middle", "The clock over the door", "A cold cup of coffee"][panels.size() - 1], "says": str(quote["text"]).trim_prefix("\"").trim_suffix("\"")})
	panels.append({"moment": "jury-note" if trial.divided() else "jury-room-late", "see": "A folded note, going to the judge", "words": words["late"][turn % 2] if trial.divided() else "It doesn't take them long."})
	return [{"title": "The jury is out", "note": "", "panels": panels}]


static func verdict(trial: Trial) -> Array:
	var who := trial.title_of(trial.defendant)
	var panels := [{"moment": "verdict-paper", "see": "A folded sheet of paper in the clerk's hand", "words": "\"In the case of the State of Florida against %s, on the charge of %s...\"" % [who, trial.rules["charges"][trial.filed if trial.charge != trial.filed and trial.outcome != "lesser" else _charged(trial)]["short"]]}]
	var words: Dictionary = trial.court["victim"]["words"]
	var victim := {"person": [trial.court["victim"]["art"], "calm"], "see": trial.title_of(trial.court["victim"]["who"]), "who": trial.title_of(trial.court["victim"]["who"])}
	match trial.outcome:
		"guilty":
			panels.append({"moment": "verdict-chair", "see": "An empty chair at the defense table, pushed back", "says": "We find the defendant guilty."})
			panels.append(victim.merged({"words": "\n".join(words["guilty"])}))
			panels.append({"moment": "sentence-lectern", "see": "The judge's hands on a closed file", "who": trial.court["judge"], "words": "\"%s\"" % trial.sentence()})
		"lesser":
			panels.append({"moment": "verdict-chair", "see": "An empty chair at the defense table, pushed back", "says": "Not guilty as charged. We find the defendant guilty of %s." % trial.rules["charges"][trial.charge]["short"]})
			panels.append(victim.merged({"words": "\n".join(words["lesser"])}))
			panels.append({"moment": "sentence-lectern", "see": "The judge's hands on a closed file", "who": trial.court["judge"], "words": "\"%s\"" % trial.sentence()})
		"acquitted":
			panels.append({"moment": "verdict-chair", "see": "An empty chair at the defense table, pushed back", "says": "We find the defendant not guilty."})
			panels.append({"moment": "court-doors", "see": "The courtroom doors, swinging shut", "words": "%s walks out past the benches. Nobody tries to stop him." % who})
		_:
			panels.append({"moment": "jury-note", "see": "A note on lined paper. 'We can't all agree.'", "words": "The jury can't agree. The judge asks them once more, then thanks them and sends them home."})
	return [{"title": "The verdict", "note": "", "panels": panels}]


static func _charged(trial: Trial) -> String:
	if trial.outcome == "lesser":
		for id: String in trial.rules["charges"]:
			if trial.rules["charges"][id].get("lighter", "") == trial.charge:
				return id
	return trial.charge


## The picture for a card in the Case File.
static func picture(trial: Trial, id: String) -> Dictionary:
	var panels: Dictionary = trial.court["panels"]
	if panels.has(id):
		return panels[id]
	if trial.card(id)["kind"] == "evidence":
		return {"prop": id.trim_prefix("i_").trim_prefix("w_"), "color": "FFFBF0", "see": trial.card(id)["title"]}
	if trial.card(id)["kind"] == "person":
		return {"person": [trial.court["special"].get(id, {"art": id})["art"], "calm"], "see": trial.card(id)["title"]}
	return {}


static func _theirs(trial: Trial, part: String) -> Dictionary:
	return {"words": trial.defense.version["parts"][part]["say"], "who": "The defense: %s" % trial.court["parts"][part]["name"]}
