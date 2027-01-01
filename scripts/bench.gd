extends Node3D
## 跑分測試，獨立的 App（匯出設定 Bench，功能標籤 bench）。自動跑固定的戰場，量出手機的負擔在哪裡。
## 分數：1000 = 每個畫面剛好在 1/60 秒內算完；取圖形與運算中較慢的一方。戰場固定，分數可以前後版本比較。

const GAME := "0.17.1"            ## 測的是哪一版遊戲，改版後一起改，分數才好對照
const STEP := 1.0 / 60.0
const HITCH := 28.0            ## 一格超過幾毫秒算卡頓
const WARM := 2.5              ## 每關開頭不計分的秒數（載入、編譯著色器）
const BATTLE := 12.0
const PROBE := 3.0             ## 逐項關閉效果時，每項量幾秒
const SOAK := 300.0            ## 耐久測試的秒數
const GOOD := Color("6fe08a")
const WARN := Color("ffd34f")
const BAD := Color("ff6b5a")

## 名稱、省份、我方各隊任務（牽制 1、打地面 2、護航 3、留守 0）、敵方小隊數、任務種類
const FIGHTS := [
	["外海空戰", 11, [1, 0, 0, 0], 2, Theater.Kind.FLEET],
	["大空戰", 22, [1, 2, 3, 1], 4, Theater.Kind.AIRFIELD],
	["平原推進", 2, [1, 2, 0, 2], 2, Theater.Kind.PUSH],
	["襲擊港口", 1, [1, 2, 0, 2], 2, Theater.Kind.PORT],
	["夜間雷雨", 17, [1, 2, 0, 2], 2, Theater.Kind.AIRFIELD],      # 不計入總分，才能和舊版比較
]
## 靜止畫面上逐項關閉，和全開比較。量的時候放大解析度，把圖形晶片逼到最高時脈；負擔太輕它會自己降速，數字就不準
const LOAD := 1.7
const PROBES := ["全開", "解析度減半", "關閉雲", "關閉光暈", "關閉反鋸齒", "關閉海面", "關閉介面"]

var sim: BattleSim
var view: BattleView
var hud: Hud
var world: World
var weather: Weather
var sfx := Sfx.new()
var results: Array[Dictionary] = []
var probes: Array[float] = []       ## 每項的耗時（毫秒）
var soak: Array[float] = []         ## 每 30 秒的平均幀率
var quick := false                  ## 測試用：縮短每關時間
var _ui := CanvasLayer.new()
var _panel: Control
var _tip: Label
var _land := -99
var _acc := 0.0
var _live := false                  ## 戰鬥推進中
var _sim_us := 0
var _frames: PackedFloat32Array = []
var _gpu: PackedFloat32Array = []
var _cpu: PackedFloat32Array = []
var _measuring := false
var _last := 0
var _heard: Array[String] = []      ## 這一格發生的事件，用來對照卡頓
var _hitches: Array[Dictionary] = []
var _run := 0                       ## 按停止就加一，讓舊的流程自己結束


