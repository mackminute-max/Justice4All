extends SceneTree
## Writes generated cases to a file, one per line as JSON, for tools/casegen_review.py.
## godot --headless --path . --script res://tools/casegen_dump.gd -- robbery 1 1000 /tmp/robbery.jsonl

const Generator := preload("res://src/casegen/generator.gd")
const Writer := preload("res://src/casegen/writer.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var asked: String = args[4] if args.size() > 4 else "random"
	var file := FileAccess.open(args[3], FileAccess.WRITE)
	for run_seed in range(int(args[1]), int(args[2]) + 1):
		var case := Generator.generate(args[0], run_seed, asked)
		if not case.has("items"):
			continue
		case["profiles"] = {}
		case["searches"] = {}
		for role: String in case["people"]:
			case["profiles"][role] = Writer.profile(case, role)
			case["searches"][role] = " ".join(Writer.focus(case, role)[3]["lines"]) if role not in ["victim", "witness"] else ""
		file.store_line(JSON.stringify(case))
	quit()
