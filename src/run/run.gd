extends RefCounted
## One playthrough of an authored case, from the crime scene to the debrief.
## Every change goes through dispatch(). The same setup and commands always give the same run,
## so a save is just the setup plus the list of commands.

const Arrest := preload("res://src/field/arrest.gd")
const Catalog := preload("res://src/io/catalog.gd")
const Policy := preload("res://src/court/policy.gd")
const Rewards := preload("res://src/field/rewards.gd")
const RngStream := preload("res://src/core/rng_stream.gd")
const Scene := preload("res://src/field/scene.gd")
const Trial := preload("res://src/court/trial.gd")

const SAVE_VERSION := 2
const LEVELS := ["fail", "probable", "strong"]
const SCENE_LIMITS := {"story": 10, "standard": 8, "expert": 7}

var setup: Dictionary
var commands: Array[Dictionary] = []
var phase := "scene"  # scene, review, trial, debrief
var case_data: Dictionary
var actions: Dictionary
var detectives: Dictionary
var attorneys: Dictionary
var scene: Scene
var location := {}
var scene_number := 0
var deck: Dictionary
var cards := {}  # card id -> {level, scene, disputed}
var facts := {}  # flags, kept items, held cards. "id+" marks a strong card.
var leads := {}  # location id -> {visited, reopened}
var answers := {}  # question id -> best level reached
var pending_item := {}  # a collected object waiting for Keep or Leave
var outcome := {}  # what the last investigation play produced
var trial: Trial
var defendant := ""
var disposition := ""  # convicted, acquitted, unresolved, withdrawn

var _rules: Dictionary
var _department: Dictionary
var _locations := {}
var _field_rng: RngStream


## setup: {case, seed, mode, detectives: [2 ids], attorneys: [2 ids], extras: [career card ids]}
func _init(run_setup: Dictionary) -> void:
	setup = run_setup
	case_data = Catalog.load_json("res://data/cases/%s.json" % setup["case"])
	actions = Catalog.load_json("res://data/actions.json")
	detectives = Catalog.load_json("res://data/detectives.json")
	attorneys = Catalog.attorneys()
	_rules = Catalog.load_json("res://data/field_rules.json")
	_department = Catalog.load_json("res://data/departments.json")[case_data["department"]]
	deck = _department["deck"].duplicate()
	for id: String in setup["extras"]:
		deck[id] = deck.get(id, 0) + 1
	for place: Dictionary in case_data["locations"]:
		_locations[place["id"]] = place
	_field_rng = RngStream.new(setup["seed"], "field.v1")
	for id: String in case_data["start_leads"]:
		_open_lead(id)
	_enter(case_data["start"])


## Rebuilds a run from save data. Returns null if the save does not fit this version.
static func restore(data: Dictionary) -> RefCounted:
	if data.get("version") != SAVE_VERSION:
		return null
	var run: RefCounted = load("res://src/run/run.gd").new(data["setup"])
	for command: Dictionary in data["commands"]:
		if run.dispatch(command) != "":
			return null
	return run


func to_save() -> Dictionary:
	return {"version": SAVE_VERSION, "setup": setup, "commands": commands}


## Applies one command. Returns an empty string, or the reason it was refused.
func dispatch(command: Dictionary) -> String:
	var error := _apply(command)
	if error == "":
		commands.append(command)
	return error


func _apply(command: Dictionary) -> String:
	match [phase, command["type"]]:
		["scene", "act"]: return _act(command)
		["scene", "keep"]: return _decide_item(command["keep"])
		["scene", "end_scene"]: return _end_scene()
		["review", "follow"]: return _follow(command["location"])
		["review", "arrest"]: return _arrest(command["suspect"])
		["review", "suspend"]: return _finish("unresolved")
		["trial", "court"]: return _court(command["play"])
		["trial", "withdraw"]:
			return _finish("withdrawn") if trial.phase == "pretrial" else "too late to withdraw"
	return "not possible now"


