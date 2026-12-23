extends "res://tests/suite.gd"

const Catalog := preload("res://src/io/catalog.gd")
const Player := preload("res://tools/field_player.gd")
const Policy := preload("res://src/court/policy.gd")
const Run := preload("res://src/run/run.gd")

const SETUP := {"seed": 5, "mode": "standard", "detectives": ["bell", "cruz"], "attorneys": ["reyes", "cole"]}


func _played(run_seed: int, style: String) -> Run:
	var run_setup := SETUP.duplicate()
	run_setup["seed"] = run_seed
	var run := Run.new(run_setup)
	Player.new(run, style).finish()
	return run


func test_case_references_resolve() -> void:
	var data: Dictionary = Catalog.load_json("res://data/cases/blue_marlin.json")
	var actions: Dictionary = Catalog.load_json("res://data/actions.json")
	var places: Array = data["locations"].map(func(place: Dictionary) -> String: return place["id"])
	var known := {}
	var needed := []
	var gained := {}
	for card: String in data["cards"]:
		known[card] = true
	for place: Dictionary in data["locations"] + [{"targets": data["shared_targets"]}]:
		for target: Dictionary in place["targets"]:
			needed.append_array(target.get("requires", []).reduce(func(all: Array, group: Array) -> Array: return all + group, []))
			for question: Dictionary in target["questions"]:
				needed.append_array(question.get("requires", []).reduce(func(all: Array, group: Array) -> Array: return all + group, []))
				needed.append_array(question.get("helped_by", []))
				if question.has("item"):
					known[question["item"]] = true
				for action: String in question["actions"]:
					ok(actions.has(action), "%s uses %s" % [question["id"], action])
				for effect: Dictionary in question["effects"].values():
					for flag: String in effect.get("flags", []):
						known[flag] = true
					for lead: String in effect.get("leads", []):
						ok(lead in places, "%s opens %s" % [question["id"], lead])
					if effect.has("card"):
						ok(data["cards"].has(effect["card"]), "%s gives %s" % [question["id"], effect["card"]])
						gained[effect["card"]] = true
	for fact: String in needed:
		ok(known.has(fact), "%s can be obtained" % fact)
	for card: String in data["cards"]:
		ok(gained.has(card), "%s can be found" % card)


func test_save_restores_the_same_run() -> void:
	var run := _played(11, "random")
	var text := JSON.stringify(run.to_save())
	var copy: Run = Run.restore(Catalog.integers(JSON.parse_string(text)))
	equal(copy.disposition, run.disposition, "disposition")
	equal(copy.cards, run.cards, "cards")
	equal(copy.score(), run.score(), "score")


func test_leaving_an_object_allows_a_return() -> void:
	var run := Run.new(SETUP)
	var act := {"type": "act", "target": "ticket", "question": "collect_ticket", "action": "collect", "actors": ["bell"]}
	equal(run.dispatch(act), "", "collect")
	ok(run.dispatch({"type": "end_scene"}) != "", "must decide first")
	equal(run.dispatch({"type": "keep", "keep": false}), "", "leave")
	ok(not run.facts.has("ticket_item") and not run.is_answered("collect_ticket"), "still there")


func test_best_play_is_always_allowed() -> void:
	var run := Run.new(SETUP)
	ok(run.has_play(), "a new scene has plays")
	for step in 4:
		for target: Dictionary in run.visible_targets():
			for question: Dictionary in run.visible_questions(target):
				var best := run.best_play(target, question)
				if best.is_empty() or not run.pending_item.is_empty():
					continue
				equal(run.dispatch({"type": "act", "target": target["id"], "question": question["id"],
						"action": best["action"], "actors": best["actors"]}), "", question["id"])
				if not run.pending_item.is_empty():
					run.dispatch({"type": "keep", "keep": true})
	ok(not run.has_play(), "no plays once the assignments are gone")


func test_random_runs_finish() -> void:
	var results := {}
	for run_seed in 150:
		var run := _played(run_seed, "random")
		equal(run.phase, "debrief", "seed %d" % run_seed)
		results[run.disposition] = true
	ok(results.has("unresolved"), "some investigations stay unresolved")


func test_a_good_investigation_can_arrest_marsh() -> void:
	var arrests := 0
	for run_seed in 60:
		arrests += int(_played(run_seed, "informed").defendant == "marsh")
	ok(arrests >= 45, "informed player arrests Marsh %d times in 60" % arrests)


func test_reed_cannot_be_arrested_over_his_alibi() -> void:
	var run := Run.new(SETUP)
	for card: String in ["doorman_car", "dock_id", "reed_keys", "cashier_handover"]:
		run.cards[card] = {"level": 2, "scene": 1, "disputed": false}
	ok(run.arrest_report("reed")["allowed"], "the wrong arrest is possible")
	run.cards["timecard"] = {"level": 1, "scene": 2, "disputed": false}
	ok(not run.arrest_report("reed")["allowed"], "the timecard blocks it")
