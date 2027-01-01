class_name CopilotHud
extends Hud
## 後座武器官的頭盔顯示器。
##   視野裡：飛行資料（俯仰梯、速度、高度、航向）、盯住的目標與目前武器的提前量
##   右側：武器選單，點哪一列就換哪一種，準星和數據跟著整組換掉；下面是發射
##   左側：盯住（換下一個目標）、熱焰彈、燕子的信任
## 拖曳畫面 = 轉頭，放手回正。直接點畫面上的敵機也能盯住它。支援多點觸控；沒有觸控時用滑鼠。

const LOCK_R := 72.0
const ROWS := [SeatOps.Arm.GUN, SeatOps.Arm.SWARM, SeatOps.Arm.LANCE, SeatOps.Arm.LASER]
const HUDC := Color(0.5, 1.0, 0.6, 0.92)

var _lock := Vector2.ZERO
var _free_btn := Vector2.ZERO
var _fist := Vector2.ZERO
var _fire := Vector2.ZERO
var _flare := Vector2.ZERO
var _tabs: Array[Rect2] = []
var _cam := Rect2()
var _fingers := {}            ## 手指編號 -> {"what", "from", "moved", "t"}
var _fire_t := 0.0
var _hit_t := 0.0
var _kill := ""               ## 剛剛打掉的東西
var _kill_t := 0.0
var _card := {}               ## 總部剛下的命令，放大顯示幾秒
var _card_t := 0.0
var _done_t := 0.0
var _gest := ""               ## 燕子手勢的字幕
var _gest_t := 0.0
var _gest_c := Color.WHITE
var _phase := ""              ## 全攻擊目前在做什麼
var _phase_t := 0.0
var _zap := 0.0             ## 處理掉威脅時整個畫面閃一下
var _swipe := Vector2.ZERO
var teach := false            ## 頭幾場：第一次遇到狀況時教一次怎麼做
var _tip := ""
var _tip_t := 0.0
var _taught := {}


func setup(battle: BattleSim, v: BattleView) -> void:
	super(battle, v)
	view.rig.back_seat = true
	view.rig.follow = sim.seat
	view.rig.subject = sim.seat
	view.rig.look_ahead()


func handle(e: Dictionary) -> void:
	match e.type:                 # 這些有自己的呈現方式，不用一般橫幅
		"asset_down", "request", "request_done", "request_failed", "slaughter", "phase", "wave", "front_call", "shielded", "rail_charge": pass
		_: super(e)
	match e.type:
		"down", "ground_down", "asset_down":
			super(e) if e.type == "asset_down" else null
			_banner_t = 0.0 if e.type == "asset_down" else _banner_t
		"op_stage":
			_card = e
			_card_t = 5.5
			view.rig.slow_t = 1.2
			if sim.seat.flying() and sim.incoming(sim.seat) == null and _free():      # 轉頭看新目標在哪個方向
				view.rig.look_to(sim.seat.pos.direction_to(e.pos), 1.6)
		"op_done":
			_done_t = 3.5
			_card = e
			_card_t = 0.0
		"my_kill":
			_kill = e.name
			_kill_t = 1.6
		"missile_shot":
			_kill = "飛彈"
			_kill_t = 1.6
		"gesture": _on_gesture(e)
		"gun_hot": show_toast("尾砲過熱，先換別的武器")
		"last_stand": show_banner("燕子硬把飛機拉回來了！只有這一次！", FOE)
		"unleash":
			show_banner("碰拳！燕子把背後交給你了", ALLY)
		"rush":
			_phase = ["", "全攻擊　奪取空優", "俯衝　軌道砲", "拉起！地面交給你鎖定"][e.phase]
			_phase_t = 2.2
		"rush_end":
			_phase_t = 0.0
			show_banner("漏掉太多，燕子收手了" if e.broken else "燕子回到正常飛行", FOE if e.broken else ALLY)
		"qte":
			_swipe = Vector2.ZERO
		"qte_ok":
			_zap = 0.5
		"qte_miss":
			show_toast("中彈！再漏一次燕子就會收手" if e.left > 0 else "中彈！")
		"superior":
			show_banner("取得空優！可以對地攻擊了", ALLY)
		"guards": show_toast("守備機升空！先搶下這片天空")
		"team_kill":
			_kill = "%s（聯手）" % e.name
			_kill_t = 1.8
		"linked":
			_gest = "燕子看到你盯著的目標，轉過去了"
			_gest_c = ALLY
			_gest_t = 1.6
		"special":
			if e.who.team == 1:
				show_toast("%s 發射%s！" % [e.who.callsign, Missile.KIND_NAMES[e.kind]])
		"hunters": show_toast("截擊機從後面上來了！")


## 玩家手上沒在忙，才可以幫他轉鏡頭
func _free() -> bool:
	return _fingers.is_empty() and view.rig._idle_t > 1.2 and sim.guiding() == null and not sim.crew.trigger and sim.crew.focus == null and sim.rush == BattleSim.Rush.NONE


func _on_gesture(e: Dictionary) -> void:
	_gest_t = 3.2
	_gest_c = ALLY
	match e.kind:
		"rear":
			_gest = "燕子用拇指比了比後面：顧好後方"
			if _free() and e.has("at"):
				view.rig.look_to(sim.seat.pos.direction_to(e.at))
		"point":
			_gest = "燕子伸手指了一個目標：打那個"
			if _free() and e.has("at"):
				view.rig.look_to(sim.seat.pos.direction_to(e.at))
		"flare": _gest = "燕子張開手掌：快放熱焰彈！"
		"fist":
			_gest = "燕子把拳頭伸到後面，等你碰拳"
			_gest_t = 2.0
		"nod":
			_gest = "燕子點頭"
			_gest_t = 1.2
		"shake":
			_gest = "燕子搖頭"
			_gest_t = 1.2


