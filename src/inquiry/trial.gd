extends RefCounted
## The State's case after an arrest, from the charge to the verdict. No dice: the same play always gets the same trial.
## It reads the finished investigation and never changes it. Commands arrive through Inquiry.dispatch().

const Catalog := preload("res://src/io/catalog.gd")

const WEEKS := 4
const PANEL := 10
const INTERVIEWS := 5
const STRIKES := 3
const SEATS := 6
const PROMISES := 3
const WITNESSES := 5
const QUESTIONS := 4
const EXTRA_QUESTIONS := 2
const CROSS_LINES := 2  # attacks the defense makes on one witness
const CROSS_QUESTIONS := 5  # yours, for each defense witness
const CLOSING := 6
const CLOSING_EXTRA := 2
const JUDGE_PATIENCE := 3
const TRUST := 2
const PROVED := 2  # points that make a strand count as proved
const FULL := 3
const TESTIFIES_AT := 4  # proved strands that force the defendant to explain himself
const GOOD_FAITH_FROM := "1984-07-05"  # US v. Leon. Before this, evidence from a faulty warrant is lost.
const CONCERN := 2  # what a juror's own question is worth, answered or not
const SWAY := 2  # how far five jurors can move the sixth

var data: Dictionary
var file: Dictionary  # what the investigation handed over: setup, defendant, date, cards, case_file, people, grounds, numbers
var defendant := ""
var numbers := {}  # evidence -> exhibit number, the same as in the Case File
var stage := "charge"  # charge, pretrial, jury, opening, state, witness, cross, redirect, ruling, defense, closing, verdict, hung, over
var case_file: Array = []
var charge := ""
var plan := {}  # part of the charge -> card
var prosecutors: Array = []
var techniques: Array = []  # prosecutors whose technique is unused
var weeks := WEEKS
var prepared: Array = []
var alibi_checked := false
var motion_answered := false
var suppressed := false
var offered := false
var hidden: Array = []
var disclosed := false
var panel: Array = []
var asked: Array = []
var struck: Array = []
var defense_struck := ""
var jury: Array = []
var promises: Array = []
var called: Array = []
var witness := ""
var questions := 0
var admitted: Array = []
var shaken := {}  # card -> true
var doubts := {}  # rival -> true, raised by the defense
var attacks: Array = []  # still to come from the defense
var landed: Array = []
var judge := JUDGE_PATIENCE
var trust := TRUST
var defense_queue: Array = []
var lines := {}  # defense line -> "", "pinned", "slipped" or "broken"
var tried := {}
var bonus := {}  # strand -> points won in cross-examination
var argued: Array = []
var votes: Array = []  # {juror, first, final, reason}
var outcome := ""
var attempt := 1
var log: Array[Dictionary] = []


func _init(investigation: Dictionary) -> void:
	file = investigation
	defendant = file["defendant"]
	numbers = file["numbers"]
	data = _brief(Catalog.load_json("res://data/inquiry/%s_court.json" % file["setup"]["case"]), defendant)
	case_file = file["case_file"].duplicate()
	_note("The State's file", "%s is in the county jail. %s will defend, and %s has the case." % [card(defendant)["title"], data["defense"], data["judge"]])


## Joins what every trial in this case shares with what changes from one defendant to the next.
static func _brief(court: Dictionary, who: String) -> Dictionary:
	var own: Dictionary = court["defendants"][who]
	court.erase("defendants")
	for key: String in own:
		if key == "foundation":
			court[key].merge(own[key], true)
		else:
			court[key] = own[key]
	for info: Dictionary in court["jurors"]:
		info.merge(own["juror_notes"].get(info["id"], {}), true)
	return court


func dispatch(command: Dictionary) -> String:
	match command["type"]:
		"charge": return _charge(command["charge"], command["plan"], command["prosecutors"])
		"drop": return _drop()
		"prepare": return _prepare(command["witness"])
		"check_alibi": return _check_alibi()
		"answer_motion": return _answer_motion()
		"offer": return _offer(command["charge"])
		"disclose": return _disclose(command["hidden"])
		"trial": return _go_to_trial()
		"interview": return _interview(command["juror"])
		"strike": return _strike(command["juror"])
		"seat": return _seat()
		"open": return _open(command["promises"])
		"call": return _call(command["witness"])
		"question": return _question(command["card"])
		"more_time": return _more_time()
		"stipulate": return _stipulate(command["card"])
		"pass": return _pass()
		"object": return _object(command["reason"])
		"allow": return _allow()
		"repair": return _repair(command["card"])
		"rest": return _rest()
		"go_on": return _go_on()
		"pin_line": return _pin_line(command["line"])
		"box_in": return _box_in()
		"challenge": return _challenge(command["line"], command["card"])
		"done": return _done()
		"close_case": return _close_case(command["cards"])
		"retry": return _retry()
	return "unknown command"


