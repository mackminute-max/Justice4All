extends RefCounted
## The State's case, from the arrest to the verdict. There are no dice: the same choices always give the same trial.
## It starts from a finished investigation and never changes it. Everything goes through dispatch(), and a save is the investigation's save plus the commands.
## What evidence is worth comes from the "support" lists the affidavit used. The rest of a case is in data/prosecution/<case>.json.
## Nothing here knows who did it.
##
## Everything before the openings is in pretrial.gd. The "begin" command skips it: the office lays out the story, the charge and the preparation by itself (see _lay_out).

const Catalog := preload("res://src/io/catalog.gd")
const Defense := preload("res://src/prosecution/defense.gd")
const Investigation := preload("res://src/investigation/investigation.gd")
const Jury := preload("res://src/prosecution/jury.gd")
const Pretrial := preload("res://src/prosecution/pretrial.gd")
const RngStream := preload("res://src/core/rng_stream.gd")
const Selection := preload("res://src/prosecution/selection.gd")

const OWN_WORDS := "res://data/prosecution/detectives.json"  # detective -> what anybody would say on the stand -> how they say it
const VERBS := ["ask", "pin", "confront", "small"]
const LAB := "lab"

static var _own_words := {}  # read once, because it never changes
static var _polite := RegEx.create_from_string("\\b(sir|ma'am)\\b")

var inv: Investigation
var data: Dictionary
var rules: Dictionary
var court: Dictionary
var commands: Array[Dictionary] = []
var defendant := ""
var defense: Defense  # null until the file has gone to them
var minds: Jury
var pre: Pretrial
var selection: Selection  # null until ten people are called in

var stage := "charge"  # charge, handoff, office, hearing, plea, selection, openings, state, stand, cross, repair, recess, chambers, their_opening, direct, theirs, rebuttal, closing, closings, deliberation, verdict, split, over
var charge := ""
var filed := ""  # the charge at the start, in case the judge lowers it
var case_file: Array[String] = []
var kept_out := {}  # card -> why
var limited := {}  # card -> why
var team: Array = []
var by := ""  # the prosecutor asking. The other one watches the jury.
var jury: Array = []
var plan := {}  # part -> [{card, witness}]
var order: Array = []  # the State's witnesses, in the order the player means to call them
var ready := {}  # witness -> subjects they are prepared on
var ready_cross: Array = []  # defense witnesses the prosecutors have prepared for
var promises: Array = []

var heard := {}  # card -> {lab, loose, tired, shaken, pinned, limited}
var standing := {}  # what the defense has got in front of the jury -> {firm, weak, answered}
var broken := {}  # the defense's claims that fell apart -> who made them
var retracted: Array = []  # statements their speaker has given up in court
var changed := {}  # witness -> the card they changed their answer about
var settled := {}  # changes that have been dealt with
var called: Array = []
var first_question := {}  # witness -> subject picked at counsel table, without a preparation bonus
var witness := ""
var nerves := {}  # witness -> half dots
var nerves_before := {}
var attention := 0
var attention_before := 0
var trust := 0
var warnings := 0
var strikes := 0  # times the player raised something the judge had kept out
var questions_left: Array = []
var landed: Array = []
var asked := {}
var marks := {}  # what the jury has heard about how the police work -> true while nobody has answered it
var blunted: Array = []
var defense_queue: Array = []
var steps: Array = []  # what the defense still means to get from its own witness
var claims_made: Array = []  # by the defense witness on the stand
var outs := {}  # claim -> ways out still open
var guard_down := false
var defense_evidence := false
var rested := false
var recessed := false
var rebutted := false
var lacking := ""
var chamber := {}  # what is being argued in chambers: {kind, from, said, judge, ruling, tone, then}. "then" is where the trial goes next.
var let_through: Array = []  # parts of the charge the judge has let the jury decide, on thin proof
var opened_late := false  # and has given it since
var their_opening_waits := false  # the defense has put off its opening until its own case
var arguments: Array = []  # {side, part, card}
var argued_well: Array = []
var broken_promises: Array = []
var their_broken: Array = []  # parts the defense promised, and never showed anybody
var defense_closing: Array = []  # {part, words}
var votes := {}
var outcome := ""  # guilty, lesser, acquitted, hung, dismissed, mistrial, dropped, plea
var split := ""  # hung or mistrial, when a case has been tried and nobody won it

var log: Array[Dictionary] = []  # what just happened: {who, said, text, tag, tone}
var face := ""  # what the second prosecutor noticed
var moments: Array[Dictionary] = []  # {text, by, card}: how far each thing moved the jury
var links: Array[Dictionary] = []  # {good, text}: what the investigation did here
var _replies := {}  # "witness:kind" -> how many of those answers they have used
var _caught_up := false  # the lab and Records have sent everything they still had
var _moment := ""
var _leans_before := {}


func _init(investigation: Investigation) -> void:
	inv = investigation
	defendant = inv.ending["arrested"]
	court = load_court(inv.setup["case"], inv.setup.get("version", ""))
	rules = load_court("rules", "")
	# Only the cards are this trial's own. Everything else in the case file is the same for everybody, and is never written to.
	data = inv.data.duplicate()
	data["cards"] = inv.data["cards"].duplicate()
	for id: String in court["special"]:
		if data["cards"].has(id):
			continue
		data["cards"][id] = {"kind": "person", "title": court["special"][id]["title"], "short": court["special"][id]["title"], "text": court["special"][id]["text"]}
	for id: String in court["claims"]:
		data["cards"][id] = {"kind": "claim", "title": court["claims"][id]["title"], "text": court["claims"][id]["text"]}
	# Clutter from the scene that nobody has written courtroom questions for stays in the box.
	# A lineup card, a polygraph chart and an informant's word stay with the police. What a witness said about them doesn't.
	case_file = inv.case_file.filter(func(id: String) -> bool: return not inv.data["cards"].get(id, {}).get("no_court", false) and (not is_item(id) or court["talk"]["things"].has(id)))
	minds = Jury.new(self)
	attention = rules["attention"]
	attention_before = attention
	for part: String in rules["order"]:
		plan[part] = []
	for id: String in court["forbidden"]:
		if id in case_file:
			kept_out[id] = court["forbidden"][id]
	pre = Pretrial.new(self)


static var _loaded := {}  # what has been read from disk, shared by every trial. Nothing in play ever writes to it.


## A case that can be told more than one way has a second file for what is different about the trial.
static func load_court(id: String, version: String) -> Dictionary:
	var name_ := id if version == "" else "%s_%s" % [id, version]
	if not _loaded.has(name_):
		var read: Dictionary = Catalog.load_json("res://data/prosecution/%s.json" % id)
		if version != "":
			Investigation.overlay(read, Catalog.load_json("res://data/prosecution/%s.json" % name_))
		_loaded[name_] = read
	return _loaded[name_]


static func restore(saved: Dictionary) -> RefCounted:
	var game: Investigation = Investigation.restore(saved["investigation"])
	if game == null or game.ending.get("arrested", "") == "":
		return null
	var trial: RefCounted = load("res://src/prosecution/trial.gd").new(game)
	for command: Dictionary in saved["commands"]:
		if trial.dispatch(command) != "":
			return null
	return trial


func to_save() -> Dictionary:
	return {"investigation": inv.to_save(), "commands": commands}


## Applies a command. Returns a reason and changes nothing if the rules refuse it.
## A command may carry "at", the number of commands before it. A second click on the same button then does nothing.
func dispatch(command: Dictionary) -> String:
	if command.has("at") and int(command["at"]) != commands.size():
		return "that has been done"
	var leaned: int = _total()
	_moment = ""
	var error := _apply(command)
	if error != "":
		return error
	commands.append(command.duplicate(true))
	var moved := _total() - leaned
	if _moment != "" and moved != 0:
		moments.append({"text": _moment, "by": moved, "card": _behind(command)})
	return ""


## The thing in the Case File a moment was about, if there is one.
func _behind(command: Dictionary) -> String:
	for id: String in [command.get("with", ""), command.get("card", ""), command.get("subject", ""), command.get("claim", "")]:
		if data["cards"].has(id):
			return id
	if not landed.is_empty() and command["type"] in ["allow", "object"] and not landed[-1].get("admits", []).is_empty():
		return landed[-1]["admits"][0]
	return claims_made[-1] if command["type"] == "allow" and not claims_made.is_empty() else ""


func _apply(c: Dictionary) -> String:
	if stage == "over":
		return "the case is finished"
	var done: Variant = pre.apply(c)
	if done == null and selection != null:
		done = selection.apply(c)
	if done != null:
		return done
	match c["type"]:
		"begin": return _begin(c["team"], c.get("choose", false))
		"openings_done": return _openings_done()
		"order": return _reorder(c["witness"], c["to"])
		"call": return _call(c["witness"], c["by"], c.get("subject", ""))
		"say": return _say(c["verb"], c["subject"], c.get("with", ""))
		"pass": return _pass()
		"object": return _object(c["ground"])
		"allow": return _allow()
		"repair": return _repair(c["card"])
		"recess": return _recess(c)
		"rest": return _rest()
		"answer": return _answer_judge(c["card"])
		"leave_chambers": return _leave_chambers()
		"their_opening_done": return _their_opening_done()
		"stand_up": return _stand_up(c["by"])
		"rebut": return _rebut(c["claim"], c["card"], c["witness"])
		"no_rebuttal": return _no_rebuttal()
		"argue": return _argue(c["side"], c["part"], c["card"])
		"unargue": return _unargue(c["index"])
		"close": return _close()
		"closings_done": return _closings_done()
		"verdict": return _hear_verdict()
		"finish": return _finish()
		"drop": return _drop()
	return "unknown command"


# --- What the player can see ---


func card(id: String) -> Dictionary:
	return data["cards"][id]


func claim(id: String) -> Dictionary:
	return court["claims"][id]


func is_claim(id: String) -> bool:
	return court["claims"].has(id)


func is_item(id: String) -> bool:
	return data["items"].has(id)


func is_detective(id: String) -> bool:
	return id in inv.setup["detectives"]


func title_of(id: String) -> String:
	if inv.rules["detectives"].has(id):
		return inv.rules["detectives"][id]["name"]
	if rules["prosecutors"].has(id):
		return rules["prosecutors"][id]["name"]
	if id == "lawyer":
		return lawyer()["name"]
	if id == "judge":
		return court["judge"]
	for info: Dictionary in rules["jurors"]:
		if info["id"] == id:
			return info["name"]
	return card(id)["title"]


func lawyer() -> Dictionary:
	return rules["lawyers"][court["lawyer"]]


