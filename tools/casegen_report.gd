extends SceneTree
## Generates many cases of every crime type and reports how often one was thrown out, why, and how alike they are.
## godot --headless --path . --script res://tools/casegen_report.gd -- 2000
## Add a complication to force it and a crime type to run only that one: -- 500 inside_help robbery

const Generator := preload("res://src/casegen/generator.gd")
const Writer := preload("res://src/casegen/writer.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var count := int(args[0]) if args.size() > 0 else 2000
	var asked: String = args[1] if args.size() > 1 else "random"
	var failed := 0
	for crime: String in [args[2]] if args.size() > 2 else Generator.CRIMES:
		var reasons := {}
		var tallies := {}
		var texts := {}
		var lines := {}
		var tried := 0
		var worst := 0
		var alike := 0
		var last: Array = []
		var began := Time.get_ticks_msec()
		for run_seed in range(1, count + 1):
			var case := Generator.generate(crime, run_seed, asked)
			tried += case["discarded"].size() + 1
			worst = maxi(worst, case["discarded"].size())
			for reason: String in case["discarded"]:
				reasons[reason] = reasons.get(reason, 0) + 1
			if not case.has("items"):
				failed += 1
				continue
			var parts := [
				case["places"]["site"]["first"], case["people"]["offender"]["need"]["id"], case["people"]["offender"]["link"]["id"],
				case["item"]["kind"] if case["tags"].has("item") else "cash only", _ending(case),
			]
			for pair: Array in [["people", case["people"].size()], ["complication", case["complication"]], ["wrong person", case["people"].has("wrong")], ["shifts needed", case["check"]["shifts"]], ["site", parts[0]], ["need", parts[1]], ["link", parts[2]], ["taken", parts[3]], ["what became of it", parts[4]]]:
				var tally: Dictionary = tallies.get_or_add(pair[0], {})
				tally[pair[1]] = tally.get(pair[1], 0) + 1
			if not last.is_empty():
				alike += range(parts.size()).filter(func(index: int) -> bool: return parts[index] == last[index]).size()
			last = parts
			texts[Writer.plain(Writer.first_view(case))] = true
			for item: Dictionary in case["items"]:
				if item["channel"] == "talk":
					lines[item["text"]] = lines.get(item["text"], 0) + 1
		var seconds := (Time.get_ticks_msec() - began) / 1000.0
		print("\n%s: %d cases in %.0f s, %d without a fair case" % [crime, count, seconds, failed])
		print("  thrown out: %d of %d tries (%.0f%%), at most %d in a row" % [tried - count, tried, 100.0 * (tried - count) / tried, worst])
		print("  reasons: %s" % [_sorted(reasons)])
		print("  different first views: %d of %d" % [texts.size(), count])
		print("  two cases in a row share %.2f of 5 parts (site, need, link, thing taken, what became of it)" % (float(alike) / maxi(1, count - 1)))
		for name: String in tallies:
			print("  %s: %s" % [name, _sorted(tallies[name])])
		print("  most repeated line: %s" % [_sorted(lines).slice(0, 1)])
	quit(1 if failed > 0 else 0)


func _ending(case: Dictionary) -> String:
	for event: Dictionary in case["events"]:
		if event["act"] in ["pawn", "pass_orders", "give", "keep_item"]:
			return event["act"]
	return "spent"


func _sorted(tally: Dictionary) -> Array:
	var keys := tally.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b) if tally[a] == tally[b] else tally[a] > tally[b])
	return keys.map(func(key: Variant) -> String: return "%s %d" % [key, tally[key]])
