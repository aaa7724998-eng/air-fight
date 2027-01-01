class_name Hud
extends Control
## 戰鬥介面，全部自繪。
## 原則：能用畫面看懂的就不寫字。我方名字一律藍色、敵方一律紅色。
## 左上只有選隊的小標籤；下令只有兩步：點小隊、點指令。

signal command_given(cmd: int, squad: Squad, aim: Object)
signal request_answered(squad: Squad)
signal divert_requested(squad: Squad)
signal follow_requested(f: Fighter)
signal mode_changed(mode: int)
signal pause_requested
signal support_requested(kind: int)

const ALLY := Color("7fd4ff")
const FOE := Color("ff6b5a")
const WARN := Color("ffc44d")
const GOOD := Color("66e08a")
const LOSS := Color("2f9bff")      ## 地圖藍燈：我方傷亡
const STRUCK := Color("ff2a1a")    ## 地圖紅燈：敵方重要目標被摧毀
const PANEL := Color(0.02, 0.06, 0.1, 0.62)
const CELL := Vector2(66, 62)
const RADAR_R := 104.0
const RADAR_RANGE := 9000.0

var sim: BattleSim
var view: BattleView
var aim: Object                ## 點選的對象：Ground、敵方 Fighter 或友軍小隊
var _call_box := Rect2()       ## 另一條戰線的求援卡片
var _ask := Rect2()            ## 支援請求卡片
var confirm_t := 0.0           ## 撤退要再按一次的剩餘秒數
var sel: Squad                 ## 目前要下令的小隊
var duel := false              ## 一對一測試場：沒有任務按鈕和機場資訊
var map_open := false          ## 玩家展開的戰術地圖
var alpha := 0.0
## 突發狀況的標題
const TWISTS := {"ambush": ["伏兵！側翼出現一隊敵機", FOE], "shadow": ["SHADOW 突襲！", FOE], "flak": ["隱藏防空現身！", FOE],
	"airship": ["敵方空中戰艦進入戰區！", FOE], "allies": ["友軍來援：補給飛彈，支援 +2", GOOD], "jam": ["通訊遭干擾，40 秒內無法呼叫支援", WARN]}
var _flashes: Array[Dictionary] = []
var _banner := ""
var _banner_t := 0.0
var _banner_c := Color.WHITE
var toast := ""
var _toast_t := 0.0
var _font: Font
var _log: Array[Dictionary] = []
var _line_t := 0.0
var _fps_low := 999.0          ## 這場的最低幀率
var _t := 0.0
var _cells := {}               ## Fighter -> Rect2
var _rows := {}                ## Squad -> Rect2（含標題列）
var _btns: Array[Rect2] = []
var _aid: Array[Rect2] = []    ## 空中支援：轟炸、飛彈齊射
var _pause := Rect2()
var _mode := Rect2()
var _auto := Rect2()
var _detail := Rect2()
var _radar := Vector2.ZERO
var _map := Rect2()
var _map_mid := Vector2.ZERO    ## 戰術地圖中心（世界 xz）
var _map_half := 3000.0         ## 戰術地圖半寬（公尺），自動縮放到交戰範圍
var _press := Vector2.ZERO
var _pilot := PilotHud.new(self)
var _dragging := false
var _moved := false


func setup(battle: BattleSim, v: BattleView) -> void:
	sim = battle
	view = v
	sel = sim.squads[0]
	_font = load("res://assets/fonts/NotoSansTC-subset.ttf")
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP


func say(who: String, nick: String, persona: String, text: String, duration: float) -> void:
	_log.append({"who": who if nick == "" else "%s %s" % [who, nick], "persona": persona, "text": text})
	if _log.size() > 3:
		_log.pop_front()
	_line_t = duration + 1.5


## 地圖閃燈：我方傷亡亮藍燈，敵方重要目標被打掉亮紅燈
func _flash(at: Vector3, c: Color, big: bool) -> void:
	_flashes.append({"pos": at, "c": c, "big": big, "t": 0.0})
	if _flashes.size() > 24:
		_flashes.pop_front()


func _draw_flashes(place: Callable) -> void:
	for f in _flashes:
		var p: Vector2 = place.call(f.pos)
		var beat := fmod(f.t, 0.7) / 0.7
		var a: float = 1.0 - f.t / 3.5
		var full := 34.0 if f.big else 18.0
		draw_circle(p, 5.0 + full * 0.4 * (1.0 - beat), Color(f.c, 0.85 * a * (1.0 - beat)))
		draw_arc(p, 4.0 + full * beat, 0, TAU, 28, Color(f.c, a), 4.0 if f.big else 2.5)


func handle(e: Dictionary) -> void:
	match e.type:
		"down":
			if e.who.team == 0:
				_flash(e.pos, LOSS, not e.who.npc)
		"ground_down":
			if e.ground.team == 0:
				_flash(e.pos, LOSS, false)
			elif e.ground.key and not e.ground.asset:
				_flash(e.pos, STRUCK, false)
		"asset_down":
			_flash(e.pos, STRUCK, true)
	match e.type:
		"rail_charge": show_toast("軌道砲鎖定%s！改變方向！" % e.who.nick)
		"salvo_end": show_toast("飛彈齊射擊落 %d 架" % e.kills if e.kills > 0 else "飛彈齊射沒有擊落敵機")
		"bomber_down": show_toast("一架轟炸機被擊落！")
		"phase": show_banner(e.text, GOOD)
		"bad_intel": show_banner("簡報有誤！實際敵情和情報不符", FOE)
		"twist": show_banner(TWISTS[e.kind][0], TWISTS[e.kind][1])
		"request": show_banner("%s請求支援！%s逼近" % [e.name, e.foe], WARN)
		"request_done": show_banner("支援成功！%s脫險%s" % [e.name, "，空中支援 +1" if e.bonus else ""], GOOD)
		"request_failed": show_toast("%s沒能撐住" % e.name)
		"wave": show_banner("%s%s的%s趕到戰場！" % [e.nation, e.from, "友軍" if e.team == 0 else "敵軍增援"], GOOD if e.team == 0 else FOE)
		"front_call": show_banner("%s戰線同時告急！要不要分兵？" % e.name, FOE)
		"diverted": show_toast("已派隊馳援%s" % e.name)
		"slaughter": show_banner("%s 已擊落友軍 %d 架！" % [e.who.callsign, e.count], FOE)
		"asset_down": show_banner("%s　%s" % [Ground.TYPES[e.kind][0] + "摧毀", "還剩 %d 個重點目標" % e.left if e.left > 0 else "重點目標全數清除，全力打主要目標！"], GOOD)
		"shielded":
			if e.told:
				show_toast("飛彈被反飛彈系統攔下！先摧毀它")
		"tired": show_toast("SHADOW 22 露出破綻！")


## 戰局轉折用的大字，停留較久
func show_banner(text: String, c: Color) -> void:
	_banner = text
	_banner_c = c
	_banner_t = 4.0