# --- Investigation ---


func scene_limit() -> int:
	return SCENE_LIMITS[setup["mode"]]


## People, objects and areas the player can work on here.
func visible_targets() -> Array:
	var shown: Array = location["targets"].filter(_is_unlocked)
	for target: Dictionary in case_data["shared_targets"]:
		if target["questions"].any(_is_unlocked):
			shown.append(target)
	var closed := closed_leads()
	if not closed.is_empty() and deck.get("reopen_lead", 0) > 0:
		shown.append(_closed_leads_target(closed))
	return shown


func visible_questions(target: Dictionary) -> Array:
	return target["questions"].filter(_is_unlocked)


func is_answered(question_id: String) -> bool:
	return answers.get(question_id, -1) == 2


## Actions in the deck that suit a question.
func usable_actions(question: Dictionary) -> Array:
	return question["actions"].filter(func(id: String) -> bool: return deck.get(id, 0) > 0)


## Why this play is not allowed, or an empty string.
func check_act(target: Dictionary, question: Dictionary, action: String, actors: Array) -> String:
	if not pending_item.is_empty():
		return "decide what to do with the object first"
	if is_answered(question["id"]):
		return "already answered"
	if action not in question["actions"]:
		return "that card can't answer this"
	return scene.check(action, actors, _contest_target(target, question, action), question["id"], support_for(question))


## The allowed card and detectives with the best odds for a question: {action, actors}, or empty.
func best_play(target: Dictionary, question: Dictionary) -> Dictionary:
	var best := {}
	var squad: Array = setup["detectives"]
	for action: String in usable_actions(question):
		var teams: Array = [squad] if actions[action]["detectives"] == 2 else squad.map(func(id: String) -> Array: return [id])
		for actors: Array in teams:
			if check_act(target, question, action, actors) != "":
				continue
			var odds := chances(target, question, action, actors)
			if best.is_empty() or odds["learn"] + odds["strong"] > best["value"]:
				best = {"action": action, "actors": actors.duplicate(), "value": odds["learn"] + odds["strong"]}
	return best


## Whether anything can still be played in this scene.
func has_play() -> bool:
	return visible_targets().any(func(target: Dictionary) -> bool:
		return visible_questions(target).any(func(question: Dictionary) -> bool:
			return not best_play(target, question).is_empty()))


func chances(target: Dictionary, question: Dictionary, action: String, actors: Array) -> Dictionary:
	return scene.chances(action, actors, _contest_target(target, question, action), support_for(question))


## The number this question must reach, or 0 when the target is a person who rolls back.
func target_number(target: Dictionary, question: Dictionary, action: String) -> int:
	var goal := _contest_target(target, question, action)
	return 0 if scene.is_person(goal) else scene.target_number(goal)


## Case File cards that help with a question. The first two are attached for free.
func support_for(question: Dictionary) -> Array:
	var support := []
	for id: String in question.get("helped_by", []):
		if facts.has(id) and support.size() < 2:
			support.append({"id": id, "origin": case_data["cards"].get(id, {}).get("origin", id), "bonus": 1})
	return support


func _act(command: Dictionary) -> String:
	var target := _find(visible_targets(), command["target"])
	if target.is_empty():
		return "no such target"
	var question := _find(visible_questions(target), command["question"])
	if question.is_empty():
		return "no such question"
	var error := check_act(target, question, command["action"], command["actors"])
	if error != "":
		return error
	var action: String = command["action"]
	var result := scene.play(action, command["actors"], _contest_target(target, question, action),
			question["id"], support_for(question))
	var level: int = {"probable": 1, "strong": 2, "conclusive": 2}.get(result["certainty"], 0)
	var best: int = answers.get(question["id"], -1)
	outcome = result
	outcome.merge({"level": level, "text": question["text"][LEVELS[level]], "title": question["label"],
			"is_suspect": target["type"] == "Suspect", "new_cards": [], "new_leads": [], "revealed": [], "improved": level > best})
	var before := visible_targets().map(func(item: Dictionary) -> String: return item["id"])
	if question.has("item") and not facts.has(question["item"]):
		pending_item = {"item": question["item"], "name": target["name"], "question": question, "level": level}
	else:
		_apply_effects(question, level)
	answers[question["id"]] = maxi(level, best)
	for item: Dictionary in visible_targets():
		if item["id"] not in before:
			outcome["revealed"].append(item["name"])
	return ""