func text_of(id: String) -> String:
	if is_item(id) and still_out(id):
		return "%s It's still at the lab." % card(id)["text"]
	return ("%s %s" % [card(id)["text"], lab_says(id)]).strip_edges() if is_item(id) else card(id)["text"]


func lab_says(id: String) -> String:
	return Investigation.Forensics.text(inv, id, true) if _caught_up and id in inv.waiting_at_lab() else inv.lab_text(id)


## Sent to the lab before the arrest, and not back yet.
func still_out(id: String) -> bool:
	return not _caught_up and inv.lab.any(func(entry: Dictionary) -> bool: return entry["item"] == id)


## The part of the story something belongs to.
func part_of(id: String) -> String:
	if is_claim(id):
		return claim(id)["part"]
	for part: String in court["fits"]:
		if id in court["fits"][part]:
			return part
	return "after"


func parts_of(id: String) -> Array:
	return [part_of(id)] + court["also"].get(id, [])


func watcher() -> String:
	return "" if team.is_empty() else team[1] if by == team[0] else team[0]


func dots(half: int) -> int:
	return ceili(maxi(half, 0) / 2.0)


## Each prosecutor misreads people in their own steady way, as the detectives do. Nothing says so.
func _misread(who: String, truth: int, before: int) -> int:
	if truth == 0:
		return 0
	match rules["prosecutors"][who]["reads"]:
		"high": return truth + 1
		"low": return maxi(1, truth - 1)
		"late": return maxi(1, before)
	return truth


func composure_seen() -> int:
	return _misread(by, dots(nerves[witness]), dots(nerves_before.get(witness, nerves[witness])))


func attention_seen() -> int:
	return _misread(watcher(), dots(attention), dots(attention_before))


## The faces in the jury box follow the truth. Only what a prosecutor says about them can be wrong.
func juror_face(id: String) -> String:
	if heard.is_empty() and standing.is_empty():
		return "calm"
	var value: int = minds.leans()[id]
	return ("attentive" if attention > 2 else "calm") if value > 6 else "doubtful" if value < -14 else "calm"


func expression(person: String) -> String:
	var info: Dictionary = data["people"].get(person, {})
	if info.is_empty():
		return "nervous" if nerves.get(person, 9) <= 4 else "calm"
	if witness == person:
		if claims_made.any(func(id: String) -> bool: return broken.has(id)):
			return "upset"
		if nerves[person] <= 3:
			return info["pressed"]
		if nerves[person] >= 11:
			return "calm"
	return info["mood"]


## Can this person tell the jury about it? People can say what they know themselves, a detective can repeat the defendant and bring in what was found,
## and only the lab can say what a result means.
func can_bring(who: String, id: String) -> bool:
	var info := card(id)
	match info["kind"]:
		"statement":
			if info["by"] == who:
				return not taken_back(id)
			return is_detective(who) and info["by"] == defendant
		"evidence":
			return who == LAB and is_item(id) and (inv.results.has(id) or Investigation.Forensics.will_finish(inv, id)) or is_detective(who)
		"record":
			return is_detective(who)
	return false


## Taken back to the detectives, or in front of the jury.
func taken_back(id: String) -> bool:
	var info := card(id)
	return id in retracted or info.get("by", "") != "" and id in inv.people.get(info["by"], {}).get("broken", [])


## Everyone the State could call: the people in the file, the detectives, and the lab.
func could_call() -> Array:
	return case_file.filter(func(id: String) -> bool: return card(id)["kind"] == "person" and id != defendant) + inv.setup["detectives"] + [LAB]


func subjects(who: String) -> Array:
	var ids := []
	if first_question.has(who):
		ids.append(first_question[who])
	for part: String in rules["order"]:
		for piece: Dictionary in plan[part]:
			if piece["witness"] == who and piece["card"] not in ids:
				ids.append(piece["card"])
	for id: String in ready.get(who, []):
		if id not in ids:
			ids.append(id)
	return ids


func is_ready(id: String) -> bool:
	if stage == "theirs":
		return witness in ready_cross
	return id == "basic" or id in ready.get(witness, [])


func about(id: String) -> String:
	if court["about"].has(id):
		return court["about"][id]
	if court["talk"]["things"].has(id):
		return court["talk"]["things"][id]["the"]
	return card(id)["title"] if card(id)["kind"] == "person" else card(id)["title"].left(1).to_lower() + card(id)["title"].substr(1)


## What a lawyer or the judge calls somebody to their face.
func address(who: String) -> String:
	return court["address"].get(who, "Detective" if is_detective(who) else title_of(who))


## The name of a subject on the clipboard. For the defense's witnesses it is what they have just said.
func subject_name(id: String) -> String:
	if id == "basic":
		return "Who they are, and why they're here"
	if card(id)["kind"] in ["statement"]:
		return about(id).left(1).to_upper() + about(id).substr(1)
	return card(id)["title"]


## The questions and answers written for one witness on one subject: {ask, say, pin, firm}. Empty if they aren't the one to tell it.
func talk(who: String, id: String) -> Dictionary:
	var written: Dictionary = court["talk"]
	if written["things"].has(id):
		var words := _in_their_way(written["things"][id].get("lab" if who == LAB else "police" if is_detective(who) else "", {}))
		if who == LAB and words.has("matched") and not inv.matches.get(id, {}).is_empty():
			var names: Array = inv.matches[id].keys().map(func(person: String) -> String: return title_of(person) + "'s")
			words = words.merged({"firm": str(words["matched"]).format({"who": " and ".join(names)})}, true)
		var beside := _compared(id) if who == LAB else {}
		if is_detective(who):
			return spoken_by(who, words)
		return words if beside.is_empty() or words.is_empty() else words.merged({"pin": _phrase("beside", {"the": about(beside["with"])}), "firm": "\"%s\"" % beside["text"]}, true)
	if card(id).get("by", "") == who:
		return _in_their_way(written["own"].get(id, {}))
	if is_detective(who) and card(id).get("by", "") == defendant and written["told"].has(id):
		# A detective is only repeating what they wrote down, so the follow-up is about the notes.
		var follow: Array = rules["replies"]["wrote"][written["told"].keys().find(id) % rules["replies"]["wrote"].size()]
		return spoken_by(who, _in_their_way(written["told"][id]).merged({"pin": follow[0], "firm": follow[1]}))
	return {}


## A detective's testimony is written once, for whoever is on the stand. This puts it in that detective's own words, where they have some.
func in_own_words(who: String, text: String) -> String:
	if not is_detective(who):
		return text
	if _own_words.is_empty():
		_own_words = Catalog.load_json(OWN_WORDS)
	return _own_words.get(who, {}).get(text, text)


func spoken_by(who: String, words: Dictionary) -> Dictionary:
	var out := words.duplicate()
	for part: String in ["say", "firm", "a", "text", "answer", "repaired"]:
		if out.get(part) is String:
			out[part] = in_own_words(who, out[part])
	return out


## Every prosecutor has their own way of asking. Somebody without words of their own for a question asks it the usual way.
func _in_their_way(words: Dictionary) -> Dictionary:
	return words.merged(words[by], true) if by != "" and words.has(by) else words


## One of the things a prosecutor says about any subject, in their own words if they have them.
func _phrase(kind: String, fill := {}, who := by) -> String:
	return str(rules["prosecutors"].get(who, {}).get("lines", {}).get(kind, rules["lines"][kind])).format(fill)


## Who speaks for the State when it speaks to the jury: the first of the two.
func lead() -> String:
	return "" if team.is_empty() else team[0]


## A witness answers a man with "sir" and a woman with "ma'am", whoever it is that asked. Somebody who says both is allowed to.
func _to(asker: String, text: String) -> String:
	if text.contains("sir") and text.contains("ma'am"):
		return text
	return _polite.sub(text, rules["prosecutors"].get(asker, {}).get("called", "sir"), true)


## Something a witness says when a question goes nowhere. They have their own ways of saying it, and don't use the same one twice until they run out.
func _reply(kind: String) -> String:
	var ways: Array = court["voices"].get("detective" if is_detective(witness) else witness, {}).get(kind, []) + rules["replies"][kind]
	var key := "%s:%s" % [witness, kind]
	_replies[key] = _replies.get(key, -1) + 1
	return in_own_words(witness, ways[_replies[key] % ways.size()])


func _exactly(id: String) -> String:
	var ways: Array = rules["prosecutors"].get(by, {}).get("lines", {}).get("exact", rules["lines"]["exact"])
	return ways[absi(id.hash()) % ways.size()]


## A finished comparison that settled something, for the lab to tell the jury about: {with, text}. Nothing if the other half has been kept out.
func _compared(id: String) -> Dictionary:
	for item: String in inv.reports:
		for report: Dictionary in inv.reports[item]:
			if report["with"] == "" or id not in [item, report["with"]]:
				continue
			var other: String = report["with"] if id == item else item
			if not kept_out.has(other) and Investigation.Forensics.finding(inv, item, report["test"], report["with"]).get("solid", false):
				return {"with": other, "text": report["text"]}
	return {}


## The exact words the prosecutor will say. A question never gives away the answer.
func line(verb: String, id: String, with := "") -> String:
	var ours := stage != "theirs"
	if verb == "small":
		return court["talk"].get("small", {}).get(by, {}).get("detective" if is_detective(witness) else witness, rules["prosecutors"][by]["small" if ours else "small_theirs"])
	if id == "basic" and verb != "confront":
		return _in_their_way(court["basic"]["detective" if is_detective(witness) else witness])["q" if verb == "ask" else "pin"]
	if is_claim(id):
		var own: Array = claim(id).get(by, [])  # an open question, and then one for each way out
		match verb:
			"ask": return own[0] if not own.is_empty() else claim(id)["open"][0]
			"pin":
				var open: Array = claim(id)["outs"]
				var at := mini(open.size() - int(outs.get(id, 0)), open.size() - 1)
				return own[at + 1] if own.size() > at + 1 else open[at][0]
			"confront":
				var told := _phrase("confront", {"recall": claim(id)["recall"]})
				return "%s %s" % [told, _held_up(with)] if with != "" else told
	if verb != "confront":
		return _asking(verb, id)
	if with == "":
		return _phrase("first")
	if with == id:
		return _phrase("said", {"you": court["talk"]["own"][id]["you"]}) if court["talk"]["own"].has(id) and card(id)["by"] == witness else _phrase("back", {"about": about(id)})
	if card(with).get("by", "") == witness:
		return _phrase("own", {"you": court["talk"]["own"][with]["you"]})
	return _phrase("raise", {"about": about(with)})


