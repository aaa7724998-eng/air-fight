class_name CopilotHud
extends Hud
## 後座武器官的介面。三件事永遠看得到，而且只有這三件：
##   上方：總部現在要我們做什麼（第幾項、做什麼、還有多遠）
##   右手：三種武器和發射；左手：對燕子喊話和熱焰彈
##   中央：目前武器的準星
## 拖曳畫面任何地方 = 移動準星。支援多點觸控；沒有觸控時用滑鼠。

const PAD_R := 98.0
const TELLS := ["attack", "right", "steady", "left"]
const TELL_NAMES := ["去打它", "右閃", "穩住", "左閃"]
const ARM_HELP := ["按住發射　打追兵和飛彈", "準星掃過敵機就會鎖住，按發射全部射出", "把準星放在目標上發射，命中前別移開"]

var _pad := Vector2.ZERO
var _fire := Vector2.ZERO
var _flare := Vector2.ZERO
var _tabs: Array[Vector2] = []
var _flip := Vector2.ZERO
var _rage := Rect2()
var _fingers := {}            ## 手指編號 -> {"what", "from"}
var _pad_hit := -1            ## 剛喊的方向，閃一下
var _pad_t := 0.0
var _fire_t := 0.0
var _hit_t := 0.0
var _pick_t := 0.0            ## 剛自己選了武器，幾秒內不搶鏡頭
var _kill := ""               ## 剛剛打掉的東西
var _kill_t := 0.0
var _card := {}               ## 總部剛下的命令，放大顯示幾秒
var _card_t := 0.0
var _done_t := 0.0
var _gest := ""               ## 燕子手勢的字幕
var _gest_t := 0.0
var _gest_c := Color.WHITE
var teach := false            ## 頭幾場：第一次遇到狀況時教一次怎麼做
var _tip := ""
var _tip_t := 0.0
var _taught := {}


func setup(battle: BattleSim, v: BattleView) -> void:
	super(battle, v)
	view.rig.back_seat = true
	view.rig.follow = sim.seat
	view.rig.subject = sim.seat
	view.rig.look_to(sim.seat.fwd())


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
				if sim.crew.arm == SeatOps.Arm.GUN or e.kind == "air":
					sim.crew.choose(SeatOps.Arm.SWARM)
				view.rig.look_to(sim.seat.pos.direction_to(e.pos))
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
		"unleash": show_banner("武器全開！", ALLY)
		"hunters": show_toast("截擊機從後面上來了！")


## 玩家手上沒在忙，才可以幫他轉鏡頭
func _free() -> bool:
	return _fingers.is_empty() and view.rig._idle_t > 1.6 and _pick_t <= 0.0 and sim.guiding() == null and not sim.crew.trigger


func _on_gesture(e: Dictionary) -> void:
	_gest_t = 3.2
	_gest_c = ALLY
	match e.kind:
		"rear":
			_gest = "燕子用拇指比了比後面：顧好後方"
			if _free():
				sim.crew.choose(SeatOps.Arm.GUN)
				view.rig.look_to(sim.seat.pos.direction_to(e.at))
		"point":
			_gest = "燕子伸手指了一個目標：打那個"
			if _free():
				view.rig.look_to(sim.seat.pos.direction_to(e.at))
		"flare": _gest = "燕子張開手掌：快放熱焰彈！"
		"fist":
			_gest = "燕子把拳頭伸到後面，跟你碰了一下"
			_gest_t = 2.4
		"nod":
			_gest = "燕子點頭"
			_gest_t = 1.2
		"shake":
			_gest = "燕子搖頭"
			_gest_t = 1.2


## 打掉一個之後，準星自動帶到下一個（手指正在拖的時候不搶）
func _advance() -> void:
	# 飛機自己做大動作把尾砲帶出射界時，幫玩家轉回後方
	if sim.crew.arm == SeatOps.Arm.GUN and not sim.crew.in_arc() and view.rig._idle_t > 0.5 and view.rig._glide_t <= 0.0:
		view.rig.look_to(-sim.seat.fwd())
		return
	if sim.crew.arm != SeatOps.Arm.LASER or sim.crew.spot or sim.guiding() or view.rig._idle_t < 0.7 or view.rig._glide_t > 0.0:
		return
	var t := _target()
	if t and t.pos.distance_to(sim.seat.pos) < SeatOps.LASER_RANGE and sim.crew.aim.angle_to(t.pos - sim.crew.eye) > 0.03:
		view.rig.look_to(t.pos - sim.crew.eye)


