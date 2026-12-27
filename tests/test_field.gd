extends "res://tests/suite.gd"

const Arrest := preload("res://src/field/arrest.gd")
const Catalog := preload("res://src/io/catalog.gd")
const Rewards := preload("res://src/field/rewards.gd")
const RngStream := preload("res://src/core/rng_stream.gd")
const Scene := preload("res://src/field/scene.gd")

const CASHIER := {"id": "cashier", "kind": "witness", "involvement": "victim", "personality": "honest"}
const TICKET := {"id": "ticket", "kind": "object", "base": 3, "conditions": 1}

var actions: Dictionary = Catalog.load_json("res://data/actions.json")
var departments: Dictionary = Catalog.load_json("res://data/departments.json")
var detectives: Dictionary = Catalog.load_json("res://data/detectives.json")
var rules: Dictionary = Catalog.load_json("res://data/field_rules.json")


func _scene(run_seed := 1, extra := {}) -> Scene:
	var deck: Dictionary = departments["robbery"]["deck"].duplicate()
	deck.merge(extra)
	var roster := Scene.build_roster(departments["robbery"], ["bell", "cruz"], detectives)
	return Scene.new(roster, deck, actions, detectives, rules, "standard", RngStream.new(run_seed, "field.v1"))


func test_starting_decks_and_squads() -> void:
	for id: String in departments:
		var copies := 0
		for action: String in departments[id]["deck"]:
			ok(actions.has(action), "%s exists" % action)
			copies += departments[id]["deck"][action]
		equal(copies, 12, "%s deck" % id)
	equal(Scene.build_roster(departments["vice"], ["vega", "brooks", "cruz"], detectives),
			{"brooks": 2, "vega": 1, "cruz": 1}, "sergeant leads vice")
	equal(Scene.build_roster(departments["robbery"], ["bell", "brooks"], detectives), {}, "no sergeant in a partnership")
	equal(Scene.build_roster(departments["robbery"], ["bell", "bell"], detectives), {}, "two different detectives")


func test_four_assignments_then_refused_without_a_roll() -> void:
	var stream := RngStream.new(1, "field.v1")
	var deck: Dictionary = departments["robbery"]["deck"]
	var scene := Scene.new({"bell": 2, "cruz": 2}, deck, actions, detectives, rules, "standard", stream)
	ok(not scene.play("interview", ["cruz"], CASHIER, "handover").has("error"), "first")
	ok(not scene.play("interview", ["cruz"], CASHIER, "face").has("error"), "second")
	equal(scene.play("collect", ["cruz"], TICKET, "take").get("error"), "detective has no assignment left", "spent detective")
	equal(scene.play("interview", ["bell"], CASHIER, "car").get("error"), "no copy ready", "both copies used")
	ok(not scene.play("collect", ["bell"], TICKET, "take").has("error"), "third")
	ok(not scene.play("forensics", ["bell"], TICKET, "ink").has("error"), "fourth")
	var draws := stream.draws
	ok(scene.play("search", ["bell"], {"id": "lobby", "kind": "zone", "base": 2}, "look").has("error"), "fifth")
	equal(stream.draws, draws, "refused plays roll nothing")
	equal(scene.ready_copies["search"], 1, "refused plays spend nothing")


func test_repeat_needs_a_changed_approach() -> void:
	var scene := _scene()
	scene.play("interview", ["cruz"], CASHIER, "handover")
	equal(scene.check("interview", ["cruz"], CASHIER, "handover"), "repeat needs a changed approach", "same again")
	equal(scene.check("interview", ["bell"], CASHIER, "handover"), "", "different detective")
	scene.play("interview", ["bell"], CASHIER, "handover")
	scene.ready_copies["interview"] = 1
	var support := [{"id": "photo", "origin": "film", "bonus": 1}]
	equal(scene.check("interview", ["bell"], CASHIER, "handover", support), "question already repeated this scene", "third time")


func test_collected_object_can_always_be_kept() -> void:
	var seen := {}
	for run_seed in 200:
		var result := _scene(run_seed).play("collect", ["bell"], TICKET, "take")
		seen[result["certainty"]] = true
		if not result["can_keep"]:
			ok(false, "could not keep at margin %d" % result["margin"])
	ok(seen.has("unresolved") and seen.has("strong"), "saw both extremes")


