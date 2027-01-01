class_name CopilotHud
extends Hud
## 副駕介面。左手：喊閃避方向；右手：發射、熱焰彈、干擾。點敵人或設施 = 標定，拖曳 = 轉頭看。
## 對地飛彈飛行時畫面切到導引莢艙，拖曳讓準星壓住目標。默契滿了可以「交給你了」。
## 支援多點觸控；沒有觸控時用滑鼠。

const PAD_R := 104.0
const DIRS := [Vector2(0, 1), Vector2(1, 0.15), Vector2(0, -0.8), Vector2(-1, 0.15)]      ## 上、右、下、左（機身座標）

var _pad := Vector2.ZERO
var _fire := Vector2.ZERO
var _flare := Vector2.ZERO
var _jam := Vector2.ZERO
var _next := Vector2.ZERO
var _rage := Rect2()
var _fingers := {}            ## 手指編號 -> {"what", "from", "moved"}
var _pad_hit := -1            ## 剛喊的方向，閃一下
var _pad_t := 0.0
var _verdict := ""
var _verdict_t := 0.0
var _fire_t := 0.0
var _holding_jam := false
var teach := false             ## 頭幾場：第一次遇到狀況時教一次怎麼做
var _tip := ""
var _tip_t := 0.0
var _taught := {}


func setup(battle: BattleSim, v: BattleView) -> void:
	super(battle, v)
	view.rig.back_seat = true
	view.rig.follow = sim.seat
	view.rig.subject = sim.seat


func handle(e: Dictionary) -> void:
	super(e)
	match e.type:
		"called":
			_verdict = {"good": "甩掉了！", "early": "太早了", "late": "沒躲掉", "none": ""}[e.verdict]
			_verdict_t = 1.1
		"jam_hot": show_toast("干擾器過熱，冷卻中")
		"unleash": show_banner("交給你了——點出目標，最多六個", ALLY)
		"released": show_banner("燕子：「是。」", ALLY)


func tick(real: float, a: float) -> void:
	_pad_t -= real
	_verdict_t -= real
	_fire_t -= real
	sim.set_jam(_holding_jam)
	_tip_t -= real
	if teach:
		_teach()
	super(real, a)


func _layout() -> void:
	super()
	var m := safe_margins(self)
	_rows.clear()                 # 副駕不下令，沒有編隊列
	_pad = Vector2(m.x + PAD_R + 6.0, size.y - PAD_R - 18.0)
	_fire = Vector2(size.x - m.y - 92.0, size.y - 104.0)
	_flare = Vector2(size.x - m.y - 258.0, size.y - 84.0)
	_jam = Vector2(size.x - m.y - 226.0, size.y - 226.0)
	_next = Vector2(size.x - m.y - 76.0, size.y - 262.0)
	_radar = Vector2(m.x + RADAR_R - 10.0, RADAR_R + 8.0)
	_rage = Rect2(size.x * 0.5 - 150.0, size.y - 262.0, 300, 62)


## 一次只教一件事，而且在真正需要的那一刻才教
func _teach() -> void:
	if _tip_t > 0.0 or not sim.seat.flying():
		return
	var soon := INF
	for m in sim.missiles:
		if m.target == sim.seat:
			soon = minf(soon, sim._time_to_hit(m))
	var say_ := func(key: String, text: String, slow := 0.0) -> bool:
		if _taught.has(key):
			return false
		_taught[key] = true
		_tip = text
		_tip_t = 5.5
		view.rig.slow_t = slow
		return true
	if soon < 2.3 and say_.call("dodge", "飛彈來了！紅圈縮到左邊的盤子時，按任何一個方向喊閃避", 3.5):
		return
	if soon > 2.5 and soon < 6.0 and _taught.has("dodge") and say_.call("jam", "飛彈還遠時，按住「干擾」讓它變鈍；貼近時用「熱焰彈」補救"):
		return
	if sim.time > 3.0 and say_.call("mark", "燕子負責飛，你負責打。點畫面上的紅色目標，或按「換目標」，他就會飛過去"):
		return
	if sim.shot_state() == "ok" and say_.call("fire", "目標框閃動時就能發射，按右下的「發射」"):
		return
	if view.rig.shot == CameraRig.Shot.POD and say_.call("pod", "拖曳畫面，把目標留在圈裡。壓得越穩，飛彈越痛，也越不會被攔截"):
		return
	if sim.sync >= 100.0 and say_.call("rage", "默契滿了！按「燕子，交給你了」，點出最多六個目標，一次齊射"):
		return


# ---------------------------------------------------------------- 輸入

