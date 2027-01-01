extends RefCounted
## Everything between the police and the first witness: the State Attorney's review and the charge, who tries the case, the State's story, the half days of preparation,
## what goes to the defense, depositions, plea talks, and what the judge keeps out.
## There are no dice, and nothing here knows who did it. Commands come through the trial's dispatch(), so they are saved with it.

const STAGES := ["charge", "handoff", "office", "hearing"]
const RECORDS := "records"

var game: RefCounted
var rules: Dictionary  # the "pretrial" part of the shared rules
var words: Dictionary  # the "pretrial" part of the case

var spent: Array[Dictionary] = []  # one for each half day: {task, text}
var served := false
var unsent := {}  # in the Case File, but never given to the defense
var held := {}  # the part of it the player chose to hold back
var sworn := {}  # what witnesses have said under oath, and the defense knows
var deposed := {}  # witness -> whether the player sat in
var errands := {}  # "person:subject" already asked
var motions: Array[Dictionary] = []  # {id, kind, cards, place, text, answered, ruling, said}
var ruled := false
var tries := 0
var limit := -1  # the most the defendant would take now, once they have decided to hold out for less
var talks: Array[Dictionary] = []  # {offer, answer, text, counter}
var last_word := {}  # after a trial, the only offer still open: the one they named themselves
var agreed := {}  # an offer the defense has accepted. The judge hasn't heard it yet.
var deal := {}  # the plea that ended the case: {charge, rec, plea, sentence}
var news: Array[Dictionary] = []  # {title, text, gives, at}


func _init(trial: RefCounted) -> void:
	game = trial
	rules = game.rules["pretrial"]
	words = game.court["pretrial"]


## The part of the trial that belongs here, or null if a command is somebody else's.
func apply(c: Dictionary) -> Variant:
	if game.stage == "split":
		match c["type"]:
			"offer": return _offer(c["charge"], c["rec"])
			"plead": return _plead()
		return null
	if game.stage not in STAGES and game.stage != "plea":
		return null
	match c["type"]:
		"team": return _team(c["team"])
		"charge": return _charge(c["charge"])
		"place": return _place(c["card"], c["part"], c["witness"])
		"unplace": return _unplace(c["card"])
		"order": return _order(c["witness"], c["to"])
		"promise": return _promise(c["part"], c.get("to", -1))
		"serve": return _serve(c["hold"])
		"prepare": return _prepare(c["witness"], c["subjects"])
		"ready_cross": return _ready_cross(c["witness"])
		"errand": return _errand(c["by"], c["see"], c["card"])
		"answer_motion": return _answer_motion(c["motion"])
		"sit_in": return _sit_in(c["witness"])
		"offer": return _offer(c["charge"], c["rec"])
		"plead": return _plead()
		"hearing": return _hearing()
		"hearing_done": return _hearing_done()
		"go": return _go()
		"drop": return _drop()
		"finish": return _finish()
	return null


func half_days() -> int:
	return 0 if ruled else int(rules["half_days"]) - spent.size()


## Each half day has its own date, and the morning in court has the last one.
func when() -> String:
	var days: Array = words["days"]
	return days[-1] if ruled else days[mini(spent.size(), days.size() - 1)]


## A day in court with its weekday and no date, and the date by itself: ["Wednesday, Morning", "January 11, 1984"].
func day(at: String) -> Array:
	var date := at.get_slice(" / ", 0)
	return ["%s, %s" % [words["weekdays"][date], at.get_slice(" / ", 1)], "%s, 1984" % date]


func _tell(title: String, text: String, gives: Array = []) -> void:
	news.append({"title": title, "text": text, "gives": gives, "at": game.commands.size()})


# --- The review, the charge and the team ---


func _team(two: Array) -> String:
	if game.stage != "handoff":
		return "that has been settled"
	if two.size() != 2 or two[0] == two[1] or not two.all(func(id: String) -> bool: return game.rules["prosecutors"].has(id)):
		return "choose two prosecutors"
	game.team = two.duplicate()
	game.by = two[0]
	game.stage = "office"
	for id: String in game.case_file:
		if is_paper(id):
			unsent[id] = true
	_from_the_board()
	return ""


## Things that can be handed to somebody: what was found, what was said, and what Records sent.
func is_paper(id: String) -> bool:
	return game.card(id)["kind"] in ["evidence", "statement", "record"]


## What the State Attorney's Office makes of the police file, before anything is filed. It counts what came in after the arrest too.
func review() -> String:
	var now: String = game.inv.Affidavit.probable_cause(game.inv, game.defendant)
	return rules["review"][now if now != "" else "weak"].format({"who": game.title_of(game.defendant)})