func show_toast(text: String) -> void:
	toast = text
	_toast_t = 1.8


func tick(real: float, a: float) -> void:
	alpha = a
	_t += real
	if _t > 4.0:                   # 剛進場時載入造成的停頓不算
		_fps_low = minf(_fps_low, Engine.get_frames_per_second())
	_toast_t -= real
	_banner_t -= real
	for f in _flashes:
		f.t += real
	_flashes = _flashes.filter(func(f: Dictionary) -> bool: return f.t < 3.5)
	_line_t -= real
	confirm_t -= real
	if sel.leader() == null:       # 選中的小隊沒人了，自動換下一隊
		for q in sim.squads:
			if q.team == 0 and q.index < BattleSim.REGULAR and q.leader():
				sel = q
				confirm_t = 0.0
				break
	_layout()
	_fit_map(1.0 - exp(-6.0 * real) if big_map() else 1.0)
	queue_redraw()


## 避開瀏海與圓角
static func safe_margins(c: Control) -> Vector2:
	var win := Vector2(DisplayServer.window_get_size())
	var left := 0.0
	var right := 0.0
	if OS.has_feature("mobile") and win.x > 0:
		var safe := DisplayServer.get_display_safe_area()
		left = maxf(0.0, safe.position.x)
		right = maxf(0.0, win.x - safe.end.x)
	var k := c.size.x / maxf(win.x, 1.0)
	return Vector2(maxf(28.0, left * k + 10.0), maxf(28.0, right * k + 10.0))


func _layout() -> void:
	var m := safe_margins(self)
	_cells.clear()
	_rows.clear()
	var rows: Array[int] = [0, 0]
	for q in sim.squads:
		if q.index >= BattleSim.REGULAR or q.hidden:
			continue
		if not duel:
			if q.team == 0:
				_rows[q] = Rect2(m.x + rows[0] * 112.0, 18.0, 104, 46)
				rows[0] += 1
			continue
		var x := m.x if q.team == 0 else size.x - m.y - 4 * (CELL.x + 4) + 4
		var y := (18.0 if q.team == 0 else 96.0) + rows[q.team] * 94.0
		rows[q.team] += 1
		_rows[q] = Rect2(x, y, 4 * (CELL.x + 4) - 4, 26.0 + CELL.y)
		for f in q.members:
			_cells[f] = Rect2(Vector2(x + f.slot * (CELL.x + 4), y + 26.0), CELL)
	_detail = Rect2(m.x, 24.0 + rows[0] * 94.0, 276, 92)
	_btns.clear()
	for i in 4:
		_btns.append(Rect2(size.x - m.y - (4 - i) * 128 + 8, size.y - 112, 120, 92))
	_aid = [Rect2(size.x - m.y - 248, size.y - 178, 120, 54), Rect2(size.x - m.y - 120, size.y - 178, 120, 54)]
	_pause = Rect2(size.x - m.y - 72, 16, 72, 64)
	_mode = Rect2(_pause.position.x - 166, 16, 156, 64)
	_auto = Rect2(_mode.position.x - 146, 16, 136, 64)
	_radar = Vector2(m.x + RADAR_R, size.y - RADAR_R - 16.0)
	var side := size.y - 196.0
	_map = Rect2(size.x * 0.5 - side * 0.5 - 50.0, 92, side, side)


func _fit_map(k: float) -> void:
	var box := Rect2(Vector2(Terrain.BASE.x, Terrain.BASE.z), Vector2.ZERO)   # 機場永遠在圖上
	if duel or sim.mission.defend:
		box.position = Vector2(sim.fighters[0].pos.x, sim.fighters[0].pos.z)
	for f in sim.fighters:
		if f.flying():
			var p := Vector2(f.pos.x, f.pos.z)
			box = box.expand(p)
	_map_mid = _map_mid.lerp(box.get_center(), k)
	_map_half = lerpf(_map_half, maxf(1300.0, maxf(box.size.x, box.size.y) * 0.5 * 1.25), k)


func big_map() -> bool:
	return map_open


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if ev.pressed:
			_moved = false
			_press = ev.position
			_dragging = not _tap_ui(ev.position)
		elif _dragging:
			_dragging = false
			if not _moved:
				_tap_world(ev.position)
	elif ev is InputEventMouseMotion and _dragging:
		if ev.position.distance_to(_press) > 16.0:
			_moved = true
		if _moved and not big_map():
			view.rig.drag(ev.relative)


## 點到固定介面就處理並回傳 true
func _tap_ui(p: Vector2) -> bool:
	if _pause.has_point(p):
		pause_requested.emit()
		return true
	if _mode.has_point(p):
		mode_changed.emit((view.rig.mode + 1) % 3)
		return true
	if view.rig.follow and _auto.has_point(p):
		follow_requested.emit(null)
		return true
	for i in (0 if duel else 4):
		if _btns[i].has_point(p):
			_command(i)
			return true
	for i in (0 if duel else 2):
		if _aid[i].has_point(p):
			if sim.can_support(i):
				support_requested.emit(i)
			else:
				show_toast("干擾車還在，叫不到支援" if sim.has_asset("JAMMER") else "支援已用完" if sim.support <= 0 else ("支援準備中，還要 %d 秒" % ceili(sim.support_cd) if sim.support_cd > 0.0 else "現在沒有目標"))
			return true
	for f: Fighter in _cells:
		if _cells[f].grow(2).has_point(p):
			_pick(f)
			return true
	for q: Squad in _rows:         # 點隊名只選隊，不動鏡頭
		if _rows[q].grow(3).has_point(p):
			if q == sel and not duel:        # 再點一次：鏡頭輪流跟著隊員
				_follow_next(q)
			else:
				_pick_squad(q)
			return true
	if big_map():
		if _map.has_point(p):
			var best := 50.0
			var hit: Object
			for f in sim.fighters:
				if f.flying():
					var d := _map_point(f.pos).distance_to(p) * (1.5 if f.npc else 1.0)
					if d < best:
						best = d
						hit = f
			for g in sim.grounds:
				if g.alive():
					var d := _map_point(g.pos).distance_to(p)
					if d < best:
						best = d
						hit = g
			_choose(hit)
		else:
			map_open = false
		return true
	if not sim.front_call.is_empty() and _call_box.has_point(p):
		divert_requested.emit(sel)
		return true
	if not sim.request.is_empty() and _ask.has_point(p):
		request_answered.emit(sel)
		return true
	if p.distance_to(_radar) < RADAR_R:
		map_open = true
		return true
	return false