func _ready() -> void:
	get_tree().quit_on_go_back = false
	DisplayServer.screen_set_keep_on(true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	AudioServer.set_bus_mute(0, true)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	add_child(sfx)
	add_child(_ui)
	_tip = _label(_ui, "", 26, Color.WHITE)
	_tip.position = Vector2(480, 150)
	_tip.size = Vector2(600, 90)
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_load(FIGHTS[0])
	_home()


func _exit_tree() -> void:
	if sim:
		sim.dispose()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _live or _measuring:
			_stop()
		else:
			get_tree().quit()


# ---------------------------------------------------------------- 場景

func _load(d: Array) -> void:
	var m := Mission.new()
	m.place = d[1]
	m.kind = d[4]
	m.climate = Campaign.info(d[1]).climate
	m.base_name = Campaign.info(d[1]).name
	m.cap = d[3]
	m.reserve = 0
	m.awacs = 1
	if _land != m.place:
		_land = m.place
		Terrain.prepare(m.place)
		if world:
			world.free()
		Terrain.make_clouds(m.place, "storm" if d[0] == "夜間雷雨" else "clear")
		if weather:
			weather.free()
		world = World.new(m.climate)
		add_child(world)
		weather = Weather.new(world)
		add_child(weather)
		if d[0] == "夜間雷雨":
			weather.set_weather("storm", 1.0, true)
			weather.set_night(1.0, true)
	if view:
		view.free()
		hud.free()
		sim.dispose()
	seed(7)
	sim = BattleSim.new(7, m, d[2])
	view = BattleView.new()
	add_child(view)
	view.setup(sim, sfx)
	view.night = 1.0 if d[0] == "夜間雷雨" else 0.0
	hud = Hud.new()
	_ui.add_child(hud)
	_ui.move_child(hud, 0)
	hud.setup(sim, view)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_acc = 0.0


func _process(real: float) -> void:
	real = minf(real, 0.1)
	var now := Time.get_ticks_usec()
	if _measuring and _last > 0:
		var rid := get_viewport().get_viewport_rid()
		var ms := (now - _last) / 1000.0
		_frames.append(ms)
		if ms > HITCH and _live:
			_hitches.append({"at": sim.time, "ms": ms, "cpu": _sim_us / 1000.0, "what": "、".join(_heard) if not _heard.is_empty() else "無事件"})
		_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		_cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu() + _sim_us / 1000.0)
	_last = now
	if not _live:
		return
	_heard.clear()
	if sim.result == BattleSim.Result.ONGOING:
		_acc += real
		while _acc >= STEP and sim.result == BattleSim.Result.ONGOING:
			_acc -= STEP
			sim.step(STEP)
			for e in sim.drain():
				if e.type not in _heard:
					_heard.append(e.type)
				view.handle(e)
				hud.handle(e)
	var a := clampf(_acc / STEP, 0.0, 1.0)
	view.render(real, real, a)
	hud.tick(real, a)
	_sim_us = Time.get_ticks_usec() - now


# ---------------------------------------------------------------- 流程

func _begin() -> void:
	_run += 1
	var run := _run
	_close()
	results.clear()
	probes.clear()
	_tip.text = "預熱"      # 先跑一段不計分，免得第一關吃虧
	_load(FIGHTS[1])
	_live = true
	await _wait(8.0)
	if run != _run:
		return
	for i in FIGHTS.size():
		var d: Array = FIGHTS[i]
		_tip.text = "%d / %d　%s" % [i + 1, FIGHTS.size() + 1, d[0]]
		_load(d)
		_live = true
		await _wait(WARM)
		if run != _run:
			return
		_open_meter()
		await _wait(BATTLE)
		if run != _run:
			return
		results.append(_close_meter(d[0]))
	await _probe(run)
	if run == _run:
		_live = false
		_tip.text = ""
		_report()


## 停在同一個畫面，一項一項關掉，看各佔多少時間
func _probe(run: int) -> void:
	_load(FIGHTS[2])
	_live = true
	await _wait(WARM * 2.0)
	_live = false
	_sim_us = 0
	var env: Environment = world.find_children("*", "WorldEnvironment", true, false)[0].environment
	var clouds: Node3D = world.find_children("*", "MultiMeshInstance3D", true, false)[0]
	var msaa := get_viewport().msaa_3d
	for i in PROBES.size():
		if run != _run:
			break
		_tip.text = "%d / %d　逐項檢查：%s" % [FIGHTS.size() + 1, FIGHTS.size() + 1, PROBES[i]]
		get_viewport().scaling_3d_scale = LOAD * 0.707 if i == 1 else LOAD
		clouds.visible = i != 2
		env.glow_enabled = i != 3
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED if i == 4 else msaa
		world.ocean.visible = i != 5
		hud.visible = i != 6
		await _wait(0.8)
		_open_meter()
		await _wait(PROBE)
		if run == _run:
			var r := _close_meter(PROBES[i])
			probes.append(r.gpu if r.gpu > 0.0 else r.ms)
	if run == _run:      # 全開再量一次取平均，抵消剛載入和發熱的偏差
		get_viewport().scaling_3d_scale = LOAD
		hud.show()
		await _wait(0.8)
		_open_meter()
		await _wait(PROBE)
		if run == _run:
			var r := _close_meter(PROBES[0])
			probes[0] = (probes[0] + (r.gpu if r.gpu > 0.0 else r.ms)) * 0.5
	get_viewport().scaling_3d_scale = 1.0
	get_viewport().msaa_3d = msaa


