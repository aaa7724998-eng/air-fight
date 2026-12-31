extends Node3D
## 流程控制：簡報 → 戰鬥 → 結算。

const STEP := 1.0 / 60.0
const SLOW := 0.12
const INTRO := {
	"vet": "話少、穩定。隊伍的支柱，從不抗命。",
	"rookie": "第一次實戰。容易恐慌，需要人照顧。",
	"ace": "技術最好，也最不聽話。會抗命。",
	"care": "嘴上碎念，心裡記掛每個人。優先救隊友。",
}

var sim: BattleSim
var radio: RadioDirector
var view: BattleView
var hud: Hud
var sfx := Sfx.new()
var battle_seed := -1          ## 測試時可指定
var flights := 1               ## 每方小隊數；目前只用 1，介面已能容納 3
var _ui := CanvasLayer.new()
var _panel: Control
var _acc := 0.0
var _scale := 1.0
var _end_t := 0.0
var _paused := false
var _cam_mode := 0             ## 換場後保留鏡頭模式


func _ready() -> void:
	get_tree().quit_on_go_back = false
	add_child(World.new())
	add_child(sfx)
	add_child(_ui)
	_new_battle()
	_show_briefing()


func _new_battle() -> void:
	if view:
		view.queue_free()
		hud.queue_free()
		sim.dispose()
	sim = BattleSim.new(battle_seed if battle_seed >= 0 else randi(), 0.55, flights)
	radio = RadioDirector.new(sim)
	view = BattleView.new()
	add_child(view)
	view.setup(sim, sfx)
	hud = Hud.new()
	_ui.add_child(hud)
	hud.setup(sim, view)
	view.rig.set_mode(_cam_mode)
	hud.mode_changed.connect(func(m: int) -> void:
		_cam_mode = m
		view.rig.set_mode(m))
	hud.hide()
	radio.line_started.connect(func(who: String, nick: String, persona: String, text: String, dur: float) -> void:
		hud.say(who, nick, persona, text, dur)
		sfx.speak(persona, dur))
	hud.order_given.connect(_on_order)
	hud.follow_requested.connect(view.rig.set_follow)
	hud.pause_requested.connect(_show_pause)
	_acc = 0.0
	_scale = 1.0
	_end_t = 0.0


func _exit_tree() -> void:
	sim.dispose()


func _process(real: float) -> void:
	real = minf(real, 0.1)
	if _paused or _panel:
		if not _paused:
			view.render(0.0, real, 1.0)
		return
	_scale = move_toward(_scale, SLOW if hud.pending >= 0 else 1.0, real * 6.0)
	var dt := real * _scale
	if sim.result == BattleSim.Result.ONGOING:
		_acc += dt
		while _acc >= STEP:
			_acc -= STEP
			sim.step(STEP)
			for e in sim.drain():
				radio.handle(e)
				view.handle(e)
				hud.handle(e)
			if sim.result != BattleSim.Result.ONGOING:
				_acc = STEP
				hud.pending = -1
				break
	else:
		_end_t += real
		if (_end_t > 3.0 and radio.idle()) or _end_t > 14.0:
			_show_result()
			return
	var a := clampf(_acc / STEP, 0.0, 1.0)
	radio.update(real)
	view.render(dt, real, a)
	hud.tick(real, a)


func _on_order(order: int, target: Fighter) -> void:
	if sim.give_order(order, target):
		sfx.play("order", -4.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _paused and what == NOTIFICATION_WM_GO_BACK_REQUEST:
			_close_panel()
		elif _panel == null and hud and hud.visible:
			_show_pause()
		elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
			get_tree().quit()


# ---------------------------------------------------------------- 選單

func _open_panel(shade: float) -> VBoxContainer:
	_close_panel()
	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.04, 0.08, shade)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(bg)
	_panel = bg
	hud.hide()
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.add_child(c)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	c.add_child(v)
	return v


func _close_panel() -> void:
	if _panel:
		_panel.queue_free()
		_panel = null
	_paused = false
	hud.show()