## 點畫面上的東西：自己的飛機 = 選小隊；敵機、地面、船艦、友軍 = 選成目標；點空處取消
func _tap_world(p: Vector2) -> void:
	var best := 70.0
	var hit: Object
	for f in sim.fighters:
		if f.flying() and not view.cam.is_position_behind(f.pos):
			var d := view.cam.unproject_position(view.pose(f, alpha)).distance_to(p) * (1.4 if f.npc else 1.0)
			if d < best:
				best = d
				hit = f
	for g in sim.grounds:
		if g.alive() and not view.cam.is_position_behind(g.pos):
			var d := view.cam.unproject_position(g.pos).distance_to(p)
			if d < best:
				best = d
				hit = g
	_choose(hit)


func _choose(hit: Object) -> void:
	if hit is Fighter and hit.team == 0 and not hit.npc:
		if hit.squad == sel or duel:
			_pick(hit)
		else:                       # 點另一隊自己人：可以掩護他們，再點一次就換成指揮他們
			if aim == hit.squad:
				aim = null
				_pick_squad(hit.squad)
			else:
				aim = hit.squad
				show_toast("對象：%s隊　按「掩護」保護他們，再點一次改為指揮他們" % hit.squad.name)
		return
	aim = hit


func _aim_ok() -> bool:
	if aim == null:
		return false
	if aim is Ground:
		return aim.alive()
	if aim is Fighter:
		return aim.flying()
	return aim.leader() != null


func _aim_mine() -> bool:
	return aim.team == 0


## 按下指令鈕：對選中的小隊生效，並套用點選的對象
func _command(i: int) -> void:
	var cmd := i as Squad.Cmd
	if cmd == Squad.Cmd.WITHDRAW and sim.done:      # 目標已達成：這顆鈕就是返航
		sim.go_home()
		return
	if cmd == Squad.Cmd.WITHDRAW and confirm_t <= 0.0:   # 撤退要按兩次，避免誤觸
		confirm_t = 3.0
		return
	confirm_t = 0.0
	if not sim.can_command(sel):
		show_toast("沒有可以下令的小隊")
		return
	var at: Object = aim if _aim_ok() else null
	if at != null and (cmd == Squad.Cmd.ATTACK and _aim_mine() or cmd == Squad.Cmd.COVER and not _aim_mine()):
		at = null                   # 對象和指令不搭就讓隊長自己判斷
	command_given.emit(cmd, sel, at)
	aim = null


func _follow_next(q: Squad) -> void:
	var crew := q.active()
	if crew.is_empty():
		return
	map_open = false
	follow_requested.emit(crew[(crew.find(view.rig.follow) + 1) % crew.size()])


func _pick_squad(q: Squad) -> void:
	if q.team == 0 and q.leader():
		sel = q
		confirm_t = 0.0


## 點單機：先選它的小隊；已經選中的話才鎖定鏡頭
func _pick(f: Fighter) -> void:
	if duel:
		follow_requested.emit(null if view.rig.follow == f else f)
	elif f.squad != sel:
		_pick_squad(f.squad)
	elif f.flying():
		map_open = false
		follow_requested.emit(null if view.rig.follow == f else f)


# ---------------------------------------------------------------- 繪製

func _text(p: Vector2, s: String, sz: int, c: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	var pale := sim != null and sim.mission.weather in ["fog", "snow"] and not sim.mission.night      # 白茫茫的背景要更深的描邊
	draw_string_outline(_font, p, s, align, w, sz, 9 if pale else 5, Color(0, 0.03, 0.07, (0.9 if pale else 0.55) * c.a))
	draw_string(_font, p, s, align, w, sz, c)


func _box(r: Rect2, fill: Color, edge: Color, w := 2.0) -> void:
	draw_rect(r, fill)
	draw_rect(r, edge, false, w)


func _draw() -> void:
	if sim == null or _btns.is_empty():
		return
	if not big_map():
		_draw_markers()
		if view.rig.in_cockpit():
			_pilot.draw()
		elif view.rig.mode == CameraRig.Mode.CHASE or duel:
			_draw_flight_data()
		_draw_radar()
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.05, 0.1, 0.45))
		_draw_map()
	if duel:
		_draw_strips()
		_draw_detail()
	else:
		_draw_squads()
		_draw_caption()
	_draw_top()
	if duel:
		_draw_duel()
		return
	_draw_buttons()
	_draw_radio()


