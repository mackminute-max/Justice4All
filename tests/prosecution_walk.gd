extends SceneTree
## Presses random buttons on the real courtroom screens until several trials have ended, at every text size, and opens the save now and then.
## godot --headless --path . --script res://tests/prosecution_walk.gd -- 40 1   (seconds, seed)

const Look := preload("res://ui/look/look.gd")
const Player := preload("res://tools/prosecution_player.gd")
const RngStream := preload("res://src/core/rng_stream.gd")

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
	_dice = RngStream.new(int(words[1]) if words.size() > 1 else 1, "walk")
	var until := Time.get_ticks_msec() + seconds * 1000
	var ended := {}
	var presses := 0
	var seen := {}
	while Time.get_ticks_msec() < until:
		_main.start_court(int(words[2]) if words.size() > 2 else _dice.below(_main.CourtHost.ready_cases().size()))
		Look.text_scale = Look.SIZES[_dice.below(3)]
		# Half the time, somebody who knows the case plays the first part of it.
		var ahead := _dice.below(2) * _dice.below(75)
		var player := Player.new(_main._screen.trial, "good", _dice.below(1000), _dice.below(3) > 0, ["never", "fair", "cheap"][_dice.below(3)])
		# Sometimes they play until something that rarely comes up by pressing at random.
		var stop: String = ["", "selection", "chambers", "their_opening", "split", "deliberation"][_dice.below(6)]
		if stop != "":
			player.skill = ["good", "plain", "random"][_dice.below(3)] if stop != "selection" else "good"
			player.deals = "never"
			ahead = 400
		while ahead > 0 and _main._screen.trial.stage not in ["over", stop]:
			_main._screen.send(player.next())
			ahead -= 1
		for step in 700:
			await process_frame
			var host: Control = _main._screen
			if host.trial.stage == "over":
				break
			seen[host.trial.stage] = true
			_check_edges(host)
			var buttons := _buttons(host)
			if buttons.is_empty():
				_fail("nothing to press in %s" % host.trial.stage)
				break
			var button: Button = buttons[_dice.below(buttons.size())]
			# Leaving a witness at once makes for a short trial, so it's pressed less often.
			if button.get_child_count() > 0 and _dice.below(3) > 0:
				button = buttons[_dice.below(buttons.size())]
			button.pressed.emit()
			presses += 1
			if presses % 90 == 0:
				_main.resume_court()
		var trial = _main._screen.trial
		ended[trial.outcome if trial.stage == "over" else "unfinished"] = ended.get(trial.outcome if trial.stage == "over" else "unfinished", 0) + 1
		if Time.get_ticks_msec() < until and trial.stage == "over":
			await process_frame
			_check_edges(_main._screen)
	print("%d presses, endings %s, stages %s, %d problems" % [presses, ended, seen.keys(), _failed])
	quit(1 if _failed > 0 or presses < 50 else 0)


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
			_fail("a button is off the stage in %s: %s %s" % [host.trial.stage, button.text, button.get_global_rect()])


func _fail(text: String) -> void:
	_failed += 1
	if _failed < 12:
		print("FAIL ", text)
