extends RefCounted
## The player's choices about the game itself: the text size, the full screen, the music and the tutorials. They're kept between games, apart from any case.

const Look := preload("res://ui/look/look.gd")
const Music := preload("res://ui/look/music.gd")

const PATH := "user://options.cfg"


static func restore() -> void:
	var file := ConfigFile.new()
	if file.load(PATH) == OK:
		Look.text_scale = Look.SIZES[clampi(int(file.get_value("look", "text", 0)), 0, Look.SIZES.size() - 1)]
		Music.set_volume(int(file.get_value("music", "volume", Music.volume)), bool(file.get_value("music", "muted", false)))


static func text_size(step: int) -> void:
	Look.text_scale = Look.SIZES[step]
	keep("look", {"text": step})


static func music(volume: int, muted: bool) -> void:
	Music.set_volume(volume, muted)
	keep("music", {"volume": Music.volume, "muted": Music.muted})


static func keep(section: String, values: Dictionary) -> void:
	var file := ConfigFile.new()
	file.load(PATH)
	for key: String in values:
		file.set_value(section, key, values[key])
	file.save(PATH)


static func read(section: String, key: String, otherwise: Variant) -> Variant:
	var file := ConfigFile.new()
	return file.get_value(section, key, otherwise) if file.load(PATH) == OK else otherwise


static func is_full() -> bool:
	return DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]


static func full_screen(on: bool) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)
	if on and OS.has_feature("web"):
		# A browser takes Esc to leave the full screen. The game wants it for this menu, where the browser allows that.
		JavaScriptBridge.eval("navigator.keyboard && navigator.keyboard.lock && navigator.keyboard.lock(['Escape']).catch(function () {})")