func test_support_counts_each_origin_once() -> void:
	var twice := [{"origin": "clerk", "bonus": 1}, {"origin": "clerk", "bonus": 1}]
	equal(Scene.support_bonus(twice, 2), 1, "one origin")
	equal(Scene.support_bonus([{"origin": "a", "bonus": 2}, {"origin": "b", "bonus": 2}], 2), 2, "cap")


func test_two_detective_ability() -> void:
	var scene := _scene(1, {"good_cop_bad_cop": 1})
	equal(scene.check("good_cop_bad_cop", ["cruz"], CASHIER, "handover"), "needs 2 detective(s)", "one")
	equal(scene.check("good_cop_bad_cop", ["cruz", "cruz"], CASHIER, "handover"), "needs different detectives", "same twice")
	scene.play("good_cop_bad_cop", ["cruz", "bell"], CASHIER, "handover")
	equal(scene.assignments, {"bell": 1, "cruz": 1}, "costs one assignment each")


func test_things_use_a_target_number() -> void:
	var scene := _scene()
	equal(scene.target_number(TICKET), 9, "base 5, difficulty 3, water damage 1")
	var result := scene.play("collect", ["bell"], TICKET, "take")
	ok(not result.has("world_die"), "the world does not roll")
	equal(result["margin"], result["player_die"] + 2 - 9, "die plus skill against the number")
	equal(scene.chances("collect", ["bell"], TICKET), {"learn": 0.4, "strong": 0.1}, "exact odds")


func test_people_hold_back_by_involvement_and_personality() -> void:
	var scene := _scene()
	var suspect := {"id": "x", "kind": "suspect", "involvement": "culprit", "personality": "composed"}
	ok(scene.play("interview", ["cruz"], CASHIER, "handover").has("world_die"), "people roll back")
	var victim := scene.chances("interview", ["cruz"], CASHIER)
	var culprit := scene.chances("interview", ["cruz"], suspect)
	ok(victim["learn"] >= 0.85 and culprit["learn"] <= 0.45, "victim %s, culprit %s" % [victim, culprit])
	var hostile := {"id": "y", "kind": "suspect", "involvement": "hiding", "personality": "hostile"}
	ok(scene.resistance("interrogate", hostile) < scene.resistance("interview", hostile), "approach matters")


func test_rewards_offer_new_abilities_first() -> void:
	var deck: Dictionary = departments["robbery"]["deck"]
	var abilities := actions.keys().filter(func(id: String) -> bool: return actions[id]["ability"])
	for run_seed in 100:
		var offers := Rewards.offer(deck, abilities, actions, ["dead_lead"], rules, RngStream.new(run_seed, "rewards.v1"))
		equal(offers.size(), 3, "three offers")
		ok("reopen_lead" in offers, "one offer answers the open question")
		ok(offers.all(func(id: String) -> bool: return not deck.has(id)), "all new")
	var few := Rewards.offer(deck, ["rush_lab"], actions, [], rules, RngStream.new(1, "rewards.v1"))
	equal([few[0], few.size()], ["rush_lab", 3], "duplicates only fill the gap")
	equal(Rewards.offer({"search": 3}, [], actions, [], rules, RngStream.new(1, "r")), [] as Array[String], "copies are capped")


func test_arrest_support() -> void:
	var clerk := {"origin": "clerk", "certainty": "strong", "supports": true, "links_to_act": true}
	var copy := clerk.duplicate()
	var car := {"origin": "car", "certainty": "conclusive", "supports": true, "indirect": true}
	var keys := {"origin": "keys", "certainty": "probable", "supports": true}
	var needs: Dictionary = rules["arrest"]
	equal(Arrest.evaluate([clerk, copy, car], true, false, needs)["net"], 3, "repeats and indirect links")
	ok(Arrest.evaluate([clerk, car, keys], true, false, needs)["allowed"], "enough support")
	ok(not Arrest.evaluate([clerk, car, keys], true, true, needs)["allowed"], "open alibi blocks")
	ok(not Arrest.evaluate([clerk, car, keys], false, false, needs)["allowed"], "no offense")
	var doubt := {"origin": "clerk", "certainty": "strong", "supports": false}
	equal(Arrest.evaluate([clerk, doubt], true, false, needs)["net"], 0, "a disputed source counts for nothing")
