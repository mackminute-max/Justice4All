extends RefCounted
## One investigation scene: four detective assignments and a deck that refreshes each scene.

const Contest := preload("res://src/core/contest.gd")
const RngStream := preload("res://src/core/rng_stream.gd")

var assignments := {}  # detective id -> assignments left
var ready_copies := {}  # action id -> copies left this scene
var results: Array[Dictionary] = []

var _actions: Dictionary
var _detectives: Dictionary
var _rules: Dictionary
var _difficulty: int
var _rng: RngStream
var _asked := {}  # question key -> list of approaches already tried


## roster: detective id -> assignments, for example {"bell": 2, "cruz": 2}
func _init(roster: Dictionary, deck: Dictionary, actions: Dictionary, detectives: Dictionary,
		rules: Dictionary, mode: String, rng: RngStream) -> void:
	assignments = roster.duplicate()
	ready_copies = deck.duplicate()
	_actions = actions
	_detectives = detectives
	_rules = rules
	_difficulty = rules["difficulty"][mode]
	_rng = rng


## Builds the roster for a department, or returns an empty dictionary if the squad is not allowed.
static func build_roster(department: Dictionary, squad: Array, detectives: Dictionary) -> Dictionary:
	var split: Array = department["assignments"]
	var sergeants := squad.filter(func(id: String) -> bool: return detectives[id]["sergeant"])
	if squad.size() != split.size() or sergeants.size() != department["sergeants"]:
		return {}
	var ordered := sergeants + squad.filter(func(id: String) -> bool: return not detectives[id]["sergeant"])
	var roster := {}
	for i in ordered.size():
		roster[ordered[i]] = split[i]
	return roster if roster.size() == squad.size() else {}


## Why a play is not allowed, or an empty string. Checks everything before anything is spent.
## target: {id, kind, base, conditions}; support: [{id, origin, bonus}]
func check(action_id: String, actors: Array, target: Dictionary, question: String, support := []) -> String:
	if not _actions.has(action_id) or ready_copies.get(action_id, 0) <= 0:
		return "no copy ready"
	var action: Dictionary = _actions[action_id]
	if target["kind"] not in action["targets"]:
		return "wrong kind of target"
	if actors.size() != action["detectives"]:
		return "needs %d detective(s)" % action["detectives"]
	for i in actors.size():
		if assignments.get(actors[i], 0) <= 0:
			return "detective has no assignment left"
		if actors.find(actors[i]) != i:
			return "needs different detectives"
	if support.size() > 2:
		return "too many supporting cards"
	var tried: Array = _asked.get(_question_key(target, question), [])
	if tried.size() >= 2:
		return "question already repeated this scene"
	if _approach(action_id, actors, support) in tried:
		return "repeat needs a changed approach"
	return ""


## Rolls one contest. Returns {error} and changes nothing if the play is not allowed.
func play(action_id: String, actors: Array, target: Dictionary, question: String, support := []) -> Dictionary:
	var error := check(action_id, actors, target, question, support)
	if error != "":
		return {"error": error}
	var net := advantage(action_id, actors, target, support)
	ready_copies[action_id] -= 1
	for actor: String in actors:
		assignments[actor] -= 1
	var key := _question_key(target, question)
	_asked[key] = _asked.get(key, []) + [_approach(action_id, actors, support)]
	var player_die := _rng.d10()
	var world_die := _rng.d10()
	var margin := player_die + net - world_die
	var result := {
		"action": action_id, "actors": actors, "target": target["id"], "question": question,
		"player_die": player_die, "world_die": world_die, "advantage": net,
		"margin": margin, "certainty": Contest.band(margin),
		"can_keep": target["kind"] == "object",  # A poor roll never destroys or hides the object.
	}
	results.append(result)
	return result


## Net advantage before the dice: skill and bonuses against the target's resistance.
func advantage(action_id: String, actors: Array, target: Dictionary, support := []) -> int:
	var action: Dictionary = _actions[action_id]
	var skill := 0
	for actor: String in actors:
		skill = maxi(skill, _detectives[actor]["skills"][action["skill"]])
	var bonus := Contest.capped(int(action.get("bonus", 0)) + support_bonus(support, _rules["support_cap"]))
	return skill + bonus - int(target["base"]) - Contest.capped(int(target.get("conditions", 0))) - _difficulty


## Cards that repeat one origin count once, at their best value.
static func support_bonus(support: Array, cap: int) -> int:
	var by_origin := {}
	for card: Dictionary in support:
		by_origin[card["origin"]] = maxi(by_origin.get(card["origin"], 0), card["bonus"])
	var total := 0
	for bonus: int in by_origin.values():
		total += bonus
	return clampi(total, 0, cap)


func _question_key(target: Dictionary, question: String) -> String:
	return "%s|%s" % [target["id"], question]


func _approach(action_id: String, actors: Array, support: Array) -> String:
	var people := actors.duplicate()
	people.sort()
	var cards := support.map(func(card: Dictionary) -> String: return card["id"])
	cards.sort()
	return "%s|%s|%s" % [action_id, ",".join(people), ",".join(cards)]
