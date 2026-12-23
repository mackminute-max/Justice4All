extends "res://tests/suite.gd"
## Guards the tuned conviction odds. Ranges allow for sampling noise at this trial count.

const Catalog := preload("res://src/io/catalog.gd")
const Policy := preload("res://src/court/policy.gd")
const Trial := preload("res://src/court/trial.gd")

const TRIALS := 480


func _rate(id: String, mode := "standard") -> float:
	var all := Catalog.attorneys()
	var state: Array = all["state"].keys()
	var defense: Array = all["defense"].keys()
	var case_data := Catalog.trial_case(id)
	var rules := Catalog.court_rules("tuned")
	var convictions := 0
	for i in TRIALS:
		var first := i % 4
		var second := (first + 1 + (i / 4) % 3) % 4
		var team := {state[first]: all["state"][state[first]], state[second]: all["state"][state[second]]}
		var defender: String = defense[(i / 12) % 4]
		var trial := Trial.new(case_data, rules, team, {defender: all["defense"][defender]}, mode, i)
		while not trial.is_over():
			trial.play(Policy.choose(trial))
		convictions += int(trial.verdict["convict"])
	return 100.0 * convictions / TRIALS


func _within(id: String, low: float, high: float) -> void:
	var rate := _rate(id)
	ok(rate >= low and rate <= high, "%s convicted %.1f%%, wanted %d to %d" % [id, rate, low, high])


func test_strong_cases_usually_win() -> void:
	_within("solid", 68, 88)


func test_uncertain_cases_are_a_gamble() -> void:
	_within("mixed", 28, 48)


func test_one_source_never_convicts() -> void:
	_within("one_source", 0, 0)


func test_innocent_defendant_with_an_alibi_rarely_loses() -> void:
	_within("wrong_suspect", 0, 9)
