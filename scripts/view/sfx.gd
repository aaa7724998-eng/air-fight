class_name Sfx
extends Node
## 全部音效都在啟動時用程式合成，不需要音檔。

const RATE := 22050

var _clips := {}
var _pool: Array[AudioStreamPlayer] = []
var _wind := AudioStreamPlayer.new()
var _next := 0
var _voice_left := 0.0


func _ready() -> void:
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	add_child(_wind)
	_clips.boom = _make(1.6, func(t: float, m: Array) -> float:
		m[0] += (randf_range(-1, 1) - m[0]) * (0.05 + 0.4 * exp(-t * 9.0))
		return m[0] * exp(-t * 3.0) * 2.6)
	_clips.launch = _make(1.1, func(t: float, m: Array) -> float:
		m[0] += (randf_range(-1, 1) - m[0]) * 0.35
		return m[0] * minf(t * 25.0, 1.0) * exp(-t * 3.2) * 1.2)
	_clips.gun = _make(0.09, func(t: float, m: Array) -> float:
		m[0] += (randf_range(-1, 1) - m[0]) * 0.5
		return (m[0] + sin(t * 700.0) * 0.5) * exp(-t * 45.0))
	_clips.alarm = _make(0.36, func(t: float, _m: Array) -> float:
		return signf(sin(t * TAU * 980.0)) * 0.22 * (1.0 if fmod(t, 0.12) < 0.07 else 0.0))
	_clips.order = _make(0.16, func(t: float, _m: Array) -> float:
		return sin(t * TAU * (740.0 if t < 0.07 else 1110.0)) * 0.35 * exp(-t * 8.0))
	_clips.click = _make(0.13, func(t: float, _m: Array) -> float:
		return randf_range(-1, 1) * 0.28 * exp(-t * 16.0))
	_clips.key = _make(0.11, func(t: float, m: Array) -> float:          # 按下發話鍵：短促的喀一聲加提示音
		m[0] += (randf_range(-1, 1) - m[0]) * 0.6
		return m[0] * 0.5 * exp(-t * 70.0) + (sin(t * TAU * 1250.0) * 0.16 if t > 0.03 and t < 0.085 else 0.0))
	_clips.unkey = _make(0.2, func(t: float, m: Array) -> float:         # 對方放開：一小段雜訊尾音
		m[0] += (randf_range(-1, 1) - m[0]) * 0.75
		return m[0] * 0.34 * (1.0 if t < 0.12 else exp(-(t - 0.12) * 60.0)))
	var wind := _make(3.0, func(_t: float, m: Array) -> float:
		m[0] += (randf_range(-1, 1) - m[0]) * 0.06
		return m[0] * 0.9)
	wind.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wind.loop_end = int(3.0 * RATE)
	_wind.stream = wind
	_wind.volume_db = -17.0
	_wind.play()


func _process(dt: float) -> void:
	if _voice_left > 0.0:
		_voice_left -= dt
		if _voice_left <= 0.0:
			play("unkey", -9.0)


func play(clip: String, db := 0.0, pitch := 1.0) -> void:
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = _clips[clip]
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


func play_at(clip: String, at: Vector3, cam: Vector3, db := 0.0) -> void:
	var d := at.distance_to(cam)
	if d < 4000.0:
		play(clip, db - 20.0 * log(1.0 + d / 260.0) / log(10.0), randf_range(0.9, 1.1))


## 無線電：開頭是按下發話鍵，講完是收訊結束的尾音，中間不出聲
func radio(duration: float) -> void:
	play("key", -7.0)
	_voice_left = duration


func _make(length: float, gen: Callable) -> AudioStreamWAV:
	var n := int(length * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var mem := [0.0]
	for i in n:
		data.encode_s16(i * 2, int(clampf(gen.call(float(i) / RATE, mem), -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	return w