## What the file has for one part of a charge.
func proof(part: String) -> Array:
	if part == "identity":
		return game.data["support"][game.defendant].filter(func(entry: Dictionary) -> bool:
			return "exculpatory" not in entry["rel"] and usable(entry["card"])).map(func(entry: Dictionary) -> String: return entry["card"])
	return game.court["parts_of_charge"][part].filter(usable)


func usable(id: String) -> bool:
	return id in game.case_file and not game.kept_out.has(id)


func can_file(charge: String) -> bool:
	return game.rules["charges"][charge]["parts"].all(func(part: String) -> bool: return not proof(part).is_empty())


func _charge(id: String) -> String:
	if game.stage != "charge":
		return "the charge has been filed"
	if not game.rules["charges"].has(id) or not can_file(id):
		return "the file has nothing for one part of that charge"
	game.charge = id
	game.filed = id
	game.stage = "handoff"
	return ""


## Every string the player tied to the defendant is already on the pad, right or wrong. Nobody has been chosen to tell the jury about it yet.
func _from_the_board() -> void:
	for part: String in game.rules["order"]:
		game.plan[part] = []
	for board: Dictionary in game.inv.boards:
		if board["subject"] != game.defendant:
			continue
		for pin: Dictionary in board["pins"]:
			var id: String = pin["card"]
			if pin["to"] == "subject" and usable(id) and is_paper(id) and where(id) == "":
				game.plan[rules["columns"].get(pin["rel"], game.part_of(id))].append({"card": id, "witness": ""})


# --- The State's story ---


## The part of the story a card is in now.
func where(id: String) -> String:
	for part: String in game.plan:
		if game.plan[part].any(func(piece: Dictionary) -> bool: return piece["card"] == id):
			return part
	return ""


func who_brings(id: String) -> String:
	for pieces: Array in game.plan.values():
		for piece: Dictionary in pieces:
			if piece["card"] == id:
				return piece["witness"]
	return ""


func place_problem(id: String) -> String:
	if id not in game.case_file or not is_paper(id):
		return "it isn't something a jury can be shown"
	return "the jury can't hear about this" if game.kept_out.has(id) else ""


## Everyone who could tell the jury about it.
func tellers(id: String) -> Array:
	return game.could_call().filter(func(who: String) -> bool: return game.can_bring(who, id))


func _place(id: String, part: String, who: String) -> String:
	if game.stage != "office":
		return "not now"
	if place_problem(id) != "" or part not in game.rules["order"]:
		return place_problem(id) if place_problem(id) != "" else "choose a part of the story"
	if who != "" and who not in tellers(id):
		return "they can't tell the jury about that"
	if who != "" and who not in game.order:
		if game.order.size() >= int(game.rules["witnesses"]):
			return "you have all the witnesses you may call. Take one off first"
		game.order.append(who)
	var old := where(id)
	if old == part:
		for piece: Dictionary in game.plan[part]:
			if piece["card"] == id:
				piece["witness"] = who
		return ""
	if old != "":
		_unplace(id)
	game.plan[part].append({"card": id, "witness": who})
	return ""


func _unplace(id: String) -> String:
	if game.stage != "office" or where(id) == "":
		return "it isn't in the story"
	var part := where(id)
	game.plan[part] = game.plan[part].filter(func(piece: Dictionary) -> bool: return piece["card"] != id)
	return ""


## Puts a witness at a place in the order. A place below zero takes them off, and leaves what they were going to say without anybody.
func _order(who: String, to: int) -> String:
	if game.stage != "office" or who not in game.could_call():
		return "they can't be moved"
	if who in game.order:
		game.order.erase(who)
	elif to < 0:
		return "they aren't on the list"
	elif game.order.size() >= int(game.rules["witnesses"]):
		return "you have all the witnesses you may call. Take one off first"
	if to >= 0:
		game.order.insert(clampi(to, 0, game.order.size()), who)
		return ""
	for pieces: Array in game.plan.values():
		for piece: Dictionary in pieces:
			if piece["witness"] == who:
				piece["witness"] = ""
	return ""


## Promises go to the jury in the order the player puts them. The same part again takes it out.
func _promise(part: String, to: int) -> String:
	if game.stage != "office" or part not in game.rules["order"]:
		return "not now"
	if part in game.promises:
		game.promises.erase(part)
		if to < 0:
			return ""
	elif game.promises.size() >= int(game.rules["promises"]):
		return "three promises are enough"
	if to < 0:
		game.promises.append(part)
	else:
		game.promises.insert(clampi(to, 0, game.promises.size()), part)
	return ""


