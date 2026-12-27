extends Control
## Between scenes: follow a lead, arrest someone or close the case.

const CaseFile := preload("res://ui/case_file.gd")
const Kit := preload("res://ui/kit.gd")

var _main: Control
var _run: RefCounted
var _confirming := ""  # a suspect id, or "suspend"


func _init(main: Control) -> void:
	_main = main
	_run = main.run


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		child.queue_free()
	var left: int = _run.scene_limit() - _run.scene_number
	var chargeable: bool = _run.known_suspects().any(func(id: String) -> bool: return _run.arrest_report(id)["possible"])
	var last_step := "No scenes left. Choose who to arrest, or close the case." if chargeable else "No scenes left, and nobody you can charge."
	var remaining := last_step if left == 0 else "%d scene%s left" % [left, "" if left == 1 else "s"]
	var body := Kit.row([_leads(), _suspects(), _file()], 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(Kit.page(Kit.column([
		Kit.row([Kit.column([Kit.label("Case review", 28, Kit.WHITE, Kit.HEAD),
				Kit.label("Scene %d of %d finished" % [_run.scene_number, _run.scene_limit()], 15, Kit.MUTED)], 0), Kit.spacer(), Kit.label(remaining, 18, Kit.GOLD, Kit.BOLD)]),
		body], 12)))
	if _confirming != "":
		add_child(Kit.modal(_confirm(), 560))


func _leads() -> Control:
	var list := Kit.column([], 8)
	for lead: Dictionary in _run.open_leads():
		var parts := [Kit.wrapped(lead["name"], 18, Kit.INK, Kit.TYPED), Kit.wrapped(lead["reason"], 15, Kit.INK)]
		if lead["visited"]:
			parts.append(Kit.label("Visited before", 14, Kit.INK_SOFT))
		if lead["closes_after"] > 0:
			var next: int = _run.scene_number + 1
			var when := "Last chance" if lead["closes_after"] == next else "Open until scene %d" % lead["closes_after"]
			parts.append(Kit.wrapped("%s. %s" % [when, lead["closing_reason"]], 14, Color("a33a28"), Kit.BOLD))
		list.add_child(Kit.card(Kit.column(parts, 1), func() -> void: _main.send({"type": "follow", "location": lead["id"]}),
				Kit.PAPER_DIM if lead["visited"] else Kit.PAPER))
	for id: String in _run.closed_leads():
		list.add_child(Kit.wrapped("Closed: %s" % _run.place_name(id), 15, Kit.MUTED))
	return Kit.wide(Kit.column([Kit.label("Follow a lead", 22, Kit.WHITE, Kit.HEAD), Kit.scroll(list)], 8), 330)


func _suspects() -> Control:
	var list := Kit.column([], 10)
	for id: String in _run.known_suspects():
		var report: Dictionary = _run.arrest_report(id)
		var arrest := Kit.button("Arrest", _ask.bind(id), true)
		arrest.disabled = not report["possible"]
		var needs := "Ready to arrest. The trial begins and the investigation ends."
		if report["thin"]:
			needs = "Your last chance. The file is thin: it lacks %s. You can still arrest, but the defense gets an extra play before trial." % ", ".join(report["missing"])
		elif not report["possible"]:
			needs = "Can't arrest. Still needs " + ", ".join(report["missing"]) + "."
		list.add_child(Kit.panel(Kit.column([
			Kit.row([Kit.label(_run.case_data["suspects"][id]["name"], 20, Kit.WHITE, Kit.TYPED), Kit.spacer(), arrest]),
			Kit.label("Support %d of 4, from %d source%s" % [maxi(report["net"], 0), report["groups"], "" if report["groups"] == 1 else "s"], 16, Kit.AQUA, Kit.BOLD),
			Kit.wrapped(needs, 15, Kit.MUTED)], 4)))
	if list.get_child_count() == 0:
		list.add_child(Kit.wrapped("Nobody yet. Find something that points to a person.", 16, Kit.MUTED))
	if _run.out_of_scenes() and _run.open_leads().is_empty():
		var stuck: bool = not _run.known_suspects().any(func(id: String) -> bool: return _run.arrest_report(id)["possible"])
		if stuck:
			list.add_child(Kit.panel(Kit.column([
				Kit.wrapped("The case goes cold", 20, Kit.INK, Kit.TYPED),
				Kit.wrapped("You need proof that a crime happened and at least one thing tying a suspect to it. Close the case to see what you missed.", 16, Kit.INK),
				Kit.button("See what happened", func() -> void: _main.send({"type": "suspend"}), true, 18)], 8), Kit.PAPER))
	var suspend := Kit.button("Close the case without an arrest", _ask.bind("suspend"))
	return Kit.wide(Kit.column([Kit.label("Suspects", 22, Kit.WHITE, Kit.HEAD), Kit.scroll(list), suspend], 8), 330)


func _file() -> Control:
	var side := Kit.column([Kit.label("Case File", 22, Kit.WHITE, Kit.HEAD), Kit.scroll(CaseFile.list(_run))], 8)
	side.custom_minimum_size.x = 330
	return side


func _confirm() -> Control:
	var parts := []
	var go: Button
	if _confirming == "suspend":
		parts = [Kit.label("Close the case?", 28, Kit.INK, Kit.HEAD), Kit.wrapped("Nobody is charged, and you'll see what really happened.", 17, Kit.INK)]
		go = Kit.button("Close it", func() -> void: _main.send({"type": "suspend"}), true, 18)
	else:
		var suspect := _confirming
		parts = [Kit.label("Arrest %s for %s?" % [_run.case_data["suspects"][suspect]["name"], _run.case_data["charge"].to_lower()], 28, Kit.INK, Kit.HEAD),
				Kit.wrapped("Your file goes to court as it stands. You will have:", 17, Kit.INK)]
		for source: Dictionary in _run.court_file(suspect)["state_sources"]:
			var note: String = source["name"] + " (" + source["finding"] + ")"
			if not source["weaknesses"].is_empty():
				note += ". Weak point: " + source["weaknesses"][0]["text"]
			if source.get("objection_ground", "") == "foundation" and not source["custodian"]:
				note += ". Nobody can vouch for how it was handled"
			parts.append(Kit.wrapped(note, 16, Kit.INK_SOFT))
		go = Kit.button("Make the arrest", func() -> void: _main.send({"type": "arrest", "suspect": suspect}), true, 18)
	parts.append(Kit.row([go, Kit.button("Not yet", _ask.bind(""), false, 18)]))
	return Kit.column(parts, 10)


func _ask(what: String) -> void:
	_confirming = what
	_build()