func _asking(verb: String, id: String) -> String:
	var info := card(id)
	var words := talk(witness, id)
	if not words.is_empty() and can_bring(witness, id):
		if verb == "ask":
			return words["ask"]
		return words["pin"] if heard.has(id) else "%s %s" % [words["ask"], _exactly(id)]
	if not words.is_empty():
		return words[verb]
	if court["talk"]["topics"].has(id):
		if id == witness:
			return _phrase("self" if verb == "ask" else "self_pin")
		return _in_their_way(court["talk"]["topics"][id])[verb]
	if info["kind"] == "statement":
		return _phrase("about" if verb == "ask" else "about_pin", {"who": title_of(info["by"]), "about": about(id)})
	if info["kind"] == "person":
		return _phrase("person" if verb == "ask" else "person_pin", {"who": info["title"]})
	return _phrase("show", {"name": address(witness), "show": shown(id)}) if verb == "ask" else _phrase("look", {"about": about(id)})


## What a thing looks like to somebody seeing it for the first time.
func shown(id: String) -> String:
	return court["talk"]["things"][id]["show"] if court["talk"]["things"].has(id) else about(id)


func _held_up(id: String) -> String:
	if is_claim(id):
		return _phrase("claim", {"short": claim(id)["short"]})
	var info := card(id)
	match info["kind"]:
		"statement":
			if info["by"] == witness:
				return _phrase("held_own", {"you": court["talk"]["own"][id]["you"]})
			return _phrase("held_other", {"who": title_of(info["by"]), "about": about(id)})
		"evidence", "record":
			return _phrase("held_thing", {"show": shown(id)})
	return _phrase("then", {"about": about(id)})


## Whether something points away from the defendant.
func points_away(id: String) -> bool:
	return data["support"][defendant].any(func(entry: Dictionary) -> bool: return entry["card"] == id and "exculpatory" in entry["rel"])


func charge_name() -> String:
	return "Not filed yet" if charge == "" else rules["charges"][charge]["name"]


func marks_left() -> Array:
	return marks.keys().filter(func(id: String) -> bool: return marks[id])


## Where one thing in the Case File stands in this trial.
func note(id: String) -> String:
	if kept_out.has(id):
		return "Kept out. The jury can't hear about this."
	if pre.served and pre.unsent.has(id):
		return "Held back. The defense hasn't been told." if pre.held.has(id) else "The defense hasn't been sent this."
	if broken.has(id):
		return "This fell apart in front of the jury."
	if standing.has(id):
		return "The jury has heard this from the defense%s." % (", and heard your answer" if standing[id].get("answered", false) else "")
	if heard.has(id):
		var state: Dictionary = heard[id]
		if state.get("limited", false):
			return "The jury may use this only to decide who to believe."
		if state.get("pinned", false):
			return "The jury has heard this, and it's pinned down."
		if state.get("shaken", false):
			return "The jury has heard this, and heard it questioned."
		if is_item(id) and not state.get("lab", false):
			return "The jury has seen this. Nobody has told them what the lab found."
		return "The jury has heard this."
	if taken_back(id):
		return "They've taken this back."
	if limited.has(id):
		return "Limited use. It can only show if a witness can be believed."
	return ""


func _total() -> int:
	return minds.leans().values().reduce(func(sum: int, value: int) -> int: return sum + value, 0) if not jury.is_empty() and not votes.has("first") else 0


# --- What happens before the openings, for the pretrial stages and the quick way into court ---


## Weeks pass between the arrest and the trial, so whatever the lab and Records still had comes in, for better or worse.
func catch_up() -> int:
	if _caught_up:
		return 0
	_caught_up = true
	var back := []
	back.append_array(inv.waiting_at_lab())
	for entry: Dictionary in inv.requests:
		back.append_array(learn(data["records"].get(entry["card"], {}).get("gives", [])))
	if not back.is_empty():
		_link(true, "The lab and Records finished after the arrest, so their results were ready for court.")
	return back.size()


func learn(ids: Array) -> Array:
	var fresh := []
	for id: String in ids:
		if data["cards"].has(id) and id not in case_file:
			case_file.append(id)
			fresh.append(id)
	return fresh


## What the defendant said after a threat, one entry for each half day it happened in: {block, by, pressed, cards: {statement: "hard", "pressed" or "soft"}}.
## A threat stops counting once somebody has reassured them. A hard one is personal, or landed hard.
## Somebody who was pressured into coming in, and was never read their rights, was pressed the whole time. Nothing said later changes how they got there.
func threatened() -> Array:
	var found := []
	var now := {}
	var threat := false
	var hard := false
	for entry: Dictionary in inv.people.get(defendant, {"log": []})["log"]:
		if now.get("block", -1) != entry["block"]:
			var came: Array = inv.court.get("voluntary", []).filter(func(visit: Dictionary) -> bool: return visit["person"] == defendant and visit["block"] == entry["block"] and visit["how"] == "pressure")
			now = {"block": entry["block"], "by": entry["by"] if came.is_empty() else came[0]["by"], "pressed": not came.is_empty(), "cards": {}}
			found.append(now)
			threat = false
			hard = false
		if entry["verb"] == "reassure":
			threat = false
		if entry["verb"] == "ask_in" and entry["how"] == "pressure":
			now["by"] = entry["by"]
			threat = true
		if entry["verb"] == "intimidate":
			if not threat and not now["pressed"]:
				now["by"] = entry["by"]
			threat = true
			hard = hard or inv.card(entry["card"])["kind"] == "personal" or inv.outcome(entry["by"], defendant, "intimidate") == "strong"
		if threat or now["pressed"]:
			for id: String in entry["gives"]:
				if data["cards"].get(id, {}).get("by", "") == defendant:
					now["cards"][id] = "hard" if threat and hard else "pressed" if now["pressed"] else "soft"
	return found.filter(func(talk_: Dictionary) -> bool: return not talk_["cards"].is_empty())


## Every time the police took the defendant in without probable cause.
func bad_arrests() -> Array:
	return (inv.released_from + [inv.arrest]).filter(func(one: Dictionary) -> bool: return one.get("person", "") == defendant and one.get("strength", "strong") == "" and one.has("free"))


## card -> "statement", "lineup" or "prints": what the police only have because of one of those arrests.
func from_bad_arrests() -> Dictionary:
	var out := {}
	for one: Dictionary in bad_arrests():
		var from: int = one["free"]
		var to: int = one.get("released", 1000)
		for entry: Dictionary in inv.people.get(defendant, {"log": []})["log"]:
			for id: String in entry.get("gives", []) if entry["block"] >= from and entry["block"] < to else []:
				# What they had already said before the arrest didn't come from it.
				if data["cards"].get(id, {}).get("by", "") == defendant and inv.first_words.get(id, entry)["block"] >= from:
					out[id] = "statement"
		for shown: Dictionary in inv.court["lineups"]:
			if shown["suspect"] == defendant and shown["in_person"] and shown["block"] >= from and shown["block"] < to:
				for id: String in shown.get("gives", []):
					if id in case_file:
						out[id] = "lineup"
		for item: String in inv.matches if one.get("prints", false) else {}:
			if inv.matches[item].get(defendant, -1) >= from and data["support"][defendant].any(func(entry: Dictionary) -> bool: return entry["card"] == item and "exculpatory" not in entry["rel"]):
				out[item] = "prints"
	return out


## What was said in a cell can at best be used to test the speaker. The State can take prints again, and a witness can point at somebody in the courtroom, if it answers.
func rule_on_arrest(cards: Dictionary, answered: bool) -> String:
	var out := 0
	for id: String in cards:
		if answered and cards[id] != "statement":
			continue
		out += 1
		if answered:
			limited[id] = "It came from an unlawful arrest."
		else:
			kept_out[id] = "It came from an unlawful arrest."
			limited.erase(id)
	if out == 0:
		_link(true, "The arrest was unlawful, but the State had another way to what came from it.")
	elif answered:
		_link(false, "The arrest was unlawful. The jury could use what %s said in custody only to decide who to believe." % title_of(defendant))
	else:
		_link(false, "The judge kept out what came from an unlawful arrest.")
	return "arrest_in" if out == 0 else "arrest_out" if not answered else "arrest_limited" if out == cards.size() else "arrest_some"


## A statement the judge has ruled on. One that's limited may only be used to test the speaker.
func rule_on_statement(id: String, ruling: String) -> void:
	match ruling:
		"threat_out":
			kept_out[id] = "That statement followed a threat."
			limited.erase(id)
			_link(false, "The judge kept out what %s said after a detective made a threat." % title_of(defendant))
		"threat_limited":
			if not kept_out.has(id):
				limited[id] = "It followed a threat."
				_link(false, "After a threat, the judge let the jury use some of what %s said only to decide if a witness could be believed." % title_of(defendant))
		"threat_in":
			_link(true, "The defense tried to keep out what %s said, and the judge let the jury hear it." % title_of(defendant))


## A search somebody agreed to. It was only as good as their reason for saying yes.
func rule_on_consent(finds: Array, holds: bool) -> void:
	if holds:
		_link(true, "The search was made with permission, and the judge let the jury hear what it found.")
		return
	for id: String in finds:
		kept_out[id] = "The permission for that search followed a threat."
	_link(false, "The search was thrown out. The person who agreed to it had just been threatened.")


## What was taken without being on the warrant. A search that has already been thrown out takes everything with it.
func rule_on_plain_view(finds: Array, stays: Array) -> void:
	var out: Array = finds.filter(func(id: String) -> bool: return id not in stays)
	for id: String in out:
		if not kept_out.has(id):
			kept_out[id] = "It wasn't on the warrant, and it wasn't in plain view."
	if out.is_empty():
		if finds.any(func(id: String) -> bool: return not kept_out.has(id)):
			_link(true, "Something the detectives took wasn't on the warrant. It was in plain view, and the judge let the jury hear about it.")
	else:
		_link(false, "The judge kept out something the detectives took. It wasn't on the warrant, and it wasn't in plain view.")


## Somebody picked a face they already knew.
func rule_on_photographs(id: String, holds: bool) -> void:
	if holds:
		_link(true, "The defense tried to keep out the photograph %s picked, and the judge let the jury hear about it." % title_of(card(id)["by"]))
		return
	kept_out[id] = "She already knew the face she picked."
	_link(false, "The judge kept out the photograph %s picked. It was a face they already knew." % title_of(card(id)["by"]))


## A search loses what it found if its affidavit wouldn't stand up without its mistakes.
func rule_on_search(finds: Array, holds: bool) -> void:
	if holds:
		_link(true, "The search warrant held up, so the jury could hear what it found.")
		return
	for id: String in finds:
		kept_out[id] = "The affidavit for that search left things out."
	_link(false, "The search was thrown out. Its affidavit didn't stand up once everything was read back into it.")