## What the prosecutor will tell the jury about one part. It only goes into detail about something that's in the story.
func promise_line(part: String) -> String:
	var needs: Array = words["promise_needs"][part][game.defendant]
	for pieces: Array in game.plan.values():
		if pieces.any(func(piece: Dictionary) -> bool: return piece["card"] in needs):
			return game.court["parts"][part].get(game.lead(), {}).get(game.defendant, game.court["parts"][part][game.defendant])
	return game.rules["prosecutors"].get(game.lead(), {}).get("promise", rules["plain_promise"])[part].format({"who": game.title_of(game.defendant)})


# --- The file goes to the defense ---


## Cards that haven't been sent, in the order they came in.
func waiting() -> Array:
	return game.case_file.filter(func(id: String) -> bool: return unsent.has(id))


func _serve(hold: Array) -> String:
	if game.stage != "office":
		return "not now"
	if waiting().is_empty():
		return "the defense has everything"
	if served and waiting().all(func(id: String) -> bool: return id in hold):
		return "nothing new was sent"
	for id: String in waiting():
		if id in hold:
			held[id] = true
		else:
			unsent.erase(id)
			held.erase(id)
	if not served:
		served = true
		tries = int(rules["plea"]["tries"])
		_find_motions()
		_defense_answers()
		for motion: Dictionary in motions:
			_tell("The defense has filed a motion", motion["text"])
	else:
		_defense_answers()
	return ""


## The defense builds its case from what it has. It has to hand over names, and notice of an alibi, and nothing else.
func _defense_answers() -> void:
	var before := "" if game.defense == null else their_list()
	game.defense = game.Defense.new(game)
	if their_list() != before:
		_tell("The defense's witness list" if before == "" else "The defense has changed its witness list", their_list())


func their_list() -> String:
	var names: Array = game.defense.witnesses.map(func(info: Dictionary) -> String: return "%s, who %s" % [game.title_of(info["id"]), words["who"][info["id"]]])
	var text := "%s is for the defense. " % game.lawyer()["name"] + ("On the witness list: %s." % _together(names) if not names.is_empty() else "There's nobody on the witness list.")
	return text + (" " + game.defense.notice if game.defense.notice != "" else "")


func _together(names: Array) -> String:
	return names[0] if names.size() == 1 else "%s and %s" % [", ".join(names.slice(0, -1)), names[-1]]


# --- Half days ---


func _busy() -> String:
	if game.stage != "office":
		return "not now"
	return "there's no time left to prepare" if half_days() <= 0 else ""


func _spend(task: String, text: String) -> void:
	spent.append({"task": task, "text": text})
	if spent.size() == 1:
		_results_come_in()


## Whatever the lab and Records still had at the arrest comes in during the first half day, for better or worse.
func _results_come_in() -> void:
	var known: Array = game.case_file.duplicate()
	var back: Array = game.inv.waiting_at_lab()
	if game.catch_up() == 0:
		return
	var fresh: Array = game.case_file.filter(func(id: String) -> bool: return id not in known)
	_gain(fresh)
	var lines: Array = back.map(func(id: String) -> String: return "%s: %s" % [game.card(id)["title"], game.lab_says(id)])
	for id: String in fresh.filter(func(one: String) -> bool: return game.card(one)["kind"] == "record"):
		lines.append(game.card(id)["text"])
	_tell("The lab has finished" if not back.is_empty() else "Records has called back", "\n".join(lines), fresh)
	_new_round()


func _gain(ids: Array) -> void:
	for id: String in ids:
		if is_paper(id):
			unsent[id] = true


func prepare_problem(who: String) -> String:
	if _busy() != "":
		return _busy()
	if who not in game.could_call():
		return "they aren't somebody you can call"
	return "they've been prepared" if game.ready.has(who) else ""


## What a witness can be gone over on. Nobody needs help with who they are and why they came.
func subjects_for(who: String) -> Array:
	var basic: Array = game.court["basic"]["detective" if game.is_detective(who) else who]["gives"]
	return game.case_file.filter(func(id: String) -> bool: return game.can_bring(who, id) and not game.kept_out.has(id) and id not in basic)


