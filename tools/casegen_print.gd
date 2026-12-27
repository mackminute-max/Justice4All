extends SceneTree
## Prints generated cases as text.
## godot --headless --path . --script res://tools/casegen_print.gd -- robbery 1 3 random

const Generator := preload("res://src/casegen/generator.gd")
const Writer := preload("res://src/casegen/writer.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for run_seed in range(int(args[1]), int(args[2]) + 1):
		var case := Generator.generate(args[0], run_seed, args[3] if args.size() > 3 else "random")
		print("# %s\n" % Writer.setting(case))
		print(Writer.plain(Writer.first_view(case)))
		for role: String in Writer.suspects(case):
			print("## Looking hard at %s\n" % case["people"][role]["name"])
			print(Writer.plain(Writer.focus(case, role), "### "))
		print("## The truth\n")
		print(Writer.plain(Writer.truth(case), "### "))
		print("(thrown out before this one: %d)\n" % case["discarded"].size())
	quit()