func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		accept_event()
		if ev.pressed:
			_down(ev.index, ev.position)
		else:
			_up(ev.index, ev.position)
	elif ev is InputEventScreenDrag:
		accept_event()
		_move(ev.index, ev.position, ev.relative)
	elif ev.device == InputEvent.DEVICE_ID_EMULATION:
		accept_event()                # 觸控模擬出來的滑鼠事件，已經處理過了
	elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if ev.pressed:
			_down(-1, ev.position)
		else:
			_up(-1, ev.position)
	elif ev is InputEventMouseMotion and _fingers.has(-1):
		_move(-1, ev.position, ev.relative)


func _down(id: int, p: Vector2) -> void:
	var what := "look"
	if _pause.grow(8).has_point(p):
		pause_requested.emit()
		return
	if _mode.grow(6).has_point(p):
		mode_changed.emit(CameraRig.Mode.CHASE if view.rig.mode == CameraRig.Mode.COCKPIT else CameraRig.Mode.COCKPIT)
		return
	if map_open:
		map_open = false
		return
	if p.distance_to(_radar) < RADAR_R:
		map_open = true
		return
	if sim.sync >= 100.0 and sim.rage_t <= 0.0 and _rage.grow(8).has_point(p):
		sim.unleash()
		return
	if p.distance_to(_fire) < 92.0:
		what = "fire"
		_shoot()
	elif p.distance_to(_flare) < 64.0:
		what = "flare"
		sim.pop_flares()
	elif p.distance_to(_jam) < 58.0:
		what = "jam"
		_holding_jam = true
	elif p.distance_to(_next) < 54.0:
		what = "next"
		_cycle()
	elif p.distance_to(_pad) < PAD_R + 26.0:
		what = "pad"
		var d := p - _pad
		_pad_hit = (1 if d.x > 0.0 else 3) if absf(d.x) > absf(d.y) else (2 if d.y > 0.0 else 0)
		_pad_t = 0.45
		sim.call_break(DIRS[_pad_hit])
	_fingers[id] = {"what": what, "from": p, "moved": false}


func _move(id: int, p: Vector2, rel: Vector2) -> void:
	if not _fingers.has(id) or _fingers[id].what != "look":
		return
	if p.distance_to(_fingers[id].from) > 14.0:
		_fingers[id].moved = true
	if view.rig.shot == CameraRig.Shot.POD:
		view.rig.pod_move(rel)
	elif _fingers[id].moved:
		view.rig.drag(rel)


func _up(id: int, p: Vector2) -> void:
	if not _fingers.has(id):
		return
	var f: Dictionary = _fingers[id]
	_fingers.erase(id)
	if f.what == "jam":
		_holding_jam = false
	elif f.what == "look" and not f.moved and view.rig.shot != CameraRig.Shot.POD:
		_tap_world(p)


## 點敵機或設施：標定給燕子。王牌時刻中則是加進齊射名單
func _choose(hit: Object) -> void:
	if hit == null or hit.team == 0:
		return
	if sim.rage_t > 0.0:
		sim.paint(hit)
	else:
		sim.mark(hit)


## 換下一個：先處理咬住我們的，再來是重點目標，最後是最近的敵機
func _cycle() -> void:
	var list: Array = []
	if sim.seat.threat and sim.seat.threat.flying():
		list.append(sim.seat.threat)
	list.append_array(sim.asset_list().filter(func(g: Ground) -> bool: return g.alive()))
	var near: Array = sim.fighters.filter(func(f: Fighter) -> bool: return f.team == 1 and f.flying() and not f.npc)
	near.sort_custom(func(a: Fighter, b: Fighter) -> bool: return a.pos.distance_squared_to(sim.seat.pos) < b.pos.distance_squared_to(sim.seat.pos))
	list.append_array(near.slice(0, 4))
	if not sim.shielded():
		list.append_array(sim.grounds.filter(func(g: Ground) -> bool: return g.key and g.alive() and not g.asset).slice(0, 4))
	if list.is_empty():
		return
	sim.mark(list[(list.find(sim.prey_now()) + 1) % list.size()])


func _shoot() -> void:
	if sim.rage_t > 0.0:
		sim.rage_t = 0.0
		sim._release()
		return
	var st := sim.shoot()
	if st == "ok":
		_fire_t = 0.25
	elif st != "wait":
		show_toast({"none": "先點一個目標", "lock": "還在鎖定", "range": "太遠或角度不對，等燕子帶過去", "empty": "沒有飛彈了，燕子會回後方補"}[st])


# ---------------------------------------------------------------- 畫面