func _decide_item(keep: bool) -> String:
	if pending_item.is_empty():
		return "nothing to decide"
	var question: Dictionary = pending_item["question"]
	var level: int = pending_item["level"]
	if keep:
		facts[pending_item["item"]] = true
	else:
		answers.erase(question["id"])  # It stays where it is and can be collected later.
	pending_item = {}
	_apply_effects(question, level)
	return ""


func _apply_effects(question: Dictionary, level: int) -> void:
	var effects: Dictionary = question["effects"]
	# "fail" holds what a person claims when you don't get past them. It may be a lie.
	var keys: Array = ["any", "fail"] if level == 0 else ["any", "probable", "strong"].slice(0, level + 1)
	for key: String in keys:
		if not effects.has(key):
			continue
		var effect: Dictionary = effects[key]
		if effect.has("card"):
			_gain_card(effect["card"], level)
		if effect.has("upgrades"):
			_gain_card(effect["upgrades"], 2)
		if effect.has("disputes") and cards.has(effect["disputes"]):
			cards[effect["disputes"]]["disputed"] = true
		for flag: String in effect.get("flags", []):
			facts[flag] = true
		for id: String in effect.get("leads", []):
			_open_lead(id)
		if effect.has("reopens"):
			leads[effect["reopens"]]["reopened"] = true
			outcome["new_leads"].append(effect["reopens"])


func _gain_card(id: String, level: int) -> void:
	if cards.has(id):
		if cards[id]["level"] >= level:
			return
		cards[id]["level"] = level
	else:
		cards[id] = {"level": level, "scene": scene_number, "disputed": false}
	facts[id] = true
	if level == 2:
		facts[id + "+"] = true
	outcome["new_cards"].append(id)


func _open_lead(id: String) -> void:
	if leads.has(id):
		return
	leads[id] = {"visited": false, "reopened": false}
	if outcome.has("new_leads"):
		outcome["new_leads"].append(id)


func _enter(id: String) -> void:
	location = _locations[id]
	leads[id]["visited"] = true
	scene_number += 1
	scene = Scene.new(Scene.build_roster(_department, setup["detectives"], detectives), deck, actions,
			detectives, _rules, setup["mode"], _field_rng)
	outcome = {}
	phase = "scene"


func _end_scene() -> String:
	if not pending_item.is_empty():
		return "decide what to do with the object first"
	outcome = {}
	phase = "review"
	return ""


# --- Review ---


## Places the player can go next: [{id, name, reason, visited, closes_after, closing_reason}]
func open_leads() -> Array[Dictionary]:
	var open: Array[Dictionary] = []
	if scene_number >= scene_limit():
		return open
	for id: String in leads:
		if _is_closed(id):
			continue
		var place: Dictionary = _locations[id]
		open.append({"id": id, "name": place["name"], "reason": place["reason"], "visited": leads[id]["visited"],
				"closes_after": 0 if leads[id]["reopened"] else place.get("expires", 0),
				"closing_reason": place.get("expiry_text", "")})
	return open


func closed_leads() -> Array:
	return leads.keys().filter(_is_closed)


func _is_closed(id: String) -> bool:
	var next_scene := scene_number + (0 if phase == "scene" else 1)
	return _locations[id].has("expires") and not leads[id]["reopened"] and next_scene > _locations[id]["expires"]