func _draw_markers() -> void:
	var screen := Rect2(Vector2.ZERO, size).grow(-30)
	var subject := view.rig.subject
	for f in sim.fighters:
		if not f.flying() or f == subject:
			continue
		var pos := view.pose(f, alpha)
		if view.cam.is_position_behind(pos):
			continue
		var p := view.cam.unproject_position(pos)
		if not screen.has_point(p):
			continue
		var c := FOE if f.team == 1 else ALLY
		if view.rig.back_seat and f == sim.prey_now():
			continue
		if subject.target == f and not view.rig.back_seat:           # 只有主角正在打的那架有鎖定框
			var s := clampf(9000.0 / view.cam.global_position.distance_to(pos), 11.0, 44.0)
			draw_rect(Rect2(p - Vector2.ONE * s, Vector2.ONE * s * 2), c, false, 2.0)
			if subject.lock > 0.3:
				var k := clampf(subject.lock / 1.8, 0.0, 1.0)
				draw_arc(p, s + 24.0 * (1.0 - k) + 6.0, _t * 3.0, _t * 3.0 + TAU * k, 24, FOE, 3.0)
		elif f.npc:
			draw_circle(p, 3.0, Color(c, 0.6))
		else:
			draw_colored_polygon([p + Vector2(-6, -22), p + Vector2(6, -22), p + Vector2(0, -14)], Color(c, 0.9))
		if view.rig.back_seat:           # 副駕：標定的目標另外畫；名字只留各國王牌和 SHADOW 22
			if f != sim.prey_now() and (f.boss > 0 or f.drift):
				_text(p + Vector2(-90, -30), f.callsign, 18, Color(c, 0.95), HORIZONTAL_ALIGNMENT_CENTER, 180)
		elif BattleSim.is_ace(f) and (f.team == 1 or subject.threat == null) or subject.threat == f or duel:      # 只標王牌和正在威脅主角的人
			_text(p + Vector2(-90, -30), f.callsign if f.team == 1 else f.nick, 18, Color(c, 0.95), HORIZONTAL_ALIGNMENT_CENTER, 180)
	for b: Ground in sim.bombers():       # 轟炸機：顯示耐久，提醒要護送
		if not view.cam.is_position_behind(b.pos):
			var p := view.cam.unproject_position(b.pos)
			if screen.has_point(p):
				_text(p + Vector2(-60, -24), "轟炸機 %d%%" % ceili(b.hp / 2.6), 17, ALLY, HORIZONTAL_ALIGNMENT_CENTER, 120)
	for f: Fighter in sim.salvo_marks:    # 飛彈齊射鎖定的敵機
		if f.flying() and not view.cam.is_position_behind(f.pos):
			var p := view.cam.unproject_position(view.pose(f, alpha))
			if screen.has_point(p):
				draw_arc(p, 30.0 + 5.0 * sin(_t * 10.0), 0, TAU, 24, WARN, 3.0)
				_text(p + Vector2(-60, 52), "齊射鎖定", 17, WARN, HORIZONTAL_ALIGNMENT_CENTER, 120)
	var ship := sim.airship()
	if ship and ship.alive() and not view.cam.is_position_behind(ship.pos):
		var p := view.cam.unproject_position(ship.pos)
		if screen.has_point(p):
			var full := BattleSim.AIRSHIP_HP * (1.0 + 0.35 * (sim.mission.airship - 1))
			_text(p + Vector2(-90, -40), "蒼穹號 %d%%" % ceili(100.0 * ship.hp / full), 18, ALLY, HORIZONTAL_ALIGNMENT_CENTER, 180)
	if _aim_ok():                          # 目前點選的對象
		var at: Vector3 = aim.centre() if aim is Squad else aim.pos
		if not view.cam.is_position_behind(at):
			var p := view.cam.unproject_position(at)
			for k in 4:
				var d := Vector2.from_angle(PI * 0.25 + k * PI * 0.5) * 34.0
				draw_line(p + d, p + d * 0.6, WARN, 4.0)
			_text(p + Vector2(-90, 58), ("對象 " if _aim_mine() else "目標 ") + (aim.squad.name if aim is Fighter else str(aim.name)), 19, WARN, HORIZONTAL_ALIGNMENT_CENTER, 180)
	var named: Array[Vector2] = []       # 已經標了名稱的位置，太近就不再標，免得疊成一團
	for g in sim.grounds:
		if not g.alive() or (g.team == 0 and g.kind in ["AIRSHIP", "BOMBER"]) or view.cam.is_position_behind(g.pos):
			continue
		var p := view.cam.unproject_position(g.pos)
		if screen.has_point(p):
			var goal := subject.goal == g and subject.state == Fighter.State.STRIKE
			var c := ALLY if g.team == 0 else FOE
			if not goal and not g.key and not g.asset:
				continue                      # 一般單位自己看得到，不加標記
			_diamond(p, 15.0 + 3.0 * sin(_t * 5.0) if g.asset else (14.0 if goal else 8.0), Color(c, 1.0 if goal or g.asset else 0.6))
			if (goal or g.asset) and g != (sim.prey_now() if view.rig.back_seat else null) and not named.any(func(q: Vector2) -> bool: return absf(q.x - p.x) < 100.0 and absf(q.y - p.y) < 26.0):
				named.append(p)
				_text(p + Vector2(-90, -18), g.name, 18, Color(c, 0.95), HORIZONTAL_ALIGNMENT_CENTER, 180)
	for m in sim.missiles:
		var at := view.missile_pos(m, alpha)
		if m.target and m.target.team == 0 and not view.cam.is_position_behind(at):
			var p := view.cam.unproject_position(at)
			if not screen.has_point(p):          # 貼著鏡頭時座標會爆掉
				continue
			draw_colored_polygon([p + Vector2(0, -9), p + Vector2(9, 0), p + Vector2(0, 9), p + Vector2(-9, 0)], FOE)


func _diamond(p: Vector2, s: float, c: Color) -> void:
	draw_polyline([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0), p + Vector2(0, -s)], c, 2.5)


## 主角的速度與高度，箭頭表示能量正在增加或消耗
func _draw_flight_data() -> void:
	var f := view.rig.subject
	if not f.flying():
		return
	var y := size.y * 0.45
	for side in 2:
		var x := size.x * 0.5 + (-330.0 if side == 0 else 210.0)
		var rate := f.accel if side == 0 else f.vel().y
		var lim := 8.0 if side == 0 else 25.0
		var c := Color(0.75, 1.0, 0.8, 0.95)
		if side == 0 and f.speed < BattleSim.LOW_ENERGY:
			c = FOE if fmod(_t, 0.4) < 0.25 else Color(FOE, 0.5)
		_text(Vector2(x, y - 26), "SPEED" if side == 0 else "ALT", 17, Color(c, 0.75), HORIZONTAL_ALIGNMENT_CENTER, 120)
		_text(Vector2(x, y + 4), str(int(f.speed * 3.6) if side == 0 else int(f.pos.y)), 28, c, HORIZONTAL_ALIGNMENT_CENTER, 120)
		if absf(rate) > lim:
			var up := -1.0 if rate > 0.0 else 1.0
			var o := Vector2(x + 60, y + 22)
			var n := 1 + int(absf(rate) > lim * 3.5)
			for i in n:
				var q := o + Vector2(0, up * i * 9.0)
				draw_colored_polygon([q + Vector2(0, up * 8), q + Vector2(-9, 0), q + Vector2(9, 0)], c)


# ---------------------------------------------------------------- 雷達與戰術地圖

func _arrow(p: Vector2, dir: Vector2, s: float, c: Color) -> void:
	var n := dir.orthogonal()
	draw_colored_polygon([p + dir * s, p - dir * s * 0.7 + n * s * 0.65, p - dir * s * 0.3, p - dir * s * 0.7 - n * s * 0.65], c)


func _draw_radar() -> void:
	# 上方 = 鏡頭朝向，畫面左邊的敵機在雷達上也在左邊
	var z := view.cam.global_basis.z
	var rot := Transform2D(-atan2(-z.x, z.z), Vector2.ZERO)
	var k := RADAR_R / RADAR_RANGE
	var centre := Vector2(view.rig.subject.pos.x, view.rig.subject.pos.z)
	draw_circle(_radar, RADAR_R, Color(0.01, 0.07, 0.1, 0.7))
	var disc := PackedVector2Array()
	for i in 40:
		disc.append(_radar + Vector2.from_angle(TAU * i / 40.0) * RADAR_R)
	for coast in Terrain.coasts():
		var poly := PackedVector2Array()
		for v in coast:
			poly.append(_radar + rot * ((v - centre) * k))
		for piece in Geometry2D.intersect_polygons(poly, disc):
			if not Geometry2D.triangulate_polygon(piece).is_empty():
				draw_colored_polygon(piece, Color(0.25, 0.42, 0.35, 0.55))
	# 鏡頭視野
	var half := deg_to_rad(view.cam.fov) * 0.8
	draw_colored_polygon([_radar, _radar + Vector2(-sin(half), -cos(half)) * RADAR_R * 0.98, _radar + Vector2(0, -RADAR_R * 0.98),
		_radar + Vector2(sin(half), -cos(half)) * RADAR_R * 0.98], Color(1, 1, 1, 0.07))
	draw_arc(_radar, RADAR_R * 0.5, 0, TAU, 32, Color(1, 1, 1, 0.13), 1.0)
	draw_arc(_radar, RADAR_R, 0, TAU, 48, Color(1, 1, 1, 0.4), 2.0)
	for m in sim.missiles:
		var d := rot * ((Vector2(m.pos.x, m.pos.z) - centre) * k)
		if d.length() < RADAR_R:
			var v := (rot * Vector2(m.dir.x, m.dir.z)).normalized()
			draw_line(_radar + d - v * 7.0, _radar + d, WARN if m.team == 0 else Color.WHITE, 2.0)
	for g in sim.grounds:
		var d := rot * ((Vector2(g.pos.x, g.pos.z) - centre) * k)
		if g.alive() and d.length() < RADAR_R - 6.0:
			if g.asset:                   # 重點目標：大而實心
				draw_circle(_radar + d, 6.5, FOE)
			elif g.key or g.team == 0:
				_diamond(_radar + d, 4.0, ALLY if g.team == 0 else FOE)
	for f in sim.fighters:
		if not f.flying():
			continue
		var d := rot * ((Vector2(f.pos.x, f.pos.z) - centre) * k)
		var edge := d.length() > RADAR_R - 7.0
		if edge:
			d = d.normalized() * (RADAR_R - 7.0)
		var c := Color.WHITE if f == view.rig.subject else (ALLY if f.team == 0 else FOE)
		var dir := (rot * Vector2(f.fwd().x, f.fwd().z)).normalized()
		_arrow(_radar + d, dir, 5.0 if f.npc else 6.0 if edge else 9.0, Color(c, 0.6 if edge else 1.0))
	_draw_flashes(func(at: Vector3) -> Vector2:
		var d := rot * ((Vector2(at.x, at.z) - centre) * k)
		return _radar + (d if d.length() < RADAR_R - 6.0 else d.normalized() * (RADAR_R - 6.0)))