func _draw() -> void:
	if sim == null or _btns.is_empty():
		return
	var pod := view.rig.shot == CameraRig.Shot.POD
	if map_open:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.05, 0.1, 0.45))
		_draw_map()
	elif pod:
		_draw_pod()
	else:
		_draw_markers()
		_draw_prey()
		_draw_radar()
		_draw_threats()
	_draw_top()
	if sim.seat.flying():
		_draw_controls()
	if _tip_t > 0.0:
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


## 世界座標轉到畫面；在背後時翻到對側邊緣
func _where(at: Vector3) -> Array:
	var behind := view.cam.is_position_behind(at)
	var local := view.cam.global_transform.affine_inverse() * at
	if behind:
		return [_rim(size * 0.5 + Vector2(local.x, -local.y).normalized() * 4000.0), true]
	var p := view.cam.unproject_position(at)
	return [p, false] if Rect2(Vector2.ZERO, size).grow(-50.0).has_point(p) else [_rim(p), true]


## 正在打的目標：四角框加鎖定圈；不在畫面裡時在邊緣指方向
func _draw_prey() -> void:
	var o := sim.prey_now()
	for x: Object in sim.painted:
		var w := _where(x.pos)
		for k in 2:
			var d := Vector2.from_angle(PI * 0.25 + k * PI * 0.5) * 22.0
			draw_line(w[0] - d, w[0] + d, FOE, 5.0)
	if o == null:
		return
	var at: Vector3 = view.pose(o, alpha) if o is Fighter else o.pos
	var w := _where(at)
	var p: Vector2 = w[0]
	if w[1]:
		_arrow(p, (p - size * 0.5).normalized(), 20.0, FOE)
		return
	var st := sim.shot_state()
	var ready := st == "ok"
	var s := 30.0 + (6.0 * sin(_t * 14.0) if ready else 0.0)
	for k in 4:
		var d := Vector2.from_angle(PI * 0.25 + k * PI * 0.5)
		var c := p + d * s * 1.4
		draw_line(c, c - Vector2(d.x, 0).normalized() * 16.0, FOE, 4.0 if ready else 2.5)
		draw_line(c, c - Vector2(0, d.y).normalized() * 16.0, FOE, 4.0 if ready else 2.5)
	if o is Fighter and not ready:
		draw_arc(p, s + 18.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(sim.seat.lock, 0.0, 1.0), 40, FOE, 4.0)
	_text(p + Vector2(-100, -s - 22), o.callsign if o is Fighter else o.name, 20, FOE, HORIZONTAL_ALIGNMENT_CENTER, 200)


## 朝我們飛來的飛彈：邊緣的紅色箭頭，越近越大
func _draw_threats() -> void:
	for m in sim.missiles:
		if m.target != sim.seat:
			continue
		var t := sim._time_to_hit(m)
		var w := _where(view.missile_pos(m, alpha))
		var p: Vector2 = w[0]
		var near := clampf(1.0 - t / 7.0, 0.0, 1.0)
		if w[1]:
			_arrow(p, (p - size * 0.5).normalized(), 16.0 + 26.0 * near, Color(FOE, 0.5 + 0.5 * absf(sin(_t * (4.0 + 14.0 * near)))))
		else:
			draw_arc(p, 16.0 + 40.0 * (1.0 - near), 0, TAU, 28, FOE, 2.0 + 4.0 * near)
	if sim.seat.threat and not view.cam.is_position_behind(sim.seat.threat.pos) == false:
		var w := _where(sim.seat.threat.pos)
		_arrow(w[0], (w[0] - size * 0.5).normalized(), 13.0, Color(FOE, 0.55))


## 導引莢艙：準星在中央，把目標壓在圈裡
func _draw_pod() -> void:
	var mid := size * 0.5
	var m := sim.guiding()
	var on := view.rig.pod_on()
	var c := ALLY if on else Color(1, 1, 1, 0.9)
	draw_arc(mid, CameraRig.POD_RING, 0, TAU, 48, c, 3.0)
	for k in 4:
		var d := Vector2.from_angle(k * PI * 0.5)
		draw_line(mid + d * 24.0, mid + d * 150.0, c, 2.5)
	if m == null or m.ground == null:
		return
	if not view.cam.is_position_behind(m.ground.pos):
		var p := view.cam.unproject_position(m.ground.pos)
		draw_rect(Rect2(p - Vector2.ONE * 34.0, Vector2.ONE * 68.0), FOE, false, 3.0)
		if not on:
			draw_dashed_line(mid, p, Color(FOE, 0.7), 2.5, 9.0)
	var k := sim._laser(m)
	draw_arc(mid, 92.0, -PI * 0.5, -PI * 0.5 + TAU * k, 48, ALLY, 8.0)
	_text(Vector2(mid.x - 300, mid.y + 190), "壓住目標" if on else "拖曳畫面，把目標拉進圈裡", 26, c, HORIZONTAL_ALIGNMENT_CENTER, 600)


