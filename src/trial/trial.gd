extends RefCounted
## The trial that follows an approved arrest, from the charge to the verdict. There are no dice: the same choices always give the same result.
## It reads the finished investigation and never changes it. What the evidence is worth comes from the same "support" lists the affidavit used,
## so a trial needs little of its own: who defends, what they ask, and what the defendant says. That is in data/trial.
## Nothing here knows who did it.

const Catalog := preload("res://src/io/catalog.gd")
const Investigation := preload("res://src/investigation/investigation.gd")
const RngStream := preload("res://src/core/rng_stream.gd")

const VERBS := Investigation.VERBS

var inv: Investigation
var data: Dictionary  # the case, with the trial's own cards added
var rules: Dictionary
var court: Dictionary  # data/trial/<case>.json
var commands: Array[Dictionary] = []
var defendant := ""

var stage := "charge"  # charge, prep, jury, opening, state, stand, cross, redirect, ruling, defense, closing, verdict, hung, over
var case_file: Array[String] = []
var charge := ""
var prosecutors: Array = []
var used := {}  # ability -> true
var block := 0  # half days of preparation used
var favors := 0
var witnesses: Array = []  # the State's list. The defense has questioned everyone who was on it from the start.
var late: Array = []  # added after the arrest
var prepared: Array = []
var asked_records: Array = []
var motions: Array[Dictionary] = []  # {id, kind, title, text, cards, hard, answered, lost, total}
var out: Array = []  # cards the judge has kept from the jury
var disclosed := false
var hidden: Array = []
var found_out: Array = []  # hidden things that came out anyway
var offered := false
var panel: Array = []
var asked: Array = []
var struck: Array = []
var defense_struck := ""
var jury: Array = []
var promises: Array = []
var called: Array = []
var witness := ""
var by := ""  # the prosecutor on their feet. The other one watches the jury.
var composure := {}  # witness -> half dots
var was := {}  # witness -> dots before the last question
var admitted := {}  # card -> "seen" for the thing itself, "lab" once the jury knows what it means
var taken_back := {}  # statements their own speaker has given up in front of the jury
var shaken := {}
var pinned := {}  # statements fixed in front of the jury
var tried := {}
var attacks: Array = []
var landed: Array = []
var hurt := 0  # damage nobody repaired
var gained := 0
var caught: Array = []  # defense statements broken on the stand
var trust := 0
var judge := 0
var rough := 0  # times the prosecutors leaned on somebody and the jury minded
var defense_queue: Array = []
var claims: Array = []  # what this defense witness has said
var boards: Array[Dictionary] = [{"subject": "", "pins": [], "at": {}}]  # the closing argument, on the same board as the investigation
var closing: Array = []  # the strings once argued
var doubt_was := {}  # juror -> dots at the last pause
var insight := {}  # {juror, text}
var cue := ""
var votes: Array[Dictionary] = []
var outcome := ""  # guilty, acquitted, hung, plea, dropped, dismissed
var attempt := 1
var log: Array[Dictionary] = []  # {who, title, text, tag, tone} since the last pause
var links: Array[Dictionary] = []  # {good, text}: what the investigation did here


func _init(investigation: Investigation) -> void:
	inv = investigation
	defendant = inv.ending["arrested"]
	court = Catalog.load_json("res://data/trial/%s.json" % inv.setup["case"])
	rules = inv.rules.duplicate(true)
	rules.merge(Catalog.load_json("res://data/trial/rules.json"), true)
	rules["terms"].merge(rules["court_terms"])
	data = inv.data.duplicate(true)
	data["cards"].merge(court["cards"])
	for id: String in court["special"]:
		data["cards"][id] = {"kind": "person", "title": court["special"][id]["title"], "short": court["special"][id]["title"], "text": court["special"][id]["text"]}
	for who: String in court["support"]:
		data["support"][who] = data["support"].get(who, []) + court["support"][who]
	case_file = inv.case_file.duplicate()
	favors = inv.favors
	judge = rules["judge"]
	witnesses = inv.court["witnesses"].filter(func(id: String) -> bool: return id != defendant)
	boards[0]["subject"] = defendant
	_catch_up()
	_find_motions()


static func restore(saved: Dictionary) -> RefCounted:
	var game: Investigation = Investigation.restore(saved["investigation"])
	if game == null or game.ending.get("arrested", "") == "":
		return null
	var trial: RefCounted = load("res://src/trial/trial.gd").new(game)
	for command: Dictionary in saved["commands"]:
		if trial.dispatch(command) != "":
			return null
	return trial


func to_save() -> Dictionary:
	return {"investigation": inv.to_save(), "commands": commands}


## Weeks pass between the arrest and the trial, so whatever the lab and Records still had comes in now, for better or worse.
func _catch_up() -> void:
	var back := []
	for entry: Dictionary in inv.lab:
		back.append(entry["item"])
		_learn(data["items"][entry["item"]].get("lab_gives", []))
		_note("lab", "The lab: %s" % card(entry["item"])["title"], data["items"][entry["item"]]["lab"])
	for entry: Dictionary in inv.requests:
		for id: String in data["records"].get(entry["card"], {}).get("gives", []):
			if _learn([id]).size() > 0:
				back.append(id)
				_note("records", "Records: %s" % card(id)["title"], card(id)["text"])
	if not back.is_empty():
		_link(true, "The lab and Records finished after the arrest: %s." % (_titles(back.slice(0, 3)) + (", and more" if back.size() > 3 else "")))


func dispatch(command: Dictionary) -> String:
	var error := _apply(command)
	if error == "":
		commands.append(command.duplicate(true))
	return error


func _apply(c: Dictionary) -> String:
	if stage == "over":
		return "the case is finished"
	match c["type"]:
		"charge": return _charge(c["charge"], c["prosecutors"])
		"drop": return _drop()
		"list": return _list(c["witness"])
		"prepare": return _prepare(c["witness"])
		"records": return _records(c["card"], c.get("favor", false))
		"answer": return _answer_motion(c["motion"])
		"disclose": return _disclose(c["hidden"])
		"offer": return _offer(c["charge"])
		"trial": return _go_to_trial()
		"interview": return _interview(c["juror"])
		"strike": return _strike(c["juror"])
		"seat": return _seat()
		"open": return _open(c["promises"])
		"call": return _call(c["witness"], c["by"])
		"say": return _say(c["verb"], c["card"], c.get("statement", ""))
		"ability": return _ability(c["by"], c.get("card", ""), c.get("juror", ""))
		"pass": return _pass()
		"object": return _object(c["reason"])
		"allow": return _allow()
		"repair": return _repair(c["card"])
		"rest": return _rest()
		"go_on": return _go_on()
		"stand_up": return _stand_up(c["by"])
		"pin": return _pin(c["card"], c["to"], c["rel"])
		"unpin": return _unpin(c["card"], c["to"])
		"move": return _move(c["card"], c["at"])
		"close": return _close()
		"verdict": return _read_verdict()
		"retry": return _retry()
	return "unknown command"


# --- What the player can see. The names match the investigation's, so the same screens and board can read either. ---


func card(id: String) -> Dictionary:
	return data["cards"][id]


func topics() -> Array:
	return case_file


func is_item(id: String) -> bool:
	return data["items"].has(id)


func detective(id: String) -> Dictionary:
	return inv.detective(id)


## What each person has taken back, to the detectives or in front of the jury.
var people: Dictionary:
	get:
		var all := {}
		for id: String in data["people"]:
			all[id] = {"broken": inv.people.get(id, {}).get("broken", []) + taken_back.keys().filter(func(said: String) -> bool: return card(said)["by"] == id)}
		return all

var places: Array:
	get:
		return inv.places


func number(id: String) -> int:
	return inv.number(id)


func text_of(id: String) -> String:
	return "%s %s" % [card(id)["text"], data["items"][id]["lab"]] if is_item(id) else card(id)["text"]


func expression(person: String) -> String:
	if not data["people"].has(person):
		return "calm"
	if witness == person and stage in ["stand", "cross", "redirect", "defense"]:
		var said := caught.filter(func(id: String) -> bool: return card(id)["by"] == person).size()
		if said > 0:
			return "broken" if said > 1 else "upset"
		return data["people"][person]["pressed"] if composure[person] <= 4 else data["people"][person]["mood"]
	return data["people"][person]["mood"]


func title_of(id: String) -> String:
	if rules["detectives"].has(id):
		return rules["detectives"][id]["name"]
	if rules["prosecutors"].has(id):
		return rules["prosecutors"][id]["name"]
	return card(id)["title"]


func juror(id: String) -> Dictionary:
	for info: Dictionary in rules["jurors"]:
		if info["id"] == id:
			return info
	return {}


