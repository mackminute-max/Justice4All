extends RefCounted
## Arrest support, read from police records only. It never knows who is guilty.

const POINTS := {"probable": 1, "strong": 2, "conclusive": 2}


## observations: [{origin, certainty, supports (bool), indirect (bool), links_to_act (bool)}]
static func evaluate(observations: Array, offense_supported: bool, open_alibi: bool, rules: Dictionary) -> Dictionary:
	var support := {}
	var contrary := {}
	var linked := false
	for item: Dictionary in observations:
		var points: int = POINTS.get(item["certainty"], 0)
		if item.get("indirect", false):
			points = mini(points, 1)
		var side := support if item["supports"] else contrary
		side[item["origin"]] = maxi(side.get(item["origin"], 0), points)
	var origins := support.duplicate()
	origins.merge(contrary)
	var net := 0
	var groups := 0
	for origin: String in origins:
		var value: int = support.get(origin, 0) - contrary.get(origin, 0)
		net += value
		if value > 0:
			groups += 1
			linked = linked or observations.any(func(item: Dictionary) -> bool:
				return item["origin"] == origin and item["supports"] and item.get("links_to_act", false) \
						and POINTS.get(item["certainty"], 0) > 0)
	var missing: Array[String] = []
	if net < rules["net_needed"]:
		missing.append("more support")
	if groups < rules["groups_needed"]:
		missing.append("a second independent source")
	if not linked:
		missing.append("a link to the act")
	if not offense_supported:
		missing.append("proof an offense happened")
	if open_alibi:
		missing.append("an answer to the alibi")
	return {"net": net, "groups": groups, "missing": missing, "allowed": missing.is_empty()}
