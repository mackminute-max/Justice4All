extends RefCounted
## Jury selection. Ten people are in the box and four more wait on the benches. Whoever is in the first six chairs when both sides are content is the jury.
## Each side may ask five questions, out loud, and send three people home without saying why. Everybody else moves up a chair.
## The defense weighs what people have said against the file it was sent. It never looks at anything the player couldn't have heard too.

const RngStream := preload("res://src/core/rng_stream.gd")

var game: RefCounted
var rules: Dictionary
var chairs: Array = []  # juror ids. The first six are the jury so far.
var benches: Array = []
var answers := {}  # juror -> the questions they have answered, in order
var gone: Array[Dictionary] = []  # {id, by}: "state" or "defense"
var asks := {}  # side -> questions left
var strikes := {}  # side -> people they can still send home


func _init(trial: RefCounted) -> void:
	game = trial
	rules = game.rules["selection"]
	# The same people come for the same case, however often it is loaded.
	var dice := RngStream.new(int(game.inv.setup["seed"]), "panel:" + game.defendant)
	var pool: Array = game.rules["jurors"].map(func(info: Dictionary) -> String: return info["id"])
	while not pool.is_empty():
		benches.append(pool.pop_at(dice.below(pool.size())))
	for i in int(rules["chairs"]):
		chairs.append(benches.pop_front())
	for side: String in ["state", "defense"]:
		asks[side] = int(rules["questions"])
		strikes[side] = int(rules["strikes"])


func info(id: String) -> Dictionary:
	for one: Dictionary in game.rules["jurors"]:
		if one["id"] == id:
			return one
	return {}


func seats() -> int:
	return int(game.rules["seats"])


func apply(c: Dictionary) -> Variant:
	if game.stage != "selection":
		return null
	match c["type"]:
		"ask_juror": return _ask(c["juror"], c["question"])
		"send_home": return _send_home(c["juror"])
		"accept_jury": return _accept()
	return null


func ask_problem(id: String, question: String) -> String:
	if id not in chairs or not rules["ask"].has(question):
		return "choose somebody in the box, and a question"
	if question in answers.get(id, []):
		return "they've answered that"
	return "you've asked your five questions" if asks["state"] <= 0 else ""


func _ask(id: String, question: String) -> String:
	var problem := ask_problem(id, question)
	if problem != "":
		return problem
	game.log.clear()
	_question("state", id, question)
	return ""


## A question to a juror, the way the State's first chair puts it.
func wording(question: String) -> String:
	return game.rules["prosecutors"].get(game.lead(), {}).get("ask", rules["ask"])[question]


func _question(side: String, id: String, question: String) -> void:
	asks[side] -= 1
	answers.get_or_add(id, []).append(question)
	game.log.append({"who": id, "from": game.team[0] if side == "state" else "lawyer", "said": wording(question) if side == "state" else rules["ask"][question], "text": info(id)["answers"][question], "tag": "", "tone": ""})


func _send_home(id: String) -> String:
	if id not in chairs:
		return "they aren't in the box"
	if strikes["state"] <= 0:
		return "you've sent home as many as you may"
	game.log.clear()
	_strike("state", id)
	_their_turn()
	return ""


func _strike(side: String, id: String) -> void:
	strikes[side] -= 1
	gone.append({"id": id, "by": side})
	chairs.erase(id)
	var words := str(rules["thanks"]["state" if side == "state" else "defense"]).format({"name": info(id)["name"], "lawyer": game.lawyer()["short"]})
	if not benches.is_empty():
		var next: String = benches.pop_front()
		chairs.append(next)
		words += " " + str(rules["moves_up"]).format({"name": info(next)["name"]})
	game.log.append({"who": "", "from": "", "said": "", "text": words, "tag": "", "tone": ""})


## The defense goes after every move the State makes. Returns whether it sent somebody home.
func _their_turn() -> bool:
	var six: Array = chairs.slice(0, seats())
	six.sort_custom(func(a: String, b: String) -> bool: return _against_them(a) > _against_them(b) or _against_them(a) == _against_them(b) and a < b)
	if strikes["defense"] <= 0:
		return false
	for id: String in six:
		if asks["defense"] > 0 and answers.get(id, []).size() < 2 and _against_them(id) >= int(rules["wary"]) - 1:
			_question("defense", id, "gap" if "gap" not in answers.get(id, []) else "need" if "need" not in answers[id] else "first")
			break
	six.sort_custom(func(a: String, b: String) -> bool: return _against_them(a) > _against_them(b) or _against_them(a) == _against_them(b) and a < b)
	if _against_them(six[0]) < int(rules["wary"]):
		return false
	_strike("defense", six[0])
	return true


## How good a juror looks for the State, from the other table. It goes by what they said out loud: when they stood up, and when somebody asked.
func _against_them(id: String) -> int:
	var one := info(id)
	var said: Array = answers.get(id, [])
	var worry := 0
	if game.court["doubts"].has(one["doubt"]) and game.court["doubts"][one["doubt"]][game.defendant].any(game.defense.known):
		worry += 3 if "need" in said else 2
	var most := 0
	for entry: Dictionary in game.data["support"][game.defendant]:
		if game.part_of(entry["card"]) == one["part"] and "exculpatory" not in entry["rel"] and game.defense.known(entry["card"]) and not game.kept_out.has(entry["card"]):
			most = maxi(most, int(entry.get("lab", entry.get("seen", 0))))
	worry += mini(3, most) - (0 if "first" in said else 1)
	if "gap" in said:
		worry += 1 if one["gap"] == "with" else -1
	return worry


## The State is content. If the defense is too, they are sworn. If it sends somebody else home, the State gets to look again.
func _accept() -> String:
	game.log.clear()
	if _their_turn():
		return ""
	for id: String in chairs.slice(0, seats()):
		game.jury.append(info(id))
	game.log.clear()
	game.stage = "openings"
	return ""
