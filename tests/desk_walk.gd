extends SceneTree
## Opens every action on the District desk, and uses the ones that answer there.
## godot --headless --path . --script res://tests/desk_walk.gd
## Add "-- shots <folder>" under xvfb-run to save a picture of each.

const Look := preload("res://ui/look/look.gd")

var _main: Control
var _failed := 0
var _shots := ""
var _whole := false  # an error on the way stops the second part without a word
var _asked := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 1 and args[0] == "shots":
		_shots = args[1]
	_main = load("res://ui/main.tscn").instantiate()
	root.add_child(_main)
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	await process_frame
	_main.start_case("")
	await _wait()
	var host: Control = _main._screen
	host.send_out(["cruz", "price"])
	host.send({"type": "roles", "roles": {"cruz": "canvass", "price": "search"}})
	for person: String in ["pruitt", "nora"]:
		host.send({"type": "approach", "detective": "cruz", "person": person})
		host.send({"type": "end_talk", "person": person, "witness": false})
	host.send({"type": "release"})
	_clear(host)
	var inv = host.inv
	# Enough in the file for every request to have something to ask about.
	inv._gain(["dutton", "skip", "denny", "shop", "r_denny_1981", "r_skip_record", "t_van"])
	host.view["open"] = ""
	host.refresh()
	await _wait()
	var hub: Control = host.screen
	await _shot("desk")
	_check(hub.MENUS.size() == 6, "six menu buttons")
	for menu: Array in hub.MENUS:
		_check(_named(hub, menu[1]) != null, "%s is on the desk" % menu[1])
	var found := []
	for menu: Array in hub.MENUS:
		if menu[3].size() == 1:
			found.append(menu[3][0])
			continue
		_named(hub, menu[1]).pressed.emit()
		await _wait()
		await _shot("menu_" + menu[0])
		_inside(hub, menu[0])
		for id: String in menu[3]:
			var name_: String = hub.ACTIONS.filter(func(action: Array) -> bool: return action[0] == id)[0][1]
			var item: Button = _named(hub, name_)
			_check(item != null and not item.disabled, "%s is under %s, and not grayed out" % [name_, menu[1]])
			found.append(id)
		_named(hub, menu[1]).pressed.emit()
		await _wait()
	_check(found.size() == hub.ACTIONS.size() and hub.ACTIONS.all(func(action: Array) -> bool: return action[0] in found), "every action is under one of them")
	_check(_named(hub, "Signal 12") != null or _named(hub, "Signal 06") != null, "the end button is at the top right")
	for action: Array in hub.ACTIONS:
		var id: String = action[0]
		if id in ["lab", "affidavit", "handover"]:
			hub._open(id)
			await _wait()
			_check(host.sheet != null or host.has_note(), "%s opens" % id)
			await _shot(id)
			host.close_sheet()
			host.close_note()
			continue
		hub._open(id)
		await _wait()
		_check(host.view["open"] == id, "%s opens" % id)
		_inside(hub, id)
		await _shot(id)
		host.view["open"] = ""
		hub._build()

	# Requests, each pressed the way the player would.
	await _press(host, "lineup", "Build one")
	_check("denny" in inv.pictured or "skip" in inv.pictured or host.has_note(), "a lineup is built, or the desk says why not")
	host.close_note()
	hub._ask({"type": "lineup", "person": "denny"}) if "denny" not in inv.pictured else null
	host.close_note()
	_check("lineup_denny" in inv.case_file, "the lineup is in the Case File")
	await _press(host, "broadcast", "Send now")
	_check(inv.favors == 1, "a favor gets patrol's answer at once")
	host.close_note()
	await _press(host, "subpoena", "Bank")
	_check(inv.subpoenas_left == 0 and inv.requests.any(func(entry: Dictionary) -> bool: return entry.has("title")), "a subpoena goes out")
	host.close_note()
	await _press(host, "subpoena", "Phone")
	_check(host.has_note(), "a second one in the same half day gets a no")
	host.close_note()
	await _press(host, "oldfiles", "Pull the file")
	_check(inv.requests_left == 1, "an old file is one of Records' two")
	await _press(host, "informant", "Ring")
	await _press(host, "informant", "Cal Dutton", false)
	_check(host.has_note(), "the informant answers")
	host.close_note()
	await _press(host, "polygraph", "Call the examiner")
	_check(inv.booked == inv.block + 1 and inv.calls_left == 0, "the examiner is booked, on a phone call")
	host.close_note()
	await _press(host, "call", "calls")
	_check(host.has_note(), "with no calls left, the desk says so")
	host.close_note()
	host.send({"type": "wait"})
	_clear(host)
	host.refresh()
	await _wait()
	await _shot("news")
	await _press(host, "polygraph", "Test them")
	_clear(host)
	await _wait()
	_check(inv.phase == "talk" and inv.testing != "", "the test is an interview")
	var tested: String = inv.testing
	host.send({"type": "end_talk", "person": tested, "witness": false})
	host.send({"type": "finish_talks"})
	_clear(host)
	host.refresh()
	await _wait()
	_check("poly_" + tested in inv.case_file, "and its chart is filed")

	# A lineup shown to the woman across the road.
	host.send({"type": "go", "plan": {"cruz": "pruitt"}})
	_clear(host)
	await _wait()
	_check(inv.talks.size() == 2, "both of them go")
	host.send({"type": "talk", "by": "cruz", "verb": "ask", "card": "lineup_denny"})
	await _wait()
	_check("s_pruitt_pick" in inv.case_file, "she picks him out")
	await _shot("talk_lineup")
	host.send({"type": "end_talk", "person": "pruitt", "witness": false})
	host.send({"type": "finish_talks"})
	_clear(host)
	host.refresh()
	await _wait()
	await _press(host, "showup", "Pruitt")
	await _press(host, "showup", "Denny", false, true)
	await _shot("showup_ready")
	var block: int = inv.block
	await _press(host, "showup", "Line them up", false)
	_clear(host)
	await _wait()
	_check(inv.block == block + 1, "a lineup takes the half day")
	host.open_file()
	await _wait()
	host.close_sheet()
	host.file_at("lineup_denny")
	await _wait()
	await _shot("lineup_card")
	host.close_sheet()

	await _ask_in(host)
	_check(_asked, "asking in got to the end")

	# A trip to the rink, where there's more than one of them to see.
	host.view["open"] = ""
	host.refresh()
	await _wait()
	await _press(host, "go", "Go")
	await _shot("arrive_or_talk")
	await _the_rest()
	_check(_whole, "the walk got to the end")
	print("%d problems" % _failed)
	quit(1 if _failed > 0 else 0)


