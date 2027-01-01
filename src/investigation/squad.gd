extends RefCounted
## What the rest of the squad asks the two detectives at the start and the end of a half shift, and what the two of them talk about in the car.
## Every pairing has its own scenes ("pair", or Cruz and Price without one). In the car they never talk about the case.
## Nothing here changes the case. The scenes only read what has happened, and never say what it means.

const Catalog := preload("res://src/io/catalog.gd")
const PATH := "res://data/investigation/squad.json"


## The scene that fits best and hasn't been used, or nothing. `at` is start or end, `block` is the half shift it belongs to, and `seen` is {scene: which answer was picked, or -1}.
static func pick(game: RefCounted, at: String, block: int, seen: Dictionary) -> Dictionary:
	var fits: Array = Catalog.load_json(PATH)["scenes"].filter(func(scene: Dictionary) -> bool:
		return scene["at"] == at and not seen.has(scene["id"]) and is_for(scene, game.setup["detectives"]) and _holds(game, scene.get("when", {}), block, seen))
	if fits.is_empty():
		return {}
	var best: int = fits.map(func(scene: Dictionary) -> int: return int(scene.get("rank", 0))).max()
	fits = fits.filter(func(scene: Dictionary) -> bool: return int(scene.get("rank", 0)) == best)
	# Equal ones take turns from game to game.
	return fits[(int(game.setup["seed"]) + block) % fits.size()]


static func is_for(scene: Dictionary, detectives: Array) -> bool:
	return scene.get("pair", ["cruz", "price"]).all(func(id: String) -> bool: return id in detectives)


static func _holds(game: RefCounted, when: Dictionary, block: int, seen: Dictionary) -> bool:
	var met := func(id: String) -> bool: return game.people.has(id)
	var just := func(id: String) -> bool: return game.people.has(id) and game.people[id]["block"] == block and not game.people[id]["log"].is_empty()
	var had := func(id: String) -> bool: return id in game.case_file
	for key: String in when:
		var want: Variant = when[key]
		var fine := false
		match key:
			"blocks": fine = block >= int(want[0]) and block <= int(want[1])
			"half": fine = game.first_half(block) == (int(want) == 0)
			"just": fine = want.any(just)
			"met": fine = want.all(met)
			"unmet": fine = not want.any(met)
			"has": fine = want.any(had)
			"all": fine = want.all(had)
			"lacks": fine = not want.any(had)
			"arrested": fine = game.arrest.is_empty() != want
			"released": fine = game.hearings.any(func(one: Dictionary) -> bool: return not one["held"] and one["block"] == block) == want
			"searched": fine = game.finished.is_empty() != want
			"threat": fine = game.court["threats"].any(func(threat: Dictionary) -> bool: return threat["block"] == block and threat["by"] == want)
			"promise": fine = game.court["said"].any(func(said: Dictionary) -> bool: return said["block"] == block and said["kind"] == "promise" and said["by"] == want)
			"promised": fine = game.promised(want[0], want[1])
			"lawyer": fine = game.people.values().any(func(state: Dictionary) -> bool: return state["lawyer_block"] == block and state["lawyer"] and not state.get("let_go", false)) == want
			"said": fine = seen.get(want[0], -1) == int(want[1])
			"seen": fine = seen.has(want)
		if not fine:
			return false
	return true
