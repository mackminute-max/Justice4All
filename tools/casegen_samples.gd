extends SceneTree
## Writes the sample documents: seeds in order from 1, the cases in one file and the answers in another.
## godot --headless --path . --script res://tools/casegen_samples.gd -- <folder>

const Generator := preload("res://src/casegen/generator.gd")
const Writer := preload("res://src/casegen/writer.gd")
const SAMPLES := [["robbery", 10], ["burglary", 3]]


func _initialize() -> void:
	var folder: String = OS.get_cmdline_user_args()[0]
	var cases := "# Dade 84: generated cases\n\nThese are the first seeds in order, not picked. Each case reads the way a detective would find it. The answers are in a separate file, so you can guess first.\n\n"
	var answers := "# Dade 84: the answers\n\nSpoilers for every sample case. For each one: what comes back when you look hard at each person, then the truth.\n\n"
	for sample: Array in SAMPLES:
		for run_seed in range(1, sample[1] + 1):
			var case := Generator.generate(sample[0], run_seed)
			var title := "%s %d: %s" % [Generator.data()["crimes"][sample[0]]["name"], run_seed, case["places"]["site"]["first"]]
			cases += "# %s\n\n%s" % [title, Writer.plain(Writer.first_view(case), "### ")]
			answers += "# %s\n\n" % title
			for role: String in Writer.suspects(case):
				answers += "## Looking hard at %s\n\n%s" % [case["people"][role]["name"], Writer.plain(Writer.focus(case, role), "### ")]
			answers += "## The truth\n\n" + Writer.plain(Writer.truth(case), "### ")
	_write(folder.path_join("sample-cases.md"), cases)
	_write(folder.path_join("sample-answers.md"), answers)
	quit()


func _write(path: String, text: String) -> void:
	FileAccess.open(path, FileAccess.WRITE).store_string(text.replace("$", "\\$"))
	print(path)