func watcher() -> String:
	if prosecutors.is_empty():
		return ""
	return prosecutors[1] if by == prosecutors[0] else prosecutors[0]


func prep_left() -> int:
	return rules["prep_blocks"] - block


func part_title(part: String) -> String:
	return rules["part_names"][part].format({"who": card(defendant)["title"]})


## Everyone who could be on the State's list: the people the detectives met, the two detectives, and the lab.
func could_call() -> Array:
	return witnesses + inv.setup["detectives"] + (["lab"] if case_file.any(is_item) else [])


## People the detectives know about who were never listed.
func unlisted() -> Array:
	return case_file.filter(func(id: String) -> bool:
		return card(id)["kind"] == "person" and id != defendant and id not in witnesses and not court["special"].has(id))


func is_detective(id: String) -> bool:
	return id in inv.setup["detectives"]


## What the law says the defense must see: whatever points away from the defendant, or straight at somebody else.
func must_disclose() -> Array:
	var ids := []
	for entry: Dictionary in data["support"][defendant]:
		if "exculpatory" in entry["rel"] and entry["card"] in case_file:
			ids.append(entry["card"])
	for who: String in rivals():
		for entry: Dictionary in data["support"][who]:
			if entry["card"] in case_file and entry["card"] not in ids and ("confessed" in entry["rel"] or "id" in entry["rel"]) and entry.get("lab", entry.get("seen", 0)) >= 2:
				ids.append(entry["card"])
	return ids


func rivals() -> Array:
	return data["support"].keys().filter(func(who: String) -> bool: return who != defendant and who in case_file)


func known_to_defense(id: String) -> bool:
	return id in case_file and id not in hidden


## Everything the player may ask this witness about or hold against them.
func usable(id: String) -> bool:
	return id in case_file and id not in out


func heard(id: String) -> bool:
	return admitted.has(id)


func part_heard(part: String) -> bool:
	if part == "identity":
		return _weigh(defendant, _counting())["tie"] >= rules["tie"]
	return court["parts"][part].any(func(id: String) -> bool: return admitted.has(id) and not taken_back.has(id))


## The exact words the prosecutor will say.
func line(verb: String, id: String, statement := "") -> String:
	var info := card(id)
	var who: Dictionary = rules["prosecutors"][by]
	match verb:
		"ask":
			match info["kind"]:
				"topic", "personal": return "Tell the jury about this. %s." % info["title"]
				"person": return "Do you know %s? Tell the jury what you know." % info["title"]
				"statement":
					if info["by"] == witness:
						return "Tell the jury what you know about this. %s." % info["title"]
					return "What did %s tell you? %s." % [card(info["by"])["title"], info["title"]]
			return "I'm handing you something. %s. Can you tell the jury what it is?" % info["title"]
		"pin":
			if info["kind"] == "statement" and info["by"] == witness:
				return "You've told this jury, \"%s\" Is that your testimony?" % info["text"]
			return "%s. Tell us exactly. When, and where?" % info["title"]
		"confront":
			var claim := "You said, \"%s\"" % card(statement)["text"] if statement != "" else "That isn't the truth, is it?"
			if info["kind"] == "statement":
				return "%s %s \"%s\"" % [claim, "But you also said," if info["by"] == witness else "This jury has heard from %s." % card(info["by"])["title"], info["text"]]
			return "%s Then explain this to the jury. %s." % [claim, info["title"]]
		"bluff":
			return "And if I told you we could prove you had something to do with this? %s." % info["title"]
		"intimidate":
			return who["threat"]
	return who["small"]


## What a prosecutor believes a count is. They misread in their own steady way, as the detectives do, and nothing says so.
func _misread(who: String, truth: int, before: int) -> int:
	if truth == 0:
		return 0
	match rules["prosecutors"][who]["reads"]:
		"high": return truth + 1
		"low": return maxi(1, truth - 1)
		"late": return maxi(1, before)
	return truth


## How steady the witness looks to the one asking.
func reading(who: String) -> int:
	return _misread(who, inv.dots(composure[witness]), was.get(witness, inv.dots(composure[witness])))


## How much doubt the one watching sees in a juror.
func doubt_seen(who: String, id: String) -> int:
	return mini(6, _misread(who, dots_of_doubt(id), doubt_was.get(id, dots_of_doubt(id))))


func ability_problem(who: String) -> String:
	var kind: String = rules["prosecutors"][who]["ability"]
	if used.has(kind):
		return "already used in this trial"
	match kind:
		"stipulate": return "" if stage == "state" else "only between witnesses"
		"box_in": return "" if stage == "defense" and not claims.is_empty() and claims.any(func(id: String) -> bool: return not pinned.has(id)) else "only with a defense witness"
		"read_room": return "" if stage in ["state", "stand", "defense", "closing"] else "only once the jury has heard something"
	return "" if stage == "stand" else "only with your own witness"


# --- What it all adds up to. The screens show it only as dots, as one prosecutor sees them. ---


## Cards the jury has heard and still believes.
func _counting() -> Dictionary:
	var ids := {}
	for id: String in admitted:
		if not shaken.has(id) and not taken_back.has(id):
			ids[id] = admitted[id]
	return ids


## {pro: {fact: {value, rels, cards}}, con: {...}, total, tie}. Several cards about the same fact count once, at the best of them.
func _weigh(who: String, cards: Dictionary) -> Dictionary:
	var pro := {}
	var con := {}
	for entry: Dictionary in data["support"].get(who, []):
		var id: String = entry["card"]
		if not cards.has(id) or entry.has("needs") and not entry["needs"].any(func(need: String) -> bool: return cards.has(need)):
			continue
		var value: int = entry.get("lab", entry.get("seen", 0)) if cards[id] == "lab" else entry.get("seen", 0)
		for other: String in entry.get("undercut", {}):
			if cards.has(other):
				value -= int(entry["undercut"][other])
		if value <= 0:
			continue
		var side: Dictionary = con if "exculpatory" in entry["rel"] else pro
		var fact: Dictionary = side.get_or_add(entry.get("same", id), {"value": 0, "rels": {}, "cards": []})
		fact["value"] = maxi(fact["value"], value)
		fact["cards"].append(id)
		for rel: String in entry["rel"]:
			fact["rels"][rel] = maxi(fact["rels"].get(rel, 0), value)
	var total := 0
	var tie := 0
	for fact: Dictionary in pro.values():
		total += fact["value"]
		var best := 0
		for rel: String in rules["tie_relations"]:
			best = maxi(best, fact["rels"].get(rel, 0))
		tie += best
	for fact: Dictionary in con.values():
		total -= fact["value"]
	return {"pro": pro, "con": con, "total": total, "tie": tie}


## The most the jury has against one relationship.
func proof_of(rel: String) -> int:
	var total := 0
	for fact: Dictionary in _weigh(defendant, _counting())["pro"].values():
		total += fact["rels"].get(rel, 0)
	if rel == "contradicts":
		total += int(rules["caught"]) * caught.size()
	return total


## Somebody else the jury has more reason to suspect than to rule out, and how much.
func rival() -> Dictionary:
	var worst := {"who": "", "value": 0}
	for who: String in rivals():
		var value: int = _weigh(who, _counting())["total"]
		if value >= 2 and value > worst["value"]:
			worst = {"who": who, "value": mini(value, rules["rival_most"])}
	return worst


func strength() -> int:
	var weighed := _weigh(defendant, _counting())
	var total := 0
	var argued := stage in ["verdict", "hung", "over"]
	# A second proof of the same thing adds less than a first proof of something new. A jury wants the whole story.
	var by_kind := {}
	for fact: Dictionary in weighed["pro"].values():
		var kind: String = fact["rels"].keys().reduce(func(best: String, rel: String) -> String: return rel if fact["rels"][rel] > fact["rels"][best] else best)
		var worth: int = fact["value"] if not argued or closing.any(func(pin: Dictionary) -> bool: return pin["card"] in fact["cards"] and fact["rels"].has(pin["rel"])) else int(fact["value"]) / 2
		by_kind.get_or_add(kind, []).append(worth)
	for worths: Array in by_kind.values():
		worths.sort()
		total += worths.pop_back()
		for worth: int in worths:
			total += worth / 2
	for fact: Dictionary in weighed["con"].values():
		# Facing a bad fact in the closing takes some of the sting out of it.
		var faced: bool = argued and closing.any(func(pin: Dictionary) -> bool: return pin["card"] in fact["cards"] and pin["rel"] == "exculpatory")
		total -= int(fact["value"]) / 2 if faced else fact["value"]
	if argued:
		for pin: Dictionary in closing:
			total += _pair_value(pin)
	return total + int(rules["caught"]) * caught.size() - rival()["value"] - hurt + gained + clampi(trust, -4, 2)


