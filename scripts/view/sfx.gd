class_name Sfx
extends Node
## 全部音效都在啟動時用程式合成，不需要音檔。

const RATE := 22050
const VOICES := {"tower": 120.0, "vet": 95.0, "rookie": 185.0, "ace": 135.0, "care": 205.0}

var _clips := {}
var _pool: Array[AudioStreamPlayer] = []
var _voice := AudioStreamPlayer.new()
var _wind := AudioStreamPlayer.new()
var _next := 0
var _voice_left := 0.0


func _ready() -> void:
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	add_child(_voice)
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
	for who: String in VOICES:
		_clips["v_" + who] = _make_voice(VOICES[who])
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
			_voice.stop()
			play("click", -8.0)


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


## 聽不清楚的無線電人聲：每位飛行員音高不同
func speak(persona: String, duration: float) -> void:
	play("click", -5.0)
	_voice.stream = _clips["v_" + persona]
	_voice.volume_db = -13.0
	_voice.pitch_scale = randf_range(0.96, 1.04)
	_voice.play(randf() * 1.2)
	_voice_left = duration * 0.72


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


func _make_voice(f0: float) -> AudioStreamWAV:
	var formants: Array[float] = [420.0, 700.0, 550.0, 860.0, 480.0]
	var st := {"ph": 0.0, "a": 0.0, "b": 0.0, "syl": 0, "next": 0.0, "start": 0.0, "pitch": f0, "fm": 500.0}
	var w := _make(4.2, func(t: float, _m: Array) -> float:
		if t >= st.next:
			st.start = t
			st.next = t + randf_range(0.11, 0.24)
			st.pitch = f0 * randf_range(0.88, 1.18)
			st.fm = formants[randi() % 5]
		var k: float = (t - st.start) / (st.next - st.start)
		st.ph = fmod(st.ph + st.pitch / RATE, 1.0)
		var src: float = (st.ph * 2.0 - 1.0) * sin(PI * k) + randf_range(-0.12, 0.12)
		# 共振濾波器，再限制成無線電頻寬
		var g: float = 2.0 * sin(PI * st.fm / RATE)
		st.a += g * st.b
		st.b += g * (src - st.a - 0.25 * st.b)
		return clampf(st.b * 1.4, -0.6, 0.6) + randf_range(-0.03, 0.03))
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = int(4.2 * RATE)
	return w