# --- What the player can see ---


func card(id: String) -> Dictionary:
	return data["extra_cards"][id] if data["extra_cards"].has(id) else file["cards"][id]


func witness_title(id: String) -> String:
	if data["special"].has(id):
		return data["special"][id]["title"]
	return data["defense_witnesses"][id]["title"] if data["defense_witnesses"].has(id) else card(id)["title"]


func part_title(id: String) -> String:
	return data["parts"][id]["name"].replace("%s", card(defendant)["title"])


## Witnesses who can identify an exhibit. Anything else marked at a scene can come in through the detective.
func foundation(id: String) -> Array:
	return data["foundation"].get(id, ["det"] if id.begins_with("n_") else [])


func juror(id: String) -> Dictionary:
	for info: Dictionary in data["jurors"]:
		if info["id"] == id:
			return info
	return {}


## Everyone the State could call.
func witnesses() -> Array:
	return data["witnesses"].keys().filter(func(id: String) -> bool:
		if id == "lab":
			return case_file.any(func(c: String) -> bool: return "lab" in foundation(c))
		return id == "det" or (id in case_file and (file["people"].has(id) or not data["unreachable"].has(id))))


func has_technique(id: String) -> bool:
	return id in techniques


## The search can be challenged only if it found something.
func motion_pending() -> bool:
	return data.has("search") and data["search"]["card"] in case_file


## The judge has kept this out.
func is_out(id: String) -> bool:
	return suppressed and id == data["search"]["card"]


## From July 5, 1984, police who relied honestly on a signed warrant can keep what it found, if the State argues it.
func good_faith() -> bool:
	return file["date"] >= GOOD_FAITH_FROM


## Cards the defense is entitled to see, because they help its side.
func must_disclose() -> Array:
	return case_file.filter(func(id: String) -> bool: return id in data["helps_defense"])


func seated_so_far() -> Array:
	return panel.filter(func(id: String) -> bool: return id not in struck)


func question_problem(id: String) -> String:
	if stage != "witness":
		return "no witness is on the stand"
	if questions <= 0:
		return "no questions left for this witness"
	if id not in case_file:
		return "it isn't in the Case File"
	if tried.has("%s:%s" % [witness, id]):
		return "you've already asked them that"
	if id in admitted:
		return "the jury has already heard it"
	if is_out(id):
		return "the judge has kept this out"
	return ""


func repair_problem(id: String) -> String:
	return "" if stage == "redirect" and id in case_file else "choose something"


func challenge_problem(line: String, id: String) -> String:
	if stage != "defense" or line not in current_lines():
		return "choose something they said"
	if questions <= 0:
		return "no questions left for this witness"
	if lines[line] in ["broken", "slipped"]:
		return "that's as far as it goes"
	if id not in case_file or card(id)["kind"] not in ["evidence", "statement"]:
		return "choose evidence or a statement"
	if id in data["forbidden"]:
		return "the judge won't allow that one"
	if tried.has("%s:%s" % [line, id]):
		return "you've already tried that"
	if id not in admitted and card(id).get("by", "") != witness and not data["extra_cards"].has(id):
		return "the jury hasn't heard that. It had to come in during your own case"
	return ""


## Points the Case File says something about. Only these can be promised in the opening.
func promisable() -> Array:
	return data["strands"].keys().filter(func(id: String) -> bool:
		if id == "lies":
			return data["lie_pairs"].any(func(pair: Array) -> bool: return pair[0] in case_file)
		return data["strands"][id]["worth"].keys().any(func(c: String) -> bool: return c in case_file and not is_out(c)))


func part_heard(part: String) -> bool:
	return data["parts"][part]["cards"].any(func(id: String) -> bool: return id in admitted)


func current_lines() -> Array:
	if stage != "defense" or witness == "":
		return []
	return data["defense_witnesses"][witness]["lines"].keys().filter(func(id: String) -> bool: return lines.has(id))


func defense_line(id: String) -> Dictionary:
	return data["defense_witnesses"][witness]["lines"][id]


func closing_size() -> int:
	return CLOSING + (CLOSING_EXTRA if has_technique("blake") else 0)


# --- How the case stands. The screens don't show these before the verdict. ---