func _map_point(p: Vector3) -> Vector2:
	var k := _map.size.x * 0.5 / _map_half
	return (_map.get_center() + (Vector2(p.x, p.z) - _map_mid) * k).clamp(_map.position + Vector2.ONE * 12, _map.end - Vector2.ONE * 12)


func _draw_map() -> void:
	_box(_map, Color(0.01, 0.08, 0.12, 0.88), Color(1, 1, 1, 0.4))
	var k := _map.size.x * 0.5 / _map_half
	var frame := PackedVector2Array([_map.position, Vector2(_map.end.x, _map.position.y), _map.end, Vector2(_map.position.x, _map.end.y)])
	for coast in Terrain.coasts():
		var poly := PackedVector2Array()
		for v in coast:
			poly.append(_map.get_center() + (v - _map_mid) * k)
		for piece in Geometry2D.intersect_polygons(poly, frame):
			if not Geometry2D.triangulate_polygon(piece).is_empty():
				draw_colored_polygon(piece, Color(0.2, 0.36, 0.3, 0.7))
	# 1 公里格線
	for i in range(ceili((_map_mid.x - _map_half) / 1000.0), floori((_map_mid.x + _map_half) / 1000.0) + 1):
		var x := _map.get_center().x + (i * 1000.0 - _map_mid.x) * k
		draw_line(Vector2(x, _map.position.y), Vector2(x, _map.end.y), Color(1, 1, 1, 0.08))
	for i in range(ceili((_map_mid.y - _map_half) / 1000.0), floori((_map_mid.y + _map_half) / 1000.0) + 1):
		var y := _map.get_center().y + (i * 1000.0 - _map_mid.y) * k
		draw_line(Vector2(_map.position.x, y), Vector2(_map.end.x, y), Color(1, 1, 1, 0.08))
	for g in sim.grounds:
		_diamond(_map_point(g.pos), 9.0 if g.key else 5.0, (ALLY if g.team == 0 else FOE) if g.alive() else Color(0.5, 0.5, 0.5, 0.6))
		if g.asset and g.alive():
			var at := _map_point(g.pos)
			draw_circle(at, 11.0, Color(FOE, 0.55))
			_text(at + Vector2(-90, -16), g.name, 18, FOE, HORIZONTAL_ALIGNMENT_CENTER, 180)
	var base := _map_point(Terrain.BASE)
	if not duel and not sim.mission.defend:
		_text(base + Vector2(-120, -34 if base.y > _map.position.y + 60 else 50), "%s%s" % [sim.mission.base_name, sim.mission.word()], 22, FOE, HORIZONTAL_ALIGNMENT_CENTER, 240)
	# 誰在追誰：先畫線，圖示蓋在上面
	for f in sim.fighters:
		if f.flying() and f.target and f.target.flying() and f.state != Fighter.State.RETREAT:
			draw_dashed_line(_map_point(f.pos), _map_point(f.target.pos), Color(ALLY if f.team == 0 else FOE, 0.38), 1.5, 7.0)
	for m in sim.missiles:
		var p := _map_point(m.pos)
		draw_line(p - Vector2(m.dir.x, m.dir.z) * 12.0, p, WARN, 3.0)
	for f in sim.fighters:
		if not f.flying():
			continue
		var p := _map_point(f.pos)
		var c := ALLY if f.team == 0 else FOE
		_arrow(p, Vector2(f.fwd().x, f.fwd().z).normalized(), 8.0 if f.npc else 13.0, Color(c, 0.6 if f.npc else 1.0))
		if f.npc:
			continue
		# 隊長標隊名，其他人只標編號，飛機多也不會糊成一團
		var chief := f == f.squad.leader()
		if chief:
			_text(p + Vector2(17, -8), f.squad.name, 22, c)
	_draw_flashes(func(at: Vector3) -> Vector2: return _map_point(at))


# ---------------------------------------------------------------- 編隊列