## Asked in by telephone, seen in the interview room, and asked again face to face.
func _ask_in(host: Control) -> void:
	var inv = host.inv
	host.view["open"] = ""
	host.refresh()
	await _wait()
	host.screen._open("bring")
	await _wait()
	await _shot("ask_in_list")
	_named(host.screen, "Ask Denny Rusk in").pressed.emit()
	await _wait()
	await _shot("ask_in_ways")
	_named(host.sheet, "Martin asks").pressed.emit()
	await _wait()
	_named(host.sheet, "Pressure").pressed.emit()
	await _wait()
	_check(inv.coming.has("denny"), "he'll come in")
	await _shot("ask_in_yes")
	await _press_on(host.sheet, "Later")
	host.refresh()
	await _wait()
	await _shot("ask_in_coming")
	await _press_on(host.screen, "Sit down with them")
	await create_timer(0.6).timeout
	await _shot("ask_in_page")
	_clear(host)
	await _wait()
	_check(inv.station and _named(host.screen, "Radio the District") == null, "it's an interview in the interview room")
	await _shot("ask_in_talk")
	inv.people["denny"]["patience"] = 1
	host.send({"type": "talk", "by": "cruz", "verb": "ask", "card": "t_night"})
	await _wait()
	await _shot("ask_in_walks")
	host.send({"type": "end_talk", "person": "denny", "witness": false})
	await create_timer(0.6).timeout
	await _shot("ask_in_walk_page")
	host.send({"type": "finish_talks"})
	_clear(host)
	host.refresh()
	await _wait()
	inv.block -= 1 if inv.blocks_left() < 3 else 0
	host.send({"type": "go", "plan": {"cruz": "dutton"}})
	_clear(host)
	await _wait()
	inv.people["dutton"]["law"] = 4
	host.send({"type": "talk", "by": "cruz", "verb": "ask", "card": "t_look"})
	await _wait()
	await _shot("ask_in_button")
	_named(host.screen, "Ask them in").pressed.emit()
	await _wait()
	await _shot("ask_in_face")
	_named(host.sheet, "Persuade").pressed.emit()
	await _wait()
	_check(host.sheet == null and not inv.coming.has("dutton") and inv.people["dutton"]["log"].back()["verb"] == "ask_in", "he says no, in the conversation")
	await _shot("ask_in_no")
	host.send({"type": "end_talk", "person": "dutton", "witness": false})
	host.send({"type": "finish_talks"})
	_clear(host)
	host.refresh()
	await _wait()
	_asked = true