## The affidavit as a careful judge would read it now: only what was true, with what it left out put back.
func warrant_strength(place: String) -> int:
	var total := 0
	for old: Dictionary in inv.submitted:
		if old["kind"] != "search" or old["place"] != place or not old["approved"]:
			continue
		var cards := {}
		for line_: Dictionary in old["draft"]["lines"]:
			if line_["in"] and line_["rel"] != "location" and not kept_out.has(line_["card"]):
				cards[line_["card"]] = true
		var best := {}
		for entry: Dictionary in data["support"][defendant]:
			var id: String = entry["card"]
			var away: bool = "exculpatory" in entry["rel"]
			if away and id not in inv.court["left_out"] or not away and not cards.has(id):
				continue
			var late: bool = is_item(id) and inv.results.get(id, 99) > old["block"]
			var value: int = entry.get("seen", 0) if late else entry.get("lab", entry.get("seen", 0))
			best[entry.get("same", id)] = -value if away else maxi(value, best.get(entry.get("same", id), 0))
		total = maxi(total, best.values().reduce(func(sum: int, value: int) -> int: return sum + value, 0))
	return total


## The most serious charge the file supports if none has been filed, a place in the story for everything worth showing, three witnesses, and two subjects ready for each.
func _lay_out() -> void:
	charge = filed if filed != "" else "theft"
	for id: String in ["robbery", "armed"] if filed == "" else []:
		if rules["charges"][id]["parts"].all(func(part: String) -> bool: return part == "identity" or court["parts_of_charge"][part].any(func(c: String) -> bool: return c in case_file and not kept_out.has(c))):
			charge = id
	filed = charge
	var pieces := []
	var values := {}
	for entry: Dictionary in data["support"][defendant]:
		var id: String = entry["card"]
		var value: int = entry.get("lab", entry.get("seen", 0))
		if id in case_file and not kept_out.has(id) and not limited.has(id) and value > 0 and "exculpatory" not in entry["rel"]:
			var who := _best_for(id)
			if who != "":
				pieces.append({"card": id, "witness": who, "value": value})
	for id: String in court["basic_crime"]:
		if id in case_file:
			pieces.append({"card": id, "witness": card(id)["by"], "value": 3})
	for piece: Dictionary in pieces:
		values[piece["witness"]] = values.get(piece["witness"], 0) + piece["value"]
	var first: String = card(court["basic_crime"][0])["by"]
	order = values.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return values[a] > values[b] or values[a] == values[b] and a < b)
	order.erase(first)
	order.push_front(first)
	order = order.slice(0, int(rules["witnesses"]))
	pieces.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["value"] > b["value"] or a["value"] == b["value"] and a["card"] < b["card"])
	for part: String in rules["order"]:
		plan[part] = pieces.filter(func(piece: Dictionary) -> bool: return part_of(piece["card"]) == part and piece["witness"] in order)
	for who: String in order:
		var best: Array = pieces.filter(func(piece: Dictionary) -> bool: return piece["witness"] == who and piece["card"] not in court["basic_crime"])
		ready[who] = best.slice(0, int(rules["subjects"])).map(func(piece: Dictionary) -> String: return piece["card"])
		# Somebody with little to prove is still gone over on what they saw.
		for part: String in ["crime", "in", "away"]:
			for id: String in court["fits"][part]:
				if ready[who].size() < int(rules["subjects"]) and id in case_file and id not in ready[who] and id not in court["basic_crime"] and card(id).get("by", "") == who and can_bring(who, id) and not _helps_them(id):
					ready[who].append(id)
	var weights := {}
	for part: String in rules["order"]:
		weights[part] = plan[part].reduce(func(sum: int, piece: Dictionary) -> int: return sum + int(piece["value"]), 0)
	var ranked: Array = rules["order"].filter(func(part: String) -> bool: return weights[part] > 0)
	ranked.sort_custom(func(a: String, b: String) -> bool: return weights[a] > weights[b])
	ranked = ranked.slice(0, int(rules["promises"]))
	promises = rules["order"].filter(func(part: String) -> bool: return part in ranked)


## Nothing the office would raise by itself: it points somewhere else, it was kept out, or the witness isn't sure of it.
func _helps_them(id: String) -> bool:
	for person: String in data["support"]:
		if person != defendant and data["support"][person].any(func(entry: Dictionary) -> bool: return entry["card"] == id and "exculpatory" not in entry["rel"]):
			return true
	return points_away(id) or kept_out.has(id) or court["unsure"].has(id)


func _best_for(id: String) -> String:
	var info := card(id)
	if info["kind"] == "statement" and info["by"] != defendant:
		return info["by"] if can_bring(info["by"], id) and info["by"] in could_call() else ""
	if is_item(id):
		return LAB
	return inv.setup["detectives"][0] if info["kind"] in ["statement", "record", "evidence"] else ""


## The quick way into court skips jury selection, and takes the first six people.
func seat_jury(pick := false) -> void:
	var dice := RngStream.new(int(inv.setup["seed"]) + commands.size(), "six:" + defendant + str(case_file.size()))
	var pool: Array = rules["jurors"].duplicate()
	while jury.size() < rules["seats"]:
		jury.append(pool.pop_at(dice.below(pool.size())) if pick else pool.pop_front())


## Straight into court, without the pretrial stages.
func _begin(two: Array, choose: bool) -> String:
	if stage not in ["charge", "handoff"]:
		return "the trial has begun"
	var was := stage
	stage = "handoff"
	var error: String = pre.apply({"type": "team", "team": two})
	if error != "":
		stage = was
		return error
	catch_up()
	pre.skip()
	defense = Defense.new(self)
	_lay_out()
	if choose:
		call_the_panel()
		return ""
	seat_jury()
	stage = "openings"
	return ""


## Ten people take their seats, and the lawyers get to know them a little.
func call_the_panel() -> void:
	log = []
	selection = Selection.new(self)
	stage = "selection"


## What somebody in the jury box has said about themselves so far.
func said_in_selection(id: String) -> Array:
	return [] if selection == null else selection.answers.get(id, [])


func _openings_done() -> String:
	if stage != "openings":
		return "not now"
	their_opening_waits = defense.waits
	stage = "state"
	return ""


# --- The State's case ---


func _reorder(id: String, to: int) -> String:
	if stage != "state" or id not in could_call() or id in called:
		return "they can't be moved"
	if id in order:
		order.erase(id)
	elif called.size() + order.filter(func(who: String) -> bool: return who not in called).size() >= rules["witnesses"]:
		return "take somebody off the list first"
	if to >= 0:
		order.insert(clampi(to, 0, order.size()), id)
	return ""


func can_call_more() -> bool:
	return called.size() < rules["witnesses"]


func _call(id: String, who: String, subject := "") -> String:
	if stage != "state" or rested:
		return "you can't call anyone now"
	if id not in could_call() or id in called:
		return "you can't call them"
	if not can_call_more():
		return "the judge has heard enough witnesses"
	if who not in team:
		return "choose who asks the questions"
	if subject != "":
		if pre.place_problem(subject) != "" or not can_bring(id, subject):
			return "choose something this witness can tell the jury"
		first_question[id] = subject
	called.append(id)
	if id not in order:
		order.append(id)
	by = who
	stage = "stand"
	_swear(id)
	return ""


func _swear(id: String) -> void:
	witness = id
	warnings = 0
	guard_down = false
	var start: int = data["people"][id]["patience"] + 2 if data["people"].has(id) else rules["composure"]
	if inv.court["threats"].any(func(threat: Dictionary) -> bool: return threat["person"] == id):
		start -= int(rules["threatened"])
	if not ready.get(id, []).is_empty():
		start += int(rules["prepared"])
	nerves[id] = start
	nerves_before[id] = start
	log = []
	_note(id, "", "%s swears to tell the truth. %s" % [title_of(id), in_own_words(id, court["look"].get("detective" if is_detective(id) else id, ""))])


func say_problem(verb: String, id: String, with := "") -> String:
	if stage not in ["stand", "theirs"]:
		return "nobody is on the stand"
	if verb not in VERBS:
		return "unknown action"
	if nerves[witness] <= 0:
		return "the judge has let them go"
	if warnings >= rules["warnings"]:
		return "the judge won't hear any more with this witness"
	if verb == "small":
		return ""
	if id == "basic":
		return "" if stage == "stand" else "ask about something they said"
	if is_claim(id):
		if stage != "theirs" or id not in claims_made:
			return "they haven't said that"
	elif id not in case_file:
		return "it isn't in the Case File"
	if verb == "confront" and (with == "" or not is_claim(with) and with not in case_file or is_claim(with) and not standing.has(with)):
		return "choose something to hold up"
	return ""


func _say(verb: String, id: String, with: String) -> String:
	var problem := say_problem(verb, id, with)
	if problem != "":
		return problem
	log = []
	var said := line(verb, id, with)
	var key := _key(verb, id, with)
	nerves_before[witness] = nerves[witness]
	attention_before = attention
	if asked.has(key) and not (changed.has(witness) and changed[witness] == id):
		_spend(rules["cost"]["stop"])
		_says(by, said)
		_says("lawyer", "Objection. Asked and answered.")
		_says("judge", rules["judge"]["asked"])
		return ""
	for raised: String in [id, with]:
		if kept_out.has(raised) and verb != "small":
			return _raise_kept_out(raised, said)
	asked[key] = true
	_spend(rules["cost"]["ready" if is_ready(id) or verb == "small" else "loose"])
	if stage == "theirs" and is_claim(id) and verb != "small":
		match verb:
			"ask": _open_question(id, said)
			"pin": _close_out(id, said)
			"confront": _put_to(id, with, said)
	elif verb == "small":
		_chat(said)
	elif verb == "confront":
		_raise_first(id, with, said)
	elif id == "basic":
		_introduce(verb, said)
	else:
		_question(verb, id, said)
	nerves[witness] = maxi(0, nerves[witness])
	_read_faces()
	if nerves[witness] <= 0:
		_note("judge", "", rules["judge"]["step_down"])
	return ""


func _key(verb: String, id: String, with: String) -> String:
	var key := "%s:%s:%s:%s" % [witness, verb, "" if verb == "small" else id, with]
	return key + str(maxi(1, int(outs.get(id, 0)))) if is_claim(id) and verb == "pin" else key


## Whether these exact words have been said to this witness.
func already(verb: String, id: String, with := "") -> bool:
	return asked.has(_key(verb, id, with)) and not (changed.has(witness) and changed[witness] == id)


func repair_line(id: String) -> String:
	return _phrase("repair", {"name": address(witness), "about": about(id)})


## The question for a rebuttal witness, who hasn't been sworn in yet while the player is still choosing.
func rebuttal_line(id: String, with: String, who: String) -> String:
	return "%s, the defense says %s. %s" % [address(who), claim(id)["short"], talk(who, with).get("ask", "What can you tell us about that?")]


