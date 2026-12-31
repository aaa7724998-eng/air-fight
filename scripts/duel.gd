extends Node3D
## 一對一測試場，獨立的 App（匯出設定 Duel，功能標籤 duel）。用來找出飛行動作哪裡不對勁：
## 同一個編號會重現同一場，可以慢動作、切換新舊飛法、記下有問題的時刻。

const STEP := 1.0 / 60.0
const STARTS := ["對頭", "我咬他", "他咬我"]
const PILOTS := ["鐵砧", "麻雀", "鬼牌", "燈塔"]
const FOES := [["弱", 0.4], ["相當", 0.6], ["強", 0.8]]
const SPEEDS := [0.25, 0.5, 1.0]

var start := 0
var who := 0
var foe := 1
var armed := true
var fresh := true              ## 新版飛法
var code := -1                 ## 本場編號
var sim: BattleSim
var view: BattleView
var hud: Hud
var sfx := Sfx.new()
var speed := 1.0
var _ui := CanvasLayer.new()
var _bar: Control
var _panel: Control
var _note: Label
var _acc := 0.0
var _end_t := 0.0
var _cam := 0
var _held := false


func _ready() -> void:
	get_tree().quit_on_go_back = false
	add_child(World.new())
	add_child(sfx)
	add_child(_ui)
	_begin(true)
	_settings()


func _exit_tree() -> void:
	sim.dispose()


## 換一場新的，或用同一個編號重來
func _begin(renew: bool) -> void:
	if renew:
		code = randi() % 9000 + 1000
	if view:
		view.queue_free()
		hud.queue_free()
		sim.dispose()
	sim = BattleSim.duel(code, start, who, FOES[foe][1], armed)
	sim.new_chase = fresh
	view = BattleView.new()
	add_child(view)
	view.setup(sim, sfx)
	hud = Hud.new()
	hud.duel = true
	_ui.add_child(hud)
	_ui.move_child(hud, 0)
	hud.setup(sim, view)
	view.rig.set_mode(_cam)
	hud.mode_changed.connect(func(m: int) -> void:
		_cam = m
		view.rig.set_mode(m))
	hud.follow_requested.connect(view.rig.set_follow)
	hud.pause_requested.connect(_settings)
	_acc = 0.0
	_end_t = 0.0
	_held = false
	_close()
	_build_bar()


func _process(real: float) -> void:
	real = minf(real, 0.1)
	if _panel or _held:
		view.render(0.0, real, clampf(_acc / STEP, 0.0, 1.0))
		hud.tick(real, clampf(_acc / STEP, 0.0, 1.0))
		return
	var dt := real * speed
	if sim.result == BattleSim.Result.ONGOING:
		_acc += dt
		while _acc >= STEP and sim.result == BattleSim.Result.ONGOING:
			_acc -= STEP
			sim.step(STEP)
			for e in sim.drain():
				view.handle(e)
				hud.handle(e)
	else:
		_end_t += real
		if _end_t > 3.0:
			_finished()
	var a := clampf(_acc / STEP, 0.0, 1.0)
	view.render(dt, real, a)
	hud.tick(real, a)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _panel:
			get_tree().quit()
		else:
			_settings()


# ---------------------------------------------------------------- 介面