func _prepare(who: String, chosen: Array) -> String:
	if prepare_problem(who) != "":
		return prepare_problem(who)
	var can := subjects_for(who)
	if chosen.is_empty() or chosen.size() > int(game.rules["subjects"]) or chosen.size() == 2 and chosen[0] == chosen[1] or not chosen.all(func(id: String) -> bool: return id in can):
		return "choose one or two subjects"
	game.ready[who] = chosen.duplicate()
	var lines: Array = [game.in_own_words(who, words["prep"].get("detective" if game.is_detective(who) else who, ""))]
	if game.inv.court["threats"].any(func(threat: Dictionary) -> bool: return threat["person"] == who):
		lines.append(rules["words"]["prep_threatened"])
	for id: String in chosen:
		if game.court["unsure"].has(id) and game.card(id).get("by", "") == who:
			lines.append("You get to %s. %s" % [game.about(id), game.court["unsure"][id]])
	var text := " ".join(lines)
	_tell("%s is ready" % game.title_of(who), "%s\n%s" % [text, "Ready on: %s." % ", ".join(chosen.map(game.about))])
	_spend("prepare", "%s is ready on %s." % [game.title_of(who), " and ".join(chosen.map(game.about))])
	return ""


func _ready_cross(who: String) -> String:
	if _busy() != "":
		return _busy()
	if not served or who not in game.expected():
		return "they aren't on the defense's list"
	if who in game.ready_cross:
		return "you've written those questions"
	game.ready_cross.append(who)
	var text: String = rules["words"]["cross"].format({"one": game.title_of(game.team[0]), "two": game.title_of(game.team[1]), "who": game.title_of(who)})
	_tell("Questions for %s" % game.title_of(who), text)
	_spend("cross", "Questions are written for %s." % game.title_of(who))
	return ""


## People a detective can go back to. The defendant has a lawyer now, and so has anybody who asked for one.
func can_see() -> Array:
	return game.case_file.filter(func(id: String) -> bool:
		return game.data["people"].has(id) and id != game.defendant and not game.inv.people.get(id, {}).get("lawyer", false))


func errand_problem(see: String, id: String) -> String:
	if _busy() != "":
		return _busy()
	if see != RECORDS and see not in can_see():
		return "nobody can talk to them now"
	if id not in game.case_file:
		return "choose something from the Case File"
	if see == RECORDS and game.card(id)["kind"] not in ["person", "statement"]:
		return "Records can look up a person, or something somebody said"
	if errands.has("%s:%s" % [see, id]) or see == RECORDS and game.inv.requested.has(id):
		return "that has been asked"
	return "choose something else to ask them about" if see == id and see != RECORDS else ""


## A detective asks one person about one thing, and doesn't let it go at the first answer. Or Records looks something up.
func _errand(by: String, see: String, id: String) -> String:
	if errand_problem(see, id) != "":
		return errand_problem(see, id)
	if by not in game.inv.setup["detectives"]:
		return "choose a detective"
	errands["%s:%s" % [see, id]] = true
	var gives: Array = []
	var said: Array = []
	if see == RECORDS:
		gives = game.data["records"].get(id, {}).get("gives", [])
	else:
		for verb: String in ["ask", "pin"]:
			var answer := _answer(see, verb, id)
			if not answer.is_empty():
				said.append(answer["text"])
				gives.append_array(answer.get("gives", []))
	var fresh: Array = game.learn(gives)
	_gain(fresh)
	for got: String in fresh:
		if game.court["forbidden"].has(got):
			game.kept_out[got] = game.court["forbidden"][got]
	var papers := fresh.filter(is_paper)
	var name_: String = game.title_of(by)
	var text := ""
	if see == RECORDS:
		text = "%s goes down to Records and waits. %s" % [name_, " ".join(papers.map(func(got: String) -> String: return game.card(got)["text"])) if not papers.is_empty() else "There's nothing on file that you don't have."]
	else:
		text = "%s goes back to see %s, and asks about %s.\n%s" % [name_, game.title_of(see), game.about(id) if is_paper(id) else game.card(id)["title"], "\n".join(said) if not said.is_empty() else str(game.data["people"][see].get("misc", {}).get(game.card(id)["kind"], ""))]
		if papers.is_empty():
			text += "\nThere's nothing new in it."
	_tell("%s calls in" % name_, text, papers)
	_spend("errand", "%s went back to %s." % [name_, "Records" if see == RECORDS else game.title_of(see)])
	return ""


func _answer(who: String, verb: String, id: String) -> Dictionary:
	var options: Array = game.Investigation.Exchanges.answers(game.data["people"][who], who, verb, id)
	var said: Dictionary = game.inv.people.get(who, {}).get("played", {})
	for i in options.size():
		# Whatever they told the detectives before the arrest isn't told again.
		if not said.has("%s:%s:%d" % [verb, id, i]) and game.would_say(options[i].get("when", {})):
			return options[i]
	return {}


# --- Depositions ---


