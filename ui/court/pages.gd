extends RefCounted
## Turns moments of the trial into comic pages. Each panel comes from the case's own data, so nothing here is about one case.

const Catalog := preload("res://src/io/catalog.gd")
const Trial := preload("res://src/prosecution/trial.gd")

## What the two prosecutors say to each other, and to the detectives, between the stages of a trial. None of it is about one case.
const SCENES := "res://data/prosecution/scenes.json"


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


## The file changes hands, and the State Attorney reads it.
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
		{"moment": "sentence-lectern", "see": "The judge's hands on a closed file", "who": trial.court["judge"], "words": "\"%s.\"" % (deal["sentence"].left(1).to_upper() + deal["sentence"].substr(1))}]}] + between(trial, "plea")


## The two prosecutors, by themselves, at one point in the case: night, lunch, wait, won, lost, hung or plea. Each two of them have their own.
static func between(trial: Trial, when: String) -> Array:
	var all: Dictionary = Catalog.load_json(SCENES)[when]
	for pair: String in all:
		if Array(pair.split("+")).all(func(id: String) -> bool: return id in trial.team):
			return [_in_the_hall(trial, {"night": "The night before", "lunch": "Lunch on the courthouse steps", "wait": "Outside, while the jury is out"}.get(when, "Afterward, in the hall"), all[pair])]
	return []


## The detectives bring the file up, and the prosecutor who will lead has something to say to them.
static func meeting(trial: Trial) -> Array:
	var all: Dictionary = Catalog.load_json(SCENES)["office"].get(trial.lead(), {})
	for pair: String in all:
		if Array(pair.split("+")).all(func(id: String) -> bool: return id in trial.inv.setup["detectives"]):
			return [_in_the_hall(trial, "The detectives come upstairs", all[pair])]
	return []


## The two prosecutors and the other side, out in the hall. Nothing said here is about who did it. It depends on which of them is leading.
static func hall(trial: Trial) -> Array:
	var halls: Dictionary = trial.court.get("hall", {})
	var said: Array = Catalog.load_json(SCENES)["hall"].get("+".join(trial.team), [])
	if said.is_empty():
		return []
	var pages := [_in_the_hall(trial, "Outside the courtroom", said)]
	# The two detectives are down the hall, waiting to be called. It's never about the case.
	for pair: String in halls.get("detectives", {}):
		if Array(pair.split("+")).all(func(id: String) -> bool: return id in trial.inv.setup["detectives"]):
			pages.append(_in_the_hall(trial, "On the bench down the hall", halls["detectives"][pair]))
	return pages


static func _in_the_hall(trial: Trial, title: String, said: Array) -> Dictionary:
	return {"title": title, "note": "", "panels": said.map(func(line: Array) -> Dictionary:
		var name_: String = trial.lawyer()["name"] if line[0] == trial.court["lawyer"] else trial.title_of(line[0])
		return {"person": [line[0], "calm"], "see": name_, "who": name_, "says": str(line[1]).format({"victim": trial.address(trial.court["victim"]["who"])})})}


static func openings(trial: Trial) -> Array:
	var ours: Array = trial.promises.map(func(part: String) -> Dictionary: return {"words": trial.pre.promise_line(part), "who": trial.court["parts"][part]["name"]})
	var own: Dictionary = trial.rules["prosecutors"].get(trial.lead(), {}).get("opening", {})
	if ours.is_empty():
		ours = [{"words": own.get("none", "I'm not going to promise you anything. I'm going to show you, and then you'll decide.")}]
	elif not own.is_empty():
		ours = [{"words": own["first"]}] + ours + [{"words": own["last"]}]
	var waits: bool = trial.their_opening_waits or trial.opened_late or trial.stage == "openings" and trial.defense.waits
	var sworn: Array = trial.rules["selection"]["sworn"]
	var pages := [
		{"title": "The jury is sworn", "note": ", ".join(trial.jury.map(func(info: Dictionary) -> String: return info["name"])) + ".", "panels": [
			{"moment": "court-jury-front", "see": "The front row of the jury box, right hands raised", "words": sworn[1]},
			{"moment": "court-bench", "see": "The judge, looking over a pair of glasses at the jury", "who": trial.court["judge"], "words": sworn[0]}]},
		{"title": "The State opens", "note": "%s tells the jury what they're going to hear. Whatever is promised here has to be proved." % trial.title_of(trial.team[0]),
			"panels": _court("state", ours)}]
	if waits:
		return pages + [{"title": "The defense waits", "note": "", "panels": [COURT["defense"][0].merged({"words": str(trial.rules["waits"][0]).format({"lawyer": trial.lawyer()["name"]})})]}]
	return pages + _their_side(trial)


