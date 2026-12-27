extends RefCounted
## The player's choices about the game itself: the text size and the full screen. They're kept between games, apart from any case.

const Look := preload("res://ui/look/look.gd")

const PATH := "user://options.cfg"


static func restore() -> void:
	var file := ConfigFile.new()
	if file.load(PATH) == OK:
		Look.text_scale = Look.SIZES[clampi(int(file.get_value("look", "text", 0)), 0, Look.SIZES.size() - 1)]


static func text_size(step: int) -> void:
	Look.text_scale = Look.SIZES[step]
	var file := ConfigFile.new()
	file.set_value("look", "text", step)
	file.save(PATH)


static func is_full() -> bool:
	return DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]


static func full_screen(on: bool) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)
	if on and OS.has_feature("web"):
		# A browser takes Esc to leave the full screen. The game wants it for this menu, where the browser allows that.
		JavaScriptBridge.eval("navigator.keyboard && navigator.keyboard.lock && navigator.keyboard.lock(['Escape']).catch(function () {})")