func _spend(cost: int) -> void:
	attention = maxi(0, attention - cost)


func _shake_nerves(kind: String) -> void:
	nerves[witness] -= int(rules["nerves"][kind])


func _hear(id: String, extra := {}) -> void:
	learn([id])
	var state: Dictionary = heard.get_or_add(id, {})
	if attention <= 0 and state.is_empty():
		state["tired"] = true
	if limited.has(id):
		state["limited"] = true
	if not is_item(id):
		state["lab"] = true
	state.merge(extra, true)


func _introduce(verb: String, said: String) -> void:
	var info := spoken_by(witness, court["basic"]["detective" if is_detective(witness) else witness])
	if verb != "ask":
		_note(witness, said, info["firm"])
		if verb == "pin":
			for id: String in info["gives"]:
				if heard.has(id):
					heard[id]["pinned"] = true
		return
	for id: String in info["gives"]:
		_hear(id)
	_moment = "%s told the jury who they are, and why they came" % title_of(witness)
	_note(witness, said, info["a"], _told(info["gives"]), "good" if not info["gives"].is_empty() else "")


func _told(ids: Array) -> String:
	return "" if ids.is_empty() else "The jury has heard: %s" % ", ".join(ids.map(func(id: String) -> String: return card(id)["title"]))


## The State's own witness tells the jury what they know.
func _question(verb: String, id: String, said: String) -> void:
	var info := card(id)
	var words: Dictionary = rules["replies"]
	if can_bring(witness, id):
		if verb == "pin" and heard.has(id):
			_pin_down(id, said)
			return
		var change := _change_for(id)
		if not change.is_empty() and changed.get(witness, "") != id:
			changed[witness] = id
			settled[change["id"]] = false
			_shake_nerves("loose")
			_note(witness, said, change["text"], "That isn't what they told the detectives", "bad")
			_moment = "%s told a different story on the stand. %s" % [title_of(witness), change["why"]]
			if change["cause"] == "threat":
				_link(false, "%s, and it showed on the stand." % change["why"])
			return
		if changed.get(witness, "") == id:
			_note(witness, said, words["firm"], "The answer hasn't changed back", "bad")
			return
		var loose: bool = not is_ready(id) and stage == "stand" and witness != LAB and not is_detective(witness)
		_hear(id, {"lab": witness == LAB or not is_item(id)}.merged({"loose": true} if loose else {}))
		var text := _testimony(id)
		if loose:
			_shake_nerves("loose")
			if text.begins_with("\""):
				text = str(words["loose"][asked.size() % words["loose"].size()]) + text.trim_prefix("\"")
		_moment = "%s told the jury: %s" % [title_of(witness), card(id)["title"]]
		_note(witness, said, text, _told([id]), "good")
		if verb == "pin":
			heard[id]["pinned"] = not _unsure(id)
		return
	if info["kind"] == "statement":
		if info["by"] == witness:
			_note(witness, said, words["taken_back"])
			return
		warnings += 1
		_objection(by, said, "hearsay", rules["judge"]["hearsay"].format({"who": title_of(info["by"])}), "They can't repeat what somebody else told them", "bad")
		return
	# Any other subject opens whatever they know about it, including things the detectives never asked.
	var gives := _knows(verb, id)
	if gives.is_empty():
		_shake_nerves("loose")
		_note(witness, said, _reply("not_theirs" if info["kind"] in ["evidence", "record"] else "nothing"))
		return
	var fresh: Array = gives.filter(func(got: String) -> bool: return got not in case_file)
	for got: String in gives:
		_hear(got, {"loose": true})
	_moment = "You went off script with %s: %s" % [title_of(witness), ", ".join(gives.map(func(got: String) -> String: return card(got)["title"]))]
	_note(witness, said, _together(gives.map(_testimony)), "Nobody had told you that. The jury has heard it now" if not fresh.is_empty() else _told(gives), "" if not fresh.is_empty() else "good")
	if not fresh.is_empty():
		_link(false, "The jury heard something the detectives never asked about: %s." % ", ".join(fresh.map(func(got: String) -> String: return card(got)["title"])))


func _testimony(id: String) -> String:
	var written := talk(witness, id)
	if not written.is_empty():
		return written["say"]
	var info := card(id)
	return "\"%s\"" % (lab_says(id) if is_item(id) and witness == LAB else info["text"])


## Several answers in one breath.
func _together(answers: Array) -> String:
	return " ".join(answers).replace("\" \"", " ")


## Somebody can be unsure of what they said themselves. A detective reading it back from the notes isn't.
func _unsure(id: String) -> bool:
	return court["unsure"].has(id) and card(id).get("by", "") == witness


## What this person would say on a subject. It comes from the same answers they would give a detective.
func _knows(verb: String, id: String) -> Array:
	var gives := []
	for option: Dictionary in Investigation.Exchanges.answers(data["people"].get(witness, {}), witness, verb, id):
		if not would_say(option.get("when", {})):
			continue
		gives = option["gives"]
		break
	return gives.filter(func(c: String) -> bool: return data["cards"].has(c) and card(c).get("by", "") == witness and not taken_back(c) and not heard.has(c) and not kept_out.has(c))


## Whether an answer written for the detectives still fits once there has been an arrest. Nobody is in custody or on the telephone, and nobody is counting visits.
func would_say(when: Dictionary) -> bool:
	if when.has("flag") or when.get("custody", false) or when.get("phone", false):
		return false
	if when.has("has") and not when["has"].any(func(id: String) -> bool: return id in case_file):
		return false
	return when.get("all", []).all(func(id: String) -> bool: return id in case_file) and not when.get("lacks", []).any(func(id: String) -> bool: return id in case_file)


## An answer changes only for a reason: a threat, or a hard subject nobody prepared them for.
func _change_for(id: String) -> Dictionary:
	if stage != "stand":
		return {}
	for change: Dictionary in court["changes"]:
		if change["who"] != witness or id not in change["cards"] or settled.get(change["id"], false) or changed.has(witness) and changed[witness] != id:
			continue
		if change["cause"] == "threat" and inv.court["threats"].any(func(threat: Dictionary) -> bool: return threat["person"] == witness) or change["cause"] == "unready" and not is_ready(id):
			return change
	return {}


func _pin_down(id: String, said: String) -> void:
	_shake_nerves("pin")
	if _unsure(id):
		_shake_nerves("unsure")
		heard[id]["shaken"] = true
		_moment = "You pressed %s on something they weren't sure of" % title_of(witness)
		_note(witness, said, court["unsure"][id], "They weren't sure, and now the jury knows it", "bad")
		return
	heard[id]["pinned"] = true
	heard[id].erase("shaken")
	_moment = "%s stood by it: %s" % [title_of(witness), card(id)["title"]]
	_note(witness, said, talk(witness, id).get("firm", rules["replies"]["pinned"][0]), "It's exact now, and hard to shake", "good")


## Confront your own witness: with what they said before, if they've changed it, or with a weak spot, before the defense gets to it.
func _raise_first(id: String, with: String, said: String) -> void:
	_shake_nerves("confront")
	if changed.get(witness, "") != "" and with == changed[witness]:
		for change: Dictionary in court["changes"]:
			if change["who"] == witness and settled.get(change["id"], true) == false:
				settled[change["id"]] = true
				trust -= 1
				changed.erase(witness)
				_hear(with)
				_moment = "You held %s to what they had said before" % title_of(witness)
				_note(witness, said, change["held"], "The jury has the first version now. It didn't enjoy watching you get it", "")
				return
	for spot: Dictionary in court["weak"].get("detective" if is_detective(witness) else witness, []):
		if with in spot["with"] and spot["blunts"].any(func(what: String) -> bool: return what not in blunted):
			blunted.append_array(spot["blunts"])
			_moment = "You raised %s's weak spot before the defense could" % title_of(witness)
			_note(witness, said, in_own_words(witness, spot["text"]), spot["why"], "good")
			return
	trust -= 1
	_moment = "You challenged your own witness, and nobody could see why"
	_note(witness, said, _reply("own_miss"), "The jury wonders whose side you're on", "bad")


func _chat(said: String) -> void:
	var who := witness
	var info: Dictionary = data["people"].get(who, court["special"].get(who, {"type": "steady", "tags": ["professional"]}))
	var row: Dictionary = rules["match"]["small"][rules["prosecutors"][by]["personality"]]
	var how: String = row.get(info["type"], row.get("default", "weak"))
	for tag: String in info["tags"]:
		how = row.get(tag, how)
	if stage == "theirs":
		guard_down = guard_down or how != "weak"
		_note(who, said, rules["replies"]["guard" if how != "weak" else "guard_weak"].format({"lawyer": lawyer()["short"]}))
		return
	nerves[who] += int(rules["calm"][how])
	if how != "weak" and changed.has(who):
		# Once they've settled, they can find their way back to it by themselves.
		for change: Dictionary in court["changes"]:
			if change["who"] == who and settled.get(change["id"], true) == false:
				settled[change["id"]] = true
				asked.erase("%s:ask:%s:" % [who, changed[who]])
		changed.erase(who)
	_note(who, said, _reply("soothed" if how != "weak" else "stiff"))


## Something the judge has kept out: a warning the first time, and no jury the second.
func _raise_kept_out(id: String, said: String) -> String:
	strikes += 1
	var last := strikes > 1
	if not last:
		trust -= 2
		warnings += 1
		_moment = "You raised something the judge had kept out"
	_says(by, said)
	_says("lawyer", "Objection. May we be heard, Your Honor?")
	_says("judge", rules["judge"]["chambers"], "The jury will wonder what it wasn't told", "bad")
	_into_chambers("kept_out", "lawyer", "mistrial" if last else stage)
	chamber["ruling"] = str(rules["chambers"]["kept_out"]["last" if last else "warning"]).format({"why": kept_out[id]})
	chamber["tone"] = "bad"
	return ""


## An argument the jury shouldn't hear. Everybody goes to the judge's office, and `then` is where the trial picks up again.
func _into_chambers(kind: String, from: String, then: String) -> void:
	var words: Dictionary = rules["chambers"][kind]
	var part: String = words.get("missing", {}).get(lacking, "")
	chamber = {"kind": kind, "from": from, "said": str(words[from]).format({"part": part, "lawyer": lawyer()["short"]}), "judge": words.get("ask", ""), "ruling": "", "tone": "", "then": then}
	stage = "chambers"


func _leave_chambers() -> String:
	if stage != "chambers" or chamber["ruling"] == "":
		return "the judge isn't finished"
	var then: String = chamber["then"]
	if then != "dismissed":
		log = []
	chamber = {}
	match then:
		"dismissed": return end("dismissed")
		"mistrial": return _nobody_won("mistrial")
		"defense": _start_defense()
		_:
			stage = then
			if witness != "":
				_says("judge", rules["chambers"]["back"])
	return ""