## Who the defense wants to question under oath: anybody else in the file who might be called.
func to_depose() -> Array:
	return words["depositions"].keys().filter(func(who: String) -> bool: return served and who != game.defendant and who in game.could_call() and not deposition(who).is_empty())


## The defense's questions are the ones that matter to the version it means to tell. Nobody says why it asks them.
func deposition(who: String) -> Array:
	var asks: Array = words["depositions"][who].filter(func(ask: Dictionary) -> bool:
		return game.defendant in ask["for"] and (not ask.has("version") or game.defense.version["id"] in ask["version"]) and (not ask.has("needs") or ask["needs"].any(game.defense.known)) and ask["gives"].all(func(id: String) -> bool: return not game.taken_back(id)))
	return asks.slice(0, int(rules["deposition"]))


func _sit_in(who: String) -> String:
	if game.stage != "office" or ruled or who not in to_depose():
		return "there's no deposition to sit in on"
	if deposed.has(who):
		return "that has been taken"
	deposed[who] = true
	game.log.clear()
	var fresh := []
	var asks := deposition(who)
	for ask: Dictionary in asks:
		game.log.append({"who": who, "from": "lawyer", "said": ask["q"], "text": ask["a"], "tag": "", "tone": ""})
		for id: String in ask["gives"]:
			comes_out(id)
			sworn[id] = true
			fresh.append_array(game.learn([id]))
	_tell("%s, under oath" % game.title_of(who), "\n\n".join(asks.map(func(ask: Dictionary) -> String: return "%s: %s\n%s" % [game.lawyer()["short"], ask["q"], ask["a"]])), fresh)
	_new_round()
	return ""


# --- Plea talks ---


## What the defendant would face under an offer, as one number. The player never sees it.
func _burden(offer: Dictionary) -> int:
	return int(rules["plea"]["burden"][offer["charge"]][offer["rec"]])


## The charge as filed, and every lighter one under it.
func pleadable() -> Array:
	var found := [game.filed if game.split == "" else game.charge]
	while game.rules["charges"][found[-1]].has("lighter"):
		found.append(game.rules["charges"][found[-1]]["lighter"])
	return found


## How the file looks from the other side: everything it was sent that points at its client, less what points away. One source counts once.
func strength() -> int:
	var best := {}
	for entry: Dictionary in game.data["support"][game.defendant]:
		var id: String = entry["card"]
		if id not in game.case_file or unsent.has(id) and not sworn.has(id) or game.kept_out.has(id) or game.limited.has(id):
			continue
		var value: int = entry.get("lab", entry.get("seen", 0))
		var key: String = entry.get("same", id)
		best[key] = -value if "exculpatory" in entry["rel"] else maxi(value, best.get(key, 0))
	return best.values().reduce(func(sum: int, value: int) -> int: return sum + value, 0)


func _most() -> int:
	var most := 0
	for row: Array in words["plea"][game.defendant]["accepts"]:
		if strength() >= int(row[0]):
			most = int(row[1])
	most = maxi(0, most + game.swing())
	most += int(game.lawyer().get("settles", 0)) if most > 0 else 0
	return mini(most, limit) if limit >= 0 else most


func talk_open() -> String:
	if game.stage not in ["office", "split"]:
		return "not now"
	if not served:
		return "the defense wants to see the file first"
	if not agreed.is_empty():
		return "they've already said yes"
	if tries > 0:
		return ""
	return "they won't talk again unless something changes" if game.stage == "office" else str(game.rules["split"]["over"]).left(1).to_lower() + str(game.rules["split"]["over"]).substr(1)


## After a jury couldn't agree, or was sent home. One offer, and if they name a figure of their own, one answer to it.
func open_last_round() -> void:
	tries = 1
	limit = -1
	agreed = {}
	last_word = {}


func _new_round() -> void:
	if served and game.stage != "plea":
		tries = mini(tries + 1, int(rules["plea"]["tries"]))


func offer_line(charge: String, rec: String) -> String:
	return rules["plea"]["line"][rec].format({"who": game.title_of(game.defendant), "charge": game.rules["charges"][charge]["short"]})


## What the judge would do with a recommendation. The judge says so before anybody signs.
func judge_gives(charge: String, rec: String) -> String:
	return "middle" if rec == "low" and pleadable().find(charge) >= int(rules["plea"]["too_far"]) else rec


func sentence_for(charge: String, rec: String) -> String:
	return rules["plea"]["sentence"][charge][rec]


