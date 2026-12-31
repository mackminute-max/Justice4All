extends RefCounted
## The defense builds its own case and tells it as the truth. It starts from what its client says, picks one version, and finds proof for it.
## It never looks at whether the client's account is true, so it plays the same way for a guilty defendant and an innocent one.

var game: RefCounted
var version: Dictionary
var story := {}  # part -> claims it means to prove there
var witnesses: Array = []  # {id, claims}. The defendant is kept apart.
var notice := ""  # an alibi has to be announced before the trial
var own: Array = []  # what the defendant would say
var waits := false  # it can't yet choose between two versions, so it puts off its opening


func _init(trial: RefCounted) -> void:
	game = trial
	_choose()


## After the State has rested. It has heard everything by now, but it can only call people it has already named.
func choose_again() -> void:
	var named: Array = witnesses.map(func(info: Dictionary) -> String: return info["id"])
	story = {}
	witnesses = []
	own = []
	_choose(named)
	waits = false


func _choose(only: Variant = null) -> void:
	var client: Dictionary = game.court["defense"][game.defendant]
	var best := -99
	var second := -99
	for option: Dictionary in client["versions"]:
		if not holds(option["if"]) or police_marks() < int(option.get("police", 0)):
			continue
		var score: int = option["base"]
		for id: String in option["plus"]:
			score += int(option["plus"][id]) if known(id) else 0
		for id: String in option["minus"]:
			score -= int(option["minus"][id]) if known(id) else 0
		score += police_marks() if option.has("police") else 0
		if score > best:
			second = best
			best = score
			version = option
		else:
			second = maxi(second, score)
	waits = best - second <= int(game.rules["holds"])
	for part: String in game.rules["order"]:
		story[part] = []
		for claim: Dictionary in version["parts"][part]["claims"]:
			if holds(claim.get("if", {})):
				story[part].append(claim["id"])
				own.append(claim["id"])
				break
	for info: Dictionary in version["witnesses"]:
		if holds(info.get("if", {})) and (only == null or info["id"] in only):
			witnesses.append({"id": info["id"], "claims": info["claims"].duplicate()})
			notice = info.get("alibi", "")
			for id: String in info["claims"]:
				story[game.claim(id)["part"]].append(id)
			break


## The defense knows what it was sent, what comes out in court, and what witnesses told it under oath. The scene photos always go to it.
func known(id: String) -> bool:
	return id in game.case_file and not game.pre.unsent.has(id) or game.pre.sworn.has(id) or game.heard.has(id)


func police_marks() -> int:
	var court: Dictionary = game.inv.court
	return mini(2, court["threats"].size()) + (1 if court["bluffs"].any(func(b: Dictionary) -> bool: return b["true"] == false) else 0) \
		+ mini(1, court["overstated"].size())


func holds(when: Dictionary) -> bool:
	if when.has("file") and not when["file"].any(func(id: String) -> bool: return known(id) and id not in game.kept_out):
		return false
	if when.has("any") and not when["any"].any(known):
		return false
	if when.has("heard") and not when["heard"].any(func(id: String) -> bool: return game.heard.has(id)):
		return false
	if when.has("lacks") and when["lacks"].any(known):
		return false
	return not when.has("broken") or when["broken"].any(func(id: String) -> bool: return game.taken_back(id))


## What it tells the jury at the start: up to three parts, the ones with proof first.
func promises() -> Array:
	var parts: Array = game.rules["order"].duplicate()
	var ranked := parts.map(func(part: String) -> Array: return [0 if story[part].is_empty() else 1, -parts.find(part), part])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return a > b)
	var chosen := ranked.slice(0, int(game.rules["promises"])).map(func(row: Array) -> String: return row[2])
	return parts.filter(func(part: String) -> bool: return part in chosen)


## The defendant takes the stand if that was always the plan, or if the State's case has gone well enough to need an answer.
func client_testifies() -> bool:
	var plan: Dictionary = game.court["defense"][game.defendant]["testify"]
	if plan["always"]:
		return true
	var told: Dictionary = game.minds.story(true)
	return told.values().reduce(func(sum: int, value: int) -> int: return sum + value, 0) >= int(plan["at"])