func tick(real: float, a: float) -> void:
	_advance()
	_pad_t -= real
	_pick_t -= real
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
	_pad = Vector2(m.x + PAD_R + 6.0, size.y - PAD_R - 18.0)
	_flare = Vector2(m.x + PAD_R * 2.0 + 72.0, size.y - 74.0)
	_fire = Vector2(size.x - m.y - 104.0, size.y - 110.0)
	_tabs = [Vector2(size.x - m.y - 262.0, size.y - 64.0), Vector2(size.x - m.y - 246.0, size.y - 184.0), Vector2(size.x - m.y - 138.0, size.y - 270.0)]
	_flip = Vector2(size.x - m.y - 44.0, size.y - 318.0)
	_radar = Vector2(m.x + RADAR_R - 10.0, RADAR_R + 8.0)
	_rage = Rect2(size.x * 0.5 - 150.0, size.y - 196.0, 300, 62)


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
	if say_.call("role", "燕子負責飛，也會自己開火。你有另一套武器，照上面的命令打"):
		return
	if say_.call("look", "拖曳畫面移動準星。右邊三個圓是武器，亮起來的是現在最適合的"):
		return
	if c.arm == SeatOps.Arm.SWARM and not c.locks.is_empty() and say_.call("swarm", "蜂群：準星掃過的敵機會被框住。框越多越好，再按一次「發射」全部射出，後方的也打得到"):
		return
	if c.hint == SeatOps.Arm.GUN and say_.call("gun", "後面有人！按「尾砲」轉身，按住「發射」。飛來的飛彈也打得掉", 2.5):
		return
	if c.hint == SeatOps.Arm.LASER and say_.call("laser", "到據點了。按「導引彈」，準星放在紅框上發射。先清掉周圍防空，中間的主體才打得動"):
		return
	if c.arm == SeatOps.Arm.LASER and sim.guiding() and say_.call("hold", "命中前準星別移開，壓得越穩越痛。飛彈會自己補充，不用省"):
		return
	if sim.seat.in_danger() and _taught.has("gun") and say_.call("tell", "左下是對燕子喊話：喊左閃、右閃，他會照做；「穩住」讓他平飛給你瞄準"):
		return
	if not c.gesture.is_empty() and say_.call("gest", "燕子不說話，但會比手勢。照他比的做，默契會增加"):
		return
	if sim.sync >= 100.0 and say_.call("rage", "默契滿了！按「燕子，交給你了」，幾秒內武器無限"):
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
	var what := "look"
	if sim.sync >= 100.0 and sim.rage_t <= 0.0 and _rage.grow(8).has_point(p):
		sim.unleash()
		return
	for i in 3:
		if p.distance_to(_tabs[i]) < 60.0:
			_pick_arm(i)
			what = "tab"
	if what != "tab":
		if p.distance_to(_fire) < 104.0:
			what = "fire"
			_shoot()
		elif p.distance_to(_flip) < 44.0:
			what = "flip"
			view.rig.turn_around()
			if sim.crew.arm == SeatOps.Arm.GUN and view.rig.seat_rear():      # 尾砲打不到前面，順手換成蜂群
				sim.crew.choose(SeatOps.Arm.SWARM)
		elif p.distance_to(_flare) < 60.0:
			what = "flare"
			if not sim.crew.flare():
				show_toast("熱焰彈補充中")
		elif p.distance_to(_pad) < PAD_R + 20.0:
			what = "pad"
			var d := p - _pad
			_pad_hit = (1 if d.x > 0.0 else 3) if absf(d.x) > absf(d.y) else (2 if d.y > 0.0 else 0)
			_pad_t = 0.5
			sim.crew.tell(TELLS[_pad_hit])
	_fingers[id] = {"what": what, "from": p}


## 拖曳：準星。按著發射的那根手指也能拖，單手就能邊射邊瞄
func _move(id: int, rel: Vector2) -> void:
	if _fingers.has(id) and _fingers[id].what in ["look", "fire"]:
		view.rig.aim_drag(rel)


func _up(id: int) -> void:
	if not _fingers.has(id):
		return
	if _fingers[id].what == "fire":
		sim.crew.trigger = false
	_fingers.erase(id)


