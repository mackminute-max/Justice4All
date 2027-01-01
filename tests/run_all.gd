extends SceneTree
## Runs every test. Exits with code 1 if anything fails.
## godot --headless --path . --script res://tests/run_all.gd
## Add "-- trial" to run only the tests with that word in their name.

const SUITES := [
	preload("res://tests/test_core.gd"), preload("res://tests/test_dialogue.gd"),
	preload("res://tests/test_field.gd"),
	preload("res://tests/test_court.gd"),
	preload("res://tests/test_run.gd"),
	preload("res://tests/test_balance.gd"),
	preload("res://tests/test_inquiry.gd"),
	preload("res://tests/test_trial.gd"),
	preload("res://tests/test_casegen.gd"),
	preload("res://tests/test_investigation.gd"),
	preload("res://tests/test_arrest.gd"),
	preload("res://tests/test_ask_in.gd"),
	preload("res://tests/test_flags.gd"),
	preload("res://tests/test_case.gd"),
	preload("res://tests/test_pretrial.gd"),
	preload("res://tests/test_rest_of_trial.gd"),
	preload("res://tests/test_prosecution.gd"),
	preload("res://tests/test_prosecutors.gd"),
	preload("res://tests/test_tutorials.gd"),
]


func _initialize() -> void:
	var words := OS.get_cmdline_user_args()
	var total := 0
	var failed := 0
	for script: GDScript in SUITES:
		for method in script.get_script_method_list():
			var test: String = method["name"]
			if not test.begins_with("test_") or not words.is_empty() and not Array(words).any(func(word: String) -> bool: return test.contains(word)):
				continue
			var suite: Object = script.new()
			suite.call(test)
			total += 1
			# A script error stops a test early, so a test with no checks also fails.
			if suite.failures.is_empty() and suite.checks > 0:
				continue
			failed += 1
			print("FAIL %s" % test)
			for failure: String in suite.failures:
				print("     %s" % failure)
			if suite.checks == 0:
				print("     made no checks")
	print("%d tests, %d failed" % [total, failed])
	quit(1 if failed > 0 or total == 0 else 0)