func level(strand: String) -> int:
	var total := int(bonus.get(strand, 0))
	for id: String in data["strands"][strand]["worth"]:
		if _counts(id):
			total += int(data["strands"][strand]["worth"][id])
	if strand == "lies":
		for pair: Array in data["lie_pairs"]:
			if pair[0] in admitted and pair[1].any(_counts):
				total += 1
	return mini(FULL, total)


func proved() -> Array:
	return data["strands"].keys().filter(func(id: String) -> bool: return level(id) >= PROVED)


## Other people the jury has reason to suspect and nobody has ruled out.
func open_rivals() -> Array:
	return data["clears"].keys().filter(func(id: String) -> bool:
		if not doubts.has(id) and not data["raises"].get(id, []).any(func(c: String) -> bool: return c in admitted):
			return false
		var total := 0
		for c: String in data["clears"][id]:
			total += int(data["clears"][id][c]) if _counts(c) else 0
		return total < PROVED)


func _counts(id: String) -> bool:
	return id in admitted and not shaken.has(id)


# --- The charge ---


func _charge(id: String, pins: Dictionary, team: Array) -> String:
	if stage != "charge":
		return "the charge is filed"
	if not data["charges"].has(id):
		return "choose a charge"
	if team.size() != 2 or team[0] == team[1] or not team.all(func(p: String) -> bool: return data["prosecutors"].has(p)):
		return "choose two prosecutors"
	for part: String in data["charges"][id]["parts"]:
		if pins.get(part, "") not in case_file:
			return "say how you'll prove every part of the charge"
	charge = id
	plan = pins.duplicate()
	prosecutors = team.duplicate()
	techniques = team.duplicate()
	stage = "pretrial"
	_note("Charge filed: %s" % data["charges"][id]["name"], data["alibi"]["notice"])
	if motion_pending():
		_note("Motion to suppress", data["search"]["motion"] % data["defense"])
	return ""


func _drop() -> String:
	if stage not in ["charge", "pretrial", "hung"]:
		return "it's too late to drop the case"
	return _end("dropped")


# --- Before trial ---


func _spend_week() -> String:
	if stage != "pretrial":
		return "that's for before the trial"
	if weeks <= 0:
		return "there are no weeks left"
	weeks -= 1
	return ""


func _prepare(id: String) -> String:
	if id not in witnesses() or id in prepared or id == "lab":
		return "you can't prepare them"
	var problem := _spend_week()
	if problem == "":
		prepared.append(id)
		_note("Prepared: %s" % witness_title(id), "You go through the hard questions before %s can ask them." % data["defense"])
	return problem


func _check_alibi() -> String:
	if alibi_checked:
		return "you've already checked"
	var problem := _spend_week()
	if problem == "":
		alibi_checked = true
		case_file.append(data["alibi"]["card"])
		_note("Checked: %s" % data["alibi"]["name"], card(data["alibi"]["card"])["text"])
	return problem


func _answer_motion() -> String:
	if not motion_pending() or motion_answered:
		return "there's nothing to answer"
	var problem := _spend_week()
	if problem == "":
		motion_answered = true
		_note("Motion answered", "You write that the detectives took what they had to a judge and relied on the warrant the judge signed." if good_faith()
				else "You write that the warrant was sound. If it wasn't, no argument will save what it found.")
	return problem


## A plea depends on how the file looks to the defense, not on whether it is right.
func _offer(id: String) -> String:
	if stage not in ["pretrial", "hung"] or offered:
		return "you can't make an offer now"
	if id not in ["robbery", "theft"] or (id == "robbery" and charge == "theft"):
		return "choose a lesser charge"
	offered = true
	var strong := 0
	for strand: String in data["strands"]:
		var total := 0
		for c: String in data["strands"][strand]["worth"]:
			total += int(data["strands"][strand]["worth"][c]) if c in case_file else 0
		strong += int(total >= PROVED)
	if strong >= (6 if id == "robbery" else 5):
		charge = id
		_note("Offer accepted", "%s reads your file twice and calls back the same afternoon." % data["defense"])
		return _end("plea")
	_note("Offer refused", "\"I've read your file,\" %s says. \"We'll see you in court.\"" % data["defense"])
	return ""


func _disclose(kept: Array) -> String:
	if stage != "pretrial" or disclosed:
		return "the file has gone over"
	if not kept.all(func(id: String) -> bool: return id in must_disclose() and kept.count(id) == 1):
		return "you can only hold back what's on the list"
	hidden = kept.duplicate()
	disclosed = true
	_note("The file goes to the defense", "Everything is in the box." if hidden.is_empty() else "Something stays behind in your drawer.")
	return ""