func _closed_leads_target(closed: Array) -> Dictionary:
	var questions := closed.map(func(id: String) -> Dictionary:
		return {"id": "reopen_%s" % id, "label": "Reopen %s" % _locations[id]["name"], "actions": ["reopen_lead"],
				"text": {"fail": "Nobody can say where they went.", "probable": "You found them. They'll see you.",
						"strong": "You found them, and they'll wait for you."},
				"effects": {"probable": {"reopens": id}}})
	return {"id": "closed_leads", "name": "Leads that closed", "type": "Records", "base": 3,
			"text": "People move on. Sometimes you can catch up with them.", "questions": questions}


func place_name(id: String) -> String:
	return _locations[id]["name"]


func _follow(id: String) -> String:
	for lead in open_leads():
		if lead["id"] == id:
			_enter(id)
			return ""
	return "that lead isn't open"


## Suspects the player has reason to consider.
func known_suspects() -> Array:
	return case_data["suspects"].keys().filter(func(id: String) -> bool:
		return case_data["suspects"][id]["known_from"].any(func(card: String) -> bool: return cards.has(card)))


func arrest_report(suspect: String) -> Dictionary:
	var observations := []
	var offense := false
	var alibi := false
	for id: String in cards:
		var card: Dictionary = case_data["cards"][id]
		offense = offense or card.get("offense", false)
		if card.get("subject") != suspect:
			continue
		alibi = alibi or card.get("alibi", false)
		observations.append({"origin": card["origin"], "supports": card["supports"],
				"certainty": "uncertain" if cards[id]["disputed"] else LEVELS[cards[id]["level"]],
				"indirect": card.get("indirect", false), "links_to_act": card.get("links_to_act", false)})
	var report := Arrest.evaluate(observations, offense, alibi, _rules["arrest"])
	# With no scenes left, a weaker file can still go to court. The defense gets more time to prepare.
	report["thin"] = not report["allowed"] and out_of_scenes() and offense and not alibi and report["net"] > 0
	report["possible"] = report["allowed"] or report["thin"]
	return report


func out_of_scenes() -> bool:
	return phase == "review" and scene_number >= scene_limit()


func _arrest(suspect: String) -> String:
	var report := arrest_report(suspect) if suspect in known_suspects() else {"possible": false}
	if not report["possible"]:
		return "not enough support for an arrest"
	defendant = suspect
	var opponents: Array = attorneys["defense"].keys()
	var opponent: String = opponents[RngStream.new(setup["seed"], "defense.v1").below(opponents.size())]
	var team := {}
	for id: String in setup["attorneys"]:
		team[id] = attorneys["state"][id]
	var court_rules := Catalog.court_rules("tuned")
	if report["thin"]:
		court_rules["modes"][setup["mode"]]["defense_preparation"] += court_rules["thin_file_preparation"]
	trial = Trial.new(court_file(suspect), court_rules, team,
			{opponent: attorneys["defense"][opponent]}, setup["mode"], setup["seed"])
	phase = "trial"
	_run_defense()
	return ""


# --- Court ---


## Turns the Case File into courtroom sources. Only what the player found and kept gets in.
func court_file(suspect: String) -> Dictionary:
	var plan: Dictionary = case_data["court"][suspect]
	var state_sources := []
	for id: String in plan["state"]:
		var source: Dictionary = plan["state"][id].duplicate(true)
		if not cards.has(source["card"]):
			continue
		var card: Dictionary = cards[source["card"]]
		source["id"] = id
		source["finding"] = "uncertain" if card["disputed"] else LEVELS[card["level"]]
		if source.has("custodian_fact"):
			source["custodian"] = facts.has(source["custodian_fact"])
		if facts.has(source.get("sworn", "")):
			source["prepared"] = true
			source["weaknesses"] = source["weaknesses"].filter(func(weakness: Dictionary) -> bool:
				return not weakness["preparable"])
		state_sources.append(source)
	var defense_sources := []
	for id: String in plan["defense"]:
		var source: Dictionary = plan["defense"][id].duplicate(true)
		if facts.has(source.get("unless", "")):
			continue
		source["id"] = id
		defense_sources.append(source)
	return {"id": case_data["id"], "issues": case_data["issues"], "state_sources": state_sources,
			"defense_sources": defense_sources}


