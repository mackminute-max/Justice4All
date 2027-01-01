extends "res://ui/look/table.gd"
## Runs one trial on the screen: what is showing, the Case File, and the save.

const CaseFile := preload("res://ui/look/case_file.gd")
const Catalog := preload("res://src/io/catalog.gd")
const ChargeScreen := preload("res://ui/court/charge_screen.gd")
const ChambersScreen := preload("res://ui/court/chambers_screen.gd")
const CourtScreen := preload("res://ui/court/court_screen.gd")
const EaselScreen := preload("res://ui/court/easel_screen.gd")
const Flags := preload("res://ui/look/flags.gd")
const HearingScreen := preload("res://ui/court/hearing_screen.gd")
const HubScreen := preload("res://ui/court/hub_screen.gd")
const OfficeScreen := preload("res://ui/court/office_screen.gd")
const Pages := preload("res://ui/court/pages.gd")
const RecessScreen := preload("res://ui/court/recess_screen.gd")
const RoomView := preload("res://ui/case/room_view.gd")
const SelectionScreen := preload("res://ui/court/selection_screen.gd")
const SplitScreen := preload("res://ui/court/split_screen.gd")
const StoryScreen := preload("res://ui/court/story_screen.gd")
const Trial := preload("res://src/prosecution/trial.gd")
const WrapScreen := preload("res://ui/court/wrap_screen.gd")

const READY_PATH := "res://data/prosecution/starlite_ready.json"
const MINE := -1
const IN_COURT := ["stand", "cross", "repair", "direct", "theirs"]

var trial: Trial
var saves := SafeSave.new("court_test")
## What's open in the office, and how much of the news has been read. It isn't saved.
var view := {"open": "", "news": 0}
## How each list of the Case File was last sorted, which is saved, and its filters, which aren't.
var sorts := {}
var list_memory := {}
var _shown := ""  # the last day and half the player was told about
var _last := ""  # the stage that was on the screen before this one
var number := MINE  # which finished investigation this is, or the player's own


func has_save() -> bool:
	return saves.exists()


static func ready_cases() -> Array:
	return Catalog.load_json(READY_PATH)


func start(which: int) -> void:
	number = which
	take(Trial.Investigation.restore(ready_cases()[which]))


## Tries a case the player has just investigated. The trial keeps its own copy of the file.
func take(investigation: RefCounted) -> void:
	trial = Trial.new(investigation)
	view = {"open": "", "news": 0}
	# The sorts chosen during the investigation carry over.
	sorts = {}
	save()
	_shown = ""
	_last = trial.stage
	_new_day(func() -> void: play(Pages.handoff(trial), "Review the file", refresh))


func resume() -> bool:
	var found: Variant = saves.read(func(data: Variant) -> Variant:
		if data is not Dictionary or not data.has("commands"):
			return null
		number = int(data.get("number", MINE))
		sorts = data.get("sorts", {}).duplicate()
		return Trial.restore(Catalog.integers(data)))
	if found == null:
		saves.clear()
		return false
	trial = found
	view = {"open": "", "news": trial.pre.news.size()}
	_shown = _today()
	_last = trial.stage
	refresh()
	return true


func can_save() -> bool:
	return trial != null


func save() -> bool:
	return saves.write(trial.to_save().merged({"number": number, "sorts": sorts}))


func snapshot() -> Dictionary:
	return {"kind": "court", "data": trial.to_save().merged({"number": number, "sorts": sorts}), "label": "In court: State v. %s. %s" % [trial.title_of(trial.defendant) if trial.defendant != "" else "nobody yet", when()]}


## Sends a command and saves. A second click on the same button carries the same count and is refused.
func send(command: Dictionary, stay := false) -> bool:
	command["at"] = trial.commands.size()
	var error := trial.dispatch(command)
	if error != "":
		note("Not now", error.left(1).to_upper() + error.substr(1) + ".")
		return false
	save()
	if not stay or _today() != _shown:
		refresh()
	return true


## The day and half the case is in, or nothing once it's over. The jury is picked and hears everything on one day.
func _today() -> String:
	if trial.stage in ["verdict", "over"]:
		return ""
	return trial.pre.when() if _before_trial() else "%s / Morning" % trial.pre.words["trial_day"]


func _before_trial() -> bool:
	return trial.jury.is_empty() and trial.stage != "selection"


## A picture of Miami whenever the case moves to another session before the trial, or to the day of the trial.
func _new_day(after: Callable) -> void:
	_shown = _today()
	var day: Array = trial.pre.day(_shown)
	pass_time(day[0], "%s. %s" % [day[1], "The trial starts today." if _shown.begins_with(trial.pre.words["trial_day"]) else ["No sessions left before the trial.", "One session left to prepare.", "Two sessions to prepare."][trial.pre.half_days()]], after)