func _go_to_trial() -> String:
	if stage != "pretrial":
		return "the trial has started"
	if not disclosed:
		return "send the defense its copy of the file first"
	if motion_pending():
		var search: Dictionary = data["search"]
		var grounds: Array = file["grounds"].get(search["place"], [])
		var strong := grounds.filter(func(id: String) -> bool: return id in search["strong"]).size()
		suppressed = strong == 0 or (strong == 1 and not (motion_answered and good_faith()))
		if suppressed:
			_note(search["title_out"], search["out"] % data["judge"], "Your grounds: %s" % _titles(grounds), "bad")
		else:
			_note(search["title_in"], search["in"] % data["judge"], "Your grounds: %s" % _titles(grounds))
	_draw_panel()
	return ""


# --- The jury ---


func _draw_panel() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = int(file["setup"].get("panel", 0)) * 10 + attempt
	var pool: Array = data["jurors"].map(func(info: Dictionary) -> String: return info["id"])
	panel = []
	while panel.size() < PANEL:
		panel.append(pool.pop_at(dice.randi() % pool.size()))
	asked = []
	struck = []
	stage = "jury"


func _interview(id: String) -> String:
	if stage != "jury" or id not in panel or id in asked:
		return "you can't ask them"
	if asked.size() >= INTERVIEWS:
		return "the judge wants to move on"
	asked.append(id)
	return ""


func _strike(id: String) -> String:
	if stage != "jury" or id not in panel:
		return "you can't strike them"
	if id in struck:
		struck.erase(id)
	elif struck.size() >= STRIKES:
		return "you have no strikes left"
	else:
		struck.append(id)
	return ""


## The defense strikes the first juror your file already suits. Then the first six sit.
func _seat() -> String:
	if stage != "jury":
		return "the jury is seated"
	var left := seated_so_far()
	defense_struck = left[0]
	for id: String in left:
		var want: Dictionary = juror(id)["want"]
		if want.has("strand") and data["strands"][want["strand"]]["worth"].keys().any(func(c: String) -> bool: return c in case_file and not is_out(c)):
			defense_struck = id
			break
	left.erase(defense_struck)
	jury = left.slice(0, SEATS)
	stage = "opening"
	_note("The jury is seated", "%s strikes %s. Six people take their seats." % [data["defense"], juror(defense_struck)["name"]])
	return ""


func _open(chosen: Array) -> String:
	if stage != "opening":
		return "that's for the opening statement"
	if chosen.size() > PROMISES or not chosen.all(func(id: String) -> bool: return id in promisable() and chosen.count(id) == 1):
		return "promise up to three things"
	promises = chosen.duplicate()
	stage = "state"
	log = []
	for id: String in promises:
		_note("You tell the jury", "\"%s\"" % data["strands"][id]["promise"])
	return ""


# --- The State's witnesses ---


func _call(id: String) -> String:
	if stage != "state":
		return "you can't call anyone now"
	if id not in witnesses() or id in called:
		return "you can't call them"
	if called.size() >= WITNESSES:
		return "the judge won't give you any more witnesses"
	called.append(id)
	witness = id
	questions = QUESTIONS
	stage = "witness"
	log = []
	_note("", "%s takes the oath and sits down." % witness_title(id))
	return ""


func _question(id: String) -> String:
	var problem := question_problem(id)
	if problem != "":
		return problem
	questions -= 1
	tried["%s:%s" % [witness, id]] = true
	var info := card(id)
	var known: Dictionary = data["witnesses"][witness]["topics"]
	var said := "%s." % info["title"]
	if id in data["forbidden"]:
		judge = maxi(0, judge - 2)
		trust -= 1
		_note(said, "%s is on his feet before you finish. The judge sends the jury out. \"A man's decision to stop talking is not evidence, counsel. Do that again and we start over.\"" % data["defense"], "He asked to stop, and the jury can't be told that. It cost you", "bad")
	elif known.has(id):
		_note(said, known[id]["text"], _admit(known[id]["gives"]), "good")
	elif info["kind"] == "statement" and (info["by"] == witness or (witness == "det" and info["by"] == defendant)):
		var text: String = data["fronts"].get(id, info["text"])
		if witness == "det":
			text = "The detective reads from the notebook. \"He said, %s\"" % info["text"].trim_prefix("\"")
		_note(said, text, _admit([id]), "good")
	elif info["kind"] == "statement":
		judge = maxi(0, judge - 1)
		_note(said, "\"Hearsay.\" \"Sustained. If %s has something to say, counsel, call %s.\"" % [card(info["by"])["title"], card(info["by"])["title"]], "A witness can't repeat what somebody else told them", "bad")
	elif info["kind"] == "evidence" and witness in foundation(id):
		_note(said, "%s looks it over and tells the jury what it is. %s" % [witness_title(witness), info["text"]], _admit([id]), "good")
	elif info["kind"] == "evidence" and foundation(id).is_empty():
		_note(said, "\"Objection. That's about what sort of person he is, not what happened.\" \"Sustained.\"", "The judge won't let this in through anyone", "bad")
	elif info["kind"] == "evidence":
		_note(said, "\"I've never seen that before.\" The judge waits. You put it back on the table.", "Someone who can identify it has to bring it in", "bad")
	else:
		_note(said, "\"I don't think I can help you with that.\"")
	return ""


