extends Control
## The investigation table: pick someone or something, a question, a card and a detective.

const CaseFile := preload("res://ui/case_file.gd")
const Kit := preload("res://ui/kit.gd")

const LEVEL_TITLES := ["No clear answer", "Probable", "Strong"]

var _main: Control
var _run: RefCounted
var _target := ""
var _question := ""
var _action := ""
var _actors: Array = []
var _confirming := false
var _list_scroll: ScrollContainer


func _init(main: Control) -> void:
	_main = main
	_run = main.run


func _ready() -> void:
	_build()


func _build() -> void:
	var scrolled := 0
	if is_instance_valid(_list_scroll):
		scrolled = _list_scroll.scroll_vertical
	for child in get_children():
		child.queue_free()
	var targets: Array = _run.visible_targets()
	if _find(targets, _target).is_empty():
		_target = targets[0]["id"]
	var body := Kit.row([_target_list(targets), _sheet(_find(targets, _target)), _file()], 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(Kit.page(Kit.column([_header(), body, _hand(_find(targets, _target))], 12)))
	_list_scroll.set_deferred("scroll_vertical", scrolled)
	if not _run.outcome.is_empty() and not _run.outcome.has("seen"):
		add_child(Kit.modal(_result()))
	elif not _run.pending_item.is_empty():
		add_child(Kit.modal(_result()))
	elif _confirming:
		add_child(Kit.modal(_confirm_end(), 460))


func _left() -> int:
	return _run.scene.assignments.values().reduce(func(sum: int, value: int) -> int: return sum + value, 0)


func _header() -> Control:
	var limit: int = _run.scene_limit()
	var after: int = limit - _run.scene_number
	var line := Kit.row([
		Kit.column([Kit.label(_run.location["name"], 28, Kit.WHITE, Kit.HEAD),
			Kit.label("Scene %d of %d, %s after this one" % [_run.scene_number, limit, "none" if after == 0 else str(after)], 15, Kit.MUTED)], 0),
		Kit.spacer()], 12)
	for id: String in _run.setup["detectives"]:
		var left: int = _run.scene.assignments[id]
		line.add_child(Kit.panel(Kit.column([Kit.label(_run.detectives[id]["name"], 15, Kit.WHITE, Kit.BOLD),
				Kit.label("%d assignment%s left" % [left, "" if left == 1 else "s"], 14, Kit.AQUA if left > 0 else Kit.MUTED)], 0), Kit.PANEL, 8))
	line.add_child(Kit.button("End scene", _end_scene, not _run.has_play(), 18))
	return line


func _target_list(targets: Array) -> Control:
	var list := Kit.column([Kit.wrapped(_run.location["text"], 15, Kit.MUTED)], 8)
	for target: Dictionary in targets:
		var open: int = _run.visible_questions(target).filter(func(q: Dictionary) -> bool: return not _run.is_answered(q["id"])).size()
		var chosen: bool = target["id"] == _target
		list.add_child(Kit.card(Kit.column([
			Kit.wrapped(target["name"], 16, Kit.INK, Kit.TYPED),
			Kit.label("%s, %s" % [target["type"], "%d open" % open if open > 0 else "done"], 14, Kit.INK_SOFT)], 0),
			_pick_target.bind(target["id"]), Kit.PAPER if open > 0 else Kit.PAPER_DIM, chosen))
	var holder := Kit.scroll(list)
	holder.custom_minimum_size.x = 250
	holder.size_flags_horizontal = Control.SIZE_FILL
	_list_scroll = holder
	return holder


func _sheet(target: Dictionary) -> Control:
	var list := Kit.column([Kit.wrapped(target["name"], 24, Kit.WHITE, Kit.HEAD), Kit.wrapped(target["text"], 16, Kit.MUTED)], 8)
	var manner: String = _run.personality_label(target)
	if manner != "":
		list.add_child(Kit.wrapped(manner, 16, Kit.AQUA, Kit.BOLD))
	for question: Dictionary in _run.visible_questions(target):
		var done: bool = _run.is_answered(question["id"])
		var usable: Array = _run.usable_actions(question)
		var note := "Answered" if done else ", ".join(usable.map(func(id: String) -> String: return _run.actions[id]["name"]))
		if not done and usable.is_empty():
			note = "Needs a card you don't have"
		elif not done and _run.answers.has(question["id"]):
			note += ". So far: %s" % LEVEL_TITLES[_run.answers[question["id"]]].to_lower()
		list.add_child(Kit.card(Kit.column([
			Kit.wrapped(question["label"], 17, Kit.INK, Kit.BOLD), Kit.wrapped(note, 14, Kit.INK_SOFT)], 0),
			_pick_question.bind(question["id"]), Kit.PAPER_DIM if done or usable.is_empty() else Kit.PAPER,
			question["id"] == _question, not done and not usable.is_empty()))
	var question := _find(_run.visible_questions(target), _question)
	var parts := [Kit.scroll(list)]
	if not question.is_empty():
		parts.append(_play_panel(target, question))
	else:
		parts.append(Kit.panel(Kit.label("Choose a question to see your odds.", 16, Kit.MUTED)))
	var sheet := Kit.column(parts, 10)
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return sheet


func _play_panel(target: Dictionary, question: Dictionary) -> Control:
	if _action == "":
		return Kit.panel(Kit.label("No card for this is ready. Cards refresh next scene.", 16, Kit.MUTED))
	var action: Dictionary = _run.actions[_action]
	var people := Kit.row([], 8)
	for id: String in _run.setup["detectives"]:
		var person: Dictionary = _run.detectives[id]
		var chosen: bool = id in _actors
		var pick := Kit.button("%s  %d" % [person["name"], person["skills"][action["skill"]]], _pick_actor.bind(id), false, 15)
		if chosen:
			pick.add_theme_stylebox_override("normal", Kit.box(Kit.RAISED, 6, 8, Kit.CORAL))
		pick.disabled = _run.scene.assignments[id] == 0
		people.add_child(pick)
	var problem: String = _run.check_act(target, question, _action, _actors)
	var line := "%s card, %s skill" % [action["name"], action["skill"].capitalize().to_lower()]
	var support: Array = _run.support_for(question)
	if not support.is_empty():
		line += ". Helped by " + " and ".join(support.map(func(item: Dictionary) -> String:
			return _run.case_data["cards"].get(item["id"], {"title": "the item you kept"})["title"]))
	var odds := Kit.label(problem.left(1).to_upper() + problem.substr(1), 16, Kit.GOLD)
	if problem == "":
		odds.text = _odds(target, question)
	var go := Kit.button("Play card", _play, true, 18)
	go.disabled = problem != ""
	return Kit.panel(Kit.column([Kit.wrapped(line, 16, Kit.WHITE), people, Kit.row([odds, Kit.spacer(), go])], 8))


func _odds(target: Dictionary, question: Dictionary) -> String:
	var needed: int = _run.target_number(target, question, _action)
	# Exact odds against a suspect would give away who is guilty.
	if needed == 0 and target["type"] == "Suspect":
		return "Suspects may be hiding something. You can't read the odds."
	var chances: Dictionary = _run.chances(target, question, _action, _actors)
	var text := "%s to learn something, %s for a strong answer" % [Kit.percent(chances["learn"]), Kit.percent(chances["strong"])]
	return text if needed == 0 else "Reach %d: %s" % [needed, text]


func _file() -> Control:
	var side := Kit.column([Kit.label("Case File", 22, Kit.WHITE, Kit.HEAD), Kit.scroll(CaseFile.list(_run))], 8)
	side.custom_minimum_size.x = 290
	return side


func _hand(target: Dictionary) -> Control:
	var question := _find(_run.visible_questions(target), _question)
	var usable: Array = _run.usable_actions(question) if not question.is_empty() else []
	var hand := Kit.row([], 7)
	var ids: Array = _run.deck.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return int(a in usable) > int(b in usable))
	for id: String in ids:
		var ready: int = _run.scene.ready_copies[id]
		var suits: bool = id in usable and ready > 0
		var face := Kit.column([Kit.wrapped(_run.actions[id]["name"], 15, Kit.INK, Kit.BOLD), Kit.label("%d of %d" % [ready, _run.deck[id]], 14, Kit.INK_SOFT)], 0)
		var card := Kit.card(face, _pick_action.bind(id), Kit.PAPER if suits else Kit.PAPER_DIM.darkened(0.12 if question else 0.0), id == _action and suits, suits)
		card.custom_minimum_size = Vector2(112, 78)
		card.tooltip_text = _run.actions[id]["text"]
		hand.add_child(card)
	var strip := ScrollContainer.new()
	strip.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip.custom_minimum_size.y = 92
	strip.add_child(hand)
	return strip


