extends Node
## The game's music, and the stand-in radio that plays it. One player, kept for as long as the game runs.
## A track plays through, waits, and starts again.

const TRACKS := [{"name": "Dade '84 (Theme)", "stream": preload("res://audio/dade-84-theme.ogg")}]
const PAUSE := 3.0  # seconds between one time through and the next
const STEPS := 10

static var volume := 7
static var muted := false
static var _one: Node

var track := 0
var on := false
var _player := AudioStreamPlayer.new()
var _wait := Timer.new()


func _ready() -> void:
	_one = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_player)
	_wait.one_shot = true
	_wait.wait_time = PAUSE
	add_child(_wait)
	_player.finished.connect(func() -> void:
		if on:
			_wait.start())
	_wait.timeout.connect(func() -> void:
		if on:
			_player.play())
	_level()


func _exit_tree() -> void:
	if _one == self:
		_one = null


static func playing() -> bool:
	return _one != null and _one.on


static func track_name() -> String:
	return TRACKS[_one.track if _one != null else 0]["name"]


## Starts a track from its beginning.
static func play(which := 0) -> void:
	if _one == null:
		return
	_one.track = posmod(which, TRACKS.size())
	_one.on = true
	_one._wait.stop()
	_one._player.stream = TRACKS[_one.track]["stream"]
	_one._player.play()


static func stop() -> void:
	if _one == null:
		return
	_one.on = false
	_one._wait.stop()
	_one._player.stop()


static func next() -> void:
	play((_one.track if _one != null else 0) + 1)


static func set_volume(step: int, silent: bool) -> void:
	volume = clampi(step, 0, STEPS)
	muted = silent
	if _one != null:
		_one._level()


func _level() -> void:
	_player.volume_db = -80.0 if muted or volume == 0 else linear_to_db(float(volume) / STEPS)