## A radio call, a warrant at the door, an advance warrant, and an arrest that isn't the end.
func _the_rest() -> void:
	_main.start_case("")
	await _wait()
	var host: Control = _main._screen
	host.send_out(["cruz", "price"])
	host.send({"type": "roles", "roles": {"cruz": "canvass", "price": "search"}})
	host.send({"type": "release"})
	var inv = host.inv
	inv._gain(["dutton", "skip", "denny", "carol", "shop", "s_denny_van", "s_dutton_swap", "s_dutton_closet", "r_dutton_debt", "s_dutton_van", "s_dutton_alone", "s_dutton_drive"])
	for pin: Array in [["s_dutton_closet", "subject", "knowledge"], ["s_denny_van", "subject", "scene"], ["s_dutton_swap", "subject", "means"], ["r_dutton_debt", "subject", "motive"], ["s_dutton_van", "shop", "location"]]:
		inv.dispatch({"type": "board_subject", "board": 0, "subject": "dutton"})
		inv.dispatch({"type": "pin", "board": 0, "card": pin[0], "to": pin[1], "rel": pin[2]})
	host.send({"type": "go", "plan": {"cruz": "dutton"}})
	_clear(host)
	await _wait()
	_check(_named(host.screen, "Radio the District") != null, "the radio is on the interview screen")
	await _shot("talk_radio")
	_named(host.screen, "Radio the District").pressed.emit()
	await _wait()
	_named(host.sheet, "Records").pressed.emit()
	await _wait()
	await _shot("radio")
	host.sheet._send({"type": "records", "card": "dutton"})
	await _wait()
	_check(inv.radioed and host.has_note() and host.sheet == null, "the call is made, and answered")
	await _shot("radio_done")
	host.close_note()
	host.send({"type": "talk", "by": "cruz", "verb": "ask", "card": "t_look"})
	await _wait()
	var hold: Button = _named(host.screen, "Get a warrant")
	_check(hold != null, "he refuses, and the place can be held")
	await _shot("talk_refused")
	host.send({"type": "secure", "place": "shop"})
	await create_timer(0.3).timeout
	await _shot("secured_page")
	_clear(host)
	await _wait()
	await _shot("holding")
	await _press_on(host.screen, "Write the affidavit")
	await _press_on(host.sheet, "Type up")
	await _shot("affidavit_blank_list")
	await _press_on(host.sheet, "Add something")
	await _shot("affidavit_things")
	_named(host.sheet, "A van or truck with a broken lamp").pressed.emit()
	await _wait()
	await _shot("affidavit_choose")
	_named(host.sheet, "Something light, no headlights").pressed.emit()
	await _wait()
	_check(inv.draft["wants"].get("vehicle", "") == "s_denny_van", "the van is on the list")
	await _shot("affidavit_list")
	await _press_on(host.sheet, "Search the shop")
	await _press_on(host, "Take it to the judge")
	_clear(host)
	await _wait()
	_check(inv.phase == "briefing" and inv.site == "shop", "the judge signs, and they go in")
	await _shot("shop_roles")
	host.send({"type": "roles", "roles": {"cruz": "canvass", "price": "search"}})
	host.send({"type": "inventory", "area": "bay"})
	host.view["who"] = "price"
	host.view["area"] = "bay"
	host.refresh()
	await _wait()
	host.screen._pick("w_bag")
	await _wait()
	await _shot("not_on_the_warrant")
	host.send({"type": "mark", "item": "w_bag", "on": true})
	host.send({"type": "release"})
	_clear(host)
	host.view["open"] = ""
	host.refresh()
	await _wait()

	host.screen._open("arrest")
	await _wait()
	await _shot("arrest")
	_named(host.screen, "Go and get Cal Dutton").pressed.emit()
	await _wait()
	await _shot("arrest_ask")
	await _press_on(host, "Make the arrest")
	await create_timer(4.5).timeout
	await _shot("arrest_page")
	_clear(host)
	await _wait()
	_check(inv.arrest.get("strength", "") != "" and inv.blocks_left() == 2, "there's probable cause, and two half days left")
	host.view["open"] = ""
	host.refresh()
	await _wait()
	await _shot("desk_after")
	host.screen._open("bring")
	await _wait()
	await _shot("bring_after")
	host.view["open"] = ""
	host.send({"type": "wait"})
	host.send({"type": "wait"})
	_clear(host)
	host.view["open"] = ""
	host.refresh()
	await _wait()
	await _shot("desk_time_up")
	host.screen._end_shift()
	await _wait()
	await _press_on(host, "Send it")
	_clear(host)
	await _wait()
	_check(inv.phase == "over" and inv.ending["arrested"] == "dutton", "the file goes to the State Attorney")
	await _shot("end")
	host.to_court.emit(inv)
	await _wait()
	var court: Control = _main._screen
	court.refresh()
	await _wait()
	await _shot("review")
	_check(court.trial.stage == "charge", "which reviews it first")
	court.send({"type": "charge", "charge": "theft"})
	await _wait()
	await _shot("office")

	# And an arrest a judge won't hold anybody on.
	_main.start_case("")
	await _wait()
	host = _main._screen
	host.send_out(["cruz", "price"])
	host.send({"type": "roles", "roles": {"cruz": "canvass", "price": "search"}})
	host.send({"type": "release"})
	host.inv._gain(["dutton"])
	host.send({"type": "arrest", "person": "dutton", "how": "go"})
	_clear(host)
	await _wait()
	host.view["open"] = ""
	host.send({"type": "wait"})
	host.send({"type": "wait"})
	_check(host.inv.arrest.is_empty() and host.inv.phase == "desk", "the judge lets him go, and the case stays open")
	while not host._queue.is_empty() and not JSON.stringify(host._queue[0]).contains("First appearance"):
		host._queue.pop_front()
	host.refresh()
	await create_timer(4.5).timeout
	await _shot("first_appearance")
	_clear(host)
	await _wait()
	await _shot("let_go")
	_whole = true


