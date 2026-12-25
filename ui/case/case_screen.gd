extends "res://ui/look/talking.gd"
## What the scene and the interviews share: the partners at the top, and the clipboard at the bottom right.

const LIFTED := Vector2(924, 234)
const LOWERED := Vector2(924, 616)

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


## Both partners. The one the player is working with is teal, and a click on the other switches.
func _partners() -> void:
	var x := 284.0
	for by: String in inv.setup["detectives"]:
		if inv.phase == "talk" and not inv.talks.has(by):
			continue
		var words := Look.column([Look.label(host.title_of(by).to_upper(), 19 / Look.text_scale, Look.TITLE), Look.fitted(_doing(by), 11.5 / Look.text_scale, Vector2(180, 27))], 0)
		var card := Look.card(Look.row([Look.portrait(by, "calm", host.title_of(by), Vector2(38, 42)), words], 8), _switch.bind(by), Look.TEAL if by == view["who"] else Look.PAPER, 6)
		card.accessibility_name = "%s. %s" % [host.title_of(by), _doing(by)]
		add_child(Look.place(card, x, 14, 236, 62))
		x += 246


func _doing(by: String) -> String:
	if inv.phase == "scene" and inv.roles[by] == "search":
		var fresh: Array = inv.leads.keys().filter(func(item: String) -> bool: return item not in inv.looked and not view["leads"].has(item))
		if not fresh.is_empty() and by != view["who"]:
			return "Somewhere new to look: %s" % inv.data["items"][fresh.back()]["where"]
		return "Working the Scene"
	if by != view["who"] and inv.phase == "scene" and inv.looked.any(func(item: String) -> bool: return not view["finds"].has(item)):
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
		add_child(Look.place(Look.label(note, 11.5 / Look.text_scale), at.x + 140, at.y + 85))
	var lift := Look.button("", func() -> void:
		_lifted = not _lifted
		_build(), Look.TEAL)
	lift.add_child(Look.place(Look.symbol("down" if _lifted else "up", 20), 7, 5))
	lift.accessibility_name = "Put the clipboard down" if _lifted else "Pick the clipboard up"
	add_child(Look.place(lift, at.x + 274, at.y + 66, 36, 34))