func _offer(charge: String, rec: String) -> String:
	if talk_open() != "":
		return talk_open()
	if charge not in pleadable() or rec not in rules["plea"]["line"]:
		return "that can't be offered"
	var offer := {"charge": charge, "rec": rec}
	if game.stage == "split" and not last_word.is_empty() and offer != last_word:
		return "they'll sign what they asked for, and nothing else"
	if talks.any(func(old: Dictionary) -> bool: return old["offer"] == offer and old["answer"] in ["refused", "withdrawn"] and int(old["strength"]) == strength() + game.swing()):
		return "they've turned that down"
	var most := _most()
	var burden := _burden(offer)
	var lighter := _best_under(burden - 1)
	var answer := "refused"
	var counter := {}
	if burden <= most:
		answer = "accepted"
		if talks.is_empty() and game.stage == "office" and burden <= most - int(rules["plea"]["generous"]) and not lighter.is_empty():
			# Nobody gives that much away on the first call unless they're worried.
			answer = "holding"
			counter = lighter
			limit = burden
	elif burden <= most + int(rules["plea"]["near"]):
		counter = _best_under(most)
		if not counter.is_empty():
			answer = "countered"
	tries -= 1
	if answer == "accepted":
		agreed = offer
	var replies: Dictionary = words["plea"][game.defendant]["replies"]
	var lines: Array = replies[answer + "_after"] if game.stage == "split" and replies.has(answer + "_after") else replies[answer]
	var text: String = lines[talks.size() % lines.size()]
	if not counter.is_empty():
		text = text.format({"charge": game.rules["charges"][counter["charge"]]["short"], "rec": rules["plea"]["want"][counter["rec"]]})
	talks.append({"offer": offer, "answer": answer, "text": text, "counter": counter, "strength": strength() + game.swing()})
	if game.stage == "split" and not counter.is_empty() and last_word.is_empty():
		last_word = counter
		tries = 1
	return ""


## The heaviest thing the player could offer that stays under a limit.
func _best_under(most: int) -> Dictionary:
	var best := {}
	for charge: String in pleadable():
		for rec: String in ["low", "middle", "none"]:
			var offer := {"charge": charge, "rec": rec}
			if _burden(offer) <= most and (best.is_empty() or _burden(offer) > _burden(best)):
				best = offer
	return best


## The judge has to accept it. If the sentence would be heavier than the deal, the defendant can still back out.
func _plead() -> String:
	if game.stage not in ["office", "split"] or agreed.is_empty():
		return "nothing has been agreed"
	var offer := agreed
	agreed = {}
	var gives := judge_gives(offer["charge"], offer["rec"])
	if gives != offer["rec"] and _burden({"charge": offer["charge"], "rec": gives}) > _most():
		talks.append({"offer": offer, "answer": "withdrawn", "text": rules["plea"]["withdrawn"].format({"who": game.title_of(game.defendant), "sentence": sentence_for(offer["charge"], gives)}), "counter": {}, "strength": strength() + game.swing()})
		return ""
	deal = offer.merged({"plea": rules["plea"]["says"][offer["rec"]], "sentence": sentence_for(offer["charge"], gives), "judge": gives})
	game.charge = offer["charge"]
	game.outcome = "plea"
	game.stage = "plea"
	return ""


# --- The motions ---


## What the defense asks the judge to keep out: anything said after a threat, and searches it thinks were built on a thin affidavit.
func _find_motions() -> void:
	motions = []
	_question_arrest()
	for talk: Dictionary in game.threatened():
		var cards: Dictionary = talk["cards"]
		motions.append({"id": "threat:%d" % talk["block"], "kind": "threat", "cards": cards, "place": "", "answered": false, "ruling": "", "said": "",
			"text": rules["motions"]["pressed" if talk["pressed"] else "threat"].format({"who": game.title_of(game.defendant), "by": game.title_of(talk["by"]), "what": _together(cards.keys().map(game.about))})})
	for search: Dictionary in game.inv.court["searches"]:
		var place: String = search["place"]
		if game.data["place_of"][place] != game.defendant or search["finds"].is_empty() or motions.any(func(old: Dictionary) -> bool: return old["place"] == place):
			continue
		var cards := {}
		# One place can be searched twice, and it's one fight over both.
		for other: Dictionary in game.inv.court["searches"]:
			for id: String in other["finds"] if other["place"] == place else []:
				cards[id] = "search"
		# Nobody fights over a search that found nothing against them.
		if not cards.keys().any(func(id: String) -> bool: return game.data["support"][game.defendant].any(func(entry: Dictionary) -> bool: return entry["card"] == id and "exculpatory" not in entry["rel"])):
			continue
		if search.get("consent", "") != "":
			_question_consent(search, cards)
			continue
		var left: Array = game.inv.court["left_out"].filter(func(id: String) -> bool: return game.points_away(id) and not unsent.has(id))
		if game.warrant_strength(place) >= int(game.inv.rules["search"]["needs"]) + int(rules["margin"]) and left.is_empty():
			continue
		var why: String = rules["motions"]["left_out"].format({"the": game.about(left[0])}) if not left.is_empty() else rules["motions"]["thin"]
		motions.append({"id": "search:" + place, "kind": "search", "cards": cards, "place": place, "answered": false, "ruling": "", "said": "",
			"text": rules["motions"]["search"].format({"place": game.data["places"][place]["short"], "why": why, "what": _together(cards.keys().map(game.about))})})
	for search: Dictionary in game.inv.court["searches"]:
		_question_plain_view(search)
	var pick: Dictionary = words.get("photo_pick", {}).get(game.defendant, {})
	if not pick.is_empty() and pick["card"] in game.case_file and not game.taken_back(pick["card"]):
		motions.append({"id": "photographs", "kind": "photographs", "cards": {pick["card"]: "photographs"}, "place": "", "answered": false, "ruling": "", "said": "",
			"text": rules["motions"]["photographs"].format({"by": game.title_of(pick["by"]), "who": game.title_of(game.defendant)})})