func _disc(p: Vector2, r: float, label: String, sub: String, ready: bool, c: Color) -> void:
	draw_circle(p, r, Color(c, 0.3 if ready else 0.1))
	draw_arc(p, r, 0, TAU, 48, Color(c, 0.95 if ready else 0.3), 3.0)
	_text(p + Vector2(-r, 8.0 if sub == "" else 1.0), label, 25, Color(1, 1, 1, 1.0 if ready else 0.45), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0)
	if sub != "":
		_text(p + Vector2(-r, 27), sub, 18, Color(1, 1, 1, 0.8 if ready else 0.4), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0)


func _draw_controls() -> void:
	var s := sim.seat
	# 閃避盤：飛彈接近時外圈縮小，縮到盤緣就是最佳時機
	var soon := INF
	for m in sim.missiles:
		if m.target == s:
			soon = minf(soon, sim._time_to_hit(m))
	var now := soon > 0.5 and soon < 1.9
	draw_circle(_pad, PAD_R, Color(FOE, 0.28 + 0.15 * sin(_t * 20.0)) if now else Color(0.02, 0.1, 0.18, 0.4))
	draw_arc(_pad, PAD_R, 0, TAU, 56, FOE if now else Color(ALLY, 0.7), 5.0 if now else 2.5)
	if soon < 6.0 and not now:
		draw_arc(_pad, PAD_R + clampf(soon - 1.9, 0.0, 4.0) * 26.0, 0, TAU, 56, Color(FOE, 0.75), 4.0)
	for i in 4:
		var d: Vector2 = [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT][i]
		var hot := _pad_t > 0.0 and _pad_hit == i
		_arrow(_pad + d * 66.0, d, 24.0 if hot else 18.0, Color.WHITE if hot or now else Color(ALLY, 0.85))
	if _verdict_t > 0.0 and _verdict != "":
		_text(_pad + Vector2(-120, -PAD_R - 16), _verdict, 26, Color(ALLY if _verdict.begins_with("甩") else FOE, minf(1.0, _verdict_t * 2.0)), HORIZONTAL_ALIGNMENT_CENTER, 240)
	elif now:
		_text(_pad + Vector2(-120, -PAD_R - 16), "現在！", 30, FOE, HORIZONTAL_ALIGNMENT_CENTER, 240)
	var st := sim.shot_state()
	var o := sim.prey_now()
	var air := not o is Ground
	var ready := st == "ok" or sim.rage_t > 0.0
	_disc(_fire, 84.0 + (6.0 if _fire_t > 0.0 else 0.0), "齊射" if sim.rage_t > 0.0 else "發射", "%d 個目標" % sim.painted.size() if sim.rage_t > 0.0 else ("空對空 %d" % s.missiles if air else "對地 %d" % s.agm), ready, FOE if ready else ALLY)
	draw_arc(_fire, 96.0, -PI * 0.5, -PI * 0.5 + TAU * sim.sync / 100.0, 56, Color(ALLY, 0.95), 6.0)      # 外圈 = 和燕子的默契
	_disc(_flare, 56.0, "熱焰彈", str(s.flares), s.flares > 0 and s.flare_cd <= 0.0, ALLY)
	_disc(_jam, 50.0, "干擾", "冷卻" if sim.cooling else "按住", not sim.cooling, ALLY)
	if sim.heat > 0.02:
		draw_arc(_jam, 58.0, -PI * 0.5, -PI * 0.5 + TAU * sim.heat, 40, FOE if sim.heat > 0.7 else ALLY, 6.0)
	_disc(_next, 46.0, "換目標", "", true, ALLY)
	if sim.sync >= 100.0 and sim.rage_t <= 0.0:
		draw_rect(_rage.grow(4.0 + 3.0 * sin(_t * 6.0)), Color(ALLY, 0.25))
		_box(_rage, Color(0.03, 0.2, 0.42, 0.92), ALLY, 3.0)
		_text(_rage.position + Vector2(0, 42), "燕子，交給你了", 30, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, _rage.size.x)


func _draw_radio() -> void:
	if _log.is_empty() or _line_t <= -2.0 or sim.sync >= 100.0 and sim.rage_t <= 0.0 and _log.is_empty():
		return
	var keep := _radar                # 父類別用雷達和按鈕決定字幕範圍，這裡改成左盤到右鍵之間
	_radar = Vector2(_pad.x - RADAR_R + PAD_R, _radar.y)
	_btns[0].position.x = _flare.x - 60.0
	super()
	_radar = keep