## The verdict, and then the sentence, which comes some weeks later.
func _verdict() -> void:
	var pages := Pages.verdict(trial)
	if trial.outcome not in ["guilty", "lesser"]:
		_pages(pages, "Close the case" if trial.outcome != "hung" else "What happens now?", {"type": "finish"})
		return
	var day: Array = trial.pre.day("%s / Morning" % trial.pre.words["sentencing_day"])
	play(pages, "Proceed", func() -> void:
		pass_time(day[0], "%s. The sentence." % day[1], func() -> void: _pages([Pages.sentencing(trial)], "Close the case", {"type": "finish"})))


func refresh() -> void:
	var today := _today()
	var scene := _scene(today)
	_last = trial.stage
	if today != "" and today != _shown:
		if scene.is_empty():
			_new_day(refresh)
		else:
			play(scene, "Proceed", _new_day.bind(refresh))
		return
	if not scene.is_empty():
		play(scene, "Proceed", refresh)
		return
	match trial.stage:
		"handoff": show_screen(OfficeScreen.new(self))
		"charge": show_screen(ChargeScreen.new(self))
		"office": show_screen(StoryScreen.new(self) if view["open"] == "story" else HubScreen.new(self))
		"hearing": show_screen(HearingScreen.new(self))
		"plea": _pages(Pages.plea(trial), "Close the case", {"type": "finish"})
		"selection": show_screen(SelectionScreen.new(self))
		"their_opening": _pages(Pages.their_opening(trial), "Back to court", {"type": "their_opening_done"})
		"openings": _pages(Pages.hall(trial) + Pages.openings(trial), "Call the first witness", {"type": "openings_done"})
		"closings": _pages(Pages.closings(trial), "The jury goes out", {"type": "closings_done"})
		"deliberation": _pages(Pages.deliberation(trial), "They have an answer", {"type": "verdict"})
		"verdict": _verdict()
		"split": show_screen(SplitScreen.new(self))
		"state", "rebuttal", "closing": show_screen(EaselScreen.new(self))
		"recess": show_screen(RecessScreen.new(self))
		"chambers": show_screen(ChambersScreen.new(self))
		"over": show_screen(WrapScreen.new(self))
		_: show_screen(CourtScreen.new(self))


## What the prosecutors have to say to each other on the way from one stage to the next. Somebody who went straight to court has skipped the office and its evenings.
func _scene(today: String) -> Array:
	if trial.commands.any(func(command: Dictionary) -> bool: return command["type"] == "begin"):
		return Pages.between(trial, "lunch") if trial.stage == "recess" and _last != "recess" else []
	if today != _shown and today.begins_with(trial.pre.words["trial_day"]):
		return Pages.between(trial, "night")
	if trial.stage == _last:
		return []
	match trial.stage:
		"office": return Pages.meeting(trial) if _last == "handoff" else []
		"recess": return Pages.between(trial, "lunch")
	return []


func _pages(pages: Array, last: String, after: Dictionary) -> void:
	play(pages, last, func() -> void: send(after))


func when() -> String:
	if _before_trial():
		return trial.pre.when()
	return "%s / %s" % [trial.court["day"], "Afternoon" if trial.recessed else "Morning"]


func explain(term: String) -> void:
	var words: Array = trial.rules["terms"][term]
	note(words[0], words[1])


# --- The Case File ---


func open_file() -> void:
	choose("Case File", func(_id: String) -> bool: return true, "", Callable())


## Opens the Case File to look, or to choose something: `fits` says what may be chosen, `text` names the button and `picked` gets the card.
func choose(title: String, fits: Callable, text: String, picked: Callable, extra: Array = [], start_at := "") -> void:
	var file := CaseFile.new()
	file.title = title
	file.lines = ["%s / %s" % [trial.data["number"], trial.court["title"].to_upper()], "STATE V. %s" % trial.title_of(trial.defendant).to_upper(), "Charge: %s" % trial.charge_name()]
	var groups := {"People": ["person"], "Evidence": ["evidence"], "Statements": ["statement"], "Records": ["record"], "Subjects": ["topic", "personal"], "In court": ["claim"]}
	var all: Array = trial.case_file + trial.standing.keys()
	for name_: String in groups:
		var ids: Array = all.filter(func(id: String) -> bool: return trial.card(id)["kind"] in groups[name_] and fits.call(id))
		file.tabs.append({"name": name_, "ids": ids})
	# Sorted by speaker, whoever is on the stand comes first.
	file.first_speaker = trial.title_of(trial.witness) if trial.witness != "" else ""
	file.entry = _entry
	file.mark = func(id: String) -> String: return "no" if trial.broken.has(id) or trial.kept_out.has(id) or trial.taken_back(id) else "check" if trial.heard.has(id) or trial.standing.has(id) else ""
	file.flags = _flag_state
	file.sorts = sorts
	file.sorts_changed = save
	file.memory = list_memory
	if not picked.is_valid():
		file.flag_to = func(id: String, key: String) -> void:
			# The notes belong to the investigation, which the trial keeps its own copy of.
			if id in trial.inv.case_file and trial.inv.dispatch(Flags.command(trial.inv, id, key)) == "":
				save()
				file._build()
	file.actions = func(id: String) -> Array:
		return [{"text": text, "fill": Look.CORAL, "call": func() -> void:
			close_sheet()
			picked.call(id)}] if picked.is_valid() else []
	var before: bool = trial.called.is_empty()
	file.left_title = "The State's story so far" if before else "What the jury has heard"
	file.left = _our_story() if before else _both_stories()
	file.extra = extra.map(func(button: Dictionary) -> Dictionary: return {"text": button["text"], "call": func() -> void:
		close_sheet()
		button["call"].call()})
	if not picked.is_valid() and trial.stage not in trial.pre.STAGES + ["selection", "openings", "plea"] and not trial.jury.is_empty():
		file.extra.append({"text": "Openings again", "call": _replay})
	if start_at != "":
		for i in file.tabs.size():
			if start_at in file.tabs[i]["ids"]:
				file.show_tab(i, start_at)
	else:
		file.show_tab(2)
	file.closed.connect(func() -> void:
		list_memory = {}
		close_sheet())
	open_sheet(file)