## The defense's opening, when it has put it off until the State was done.
static func their_opening(trial: Trial) -> Array:
	var pages := _their_side(trial)
	pages[0]["note"] = "%s %s" % [trial.rules["waits"][1], pages[0]["note"]]
	return pages


static func _their_side(trial: Trial) -> Array:
	return [{"title": "The defense opens", "note": "%s: %s" % [trial.lawyer()["name"], trial.defense.version["line"]],
		"panels": _court("defense", trial.defense.promises().map(func(part: String) -> Dictionary: return _theirs(trial, part)))}]


## What the player argued and what the defense argued. Whoever has the right to speak last is on the second page.
static func closings(trial: Trial) -> Array:
	var said: Array = trial.arguments.map(func(argument: Dictionary) -> Dictionary: return {"words": trial.argument_line(argument), "who": trial.court["parts"][argument["part"]]["name"]})
	var own: Dictionary = trial.rules["prosecutors"].get(trial.lead(), {}).get("closing", {})
	if not own.is_empty():
		said = [{"words": "\"%s\"" % own["first"]}] + said + [{"words": "\"%s\"" % own["last"]}]
	var ours := {"title": "The State's closing argument", "note": "", "panels": _court("state_end", said)}
	var points: Array = trial.defense_closing
	var theirs := {"title": "The defense's closing argument", "note": "%s stands up slowly, and doesn't use notes." % trial.lawyer()["name"], "panels": _court("defense_end", points.map(func(point: Dictionary) -> Dictionary: return {"words": point["words"], "who": "The defense: %s" % trial.court["parts"][point["part"]]["name"]}))}
	if points.is_empty():
		theirs["panels"] = [COURT["defense_end"][0].merged({"words": "\"The State has to prove it. My client doesn't have to prove a thing. Ask yourselves if they did.\""})]
	if trial.state_speaks_last():
		ours["note"] = "The defense put on evidence of its own, so the State has the last word."
		return [theirs, ours]
	theirs["note"] += " The defense called nobody but its own client, if that, so it has the last word."
	return [ours, theirs]


## What can be heard through the door. The quotes come from what the jurors believe, and nobody says whose they are.
static func deliberation(trial: Trial) -> Array:
	return between(trial, "wait") + _jury_room(trial)


static func _jury_room(trial: Trial) -> Array:
	var words: Dictionary = trial.rules["deliberation"]
	var turn := trial.commands.size()
	var last := []
	var clock := trial.how_long()
	if clock == "longest":
		last.append({"moment": "jury-note", "see": "A folded note, going to the judge", "words": words["late"][1]})
		last.append({"moment": "jury-room-late", "crop": [0.05, 0.1, 0.5, 0.5], "see": "Two people standing up, and four sitting down", "says": _bare(words["stuck"])})
	elif trial.turned() > 0:
		last.append({"moment": "jury-room-late", "crop": [0.4, 0.3, 0.5, 0.5], "see": "Somebody's hand, flat on the table", "says": _bare(words["turned"][1 if trial.turned() > 1 else 0])})
	last.append({"moment": "mood-clock", "see": "The clock over the jury room door", "words": words["clock"][clock]})
	var panels := [{"moment": "jury-room-early", "see": "The jury room. Six coffee cups, and nobody's hands on them", "words": words["early"][turn % 2]}]
	for quote: Dictionary in trial.quotes().slice(0, 5 - last.size()):
		var i := panels.size() - 1
		panels.append({"moment": "jury-room-%s" % ("early" if panels.size() < 3 or clock == "quick" else "late"), "crop": [[0.05, 0.1, 0.5, 0.5], [0.4, 0.3, 0.5, 0.5], [0.2, 0.4, 0.5, 0.5], [0.5, 0.05, 0.45, 0.5]][i],
			"see": ["An ashtray, filling up", "A pencil, and a yellow pad with a line down the middle", "A cold cup of coffee", "An open window, and a curtain that isn't moving"][i], "says": _bare(quote["text"])})
	return [{"title": "The jury is out", "note": "", "panels": panels + last}]


