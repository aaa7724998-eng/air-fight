class_name Music
extends Node
## 背景音樂：地圖、空戰、強敵三首，依戰況交叉淡入淡出。曲子由 tools/make_music.py 合成。

const SETTINGS := "user://settings.cfg"
const LEVEL := {"map": -11.0, "battle": -13.0, "peril": -12.0}

static var enabled := true
var _players := {}
var _now := ""


func _ready() -> void:
	var c := ConfigFile.new()
	if c.load(SETTINGS) == OK:
		enabled = c.get_value("audio", "music", true)
	for k: String in LEVEL:
		var p := AudioStreamPlayer.new()
		var s: AudioStreamOggVorbis = load("res://assets/music/%s.ogg" % k)
		s.loop = true
		p.stream = s
		p.volume_db = -60.0
		add_child(p)
		_players[k] = p


func want(track: String) -> void:
	if track == _now:
		return
	_now = track
	if enabled:
		_players[track].play()


func toggle() -> void:
	enabled = not enabled
	var c := ConfigFile.new()
	c.load(SETTINGS)
	c.set_value("audio", "music", enabled)
	c.save(SETTINGS)
	if enabled and _now != "":
		_players[_now].play()


func _process(dt: float) -> void:
	for k: String in _players:
		var p: AudioStreamPlayer = _players[k]
		if not p.playing:
			continue
		var on := k == _now and enabled
		p.volume_db = move_toward(p.volume_db, LEVEL[k] if on else -60.0, dt * (45.0 if on else 24.0))
		if not on and p.volume_db <= -59.0:
			p.stop()
