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
	return Look.button(info["name"], func() -> void:
		host.note(info["name"], info["text"], [{"text": "Use it", "call": func() -> void:
			if inv.dispatch({"type": "ability", "by": by}) != "":
				host.note(host.first_name(by), "%s doesn't see anything out of place right now." % host.first_name(by) if info["at"] == "scene" else "%s has nothing to go on yet." % host.first_name(by))
				return
			host.save()
			_build()}]), Look.PAPER, 16 / Look.text_scale)


func _build() -> void:
	pass


## The clipboard slides up from the corner and back down.
func _clipboard(title: String, list: Control, note := "") -> void:
	var at := LIFTED if _lifted else LOWERED
	add_child(Look.place(Look.clipboard(title, list if _lifted else Control.new(), Vector2(340, 486), 372), at.x, at.y))
	if not _lifted and note != "":
		add_child(Look.place(Look.label(note, 11.5 / Look.text_scale), at.x + 38, at.y + 142))
	var lift := Look.button("", func() -> void:
		_lifted = not _lifted
		_build(), Look.TEAL)
	lift.add_child(Look.place(Look.symbol("down" if _lifted else "up", 20), 7, 5))
	lift.accessibility_name = "Put the clipboard down" if _lifted else "Pick the clipboard up"
	add_child(Look.place(lift, at.x + 278, at.y + 104, 36, 34))