## 換武器時鏡頭自動轉到該看的地方，不用自己找
func _pick_arm(i: int) -> void:
	var c := sim.crew
	c.choose(i as SeatOps.Arm)
	_pick_t = 4.0
	var to := Vector3.ZERO
	match i:
		SeatOps.Arm.GUN:
			to = -sim.seat.fwd() + Vector3.UP * 0.05
			var best := 2600.0
			for f in sim.fighters:
				if f.team == 1 and f.flying() and f.pos.distance_to(sim.seat.pos) < best and (-sim.seat.fwd()).angle_to(f.pos - sim.seat.pos) < 1.0:
					best = f.pos.distance_to(sim.seat.pos)
					to = f.pos - sim.seat.pos
		SeatOps.Arm.SWARM:
			to = sim.seat.fwd()
			var best := SeatOps.SWARM_RANGE
			for f in sim.fighters:
				if f.team == 1 and f.flying() and f.pos.distance_to(sim.seat.pos) < best:
					best = f.pos.distance_to(sim.seat.pos)
					to = f.pos - sim.seat.pos
		SeatOps.Arm.LASER:
			var t := _target()
			to = (t.pos if t else (sim.op.stage().pos if sim.op and not sim.op.stage().is_empty() else Terrain.BASE)) - sim.seat.pos
	view.rig.look_to(to)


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
		show_toast({"hot": "尾砲過熱", "arc": "尾砲打不到前面，按「回頭」", "no_lock": "先用準星掃過敵機", "no_spot": "準星要對著地面目標", "masked": "被山擋住了，等燕子繞過去", "empty": "導引彈補充中"}[st])


# ---------------------------------------------------------------- 畫面

func _draw() -> void:
	if sim == null or _btns.is_empty():
		return
	if map_open:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.05, 0.1, 0.45))
		_draw_map()
	else:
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
		_draw_controls()
		_draw_gesture()
	if _banner_t > 0.0:
		_text(Vector2(size.x * 0.5 - 400, 196), _banner, 30, Color(_banner_c, minf(1.0, _banner_t)), HORIZONTAL_ALIGNMENT_CENTER, 800)
	elif _toast_t > 0.0:
		_text(Vector2(size.x * 0.5 - 400, 196), toast, 24, Color(1, 1, 1, minf(1.0, _toast_t * 2.0)), HORIZONTAL_ALIGNMENT_CENTER, 800)
	if _tip_t > 0.0 and _card_t <= 0.0:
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
	if s.kind == "site" and left > 1:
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
	if view.rig._dive > 0.3 and view.rig.in_cockpit():      # 正低頭看螢幕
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
	if view.rig.busy():
		return
	var c := sim.crew
	var mid := size * 0.5
	match c.arm:
		SeatOps.Arm.GUN:
			var on := c.gun_mark() != null
			var col := FOE if on else ALLY
			if not c.in_arc():
				_text(mid + Vector2(-300, 70), "尾砲打不到這裡，按「回頭」", 24, FOE, HORIZONTAL_ALIGNMENT_CENTER, 600)
				col = Color(1, 1, 1, 0.35)
			draw_circle(mid, 3.0, col)
			draw_arc(mid, 30.0, 0, TAU, 32, col, 3.0)
			for k in 4:
				var d := Vector2.from_angle(k * PI * 0.5)
				draw_line(mid + d * 38.0, mid + d * 58.0, col, 3.0)
			if c.heat > 0.05:
				draw_arc(mid, 46.0, PI * 0.5, PI * 0.5 + TAU * c.heat, 48, FOE if c.heat > 0.7 or c.jammed else Color(1, 1, 1, 0.7), 5.0)
			var mark := c.gun_mark()
			if mark is Fighter:
				var at := view.cam.global_position + c.lead(mark).normalized() * 600.0
				if not view.cam.is_position_behind(at):
					draw_arc(view.cam.unproject_position(at), 9.0, 0, TAU, 16, FOE, 2.5)
		SeatOps.Arm.SWARM:
			var rad := size.y * 0.5 * tan(SeatOps.SWARM_CONE) / tan(deg_to_rad(view.cam.fov * 0.5))
			draw_arc(mid, rad, 0, TAU, 64, Color(ALLY, 0.55), 2.5)
			var slots := int(c.swarm_max())
			for i in slots:               # 圈上的刻度 = 有幾發，紅色 = 已鎖定幾個
				var d := Vector2.from_angle(-PI * 0.5 + TAU * i / slots)
				var col := FOE if i < c.locks.size() else (ALLY if i < int(c.swarm) else Color(1, 1, 1, 0.22))
				draw_line(mid + d * (rad + 6.0), mid + d * (rad + 22.0), col, 6.0)
			var seen := {}
			for l: Dictionary in c.locks:
				var w := _where(view.pose(l.who, alpha) if l.who is Fighter else l.who.pos)
				var k: int = seen.get(l.who, 0)
				seen[l.who] = k + 1
				draw_rect(Rect2(w[0] - Vector2.ONE * (18.0 + k * 7.0), Vector2.ONE * (36.0 + k * 14.0)), FOE, false, 3.0)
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
	if c.masked and (c.locks.is_empty() if c.arm == SeatOps.Arm.SWARM else c.spot == null) and c.arm != SeatOps.Arm.GUN:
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