func _pair_value(pin: Dictionary) -> int:
	for pair: Dictionary in data["pairs"]:
		if pin["card"] in pair["cards"] and pin["to"] in pair["cards"] and pair["for"] == defendant and pin["rel"] == "corroborates" and pair["rel"] == "corroborates":
			return pair["value"]
	return 0


func _met(id: String) -> bool:
	var care: Dictionary = juror(id)["care"]
	if care.has("rel"):
		return care["rel"].any(func(rel: String) -> bool: return proof_of(rel) >= rules["proved"])
	match care.get("special", ""):
		"police": return police_marks() == 0
		"manner": return rough == 0
		"witness": return court["eyewitness"].any(func(card_: String) -> bool: return admitted.has(card_) and not shaken.has(card_) and card(card_)["by"] in called and not taken_back.has(card_))
		"rivals": return rival()["who"] == ""
		"promises": return not promises.is_empty() and promises.all(func(rel: String) -> bool: return proof_of(rel) >= rules["proved"])
		"caught": return not caught.is_empty()
		"lab": return _weigh(defendant, _counting())["pro"].values().any(func(fact: Dictionary) -> bool: return fact["cards"].any(func(c: String) -> bool: return is_item(c) and admitted[c] == "lab"))
	return true


## What the jury has heard about how the police did their work.
func police_marks() -> int:
	return tried.keys().filter(func(key: String) -> bool: return key.begins_with("police:")).size()


## Half dots left before this juror would convict.
func _doubt(id: String) -> int:
	var care: Dictionary = juror(id)["care"]
	var lean := 0 if care.is_empty() else int(rules["care"]) if _met(id) else -int(rules["care"])
	return int(juror(id)["bar"]) - strength() - lean


func dots_of_doubt(id: String) -> int:
	return clampi(ceili(_doubt(id) / float(rules["dot"])), 0, 6)


# --- The charge ---


func _charge(id: String, team: Array) -> String:
	if stage != "charge":
		return "the charge is filed"
	if not rules["charges"].has(id):
		return "choose a charge"
	if team.size() != 2 or team[0] == team[1] or not team.all(func(p: String) -> bool: return rules["prosecutors"].has(p)):
		return "choose two prosecutors"
	charge = id
	prosecutors = team.duplicate()
	by = team[0]
	stage = "prep"
	log = []
	return ""


## Dropping the charge is always possible until a jury sits, and again if one can't agree.
func _drop() -> String:
	if stage not in ["charge", "prep", "hung"]:
		return "it's too late to drop the charge"
	return _end("dropped")


# --- Before trial ---


func _spend() -> String:
	if stage != "prep":
		return "that's for before the trial"
	if prep_left() <= 0:
		return "there's no time left"
	block += 1
	log = []
	return ""


## The defense hasn't questioned somebody who is added late, so it knows less about them.
func _list(id: String) -> String:
	if id not in unlisted():
		return "they can't be added"
	var problem := _spend()
	if problem == "":
		witnesses.append(id)
		late.append(id)
		_note("person", "%s goes on the list" % card(id)["title"], "%s gets a letter that same day, and no time to question anybody." % court["defense"])
	return problem


func _prepare(id: String) -> String:
	if id not in could_call() or id in prepared:
		return "they can't be prepared"
	var problem := _spend()
	if problem == "":
		prepared.append(id)
		_note("talk", "You prepare %s" % title_of(id), "You go through the hard questions before %s can ask them." % court["defense"])
	return problem


## Records still answers questions. It takes half a day, or a favor.
func _records(id: String, favor: bool) -> String:
	if stage != "prep":
		return "that's for before the trial"
	if records_problem(id) != "":
		return records_problem(id)
	if favor:
		if favors <= 0:
			return "no favors left"
		favors -= 1
		log = []
	else:
		var problem := _spend()
		if problem != "":
			return problem
	asked_records.append(id)
	var fresh := _learn(data["records"].get(id, {}).get("gives", []))
	if fresh.is_empty():
		_note("records", "Records: %s" % card(id)["title"], "Nothing new on file.")
	for got: String in fresh:
		_note("records", card(got)["title"], card(got)["text"])
	return ""


func records_problem(id: String) -> String:
	if id not in case_file or card(id)["kind"] not in ["person", "statement"]:
		return "Records can look up a person, or something somebody said"
	return "you've already asked" if id in asked_records or inv.requested.has(id) else ""


## What the defense will ask the judge to keep out. It follows from how the police got it.
func _find_motions() -> void:
	var who: String = card(defendant)["title"]
	var threatened := false
	var hard := false
	var in_block := -1
	var tainted := []
	var leaned := ""
	for entry: Dictionary in inv.people.get(defendant, {"log": []})["log"]:
		if entry["block"] != in_block:
			in_block = entry["block"]
			threatened = false
		if entry["verb"] == "reassure":
			threatened = false
		if entry["verb"] == "intimidate":
			threatened = true
			leaned = entry["by"]
			hard = hard or inv.card(entry["card"])["kind"] == "personal" or inv.outcome(entry["by"], defendant, "intimidate") in ["strong", "backfire"]
		if threatened:
			tainted.append_array(entry["gives"].filter(func(id: String) -> bool: return data["cards"].get(id, {}).get("by", "") == defendant and id not in tainted))
	if not tainted.is_empty():
		motions.append({"id": "statements", "title": "Motion to suppress: what %s said" % who, "hard": hard, "answered": false, "lost": false, "cards": tainted,
			"text": "%s leaned on %s, and the defense wants everything said afterward kept out: %s." % [title_of(leaned), who, _titles(tainted)]})
	for search: Dictionary in inv.court["searches"]:
		if data["place_of"][search["place"]] == defendant and not search["finds"].is_empty():
			motions.append({"id": "search", "title": "Motion to suppress: the search", "hard": false, "answered": false, "lost": false, "cards": search["finds"].duplicate(), "place": search["place"],
				"text": "The defense says the affidavit for %s shouldn't have satisfied a judge. If the warrant falls, so does everything it found." % data["places"][search["place"]]["name"]})


func _answer_motion(id: String) -> String:
	for motion: Dictionary in motions:
		if motion["id"] == id and not motion["answered"]:
			var problem := _spend()
			if problem == "":
				motion["answered"] = true
				_note("judge", "You answer the motion", "You write out what your detectives did, in order, and why the law allows it.")
			return problem
	return "there's nothing to answer"


func _rule_on_motions() -> void:
	motions.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["id"] > b["id"])  # statements first, because the warrant may lean on them
	for motion: Dictionary in motions:
		if motion["id"] == "statements":
			motion["lost"] = motion["hard"] or not motion["answered"]
			var why := "\"You don't get to frighten somebody and then read me what they said,\" %s says." if motion["hard"] else "\"Nobody has told me why I shouldn't,\" %s says."
			_note("judge", motion["title"], (why if motion["lost"] else "\"It was a hard interview. It wasn't an unlawful one,\" %s says.") % court["judge"], "The jury won't hear it" if motion["lost"] else "It stays in", "bad" if motion["lost"] else "good")
			_link(not motion["lost"], ("The judge kept out what you got with a threat: %s." if motion["lost"] else "The judge let in what was said after the threat: %s.") % _titles(motion["cards"]))
		else:
			var score := _warrant_strength(motion["place"])
			motion["lost"] = score < int(rules["search"]["needs"]) + (0 if motion["answered"] else int(rules["franks"]))
			_note("judge", motion["title"], ("%s reads the affidavit again, with everything it left out. \"That isn't enough.\"" if motion["lost"] else "%s reads the affidavit again, with everything it left out. \"I'd have signed it too.\"") % court["judge"],
				"The jury won't hear what the search found" if motion["lost"] else "What the search found stays in", "bad" if motion["lost"] else "good")
			_link(not motion["lost"], "The warrant fell, and what it found went with it." if motion["lost"] else "The warrant held up, so the jury could hear what it found.")
		if motion["lost"]:
			for id: String in motion["cards"]:
				if id not in out:
					out.append(id)
	for id: String in court["forbidden"]:
		if id in case_file:
			out.append(id)


