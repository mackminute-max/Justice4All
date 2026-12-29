extends RefCounted
## The saves the player makes by hand, apart from the one the game keeps by itself. Each holds a whole game, in the investigation or in court.

const SafeSave := preload("res://src/io/safe_save.gd")

const COUNT := 3
## The saves the game keeps by itself, by the part of the game they belong to.
const AUTO := {"case": "starlite", "court": "court_test"}


static func _slot(number: int) -> SafeSave:
	return SafeSave.new("slot_%d" % number)


## {kind, data, label, stamp}, or empty.
static func read(number: int) -> Dictionary:
	var found: Variant = _slot(number).read(func(saved: Variant) -> Variant:
		return saved if saved is Dictionary and saved.has("kind") and saved.has("data") and saved["kind"] in AUTO else null)
	return found if found != null else {}


static func write(number: int, kind: String, data: Dictionary, label: String) -> bool:
	var now := Time.get_datetime_dict_from_system()
	return _slot(number).write({"kind": kind, "data": data, "label": label,
		"stamp": "%d/%d %d:%02d" % [now["month"], now["day"], now["hour"], now["minute"]]})


## Puts a save where the game picks up from, and says which part of the game to open. Empty if it couldn't.
static func restore(number: int) -> String:
	var saved := read(number)
	if saved.is_empty():
		return ""
	var kind: String = saved["kind"]
	if not SafeSave.new(AUTO[kind]).write(saved["data"]):
		return ""
	# There's only ever one game going.
	for other: String in AUTO:
		if other != kind:
			SafeSave.new(AUTO[other]).clear()
	return kind


static func any() -> bool:
	for number in COUNT:
		if not read(number).is_empty():
			return true
	return false


static func delete_all() -> void:
	for number in COUNT:
		_slot(number).clear()
	for kind: String in AUTO:
		SafeSave.new(AUTO[kind]).clear()