## Its questions for one of the State's witnesses. The ones that serve its own story come first.
func questions(who: String) -> Array:
	var role := "detective" if game.is_detective(who) else who
	var found := []
	for ask: Dictionary in game.court["cross"][game.defendant].get(role, []):
		if version["id"] in ask["for"] and holds(ask.get("if", {})) and not game.asked.has("cross:" + ask["id"]):
			var fresh: bool = not ask.get("admits", []).is_empty() and not ask["admits"].any(func(id: String) -> bool: return game.standing.has(id))
			found.append(ask.merged({"rank": (4 if fresh else 1) + ask.get("shakes", []).size() - int(ask.get("trust", 0)) + ask.get("admits", []).reduce(func(sum: int, id: String) -> int: return sum + int(game.claim(id)["worth"]), 0)}))
	if role == "nora" and game.court.has("through_door") and not game.asked.has("cross:through_door"):
		var missing := []
		for fact: String in ["s_nora_unsure", "s_nora_threat"]:
			if not game.heard.has(fact):
				missing.append(fact)
		if not missing.is_empty():
			var turn: Dictionary = game.court["through_door"]
			var key: String = "both" if missing.size() == 2 else missing[0]
			found.append(turn["question"].merged({"answer": turn[key], "reveals": missing}))
			found = found.filter(func(q: Dictionary) -> bool: return q["id"] != "height")
	if role == "detective":
		found.append_array(_about_the_police(who))
	var hidden: String = game.pre.hidden_from(who)
	if hidden != "":
		_police(found, "held", 9, {"the": game.about(hidden)})
		if not found.is_empty() and found[-1]["id"] == "police:held":
			found[-1].merge({"hidden": hidden, "trust": int(game.rules["pretrial"]["held"])})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["rank"] > b["rank"] or a["rank"] == b["rank"] and a["id"] < b["id"])
	return found


## Threats, false claims and sworn mistakes come from the record of the investigation.
func _about_the_police(who: String) -> Array:
	var found := []
	var court: Dictionary = game.inv.court
	for threat: Dictionary in court["threats"]:
		if threat["by"] == who:
			_police(found, "threat", 8 if threat["person"] == game.defendant else 6, {"person": game.title_of(threat["person"]), "said": "Think about your family." if threat["personal"] else threat.get("said", game.inv.detective(who)["threat"])})
			break
	for bluff: Dictionary in court["bluffs"]:
		if bluff["by"] == who and bluff["true"] == false:
			_police(found, "bluff", 6, {"person": game.title_of(bluff["person"]), "said": bluff["said"].replace("\"", "'")})
			break
	# What a detective promised somebody, once the jury has heard from them.
	for word: Dictionary in court.get("said", []):
		if word["by"] == who and game.rules["police"].has(word["kind"]) and game.heard.keys().any(func(id: String) -> bool: return not game.is_claim(id) and game.card(id).get("by", "") == word["person"]):
			_police(found, word["kind"], 4, {"person": game.title_of(word["person"]), "said": word["said"]})
			break
	# Something the detectives told them first is worth less when they say it back.
	for id: String in game.court.get("fed", {}):
		var first: Dictionary = game.inv.first_words.get(id, {})
		var given: Array = game.court["fed"][id].filter(func(shown: String) -> bool: return shown in first.get("shown", []))
		if first.get("by", "") == who and game.heard.has(id) and not given.is_empty():
			_police(found, "fed", 7, {"person": game.title_of(game.card(id)["by"]), "said": game.about(id), "the": game.about(given[0])})
			if not found.is_empty() and found[-1]["id"] == "police:fed":
				found[-1]["shakes"] = [id]
			break
	if not court["overstated"].is_empty():
		var over: Dictionary = court["overstated"][0]
		# A line on the board can point at whoever was under the "subject" at the time.
		var at: String = game.defendant if over["to"] == "subject" else over["to"]
		var to: String = game.inv.data["places"][at]["name"] if game.inv.data["places"].has(at) else game.title_of(at)
		_police(found, "sworn", 5, {"the": game.about(over["card"]), "rel": game.inv.rules["sentences"][over["rel"]].replace("{it} ", "").format({"who": to, "to": to})})
	for id: String in court["left_out"]:
		if game.points_away(id):
			_police(found, "left_out", 6, {"the": game.about(id)})
			break
	for id: String in game.court["photos"]:
		if id in game.inv.missed() and not known(id):
			_police(found, "photo", 3, {"the": game.about(id)})
			break
	return found


func _police(found: Array, kind: String, rank: int, fill: Dictionary) -> void:
	if game.asked.has("cross:police:" + kind):
		return
	var words: Dictionary = game.rules["police"][kind]
	found.append({"id": "police:" + kind, "text": words["text"].format(fill), "answer": words["answer"], "rank": rank, "repair": [], "repaired": "", "moment": words["moment"]})
	if words.get("mark", true):
		found[-1]["mark"] = kind


## How it closes: a promise the State didn't keep, and then the parts of its own story that still stand, best first.
func closing() -> Array:
	var told: Dictionary = game.minds.story(false)
	var points := []
	if not game.broken_promises.is_empty():
		var part: String = game.broken_promises[0]
		points.append({"part": part, "words": "\"%s\"" % game.rules["broken_line"].format({"what": game.rules["broken_word"][part]})})
	var parts: Array = game.rules["order"].filter(func(part: String) -> bool: return told[part] > 0)
	parts.sort_custom(func(a: String, b: String) -> bool: return told[a] > told[b] or told[a] == told[b] and a < b)
	for part: String in parts:
		var best: Array = game.minds.strongest(false, part).filter(game.is_claim)
		points.append({"part": part, "words": "\"%s\"" % (game.claim(best[0])["close"] if not best.is_empty() else version["parts"][part]["say"].trim_prefix("\"").trim_suffix("\""))})
	return points.slice(0, int(game.rules["arguments"]))
