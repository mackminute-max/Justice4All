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


## Answers whoever is waiting for a reply, with something that gives nothing away.
func answer(game: RefCounted) -> void:
	for person: String in game.people:
		while not game.waiting(person).is_empty():
			var replies: Array = game.waiting(person)
			var plain := replies.filter(func(reply: Dictionary) -> bool: return not reply.has("gives") and not reply.has("patience"))
			equal(game.dispatch({"type": "reply", "person": person, "choice": replies.find(plain[0]) if not plain.is_empty() else 0}), "", "an answer")