## The affidavit as a careful judge would read it now: only what was sworn and was true, less what was kept out of it.
func _warrant_strength(place: String) -> int:
	for old: Dictionary in inv.submitted:
		if old["kind"] == "search" and old["place"] == place and old["approved"]:
			var cards := {}
			for line_: Dictionary in old["draft"]["lines"]:
				if line_["in"] and line_["rel"] != "location" and line_["card"] not in out:
					cards[line_["card"]] = "lab" if not is_item(line_["card"]) or inv.results.get(line_["card"], 99) <= old["block"] else "seen"
			for entry: Dictionary in data["support"][defendant]:
				var id: String = entry["card"]
				if "exculpatory" in entry["rel"] and id in inv.court["left_out"]:
					cards[id] = "lab"
			return _weigh(defendant, cards)["total"]
	return 0


func _disclose(kept: Array) -> String:
	if stage != "prep" or disclosed:
		return "the file has gone over"
	if not kept.all(func(id: String) -> bool: return id in must_disclose() and kept.count(id) == 1):
		return "you can only hold back what's on the list"
	hidden = kept.duplicate()
	disclosed = true
	log = []
	_note("records", "The file goes to the defense", "Everything is in the box." if hidden.is_empty() else "Something stays behind in your drawer.")
	return ""


## An offer is judged by how the file looks to the other side, and by who has to decide. Not by whether it is right.
func _offer(id: String) -> String:
	if stage not in ["prep", "hung"] or offered:
		return "you can't make an offer now"
	if not offers().has(id):
		return "choose a lesser charge"
	offered = true
	log = []
	var cards := {}
	for c: String in case_file:
		if c not in hidden and not motions.any(func(motion: Dictionary) -> bool: return c in motion["cards"] and (motion["hard"] or motion["lost"])):
			cards[c] = "lab"
	if _weigh(defendant, cards)["total"] >= court["plea"][defendant][id]:
		charge = id
		_note("talk", "The offer is accepted", "%s calls back the same afternoon. \"We'll take it.\"" % court["defense"])
		return _end("plea")
	_note("talk", "The offer is refused", "\"I've read your file,\" %s says. \"We'll see you in court.\"" % court["defense"])
	return ""


func offers() -> Array:
	return ["robbery", "theft"].filter(func(id: String) -> bool: return id != charge and not (id == "robbery" and charge == "theft"))


func _go_to_trial() -> String:
	if stage != "prep":
		return "the trial has started"
	if not disclosed:
		return "send the defense its copy of the file first"
	log = []
	_rule_on_motions()
	_draw_panel()
	return ""


# --- The jury ---


func _draw_panel() -> void:
	var dice := RngStream.new(int(inv.setup["seed"]) + attempt, "jury")
	var pool: Array = rules["jurors"].map(func(info: Dictionary) -> String: return info["id"])
	panel = []
	while panel.size() < rules["panel"]:
		panel.append(pool.pop_at(dice.below(pool.size())))
	asked = []
	struck = []
	stage = "jury"


func _interview(id: String) -> String:
	if stage != "jury" or id not in panel or id in asked:
		return "you can't ask them"
	if asked.size() >= rules["interviews"]:
		return "the judge wants to move on"
	asked.append(id)
	return ""


func _strike(id: String) -> String:
	if stage != "jury" or id not in panel:
		return "you can't strike them"
	if id in struck:
		struck.erase(id)
	elif struck.size() >= rules["strikes"]:
		return "you have no strikes left"
	else:
		struck.append(id)
	return ""


## The defense sends home the first person your file already suits. Then the first six sit.
func _seat() -> String:
	if stage != "jury":
		return "the jury is seated"
	var left := panel.filter(func(id: String) -> bool: return id not in struck)
	var cards := {}
	for id: String in case_file:
		if id not in out and id not in hidden:
			cards[id] = "lab"
	var facts: Array = _weigh(defendant, cards)["pro"].values()
	defense_struck = left[0]
	for id: String in left:
		if juror(id)["care"].get("rel", []).any(func(rel: String) -> bool: return facts.any(func(fact: Dictionary) -> bool: return fact["rels"].get(rel, 0) >= rules["proved"])):
			defense_struck = id
			break
	left.erase(defense_struck)
	jury = left.slice(0, rules["seats"])
	stage = "opening"
	log = []
	_note("person", "The jury is seated", "%s strikes %s. Six people take their seats." % [court["defense"], juror(defense_struck)["name"]])
	_pause()
	return ""


## Relationships the file has something for. Any of them can be promised, if the player thinks it can be delivered.
func promisable() -> Array:
	var cards := {}
	for id: String in case_file:
		if id not in out:
			cards[id] = "lab"
	var facts: Array = _weigh(defendant, cards)["pro"].values()
	return rules["promise_words"].keys().filter(func(rel: String) -> bool: return facts.any(func(fact: Dictionary) -> bool: return fact["rels"].has(rel)))


func promise_text(rel: String) -> String:
	return rules["promise_words"][rel].format({"who": card(defendant)["title"]})


func _open(chosen: Array) -> String:
	if stage != "opening":
		return "that's for the opening statement"
	if chosen.size() > rules["promises"] or not chosen.all(func(rel: String) -> bool: return rel in promisable() and chosen.count(rel) == 1):
		return "promise up to three things"
	promises = chosen.duplicate()
	stage = "state"
	log = []
	for rel: String in promises:
		_note(prosecutors[0], "You tell the jury", "\"%s\"" % promise_text(rel))
	return ""


# --- Witnesses ---


func _call(id: String, who: String) -> String:
	if stage != "state":
		return "you can't call anyone now"
	if id not in could_call() or id in called:
		return "you can't call them"
	if called.size() >= rules["witnesses"]:
		return "the judge won't hear any more witnesses"
	if who not in prosecutors:
		return "choose who asks the questions"
	_pause()
	called.append(id)
	stage = "stand"
	by = who
	_swear(id)
	return ""


func _swear(id: String) -> void:
	witness = id
	var start: int = data["people"][id]["patience"] * 2 if data["people"].has(id) else rules["composure"]
	if id in prepared:
		start += rules["prepared"]
	# Somebody the police leaned on is afraid of this side of the room.
	if inv.court["threats"].any(func(threat: Dictionary) -> bool: return threat["person"] == id):
		start -= rules["threatened"]
	composure[id] = start
	was[id] = inv.dots(start)
	log = []
	_note(id, "", "%s takes the oath and sits down." % title_of(id))


## Who a personality is matched against. Officers and experts are used to courtrooms.
func outcome_of(verb: String) -> String:
	var info: Dictionary = data["people"].get(witness, court["special"].get(witness, {"type": "steady", "tags": ["professional"]}))
	var row: Dictionary = rules["match"][verb][rules["prosecutors"][by]["personality"]]
	for tag: String in info["tags"]:
		if row.has(tag):
			return row[tag]
	return row.get(info["type"], row.get("default", "weak"))


## A statement this witness has made in court or to the police, and hasn't given up.
func standing(person: String) -> Array:
	if stage == "defense":
		return claims.filter(func(id: String) -> bool: return not taken_back.has(id))
	return admitted.keys().filter(func(id: String) -> bool: return card(id).get("by", "") == person and not taken_back.has(id))


func say_problem(verb: String, id: String, statement := "") -> String:
	if stage not in ["stand", "defense"] or witness == "":
		return "nobody is on the stand"
	if composure[witness] <= 0:
		return "the judge has let them go"
	if judge <= 0:
		return "the judge won't hear any more from you with this witness"
	if verb not in VERBS:
		return "unknown action"
	if not usable(id) and id not in court["forbidden"]:
		return "it can't be used"
	if statement != "" and (verb != "confront" or statement not in standing(witness)):
		return "choose something they said"
	return ""


func _say(verb: String, id: String, statement: String) -> String:
	var problem := say_problem(verb, id, statement)
	if problem != "":
		return problem
	log = []
	var said := line(verb, id, statement)
	var cost: Dictionary = rules["cost"]
	var words: Dictionary = rules["court_replies"]
	was[witness] = inv.dots(composure[witness])
	var key := "%s:%s:%s:%s" % [witness, verb, "" if verb in ["small", "intimidate"] else id, statement]
	if id in court["forbidden"] and verb not in ["small", "intimidate"]:
		_offend(2)
		trust -= 1
		_note(by, said, court["forbidden_text"], "The jury was never supposed to hear about that", "bad")
	elif tried.has(key):
		composure[witness] -= cost["waste"]
		_offend(1)
		_note(by, said, words["repeat"].format({"defense": court["defense"]}))
	else:
		match verb:
			"ask", "pin": _question(verb, id, said)
			"confront": _confront(statement, id, said)
			"bluff": _bluff(id, said)
			"intimidate": _lean(said)
			"small": _chat(said)
	tried[key] = true
	composure[witness] = maxi(0, composure[witness])
	if composure[witness] <= 0:
		_note(witness, "", words["done"])
	elif judge <= 0:
		_note("judge", "", words["judge_done"])
	return ""


