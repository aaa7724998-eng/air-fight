extends Node3D
## 流程控制：作戰計劃 → 戰鬥 → 結算。

const STEP := 1.0 / 60.0
const INTRO := [
	"沉穩可靠。隊長從不抗命，會把隊員一個個帶回來。",
	"火力兇猛。隊長不愛護航也不愛撤退，可能抗命。",
	"面面俱到。隊長顧人，什麼任務都能扛。",
]
const ROLES := [["牽制敵機", Squad.Order.AIR], ["攻擊機場", Squad.Order.STRIKE], ["護航", Squad.Order.ESCORT], ["留守", Squad.Order.NONE]]

var sim: BattleSim
var radio: RadioDirector
var view: BattleView
var hud: Hud
var sfx := Sfx.new()
var battle_seed := -1          ## 測試時可指定
var level := -1                ## 測試時可指定敵情強度 0~2
var mission: Mission
var roles: Array = [Squad.Order.AIR, Squad.Order.STRIKE, Squad.Order.NONE]
var _ui := CanvasLayer.new()
var _panel: Control
var _acc := 0.0
var _end_t := 0.0
var _paused := false
var _cam_mode := 0             ## 換場後保留鏡頭模式


func _ready() -> void:
	get_tree().quit_on_go_back = false
	add_child(World.new())
	add_child(sfx)
	add_child(_ui)
	_scout()
	_new_battle()
	_show_briefing()


## 取得一份新的敵情
func _scout() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = battle_seed if battle_seed >= 0 else randi()
	mission = Mission.generate(rng, level if level >= 0 else [0, 0, 1, 1, 2][rng.randi() % 5])


func _new_battle() -> void:
	if view:
		view.queue_free()
		hud.queue_free()
		sim.dispose()
	sim = BattleSim.new(battle_seed if battle_seed >= 0 else randi(), mission, roles)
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
	_end_t = 0.0


func _exit_tree() -> void:
	sim.dispose()


func _process(real: float) -> void:
	real = minf(real, 0.1)
	if _paused or _panel:
		if not _paused:
			view.render(0.0, real, 1.0)
		return
	var dt := real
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


func _on_order(order: int, squad: Squad) -> void:
	if sim.give_order(order, squad):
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


## 作戰計劃：看敵情、分配任務、決定打不打
func _show_briefing() -> void:
	var v := _open_panel(0.72)
	v.add_theme_constant_override("separation", 12)
	_label(v, "作戰計劃：攻擊%s機場" % mission.base_name, 44)
	var tier: String = Mission.TIERS[mission.tier][0]
	_label(v, "敵情　空中巡邏 %d 隊　待命增援 %d 隊　%s、%s飛行員　防空飛彈 %d 座　防空砲 %d 座" % [mission.cap, mission.reserve, tier,
		mission.pilots(), mission.sam, mission.aaa], 24, Color(0.8, 0.88, 0.94))
	if mission.reserve > 0:
		_label(v, "增援會陸續從機場起飛，炸掉跑道就能阻止", 21, Color(1, 1, 1, 0.6))
	for i in roles.size():
		var h := _row(v)
		h.alignment = BoxContainer.ALIGNMENT_BEGIN
		h.add_theme_constant_override("separation", 10)
		_label(h, BattleSim.ALLY_FLIGHTS[i], 32, Hud.ALLY, 84)
		var col := VBoxContainer.new()
		col.custom_minimum_size.x = 500
		col.add_theme_constant_override("separation", 0)
		h.add_child(col)
		var names := _row(col)
		names.alignment = BoxContainer.ALIGNMENT_BEGIN
		names.add_theme_constant_override("separation", 14)
		for p: Dictionary in BattleSim.ROSTER[i]:
			_label(names, p.nick, 23, BattleView.ACCENTS[["vet", "rookie", "ace", "care"].find(p.persona)])
		_label(names, "戰力 %d" % Mission.squad_power(i), 21, Color(1, 1, 1, 0.6))
		_label(col, INTRO[i], 20, Color(1, 1, 1, 0.75), 500)
		for d: Array in ROLES:
			var b := _button(h, d[0], func() -> void:
				roles[i] = d[1]
				_show_briefing(), roles[i] == d[1])
			b.custom_minimum_size = Vector2(142, 66)
			b.add_theme_font_size_override("font_size", 25)
			b.name = "Role_%d_%d" % [i, d[1]]
	var going := roles.any(func(o: int) -> bool: return o != Squad.Order.NONE)
	var p := mission.predict(roles)
	_label(v, "軍力　我方 %d　對　敵方 %d" % [Mission.our_power(roles), mission.enemy_power()], 26)
	var verdict := "沒有小隊出擊"
	if going and Squad.Order.STRIKE not in roles:
		verdict = "沒有小隊攻擊機場，任務幾乎不可能達成"
	elif going:
		verdict = "預估成功率 %s　預估損失約 %.0f 架" % ["不到 5%" if p < 0.05 else "約 %d%%" % mini(95, roundi(p * 20.0) * 5), mission.predict_loss(roles)]
	_label(v, verdict, 30, Hud.GOOD if p > 0.65 else (WARN_TEXT if p > 0.35 else Hud.FOE))
	var foot := _row(v)
	_button(foot, "放棄，換下一個目標", func() -> void:
		_scout()
		_show_briefing(), false)
	var go := _button(foot, "執行計劃", func() -> void:
		_new_battle()
		_close_panel())
	go.disabled = not going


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
	_button(v, "放棄這場，回到作戰計劃", _next_mission, false)