func tick(real: float, a: float) -> void:
	_phase_t -= real
	_zap -= real
	for id: int in _fingers:
		_fingers[id].t += real
	_fire_t -= real
	_kill_t -= real
	_card_t -= real
	_done_t -= real
	_gest_t -= real
	_tip_t -= real
	_hit_t = maxf(_hit_t - real, sim.crew.last_hit)
	if teach:
		_teach()
	super(real, a)


func _layout() -> void:
	super()
	var m := safe_margins(self)
	_rows.clear()                 # 副駕不下令，沒有編隊列
	_lock = Vector2(m.x + LOCK_R + 14.0, size.y - LOCK_R - 22.0)
	_flare = Vector2(m.x + LOCK_R * 2.0 + 84.0, size.y - 74.0)
	_free_btn = Vector2(m.x + LOCK_R * 2.0 + 44.0, size.y - 178.0)
	_fist = Vector2(m.x + 62.0, size.y - LOCK_R * 2.0 - 96.0)
	_fire = Vector2(size.x - m.y - 104.0, size.y - 110.0)
	_tabs.clear()
	for i in 4:
		_tabs.append(Rect2(size.x - m.y - 232.0, size.y - 440.0 + i * 56.0, 220, 50))
	_cam = Rect2(size.x - m.y - 190.0, 14, 92, 64)
	_radar = Vector2(m.x + RADAR_R - 10.0, RADAR_R + 8.0)


# ---------------------------------------------------------------- 教學

## 一次只教一件事，而且在真正需要的那一刻才教
func _teach() -> void:
	if _tip_t > 0.0 or _card_t > 0.0 or not sim.seat.flying():
		return
	var say_ := func(key: String, text: String, slow := 0.0) -> bool:
		if _taught.has(key):
			return false
		_taught[key] = true
		_tip = text
		_tip_t = 6.5
		view.rig.slow_t = slow
		return true
	var c := sim.crew
	if say_.call("role", "燕子負責飛，也會自己開火。你是他的後座，先照上面的命令搶下空優"):
		return
	if say_.call("lock", "按左下「盯住」，頭就會跟著那架敵機轉。再按換下一架，也可以直接點畫面上的敵機"):
		return
	if c.focus is Fighter and say_.call("lead", "綠圈是提前量，按你手上的武器計算。盯久一點，燕子也會去打同一架"):
		return
	if c.arm == SeatOps.Arm.SWARM and not c.locks.is_empty() and say_.call("swarm", "蜂群：看過去的敵機會被框住，按一次「發射」全部射出，後方的也打得到"):
		return
	if c.hint == SeatOps.Arm.GUN and say_.call("gun", "後面有人！右邊選單點「尾砲」，按住「發射」。飛來的飛彈也打得掉", 2.0):
		return
	if c.can_ground() and say_.call("laser", "空優到手。點「導引彈」，準星壓住紅框發射。先清掉周圍防空，中間的主體才打得動"):
		return
	if not c.gesture.is_empty() and say_.call("gest", "燕子不說話，但會比手勢。照他比的做，他會更信任你"):
		return
	if sim.sync >= 100.0 and say_.call("rage", "信任滿了！點左邊的拳頭跟他碰拳：他只管進攻，威脅全部由你處理"):
		return


# ---------------------------------------------------------------- 輸入

func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		accept_event()
		if ev.pressed:
			_down(ev.index, ev.position)
		else:
			_up(ev.index)
	elif ev is InputEventScreenDrag:
		accept_event()
		_move(ev.index, ev.relative)
	elif ev.device == InputEvent.DEVICE_ID_EMULATION:
		accept_event()                # 觸控模擬出來的滑鼠事件，已經處理過了
	elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if ev.pressed:
			_down(-1, ev.position)
		else:
			_up(-1)
	elif ev is InputEventMouseMotion and _fingers.has(-1):
		_move(-1, ev.relative)


func _down(id: int, p: Vector2) -> void:
	if _pause.grow(8).has_point(p):
		pause_requested.emit()
		return
	if map_open:
		map_open = false
		return
	if p.distance_to(_radar) < RADAR_R:
		map_open = true
		return
	if not sim.seat.flying():
		return
	if not sim.qte.is_empty():         # 慢動作：點威脅，或往箭頭方向滑
		if sim.qte.kind == "tap":
			sim.answer("tap")
		_fingers[id] = {"what": "qte", "from": p, "moved": 0.0, "t": 0.0}
		_swipe = Vector2.ZERO
		return
	var what := "look"
	if _cam.grow(6).has_point(p):
		view.rig.third = not view.rig.third
		view.rig._hero_t = 0.0
		return
	if sim.sync >= 100.0 and sim.rush == BattleSim.Rush.NONE and p.distance_to(_fist) < 62.0:
		if sim.unleash():
			view.rig.look_to(sim.seat.fwd(), 0.9)
		return
	for i in 4:
		if _tabs[i].grow(3).has_point(p):
			_pick_arm(ROWS[i])
			what = "tab"
	if what != "tab":
		if p.distance_to(_fire) < 104.0:
			what = "fire"
			_shoot()
		elif p.distance_to(_flare) < 60.0:
			what = "flare"
			if not sim.crew.flare():
				show_toast("熱焰彈補充中")
		elif p.distance_to(_lock) < LOCK_R + 10.0:
			what = "lock"
			view.rig._off = Vector2.ZERO
			if not sim.crew.next_focus():
				show_toast("附近沒有目標")
		elif p.distance_to(_free_btn) < 46.0 and sim.crew.focus:
			what = "free"
			sim.crew.watch(null)
			sim.seat.wish = null
			view.rig.look_ahead()
	_fingers[id] = {"what": what, "from": p, "moved": 0.0, "t": 0.0}


