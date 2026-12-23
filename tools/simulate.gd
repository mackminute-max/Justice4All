extends SceneTree
## Runs simulated trials and prints conviction rates.
## godot --headless --path . --script res://tools/simulate.gd -- --trials 5000 --rules tuned --mode standard

const Catalog := preload("res://src/io/catalog.gd")
const Contest := preload("res://src/core/contest.gd")
const Policy := preload("res://src/court/policy.gd")
const Trial := preload("res://src/court/trial.gd")

const CASES := ["airtight", "solid", "mixed", "thin", "one_source", "wrong_suspect", "wrong_suspect_no_alibi"]


func _initialize() -> void:
	var options := {"trials": "2000", "rules": "tuned", "mode": "standard", "seed": "1", "set": "", "teams": ""}
	var args := OS.get_cmdline_user_args()
	for i in range(0, args.size() - 1, 2):
		options[args[i].trim_prefix("--")] = args[i + 1]
	var rules := Catalog.court_rules(options["rules"])
	for pair: String in options["set"].split(",", false):  # for example --set proof_needed=2
		rules[pair.get_slice("=", 0)] = str_to_var(pair.get_slice("=", 1))
	_print_hand_check()
	print("\nrules=%s mode=%s trials per case=%s seed=%s %s" % [options["rules"], options["mode"],
			options["trials"], options["seed"], options["set"]])
	for id: String in CASES:
		_run_case(id, rules, options)
	quit()


## Exact odds for four sources at one roll each, with no cross-examination.
func _print_hand_check() -> void:
	print("Exact odds, document rules, no defense play:")
	for net: int in [2, 4]:
		var strong := Contest.chance_at_least(net, 3)
		var weak := Contest.chance_at_least(net, 1) - strong
		var pair := strong * strong + 2 * strong * weak
		print("  advantage +%d: one pair %.1f%%, both pairs %.1f%%" % [net, pair * 100, pair * pair * 100])


func _run_case(id: String, rules: Dictionary, options: Dictionary) -> void:
	var case_data := Catalog.trial_case(id)
	var all := Catalog.attorneys()
	var teams := _pairs(all["state"].keys())
	var defenders: Array = all["defense"].keys()
	var trials := int(options["trials"])
	var by_team := {}
	var convictions := 0
	for i in trials:
		# Rotate through every pairing evenly.
		var team: Array = teams[i % teams.size()]
		var defender: String = defenders[(i / teams.size()) % defenders.size()]
		var trial := Trial.new(case_data, rules, _pick(all["state"], team), _pick(all["defense"], [defender]),
				options["mode"], hash([options["seed"], id, i]))
		while not trial.is_over():
			trial.play(Policy.choose(trial))
		var won := int(trial.verdict["convict"])
		convictions += won
		var key := "+".join(team)
		var tally: Array = by_team.get(key, [0, 0])
		by_team[key] = [tally[0] + won, tally[1] + 1]
	print("%-24s %5.1f%% convicted" % [id, 100.0 * convictions / trials])
	if options["teams"] != "":
		for key: String in by_team:
			print("    %-14s %5.1f%%" % [key, 100.0 * by_team[key][0] / by_team[key][1]])


func _pairs(ids: Array) -> Array:
	var pairs := []
	for a in ids.size():
		for b in range(a + 1, ids.size()):
			pairs.append([ids[a], ids[b]])
	return pairs


func _pick(from: Dictionary, ids: Array) -> Dictionary:
	var out := {}
	for id: String in ids:
		out[id] = from[id]
	return out