## 同一個重戰場連跑五分鐘，看會不會因為發熱而變慢
func _begin_soak() -> void:
	_run += 1
	var run := _run
	_close()
	soak.clear()
	var piece := 1.0 if quick else 30.0
	for i in int(SOAK / 30.0):
		if i % 2 == 0:
			_load(FIGHTS[2 + (i / 2) % 2])
			_live = true
		_open_meter()
		for k in 10:
			_tip.text = "耐久測試　剩 %d 秒" % int((SOAK / 30.0 - i) * 30.0 - k * 3.0)
			await get_tree().create_timer(piece / 10.0).timeout
			if run != _run:
				return
		soak.append(_close_meter("").fps)
	_live = false
	_tip.text = ""
	_report()


func _stop() -> void:
	_run += 1
	_live = false
	_measuring = false
	get_viewport().scaling_3d_scale = 1.0
	_tip.text = ""
	_home()


func _wait(secs: float) -> void:
	await get_tree().create_timer(0.25 if quick else secs).timeout


func _open_meter() -> void:
	_frames.clear()
	_gpu.clear()
	_cpu.clear()
	_hitches.clear()
	_last = 0
	_measuring = true


func _close_meter(title: String) -> Dictionary:
	_measuring = false
	if _frames.is_empty():
		return {"name": title, "fps": 0.0, "low": 0.0, "ms": 0.0, "gpu": 0.0, "cpu": 0.0, "score": 0.0, "hitches": []}
	var ms := _mean(_frames)
	var sorted := _frames.duplicate()
	sorted.sort()
	var worst := sorted.slice(sorted.size() - maxi(1, sorted.size() / 100))
	var gpu := _mean(_gpu)
	var cpu := _mean(_cpu)
	var cost := maxf(gpu, cpu) if gpu > 0.05 else ms      # 有些手機量不到圖形耗時，就用實際間隔
	return {"name": title, "fps": 1000.0 / ms, "low": 1000.0 / _mean(worst), "ms": ms, "gpu": gpu if gpu > 0.05 else 0.0, "cpu": cpu, "score": 1000.0 * (1000.0 / 60.0) / maxf(cost, 0.1), "hitches": _hitches.duplicate()}


static func _mean(list: PackedFloat32Array) -> float:
	var s := 0.0
	for v in list:
		s += v
	return s / maxi(1, list.size())


## 幾何平均，避免單一輕鬆的關卡把總分拉高
func total() -> int:
	var s := 0.0
	for r in results.slice(0, 4):
		s += log(maxf(r.score, 1.0))
	return int(round(exp(s / maxi(1, mini(4, results.size())))))


# ---------------------------------------------------------------- 介面

func _home() -> void:
	var v := _open("空戰指揮官　跑分")
	_label(v, "自動跑五個戰場，再逐項檢查畫面效果，約兩分鐘。", 24, Color.WHITE)
	_label(v, "測試前請關掉省電模式，中途不要切到別的 App。按返回鍵可以停止。", 21, Color(1, 1, 1, 0.7))
	_row(v, [["開始跑分", _begin], ["耐久測試 5 分鐘", _begin_soak]])


func _report() -> void:
	hud.hide()
	var v := _open("跑分結果" if not results.is_empty() else "耐久測試結果")
	if not results.is_empty():
		var t := total()
		_label(v, "%d 分" % t, 58, GOOD if t >= 1000 else (WARN if t >= 600 else BAD))
		_label(v, _verdict(), 22, Color.WHITE)
		var g := GridContainer.new()
		g.columns = 7
		g.add_theme_constant_override("h_separation", 34)
		g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(g)
		for h: String in ["戰場", "平均幀", "最低 1%", "卡頓", "圖形 ms", "運算 ms", "分數"]:
			_label(g, h, 19, Color(1, 1, 1, 0.6))
		for r in results:
			_label(g, r.name, 21, Color.WHITE)
			_label(g, "%.0f" % r.fps, 21, _shade(r.fps))
			_label(g, "%.0f" % r.low, 21, _shade(r.low))
			_label(g, "%d 次" % r.hitches.size(), 21, GOOD if r.hitches.is_empty() else (WARN if r.hitches.size() < 4 else BAD))
			_label(g, "%.1f" % r.gpu if r.gpu > 0.0 else "無", 21, Color.WHITE)
			_label(g, "%.1f" % r.cpu, 21, Color.WHITE)
			_label(g, "%d" % r.score, 21, Color.WHITE)
		if probes.size() == PROBES.size():
			_label(v, "　".join(_savings()), 19, Color(1, 1, 1, 0.8)).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not soak.is_empty():
		_label(v, "耐久：開頭 %.0f 幀，結尾 %.0f 幀，最低 %.0f 幀" % [soak[0], soak[-1], soak.min()], 22, _shade(soak.min()))
	_label(v, _device(), 17, Color(1, 1, 1, 0.55))
	var copy := func() -> void:
		DisplayServer.clipboard_set(text())
		_tip.text = "已複製"
		await get_tree().create_timer(1.5).timeout
		if not _live:
			_tip.text = ""
	_row(v, [["複製結果", copy], ["再跑一次", _begin], ["耐久測試 5 分鐘", _begin_soak]])