func _pass() -> String:
	if stage == "theirs":
		return _next_defense_witness()
	if stage != "stand":
		return "no witness is on the stand"
	log = []
	landed = []
	questions_left = []
	for ask: Dictionary in defense.questions(witness):
		if questions_left.size() >= int(lawyer()["questions"]):
			break
		if ask["id"] in blunted:
			asked["cross:" + ask["id"]] = true
			_note("lawyer", ask["text"], "\"I've already told them that.\" There isn't much to add.", "You raised it first", "good")
		else:
			questions_left.append(ask)
	if questions_left.is_empty():
		if log.is_empty():
			_note("lawyer", "No questions, Your Honor.", "")
		_witness_leaves()
	else:
		stage = "cross"
	return ""


## The question the defense has just asked. Nobody has answered it yet.
func pending() -> Dictionary:
	if stage == "cross":
		return questions_left[0]
	return steps[0] if stage == "direct" else {}


func _object(ground: String) -> String:
	if stage not in ["cross", "direct"]:
		return "there's nothing to object to"
	if not rules["objections"].has(ground):
		return "choose a ground"
	if warnings >= rules["warnings"]:
		return "the judge won't hear another objection from you"
	log = []
	var ask := pending()
	if ask.get("objection", "") == ground:
		if stage == "cross":
			asked["cross:" + ask["id"]] = true
			questions_left.pop_front()
			_moment = "You stopped a question the jury shouldn't have heard answered"
			_objection("lawyer", ask["text"], ground, rules["judge"]["sustained"], "The jury never hears the answer", "good")
			_next_question()
		else:
			_objection("lawyer", ask["text"], ground, rules["judge"]["rephrase"], "The lawyer has to ask it properly", "good")
			ask["objection"] = ""
			ask["text"] = ask["again"]
			ask["weak"] = true
		return ""
	warnings += 1
	_objection("lawyer", ask["text"], ground, rules["judge"]["overruled"][mini(warnings, 3) - 1], "That question was allowed", "bad")
	var before := log.size()
	_land()
	if log.size() > before and log[before]["said"] == ask["text"]:
		log[before]["said"] = ""  # the question has just been read out
	return ""


func _allow() -> String:
	if stage not in ["cross", "direct"]:
		return "nobody is waiting on you"
	log = []
	_land()
	return ""


func _land() -> void:
	if stage == "direct":
		_direct_answer()
		return
	var ask: Dictionary = questions_left.pop_front()
	landed.append(ask)
	asked["cross:" + ask["id"]] = true
	attention_before = attention
	_spend(rules["cost"]["ready"])
	nerves_before[witness] = nerves[witness]
	nerves[witness] = maxi(0, nerves[witness] - int(rules["nerves"]["cross"]))
	trust += int(ask.get("trust", 0))
	if ask.has("hidden"):
		pre.comes_out(ask["hidden"])
		learn([ask["hidden"]])
	for id: String in ask.get("shakes", []):
		if heard.has(id) and not heard[id].get("pinned", false):
			heard[id]["shaken"] = true
	var told := []
	for id: String in ask.get("admits", []):
		if not standing.has(id):
			standing[id] = {}
			told.append(id)
	if ask.has("mark"):
		marks[ask["mark"]] = true
		_link(false, ask["moment"] + ".")
	_moment = ask.get("moment", "The defense got this out of %s: %s" % [title_of(witness), claim(ask["admits"][0])["short"]] if ask.has("admits") else "You let the defense ask %s something improper" % title_of(witness))
	_note("lawyer", ask["text"], ask["answer"], _told(told), "bad")
	_read_faces()
	_next_question()
	if ask.has("hidden"):
		_into_chambers("held", "lawyer", stage)
		chamber["ruling"] = rules["chambers"]["held"]["judge"]
		chamber["tone"] = "bad"


func _next_question() -> void:
	if not questions_left.is_empty():
		return
	if landed.is_empty() or nerves[witness] <= 0:
		_witness_leaves()
	else:
		stage = "repair"


## One question, only about something the defense raised. An empty card lets the witness go.
func _repair(id: String) -> String:
	if stage != "repair":
		return "the witness has gone"
	if id != "" and (id not in case_file or kept_out.has(id)):
		return "it can't be used"
	log = []
	if id == "":
		_note(witness, "Nothing further, Your Honor.", "")
		_witness_leaves()
		return ""
	var said := repair_line(id)
	for ask: Dictionary in landed:
		if id not in ask["repair"]:
			continue
		for claim_: String in ask.get("admits", []):
			standing[claim_]["answered"] = true
		for shaken: String in ask.get("shakes", []):
			if heard.has(shaken):
				heard[shaken].erase("shaken")
		if can_bring(witness, id) and not heard.has(id):
			_hear(id)
		_moment = "You repaired what the defense did to %s" % title_of(witness)
		_note(witness, said, ask["repaired"], "That answered it", "good")
		_witness_leaves()
		return ""
	_moment = ""
	_note(witness, said, _reply("no_answer"), "It doesn't answer what the defense raised", "bad")
	_witness_leaves()
	return ""


func _witness_leaves() -> void:
	_excuse(witness)
	changed.erase(witness)
	witness = ""
	claims_made = []
	_read_faces()
	if rested:
		stage = "rebuttal" if rebuttal_open() else "closing"
	elif not recessed and called.size() >= int(rules["recess_after"]):
		stage = "recess"
	else:
		stage = "state"


## Only the judge lets a witness go.
func _excuse(who: String) -> void:
	_says("judge", str(rules["replies"]["excused"]).format({"name": address(who)}))


## Something a lawyer or the judge says that isn't a question to the witness.
func _says(from: String, words: String, tag := "", tone := "") -> void:
	log.append({"who": "judge" if from == "judge" else witness, "from": from, "said": words, "text": "", "tag": tag, "tone": tone})


## A question, the other side's objection to it, and what the judge decides.
func _objection(from: String, question: String, ground: String, ruling: String, tag: String, tone: String) -> void:
	_says(from, question)
	_says(by if from == "lawyer" else "lawyer", "Objection. %s." % rules["objections"][ground]["name"])
	_says("judge", ruling, tag, tone)


func _read_faces() -> void:
	face = ""
	if jury.is_empty() or team.is_empty():
		return
	var now := minds.leans()
	# The one who isn't asking watches the jury, and says it their own way.
	var ways: Dictionary = rules["prosecutors"][watcher()].get("faces", rules["faces"])
	var lines: Array = ways["none"]
	var who := ""
	var most := 0
	for id: String in now:
		var moved: int = now[id] - int(_leans_before.get(id, now[id]))
		if absi(moved) > absi(most):
			most = moved
			who = id
	_leans_before = now
	if attention <= 2:
		lines = ways["tired"]
	elif who != "":
		lines = ways["good" if most > 0 else "bad"]
	face = str(lines[(asked.size() + called.size()) % lines.size()]).format({"name": title_of(who).get_slice(" ", 0) if who != "" else "", "who": title_of(defendant).get_slice(" ", 1)})


# --- The lunch recess ---


## Time for one thing: get somebody ready, ask Records about something, or prepare for one of the defense's witnesses.
func _recess(c: Dictionary) -> String:
	if stage != "recess":
		return "court is in session"
	log = []
	match c["task"]:
		"prepare":
			var who: String = c["witness"]
			var chosen: Array = c["subjects"]
			if who not in could_call() or who in called or chosen.is_empty() or chosen.size() > rules["subjects"] or not chosen.all(func(id: String) -> bool: return id in case_file and can_bring(who, id) and not kept_out.has(id)):
				return "choose somebody who hasn't testified, and up to two subjects"
			ready[who] = chosen.duplicate()
			_note(who, "", "You go over it with %s in the hallway, twice." % title_of(who))
		"cross":
			if c["witness"] not in expected():
				return "they aren't on the defense's list"
			ready_cross.append(c["witness"])
			_note("", "", "You eat at the table and write out questions for %s." % title_of(c["witness"]))
		"records":
			var id: String = c["card"]
			if records_problem(id) != "":
				return records_problem(id)
			asked["records:" + id] = true
			var fresh := learn(data["records"].get(id, {}).get("gives", []))
			for got: String in fresh:
				if court["forbidden"].has(got):
					kept_out[got] = court["forbidden"][got]
			_note("records", "", "Records calls back before the hour is up. %s" % (" ".join(fresh.map(func(got: String) -> String: return card(got)["text"])) if not fresh.is_empty() else "There's nothing new on file."))
		"none":
			_note("", "", "You eat lunch on the courthouse steps.")
		_:
			return "choose one thing"
	recessed = true
	attention = rules["attention"]
	attention_before = attention
	stage = "state"
	return ""


func records_problem(id: String) -> String:
	if id not in case_file or card(id)["kind"] not in ["person", "statement"]:
		return "Records can look up a person, or something somebody said"
	return "Records has answered that" if inv.requested.has(id) or asked.has("records:" + id) else ""


## Whoever is on the defense's list. The defendant may testify, and nobody has to say if they will.
func expected() -> Array:
	return defense.witnesses.map(func(info: Dictionary) -> String: return info["id"]) + [defendant]


# --- The State rests ---


func _rest() -> String:
	if stage != "state" or called.is_empty():
		return "finish with this witness first"
	log = []
	rested = true
	lacking = _missing_part()
	if lacking != "":
		# If the defense misses it, the judge doesn't.
		_into_chambers("proof", "judge" if lacking in lawyer().get("misses", []) else "lawyer", "")
	else:
		_start_defense()
	return ""


func _missing_part() -> String:
	for part: String in rules["charges"][charge]["parts"]:
		if part not in let_through and not covered(part):
			return part
	return ""


## A check on what reached the record. It says nothing about how a juror will vote.
func covered(part: String) -> bool:
	if part == "identity":
		return minds.tie() >= int(rules["tie"])
	return court["parts_of_charge"][part].any(func(id: String) -> bool: return heard.has(id))


func on_record(part: String) -> Array:
	return heard.keys().filter(func(id: String) -> bool:
		return id in court["parts_of_charge"].get(part, []) or _comes_close(part, id))


## Something the jury heard that comes close to proving a part, without anybody having said it.
func _comes_close(part: String, id: String) -> bool:
	if not heard.has(id):
		return false
	if part != "identity":
		return id in court["inferred"].get(part, [])
	return data["support"][defendant].any(func(entry: Dictionary) -> bool:
		return entry["card"] == id and "exculpatory" not in entry["rel"] and entry["rel"].any(func(rel: String) -> bool: return rel in rules["tie_relations"]) and int(entry.get("lab" if heard[id].get("lab", false) else "seen", entry.get("seen", 0))) > 0)


