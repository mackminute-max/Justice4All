extends RefCounted
## The pieces the pause menu and the main menu share: the options, the radio and the list of saves.

const Look := preload("res://ui/look/look.gd")
const Music := preload("res://ui/look/music.gd")
const Options := preload("res://ui/look/options.gd")
const Slots := preload("res://src/io/slots.gd")


static func wide(words: String, action: Callable, fill: Color) -> Button:
	var button := Look.button(words, action, fill, 23 / Look.text_scale)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return button


static func _line(name_: String, side: Array) -> Control:
	var words := Look.title(name_, 22 / Look.text_scale)
	words.custom_minimum_size.x = 140
	return Look.row([words] + side, 8)


static func _pick(words: String, chosen: bool, action: Callable, spoken: String) -> Button:
	var pick := Look.button(words, action, Look.TEAL if chosen else Look.PAPER, 19 / Look.text_scale)
	pick.accessibility_name = spoken
	return pick


## Adds the rows of choices to a page. `size` gets a text size step, and `rebuild` draws the page again.
static func choices(page: VBoxContainer, size: Callable, rebuild: Callable) -> Array:
	var spots := []
	var sizes := []
	for i in Look.SIZES.size():
		var name_: String = ["Small", "Medium", "Large"][i]
		sizes.append(_pick(name_, Look.SIZES[i] == Look.text_scale, size.bind(i), "%s text" % name_))
	page.add_child(_line("Text size", sizes))
	spots.append_array(sizes)
	var full := []
	for on: bool in [false, true]:
		full.append(_pick("On" if on else "Off", Options.is_full() == on, Options.full_screen.bind(on), "Full screen %s" % ("on" if on else "off")))
	page.add_child(_line("Full screen", full))
	spots.append_array(full)
	# The window changes a moment after it's asked to, and F11 or the browser can change it at any time.
	var shown := Options.is_full()
	var watch := Timer.new()
	watch.wait_time = 0.2
	watch.autostart = true
	watch.timeout.connect(func() -> void:
		if Options.is_full() != shown:
			rebuild.call())
	page.add_child(watch)
	var turn := func(step: int, silent: bool) -> void:
		Options.music(step, silent)
		rebuild.call()
	var volume := [_pick("-", false, turn.bind(Music.volume - 1, false), "Music quieter"),
		Look.label("%d of %d" % [Music.volume, Music.STEPS], 15 / Look.text_scale),
		_pick("+", false, turn.bind(Music.volume + 1, false), "Music louder"),
		_pick("Mute", Music.muted, turn.bind(Music.volume, not Music.muted), "Mute the music")]
	volume[1].custom_minimum_size.x = 66
	page.add_child(_line("Music", volume))
	spots.append_array([volume[0], volume[2], volume[3]])
	return spots


## A stand-in for a radio, until there's more to tune in.
static func radio(page: VBoxContainer, rebuild: Callable) -> Array:
	var power := _pick("Stop" if Music.playing() else "Play", Music.playing(), func() -> void:
		if Music.playing():
			Music.stop()
		else:
			Music.play()
		rebuild.call(), "Radio")
	var next := _pick("Next", false, func() -> void:
		Music.next()
		rebuild.call(), "Next station")
	next.disabled = Music.TRACKS.size() < 2
	var dial := Look.box(Look.label(Music.track_name() if Music.playing() else "Radio off", 14 / Look.text_scale), Look.GOLD, 8, 0, 3)
	dial.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(_line("Radio", [power, next, dial]))
	return [power]


## One row for each save. `save` is left out where there's nothing to save.
static func slots(page: VBoxContainer, load_: Callable, save := Callable()) -> Array:
	var spots := []
	for number in Slots.COUNT:
		var saved := Slots.read(number)
		var words := Look.wrapped("%d. %s" % [number + 1, "Empty" if saved.is_empty() else "%s\nSaved %s" % [saved["label"], saved["stamp"]]], 14 / Look.text_scale)
		words.custom_minimum_size.x = 250
		var side := [words]
		if save.is_valid():
			var keep := _pick("Save", false, save.bind(number), "Save to slot %d" % (number + 1))
			side.append(keep)
			spots.append(keep)
		var open := _pick("Load", false, load_.bind(number), "Load slot %d" % (number + 1))
		open.disabled = saved.is_empty()
		side.append(open)
		if not saved.is_empty():
			spots.append(open)
		page.add_child(Look.row(side, 8))
	return spots


## A sheet of paper in the middle of the stage, over a darkened page.
static func over(on: Control, page: VBoxContainer, width := 500.0) -> void:
	var dark := ColorRect.new()
	dark.color = Color(Look.INK, 0.7)
	dark.size = Look.STAGE
	on.add_child(dark)
	var paper := Look.box(page, Look.PAPER, 22, 8)
	paper.custom_minimum_size.x = width
	on.add_child(paper)
	paper.reset_size()
	paper.position = ((Look.STAGE - paper.size) / 2).floor()