func _button(parent: Node, text: String, on: bool, action: Callable, sz := Vector2(130, 70)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = sz
	b.add_theme_font_size_override("font_size", 27)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var s := StyleBoxFlat.new()
		s.bg_color = Color("1f7fb0") if on else Color(0.12, 0.2, 0.27, 0.85)
		if state == "pressed":
			s.bg_color = s.bg_color.darkened(0.3)
		s.set_corner_radius_all(8)
		b.add_theme_stylebox_override(state, s)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _label(parent: Node, text: String, sz: int, color := Color.WHITE, width := 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", color)
	l.custom_minimum_size.x = width
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if width == 0.0:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_constant_override("outline_size", 7)
	l.add_theme_color_override("font_outline_color", Color(0, 0.03, 0.06, 0.8))
	parent.add_child(l)
	return l


func _row(parent: Node) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	parent.add_child(h)
	return h


func _close() -> void:
	if _panel:
		_panel.queue_free()
		_panel = null
	hud.show()
	if _bar:
		_bar.show()


func _open() -> VBoxContainer:
	_close()
	if _bar:
		_bar.hide()
	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.04, 0.08, 0.72)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(bg)
	_panel = bg
	hud.hide()
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.add_child(c)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	c.add_child(v)
	return v


func _choice(v: Node, title: String, names: Array, now: int, pick: Callable) -> void:
	var h := _row(v)
	_label(h, title, 27, Color(0.75, 0.85, 0.92), 150)
	for i in names.size():
		_button(h, names[i], i == now, func() -> void:
			pick.call(i)
			_settings())


func _settings() -> void:
	var v := _open()
	_label(v, "一對一測試場", 44)
	_choice(v, "開場", STARTS, start, func(i: int) -> void: start = i)
	_choice(v, "我方", PILOTS, who, func(i: int) -> void: who = i)
	_choice(v, "對手", FOES.map(func(d: Array) -> String: return d[0]), foe, func(i: int) -> void: foe = i)
	_choice(v, "武器", ["開", "關"], 0 if armed else 1, func(i: int) -> void: armed = i == 0)
	_choice(v, "飛法", ["新版", "舊版"], 0 if fresh else 1, func(i: int) -> void: fresh = i == 0)
	var h := _row(v)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	_button(h, "用新設定開始", true, _begin.bind(true), Vector2(280, 80))
	_button(h, "同一場重來", false, _begin.bind(false), Vector2(220, 80))


func _finished() -> void:
	var v := _open()
	var won := sim.result == BattleSim.Result.WIN
	_label(v, "時間到，不分勝負" if sim.result == BattleSim.Result.DRAW else ("%s擊落對手" % sim.fighters[0].nick if won else "%s被擊落" % sim.fighters[0].nick), 42)
	_label(v, "%.0f 秒　%s　編號 %d" % [sim.time, "新版飛法" if fresh else "舊版飛法", code], 27, Hud.WARN)
	var h := _row(v)
	_button(h, "再看一次", false, _begin.bind(false), Vector2(200, 80))
	_button(h, "換一場", true, _begin.bind(true), Vector2(200, 80))
	_button(h, "設定", false, _settings, Vector2(200, 80))


## 右下角的測試工具列
func _build_bar() -> void:
	if _bar:
		_bar.queue_free()
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	v.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	v.grow_vertical = Control.GROW_DIRECTION_BEGIN
	v.offset_right = -Hud.safe_margins(hud).y
	v.offset_bottom = -18
	v.offset_left = v.offset_right
	v.offset_top = v.offset_bottom
	v.add_theme_constant_override("separation", 8)
	_ui.add_child(v)
	_bar = v
	_note = _label(v, "%s　編號 %d" % ["新版飛法" if fresh else "舊版飛法", code], 23, Color(1, 1, 1, 0.85), 420)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var a := _row(v)
	a.alignment = BoxContainer.ALIGNMENT_END
	_button(a, "切換飛法", false, func() -> void:
		fresh = not fresh
		_begin(false), Vector2(140, 66))
	_button(a, "換一場", false, _begin.bind(true), Vector2(120, 66))
	_button(a, "繼續" if _held else "記下這一刻", _held, _mark, Vector2(170, 66))
	var b := _row(v)
	b.alignment = BoxContainer.ALIGNMENT_END
	for s: float in SPEEDS:
		_button(b, "%s 倍" % str(s), is_equal_approx(s, speed), func() -> void:
			speed = s
			_build_bar(), Vector2(140, 66))


## 停住畫面並顯示重現所需的資料，截圖給開發者就能重播
func _mark() -> void:
	_held = not _held
	_build_bar()
	if _held:
		var f := sim.fighters[0]
		var e := sim.fighters[1]
		_note.text = "編號 %d-%d%d%d%d%d　%.1f 秒\n距離 %d　%s／%s" % [code, start, who, foe, int(armed), int(fresh), sim.time, f.pos.distance_to(e.pos),
			hud._status(f)[0], hud._status(e)[0]]
		_note.add_theme_color_override("font_color", Hud.WARN)