## A card the detectives never had can't be flagged.
func _flag_state(id: String) -> Dictionary:
	if id not in trial.inv.case_file:
		return {"kind": "", "flag": "", "lab": ""}
	return Flags.state(trial.inv, id)


func _replay() -> void:
	replay(Pages.openings(trial) + (Pages.their_opening(trial) if trial.opened_late else []), "Back to court")


func _entry(id: String) -> Dictionary:
	var info: Dictionary = trial.card(id)
	var notes := [trial.note(id)]
	var words := trial.text_of(id)
	if info["kind"] == "statement":
		words = "\"%s\"" % info["text"]
		notes.append("Said by %s." % trial.title_of(info["by"]))
	if trial.is_item(id) and trial.can_bring("lab", id) and not trial.still_out(id):
		notes.append("Dr. Voss can say what the lab found. A detective can only say where it was.")
	if info["kind"] == "person":
		var said: Array = trial.case_file.filter(func(other: String) -> bool: return trial.card(other).get("by", "") == id)
		if not said.is_empty():
			notes.append("What they've said: %s." % ", ".join(said.map(func(other: String) -> String: return trial.card(other)["title"])))
	return {"kicker": {"person": "Person", "evidence": "Evidence", "statement": "Statement", "record": "Record", "claim": "Heard from the defense"}.get(info["kind"], "Subject"),
		"title": info["title"], "from": trial.title_of(info["by"]) if info["kind"] == "statement" else "", "number": trial.inv.number(id), "floor": trial.inv.data["items"].get(id, {}).get("floor", false), "panel": Pages.picture(trial, id), "text": words, "notes": notes}.merged(
			{"picture": func(area: Vector2) -> Control: return RoomView.photo(trial.inv, id, info["title"], area)} if has_photo(id) else {})


## Only things have pictures in court: the photograph that goes in with them.
func has_photo(id: String) -> bool:
	return id != "" and id != "basic" and trial.is_item(id)


## What the player has put on the pad.
func _our_story() -> Control:
	var rows := Look.column([], 8)
	for part: String in trial.rules["order"]:
		var name_ := Look.label(trial.court["parts"][part]["name"].to_upper(), 19, Look.TITLE)
		name_.custom_minimum_size.x = 130
		rows.add_child(Look.row([name_, Look.wrapped("\n".join(trial.plan[part].map(func(piece: Dictionary) -> String:
			return trial.card(piece["card"])["title"] + (" (%s)" % trial.title_of(piece["witness"]) if piece["witness"] != "" else ""))), 13)], 10))
		rows.add_child(Look.line())
	return Look.scroll(rows)


## Both sides' stories as the jury has them, one part to a row.
func _both_stories() -> Control:
	var rows := Look.column([], 8)
	var table := func(first: String, one: String, two: String, font: Font) -> HBoxContainer:
		var name_ := Look.label(first, 19, Look.TITLE)
		name_.custom_minimum_size.x = 118
		var row := Look.row([name_], 10)
		for text: String in [one, two]:
			var cell := Look.wrapped(text, 13 if font == Look.TYPED else 18, font)
			cell.size_flags_stretch_ratio = 1
			row.add_child(cell)
		return row
	rows.add_child(table.call("", "THE STATE", "THE DEFENSE", Look.TITLE))
	for part: String in trial.rules["order"]:
		rows.add_child(Look.line())
		var ours: Array = trial.heard.keys().filter(func(id: String) -> bool: return trial.part_of(id) == part and not trial.points_away(id))
		var theirs: Array = trial.standing.keys().filter(func(id: String) -> bool: return trial.part_of(id) == part)
		rows.add_child(table.call(trial.court["parts"][part]["name"].to_upper(), "\n".join(ours.map(func(id: String) -> String: return trial.card(id)["title"])),
			"\n".join(theirs.map(func(id: String) -> String: return trial.card(id)["title"] + (" (fell apart)" if trial.broken.has(id) else ""))), Look.TYPED))
	return Look.scroll(rows)