## You may point to something the jury has heard. The judge has read the same record.
func _answer_judge(id: String) -> String:
	if stage != "chambers" or chamber["ruling"] != "":
		return "nobody has asked"
	if id != "" and not heard.has(id):
		return "the jury hasn't heard that"
	var words: Dictionary = rules["chambers"]["proof"]
	if id != "" and _comes_close(lacking, id):
		let_through.append(lacking)
		_moment = "The judge let the jury decide something you had barely proved"
		var next := _missing_part()
		if next == "":
			chamber.merge({"ruling": words["thin"], "tone": "good", "then": "defense"}, true)
			return ""
		lacking = next
	while lacking != "identity" and rules["charges"][charge].has("lighter"):
		charge = rules["charges"][charge]["lighter"]
		lacking = _missing_part()
		if lacking == "":
			_moment = "You charged more than you proved"
			chamber.merge({"ruling": str(words["less"]).format({"charge": rules["charges"][charge]["short"]}), "tone": "bad", "then": "defense"}, true)
			return ""
	chamber.merge({"ruling": words["gone"], "tone": "bad", "then": "dismissed"}, true)
	# The wrap-up says which part it was.
	_note("judge", "", "The State never proved one part of the charge: %s." % (rules["part_names"][lacking].left(1).to_lower() + rules["part_names"][lacking].substr(1)), "", "bad")
	return ""


# --- The defense's case ---


## A defense that put off its opening has heard the State's whole case by now, and can still choose what to tell.
func _start_defense() -> void:
	attention = maxi(attention, int(rules["attention"]) / 2)
	attention_before = attention
	if their_opening_waits:
		defense.choose_again()
		stage = "their_opening"
		return
	_call_their_witnesses()


func _their_opening_done() -> String:
	if stage != "their_opening":
		return "not now"
	their_opening_waits = false
	opened_late = true
	_call_their_witnesses()
	return ""


func _call_their_witnesses() -> void:
	defense_queue = defense.witnesses.duplicate(true)
	if defense.client_testifies():
		defense_queue.append({"id": defendant, "claims": defense.own.duplicate()})
	_next_defense_witness()


func _next_defense_witness() -> String:
	log = []
	witness = ""
	claims_made = []
	if defense_queue.is_empty():
		stage = "rebuttal" if rebuttal_open() else "closing"
		_read_faces()
		return ""
	var next: Dictionary = defense_queue.pop_front()
	by = team[0]
	_swear(next["id"])
	if next["id"] != defendant:
		defense_evidence = true
	steps = []
	for id: String in next["claims"]:
		# A lawyer who has a friendly witness leads them, now and then. The question can be stopped, and then has to be asked properly.
		var improper: bool = steps.size() == 1 or next["claims"].size() == 1
		steps.append({"id": id, "text": claim(id)["lead"] if improper else claim(id)["ask"], "again": claim(id)["ask"], "objection": "leading" if improper else "", "weak": false})
	stage = "direct"
	return ""


func _direct_answer() -> void:
	var step: Dictionary = steps.pop_front()
	var id: String = step["id"]
	standing[id] = {"weak": step["weak"], "by": witness}
	claims_made.append(id)
	# Whatever the detectives already got them to commit to starts out closed off.
	outs[id] = 0 if claim(id)["told"].any(_was_pinned) else claim(id)["outs"].size()
	if outs[id] == 0:
		_link(true, "The detectives had pinned this down: %s. There was no way around it on the stand." % claim(id)["title"])
	_spend(rules["cost"]["stop"])
	_moment = "The defense told the jury that %s" % claim(id)["short"]
	_note(witness, step["text"], "\"%s\"" % card(id)["text"], "", "")
	_read_faces()
	if steps.is_empty():
		stage = "theirs"


func _was_pinned(id: String) -> bool:
	return id in inv.case_file and inv.people.get(card(id).get("by", ""), {"log": []})["log"].any(func(entry: Dictionary) -> bool: return entry["verb"] in ["pin", "confront"] and id in entry["gives"] or entry["verb"] == "pin" and entry["card"] == id)


## Which prosecutor cross-examines. It can be changed until the first question.
func _stand_up(who: String) -> String:
	if stage != "theirs" or who not in team or who == by or asked.keys().any(func(key: String) -> bool: return key.begins_with(witness + ":")):
		return "not now"
	by = who
	return ""


func can_stand_up() -> bool:
	return stage == "theirs" and not asked.keys().any(func(key: String) -> bool: return key.begins_with(witness + ":"))


## An open question gives a hostile witness room to talk.
func _open_question(id: String, said: String) -> void:
	var open: Array = claim(id)["open"]
	var gives: Array = open[2].filter(func(got: String) -> bool: return not heard.has(got) and not kept_out.has(got))
	for got: String in gives:
		_hear(got)
	if not broken.has(id) and gives.is_empty():
		standing[id]["firm"] = mini(1, int(standing[id].get("firm", 0)) + 1)
	_moment = "You gave %s room to explain" % title_of(witness)
	_note(witness, said, open[1], _told(gives))


func _close_out(id: String, said: String) -> void:
	_shake_nerves("pin")
	var all: Array = claim(id)["outs"]
	if int(outs[id]) <= 0:
		_note(witness, said, rules["replies"]["firm"])
		return
	var reply: String = all[all.size() - int(outs[id])][1]
	outs[id] = 0 if guard_down or witness in ready_cross else int(outs[id]) - 1
	guard_down = false
	_note(witness, said, reply, "One way out is closed" if outs[id] > 0 else "There's no way around that answer now", "good")


## Proof breaks a story only if there's no way out of it. Used too soon, it gets explained away.
func _put_to(id: String, with: String, said: String) -> void:
	_shake_nerves("confront")
	var info := claim(id)
	if broken.has(id):
		_note(witness, said, "Nobody in the room needs to hear it again.")
		return
	var own_words: bool = card(with).get("by", "") == witness
	if not own_words and not is_claim(with) and card(with)["kind"] != "record" and not heard.has(with):
		warnings += 1
		_note(witness, said, rules["replies"]["unseen"], "It had to come in through one of your own witnesses first", "bad")
		return
	if with in info["breaks"]["cards"]:
		var left := 0 if guard_down else int(outs[id])
		guard_down = false
		_hear(with)
		if left <= 0:
			broken[id] = witness
			_moment = "You broke %s's story: %s" % [title_of(witness), info["short"]]
			_note(witness, said, info["breaks"]["text"], "That story fell apart in front of the jury", "good")
		elif left < info["outs"].size():
			standing[id]["answered"] = true
			_moment = "You dented %s's story: %s" % [title_of(witness), info["short"]]
			_note(witness, said, info["slip"], "It sounds thinner than it did, but it's still standing", "")
		else:
			_moment = "You showed %s your proof before closing off the ways out" % title_of(witness)
			_note(witness, said, info["slip"], "The answer changed shape, and slipped past you", "bad")
		return
	if with in info["counter"] and (own_words or is_claim(with) or heard.has(with) or card(with)["kind"] == "record"):
		_hear(with)
		standing[id]["answered"] = true
		_moment = "You gave the jury a reason to doubt %s" % title_of(witness)
		_note(witness, said, info["slip"], "It doesn't break the story. It gives the jury something to weigh against it", "good")
		return
	trust -= 1
	_moment = "You confronted %s with something that didn't contradict them" % title_of(witness)
	_note(witness, said, _reply("miss"), "It didn't contradict them", "bad")


# --- One rebuttal witness ---


## Only something new, told by the defense's own witnesses, can be answered.
func rebuttal_claims() -> Array:
	return standing.keys().filter(func(id: String) -> bool: return claim(id).has("outs") and not broken.has(id))


func rebuttal_open() -> bool:
	return rested and not rebutted and not rebuttal_claims().is_empty()


func _rebut(id: String, with: String, who: String) -> String:
	if stage != "rebuttal":
		return "not now"
	if id not in rebuttal_claims() or with not in case_file or kept_out.has(with) or who not in could_call() or not can_bring(who, with):
		return "choose what to answer, and somebody who can answer it"
	log = []
	rebutted = true
	witness = who
	_hear(with, {"lab": who == LAB or not is_item(with)})
	var said := rebuttal_line(id, with, who)
	if with in claim(id)["breaks"]["cards"]:
		broken[id] = "rebuttal"
		_moment = "Your rebuttal witness broke the defense's story: %s" % claim(id)["short"]
		_note(who, said, _testimony(with), "The defense has no answer to that", "good")
	elif with in claim(id)["counter"]:
		standing[id]["answered"] = true
		_moment = "Your rebuttal witness answered the defense: %s" % claim(id)["short"]
		_note(who, said, _testimony(with), "The jury has something to weigh against it", "good")
	else:
		trust -= 1
		_moment = "Your rebuttal didn't answer what the defense had said"
		_note(who, said, _testimony(with) + " \"Relevance?\" says %s. The judge wonders too." % lawyer()["short"], "It didn't answer what they said", "bad")
	witness = ""
	stage = "closing"
	_read_faces()
	return ""


func _no_rebuttal() -> String:
	if stage != "rebuttal":
		return "not now"
	rebutted = true
	log = []
	stage = "closing"
	return ""


# --- The closing arguments ---


## Each argument ties something the jury heard to a part of the State's story, or answers a part of the defense's. An empty card says they never proved it.
func _argue(side: String, part: String, id: String) -> String:
	if stage != "closing" or side not in ["ours", "theirs"] or part not in rules["order"]:
		return "that's for the closing argument"
	if arguments.size() >= int(rules["arguments"]):
		return "three points is as much as a jury will carry"
	if id != "" and not heard.has(id) or id == "" and side == "ours":
		return "the jury hasn't heard that"
	if arguments.any(func(old: Dictionary) -> bool: return old["side"] == side and old["part"] == part):
		return "you've covered that part"
	arguments.append({"side": side, "part": part, "card": id})
	return ""


func _unargue(index: int) -> String:
	if stage != "closing" or index < 0 or index >= arguments.size():
		return "it isn't there"
	arguments.remove_at(index)
	return ""


func argument_line(argument: Dictionary) -> String:
	if argument["side"] == "ours":
		return "\"%s\"" % _plain(argument["card"])
	if argument["card"] == "":
		return "\"%s\"" % _phrase("promise", {"say": defense.version["parts"][argument["part"]]["say"]}, lead())
	return "\"%s\"" % _phrase("against", {"plain": _plain(argument["card"])}, lead())