func _admit(ids: Array) -> String:
	var fresh := ids.filter(func(id: String) -> bool: return id not in admitted)
	for id: String in fresh:
		admitted.append(id)
		if id not in case_file:
			case_file.append(id)
	return "In evidence: %s" % _titles(fresh) if not fresh.is_empty() else ""


func _more_time() -> String:
	if stage != "witness" or not has_technique("reyes"):
		return "you can't do that now"
	techniques.erase("reyes")
	questions += EXTRA_QUESTIONS
	return ""


func _stipulate(id: String) -> String:
	if stage != "state" or not has_technique("cole"):
		return "you can't do that now"
	if id not in case_file or id in admitted or card(id)["kind"] != "evidence" or foundation(id).is_empty():
		return "choose an exhibit the jury hasn't seen"
	if data.has("search") and id == data["search"]["card"]:
		return "the defense will never agree to that one"
	techniques.erase("cole")
	_note("Both sides agree", "%s is read to the jury. %s" % [card(id)["title"], card(id)["text"]], _admit([id]), "good")
	return ""


## Hands the witness to the defense.
func _pass() -> String:
	if stage != "witness":
		return "no witness is on the stand"
	attacks = []
	landed = []
	var blunted := []
	for attack: Dictionary in data["witnesses"][witness]["cross"]:
		if not _attack_ready(attack.get("if", {})):
			continue
		if _attack_blunted(attack):
			blunted.append(attack)
		elif attacks.size() < CROSS_LINES:
			attacks.append(attack)
	log = []
	for attack: Dictionary in blunted:
		var covered: Array = attack["unless"].filter(func(id: String) -> bool: return id in admitted)
		var reason := "The jury has already heard: %s" % _titles(covered) if not covered.is_empty() else "You prepared them for this"
		_note(data["defense"], "\"%s\"\n\nThe answer comes straight back, and he moves on." % attack["text"], reason, "good")
	if attacks.is_empty():
		_note("", "%s has nothing that hurts." % data["defense"])
		_after_witness()
	else:
		stage = "cross"
	return ""


func _attack_ready(when: Dictionary) -> bool:
	if when.has("charge") and when["charge"] != charge:
		return false
	if when.has("known") and not ([when["known"]] + when.get("or", [])).any(func(id: String) -> bool: return id in case_file and id not in hidden):
		return false
	if when.has("lacks") and when["lacks"] in case_file:
		return false
	if when.has("admitted") and when["admitted"] not in admitted:
		return false
	return not when.has("bad") or file["people"].get(defendant, {"bad": 0})["bad"] >= int(when["bad"])


func _attack_blunted(attack: Dictionary) -> bool:
	return attack["unless"].any(func(id: String) -> bool: return witness in prepared if id == "prep" else id in admitted)


func _object(reason: String) -> String:
	if stage != "cross":
		return "there's nothing to object to"
	if not data["objections"].has(reason):
		return "choose a reason"
	if judge <= 0:
		return "the judge has heard enough objections from you"
	var attack: Dictionary = attacks[0]
	if attack.get("objection", "") == reason:
		attacks.pop_front()
		_note(data["defense"], "\"%s\"\n\n\"Objection. %s.\" \"Sustained. Don't answer that.\"" % [attack["text"], data["objections"][reason]], "The jury never hears the answer", "good")
		_next_attack()
	else:
		judge -= 1
		_note("Objection", "\"%s.\" \"Overruled.\" The judge looks at you a moment longer than necessary." % data["objections"][reason], "That question was allowed", "bad")
		_allow()
	return ""


