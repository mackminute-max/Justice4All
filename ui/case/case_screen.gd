extends "res://ui/look/talking.gd"
## What the scene and the interviews share: the partners at the top right, and the clipboard at the bottom right.

const LIFTED := Vector2(924, 234)
const LOWERED := Vector2(924, 548)

var inv: RefCounted
var view: Dictionary
var _lifted := false


func _init(on: Control) -> void:
	super(on)
	inv = host.inv
	view = host.view


func _clear() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_focus = null


## Both partners, beside the paper buttons. The one the player is working with is larger, and a click on the other switches.
## `right` is how far the buttons reach from the right edge.
func _partners(right: float) -> void:
	var x := Look.STAGE.x - right - 5
	var here: Array = inv.setup["detectives"].filter(func(by: String) -> bool: return inv.phase != "talk" or inv.talks.has(by))
	here.reverse()
	for by: String in here:
		var area := Vector2(64, 70) if by == view["who"] else Vector2(46, 50)
		var face := Look.picture(Look.texture("res://art/people/%s_calm.png" % by), host.title_of(by), area - Vector2(12, 12), Rect2(0.2, 0, 0.6, 0.8))
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var card := Look.button("", _switch.bind(by), Look.PAPER)
		card.add_child(Look.place(face, 6, 6))
		card.accessibility_name = "%s. %s" % [host.title_of(by), _doing(by)]
		card.tooltip_text = host.title_of(by)
		x -= area.x
		add_child(Look.place(card, x, 10, area.x, area.y))
		if _has_news(by):
			var star := Look.box(Look.symbol("star", 14), Look.GOLD, 3, 0, 2)
			star.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(Look.place(star, x - 9, 8))
		x -= 13


## One mark for each person there's time to talk to at this place in this half shift, emptied as they're used.
func _interview_marks(y := 138.0) -> void:
	var most := int(inv.rules["scene"]["interviews"])
	var left: int = clampi(inv.interviews_left(), 0, most)
	var row := Look.row([], 8)
	for i in most:
		var on := i < left
		var mark := Look.box(Look.symbol("talk", 24, Look.INK if on else Color("B5B0A6")), Look.TEAL if on else Look.PAPER, 6, 0, 2)
		mark.tooltip_text = Look.tip(("Time for an interview." if on else "An interview already used.") + " %d of %d left here this half shift." % [left, most])
		row.add_child(mark)
	var paper := Look.box(row, Look.PAPER, 9, 4)
	paper.tooltip_text = Look.tip("Interviews left here this half shift: %d of %d" % [left, most])
	paper.accessibility_name = paper.tooltip_text
	add_child(Look.place(paper, 16, y))


## The radio in the car, beside the paper buttons, until the call has been made. Gives back how far the buttons reach now.
func _radio(right: float) -> float:
	if not inv.on_trip() or inv.radioed:
		return right
	var set_ := Look.button("", func() -> void: host.open_sheet(host.RadioSheet.new(host)), Look.PAPER)
	set_.add_child(Look.place(Look.symbol("radio", 28), 10, 10))
	set_.accessibility_name = "Radio the District"
	set_.tooltip_text = "Radio the District"
	add_child(Look.place(set_, Look.STAGE.x - right - 48, 15, 48, 49))
	return right + 57


## The search has turned up something this one hasn't asked anybody about.
func _has_news(by: String) -> bool:
	return by != view["who"] and inv.phase == "scene" and inv.roles.get(by, "") != "search" and inv.looked.any(func(item: String) -> bool: return not view["finds"].has(item))


## Said aloud by a screen reader, now that the portraits have no words.
func _doing(by: String) -> String:
	if inv.phase == "scene" and inv.roles[by] == "search":
		return "Working the Scene"
	if _has_news(by):
		return "Something new to ask about"
	var person: String = inv.talks.get(by, "")
	if person == "":
		return "Canvassing Witnesses"
	return "%s %s" % ["Asking" if by == view["who"] else "With", host.title_of(person)]


func _switch(by: String) -> void:
	view["who"] = by
	host.refresh()


## The button for a detective's one ability, or nothing if it can't be used now.
func _ability(by: String, person: String) -> Button:
	if inv.ability_problem(by, person) != "":
		return null
	var info: Dictionary = inv.rules["abilities"][inv.detective(by)["ability"]]
	var button := Look.button(info["name"], func() -> void:
		host.note(info["name"], info["text"], [{"text": "Use it", "call": func() -> void:
			if inv.dispatch({"type": "ability", "by": by}) != "":
				host.note(host.first_name(by), "%s doesn't see anything out of place right now." % host.first_name(by) if info["at"] == "scene" else "%s has nothing to go on yet." % host.first_name(by))
				return
			host.save()
			_build()}]), Look.PAPER, 16 / Look.text_scale)
	button.tooltip_text = Look.tip(info["text"])
	return button


func _build() -> void:
	pass


## The clipboard slides up from the corner and back down. At the scene it sits at the bottom left, and lowered it is
## smaller there, so it covers nothing in the room that matters.
func _clipboard(title: String, list: Control, note := "", left := false) -> void:
	var wide := 340.0 if _lifted or not left else 240.0
	var k := wide / 340.0
	var at := LIFTED if _lifted else LOWERED
	if left:
		at = Vector2(16, 262.0 if _lifted else 594.0)
	add_child(Look.place(Look.clipboard(title, list if _lifted else Control.new(), Vector2(wide, 486 * k), 312 if left else 372), at.x, at.y))
	if not _lifted and note != "":
		add_child(Look.place(Look.label(note, 11.5 / Look.text_scale), at.x + 38 * k, at.y + 142 * k + (8 if left else 0)))
	var lift := Look.button("", func() -> void:
		_lifted = not _lifted
		_build(), Look.TEAL)
	lift.add_child(Look.place(Look.symbol("down" if _lifted else "up", 20), 7, 5))
	lift.accessibility_name = "Put the clipboard down" if _lifted else "Pick the clipboard up"
	add_child(Look.place(lift, at.x + 278 * k, at.y + 104 * k - (4 if wide < 340 else 0), 36, 34))