func _offend(by_: int) -> void:
	judge = maxi(0, judge - by_)


## Your own witness tells the jury what they know. So does theirs, and that is the danger of asking.
func _question(verb: String, id: String, said: String) -> void:
	var info := card(id)
	var cost: Dictionary = rules["cost"]
	var words: Dictionary = rules["court_replies"]
	composure[witness] -= cost[verb]
	var own: bool = info["kind"] == "statement" and info["by"] == witness
	if own:
		if id in inv.people.get(witness, {}).get("broken", []) or taken_back.has(id):
			_note(witness, said, words["taken_back"])
			return
		if verb == "pin" and (admitted.has(id) or id in claims):
			pinned[id] = true
			_note(witness, said, "\"Yes. That's what I said.\"", "It's fixed now. Nobody can shake it, and they can't take it back" if stage == "defense" else "The defense can't shake that now", "good")
			return
		_testify([id], said)
		if verb == "pin":
			pinned[id] = true
		return
	if is_detective(witness):
		if info["kind"] == "statement" and info["by"] == defendant:
			_admit(id, "lab")
			_note(witness, said, "%s reads from the notebook. \"What we were told was, '%s'\"" % [title_of(witness), info["text"]], _heard([id]), "good")
			if verb == "pin":
				pinned[id] = true
			return
		if info["kind"] in ["evidence", "record"]:
			var level := "lab" if not is_item(id) else "seen"
			_admit(id, level)
			_note(witness, said, "%s tells the jury what it is and where it came from. %s" % [title_of(witness), info["text"]], _heard([id]) + (". What the lab made of it has to come from the lab" if is_item(id) else ""), "good")
			return
	if witness == "lab" and is_item(id):
		_admit(id, "lab")
		_note(witness, said, "\"%s\"" % data["items"][id]["lab"], _heard([id]), "good")
		return
	if info["kind"] == "statement":
		_offend(1)
		_note(witness, said, words["hearsay"].format({"who": card(info["by"])["title"]}), "They can't repeat what somebody else told them", "bad")
		return
	# Any other subject opens whatever they know about it, including things the detectives never asked.
	var gives := _knows(verb, id)
	if not gives.is_empty():
		_testify(gives, said)
	elif info["kind"] in ["evidence", "record"]:
		composure[witness] -= cost["waste"] - cost["ask"]
		_note(witness, said, words["not_theirs"], "Somebody who can identify it has to bring it in", "bad")
	else:
		composure[witness] -= cost["waste"] - cost["ask"]
		_note(witness, said, words["nothing"])


## What this person would say on a subject. It comes from the same answers they'd give a detective.
func _knows(verb: String, id: String) -> Array:
	var found: Variant = data["people"].get(witness, {"answers": {}})["answers"].get(id, {}).get(verb)
	if found == null:
		return []
	var gives := []
	for option: Dictionary in [found] if found is Dictionary else found:
		var when: Dictionary = option.get("when", {})
		if when.has("flag") or when.has("has") and not when["has"].any(func(c: String) -> bool: return c in case_file):
			continue
		gives = option["gives"]
		break
	return gives.filter(func(c: String) -> bool: return card(c).get("by", "") == witness and c not in inv.people.get(witness, {}).get("broken", []) and not taken_back.has(c) and not admitted.has(c))


func _testify(ids: Array, said: String) -> void:
	var fresh := ids.filter(func(id: String) -> bool: return id not in case_file)
	for id: String in ids:
		_admit(id, "lab")
		if stage == "defense" and id not in claims:
			claims.append(id)
	var text := "\"%s\"" % " ".join(ids.map(func(id: String) -> String: return card(id)["text"]))
	_note(witness, said, text, "Nobody had told you that. The jury has heard it now" if not fresh.is_empty() else _heard(ids), "" if not fresh.is_empty() else "good")
	if not fresh.is_empty():
		_link(false, "The jury heard something your detectives never asked about: %s." % _titles(fresh))


func _admit(id: String, level: String) -> void:
	_learn([id])
	if admitted.get(id, "") != "lab":
		admitted[id] = level


func _heard(ids: Array) -> String:
	return "The jury has heard: %s" % _titles(ids)


## A story breaks against something the jury has seen, their own earlier words, or a public record.
func confront_ready(id: String) -> bool:
	return admitted.has(id) or card(id)["kind"] == "record" or card(id).get("by", "") == witness


func _confront(statement: String, id: String, said: String) -> void:
	var cost: Dictionary = rules["cost"]
	var words: Dictionary = rules["court_replies"]
	var weak: Dictionary = data["people"].get(witness, {}).get("breaks", court["breaks"].get(witness, {})).get(statement, {})
	composure[witness] -= cost["confront"]
	if not confront_ready(id):
		_offend(1)
		_note(witness, said, "\"Objection. The jury hasn't seen that.\" \"Sustained.\"", "It had to come in through one of your own witnesses", "bad")
		return
	if id not in weak.get("cards", []) or is_item(id) and admitted[id] != "lab":
		composure[witness] -= cost["bad"] - cost["confront"]
		trust -= 1
		_note(witness, said, words["miss"], "That doesn't contradict them", "bad")
		return
	# A defendant who told the detectives the same thing can't slide away from it. Anyone else has to be pinned down first.
	var told: bool = statement in inv.case_file and data["people"].has(witness)
	if stage == "defense" and not pinned.has(statement) and not told:
		_note(witness, said, words["slip"], "Nobody had pinned that down, so the answer changed shape", "bad")
		return
	taken_back[statement] = true
	_admit(id, "lab" if not is_item(id) else admitted.get(id, "lab"))
	for got: String in weak["gives"]:
		if card(got).get("by", "") == witness:
			_admit(got, "lab")
			if stage == "defense" and got not in claims:
				claims.append(got)
	if stage == "defense":
		caught.append(statement)
		if told and not pinned.has(statement):
			_link(true, "Your detectives had this in the notebook, so there was no way around it on the stand: %s." % card(statement)["title"])
	_note(witness, said, weak["text"], "The story breaks in front of the jury" if stage == "defense" else "They've put it right themselves", "good")


## Nobody may claim in court what isn't in evidence. The judge stops it, but a face can't be stricken.
func _bluff(id: String, said: String) -> void:
	var info: Dictionary = data["people"].get(witness, {})
	composure[witness] -= rules["cost"]["bluff"]
	_offend(2)
	var found: Variant = info.get("bluffs", {}).get(id, info.get("bluff_other", {"believed": false}))
	var believed := false
	for option: Dictionary in [found] if found is Dictionary else found:
		var when: Dictionary = option.get("when", {})
		if not when.has("has") or when["has"].any(func(c: String) -> bool: return c in case_file):
			believed = option["believed"]
			break
	if believed and stage == "defense":
		gained += 1
		_note(witness, said, rules["court_replies"]["bluff_face"], "The judge is angry. The jury saw that face", "")
	else:
		trust -= 1
		_note(witness, said, rules["court_replies"]["bluff"], "The judge is angry, and the jury noticed", "bad")


func _lean(said: String) -> void:
	var how := outcome_of("intimidate")
	var words: Dictionary = rules["court_replies"]
	composure[witness] -= rules["cost"]["backfire" if how == "backfire" else "threat"]
	var friendly: bool = witness != defendant
	if how in ["strong", "fair"]:
		if friendly:
			rough += 1
			trust -= 1
		var gives: Array = data["people"].get(witness, {}).get("intimidate", {}).get(how, {}).get("gives", []).filter(func(c: String) -> bool:
			return card(c).get("by", "") == witness and not admitted.has(c) and not taken_back.has(c) and c not in out)
		if not gives.is_empty():
			_note(witness, said, words[how])
			_testify(gives, "")
			return
		_note(witness, said, words[how], "The jury didn't like seeing that" if friendly else "", "bad" if friendly else "")
		return
	rough += 1
	trust -= 1
	_offend(1)
	_note(witness, said, words[how], "The jury is on the witness's side now", "bad")


func _chat(said: String) -> void:
	var how := outcome_of("small")
	if stage == "defense" or how == "weak":
		composure[witness] -= rules["cost"]["small"]
		_note(witness, said, rules["court_replies"]["chat" if stage == "defense" else "stiff"])
		return
	composure[witness] += rules["calm"][how]
	_note(witness, said, rules["court_replies"]["soothed"])


