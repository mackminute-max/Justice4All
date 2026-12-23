extends RefCounted
## Decides a case from admitted claims only. It has no access to what really happened.


## claims: [{origin, issues, polarity (+1 or -1), weight}]
## persuasion: issue -> points won or lost in closing arguments
static func evaluate(claims: Array, issues: Array, rules: Dictionary, persuasion := {}) -> Dictionary:
	var ledger := {}
	var convict := true
	for issue: String in issues:
		var entry := score_issue(claims, issue, rules, persuasion.get(issue, 0))
		ledger[issue] = entry
		convict = convict and entry["proved"]
	return {"convict": convict, "ledger": ledger}


static func score_issue(claims: Array, issue: String, rules: Dictionary, persuasion := 0) -> Dictionary:
	var support := {}
	var contrary := {}
	for claim: Dictionary in claims:
		if issue not in claim["issues"]:
			continue
		var side := support if claim["polarity"] > 0 else contrary
		side[claim["origin"]] = maxi(side.get(claim["origin"], 0), claim["weight"])
	var origins := support.duplicate()
	origins.merge(contrary)
	var net := 0
	var positive := 0
	var contradicted := false
	for origin: String in origins:
		var value: int = support.get(origin, 0) - contrary.get(origin, 0)
		net += value
		if value > 0:
			positive += 1
		elif value < 0:
			contradicted = true
	var total := net + persuasion
	# An independent source against the state raises the bar, on top of its own weight.
	var needed: int = rules["proof_needed"] + (rules["contradicted_extra"] if contradicted else 0)
	return {
		"needed": needed,
		"net": net,
		"persuasion": persuasion,
		"total": total,
		"positive_origins": positive,
		"proved": total >= needed and positive >= rules["origins_needed"],
	}