func _draw_controls() -> void:
	var c := sim.crew
	# 左手：對燕子喊話
	draw_circle(_pad, PAD_R, Color(0.02, 0.1, 0.18, 0.45))
	draw_arc(_pad, PAD_R, 0, TAU, 56, Color(ALLY, 0.7), 2.5)
	_text(_pad + Vector2(-60, 8), "燕子", 22, Color(ALLY, 0.9), HORIZONTAL_ALIGNMENT_CENTER, 120)
	var soon := false
	for m in sim.missiles:
		soon = soon or m.target == sim.seat and sim._time_to_hit(m) < 2.0
	for i in 4:
		var d: Vector2 = [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT][i]
		var hot := _pad_t > 0.0 and _pad_hit == i or soon and i % 2 == 1 and fmod(_t, 0.3) < 0.18
		var q := _pad + d * (60.0 if i % 2 == 0 else 62.0)
		_arrow(q + d * 24.0, d, 13.0, Color.WHITE if hot else Color(ALLY, 0.85))
		_text(q + Vector2(-50, 7), TELL_NAMES[i], 20, Color.WHITE if hot else Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 100)
	_disc(_flare, 52.0, "熱焰彈", str(int(c.flares)), c.flares >= 1.0, FOE if c.gesture.get("kind", "") == "flare" and fmod(_t, 0.4) < 0.25 else ALLY)
	# 右手：武器
	for i in 3:
		var now: bool = c.arm == i
		var flash := c.hint == i and fmod(_t, 0.7) < 0.42
		var left: float = [1.0 - c.heat, c.swarm / c.swarm_max(), c.bombs / c.bomb_max()][i]
		var sub: String = ["過熱" if c.jammed else "", str(int(c.swarm)), str(int(c.bombs))][i]
		if now:
			draw_circle(_tabs[i], 56.0, Color(ALLY, 0.25))
		_disc(_tabs[i], 48.0, SeatOps.ARM_NAMES[i], sub, true, FOE if flash else ALLY)
		draw_arc(_tabs[i], 54.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(left, 0.0, 1.0), 40, FOE if flash else Color.WHITE if now else Color(ALLY, 0.8), 6.0 if now else 4.0)
	var ready: bool = [not c.jammed and c.in_arc(), not c.locks.is_empty(), c.spot != null and c.bombs >= 1.0][c.arm]
	_disc(_fire, 84.0 + (6.0 if _fire_t > 0.0 or c.trigger else 0.0), "發射", ["按住", "鎖定 %d" % c.locks.size(), "就緒" if ready else "對準目標"][c.arm], ready, FOE if ready else ALLY)
	draw_arc(_fire, 97.0, -PI * 0.5, -PI * 0.5 + TAU * sim.sync / 100.0, 56, Color(ALLY, 0.95), 6.0)      # 外圈 = 和燕子的默契
	_disc(_flip, 36.0, "回頭", "", true, ALLY)
	# 座機狀況：只在受傷時出現
	var hp := sim.seat.hp / sim.seat.max_hp
	if hp < 0.7:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.8, 0.05, 0.0, (0.7 - hp) * 0.16 * (1.0 + 0.5 * sin(_t * 4.0))))
	if sim.sync >= 100.0 and sim.rage_t <= 0.0:
		draw_rect(_rage.grow(4.0 + 3.0 * sin(_t * 6.0)), Color(ALLY, 0.25))
		_box(_rage, Color(0.03, 0.2, 0.42, 0.92), ALLY, 3.0)
		_text(_rage.position + Vector2(0, 42), "燕子，交給你了", 30, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, _rage.size.x)


## 燕子的手勢與他正在等你做的事
func _draw_gesture() -> void:
	var g := sim.crew.gesture
	var y := size.y * 0.5 - 172.0
	if _gest_t > 0.0 and _card_t <= 0.0:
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
	_btns[0].position.x = _tabs[0].x - 54.0
	super()
	_radar = keep