func _ability(who: String, id: String, juror_: String) -> String:
	if who not in prosecutors:
		return "they aren't on this case"
	var problem := ability_problem(who)
	if problem != "":
		return problem
	var kind: String = rules["prosecutors"][who]["ability"]
	match kind:
		"stipulate":
			if offer_problem(id) != "":
				return offer_problem(id)
			log = []
			_admit(id, "lab")
			_note(who, "Both sides agree", "%s is read to the jury. %s" % [card(id)["title"], text_of(id)], _heard([id]), "good")
		"box_in":
			log = []
			for claim: String in claims:
				pinned[claim] = true
			_note(who, "One question at a time", "%s makes them say each thing again, slowly, and yes to every one." % title_of(who), "None of it can change now", "good")
		"read_room":
			if juror_ not in jury:
				return "choose a juror"
			insight = {"juror": juror_, "text": waiting_for(juror_)}
		"settle":
			log = []
			was[witness] = inv.dots(composure[witness])
			composure[witness] += rules["cost"]["settle"]
			_note(who, "", rules["court_replies"]["soothed"])
	used[kind] = true
	return ""


## Why both sides can't agree on an exhibit, or nothing if they can.
func offer_problem(id: String) -> String:
	if not usable(id) or card(id)["kind"] not in ["evidence", "record"] or admitted.get(id, "") == "lab":
		return "choose an exhibit the jury hasn't heard about"
	return "\"Not that one,\" says %s. \"You'll have to prove it.\"" % court["defense"] if _refuses(id) else ""


## The defense never agrees to the thing that would hurt most.
func _refuses(id: String) -> bool:
	return data["support"][defendant].any(func(entry: Dictionary) -> bool: return entry["card"] == id and "exculpatory" not in entry["rel"] and entry.get("lab", entry.get("seen", 0)) >= 4)


func waiting_for(id: String) -> String:
	var info := juror(id)
	if info["care"].is_empty():
		return "Isn't waiting for any one thing. It all has to add up."
	return "Has what they came for: %s" % info["asked"] if _met(id) else "Is still waiting: %s" % info["asked"]


# --- Cross-examination by the defense ---


func _pass() -> String:
	if stage == "defense":
		return _next_defense()
	if stage != "stand":
		return "no witness is on the stand"
	log = []
	attacks = []
	landed = []
	var most: int = rules["late_attacks"] if witness in late else rules["listed_attacks"]
	var blunted := []
	for attack: Dictionary in _attacks():
		if attacks.size() >= most:
			break
		if "prep" in attack.get("blunt", []) and witness in prepared:
			blunted.append(attack)
		else:
			attacks.append(attack)
	for attack: Dictionary in blunted:
		_note("defense", "\"%s\"" % attack["text"], "The answer comes straight back, and there's no second question.", "You prepared them for this", "good")
	if attacks.is_empty():
		if blunted.is_empty():
			_note("defense", "", "\"No questions,\" says %s." % court["defense"])
		_after_witness()
	else:
		stage = "cross"
	return ""


## The defense reads the whole record of the investigation, and starts with what hurts most.
func _attacks() -> Array:
	var found := []
	var who := witness
	if is_detective(who):
		found.append_array(_police_attacks(who))
	var role := "det" if is_detective(who) else who
	for attack: Dictionary in court["cross"][defendant].get(role, []):
		if _ready(attack.get("if", {})) and not tried.has("attack:" + attack["id"]):
			found.append(attack.merged({"rank": 2 + int(attack.get("hurt", 0)) + attack.get("shakes", []).size()}))
	# Anything that points away from the defendant comes out through whoever can swear to it.
	var helpful := {}
	for entry: Dictionary in data["support"][defendant]:
		if "exculpatory" in entry["rel"]:
			helpful[entry["card"]] = entry.get("lab", entry.get("seen", 0))
	for other: String in rivals():
		for entry: Dictionary in data["support"][other]:
			if "exculpatory" not in entry["rel"] and entry.get("seen", 0) >= 2:
				helpful[entry["card"]] = maxi(helpful.get(entry["card"], 0), entry["seen"])
	for id: String in helpful:
		if not court["draws"].has(id) or not known_to_defense(id) or admitted.get(id, "") == "lab" or id in out or not _can_say(who, id):
			continue
		found.append(court["draws"][id].merged({"id": id, "text": court["draws"][id]["ask"], "admits": [id], "rank": 2 + int(helpful[id]), "why": "The jury has heard: %s" % card(id)["title"]}))
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["rank"] > b["rank"] or a["rank"] == b["rank"] and str(a["id"]) < str(b["id"]))
	return found


func _can_say(who: String, id: String) -> bool:
	var info := card(id)
	if info["kind"] == "statement":
		if info["by"] == who:
			return id not in inv.people.get(who, {}).get("broken", []) and not taken_back.has(id)
		# What the defendant said, or another confession, comes in through a detective.
		return is_detective(who) and (info["by"] == defendant or data["support"].get(info["by"], []).any(func(entry: Dictionary) -> bool: return entry["card"] == id and "confessed" in entry["rel"]))
	return who == "lab" if is_item(id) and not data["items"][id].get("plain", false) else who == "lab" and is_item(id) or is_detective(who)


func _police_attacks(who: String) -> Array:
	var found := []
	for threat: Dictionary in inv.court["threats"]:
		if threat["by"] == who and not tried.has("police:threat"):
			var said: String = inv.detective(who)["threat"] if not threat["personal"] else "Think about your family"
			found.append({"id": "police:threat", "rank": 7, "text": "Did you say this to %s? '%s'" % [card(threat["person"])["title"], said], "answer": "\"I may have. Something like it.\"",
				"why": "The jury has heard how you got people to talk", "hurt": 2, "repair": [], "repaired": "", "link": "A threat from the investigation was read out to the jury."})
			break
	for bluff: Dictionary in inv.court["bluffs"]:
		if bluff["by"] == who and not tried.has("police:bluff") and _bluff_was(bluff) == false:
			found.append({"id": "police:bluff", "rank": 6, "text": "You told %s, '%s' That wasn't true, was it?" % [card(bluff["person"])["title"], bluff["said"].replace("\"", "'")], "answer": "\"No. It wasn't.\"",
				"why": "The jury knows the police will say things that aren't so", "hurt": 1, "blunt": ["prep"], "repair": [], "repaired": "", "link": "A bluff that turned out false was read out to the jury."})
			break
	if not inv.court["overstated"].is_empty() and not tried.has("police:sworn"):
		var over: Dictionary = inv.court["overstated"][0]
		found.append({"id": "police:sworn", "rank": 6, "text": "You swore to a judge that %s meant '%s'. It doesn't say that, does it?" % [card(over["card"])["title"].to_lower(), rules["relations"][over["rel"]]["name"].to_lower()], "answer": "\"That's how I read it then.\"",
			"why": "The jury has heard an officer swear to more than there was", "hurt": 2, "blunt": ["prep"], "repair": [], "repaired": "", "link": "Something overstated in an affidavit came back: %s." % card(over["card"])["title"]})
	for id: String in inv.court["left_out"]:
		if known_to_defense(id) and court["draws"].has(id) and not tried.has("police:left_out"):
			found.append({"id": "police:left_out", "rank": 8, "text": "You knew about this when you asked for a warrant. %s. Where is it in your affidavit?" % card(id)["title"], "answer": "\"It isn't in there.\"",
				"why": "The jury has heard it, and heard that you left it out", "admits": [id], "hurt": 1, "repair": court["draws"][id]["repair"], "repaired": court["draws"][id]["repaired"], "link": "Something exculpatory was left out of an affidavit, and the defense asked why: %s." % card(id)["title"]})
			break
	for id: String in court["photos"]:
		if id in inv.missed() and not tried.has("police:photo"):
			found.append({"id": "police:photo", "rank": 4, "text": "This is one of your own photographs. There's something here. %s. Where is it now?" % card(id)["title"], "answer": "\"We didn't collect it.\"",
				"why": "The jury wonders what else was left behind", "hurt": 1, "blunt": ["prep"], "repair": [], "repaired": "", "link": "The defense found something in the scene photos that nobody had collected."})
			break
	return found


## True, false, or null if nobody knows. By now the lab has finished.
func _bluff_was(bluff: Dictionary) -> Variant:
	if bluff["true"] == null and is_item(bluff["card"]) and bluff["card"] in case_file:
		return data["items"][bluff["card"]].get("points_to", "") == bluff["person"]
	return bluff["true"]


func _ready(when: Dictionary) -> bool:
	if when.has("heard") and not when["heard"].any(func(id: String) -> bool: return admitted.has(id)):
		return false
	if when.has("known") and not when["known"].any(known_to_defense):
		return false
	if when.has("file") and not when["file"].any(func(id: String) -> bool: return known_to_defense(id) and id not in out):
		return false
	if when.has("lacks") and when["lacks"].any(func(id: String) -> bool: return id in case_file):
		return false
	return not when.has("broken") or when["broken"].any(func(id: String) -> bool: return inv.people.get(card(id)["by"], {}).get("broken", []).has(id))