## An arrest made without probable cause takes down what came from it: what they said in the cell, a lineup they couldn't refuse, and a match with prints taken at the booking.
## What the judge found at the first appearance doesn't mend that. Nobody brought it up at the time.
func _question_arrest() -> void:
	var cards: Dictionary = game.from_bad_arrests()
	if cards.is_empty():
		return
	motions.append({"id": "arrest", "kind": "arrest", "cards": cards, "place": "", "answered": false, "ruling": "", "said": "",
		"text": rules["motions"]["arrest"].format({"who": game.title_of(game.defendant), "when": str(game.bad_arrests()[0]["when"]), "what": _together(cards.keys().map(game.about))})})


## Anybody can let the police in. The defense only has an argument if they were frightened into it.
func _question_consent(search: Dictionary, cards: Dictionary) -> void:
	var who: String = search["consent"]
	var threats: Array = game.inv.court["threats"].filter(func(threat: Dictionary) -> bool: return threat["person"] == who and threat["block"] <= search["block"])
	if threats.is_empty():
		return
	motions.append({"id": "search:" + search["place"], "kind": "consent", "cards": cards, "place": search["place"], "answered": false, "ruling": "", "said": "",
		"hard": threats.any(func(threat: Dictionary) -> bool: return threat["personal"]),
		"text": rules["motions"]["consent"].format({"place": game.data["places"][search["place"]]["short"], "who": game.title_of(who), "what": _together(cards.keys().map(game.about))})})


## Something the police carried out of there that wasn't on the warrant. The defense only fights over what hurts.
func _question_plain_view(search: Dictionary) -> void:
	var cards := {}
	for id: String in search.get("outside", []):
		if id in game.case_file and proof("identity").has(id):
			cards[id] = "plain_view"
	if cards.is_empty() or game.data["place_of"][search["place"]] != game.defendant:
		return
	motions.append({"id": "plain_view:" + search["place"], "kind": "plain_view", "cards": cards, "place": search["place"], "wants": search["wants"], "answered": false, "ruling": "", "said": "",
		"text": rules["motions"]["plain_view"].format({"what": _together(cards.keys().map(game.about)), "place": game.data["places"][search["place"]]["short"]})})


## Out in the open, it stands. Something hidden stands only if the police could look there for what was on the list, and papers only if somebody can say why anyone was reading them.
func _in_plain_view(id: String, motion: Dictionary) -> bool:
	match game.data["plain_view"].get(id, "paper"):
		"open": return true
		"hidden": return motion["wants"].any(func(thing: String) -> bool: return thing in game.data["small"])
	return motion["answered"]


func _answer_motion(id: String) -> String:
	if _busy() != "":
		return _busy()
	for motion: Dictionary in motions:
		if motion["id"] == id and not motion["answered"]:
			motion["answered"] = true
			_tell("Your answer is filed", rules["words"]["motion_" + motion["kind"]])
			_spend("motion", "The judge has your answer to the motion about %s." % {"search": "the search", "consent": "the search", "plain_view": "what wasn't on the warrant", "photographs": "the photographs", "threat": "the interview", "arrest": "the arrest"}[motion["kind"]])
			return ""
	return "there's nothing to answer"


