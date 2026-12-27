extends RefCounted
## Plea talks: what has been offered, what they said, and the next offer. The office uses it before the trial, and so does the last round after a jury couldn't agree.
## The screen it's put on has host, _charge, _rec, _focus, _say, _send and _build.

const Look := preload("res://ui/look/look.gd")


static func fill(on: Control, page: VBoxContainer, foot: HBoxContainer) -> void:
	var trial = on.host.trial
	var pre = trial.pre
	var words: Dictionary = pre.rules["plea"]
	for old: Dictionary in pre.talks:
		var side := Look.column([Look.Speech.lines("You: \"%s\"" % pre.offer_line(old["offer"]["charge"], old["offer"]["rec"]), 13.5), Look.Speech.lines(old["text"], 15.5)], 4)
		page.add_child(Look.row([Look.portrait(trial.lawyer()["art"], "calm", trial.lawyer()["name"], Vector2(58, 74)), side], 12))
		page.add_child(Look.line())
	if not pre.agreed.is_empty():
		on._say(page, "They've said yes. The judge still has to accept it, and until then either side can walk away.")
		on._say(page, _judge(on, pre.agreed["charge"], pre.agreed["rec"]))
		var enter := Look.button("Take it to the judge", on._send.bind({"type": "plead"}), Look.CORAL, 22)
		foot.add_child(enter)
		on._focus = enter
		return
	if pre.talk_open() != "":
		on._say(page, pre.talk_open().left(1).to_upper() + pre.talk_open().substr(1) + ".")
		if not pre.served:
			var file := Look.button("The file", on._open.bind("defense"), Look.TEAL, 20)
			file.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			page.add_child(file)
		return
	if trial.stage == "split" and not pre.last_word.is_empty():
		# They've named their price, and it's this or nothing.
		on._say(page, "\"%s\"" % pre.offer_line(pre.last_word["charge"], pre.last_word["rec"]), 17)
		on._say(page, _judge(on, pre.last_word["charge"], pre.last_word["rec"]), 14)
		var take_it := Look.button("Offer them that", on._send.bind({"type": "offer"}.merged(pre.last_word)), Look.CORAL, 22)
		foot.add_child(take_it)
		on._focus = take_it
		return
	on._say(page, ("%s A plea ends the case today. It counts for less than a verdict" + (", but for more than no verdict at all." if trial.stage == "split" else ", and the jury never hears about talks that fail.")) % ["", "They'll hear one more offer.", "They'll hear two more offers.", "They'll hear three offers."][pre.tries])
	var row := func(title: String, all: Array, name_: Callable, chosen: String, take: Callable) -> void:
		page.add_child(Look.title(title, 20))
		var line := HFlowContainer.new()
		line.add_theme_constant_override("h_separation", 10)
		line.add_theme_constant_override("v_separation", 8)
		for id: String in all:
			line.add_child(Look.button(name_.call(id), take.bind(id), Look.TEAL if id == chosen else Look.PAPER, 19))
		page.add_child(line)
	row.call("Plead to", pre.pleadable(), func(id: String) -> String: return trial.rules["charges"][id]["name"], on._charge, func(id: String) -> void:
		on._charge = id
		on._build())
	row.call("And the State asks for", words["recs"].keys(), func(id: String) -> String: return words["recs"][id], on._rec, func(id: String) -> void:
		on._rec = id
		on._build())
	page.add_child(Look.line())
	on._say(page, "\"%s\"" % pre.offer_line(on._charge, on._rec), 17)
	on._say(page, _judge(on, on._charge, on._rec), 14)
	var offer := Look.button("Make the offer", on._send.bind({"type": "offer", "charge": on._charge, "rec": on._rec}), Look.CORAL, 22)
	foot.add_child(offer)
	on._focus = offer


static func _judge(on: Control, charge: String, rec: String) -> String:
	var trial = on.host.trial
	var pre = trial.pre
	var gives: String = pre.judge_gives(charge, rec)
	return pre.rules["plea"]["judge"]["decides" if rec == "none" else "follows" if gives == rec else "heavier"].format({"sentence": pre.sentence_for(charge, gives), "who": trial.title_of(trial.defendant)})