func _allow() -> String:
	if stage != "cross":
		return "nobody is waiting on you"
	var attack: Dictionary = attacks.pop_front()
	landed.append(attack)
	for id: String in attack.get("shakes", []):
		shaken[id] = true
	if attack.has("raises"):
		doubts[attack["raises"]] = true
	trust += int(attack.get("trust", 0))
	_note(data["defense"], "\"%s\"\n\n%s" % [attack["text"], attack["answer"]], attack["why"].trim_suffix("."), "bad")
	_next_attack()
	return ""


func _next_attack() -> void:
	if attacks.is_empty():
		if landed.any(func(attack: Dictionary) -> bool: return not attack["repair"].is_empty()):
			stage = "redirect"
		else:
			_after_witness()


## One question to mend the damage. An empty card lets the witness go.
func _repair(id: String) -> String:
	if id != "" and repair_problem(id) != "":
		return repair_problem(id)
	if stage != "redirect":
		return "the witness has gone"
	if id != "":
		var mended := false
		for attack: Dictionary in landed:
			if id in attack["repair"]:
				mended = true
				_mend(attack)
				_note("One more question: %s." % card(id)["title"], attack["repaired"], "That helped", "good")
				break
		if not mended:
			_note("One more question: %s." % card(id)["title"], "It doesn't answer what the jury just heard.", "The damage stands", "bad")
	_after_witness()
	return ""


func _mend(attack: Dictionary) -> void:
	landed.erase(attack)
	for id: String in attack.get("shakes", []):
		if not landed.any(func(other: Dictionary) -> bool: return id in other.get("shakes", [])):
			shaken.erase(id)
	if attack.has("raises"):
		doubts.erase(attack["raises"])


func _after_witness() -> void:
	witness = ""
	stage = "state"


# --- The judge's test ---


func _rest() -> String:
	if stage != "state":
		return "finish with this witness first"
	log = []
	if not part_heard("taking"):
		_note("Case dismissed", "\"Nobody has told this jury that anything was taken,\" %s says." % data["judge"], "You never proved there was a robbery", "bad")
		return _end("dismissed")
	if charge == "armed" and not part_heard("firearm"):
		charge = "robbery"
		trust -= 1
		_note("The gun is gone", "\"Not one witness saw a firearm. Armed robbery is out. I'll let robbery go forward.\"", "You charged more than you could prove", "bad")
	if charge != "theft" and not part_heard("fear"):
		charge = "theft"
		_note("Only theft is left", "\"I heard that money was handed over. I didn't hear that anyone was threatened.\"", "Nobody told the jury about the threat", "bad")
	var pointing := proved().filter(func(id: String) -> bool: return id not in ["motive", "lies"])
	var rivals := open_rivals()
	if pointing.size() < 2 or (pointing.size() < 3 and not rivals.is_empty()):
		var why := "Too little of your evidence pointed at him"
		if pointing.size() >= 2:
			why = "Your evidence fit %s just as well" % " and ".join(rivals.map(func(id: String) -> String: return card(id)["title"]))
		_note("Case dismissed", "\"Everything I've heard could be true and this man could still be innocent. I can't send that to a jury.\"", why, "bad")
		return _end("dismissed")
	_note("The case goes on", "\"There's enough here for a jury,\" %s says. \"Call your first witness, Mr. %s.\"" % [data["judge"], data["defense"].get_slice(" ", 1)], "", "good")
	stage = "ruling"
	return ""


# --- The defense ---


func _go_on() -> String:
	if stage != "ruling":
		return "not yet"
	defense_queue = data["defense_witnesses"].keys().filter(func(id: String) -> bool:
		return id != defendant or proved().size() >= TESTIFIES_AT)
	_next_defense()
	return ""


func _next_defense() -> void:
	log = []
	if defense_queue.is_empty():
		witness = ""
		stage = "closing"
		return
	stage = "defense"
	witness = defense_queue.pop_front()
	questions = CROSS_QUESTIONS
	var info: Dictionary = data["defense_witnesses"][witness]
	for id: String in info["lines"]:
		if not info["lines"][id].has("if") or info["lines"][id]["if"] in admitted:
			lines[id] = ""


func _pin_line(line: String) -> String:
	if line not in current_lines() or lines[line] != "":
		return "there's nothing to pin down"
	if questions <= 0:
		return "no questions left for this witness"
	questions -= 1
	_pin(line)
	return ""


func _pin(line: String) -> void:
	lines[line] = "pinned"
	_note(defense_line(line)["title"], defense_line(line)["pin"]["text"])


