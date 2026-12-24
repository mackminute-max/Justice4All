extends "res://ui/investigation/entries.gd"
## Summaries and links in court: the investigation's, and the people who only appear at a trial.


func at_lab(_id: String) -> bool:
	return false


func summary(id: String) -> Dictionary:
	if game.rules["prosecutors"].has(id):
		var info: Dictionary = game.rules["prosecutors"][id]
		var ability: Dictionary = game.rules["court_abilities"][info["ability"]]
		return {"kind": "person", "title": info["name"], "text": info["profile"], "rows": ["%s: %s" % [ability["name"], ability["text"]]]}
	var juror: Dictionary = game.juror(id)
	if not juror.is_empty():
		var rows := [juror["asked"]] if id in game.asked else []
		if game.insight.get("juror", "") == id:
			rows = [game.insight["text"]]
		return {"kind": "person", "title": juror["name"], "text": juror["job"] + ".", "rows": rows}
	return super(id)


## With somebody on the stand, what they could swear to comes first.
func of_kind(kind: String) -> Array:
	var ids: Array = super(kind)
	if kind != "statement" or game.witness == "":
		return ids
	var who: String = game.defendant if game.is_detective(game.witness) else game.witness
	var theirs := ids.filter(func(id: String) -> bool: return card(id).get("by", "") == who)
	return theirs + ids.filter(func(id: String) -> bool: return id not in theirs)