## Words for a balloon, without their quotation marks. Anything that says who is speaking goes in a caption instead.
static func _bare(text: String) -> String:
	var parts := text.split("\"")
	return " ".join([parts[1], parts[3]] if parts.size() > 4 else [parts[1]] if parts.size() > 2 else [text])


static func verdict(trial: Trial) -> Array:
	var who := trial.title_of(trial.defendant)
	var panels := [{"moment": "verdict-paper", "see": "A folded sheet of paper in the clerk's hand", "words": "\"In the case of the State of Florida against %s, on the charge of %s...\"" % [who, trial.rules["charges"][_charged(trial)]["short"]]}]
	match trial.outcome:
		"guilty", "lesser":
			panels.append({"moment": "verdict-chair", "see": "An empty chair at the defense table, pushed back", "says": "We find the defendant guilty." if trial.outcome == "guilty" else "Not guilty as charged. We find the defendant guilty of %s." % trial.rules["charges"][trial.charge]["short"]})
			pass
		"acquitted":
			panels.append({"moment": "verdict-chair", "see": "An empty chair at the defense table, pushed back", "says": "We find the defendant not guilty."})
			panels.append({"moment": "court-doors", "see": "The courtroom doors, swinging shut", "words": "%s walks out past the benches. Nobody tries to stop him." % who})
		_:
			panels = [{"moment": "jury-note", "see": "A note on lined paper. 'We can't all agree.'", "words": "The judge reads the note, and asks them to try once more."},
				{"moment": "court-jury-back", "see": "The back row of the jury box. Nobody is looking at anybody", "words": "An hour later there's another note. It says the same thing."},
				{"moment": "court-bench", "see": "The judge, folding the note in half", "who": trial.court["judge"], "words": "\"You've done what I asked of you. Thank you. You can go home.\""}]
	return [{"title": "The verdict", "note": "", "panels": panels}] + between(trial, {"guilty": "won", "lesser": "won", "acquitted": "lost"}.get(trial.outcome, "hung"))


## The victim speaks, and then the judge gives the sentence. The State had its say when it filed the charge.
static func sentencing(trial: Trial) -> Dictionary:
	var victim: Dictionary = trial.court["victim"]
	var name_: String = trial.title_of(victim["who"])
	var words: Array = victim["words"][trial.outcome]
	return {"title": "The sentence", "note": "", "panels": [
		{"person": [victim["art"], "calm"], "see": name_, "who": name_, "words": words[0]},
		{"moment": "court-gallery", "see": "The public benches, half empty", "who": name_, "words": words[1]},
		{"moment": "sentence-lectern", "see": "The judge's hands on a closed file", "who": trial.court["judge"], "words": "\"%s\"" % trial.sentencing_words()}]}


## The last picture of the case: where it began, by daylight.
static func last_look(trial: Trial) -> Array:
	var first: Dictionary = trial.data["intro"][0].duplicate()
	first["see"] = "%s, by daylight" % first["see"].get_slice(",", 0)
	first["words"] = trial.court["last_look"]
	return [{"title": trial.court["title"], "note": "", "panels": [first]}]


static func _charged(trial: Trial) -> String:
	if trial.outcome == "lesser":
		for id: String in trial.rules["charges"]:
			if trial.rules["charges"][id].get("lighter", "") == trial.charge:
				return id
	return trial.charge


## The picture for a card in the Case File: who said it. Nobody draws what a witness says, and a thing has its photograph instead.
static func picture(trial: Trial, id: String) -> Dictionary:
	var info := trial.card(id)
	match info["kind"]:
		"person": return _face(trial, id)
		"statement": return _face(trial, info["by"])
		"claim":
			var by: String = trial.standing.get(id, {}).get("by", "")
			return _face(trial, by) if by != "" else {"person": [trial.court["lawyer"], "calm"], "see": trial.lawyer()["name"]}
	return {}


static func _face(trial: Trial, id: String) -> Dictionary:
	return {"person": [trial.court["special"].get(id, {"art": id})["art"], "calm"], "see": trial.title_of(id)}


static func _theirs(trial: Trial, part: String) -> Dictionary:
	return {"words": trial.defense.version["parts"][part]["say"], "who": "The defense: %s" % trial.court["parts"][part]["name"]}