## 只用來選隊：隊名和選取框。有隊員被咬時框會閃紅
func _draw_squads() -> void:
	for q: Squad in _rows:
		var r: Rect2 = _rows[q]
		var alive := q.leader() != null
		var hot := alive and q.active().any(func(f: Fighter) -> bool: return f.in_danger())
		draw_rect(r, Color(0.02, 0.12, 0.22, 0.75) if q == sel else Color(0.02, 0.06, 0.1, 0.45))
		if q == sel:
			draw_rect(r, ALLY, false, 3.0)
		if hot:
			draw_rect(Rect2(r.position + Vector2(0, r.size.y - 5), Vector2(r.size.x, 5)), Color(FOE, 0.4 + 0.6 * absf(sin(_t * 6.0))))
		_text(r.position + Vector2(0, 31), q.name, 23, Color(ALLY, 1.0 if alive else 0.3), HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


## 特技鏡頭的字幕：誰、為了什麼做這個動作；並標出起因
func _draw_caption() -> void:
	var rig := view.rig
	if big_map() or rig.shot != CameraRig.Shot.STUNT or rig.why == "":
		return
	var a := clampf(rig._shot_t * 4.0, 0.0, 1.0)
	var y := size.y * 0.53
	_text(Vector2(size.x * 0.5 - 400, y), rig.subject.nick, 26, Color(ALLY if rig.subject.team == 0 else FOE, a), HORIZONTAL_ALIGNMENT_CENTER, 800)
	_text(Vector2(size.x * 0.5 - 400, y + 38), rig.why if rig.outcome == "" else rig.outcome, 32, Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_CENTER, 800)
	var from: Vector3 = view.pose(rig.subject, alpha)
	if view.cam.is_position_behind(rig.cause_at) or view.cam.is_position_behind(from):
		return
	var p := view.cam.unproject_position(rig.cause_at)
	var q := view.cam.unproject_position(from)
	if not Rect2(Vector2.ZERO, size).grow(200).has_point(p):
		return
	draw_dashed_line(p, q, Color(FOE, 0.55 * a), 2.5, 10.0)
	draw_arc(p, 30.0 + 4.0 * sin(_t * 9.0), 0, TAU, 32, Color(FOE, a), 3.0)


func _hp_color(f: Fighter) -> Color:
	var k := f.hp / f.max_hp
	return GOOD if k > 0.6 else (WARN if k > 0.35 else FOE)


## 一格能放下的兩個字狀態
func _short(f: Fighter) -> Array:
	match f.fate:
		Fighter.Fate.HANGAR: return ["待命" if sim.runway_ok() else "封鎖", Color(0.7, 0.7, 0.72)]
		Fighter.Fate.KIA: return ["陣亡" if f.team == 0 else "擊落", Color(0.6, 0.6, 0.62)]
		Fighter.Fate.EJECTED: return ["跳傘" if f.team == 0 else "擊落", Color(0.7, 0.7, 0.72)]
		Fighter.Fate.WITHDRAWN: return ["離場", Color(0.6, 0.85, 0.7)]
	if f.state == Fighter.State.RETREAT:
		return ["脫離", GOOD]
	if f.state == Fighter.State.EVADE:
		return ["飛彈", FOE]
	if f.state == Fighter.State.PANIC:
		return ["恐慌", WARN]
	if f.threat:
		return ["被咬", FOE]
	if f.firing:
		return ["機砲", WARN]
	if f.ward:
		return ["掩護", ALLY]
	if f.resupply:
		return ["補彈", GOOD]
	if f.state == Fighter.State.STRIKE:
		return ["對地", WARN]
	if f.extend_t > 0.0:
		return ["補速", Color(0.75, 0.85, 0.95)]
	return ["交戰", Color(0.75, 0.85, 0.95)]


func _order_text(q: Squad) -> String:
	if q.team == 1:
		if q.launch_at < 0.0 or not sim.runway_ok():
			return "" if q.fighting().is_empty() else Squad.PLAN_NAMES[q.plan] + (q.focus.name if q.plan == Squad.Plan.HUNT and q.focus else "")
		return ("%d 秒後抵達" if sim.mission.defend else "%d 秒後起飛") % maxi(0, ceili(q.launch_at - sim.time))
	if q.leader() == null:
		return ""
	if q.cmd == Squad.Cmd.ATTACK:
		return "攻擊" + (q.aim_ground.name if q.aim_ground else (q.aim_squad.name if q.aim_squad else ("地面" if q.order == Squad.Order.STRIKE else "敵機")))
	if q.cmd == Squad.Cmd.COVER:
		return "掩護" + (q.guard_ground.name if q.guard_ground else (q.guard_squad.name if q.guard_squad else "攻擊隊"))
	return Squad.CMD_NAMES[q.cmd]


func _draw_strips() -> void:
	for q: Squad in _rows:
		var r: Rect2 = _rows[q]
		var c := ALLY if q.team == 0 else FOE
		if q == sel:
			draw_rect(r.grow(5), Color(ALLY, 0.16))
			draw_rect(r.grow(5), Color.WHITE, false, 2.5)
			c = Color.WHITE
		_text(r.position + Vector2(2, 19), "%s %d/%d" % [q.name, q.active().size(), q.members.size()], 21, c)
		_text(r.position + Vector2(100, 19), _order_text(q), 19, WARN if q.order == Squad.Order.STRIKE or q.team == 1 else Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 102)
	for f: Fighter in _cells:
		var r: Rect2 = _cells[f]
		var alive := f.flying()
		var fill := PANEL
		if alive and f.team == 0 and f.in_danger():
			fill = PANEL.lerp(Color(0.7, 0.08, 0.05, 0.8), 0.5 + 0.5 * sin(_t * 9.0))
		var edge := Color(1, 1, 1, 0.14)
		if f == view.rig.subject:
			edge = Color.WHITE
		_box(r, fill, edge, 3.0 if edge.a > 0.5 else 2.0)
		var dim := 1.0 if alive else 0.4
		_text(r.position + Vector2(6, 25), str(f.shadow if f.shadow else f.slot + 1), 24 if f.shadow < 100 else 17, Color(BattleView.accent(f), dim))
		if f == f.squad.leader():      # 隊長：左上角三角
			draw_colored_polygon([r.position, r.position + Vector2(14, 0), r.position + Vector2(0, 14)], WARN)
		var st := _short(f)
		var short_text: String = st[0] if f.shadow == 0 else st[0].left(1)      # 編號佔位，狀態只留一個字
		_text(r.position + Vector2(18, 24), short_text, 18, Color(st[1], maxf(dim, 0.6)), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 23)
		if alive:
			draw_rect(Rect2(r.position + Vector2(6, 35), Vector2(r.size.x - 12, 7)), Color(1, 1, 1, 0.14))
			draw_rect(Rect2(r.position + Vector2(6, 35), Vector2((r.size.x - 12) * f.hp / f.max_hp, 7)), _hp_color(f))
			for i in 6:            # 黃 = 對地飛彈，白 = 空對空飛彈
				var c := WARN if i < f.agm else Color(1, 1, 1, 0.8 if i < f.agm + f.missiles else 0.12)
				draw_rect(Rect2(r.position + Vector2(6 + i * 9.2, 48), Vector2(7, 6)), c)


func _status(f: Fighter) -> Array:
	if not f.flying():
		return _short(f)
	if f.state == Fighter.State.RETREAT:
		return ["脫離中", GOOD]
	if f.state == Fighter.State.EVADE:
		return ["飛彈來襲！%s" % Fighter.MOVE_NAMES[f.move], FOE]
	if f.move != Fighter.Move.NONE:
		return [Fighter.MOVE_NAMES[f.move] + ("　甩開%s" % f.threat.callsign if f.threat else ""), WARN if f.threat else ALLY]
	if f.state == Fighter.State.PANIC:
		return ["恐慌", WARN]
	if f.threat:
		return ["被%s咬住" % f.threat.callsign, FOE]
	if f.ward:
		return ["掩護%s" % f.ward.callsign, ALLY]
	if f.state == Fighter.State.STRIKE and f.goal:
		return ["投彈後拉開" if f.egress_t > 0.0 else "攻擊%s" % f.goal.name, WARN]
	if f.extend_t > 0.0:
		return ["拉開補速度", Color(0.85, 0.92, 1.0)]
	return ["追擊%s" % f.target.callsign if f.target else "巡航", Color(0.85, 0.92, 1.0)]


## 只顯示鏡頭主角的細節
func _draw_detail() -> void:
	var f := view.rig.subject
	var r := _detail
	draw_rect(r, PANEL)
	var accent := BattleView.accent(f)
	draw_rect(Rect2(r.position, Vector2(6, r.size.y)), accent)
	_text(r.position + Vector2(18, 29), (f.callsign if f.nick == f.callsign else "%s %s" % [f.callsign, f.nick]), 25, Color.WHITE)
	_text(r.position + Vector2(170, 28), f.tag, 18, accent, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 182)
	var st := _status(f)
	_text(r.position + Vector2(18, 56), st[0], 20, st[1])
	if f.kills > 0:
		_text(r.position + Vector2(150, 56), "擊落 %d" % f.kills, 19, WARN, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 162)
	if f.flying():
		_text(r.position + Vector2(18, 82), ("飛彈 %d　" % f.missiles) + ("對地 %d　" % f.agm if f.agm > 0 else "") + "熱焰彈 %d" % f.flares, 18, WARN if f.firing or f.missiles == 0 else Color(1, 1, 1, 0.65))
		if view.rig.in_cockpit():
			_text(r.position + Vector2(150, 82), "看%s" % view.rig.gazing_at, 18, Color(0.75, 1.0, 0.8), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 162)


func _progress() -> String:
	var total := sim.base_total()
	var assets := sim.asset_list().filter(func(g: Ground) -> bool: return g.alive())
	if not sim.done and not assets.is_empty():      # 先講該先打什麼
		return "先摧毀　" + "、".join(assets.map(func(g: Ground) -> String: return g.name))
	if sim.mission.kind == Theater.Kind.EVAC:
		return "掩護撤退　%d/5 輛已脫身" % sim.arrived
	if sim.phase == 1:
		return "掩護空降部隊　%d 架在途中，抵達 2 架就佔領" % sim.landing_party().filter(func(g: Ground) -> bool: return g.moving).size()
	if sim.done:
		return "返航中" if sim.homebound else "目標達成！可以按「返航」，或繼續打空戰"
	var text := "%s　已摧毀 %d/%d" % [sim.mission.word(), total - sim.base_left() - sim.escaped, total]
	match sim.mission.kind:
		Theater.Kind.AIRFIELD, Theater.Kind.FLEET:
			var ship := sim.mission.kind == Theater.Kind.FLEET
			return text + "　" + (("航母可起降" if ship else "跑道可用") if sim.runway_ok() else ("航母沉沒" if ship else "跑道癱瘓"))
		Theater.Kind.PUSH: return text + "　我方戰車 %d" % sim.column_left()
		Theater.Kind.CONVOY: return text + "　逃脫 %d" % sim.escaped
		Theater.Kind.MISSILE: return text + "　發射倒數"
	return text


## 戰線進度條：目前推進到哪、下一個關卡在哪；右邊是累積獎金
func _draw_progress() -> void:
	var w := 380.0
	var r := Rect2(size.x * 0.5 - w * 0.5, 94, w, 9)
	var k := sim.progress()
	draw_rect(r.grow(2.0), Color(0, 0.02, 0.05, 0.6))
	draw_rect(Rect2(r.position, Vector2(w * k, 9)), GOOD if sim.done else ALLY)
	for m: Array in sim.milestones():
		var x := r.position.x + w * float(m[0])
		var reached := k >= float(m[0]) - 0.005
		draw_rect(Rect2(x - 1.5, r.position.y - 4, 3, 17), Color.WHITE if reached else Color(1, 1, 1, 0.5))
		_text(Vector2(x - 50, r.position.y + 29), m[1], 15, Color(1, 1, 1, 0.95 if reached else 0.55), HORIZONTAL_ALIGNMENT_CENTER, 100)
	if _banner_t > 0.0:
		var a := minf(1.0, _banner_t)
		draw_rect(Rect2(size.x * 0.5 - 330, 134, 660, 46), Color(0, 0.03, 0.06, 0.55 * a))
		_text(Vector2(size.x * 0.5 - 330, 167), _banner, 28, Color(_banner_c, a), HORIZONTAL_ALIGNMENT_CENTER, 660)


func _draw_top() -> void:
	var left := maxi(0, ceili(BattleSim.AFTER_TIME - sim.done_t if sim.done else sim.time_limit() - sim.time))
	_text(Vector2(size.x * 0.5 - 100, 44), "%d:%02d" % [left / 60, left % 60], 32, WARN if left < 30 else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 200)
	if duel:
		_text(Vector2(size.x * 0.5 + 78, 42), "%d 幀%s" % [Engine.get_frames_per_second(), "　最低 %d" % _fps_low if _fps_low < 999.0 else ""], 17, Color(1, 1, 1, 0.6))
	if _toast_t > 0.0:
		_text(Vector2(size.x * 0.5 - 300, 82), toast, 25, Color(FOE, minf(1.0, _toast_t * 2.0)), HORIZONTAL_ALIGNMENT_CENTER, 600)
	elif not duel and sim.mission.defend and sim.mission.kind != Theater.Kind.EVAC:
		_text(Vector2(size.x * 0.5 - 300, 80), "防衛%s　防線 %d%%　敵機 %d%s" % [sim.mission.base_name, ceili(sim.front), sim.team_flying(1).size(),
			"　%s %d" % [sim.mission.word(), sim.base_left()] if sim.base_total() > 0 else ""], 23, WARN, HORIZONTAL_ALIGNMENT_CENTER, 600)
	elif not duel:
		_text(Vector2(size.x * 0.5 - 300, 80), "%s　%s" % [sim.mission.base_name, _progress()], 23, WARN if not sim.done else GOOD, HORIZONTAL_ALIGNMENT_CENTER, 600)
	if not duel:
		_draw_progress()
	_box(_pause, PANEL, Color(1, 1, 1, 0.2))
	for i in 2:
		draw_rect(Rect2(_pause.position + Vector2(25 + i * 14, 19), Vector2(8, 26)), Color.WHITE)
	_box(_mode, PANEL, Color(1, 1, 1, 0.2))
	_text(_mode.position + Vector2(0, 41), "視角 %s" % CameraRig.MODE_NAMES[view.rig.mode], 23, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, _mode.size.x)
	if view.rig.follow and not view.rig.back_seat:
		_box(_auto, PANEL, WARN)
		_text(_auto.position + Vector2(0, 41), "取消鎖定", 23, WARN, HORIZONTAL_ALIGNMENT_CENTER, _auto.size.x)


## 測試場：兩機的相對狀態
func _draw_duel() -> void:
	var f := sim.fighters[0]
	var e := sim.fighters[1]
	var to := e.pos - f.pos
	var closing := (f.vel() - e.vel()).dot(to.normalized())
	_text(Vector2(size.x * 0.5 - 300, 80), "距離 %d 公尺　%s %d" % [to.length(), "接近" if closing > 0.0 else "遠離", absf(closing)], 24, WARN, HORIZONTAL_ALIGNMENT_CENTER, 600)
	for i in 2:      # 雙方剩餘能量，左我方右對手
		var c := ALLY if i == 0 else FOE
		var b := Rect2(size.x * 0.5 + (-176.0 if i == 0 else 12.0), 94, 164, 10)
		var w := b.size.x * clampf(sim.fighters[i].energy(), 0.0, 1.0)
		draw_rect(b, Color(0, 0.03, 0.06, 0.6))
		draw_rect(Rect2(b.position + Vector2(b.size.x - w if i == 0 else 0.0, 0), Vector2(w, 10)), c)
	_text(Vector2(size.x * 0.5 - 60, 126), "能量", 18, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 120)
	var r := Rect2(_cells[e].position + Vector2(0, CELL.y + 12), Vector2(276, 66))
	draw_rect(r, PANEL)
	var st := _status(e)
	_text(r.position + Vector2(12, 26), st[0], 20, st[1])
	_text(r.position + Vector2(12, 54), "速度 %d　高度 %d" % [e.speed * 3.6, e.pos.y], 19, Color(1, 1, 1, 0.75))


func _draw_buttons() -> void:
	for i in 4:
		var r := _btns[i]
		var ready := sim.can_command(sel)
		var now := ready and sel.cmd == i
		var asking := i == 3 and confirm_t > 0.0
		var fill := Color(0.85, 0.2, 0.12, 0.9) if asking else (Color(0.95, 0.7, 0.2, 0.85) if now else (Color(0.05, 0.2, 0.32, 0.85) if ready else PANEL))
		_box(r, fill, Color(1, 1, 1, 0.55 if ready or now else 0.15), 3.0)
		var hint := ""
		if _aim_ok() and (i == 1 and not _aim_mine() or i == 2 and _aim_mine()):
			hint = aim.squad.name if aim is Fighter else str(aim.name)
			draw_rect(r.grow(4), WARN, false, 3.0)
		_text(r.position + Vector2(0, 46 if hint != "" else 56), "確定？" if asking else ("返航" if i == 3 and sim.done else Squad.CMD_NAMES[i]), 28, Color(1, 1, 1, 1.0 if ready or now else 0.4), HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		if hint != "":
			_text(r.position + Vector2(0, 76), hint, 17, WARN, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	_draw_request()
	for i in 2:
		var r := _aid[i]
		var ready := sim.can_support(i)
		_box(r, Color(0.32, 0.16, 0.05, 0.88) if ready else PANEL, Color(WARN, 0.8 if ready else 0.2), 2.0)
		_text(r.position + Vector2(0, 35), "%s %s" % [["轟炸", "飛彈"][i], str(ceili(sim.support_cd)) + "秒" if sim.support_cd > 0.0 and sim.support > 0 else "×%d" % sim.support], 21, Color(1, 1, 1, 1.0 if ready else 0.4), HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	_text(_btns[0].position + Vector2(0, -14), "%s隊的任務" % sel.name, 24, Color.WHITE)


## 支援請求卡片：點一下就派選中的小隊去
func _draw_request() -> void:
	if not sim.front_call.is_empty():
		_call_box = Rect2(size.x * 0.5 - 190, size.y - 318, 380, 60)
		_box(_call_box, Color(0.4, 0.05, 0.04, 0.9), FOE, 2.5)
		_text(_call_box.position + Vector2(12, 25), "總部：%s戰線同時告急！" % sim.front_call.name, 20, Color.WHITE)
		_text(_call_box.position + Vector2(12, 50), "點這裡派%s隊離場馳援　%d 秒" % [sel.name, ceili(sim.front_call.t)], 18, WARN)
	if sim.request.is_empty():
		return
	var q: Dictionary = sim.request
	_ask = Rect2(size.x * 0.5 - 190, size.y - 250, 380, 62)
	_box(_ask, Color(0.35, 0.16, 0.02, 0.88) if not q.taken else Color(0.03, 0.22, 0.14, 0.85), WARN if not q.taken else GOOD, 2.5)
	draw_rect(Rect2(_ask.position + Vector2(0, 58), Vector2(_ask.size.x * q.t / BattleSim.REQUEST_TIME, 4)), WARN)
	_text(_ask.position + Vector2(12, 25), "%s請求支援：%s" % [q.name, q.foe_name], 20, Color.WHITE)
	_text(_ask.position + Vector2(12, 50), "%s隊已前往" % q.by.name if q.taken else "點這裡派%s隊　%d 秒" % [sel.name, ceili(q.t)], 18, GOOD if q.taken else WARN)
	for at: Object in [q.unit, q.foe]:       # 在畫面上標出求援的人和威脅
		if not view.cam.is_position_behind(at.pos):
			var p := view.cam.unproject_position(at.pos)
			if Rect2(Vector2.ZERO, size).has_point(p):
				draw_arc(p, 26.0 + 5.0 * sin(_t * 8.0), 0, TAU, 20, GOOD if at == q.unit else FOE, 3.0)
				_text(p + Vector2(-60, -34), "求援" if at == q.unit else "威脅", 17, GOOD if at == q.unit else FOE, HORIZONTAL_ALIGNMENT_CENTER, 120)


## 我方一律藍色，敵方一律紅色
static func persona_color(p: String) -> Color:
	return FOE if p == "enemy" else ALLY


func _draw_radio() -> void:
	if _log.is_empty() or _line_t <= -2.0:
		return
	var x := _radar.x + RADAR_R + 24.0
	var w := _btns[0].position.x - x - 24.0
	var y := size.y - 34.0
	var fade := clampf((_line_t + 2.0) / 1.0, 0.0, 1.0)
	for i in range(_log.size() - 1, -1, -1):
		if big_map() and i < _log.size() - 1:
			break
		var l := _log[i]
		var now := i == _log.size() - 1
		var sz := 29 if now else 21
		var a := fade * (1.0 if now else 0.72)
		var line := "%s　%s" % [l.who, l.text]
		var tw := _font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
		if tw > w - 66.0:
			sz = int(sz * (w - 66.0) / tw)
		var full := _font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
		var name_w := _font.get_string_size(l.who + "　", HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
		var px := x + 62.0 + maxf(0.0, w - 62.0 - full) * 0.5      # 左邊留給頭像
		if now:
			draw_rect(Rect2(px - 16, y - 34, full + 32, 48), Color(0, 0.03, 0.06, 0.55 * fade))
			if fade > 0.6:            # 說話者的頭像，疊在字幕左端
				Portrait.draw(self, Rect2(px - 80, y - 42, 62, 62), l.who, _line_t > 1.0, 1 if l.persona == "enemy" else 0)
		_text(Vector2(px, y), l.who, sz, Color(persona_color(l.persona), a))
		_text(Vector2(px + name_w, y), l.text, sz, Color(1, 1, 1, a))
		y -= 50 if now else 32