## The judge goes through the motions in order. Statements come first, because a search can depend on one.
func _hearing() -> String:
	if game.stage != "office" or not served or motions.is_empty() or ruled:
		return "there's nothing for the judge to decide"
	for motion: Dictionary in motions:
		motion["ruling"] = _rule(motion)
		motion["said"] = rules["motions"]["rulings"][motion["ruling"]]
	game.stage = "hearing"
	ruled = true
	for part: String in game.plan:
		game.plan[part] = game.plan[part].filter(func(piece: Dictionary) -> bool: return not game.kept_out.has(piece["card"]))
	for who: String in game.ready:
		game.ready[who] = game.ready[who].filter(func(id: String) -> bool: return not game.kept_out.has(id))
	_defense_answers()
	_new_round()
	return ""


func _rule(motion: Dictionary) -> String:
	if motion["kind"] == "search":
		var needs := int(game.inv.rules["search"]["needs"]) - (int(rules["answer"]) if motion["answered"] else 0)
		var holds: bool = game.warrant_strength(motion["place"]) >= needs
		game.rule_on_search(motion["cards"].keys(), holds)
		return "search_in" if holds else "search_out"
	if motion["kind"] == "arrest":
		return game.rule_on_arrest(motion["cards"], motion["answered"])
	if motion["kind"] == "consent":
		var agreed_to: bool = motion["answered"] and not motion["hard"]
		game.rule_on_consent(motion["cards"].keys(), agreed_to)
		return "consent_in" if agreed_to else "consent_out"
	if motion["kind"] == "plain_view":
		var stays: Array = motion["cards"].keys().filter(_in_plain_view.bind(motion))
		game.rule_on_plain_view(motion["cards"].keys(), stays)
		return "plain_out" if stays.is_empty() else "plain_in" if stays.size() == motion["cards"].size() else "plain_some"
	if motion["kind"] == "photographs":
		game.rule_on_photographs(motion["cards"].keys()[0], motion["answered"])
		return "photo_in" if motion["answered"] else "photo_out"
	var worst := ""
	for id: String in motion["cards"]:
		var hard: bool = motion["cards"][id] == "hard"
		# Pressured in with no rights read, it stays out unless the State can say why it shouldn't.
		var pressed: bool = motion["cards"][id] == "pressed"
		var ruling := "threat_out" if (hard or pressed) and not motion["answered"] else "threat_in" if not hard and motion["answered"] else "threat_limited"
		game.rule_on_statement(id, ruling)
		if worst == "" or ruling == "threat_out" or ruling == "threat_limited" and worst == "threat_in":
			worst = ruling
	return worst


func _hearing_done() -> String:
	if game.stage != "hearing":
		return "not now"
	game.stage = "office"
	return ""


# --- Going to court ---


func go_problem() -> String:
	if game.stage != "office":
		return "not now"
	if not served:
		return "the judge won't start until the defense has the file"
	if game.order.is_empty():
		return "you need at least one witness"
	return "the judge has to hear the motions first" if not motions.is_empty() and not ruled else ""


func _go() -> String:
	if go_problem() != "":
		return go_problem()
	if spent.is_empty():
		_results_come_in()
	# The defense takes its depositions whether or not anybody from the State is in the room.
	for who: String in to_depose():
		if not deposed.has(who):
			for ask: Dictionary in deposition(who):
				for id: String in ask["gives"]:
					comes_out(id)
					sworn[id] = true
	for id: String in waiting():
		if not game.kept_out.has(id):
			game.kept_out[id] = rules["words"]["never_sent"]
	for part: String in game.plan:
		game.plan[part] = game.plan[part].filter(func(piece: Dictionary) -> bool: return not game.kept_out.has(piece["card"]))
	_defense_answers()
	game.call_the_panel()
	return ""


## What was held back from the defense and helps its client. It comes out if somebody who knows about it takes the stand.
func hidden_from(who: String) -> String:
	for id: String in waiting():
		if game.points_away(id) and (game.is_detective(who) or game.can_bring(who, id)):
			return id
	return ""


## It's out in the open now, so either side may use it.
func comes_out(id: String) -> void:
	unsent.erase(id)
	held.erase(id)
	if game.kept_out.get(id, "") == rules["words"]["never_sent"]:
		game.kept_out.erase(id)


## The office does all of it by itself: the quick way into court, for testing.
func skip() -> void:
	unsent = {}
	served = true
	ruled = true
	_find_motions()
	for motion: Dictionary in motions:
		motion["ruling"] = _rule(motion)
		motion["said"] = rules["motions"]["rulings"][motion["ruling"]]


func _drop() -> String:
	if game.stage not in ["charge", "handoff", "office"]:
		return "not now"
	return game.end("dropped")


func _finish() -> Variant:
	if game.stage != "plea":
		return null
	game.stage = "over"
	return ""