func _box_in() -> String:
	if stage != "defense" or not has_technique("grant"):
		return "you can't do that now"
	techniques.erase("grant")
	for line: String in current_lines():
		if lines[line] == "":
			_pin(line)
	return ""


func _challenge(line: String, id: String) -> String:
	var problem := challenge_problem(line, id)
	if problem != "":
		return problem
	questions -= 1
	tried["%s:%s" % [line, id]] = true
	var info := defense_line(line)
	var said := "%s: %s." % [info["title"], card(id)["title"]]
	if id not in info["contradicts"]:
		trust -= 1
		_note(said, "\"I don't see how that changes anything.\" A juror frowns at you.", "That doesn't contradict them", "bad")
	elif info["pin"]["locks"] and lines[line] != "pinned":
		lines[line] = "slipped"
		_note(said, "\"Well, I might not have put that very well. What I meant was...\"", "You hadn't pinned them down, so they changed their answer", "bad")
	else:
		lines[line] = "broken"
		if data["extra_cards"].has(id):
			_admit([id])
		bonus[info["strand"]] = int(bonus.get(info["strand"], 0)) + 1
		bonus["lies"] = int(bonus.get("lies", 0)) + (2 if witness == defendant else 1)
		_note(said, info["broken"], "Their story breaks in front of the jury", "good")
	return ""


func _done() -> String:
	if stage != "defense":
		return "nobody is on the stand"
	# A story nobody shook does some good for the defense.
	for line: String in current_lines():
		var strand: String = defense_line(line)["strand"]
		if lines[line] != "broken" and strand != "" and level(strand) < PROVED:
			bonus[strand] = int(bonus.get(strand, 0)) - 1
	_next_defense()
	return ""


# --- Closing and verdict ---


func _close_case(cards: Array) -> String:
	if stage != "closing":
		return "it isn't time to close"
	if cards.is_empty() or cards.size() > closing_size():
		return "that's more than the jury will follow"
	if not cards.all(func(id: String) -> bool: return id in admitted and cards.count(id) == 1):
		return "you can only argue what the jury has heard"
	argued = cards.duplicate()
	_deliberate()
	return ""


## Did the closing tie this strand together?
func was_argued(strand: String) -> bool:
	if data["strands"][strand]["worth"].keys().any(func(id: String) -> bool: return id in argued):
		return true
	return strand == "lies" and data["lie_pairs"].any(func(pair: Array) -> bool: return pair[0] in argued or pair[1].any(func(id: String) -> bool: return id in argued))


func kept_promises() -> Array:
	return promises.filter(func(id: String) -> bool: return level(id) >= PROVED)


func jury_trust() -> int:
	return trust + kept_promises().size() - (promises.size() - kept_promises().size())


func case_score() -> int:
	var total := 0
	for strand: String in data["strands"]:
		total += maxi(0, level(strand)) if was_argued(strand) else clampi(level(strand), 0, 1)
	return total + clampi(jury_trust() - TRUST, -2, 2) - 2 * open_rivals().size()


func _deliberate() -> void:
	votes = []
	var score := case_score()
	for id: String in jury:
		var met := _satisfied(juror(id)["want"])
		var margin := score + (CONCERN if met else -CONCERN) - int(juror(id)["bar"])
		votes.append({"juror": id, "met": met, "margin": margin, "first": margin >= 0, "final": margin >= 0, "reason": ""})
	var guilty := votes.filter(func(vote: Dictionary) -> bool: return vote["first"]).size()
	if guilty == SEATS - 1:
		for vote: Dictionary in votes:
			vote["final"] = vote["margin"] >= -SWAY
	elif guilty == 1:
		for vote: Dictionary in votes:
			vote["final"] = vote["margin"] >= SWAY
	for vote: Dictionary in votes:
		vote["reason"] = _reason(vote)
	guilty = votes.filter(func(vote: Dictionary) -> bool: return vote["final"]).size()
	stage = "verdict"
	if guilty == SEATS:
		outcome = "overturned" if not hidden.is_empty() else "guilty"
	elif guilty == 0:
		outcome = "acquitted"
	else:
		outcome = "hung"


func _satisfied(want: Dictionary) -> bool:
	if want.has("cards"):
		return want["cards"].any(_counts)
	if want.has("strand"):
		return level(want["strand"]) >= PROVED
	if want.has("police"):
		return not suppressed and file["people"].get(defendant, {"bad": 0})["bad"] == 0 and not admitted_forbidden()
	if want.has("rivals"):
		return open_rivals().is_empty()
	if want.has("promises"):
		return not promises.is_empty() and kept_promises().size() == promises.size()
	return not want.has("trust") or jury_trust() >= int(want["trust"])