func _result() -> Control:
	var result: Dictionary = _run.outcome
	var sheet := Kit.column([
		Kit.wrapped(result["title"], 16, Kit.INK_SOFT, Kit.BOLD),
		Kit.label(LEVEL_TITLES[result["level"]], 34, Kit.INK, Kit.HEAD),
		Kit.wrapped(result["text"], 19, Kit.INK, Kit.TYPED),
		Kit.wrapped(_roll_text(result), 15, Kit.INK_SOFT),
	], 12)
	if not _run.pending_item.is_empty():
		sheet.add_child(Kit.wrapped("Take it into evidence? You can come back for it if you leave it.", 16, Kit.INK))
		sheet.add_child(Kit.row([Kit.button("Keep it", _decide.bind(true), true, 18), Kit.button("Leave it", _decide.bind(false), false, 18)]))
		return sheet
	for id: String in result["new_cards"]:
		sheet.add_child(_note("Filed", _run.case_data["cards"][id]["title"]))
	for id: String in result["new_leads"]:
		sheet.add_child(_note("New lead", _run.place_name(id)))
	for name: String in result["revealed"]:
		sheet.add_child(_note("Now here", name))
	if result["level"] == 0:
		sheet.add_child(Kit.wrapped("You can try once more this scene with a different card or detective.", 15, Kit.INK_SOFT))
	elif not result["improved"]:
		sheet.add_child(Kit.wrapped("Nothing you didn't already have.", 15, Kit.INK_SOFT))
	sheet.add_child(Kit.row([Kit.button("Continue", _close_result, true, 18)]))
	return sheet


