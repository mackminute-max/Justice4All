extends RefCounted
## Keeps the last two saves of a game. If the newer one is damaged, the older one opens instead.

var path: String


func _init(name_: String) -> void:
	path = "user://" + name_


func _slot(number: int) -> String:
	return "%s.%d.save" % [path, number]


func write(data: Dictionary) -> bool:
	var newest := _best()
	var text := JSON.stringify(data)
	# The older slot is replaced, so a write that fails never touches the save before it.
	var file := FileAccess.open(_slot(1 - int(newest.get("slot", 1))), FileAccess.WRITE)
	if file == null:
		push_warning("could not save")
		return false
	return file.store_string(JSON.stringify({"turn": int(newest.get("turn", 0)) + 1, "check": text.md5_text(), "data": text}))


## The newest save that is whole and that `opens` accepts, turned into a game. Null if there is none.
func read(opens: Callable) -> Variant:
	var saves := [_slot_data(0), _slot_data(1)].filter(func(save: Dictionary) -> bool: return not save.is_empty())
	saves.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["turn"] > b["turn"])
	for save: Dictionary in saves:
		var game: Variant = opens.call(JSON.parse_string(save["data"]))
		if game != null:
			return game
	return null


func exists() -> bool:
	return not _best().is_empty()


func clear() -> void:
	for number in 2:
		if FileAccess.file_exists(_slot(number)):
			DirAccess.remove_absolute(_slot(number))


func _best() -> Dictionary:
	var one := _slot_data(0)
	var other := _slot_data(1)
	return one if int(one.get("turn", 0)) > int(other.get("turn", 0)) else other


## Empty if the slot is missing or damaged.
func _slot_data(number: int) -> Dictionary:
	if not FileAccess.file_exists(_slot(number)):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(_slot(number))) != OK or json.data is not Dictionary:
		return {}
	var save: Dictionary = json.data
	if save.get("data") is not String or save.get("turn") is not float or save["data"].md5_text() != save.get("check", ""):
		return {}
	return {"slot": number, "turn": int(save["turn"]), "data": save["data"]}