func _object(reason: String) -> String:
	if stage != "cross":
		return "there's nothing to object to"
	if not rules["objections"].has(reason):
		return "choose a reason"
	if judge <= 0:
		return "the judge has heard enough objections from you"
	log = []
	var attack: Dictionary = attacks[0]
	if attack.get("objection", "") == reason:
		attacks.pop_front()
		tried["attack:" + str(attack["id"])] = true
		_note("defense", "\"%s\"" % attack["text"], "\"Objection. %s.\" \"Sustained. Don't answer that.\"" % rules["objections"][reason], "The jury never hears the answer", "good")
		_next_attack()
	else:
		_offend(1)
		_note("judge", "\"Objection. %s.\"" % rules["objections"][reason], "\"Overruled.\" The judge looks at you a moment longer than necessary.", "That question was allowed", "bad")
		_land()
	return ""


func _allow() -> String:
	if stage != "cross":
		return "nobody is waiting on you"
	log = []
	_land()
	return ""


func _land() -> void:
	var attack: Dictionary = attacks.pop_front()
	landed.append(attack)
	var id := str(attack["id"])
	tried[id if id.begins_with("police:") else "attack:" + id] = true
	hurt += int(attack.get("hurt", 0))
	for card_: String in attack.get("shakes", []):
		if not pinned.has(card_):
			shaken[card_] = true
	for card_: String in attack.get("admits", []):
		_admit(card_, "lab")
	if attack.has("link"):
		_link(false, attack["link"])
	_note("defense", "\"%s\"" % attack["text"], attack["answer"], attack["why"], "bad")
	_next_attack()


func _next_attack() -> void:
	if not attacks.is_empty():
		return
	if landed.any(func(attack: Dictionary) -> bool: return not attack["repair"].is_empty()):
		stage = "redirect"
	else:
		_after_witness()


## One question to mend the damage, with something from the Case File. An empty card lets the witness go.
func _repair(id: String) -> String:
	if stage != "redirect":
		return "the witness has gone"
	if id != "" and not usable(id):
		return "it can't be used"
	log = []
	if id != "":
		var mended := false
		for attack: Dictionary in landed:
			if id in attack["repair"]:
				mended = true
				if attack.has("admits"):
					# What came out stays out. The jury just gives it less weight.
					gained += 2
				else:
					hurt -= int(attack.get("hurt", 0))
				for card_: String in attack.get("shakes", []):
					shaken.erase(card_)
				if card(id)["kind"] != "statement" or card(id)["by"] in [witness, defendant]:
					_admit(id, "lab" if not is_item(id) or witness == "lab" else "seen")
				_note(witness, "One more question. %s." % card(id)["title"], attack["repaired"], "That helped", "good")
				break
		if not mended:
			_note(witness, "One more question. %s." % card(id)["title"], "It doesn't answer what the jury just heard.", "The damage stands", "bad")
	_after_witness()
	return ""


func _after_witness() -> void:
	# Hiding something from the defense works until the person who said it is sworn.
	for id: String in hidden:
		if id not in found_out and card(id).get("by", "") == witness:
			found_out.append(id)
			trust -= 3
			hurt += 2
			_admit(id, "lab")
			_note("judge", "The jury is sent out", "\"%s told the police this, and I'm hearing it for the first time?\" %s says, and looks at you for a long while. Then the jury comes back, and the defense reads it to them." % [card(card(id)["by"])["title"], court["judge"]], "What you held back came out: %s" % card(id)["title"], "bad")
	witness = ""
	stage = "state"
	judge = maxi(judge, 1)
	_read_faces()


## The juror whose mind moved most since the last pause shows it. What they do always follows the truth.
func _read_faces() -> void:
	var most := 0
	var who := ""
	for id: String in jury:
		var moved: int = _doubt(id) - int(doubt_was.get("raw:" + id, _doubt(id)))
		if absi(moved) > absi(most):
			most = moved
			who = id
	cue = ""
	if who != "":
		var lines: Array = rules["cues"]["good" if most < 0 else "bad"]
		cue = lines[(jury.find(who) + called.size() + claims.size()) % lines.size()].format({"name": juror(who)["name"], "who": card(defendant)["title"]})


func _pause() -> void:
	for id: String in jury:
		doubt_was[id] = dots_of_doubt(id)
		doubt_was["raw:" + id] = _doubt(id)


# --- The judge's test ---


func _rest() -> String:
	if stage != "state":
		return "finish with this witness first"
	log = []
	if not part_heard("taking"):
		return _directed("\"Nobody has told this jury that anything was taken.\"", "You never proved there was a robbery")
	if charge == "armed" and not part_heard("firearm"):
		charge = "robbery"
		trust -= 1
		_note("judge", "The gun is gone", "\"Not one witness spoke of a firearm. Armed robbery is out. I'll let robbery go forward.\"", "You charged more than you proved", "bad")
	if charge == "robbery" and not part_heard("fear"):
		charge = "theft"
		_note("judge", "Only theft is left", "\"I heard that money was taken. I didn't hear that anyone was threatened.\"", "Nobody told the jury about the threat", "bad")
	var weighed := _weigh(defendant, _counting())
	if weighed["tie"] < rules["tie"]:
		return _directed("\"I've heard about a robbery. I haven't heard one thing that puts the defendant in that building.\"", "Nothing tied the defendant to the scene")
	if weighed["total"] < rules["enough"]:
		return _directed("\"Everything I've heard could be true and the defendant could still be innocent. I can't send that to a jury.\"", "Too little of it pointed at the defendant")
	_note("judge", "The case goes on", "\"There's enough here for a jury,\" %s says. \"Call your first witness, %s.\"" % [court["judge"], court["defense_short"]], "", "good")
	stage = "ruling"
	return ""


func _directed(words: String, why: String) -> String:
	_note("judge", "Directed verdict", words, why, "bad")
	return _end("dismissed")


# --- The defense's case ---


func _go_on() -> String:
	if stage != "ruling":
		return "not yet"
	log = []
	# The lab's papers and public records come in by agreement, if the defense has them and the jury hasn't.
	var papers := []
	for entry: Dictionary in data["support"][defendant]:
		var id: String = entry["card"]
		if "exculpatory" in entry["rel"] and card(id)["kind"] != "statement" and known_to_defense(id) and admitted.get(id, "") != "lab" and id not in out and id not in papers:
			papers.append(id)
	defense_queue = []
	for info: Dictionary in court["defense_witnesses"][defendant]:
		if _ready(info.get("if", {})):
			defense_queue.append(info["id"])
	var stand: Dictionary = court["testifies"][defendant]
	if stand["always"] or strength() >= stand["at"] or admitted.keys().any(func(id: String) -> bool: return card(id).get("by", "") == defendant and proof_is_confession(id)):
		defense_queue.append(defendant)
	_next_defense()
	var after := log
	log = []
	for id: String in papers:
		_admit(id, "lab")
		_note("defense", "The defense puts in: %s" % card(id)["title"], text_of(id), "", "bad")
	log.append_array(after)
	return ""


func proof_is_confession(id: String) -> bool:
	return data["support"][defendant].any(func(entry: Dictionary) -> bool: return entry["card"] == id and entry["rel"] == ["confessed"])


func _next_defense() -> String:
	if stage == "defense":
		_read_faces()
	log = []
	if defense_queue.is_empty():
		witness = ""
		claims = []
		stage = "closing"
		judge = maxi(judge, 1)
		_start_closing()
		return ""
	_pause()
	stage = "defense"
	judge = maxi(judge, 2)
	var id: String = defense_queue.pop_front()
	_swear(id)
	claims = _story(id)
	for claim: String in claims:
		_learn([claim])
		_admit(claim, "lab")
	_note(id, "%s asks for the whole story." % court["defense"], "\"%s\"" % " ".join(claims.map(func(claim: String) -> String: return card(claim)["text"])))
	return ""


## What a defense witness says. Somebody the detectives pinned down is stuck with it. Somebody they didn't can fit the story to the file.
func _story(id: String) -> Array:
	if id != defendant:
		for info: Dictionary in court["defense_witnesses"][defendant]:
			if info["id"] == id:
				return info["says"].duplicate()
	var said := []
	for slot: Array in court["testifies"][defendant]["says"]:
		for option: Dictionary in slot:
			if _ready(option.get("if", {})):
				said.append(option["card"])
				break
	return said