func admitted_forbidden() -> bool:
	return data["forbidden"].any(func(id: String) -> bool: return tried.has("det:" + id))


func _reason(vote: Dictionary) -> String:
	var info := juror(vote["juror"])
	if vote["final"] and not vote["first"]:
		return "I held out for a while. The others walked me through it, and I couldn't answer them."
	if vote["final"]:
		if vote["met"]:
			return info["yes"]
		# Jurors who weren't answered on their own question each settle on a different strong point.
		var strong := proved()
		strong.sort_custom(func(a: String, b: String) -> bool: return level(a) > level(b))
		if strong.is_empty():
			return data["fallback"]
		var place := jury.filter(func(id: String) -> bool: return votes.any(func(v: Dictionary) -> bool: return v["juror"] == id and v["final"] and v["first"] and not v["met"])).find(vote["juror"])
		return data["strands"][strong[place % strong.size()]]["convinced"]
	if vote["first"]:
		return "I'd have convicted. The others kept asking me questions I couldn't answer."
	if not vote["met"]:
		return info["no"]
	return data["rivals"][open_rivals()[0]] if not open_rivals().is_empty() else _missing(vote["juror"])


## Jurors who weren't convinced each name a different gap, worst first.
func _missing(id: String) -> String:
	var gaps: Array = data["strands"].keys().filter(func(strand: String) -> bool: return level(strand) < PROVED)
	if gaps.is_empty():
		gaps = data["strands"].keys()
	gaps.sort_custom(func(a: String, b: String) -> bool: return level(a) < level(b))
	return data["strands"][gaps[jury.find(id) % gaps.size()]]["missing"]


## Reads the verdict, or sends a hung jury home.
func finish_verdict() -> String:
	if outcome != "hung":
		return _end(outcome)
	if attempt >= 2:
		return _end("dropped")
	stage = "hung"
	return ""


func _retry() -> String:
	if stage == "verdict":
		return finish_verdict()
	if stage != "hung":
		return "there's no new trial"
	attempt += 1
	outcome = ""
	case_file = case_file.filter(func(id: String) -> bool: return id in file["case_file"] or data["extra_cards"].has(id))
	called = []
	admitted = []
	shaken = {}
	doubts = {}
	tried = {}
	bonus = {}
	lines = {}
	judge = JUDGE_PATIENCE
	trust = TRUST
	techniques = prosecutors.duplicate()
	log = []
	_draw_panel()
	return ""


func _end(result: String) -> String:
	outcome = result
	stage = "over"
	return ""


## What the investigation did to the trial, for the last screen: {good, text}.
func links() -> Array:
	var suspect: Dictionary = file["people"].get(defendant, {"shown": [], "lawyer": false, "bad": 0})
	return data["links"].filter(func(link: Dictionary) -> bool:
		if link.has("has") and not link["has"].any(func(id: String) -> bool: return id in file["case_file"]):
			return false
		if link.has("lacks") and link["lacks"].any(func(id: String) -> bool: return id in file["case_file"]):
			return false
		if link.has("shown") and not link["shown"].any(func(id: String) -> bool: return id in suspect["shown"]):
			return false
		if link.has("suppressed") and (panel.is_empty() or link["suppressed"] != suppressed):
			return false
		return not (link.has("lawyer") and not suspect["lawyer"]) and not (link.has("bad") and suspect["bad"] < int(link["bad"])))


func _titles(ids: Array) -> String:
	return ", ".join(ids.map(func(id: String) -> String: return card(id)["title"]))


func _note(title: String, text: String, tag := "", tone := "") -> void:
	log.append({"title": title, "text": text, "tag": tag, "tone": tone})


## The trial's part of the case record.
func record() -> Dictionary:
	var convicted := outcome in ["guilty", "overturned", "plea"]
	return {"arrested": defendant, "charge": charge, "outcome": outcome, "arrests": 1, "convictions": int(convicted),
		"votes": votes.map(func(vote: Dictionary) -> Dictionary: return {"juror": vote["juror"], "guilty": vote["final"]}),
		"proved": proved(), "lost": lost(), "hidden": hidden.duplicate(), "attempts": attempt}


## What the jury heard and stopped believing, or never got to hear.
func lost() -> Array:
	return case_file.filter(func(id: String) -> bool: return shaken.has(id) or is_out(id))