func _next_mission() -> void:
	_scout()
	_new_battle()
	_show_briefing()


func _show_result() -> void:
	var v := _open_panel(0.78)
	v.add_theme_constant_override("separation", 14)
	var mine := sim.fighters.filter(func(f: Fighter) -> bool: return f.team == 0)
	var count := func(fate: Fighter.Fate) -> int: return mine.filter(func(f: Fighter) -> bool: return f.fate == fate).size()
	var dead: int = count.call(Fighter.Fate.KIA)
	var lost: int = dead + count.call(Fighter.Fate.EJECTED)
	var title := "%s機場已摧毀" % mission.base_name
	if sim.result == BattleSim.Result.DRAW:
		title = "燃料耗盡，任務失敗"
	elif sim.result == BattleSim.Result.LOSE:
		title = "全隊撤離，任務失敗" if count.call(Fighter.Fate.WITHDRAWN) > 0 else "攻擊隊全數被擊落，任務失敗"
	_label(v, title, 50)
	var downed := sim.fighters.filter(func(f: Fighter) -> bool: return f.team == 1 and f.fate in [Fighter.Fate.KIA, Fighter.Fate.EJECTED]).size()
	_label(v, "摧毀設施 %d/%d　擊落敵機 %d" % [sim.base_total() - sim.base_left(), sim.base_total(), downed], 26, Color(0.8, 0.88, 0.94))
	_label(v, "損失 %d 架（出擊前預估 %.0f 架）" % [lost, mission.predict_loss(roles)], 32, Hud.GOOD if lost == 0 else WARN_TEXT)
	var cols := _row(v)
	cols.add_theme_constant_override("separation", 40)
	for sq in sim.squads:
		if sq.team != 0:
			continue
		var col := VBoxContainer.new()
		cols.add_child(col)
		_label(col, "%s隊" % sq.name, 28, Hud.ALLY)
		for f in sq.members:
			var gone := f.fate == Fighter.Fate.KIA
			var h := _row(col)
			h.add_theme_constant_override("separation", 8)
			_label(h, f.nick, 25, BattleView.accent(f).darkened(0.45 if gone else 0.0), 62)
			var bail := f.fate == Fighter.Fate.EJECTED
			_label(h, "陣亡" if gone else ("跳傘獲救" if bail else "平安返航"), 23, Hud.FOE if gone else (WARN_TEXT if bail else Color(0.7, 0.95, 0.8)), 110)
			_label(h, "擊落 %d" % f.kills if f.kills > 0 else "", 22, Color.WHITE, 80)
			_label(h, "救援 %d" % f.saves if f.saves > 0 else "", 22, Color(1, 1, 1, 0.7), 80)
	_label(v, "所有人都活著回來了。" if dead == 0 else "有 %d 個座位空了。" % dead, 27, WARN_TEXT)
	_button(_row(v), "下一份敵情", _next_mission)