## Switches which partner is on their feet, before the first question to a defense witness.
func _stand_up(who: String) -> String:
	if stage != "defense" or who not in prosecutors or who == by:
		return "not now"
	if tried.keys().any(func(key: String) -> bool: return key.begins_with(witness + ":")):
		return "you've already started"
	by = who
	return ""


# --- The closing argument, on the board ---


## The board starts as the affidavit that got the arrest approved, less whatever the jury never heard.
func _start_closing() -> void:
	var board := {"subject": defendant, "pins": [], "at": {}}
	for old: Dictionary in inv.submitted:
		if old["kind"] == "arrest" and old["approved"]:
			for entry: Dictionary in old["draft"]["lines"]:
				if entry["in"] and entry["to"] == "subject" and arguable(entry["card"]) and board["pins"].size() < rules["closing"]:
					board["pins"].append({"card": entry["card"], "to": "subject", "rel": entry["rel"]})
	boards = [board]


func arguable(id: String) -> bool:
	return admitted.has(id)


func relations_to(id: String) -> Array:
	return rules["relations"].keys().filter(func(rel: String) -> bool: return rules["relations"][rel]["to"] == ("person" if id == "subject" or card(id)["kind"] == "person" else "item"))


func on_board(_index: int, id: String) -> bool:
	return boards[0]["pins"].any(func(pin: Dictionary) -> bool: return pin["card"] == id or pin["to"] == id)


func _pin(id: String, to: String, rel: String) -> String:
	if stage != "closing":
		return "that's for the closing argument"
	if not arguable(id):
		return "the jury hasn't heard that"
	if id == to or to != "subject" and not on_board(0, to):
		return "choose something on the board"
	if rel not in relations_to(to):
		return "that string doesn't go there"
	for pin: Dictionary in boards[0]["pins"]:
		if pin["card"] == id and pin["to"] == to:
			pin["rel"] = rel
			return ""
	if boards[0]["pins"].size() >= rules["closing"]:
		return "that's as much as a jury will follow"
	boards[0]["pins"].append({"card": id, "to": to, "rel": rel})
	return ""


func _unpin(id: String, to: String) -> String:
	for pin: Dictionary in boards[0]["pins"]:
		if stage == "closing" and pin["card"] == id and pin["to"] == to:
			boards[0]["pins"].erase(pin)
			# Whatever hung from it falls too.
			var held := {"subject": true}
			for step in rules["closing"]:
				for other: Dictionary in boards[0]["pins"]:
					if held.has(other["to"]):
						held[other["card"]] = true
			boards[0]["pins"] = boards[0]["pins"].filter(func(other: Dictionary) -> bool: return held.has(other["to"]))
			return ""
	return "it isn't there"


func _move(id: String, at: Array) -> String:
	boards[0]["at"][id] = at
	return ""


## A string the evidence doesn't bear out. The affidavit called it overstating, and a jury notices too.
func _overstated(pin: Dictionary) -> bool:
	if pin["to"] != "subject":
		return not data["pairs"].any(func(pair: Dictionary) -> bool: return pin["card"] in pair["cards"] and pin["to"] in pair["cards"] and pair["rel"] == pin["rel"])
	if pin["rel"] in ["history", "witnessed"]:
		return false
	for entry: Dictionary in data["support"][defendant]:
		if entry["card"] == pin["card"] and pin["rel"] in entry["rel"]:
			return false
	return true


func _close() -> String:
	if stage != "closing":
		return "it isn't time to close"
	if boards[0]["pins"].is_empty():
		return "you have to say something"
	closing = boards[0]["pins"].duplicate(true)
	var over := closing.filter(_overstated)
	trust -= mini(3, over.size())
	stage = "verdict"
	log = []
	for pin: Dictionary in over.slice(0, 2):
		_note("defense", "%s stands up." % court["defense"], "\"Counsel told you what %s means. You saw it. Did it say that to you?\"" % card(pin["card"])["title"].to_lower(), "You claimed more than it showed", "bad")
	var broken := promises.filter(func(rel: String) -> bool: return proof_of(rel) < rules["proved"])
	trust += -broken.size() if not broken.is_empty() else 1 if not promises.is_empty() else 0
	if not broken.is_empty():
		_note("defense", "%s reads from a notepad." % court["defense"], "\"On the first day counsel told you this. '%s' Did you?\"" % promise_text(broken[0]), "A promise you didn't keep", "bad")
	_deliberate()
	return ""


# --- The verdict ---


func _deliberate() -> void:
	votes = []
	for id: String in jury:
		var left := _doubt(id)
		votes.append({"juror": id, "left": left, "first": left <= 0, "final": left <= 0, "reason": ""})
	var guilty := votes.filter(func(vote: Dictionary) -> bool: return vote["first"]).size()
	# Five people can bring round a sixth who is close.
	for vote: Dictionary in votes:
		if guilty == jury.size() - 1:
			vote["final"] = vote["left"] <= rules["sway"]
		elif guilty == 1:
			vote["final"] = vote["left"] <= -int(rules["sway"])
	for vote: Dictionary in votes:
		vote["reason"] = _reason(vote)
	guilty = votes.filter(func(vote: Dictionary) -> bool: return vote["final"]).size()
	outcome = "guilty" if guilty == jury.size() else "acquitted" if guilty == 0 else "hung"


func _reason(vote: Dictionary) -> String:
	var info := juror(vote["juror"])
	if vote["final"] and not vote["first"]:
		return "I held out for a while. The others walked me through it, and I couldn't answer them."
	if vote["first"] and not vote["final"]:
		return "I'd have convicted. The others kept asking me questions I couldn't answer."
	var met := _met(vote["juror"])
	if vote["final"] == met:
		return info["yes" if met else "no"]
	var place := jury.find(vote["juror"])
	if vote["final"]:
		var strong: Array = rules["convinced"].keys().filter(func(rel: String) -> bool: return proof_of(rel) >= rules["proved"])
		strong.sort_custom(func(a: String, b: String) -> bool: return proof_of(a) > proof_of(b))
		return rules["convinced"][strong[place % strong.size()]] if not strong.is_empty() else info["yes"]
	if rival()["who"] != "" and place % 2 == 0:
		return "I kept thinking about %s." % card(rival()["who"])["title"]
	var gaps: Array = rules["missing"].keys()
	gaps.sort_custom(func(a: String, b: String) -> bool: return proof_of(a) < proof_of(b))
	return rules["missing"][gaps[place % 3]]


func _read_verdict() -> String:
	if stage != "verdict":
		return "there's no verdict yet"
	if outcome == "hung" and attempt == 1:
		stage = "hung"
		return ""
	return _end("dropped" if outcome == "hung" else outcome)


## A jury that can't agree allows one more trial. Everything has to be proved again to six new people.
func _retry() -> String:
	if stage != "hung":
		return "there's no new trial"
	attempt += 1
	outcome = ""
	for kept: Dictionary in [admitted, taken_back, shaken, pinned, tried, used, composure, was, doubt_was, insight]:
		kept.clear()
	for list_: Array in [called, attacks, landed, caught, claims, closing, votes, log, promises, found_out]:
		list_.clear()
	hurt = 0
	gained = 0
	trust = 0
	rough = 0
	cue = ""
	judge = rules["judge"]
	_draw_panel()
	return ""


func _end(result: String) -> String:
	outcome = result
	stage = "over"
	return ""


# --- Bookkeeping ---


func _learn(ids: Array) -> Array:
	var fresh := []
	for id: String in ids:
		if data["cards"].has(id) and id not in case_file:
			case_file.append(id)
			fresh.append(id)
	return fresh


func _titles(ids: Array) -> String:
	return ", ".join(ids.map(func(id: String) -> String: return card(id)["title"]))


func _note(who: String, title: String, text: String, tag := "", tone := "") -> void:
	log.append({"who": who, "title": title, "text": text, "tag": tag, "tone": tone})


func _link(good: bool, text: String) -> void:
	if not links.any(func(link: Dictionary) -> bool: return link["text"] == text):
		links.append({"good": good, "text": text})


## The trial's part of the campaign record. Arrests count for the Department and convictions for the Office.
func record() -> Dictionary:
	return {"defendant": defendant, "charge": charge, "outcome": outcome, "conviction": outcome in ["guilty", "plea"], "attempts": attempt, "prosecutors": prosecutors.duplicate(),
		"hidden": hidden.duplicate(), "found_out": found_out.duplicate(), "kept_out": out.duplicate(), "called": called.duplicate(), "caught": caught.duplicate(),
		"votes": votes.map(func(vote: Dictionary) -> Dictionary: return {"juror": vote["juror"], "guilty": vote["final"]}), "links": links.duplicate(true)}