## How a lawyer reminds the jury of something. Nobody can say what the laboratory found unless the jury heard it from the laboratory.
func _plain(id: String) -> String:
	var written: Dictionary = court["talk"]["own"].get(id, court["talk"]["things"].get(id, {}))
	if written.has("close") and (not is_item(id) or heard.has(id) and heard[id].get("lab", false)):
		return written.get(lead(), {}).get("close", written["close"])
	if card(id)["kind"] == "statement":
		return _phrase("recall", {"who": title_of(card(id)["by"]), "text": card(id)["text"]}, lead())
	return _phrase("think", {"show": shown(id)}, lead())


func _close() -> String:
	if stage != "closing" or arguments.is_empty():
		return "you have to say something"
	log = []
	for argument: Dictionary in arguments:
		var before := _total()
		argument["tone"] = "good"
		var id: String = argument["card"]
		if argument["side"] == "ours":
			var fact: Array = minds.facts(true).values().filter(func(f: Dictionary) -> bool: return id in f["cards"])
			if fact.is_empty() or argument["part"] not in parts_of(id):
				argument["tone"] = "bad"
				trust -= 1
				argument["why"] = "You claimed more than it showed"
			else:
				argued_well.append(argument["part"])
				argument["why"] = "The jury had heard it, and it held up"
		elif id == "":
			var stands: bool = standing.keys().any(func(c: String) -> bool: return claim(c)["part"] == argument["part"] and not broken.has(c))
			argument["tone"] = "bad" if stands else "good"
			trust += -1 if stands else 1
			argument["why"] = "But somebody had told them so" if stands else "Nobody ever had"
		else:
			var hit := false
			for c: String in standing:
				if claim(c)["part"] == argument["part"] and not broken.has(c) and (id in claim(c).get("counter", []) or id in claim(c).get("breaks", {}).get("cards", []) or _repairs(c, id)):
					standing[c]["answered"] = true
					hit = true
			hit = hit or broken.keys().any(func(c: String) -> bool: return claim(c)["part"] == argument["part"] and id in claim(c)["breaks"]["cards"])
			argument["tone"] = "good" if hit else "bad"
			trust += 0 if hit else -1
			argument["why"] = "It answered what the defense had said" if hit else "It didn't answer what the defense had said"
		var moved := _total() - before
		if moved != 0:
			moments.append({"text": "In closing, you argued %s. %s" % [card(id)["title"].left(1).to_lower() + card(id)["title"].substr(1) if id != "" else "that the defense never proved its story", argument["why"]], "by": moved, "card": id})
	var told: Dictionary = minds.story(true)
	var theirs: Dictionary = minds.story(false)
	broken_promises = promises.filter(func(part: String) -> bool: return told[part] < 2)
	var kept := _total()
	trust += -broken_promises.size() if not broken_promises.is_empty() else 1
	trust = clampi(trust, -int(rules["trust"]), int(rules["trust"]))
	if _total() != kept:
		moments.append({"text": "You promised the jury something in your opening, and never delivered it" if not broken_promises.is_empty() else "You kept every promise in your opening", "by": _total() - kept, "card": ""})
	# The jury holds the other side to its promises too.
	their_broken = defense.promises().filter(func(part: String) -> bool: return theirs[part] == 0)
	if not their_broken.is_empty():
		kept = _total()
		trust = mini(trust + 1, int(rules["trust"]))
		if _total() != kept:
			moments.append({"text": "The defense promised the jury something in its opening, and never delivered it", "by": _total() - kept, "card": ""})
	defense_closing = defense.closing()
	stage = "closings"
	return ""


## The same answer the defense's question was open to while the witness was there.
func _repairs(claim_: String, id: String) -> bool:
	for list_: Array in court["cross"][defendant].values():
		for ask: Dictionary in list_:
			if claim_ in ask.get("admits", []) and id in ask["repair"]:
				return true
	return false


## The State speaks last, unless the defense's only evidence was the defendant's own word.
func state_speaks_last() -> bool:
	return defense_evidence


func _closings_done() -> String:
	if stage != "closings":
		return "not now"
	votes = minds.deliberate()
	stage = "deliberation"
	return ""


# --- The verdict ---


## Loose quotes from the jury room. Each comes from something that juror believes, and nobody is named.
func quotes() -> Array:
	var lines := []
	var guilty: int = votes["first"].values().filter(func(value: int) -> bool: return value > 0).size()
	var close: bool = guilty > 0 and guilty < jury.size()
	var used := []
	for info: Dictionary in jury:
		var convict: bool = votes["first"][info["id"]] > 0
		var said := ""
		if not convict and not minds.answered(info["doubt"]) and info["doubt"] not in used:
			used.append(info["doubt"])
			said = rules["doubts"][info["doubt"]]["text"]
		else:
			for id: String in minds.strongest(convict, info["part"]) + minds.strongest(convict):
				if court["quotes"].has(id) and id not in used:
					used.append(id)
					said = court["quotes"][id]
					break
		if said != "":
			lines.append({"text": "\"%s\"" % said, "convict": convict})
	if not close:
		return lines.slice(0, 3)
	# Quotes that answer each other.
	var one := lines.filter(func(entry: Dictionary) -> bool: return entry["convict"])
	var other := lines.filter(func(entry: Dictionary) -> bool: return not entry["convict"])
	var mixed := []
	for i in maxi(one.size(), other.size()):
		mixed.append_array(one.slice(i, i + 1) + other.slice(i, i + 1))
	return mixed.slice(0, 5)


func divided() -> bool:
	var guilty: int = votes["first"].values().filter(func(value: int) -> bool: return value > 0).size()
	return guilty > 0 and guilty < jury.size()


func _hear_verdict() -> String:
	if stage != "deliberation":
		return "there's no verdict yet"
	outcome = votes["outcome"]
	if outcome == "lesser":
		charge = rules["charges"][charge]["lighter"]
	stage = "verdict"
	return ""


func _finish() -> String:
	if stage != "verdict":
		return "not now"
	return _nobody_won("hung") if outcome == "hung" else end(outcome)


## Nobody won. There's one more round of plea talks, and the State can also let it go.
func _nobody_won(how: String) -> String:
	split = how
	outcome = how
	stage = "split"
	witness = ""
	log = []
	pre.open_last_round()
	return ""


## How the first trial changes what both sides think they can win.
func swing() -> int:
	if split == "hung":
		return int(rules["swing"]) * (_convicting("last") - jury.size() / 2)
	return -int(rules["swing"]) if split == "mistrial" else 0


func _convicting(vote: String) -> int:
	return votes[vote].values().filter(func(value: int) -> bool: return value > 0).size()


## Once the jury is sworn, dropping the case is final.
func _drop() -> String:
	if stage == "split":
		return end(split)
	if stage not in ["selection", "state", "recess", "rebuttal", "closing"]:
		return "not now"
	return end("dropped")


func end(result: String) -> String:
	outcome = result
	stage = "over"
	witness = ""
	return ""


## The guideline range for what was proved. What the victim says moves it within the range, if the judge also heard them in court.
func sentence() -> String:
	return rules["charges"][charge]["sentence"][1 if court["victim"]["who"] in called else 0]


## How the judge explains it.
func sentencing_words() -> String:
	var high: bool = court["victim"]["who"] in called
	return "%s %s" % [str(rules["sentencing"]["high" if high else "low"]).format({"heard": court["victim"]["heard" if high else "unheard"], "range": rules["charges"][charge]["range"]}), sentence()]


## How long they were out, from how far apart they started.
func how_long() -> String:
	return "longest" if votes["outcome"] == "hung" else "long" if divided() else "quick"


## Jurors who ended up somewhere else than where they began.
func turned() -> int:
	return votes["first"].keys().filter(func(id: String) -> bool: return (votes["first"][id] > 0) != (votes["last"][id] > 0)).size()


# --- The wrap-up ---


## The two or three things that moved the jury most toward the result.
func deciding() -> Array:
	var way := 1 if outcome in ["guilty", "lesser"] else -1
	var best: Array = moments.filter(func(moment: Dictionary) -> bool: return moment["by"] * way > 0)
	best.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return absi(a["by"]) > absi(b["by"]))
	return best.slice(0, 3)


func open_doubts() -> Array:
	var found := []
	for info: Dictionary in jury:
		if not minds.answered(info["doubt"]) and info["doubt"] not in found:
			found.append(info["doubt"])
	return found


## What the jurors were left believing, for each side.
func believed(against: bool) -> Array:
	return minds.strongest(against).slice(0, 3)


func convicted() -> bool:
	return outcome in ["guilty", "lesser", "plea"]


## Things found or said that the jury was never allowed to weigh, because of how the police got them.
func suppressed() -> Array:
	return kept_out.keys().filter(func(id: String) -> bool: return not court["forbidden"].has(id) and kept_out[id] != rules["pretrial"]["words"]["never_sent"])


## The case record. A later campaign can read it: how it ended, who was in it, and what each side of the office can count.
func record() -> Dictionary:
	var people := {}
	for id: String in case_file:
		if card(id)["kind"] == "person":
			people[id] = "defendant" if id == defendant else "testified" if id in called or witnesses_of_theirs().has(id) else "in the file"
	return {"case": inv.setup["case"], "number": data["number"], "defendant": defendant, "filed": filed, "charge": charge, "outcome": outcome, "conviction": convicted(), "split": split, "deal": pre.deal.duplicate(), "prepared": pre.spent.duplicate(true),
		"sentence": pre.deal["sentence"] if outcome == "plea" else sentence() if outcome in ["guilty", "lesser"] else "",
		"arrested": inv.ending["when"], "handed_over": inv.ending["handed_over"], "shifts": int(inv.ending["handed_over"]), "of": inv.until, "detectives": inv.setup["detectives"].duplicate(), "people": people, "jury": jury.map(func(info: Dictionary) -> String: return info["id"]),
		"team": team.duplicate(), "called": called.duplicate(), "kept_out": kept_out.keys(), "suppressed": suppressed(), "votes": votes.get("last", {}).duplicate(), "links": links.duplicate(true),
		"lab_helped": minds.facts(true).values().any(func(fact: Dictionary) -> bool: return fact["cards"].any(is_item)) and outcome in ["guilty", "lesser"]}


func witnesses_of_theirs() -> Array:
	return [] if defense == null else defense.witnesses.map(func(info: Dictionary) -> String: return info["id"])


func _note(who: String, said: String, text: String, tag := "", tone := "") -> void:
	var from := "lawyer" if who == "lawyer" or stage in ["cross", "direct"] else by
	log.append({"who": who, "from": from, "said": said, "text": text if who in ["lawyer", "judge"] else _to(from, text), "tag": tag, "tone": tone})


func _link(good: bool, text: String) -> void:
	if not links.any(func(old: Dictionary) -> bool: return old["text"] == text):
		links.append({"good": good, "text": text})