## 拖曳：轉頭。按著發射的那根手指也能拖，單手就能邊射邊瞄
func _move(id: int, rel: Vector2) -> void:
	if not _fingers.has(id):
		return
	var f: Dictionary = _fingers[id]
	f.moved += rel.length()
	if f.what == "qte":
		_swipe += rel
		if _swipe.length() > 55.0:
			if sim.answer("swipe", _swipe):
				_swipe = Vector2.ZERO
			elif _swipe.length() > 140.0:
				_swipe = Vector2.ZERO
	elif f.what in ["look", "fire"] and f.moved > 10.0:
		view.rig.aim_drag(rel)


func _up(id: int) -> void:
	if not _fingers.has(id):
		return
	var f: Dictionary = _fingers[id]
	if f.what == "fire":
		sim.crew.trigger = false
	elif f.what == "look" and f.moved < 14.0 and f.t < 0.35:
		_touch_target(f.from)
	_fingers.erase(id)


## 點畫面上的敵機就盯住它
func _touch_target(p: Vector2) -> void:
	var best := 78.0
	var who: Object
	for o: Object in sim.crew.marks():
		var w := _where(view.pose(o, alpha) if o is Fighter else o.pos)
		if not w[1] and p.distance_to(w[0]) < best:
			best = p.distance_to(w[0])
			who = o
	if who:
		view.rig._off = Vector2.ZERO
		sim.crew.watch(who)


func _pick_arm(i: int) -> void:
	if i == SeatOps.Arm.LASER and not sim.crew.can_ground():
		show_toast("還沒拿到空優，燕子沒辦法讓你對地" if sim.op and sim.op.ground_stage() else "現在沒有地面目標")
		return
	sim.crew.choose(i as SeatOps.Arm)
	view.rig._off = Vector2.ZERO
	view.rig._glance_t = 0.0
	if sim.crew.focus == null and i != SeatOps.Arm.GUN:      # 直接幫你盯好最值得打的
		sim.crew.next_focus()
	elif i == SeatOps.Arm.GUN and sim.crew.focus and not sim.crew.in_arc():      # 尾砲打不到前面的，改看後面
		sim.crew.watch(sim.seat.threat)


## 這一項命令現在該打的東西
func _target() -> Ground:
	if sim.op == null or sim.op.targets().is_empty():
		return null
	return sim.op.targets()[0]


func _shoot() -> void:
	var st := sim.crew.fire()
	if st == "ok":
		_fire_t = 0.25
	elif st != "":
		show_toast({"hot": "尾砲過熱", "arc": "尾砲打不到前面", "no_focus": "先按「盯住」選一架敵機", "locking": "還在鎖定", "empty_lance": "長槍補充中", "no_lock": "先用準星掃過敵機", "no_spot": "準星要對著地面目標", "masked": "被山擋住了，等燕子繞過去", "empty": "導引彈補充中"}[st])


# ---------------------------------------------------------------- 畫面

