extends RefCounted
## Base for test suites.

var checks := 0
var failures: Array[String] = []


func equal(actual: Variant, expected: Variant, what: String) -> void:
	checks += 1
	if actual != expected:
		failures.append("%s: expected %s, got %s" % [what, expected, actual])


func ok(condition: bool, what: String) -> void:
	equal(condition, true, what)