func _roll_text(result: Dictionary) -> String:
	var yours := "You rolled %d, plus %d for skill and support: %d." % [result["player_die"], result["bonus"], result["player_die"] + result["bonus"]]
	if result.has("target_number"):
		return "%s You needed %d." % [yours, result["target_number"]]
	if result["is_suspect"]:
		return yours + " You can't tell how hard they're holding back."
	return "%s They rolled %d, %+d for how they feel about talking." % [yours, result["world_die"], result["resistance"]]


func _note(kind: String, text: String) -> Control:
	return Kit.row([Kit.label(kind, 16, Kit.INK_SOFT), Kit.wrapped(text, 16, Kit.INK, Kit.BOLD)])


func _confirm_end() -> Control:
	return Kit.column([
		Kit.label("Leave the scene?", 28, Kit.INK, Kit.HEAD),
		Kit.wrapped("You still have %d assignment%s here. Unused ones don't carry over." % [_left(), "" if _left() == 1 else "s"], 17, Kit.INK),
		Kit.row([Kit.button("Leave", func() -> void: _main.send({"type": "end_scene"}), true, 18), Kit.button("Stay", _cancel_end, false, 18)]),
	], 14)


# --- Input ---


func _pick_target(id: String) -> void:
	_target = id
	_question = ""
	_action = ""
	_actors = []
	_build()


func _pick_question(id: String) -> void:
	_question = id
	var target := _find(_run.visible_targets(), _target)
	var question := _find(_run.visible_questions(target), id)
	var best: Dictionary = _run.best_play(target, question)
	if not best.is_empty():
		_action = best["action"]
		_actors = best["actors"]
		_build()
		return
	_action = ""
	for action: String in _run.usable_actions(question):
		if _run.scene.ready_copies.get(action, 0) > 0:
			_pick_action(action)
			return
	_build()


func _pick_action(id: String) -> void:
	_action = id
	_actors = _best_actors()
	_build()


func _pick_actor(id: String) -> void:
	if _run.actions[_action]["detectives"] == 1:
		_actors = [id]
	_build()


## Starts with whoever is best at the card and still free.
func _best_actors() -> Array:
	var ids: Array = _run.setup["detectives"].duplicate()
	if _run.actions[_action]["detectives"] == 2:
		return ids
	var skill: String = _run.actions[_action]["skill"]
	ids.sort_custom(func(a: String, b: String) -> bool:
		var free := func(id: String) -> int: return int(_run.scene.assignments[id] > 0)
		return [free.call(a), _run.detectives[a]["skills"][skill]] > [free.call(b), _run.detectives[b]["skills"][skill]])
	return [ids[0]]


func _play() -> void:
	_main.send({"type": "act", "target": _target, "question": _question, "action": _action, "actors": _actors}, false)
	_build()


func _decide(keep: bool) -> void:
	_main.send({"type": "keep", "keep": keep}, false)
	var gained: Dictionary = _run.outcome
	if not keep or (gained["new_cards"].is_empty() and gained["new_leads"].is_empty() and gained["revealed"].is_empty()):
		_close_result()
	else:
		_build()


func _close_result() -> void:
	_run.outcome["seen"] = true
	_question = ""
	_action = ""
	_build()


func _end_scene() -> void:
	if _run.has_play():
		_confirming = true
		_build()
	else:
		_main.send({"type": "end_scene"})


func _cancel_end() -> void:
	_confirming = false
	_build()


func _find(entries: Array, id: String) -> Dictionary:
	for entry: Dictionary in entries:
		if entry["id"] == id:
			return entry
	return {}