func _label(parent: Node, text: String, sz: int, color := Color.WHITE, width := 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", color)
	if width > 0.0:
		l.custom_minimum_size.x = width
	else:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l


func _button(parent: Node, text: String, action: Callable, primary := true) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(300, 84)
	b.add_theme_font_size_override("font_size", 32)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var s := StyleBoxFlat.new()
		s.bg_color = Color("1f7fb0") if primary else Color(1, 1, 1, 0.12)
		if state == "pressed":
			s.bg_color = s.bg_color.darkened(0.3)
		s.set_corner_radius_all(8)
		b.add_theme_stylebox_override(state, s)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _row(parent: Node) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 24)
	parent.add_child(h)
	return h


func _show_briefing() -> void:
	var v := _open_panel(0.62)
	_label(v, "空戰指揮官", 54)
	_label(v, "你是「高塔」。他們自己會飛，你決定先打誰、先救誰、讓誰回家。", 25, Color(0.75, 0.85, 0.92))
	for f in sim.fighters.slice(0, 4):
		var h := _row(v)
		h.alignment = BoxContainer.ALIGNMENT_BEGIN
		_label(h, f.callsign, 32, BattleView.ACCENTS[f.slot], 110)
		_label(h, "%s　%s" % [f.nick, f.tag], 24, Color(1, 1, 1, 0.7), 170)
		_label(h, INTRO[f.persona], 26, Color.WHITE, 620)
	_label(v, "點指令會展開戰術地圖並放慢時間，再點地圖或上方編隊選目標。", 23, WARN_TEXT)
	_button(_row(v), "出擊", _close_panel)


const WARN_TEXT := Color("ffc44d")


func _show_pause() -> void:
	var v := _open_panel(0.7)
	_paused = true
	_label(v, "暫停", 48)
	_button(v, "繼續", _close_panel)
	var mute := AudioServer.is_bus_mute(0)
	_button(v, "開啟聲音" if mute else "關閉聲音", func() -> void:
		AudioServer.set_bus_mute(0, not mute)
		_show_pause(), false)
	_button(v, "重新開始", _restart, false)


func _restart() -> void:
	_new_battle()
	_close_panel()


func _show_result() -> void:
	var v := _open_panel(0.78)
	var title: String = {BattleSim.Result.WIN: "空域淨空", BattleSim.Result.LOSE: "聯隊失聯",
		BattleSim.Result.DRAW: "燃料耗盡，雙方脫離"}[sim.result]
	if sim.result == BattleSim.Result.LOSE:
		if not sim.fighters.any(func(f: Fighter) -> bool: return f.team == 0 and f.fate == Fighter.Fate.KIA):
			title = "任務失敗，搜救隊已出動"
		for f in sim.fighters:
			if f.fate == Fighter.Fate.WITHDRAWN:
				title = "全隊撤離，任務失敗"
	_label(v, title, 50)
	var lost := 0
	for i in 4:
		var f := sim.fighters[i]
		var fate: String = ["平安返航", "提前脫離", "跳傘獲救", "陣亡"][f.fate]
		if f.fate == Fighter.Fate.KIA:
			lost += 1
		var h := _row(v)
		h.alignment = BoxContainer.ALIGNMENT_BEGIN
		var dead := f.fate == Fighter.Fate.KIA
		_label(h, "%s %s" % [f.callsign, f.nick], 30, BattleView.ACCENTS[f.slot].darkened(0.45 if dead else 0.0), 190)
		_label(h, fate, 28, Hud.FOE if dead else Color(0.7, 0.95, 0.8), 150)
		_label(h, "擊落 %d" % f.kills, 26, Color.WHITE, 120)
		_label(h, "救援 %d" % f.saves, 26, Color.WHITE, 120)
		_label(h, ("被%s救過一命" % f.saved_by.nick if f.saved_by.team == 0 else "") if f.saved_by else "", 22, Color(1, 1, 1, 0.65), 240)
	_label(v, "四個人都回來了。" if lost == 0 else "有 %d 個座位空了。" % lost, 27, WARN_TEXT)
	_button(_row(v), "再次出擊", _restart)