func _draw() -> void:
	if sim == null or _btns.is_empty():
		return
	if map_open:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.05, 0.1, 0.45))
		_draw_map()
	else:
		if sim.qte.is_empty() and not view.rig.busy() and view.rig.shot != CameraRig.Shot.POD:
			_draw_helmet()
		_draw_targets()
		_draw_sight()
		_draw_radar()
		_draw_stage_dot()
		_draw_threats()
	_draw_orders()
	_box(_pause, PANEL, Color(1, 1, 1, 0.2))
	for i in 2:
		draw_rect(Rect2(_pause.position + Vector2(25 + i * 14, 19), Vector2(8, 26)), Color.WHITE)
	if sim.seat.flying():
		if sim.qte.is_empty():
			_draw_controls()
			_draw_gesture()
		else:
			_draw_qte()
	var y := 268.0 if _card_t > 0.0 else 226.0 if sim.rush != BattleSim.Rush.NONE else 196.0
	if not sim.qte.is_empty():
		pass
	elif _banner_t > 0.0:
		_text(Vector2(size.x * 0.5 - 400, y), _banner, 30, Color(_banner_c, minf(1.0, _banner_t)), HORIZONTAL_ALIGNMENT_CENTER, 800)
	elif _toast_t > 0.0:
		_text(Vector2(size.x * 0.5 - 400, y), toast, 24, Color(1, 1, 1, minf(1.0, _toast_t * 2.0)), HORIZONTAL_ALIGNMENT_CENTER, 800)
	if _tip_t > 0.0 and _card_t <= 0.0 and sim.qte.is_empty():
		var a := minf(1.0, _tip_t * 2.0)
		var w := _font.get_string_size(_tip, HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x + 50.0
		var r := Rect2(size.x * 0.5 - w * 0.5, size.y * 0.3, w, 54)
		_box(r, Color(0.02, 0.14, 0.3, 0.9 * a), Color(ALLY, a), 2.5)
		_text(r.position + Vector2(0, 36), _tip, 25, Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_CENTER, w)
	_draw_radio()


func _rim(p: Vector2) -> Vector2:
	var box := Rect2(Vector2.ZERO, size).grow(-70.0)
	var mid := size * 0.5
	var d := p - mid
	var k := minf(box.size.x * 0.5 / maxf(absf(d.x), 0.01), box.size.y * 0.5 / maxf(absf(d.y), 0.01))
	return mid + d * minf(k, 1.0)


## 世界座標轉到畫面：[位置, 是否在畫面外]。在背後時翻到對側邊緣
func _where(at: Vector3) -> Array:
	var local := view.cam.global_transform.affine_inverse() * at
	if view.cam.is_position_behind(at):
		return [_rim(size * 0.5 + Vector2(local.x, -local.y).normalized() * 4000.0), true]
	var p := view.cam.unproject_position(at)
	return [p, false] if Rect2(Vector2.ZERO, size).grow(-50.0).has_point(p) else [_rim(p), true]


## 命令：放大的卡片先講清楚，之後縮到上方只留一行
func _draw_orders() -> void:
	if sim.op == null:
		return
	var s := sim.op.stage()
	var mid := size.x * 0.5
	if _card_t > 0.0 and not _card.is_empty() and _card.type == "op_stage":
		var a := clampf(_card_t * 2.0, 0.0, 1.0) * clampf((5.5 - _card_t) * 5.0, 0.0, 1.0)
		var r := Rect2(mid - 360, 92, 720, 132)
		_box(r, Color(0.01, 0.05, 0.1, 0.86 * a), Color(FOE, a), 3.0)
		Portrait.draw(self, Rect2(r.position + Vector2(14, 16), Vector2(100, 100)), "高塔", true, 0)
		_text(r.position + Vector2(130, 38), "高塔　第 %d 項命令，共 %d 項" % [_card.index + 1, _card.total], 20, Color(ALLY, a))
		_text(r.position + Vector2(130, 80), _card.title, 36, Color(1, 1, 1, a))
		_text(r.position + Vector2(130, 114), _card.why, 20, Color(1, 1, 1, 0.85 * a))
	elif _done_t > 0.0:
		var a := minf(1.0, _done_t)
		_text(Vector2(mid - 400, 128), "完成　%s" % _card.get("title", ""), 38, Color(ALLY, a), HORIZONTAL_ALIGNMENT_CENTER, 800)
	# 常駐的一行：進度點、做什麼、還有多遠
	var n := sim.op.total()
	for i in n:
		var p := Vector2(mid + (i - (n - 1) * 0.5) * 30.0, 22)
		if i < sim.op.at or i == sim.op.at and s.get("done", false):
			draw_circle(p, 7.0, ALLY)
		elif i == sim.op.at:
			draw_circle(p, 8.0 + 1.5 * sin(_t * 5.0), FOE)
		else:
			draw_arc(p, 6.0, 0, TAU, 20, Color(1, 1, 1, 0.5), 2.0)
	if sim.op.over:
		_text(Vector2(mid - 400, 64), "全部完成，返航", 27, ALLY, HORIZONTAL_ALIGNMENT_CENTER, 800)
		return
	if s.is_empty():
		return
	var far: float = Vector2(s.pos.x - sim.seat.pos.x, s.pos.z - sim.seat.pos.z).length() / 1000.0
	var left := sim.op.targets().size()
	var more := ""
	if sim.op.ground_stage() and not sim.op.superior and not s.done:
		more = "　先搶空優，剩 %d 架" % sim.op.rivals().size() if sim.op.holding else "　前往目標"
	elif s.kind == "site" and left > 1:
		more = "　先清周圍防空，剩 %d" % (left - 1)
	elif s.kind in ["main", "line"]:
		more = "　剩 %d" % left
	elif s.kind == "air":
		var foes := 0
		for q: Squad in s.squads:
			foes += q.fighting().size()
		more = "　剩 %d 架" % foes
	elif s.kind == "occupy":
		more = "　已降落 %d/2" % sim.arrived
	_text(Vector2(mid - 400, 64), "%s　%.1f 公里%s" % [s.title, far, more], 26, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 800)
	if sim.mission.defend and sim.mission.kind != Theater.Kind.EVAC:
		_text(Vector2(mid - 400, 90), "防線 %d%%" % ceili(sim.front), 20, FOE if sim.front < 50.0 else Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 800)


## 只標真正要打的：這一項命令的目標、鎖住的、燕子指的
func _draw_targets() -> void:
	if view.rig.busy() or not sim.qte.is_empty():
		return
	var op := sim.op
	var laser := sim.crew.arm == SeatOps.Arm.LASER
	var g_who: Object = sim.crew.gesture.get("who")
	if op and not op.stage().is_empty() and not op.stage().done:
		var s := op.stage()
		if s.kind == "air":
			for q: Squad in s.squads:
				for f in q.fighting():
					_frame(view.pose(f, alpha), 13.0, FOE, "" if f != q.leader() else q.name, 2.0)
		else:
			var list := op.targets()
			for i in list.size():
				var g: Ground = list[i]
				var hold := op.guarded(g)
				_frame(g.pos, 20.0 if laser else 12.0, Color(FOE, 0.45 if hold else 1.0), g.name if i == 0 or g.asset else "", 3.0 if i == 0 else 2.0, g.hp / maxf(g.full, 1.0) if g.full > 0.0 and laser else -1.0)
			if list.is_empty() or sim.seat.pos.distance_to(s.pos) > 5200.0:
				_frame(s.pos, 26.0, FOE, "%.1f 公里" % (sim.seat.pos.distance_to(s.pos) / 1000.0), 3.0)
	for f in sim.fighters:
		if not f.flying() or f == sim.seat:
			continue
		var at := view.pose(f, alpha)
		if view.cam.is_position_behind(at) or at.distance_to(sim.seat.pos) > 6500.0:
			continue
		var p := view.cam.unproject_position(at)
		if f.team == 0:
			draw_circle(p, 3.0, Color(ALLY, 0.7))
			if f.squad == sim.seat.squad:
				_text(p + Vector2(-60, -14), f.nick, 16, Color(ALLY, 0.9), HORIZONTAL_ALIGNMENT_CENTER, 120)
		else:
			draw_colored_polygon([p + Vector2(-6, -20), p + Vector2(6, -20), p + Vector2(0, -12)], Color(FOE, 0.9))
			if f.boss > 0 or f.drift:
				_text(p + Vector2(-90, -28), f.callsign, 18, FOE, HORIZONTAL_ALIGNMENT_CENTER, 180)
	if g_who and (g_who.flying() if g_who is Fighter else g_who.alive()):      # 燕子指的目標：藍色大圈
		var w := _where(g_who.pos)
		draw_arc(w[0], 40.0 + 7.0 * sin(_t * 7.0), 0, TAU, 40, ALLY, 4.0)
		if w[1]:
			_arrow(w[0], (w[0] - size * 0.5).normalized(), 18.0, ALLY)


## 四角框；在畫面外就在邊緣放箭頭
func _frame(at: Vector3, s: float, c: Color, label: String, w := 2.0, hp := -1.0) -> void:
	var q := _where(at)
	var p: Vector2 = q[0]
	if q[1]:
		if label != "":
			_arrow(p, (p - size * 0.5).normalized(), 15.0, c)
			_text(p + Vector2(-100, 36 if p.y < size.y * 0.5 else -26), label, 18, c, HORIZONTAL_ALIGNMENT_CENTER, 200)
		return
	for k in 4:
		var d := Vector2(1 if k % 3 == 0 else -1, 1 if k < 2 else -1) * s
		draw_line(p + d, p + d - Vector2(signf(d.x) * s * 0.6, 0), c, w)
		draw_line(p + d, p + d - Vector2(0, signf(d.y) * s * 0.6), c, w)
	if label != "":
		_text(p + Vector2(-120, -s - 10), label, 19, c, HORIZONTAL_ALIGNMENT_CENTER, 240)
	if hp >= 0.0:
		draw_rect(Rect2(p + Vector2(-s, s + 6), Vector2(s * 2.0, 5)), Color(0, 0, 0, 0.5))
		draw_rect(Rect2(p + Vector2(-s, s + 6), Vector2(s * 2.0 * clampf(hp, 0.0, 1.0), 5)), c)


## 準星：每種武器長得完全不同，一眼就知道手上拿什麼
func _draw_sight() -> void:
	if view.rig.busy() or not sim.qte.is_empty():
		return
	var c := sim.crew
	var mid := size * 0.5
	if c.climbing:
		_draw_climb(c, mid)
		return
	_draw_focus(c)
	match c.arm:
		SeatOps.Arm.GUN:
			var on := c.gun_mark() != null
			var col := FOE if on else HUDC
			if not c.in_arc():
				_text(mid + Vector2(-300, 70), "尾砲打不到前方", 22, FOE, HORIZONTAL_ALIGNMENT_CENTER, 600)
				col = Color(1, 1, 1, 0.35)
			draw_circle(mid, 3.0, col)
			draw_arc(mid, 30.0, 0, TAU, 32, col, 3.0)
			for k in 4:
				var d := Vector2.from_angle(k * PI * 0.5)
				draw_line(mid + d * 38.0, mid + d * 58.0, col, 3.0)
			if c.heat > 0.05:
				draw_arc(mid, 46.0, PI * 0.5, PI * 0.5 + TAU * c.heat, 48, FOE if c.heat > 0.7 or c.jammed else Color(1, 1, 1, 0.7), 5.0)
		SeatOps.Arm.SWARM:
			var rad := size.y * 0.5 * tan(SeatOps.SWARM_CONE) / tan(deg_to_rad(view.cam.fov * 0.5))
			draw_arc(mid, rad, 0, TAU, 64, Color(HUDC, 0.5), 2.5)
			var slots := int(c.swarm_max())
			for i in slots:               # 圈上的刻度 = 有幾發，紅色 = 已鎖定幾個
				var d := Vector2.from_angle(-PI * 0.5 + TAU * i / slots)
				var col := FOE if i < c.locks.size() else (HUDC if i < int(c.swarm) else Color(1, 1, 1, 0.22))
				draw_line(mid + d * (rad + 6.0), mid + d * (rad + 22.0), col, 6.0)
			var seen := {}
			for l: Dictionary in c.locks:
				var w := _where(view.pose(l.who, alpha) if l.who is Fighter else l.who.pos)
				var k: int = seen.get(l.who, 0)
				seen[l.who] = k + 1
				draw_rect(Rect2(w[0] - Vector2.ONE * (24.0 + k * 7.0), Vector2.ONE * (48.0 + k * 14.0)), FOE, false, 3.0)
		SeatOps.Arm.LANCE:                # 長槍：大菱形，四角往中間收，收攏就是鎖定
			var k := c.lance_t / SeatOps.LANCE_LOCK
			var col := FOE if k >= 1.0 else HUDC
			var w: Array = _where(view.pose(c.focus, alpha) if c.focus is Fighter else c.focus.pos) if c.focus else [mid, false]
			var at: Vector2 = w[0] if not w[1] else mid
			var gap := lerpf(120.0, 34.0, k)
			for i in 4:
				var d := Vector2.from_angle(i * PI * 0.5)
				var n := d.orthogonal()
				draw_polyline([at + d * gap + n * 16.0, at + d * (gap + 16.0), at + d * gap - n * 16.0], col, 3.5)
			if k >= 1.0:
				_text(at + Vector2(-100, -72), "鎖定", 24, FOE, HORIZONTAL_ALIGNMENT_CENTER, 200)
			elif c.focus == null:
				_text(mid + Vector2(-300, 84), "按「盯住」選一架敵機", 22, HUDC, HORIZONTAL_ALIGNMENT_CENTER, 600)
		SeatOps.Arm.LASER:
			var on := c.spot != null
			var col := FOE if on else Color(1, 1, 1, 0.8)
			for k in 4:
				var d := Vector2.from_angle(k * PI * 0.5)
				draw_line(mid + d * 16.0, mid + d * 120.0, col, 2.5)
			draw_arc(mid, 46.0, 0, TAU, 40, col, 3.0)
			if on:
				_text(mid + Vector2(-200, 82), c.spot.name + ("（周圍防空還在）" if sim.op and sim.op.guarded(c.spot) else ""), 22, FOE, HORIZONTAL_ALIGNMENT_CENTER, 400)
			var m := sim.guiding()
			if m and m.ground:
				var t := m.pos.distance_to(m.ground.pos) / maxf(m.speed, 1.0)
				draw_arc(mid, 62.0, -PI * 0.5, -PI * 0.5 + TAU * sim._laser(m), 48, ALLY, 8.0)
				_text(mid + Vector2(-200, -84), "%.1f 秒後命中　%s" % [t, "壓住！" if c.spot == m.ground else "準星拉回目標！"], 24, ALLY if c.spot == m.ground else FOE, HORIZONTAL_ALIGNMENT_CENTER, 400)
	if c.masked and (c.locks.is_empty() if c.arm == SeatOps.Arm.SWARM else c.spot == null or c.arm == SeatOps.Arm.LANCE) and c.arm != SeatOps.Arm.GUN:
		_text(mid + Vector2(-200, 112), "被地形擋住", 22, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 400)
	if _hit_t > 0.0:                  # 命中：準星外跳出四條斜線
		for k in 4:
			var d := Vector2.from_angle(PI * 0.25 + k * PI * 0.5)
			draw_line(mid + d * 20.0, mid + d * 38.0, Color.WHITE, 4.0)
	if _kill_t > 0.0:
		_text(mid + Vector2(-250, 130), "擊毀　%s" % _kill, 28, Color(1, 1, 1, minf(1.0, _kill_t * 2.0)), HORIZONTAL_ALIGNMENT_CENTER, 500)


## 雷達上的任務位置
func _draw_stage_dot() -> void:
	if sim.op == null or sim.op.stage().is_empty():
		return
	var z := view.cam.global_basis.z
	var rot := Transform2D(-atan2(-z.x, z.z), Vector2.ZERO)
	var s := sim.op.stage()
	var d := rot * (Vector2(s.pos.x - sim.seat.pos.x, s.pos.z - sim.seat.pos.z) * RADAR_R / RADAR_RANGE)
	d = d.limit_length(RADAR_R - 9.0)
	draw_arc(_radar + d, 8.0 + 3.0 * sin(_t * 5.0), 0, TAU, 20, FOE, 3.0)


## 朝我們飛來的飛彈與咬在後面的敵機
func _draw_threats() -> void:
	var list := sim.missiles.filter(func(m: Missile) -> bool: return m.target == sim.seat)
	list.sort_custom(func(a: Missile, b: Missile) -> bool: return sim._time_to_hit(a) < sim._time_to_hit(b))
	for m: Missile in list.slice(0, 2):      # 只標最急的兩枚
		var t := sim._time_to_hit(m)
		var w := _where(view.missile_pos(m, alpha))
		var p: Vector2 = w[0]
		var near := clampf(1.0 - t / 7.0, 0.0, 1.0)
		if w[1]:
			_arrow(p, (p - size * 0.5).normalized(), 18.0 + 26.0 * near, Color(FOE, 0.5 + 0.5 * absf(sin(_t * (4.0 + 14.0 * near)))))
			_text(p + Vector2(-80, 46 if p.y < size.y * 0.5 else -38), "飛彈", 20, FOE, HORIZONTAL_ALIGNMENT_CENTER, 160)
		else:
			draw_arc(p, 16.0 + 40.0 * (1.0 - near), 0, TAU, 28, FOE, 2.0 + 4.0 * near)
			_text(p + Vector2(-80, -36), "飛彈 %.1f" % t, 20, FOE, HORIZONTAL_ALIGNMENT_CENTER, 160)


func _disc(p: Vector2, r: float, label: String, sub: String, ready: bool, c: Color) -> void:
	draw_circle(p, r, Color(c, 0.34 if ready else 0.12))
	draw_arc(p, r, 0, TAU, 48, Color(c, 0.95 if ready else 0.35), 3.0)
	_text(p + Vector2(-r, 8.0 if sub == "" else 0.0), label, 24, Color(1, 1, 1, 1.0 if ready else 0.5), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0)
	if sub != "":
		_text(p + Vector2(-r, 26), sub, 19, Color(1, 1, 1, 0.9 if ready else 0.5), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0)


## 頭盔上的飛行資料：俯仰梯和機頭標記對準真實方向，速度、高度、航向固定在視野裡
func _draw_helmet() -> void:
	_pilot.cam = view.cam
	var f := sim.seat
	var nose := -view.plane_basis(f, alpha).z
	var mid := Vector2(size.x * 0.5, size.y * 0.52)
	_pilot._ladder(f, nose)
	_pilot._tape(mid + Vector2(-330, 0), -1.0, f.speed * 3.6, 100.0, 0.34, f.speed < BattleSim.LOW_ENERGY)
	_pilot._tape(mid + Vector2(330, 0), 1.0, f.pos.y, 200.0, 0.17, false)
	var g := 1.0 + f.turn_accel.length() / maxf(f.speed, 1.0) / BattleSim.TURN_RATE * 8.0
	_text(mid + Vector2(-420, 146), "G %.1f" % g, 20, WARN if g > 7.0 else HUDC)
	if not view.rig._pilot_ahead():      # 沒在看正前方：標出機頭在哪個方向
		var w := _where(view.cam.global_position + nose * 2000.0)
		if w[1]:
			_arrow(w[0], (w[0] - size * 0.5).normalized(), 12.0, Color(HUDC, 0.8))
			_text(w[0] + Vector2(-50, 34 if w[0].y < size.y * 0.5 else -22), "機頭", 17, HUDC, HORIZONTAL_ALIGNMENT_CENTER, 100)


## 盯住的目標：框、距離、接近率，加上目前武器的提前量
func _draw_focus(c: SeatOps) -> void:
	var o := c.focus
	if o == null:
		return
	var at: Vector3 = view.pose(o, alpha) if o is Fighter else o.pos
	var label: String = o.callsign if o is Fighter else o.name
	_frame(at, 30.0, FOE, label, 3.5, o.hp / (o.max_hp if o is Fighter else maxf(o.full, 1.0)))
	var w := _where(at)
	if w[1]:
		return
	var d: float = o.pos.distance_to(sim.seat.pos)
	var close: float = (sim.seat.vel() - o.vel()).dot(sim.seat.pos.direction_to(o.pos)) * 3.6
	_text(w[0] + Vector2(40, 2), "%.1f 公里" % (d / 1000.0), 19, HUDC)
	_text(w[0] + Vector2(40, 24), "%s %d" % ["接近" if close > 0.0 else "遠離", absi(int(close))], 17, Color(HUDC, 0.8))
	if c.arm == SeatOps.Arm.LASER:
		return
	var p := view.cam.global_position + c.lead_for(o) * d      # 提前量：武器飛到時，目標會在這裡
	if view.cam.is_position_behind(p):
		return
	var q := view.cam.unproject_position(p)
	var reach: float = [SeatOps.GUN_RANGE, SeatOps.SWARM_RANGE, SeatOps.LASER_RANGE, SeatOps.LANCE_RANGE][c.arm]
	var ok := d < reach and (c.arm != SeatOps.Arm.GUN or c.in_arc())
	var col := FOE if ok else Color(HUDC, 0.55)
	if q.distance_to(w[0]) > 14.0:
		draw_line(w[0], q, Color(col, 0.5), 2.0)
	draw_arc(q, 13.0, 0, TAU, 24, Color(0, 0.05, 0.02, 0.6), 6.0)
	draw_arc(q, 13.0, 0, TAU, 24, col, 3.0)
	draw_circle(q, 3.0, col)
	# 射程環：剩多少圓弧就是還差多遠進入射程
	draw_arc(q, 20.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(d / reach, 0.0, 1.0), 32, Color(col, 0.8), 2.5)
	_text(q + Vector2(-60, 44), "%.1f 秒" % c.flight_time(o) if ok else "射程外", 16, col, HORIZONTAL_ALIGNMENT_CENTER, 120)


## 燕子拉起時：一次鎖住好幾個地面目標
func _draw_climb(c: SeatOps, mid: Vector2) -> void:
	var rad := size.y * 0.5 * tan(0.24) / tan(deg_to_rad(view.cam.fov * 0.5))
	draw_arc(mid, rad, 0, TAU, 72, Color(HUDC, 0.55), 3.0)
	var left := clampf(1.0 - sim.rush_t / BattleSim.CLIMB_TIME, 0.0, 1.0)
	draw_arc(mid, rad + 14.0, -PI * 0.5, -PI * 0.5 + TAU * left, 72, FOE if left < 0.3 else ALLY, 7.0)
	var seen := {}
	for g: Ground in c.climb:
		seen[g] = seen.get(g, 0) + 1
	for g: Ground in seen:
		var w := _where(g.pos)
		draw_rect(Rect2(w[0] - Vector2.ONE * 24.0, Vector2.ONE * 48.0), FOE, false, 3.5)
		_text(w[0] + Vector2(-60, -32), "%s%s" % [g.name, " ×%d" % seen[g] if seen[g] > 1 else ""], 18, FOE, HORIZONTAL_ALIGNMENT_CENTER, 120)
	_text(mid + Vector2(-300, rad + 50.0), "鎖定 %d/%d　按發射全部投下" % [c.climb.size(), SeatOps.CLIMB_MAX], 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 600)


## 慢動作：畫面只剩威脅和你要做的事
func _draw_qte() -> void:
	var q := sim.qte
	var mid := size * 0.5
	var left := clampf(q.t / q.full, 0.0, 1.0)
	for i in 5:                       # 四周壓暗，視線集中到威脅
		draw_rect(Rect2(Vector2.ZERO, size).grow(-i * 26.0), Color(0.25, 0.0, 0.0, 0.16), false, 52.0)
	var at: Vector3 = view.missile_pos(q.who, alpha) if q.who is Missile else view.pose(q.who, alpha)
	var w := _where(at)
	var p: Vector2 = w[0]
	if q.kind == "tap":
		var big := 46.0 + 110.0 * left
		draw_circle(p, 46.0, Color(FOE, 0.28))
		draw_arc(p, 46.0, 0, TAU, 48, FOE, 4.0)
		draw_arc(p, big, 0, TAU, 64, Color.WHITE, 5.0)
		_text(Vector2(mid.x - 400, size.y * 0.24), "飛彈！點一下打掉它" if q.who is Missile else "咬在後面！連點 %d 下" % q.need, 40, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 800)
	else:
		draw_arc(p, 40.0, 0, TAU, 40, FOE, 4.0)
		var d: Vector2 = q.dir
		var go := fmod(_t * 1.6, 1.0)
		for i in 3:
			_arrow(mid + d * (40.0 + i * 64.0 + go * 30.0), d, 34.0, Color(ALLY, clampf(1.0 - absf(i * 0.34 - go), 0.25, 1.0)))
		_text(Vector2(mid.x - 400, size.y * 0.24), "飛彈！往%s滑，放熱焰彈" % {Vector2.LEFT: "左", Vector2.RIGHT: "右", Vector2.DOWN: "下"}[d], 40, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 800)
	var bar := Rect2(mid.x - 180, size.y * 0.24 + 18.0, 360, 9)
	draw_rect(bar, Color(0, 0, 0, 0.6))
	draw_rect(Rect2(bar.position, Vector2(360.0 * left, 9)), FOE if left < 0.35 else Color.WHITE)


func _draw_controls() -> void:
	var c := sim.crew
	var rushing := sim.rush != BattleSim.Rush.NONE
	if _zap > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.6, 0.85, 1.0, _zap * 0.5))
	# 左手：盯住、熱焰彈、信任
	_disc(_lock, LOCK_R, "盯住", "換下一個" if c.focus else "選目標", true, FOE if c.focus else ALLY)
	if c.focus:
		_disc(_free_btn, 38.0, "放開", "", true, Color.WHITE)
	_disc(_flare, 52.0, "熱焰彈", str(int(c.flares)), c.flares >= 1.0, FOE if c.gesture.get("kind", "") == "flare" and fmod(_t, 0.4) < 0.25 else ALLY)
	var full := sim.sync >= 100.0 and not rushing
	if full:
		draw_circle(_fist, 52.0 + 5.0 * sin(_t * 6.0), Color(ALLY, 0.35))
	draw_circle(_fist, 44.0, Color(0.02, 0.1, 0.18, 0.5))
	draw_arc(_fist, 44.0, -PI * 0.5, -PI * 0.5 + TAU * (1.0 if rushing else sim.sync / 100.0), 56, FOE if rushing else ALLY, 7.0)
	_text(_fist + Vector2(-50, 8), "碰拳" if full else "全攻擊" if rushing else "信任", 21, Color.WHITE if full or rushing else Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_CENTER, 100)
	if rushing:
		_text(Vector2(size.x * 0.5 - 400, 156), _phase, 34 if _phase_t > 0.0 else 24, ALLY, HORIZONTAL_ALIGNMENT_CENTER, 800)
	# 視角切換
	_box(_cam, PANEL, Color(1, 1, 1, 0.3))
	_text(_cam.position + Vector2(0, 40), "座艙" if view.rig.third else "機外", 23, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, _cam.size.x)
	# 右側武器選單：頭盔顯示器的一部分，只有線條和字
	for i in 4:
		var k: int = ROWS[i]
		var now: bool = c.arm == k and not c.climbing
		var off := k == SeatOps.Arm.LASER and not c.can_ground()
		var flash := c.hint == k and fmod(_t, 0.7) < 0.42
		var col := FOE if flash else Color(HUDC, 0.28) if off else Color.WHITE if now else HUDC
		var q := _tabs[i]
		draw_rect(q, Color(0.0, 0.1, 0.05, 0.62 if now else 0.3))
		if now:
			draw_rect(q, col, false, 2.5)
			draw_colored_polygon([q.position + Vector2(-16, 14), q.position + Vector2(-4, 25), q.position + Vector2(-16, 36)], col)
		else:
			draw_line(q.position + Vector2(0, q.size.y), q.end, Color(col, 0.4), 1.5)
		_text(q.position + Vector2(12, 33), SeatOps.ARM_NAMES[k], 23, col)
		if off:
			_text(q.position + Vector2(96, 33), "需要空優", 18, col, HORIZONTAL_ALIGNMENT_RIGHT, 114)
			continue
		if k == SeatOps.Arm.GUN:
			var bar := Rect2(q.position + Vector2(104, 21), Vector2(104, 9))
			draw_rect(bar, Color(0, 0, 0, 0.5))
			draw_rect(Rect2(bar.position, Vector2(104.0 * (1.0 - c.heat), 9)), FOE if c.jammed or c.heat > 0.7 else col)
		else:
			var n: float = {SeatOps.Arm.SWARM: c.swarm, SeatOps.Arm.LANCE: c.lances, SeatOps.Arm.LASER: c.bombs}[k]
			var top: int = int({SeatOps.Arm.SWARM: c.swarm_max(), SeatOps.Arm.LANCE: c.lance_max(), SeatOps.Arm.LASER: c.bomb_max()}[k])
			var step := minf(16.0, 104.0 / top)
			for j in top:             # 一格一發，正在補的那一格慢慢長高
				var fill := clampf(n - j, 0.0, 1.0)
				var cell := Rect2(q.end.x - 12.0 - (top - j) * step, q.position.y + 15.0, step - 4.0, 20)
				draw_rect(cell, Color(col, 0.25))
				draw_rect(Rect2(cell.position + Vector2(0, 20.0 * (1.0 - fill)), Vector2(cell.size.x, 20.0 * fill)), Color(col, 1.0 if fill >= 1.0 else 0.5))
	var ready: bool = not c.climb.is_empty() if c.climbing else [not c.jammed and c.in_arc(), not c.locks.is_empty(), c.spot != null and c.bombs >= 1.0, c.lance_t >= SeatOps.LANCE_LOCK and c.lances >= 1.0][c.arm]
	var sub: String = "鎖定 %d" % c.climb.size() if c.climbing else ["按住", "鎖定 %d" % c.locks.size(), "就緒" if ready else "對準目標", "就緒" if ready else "鎖定中" if c.lance_t > 0.0 else "盯住目標"][c.arm]
	_disc(_fire, 84.0 + (6.0 if _fire_t > 0.0 or c.trigger else 0.0), "發射", sub, ready, FOE if ready else ALLY)
	# 座機狀況：只在受傷時出現
	var hp := sim.seat.hp / sim.seat.max_hp
	if hp < 0.7:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.8, 0.05, 0.0, (0.7 - hp) * 0.16 * (1.0 + 0.5 * sin(_t * 4.0))))


## 燕子的手勢與他正在等你做的事
func _draw_gesture() -> void:
	var g := sim.crew.gesture
	var y := size.y * 0.5 - 172.0
	if _gest_t > 0.0 and _card_t <= 0.0 and _banner_t <= 0.0 and _toast_t <= 0.0:
		_text(Vector2(size.x * 0.5 - 400, y), _gest, 25, Color(_gest_c, minf(1.0, _gest_t * 2.0)), HORIZONTAL_ALIGNMENT_CENTER, 800)
	if not g.is_empty():
		var w := 180.0
		var r := Rect2(size.x * 0.5 - w * 0.5, y + 12, w, 5)
		draw_rect(r, Color(0, 0, 0, 0.5))
		draw_rect(Rect2(r.position, Vector2(w * clampf(g.t / g.full, 0.0, 1.0), 5)), ALLY)


func _draw_radio() -> void:
	if _log.is_empty() or _line_t <= -2.0 or _card_t > 0.0:
		return
	var keep := _radar                # 父類別用雷達和按鈕決定字幕範圍，這裡改成左盤到右鍵之間
	_radar = Vector2(_flare.x - RADAR_R + 54.0, _radar.y)
	_btns[0].position.x = _fire.x - 104.0
	super()
	_radar = keep