func _shade(fps: float) -> Color:
	return GOOD if fps >= 55.0 else (WARN if fps >= 30.0 else BAD)


func _verdict() -> String:
	var gpu := 0.0
	var cpu := 0.0
	var low := 999.0
	for r in results:
		gpu += r.gpu / results.size()
		cpu += r.cpu / results.size()
		low = minf(low, r.low)
	var feel := "全程順暢" if low >= 50.0 else ("大致順暢，偶爾掉幀" if low >= 30.0 else "會明顯卡頓")
	if gpu <= 0.0:
		return feel + "。這台手機量不到圖形耗時，分數用實際幀率計算"
	return feel + ("，負擔主要在畫面" if gpu > cpu * 1.2 else ("，負擔主要在運算" if cpu > gpu * 1.2 else "，畫面和運算差不多重"))


func _savings() -> Array:
	var out := ["加壓靜止畫面 %.1f ms" % probes[0]]
	for i in range(1, probes.size()):
		out.append("%s 省 %.1f" % [PROBES[i], probes[0] - probes[i]])
	return out


func _device() -> String:
	var px := DisplayServer.window_get_size()
	return "%s　%s　%d×%d　%.0f Hz　版本 %s" % [OS.get_model_name(), RenderingServer.get_video_adapter_name(), px.x, px.y,
		DisplayServer.screen_get_refresh_rate(), GAME]


## 可以貼給開發者的純文字結果
func text() -> String:
	var out := ["空戰指揮官 跑分　%d 分" % total() if not results.is_empty() else "空戰指揮官 耐久測試", _device()]
	for r in results:
		out.append("%s：平均 %.1f 幀，最低 1%% %.1f 幀，卡頓 %d 次，圖形 %.2f ms，運算 %.2f ms，%d 分" % [r.name, r.fps, r.low, r.hitches.size(), r.gpu, r.cpu, r.score])
		for h in r.hitches.slice(0, 8):
			out.append("　第 %.1f 秒 %.0f ms，腳本 %.1f ms，%s" % [h.at, h.ms, h.cpu, h.what])
	if probes.size() == PROBES.size():
		out.append("、".join(_savings()))
	if not soak.is_empty():
		out.append("耐久每 30 秒幀率：" + "、".join(soak.map(func(x: float) -> String: return "%.0f" % x)))
	return "\n".join(out)


func _open(title: String) -> VBoxContainer:
	_close()
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.05, 0.09, 0.86)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(shade)
	_ui.move_child(_tip, -1)
	_panel = shade
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(centre)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 1180
	v.add_theme_constant_override("separation", 12)
	centre.add_child(v)
	_label(v, title, 36, Color.WHITE)
	return v


func _close() -> void:
	if _panel:
		_panel.queue_free()
		_panel = null


func _label(parent: Node, s: String, size: int, c: Color) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l


func _row(parent: Node, buttons: Array) -> void:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 20)
	parent.add_child(h)
	for d: Array in buttons:
		var b := Button.new()
		b.text = d[0]
		b.custom_minimum_size = Vector2(250, 76)
		b.add_theme_font_size_override("font_size", 25)
		for state: String in ["normal", "hover", "pressed"]:
			var box := StyleBoxFlat.new()
			box.bg_color = Color("2a7fb8") if state != "pressed" else Color("1c5a85")
			box.set_corner_radius_all(6)
			b.add_theme_stylebox_override(state, box)
		b.pressed.connect(d[1])
		h.add_child(b)