func _named(under: Node, name_: String) -> Button:
	for node: Node in under.find_children("*", "Button", true, false):
		if (node as Button).accessibility_name == name_:
			return node
	return null


func _press_on(under: Node, text: String) -> void:
	var found: Array = under.find_children("*", "Button", true, false).filter(func(node: Node) -> bool: return (node as Button).text.to_lower().contains(text.to_lower()))
	_check(not found.is_empty(), "\"%s\" is there" % text)
	if not found.is_empty():
		found[-1].pressed.emit()
		await _wait()


## Past any comic pages.
func _clear(host: Control) -> void:
	host._queue = []
	host.close_note()
	host.refresh()


## Opens a sheet and presses the first button on it that reads this way.
func _press(host: Control, sheet: String, text: String, fresh := true, last := false) -> void:
	var hub: Control = host.screen
	if fresh:
		hub._open(sheet)
		await _wait()
	var found: Array = hub.find_children("*", "Button", true, false).filter(func(node: Node) -> bool: return (node as Button).text.to_lower().contains(text.to_lower()))
	_check(not found.is_empty(), "%s has \"%s\"" % [sheet, text])
	if not found.is_empty():
		found[-1 if last else 0].pressed.emit()
		await _wait()


func _inside(hub: Control, id: String) -> void:
	var stage := Rect2(Vector2.ZERO, Look.STAGE).grow(2)
	for button: Button in hub.find_children("*", "Button", true, false):
		var up: Node = button
		while up != null and up is not ScrollContainer:
			up = up.get_parent()
		if up == null and button.is_visible_in_tree() and not stage.encloses(button.get_global_rect()):
			_check(false, "a button is off the stage in %s: %s" % [id, button.text])


func _shot(name_: String) -> void:
	if _shots == "":
		return
	await create_timer(0.3).timeout
	root.get_texture().get_image().save_png("%s/%s.png" % [_shots, name_])


func _wait() -> void:
	for i in 4:
		await process_frame


func _check(good: bool, what: String) -> void:
	print("%s %s" % ["ok  " if good else "FAIL", what])
	_failed += 0 if good else 1
