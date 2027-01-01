extends SceneTree
## Presses random buttons on the real investigation screens, from the crime to the arrest, at every text size, and opens the save now and then.
## The reopened case has to be the same case. An arrest goes on into court.
## godot --headless --path . --script res://tests/case_walk.gd -- 40 1   (seconds, seed)

const CaseHost := preload("res://ui/case/host.gd")
const Investigation := preload("res://src/investigation/investigation.gd")
const Look := preload("res://ui/look/look.gd")
const Player := preload("res://tools/investigation_player.gd")
const RngStream := preload("res://src/core/rng_stream.gd")

## Pressed less often, so a case lasts long enough to see most of it.
const HASTY := ["End interview", "Release it", "End it", "Close it", "Never mind", "Close", "Back to work", "Skip", "Release The Scene", "Release the scene", "Release it", "Floor plan", "End Interview"]
const KEEN := ["Make an arrest", "Search a place", "Ask for a search warrant", "Go and get them", "Put out a BOLO", "It takes the half day", "It takes the night", "Write the affidavit", "Ask a judge for a warrant", "Type up", "Add something", "Put it in", "Get a warrant", "Search it now", "Serve it", "Search it", "Bring them up", "Ask somebody in", "Ask them in", "Persuade", "Pressure", "Sit down with them", "Polygraph", "In-person lineup"]

var _main: Control
var _dice: RngStream
var _failed := 0


func _initialize() -> void:
	_main = load("res://ui/main.tscn").instantiate()
	root.add_child(_main)
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	await process_frame
	var words := OS.get_cmdline_user_args()
	var seconds := int(words[0]) if words.size() > 0 else 40
	_dice = RngStream.new(int(words[1]) if words.size() > 1 else 1, "case walk")
	var until := Time.get_ticks_msec() + seconds * 1000
	var ended := {}
	var seen := {}
	var presses := 0
	while Time.get_ticks_msec() < until:
		_main.start_case(CaseHost.VERSIONS[_dice.below(CaseHost.VERSIONS.size())])
		Look.text_scale = Look.SIZES[_dice.below(3)]
		if _dice.below(3) > 0:
			_ahead()
		for step in 300:
			await process_frame
			var host: Control = _main._screen
			if host.inv != null and host.inv.phase == "over" and host._queue.is_empty() and host.screen.get_script().resource_path.ends_with("end_screen.gd") or Time.get_ticks_msec() > until + 8000:
				break
			seen[_where(host)] = true
			_check_edges(host)
			var buttons := _buttons(host)
			if buttons.is_empty():
				_fail("nothing to press in %s" % _where(host))
				break
			var button: Button = buttons[_dice.below(buttons.size())]
			for again in 2:
				if button.text.to_lower() in HASTY.map(func(text: String) -> String: return text.to_lower()) or _named(button) in HASTY:
					button = buttons[_dice.below(buttons.size())]
			# Now and then, what leads to a search or an arrest, which a random hand seldom finds.
			if _dice.below(4) == 0:
				var keen := buttons.filter(func(one: Button) -> bool: return one.accessibility_name in KEEN or one.text in KEEN)
				if not keen.is_empty():
					button = keen[_dice.below(keen.size())]
			button.pressed.emit()
			presses += 1
			if presses % 80 == 0 and host.inv != null and host.inv == _main._screen.inv:
				var before: Dictionary = host.inv.to_save()
				_main.resume_case()
				if JSON.stringify(_main._screen.inv.to_save()) != JSON.stringify(before):
					_fail("the save opened as a different case")
		var inv = _main._screen.inv
		var how := "unfinished" if inv == null or inv.phase != "over" else "nobody" if inv.ending["arrested"] == "" else str(inv.ending["arrested"])
		ended[how] = ended.get(how, 0) + 1
		if inv != null and inv.phase == "over":
			await process_frame
			_check_edges(_main._screen)
			if inv.ending["arrested"] != "":
				_main._screen.to_court.emit(inv)
				await process_frame
				if _main._screen.get("trial") == null or _main._screen.trial.defendant != inv.ending["arrested"]:
					_fail("the arrest didn't reach the court")
				seen["court"] = true
	print("%d presses, endings %s, saw %s, %d problems" % [presses, ended, seen.keys(), _failed])
	quit(1 if _failed > 0 or presses < 50 else 0)


## Somebody who knows how to investigate plays the first part of it, or nearly all of it.
func _ahead() -> void:
	var host: Control = _main._screen
	# Any two of the four.
	var all := ["cruz", "price", "vega", "bell"]
	var first: String = all.pop_at(_dice.below(4))
	host.send_out([first, all[_dice.below(3)]])
	var player := Player.new(Investigation.new(host.inv.setup), ["careful", "bluffer", "intimidate", "random"][_dice.below(4)])
	var commands: Array = player.play().commands
	for command: Dictionary in commands.slice(0, commands.size() if _dice.below(3) == 0 else _dice.below(commands.size() + 1)):
		host.send(command.duplicate(true), true)


func _named(button: Button) -> String:
	for label: Label in button.find_children("*", "Label", true, false):
		return label.text.capitalize()
	return ""


func _where(host: Control) -> String:
	var node: Control = host.sheet if host.sheet != null else host.screen
	var name_: String = node.get_script().resource_path.get_file().get_basename()
	return "%s %s" % [name_, host.view["open"]] if name_ == "hub_screen" and host.view["open"] != "" else name_


func _buttons(from: Node) -> Array:
	return from.find_children("*", "Button", true, false).filter(func(node: Node) -> bool:
		return (node as Button).is_visible_in_tree() and not (node as Button).disabled and (node as Button).get_focus_mode_with_override() != Control.FOCUS_NONE)


## Every button has to be on the stage, unless it's inside something that scrolls.
func _check_edges(host: Control) -> void:
	var stage := Rect2(Vector2.ZERO, Look.STAGE).grow(2)
	for button: Button in _buttons(host):
		var up: Node = button
		while up != null and up is not ScrollContainer:
			up = up.get_parent()
		if up == null and not stage.encloses(button.get_global_rect()):
			_fail("a button is off the stage in %s: %s %s" % [_where(host), button.text, button.get_global_rect()])


func _fail(text: String) -> void:
	_failed += 1
	if _failed < 12:
		print("FAIL ", text)