func _court(play: Dictionary) -> String:
	if not trial.play(play):
		return "not possible now"
	_run_defense()
	if trial.is_over():
		return _finish("convicted" if trial.verdict["convict"] else "acquitted")
	return ""


func _run_defense() -> void:
	while trial.side_to_act() == Trial.DEFENSE:
		trial.play(Policy.choose(trial))


# --- Debrief ---


func _finish(result: String) -> String:
	disposition = result
	phase = "debrief"
	return ""


## Points by category. This is the only place that reads who really did it.
func score() -> Dictionary:
	var guilty: bool = defendant == case_data["truth"]["culprit"]
	var findings: Array = case_data["truth"]["key_findings"]
	var found := findings.filter(func(item: Array) -> bool: return cards.has(item[0])).size()
	var identification := 10 if defendant == "" else (30 if guilty else 0)
	var advocacy := 0
	if disposition in ["convicted", "acquitted"]:
		for issue: String in trial.verdict["ledger"]:
			advocacy += 5 if trial.verdict["ledger"][issue]["proved"] else 0
	var resolution := 5
	match disposition:
		"convicted": resolution = 20 if guilty else 0
		"acquitted": resolution = 5 if guilty else 10
		"withdrawn": resolution = 0 if guilty else 20
	var parts := {
		"Right person": identification,
		"Investigation": roundi(20.0 * found / findings.size()),
		"Conduct": 15,
		"Advocacy": advocacy,
		"Outcome": resolution,
	}
	if defendant != "" and not guilty:
		parts["Wrong arrest"] = -10
	var total := 0
	for points: int in parts.values():
		total += points
	if disposition == "convicted" and not guilty:
		total = mini(total, 20)
	return {"parts": parts, "total": clampi(total, 0, 100)}


## How many cards this result earns for later cases.
func unlocks_earned() -> int:
	var total: int = score()["total"]
	return int(total >= _rules["career"]["first_unlock_score"]) + int(total >= _rules["career"]["second_unlock_score"])


## Three career cards to choose from, given what the player already owns. New abilities come first.
func unlock_offers(extras: Array) -> Array[String]:
	var owned: Dictionary = _department["deck"].duplicate()
	for id: String in extras:
		owned[id] = owned.get(id, 0) + 1
	return Rewards.offer(owned, _rules["career"]["pool"], actions, [], _rules,
			RngStream.new(setup["seed"], "unlock.v1.%d" % extras.size()))


# --- Helpers ---


## requires is a list of alternatives. Every fact inside one alternative must be held.
func _is_unlocked(entry: Dictionary) -> bool:
	if not entry.has("requires"):
		return true
	return entry["requires"].any(func(group: Array) -> bool:
		return group.all(func(fact: String) -> bool: return facts.has(fact)))


func _contest_target(target: Dictionary, question: Dictionary, action: String) -> Dictionary:
	# The question lists its own valid cards, so the target kind always matches.
	var goal := {"id": target["id"], "kind": actions[action]["targets"][0], "conditions": question.get("conditions", 0)}
	if target.has("involvement") and action in _rules["people_cards"]:
		goal["involvement"] = target["involvement"]
		goal["personality"] = target["personality"]
	else:
		goal["base"] = question.get("base", target.get("base", 3))
	return goal


func personality_label(target: Dictionary) -> String:
	return _rules["personality"][target["personality"]]["label"] if target.has("personality") else ""


static func _find(entries: Array, id: String) -> Dictionary:
	for entry: Dictionary in entries:
		if entry["id"] == id:
			return entry
	return {}
