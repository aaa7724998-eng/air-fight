class_name SeatOps
extends RefCounted
## 後座武器官（玩家）的全套系統。和燕子自己的武器分開，彈藥會自己補充：
##   尾砲：按住連射，只能打後半球，打得下追兵和來襲的飛彈；會過熱
##   蜂群：準星掃過的敵機會被鎖住，一次全部射出去，前後左右都能打
##   導引彈：對地。拿到空優之後才能用，雷射照哪裡就炸哪裡
##   長槍：長程飛彈，盯住一架敵機、鎖定後發射，十公里外就能打
## focus 是玩家盯住的目標：鏡頭跟著它，所有武器的提前量都以它計算，燕子看到你盯著誰也會去打他。

enum Arm { GUN, SWARM, LASER, LANCE }
const ARM_NAMES := ["尾砲", "蜂群", "導引彈", "長槍"]
const LANCE_RANGE := 9500.0
const LANCE_LOCK := 1.1           ## 鎖定要幾秒
const CLIMB_MAX := 6              ## 拉升時一次最多鎖幾個地面目標
const GUN_RANGE := 2100.0
const GUN_ARC := 1.9              ## 砲塔能偏離正後方的角度
const SWARM_RANGE := 4600.0
const SWARM_CONE := 0.17
const TURRET := Vector3(0.0, 1.58, 11.76)      ## 砲塔在機身上的位置（公尺），和模型對齊
const LASER_RANGE := 7000.0

var sim: BattleSim
var me: Fighter
var arm := Arm.SWARM
var aim := Vector3.FORWARD        ## 準星的世界方向，由鏡頭每格更新
var eye := Vector3.ZERO           ## 準星射線的起點
var trigger := false
var heat := 0.0
var jammed := false               ## 過熱，要等冷卻
var swarm := 6.0
var bombs := 3.0
var flares := 3.0
var locks: Array = []             ## 蜂群已鎖定的目標 [{"who", "t"}]
var spot: Ground                  ## 雷射照到的地面單位
var focus: Object                 ## 盯住的目標（Fighter 或 Ground）
var lances := 2.0
var lance_t := 0.0                ## 長槍已鎖定幾秒
var climb: Array = []             ## 拉升時鎖住的地面目標
var climbing := false
var _stare_t := 0.0
var _stare_who: Object
var gesture := {}                 ## 燕子的請求 {"kind", "who", "t", "full"}
var hint := -1                    ## 建議改用哪一種武器，-1 = 沒有
var last_hit := 0.0
var masked := false               ## 準星對著的目標被山擋住
var belly := false                ## 正在用機腹的砲位（往下打）
var _cd := 0.0
var _lock_t := 0.0
var _gest_t := 14.0
var _flare_used := false


func _init(battle: BattleSim, f: Fighter) -> void:
	sim = battle
	me = f
	aim = f.fwd()


func swarm_max() -> float:
	return 6.0 + 2.0 * sim.kit[0]


func bomb_max() -> float:
	return 3.0 + sim.kit[3]


func flare_max() -> float:
	return 3.0 + sim.kit[1]


func lance_max() -> float:
	return 2.0


func update(dt: float) -> void:
	_cd -= dt
	last_hit -= dt
	sim.turret_hot = maxf(0.0, sim.turret_hot - dt)
	heat = maxf(0.0, heat - dt / (4.5 if not trigger or arm != Arm.GUN else 60.0))
	jammed = jammed and heat > 0.3
	sim.gun_heat = heat
	swarm = minf(swarm_max(), swarm + dt * 0.42)
	bombs = minf(bomb_max(), bombs + dt * 0.17)
	flares = minf(flare_max(), flares + dt * 0.09)
	lances = minf(lance_max(), lances + dt * 0.085)
	_watch(dt)
	if arm == Arm.LASER and not can_ground() and not climbing:      # 燕子又打起來了，先顧空戰
		choose(Arm.SWARM)
	sim.laser_on = arm == Arm.LASER
	if climbing:
		_climb_sweep(dt)
		_gestures(dt)
		return
	match arm:
		Arm.GUN: _gun(dt)
		Arm.SWARM: _sweep(dt)
		Arm.LASER: _laser(dt)
		Arm.LANCE: _lance(dt)
	_gestures(dt)
	_suggest()


# ---------------------------------------------------------------- 盯住目標

func can_ground() -> bool:            # 全攻擊時地面由燕子俯衝和拉升鎖定處理
	return sim.rush == BattleSim.Rush.NONE and sim.op != null and sim.op.ground_time()


static func _up(o: Object) -> bool:
	return o != null and (o.flying() if o is Fighter else o.alive())


static func _in_air(o: Object) -> bool:
	return o is Fighter or o.place == "air"


## 現在可以盯的目標：對地時是地面單位，其他時候是敵機
func marks() -> Array:
	if arm == Arm.LASER or climbing:
		return sim.op.targets().filter(func(g: Ground) -> bool: return g.team == 1) if sim.op else []
	return sim.fighters.filter(func(f: Fighter) -> bool: return f.team == 1 and f.flying() and f.pos.distance_to(me.pos) < 9500.0) \
		+ sim.grounds.filter(func(g: Ground) -> bool: return g.team == 1 and g.place == "air" and g.alive() and g.pos.distance_to(me.pos) < 9500.0)


## 多值得盯：要打的、王牌、咬住我們的、離準星近的優先
func _worth(o: Object) -> float:
	var s: float = o.pos.distance_to(me.pos) / 2500.0 + aim.angle_to(o.pos - me.pos) * 1.2
	if o is Ground and sim.op and o in sim.op.targets():
		s -= 3.0
	if o is Fighter:
		s -= 1.5 if sim.op and o.squad in sim.op.stage().get("squads", []) or o.hunter else 0.0
		s -= 1.0 if BattleSim.is_ace(o) else 0.0
		s -= 2.0 if o == me.threat else 0.0
		s += 1.5 if o.npc and not o.hunter else 0.0
	return s


## 換盯下一個。第一次按是最值得的，再按依序往下
func next_focus() -> bool:
	var list := marks()
	if list.is_empty():
		focus = null
		return false
	list.sort_custom(func(a: Object, b: Object) -> bool: return _worth(a) < _worth(b))
	var i := _seen_marks.size()
	for o: Object in list:            # 輪過的先跳過，一圈之後重來
		if o != focus and o not in _seen_marks:
			watch(o)
			return true
	_seen_marks.clear()
	if i > 0 and list.size() > 1:
		return next_focus()
	watch(list[0])
	return true


func watch(o: Object) -> void:
	focus = o
	lance_t = 0.0
	if o:
		_seen_marks.append(o)


var _seen_marks: Array = []


## 燕子看得到你頭盔盯著誰：盯夠久，他就會去打那一架
func _watch(dt: float) -> void:
	if focus and not _up(focus):
		var air := focus is Fighter
		if focus == _stare_who and _stare_t > 1.6 and air:
			sim.bond(7.0)
			sim._emit("team_kill", me, {"name": focus.callsign})
		focus = null
		_seen_marks.clear()
		next_focus()                  # 打掉一個，自動看向下一個
	if focus != _stare_who:
		_stare_who = focus
		_stare_t = 0.0
	if not focus is Fighter or not me.flying():
		return
	_stare_t += dt
	if _stare_t > 1.6 and me.wish != focus and focus.pos.distance_to(me.pos) < 6500.0:
		me.wish = focus
		me.think = 0.0
		sim._emit("linked", me, {"target": focus})


## 武器飛到目標要多久；提前量就是目標在這段時間裡會移動多遠
func flight_time(o: Object) -> float:
	var d: float = o.pos.distance_to(me.pos)
	match arm:
		Arm.GUN: return d / 1250.0
		Arm.LANCE: return d / 1150.0
		Arm.SWARM: return d / 780.0
	return d / 620.0


## 提前量：該瞄的世界方向
func lead_for(o: Object) -> Vector3:
	if arm == Arm.GUN:
		return lead(o).normalized()
	return (o.pos + o.vel() * flight_time(o) - me.pos).normalized()


## 長槍：盯住的那架要在準星附近、沒被山擋住，鎖滿才能發射
func _lance(dt: float) -> void:
	masked = false
	var ok: bool = _up(focus) and _in_air(focus) and focus.pos.distance_to(me.pos) < LANCE_RANGE and aim.angle_to(focus.pos - me.pos) < 0.3
	if ok and not sim.sees(me, focus):
		masked = true
		ok = false
	lance_t = minf(lance_t + dt, LANCE_LOCK) if ok else maxf(0.0, lance_t - dt * 2.0)


func _launch_lance() -> String:
	if not _up(focus) or not _in_air(focus):
		return "no_focus"
	if lances < 1.0:
		return "empty_lance"
	if lance_t < LANCE_LOCK:
		return "masked" if masked else "locking"
	lances -= 1.0
	lance_t = 0.0
	sim._mid += 1
	var m := Missile.new()
	m.id = sim._mid
	m.owner = me
	m.mine = true
	m.kind = Missile.Kind.LANCE
	if focus is Fighter:
		m.target = focus
	else:
		m.ground = focus
		m.lased = 20.0
	m.pos = me.pos - me.basis.y * 6.0
	m.prev_pos = m.pos
	m.dir = (me.fwd() + me.pos.direction_to(focus.pos) * 1.2).normalized()
	m.speed = me.speed + 250.0
	sim.missiles.append(m)
	sim.score.shots += 1
	sim._emit("lance", me, {"target": focus})
	return "ok"


# ---------------------------------------------------------------- 拉升時的對地鎖定

func begin_climb() -> void:
	climbing = true
	climb.clear()
	focus = null
	trigger = false
	_lock_t = 0.25


## 時間到還沒發射，就把鎖好的全部投出去
func end_climb() -> void:
	if climbing and not climb.is_empty():
		_launch_climb()
	climbing = false
	climb.clear()


func _climb_sweep(dt: float) -> void:
	climb = climb.filter(func(g: Ground) -> bool: return g.alive())
	_lock_t -= dt
	masked = false
	if _lock_t > 0.0 or climb.size() >= CLIMB_MAX:
		return
	var best: Ground
	var best_a := 0.24
	for g in sim.grounds:
		if g.team == 1 and g.alive() and g.place != "air" and g.pos.distance_to(me.pos) < LASER_RANGE and climb.count(g) < (3 if g.hp > 180.0 else 1):
			var a := aim.angle_to(g.pos - me.pos) + 0.08 * climb.count(g)
			if a < best_a:
				if not sim.sees(me, g):
					masked = true
					continue
				best_a = a
				best = g
	if best:
		climb.append(best)
		_lock_t = 0.16
		sim._emit("seat_lock", me)


func _launch_climb() -> String:
	if climb.is_empty():
		return "masked" if masked else "no_spot"
	var i := 0
	for g: Ground in climb:
		sim._mid += 1
		var m := Missile.new()
		m.id = sim._mid
		m.owner = me
		m.mine = true
		m.ground = g
		m.lased = 20.0                # 鎖定式，不用再照著
		m.checked = true
		m.pos = me.pos - me.basis.y * 6.0 + me.basis.x * (i - climb.size() * 0.5) * 4.0
		m.prev_pos = m.pos
		m.dir = (-me.basis.y + me.basis.x * (i - climb.size() * 0.5) * 0.2).normalized()
		m.speed = me.speed + 120.0
		sim.missiles.append(m)
		i += 1
	sim.score.shots += i
	sim._emit("released", me, {"count": i})
	climb.clear()
	return "ok"


# ---------------------------------------------------------------- 尾砲

func in_arc() -> bool:
	return aim.angle_to(-me.fwd()) < GUN_ARC


## 子彈要打在哪裡才會中（相對運動）
func lead(t: Object) -> Vector3:
	var rel: Vector3 = t.pos - me.pos
	var v: Vector3 = (t.vel() if t is Fighter else t.dir * t.speed) - me.vel()
	return rel + v * (rel.length() / 1250.0)


## 準星附近最值得打的東西：盯住的優先，再來是飛彈和敵機
func gun_mark() -> Object:
	if focus is Fighter and focus.flying() and focus.pos.distance_to(me.pos) < GUN_RANGE and aim.angle_to(lead(focus)) < 0.1:
		return focus
	var best: Object
	var best_s := 0.085
	for m in sim.missiles:
		if m.team == 1 and m.target == me and m.pos.distance_to(me.pos) < GUN_RANGE:
			var a := aim.angle_to(lead(m))
			if a < best_s * 1.5:
				best_s = a * 0.5
				best = m
	for f in sim.fighters:
		if f.team == 1 and f.flying() and f.pos.distance_to(me.pos) < GUN_RANGE:
			var a := aim.angle_to(lead(f))
			if a < best_s:
				best_s = a
				best = f
	return best


func _gun(_dt: float) -> void:
	sim.turret_dir = aim
	if not trigger or jammed or not in_arc() or _cd > 0.0:
		return
	_cd = 0.05
	heat += 0.05 / (4.2 + 1.3 * sim.kit[2])
	if heat >= 1.0:
		jammed = true
		sim._emit("gun_hot", me)
	sim.turret_hot = 0.12
	var dir := aim
	var mark := gun_mark()
	if mark:                          # 輔助瞄準：準星夠近就幫忙補上提前量
		dir = aim.slerp(lead(mark).normalized(), 0.8).normalized()
	if mark is Missile:
		mark.hull -= 1
		if mark.hull <= 0:
			mark.dead = true
			sim.score.dodges += 1
			sim.bond(7.0)
			last_hit = 0.3
			sim._emit("missile_shot", me, {"pos": mark.pos})
	var b := Bullet.new()
	b.team = 0
	b.owner = me
	b.mine = true
	b.pos = me.pos + me.basis * (Vector3(0.0, -3.0, TURRET.z) if belly else TURRET)
	b.prev_pos = b.pos
	var s := 0.0045
	b.vel = (dir + Vector3(sim.rng.randfn(0, s), sim.rng.randfn(0, s), sim.rng.randfn(0, s))).normalized() * 1250.0 + me.vel()
	b.life = 1.7
	b.damage = 9.0
	sim._add_bullet(b)
	sim.score.shots += 1 if sim._tick % 12 == 0 else 0


# ---------------------------------------------------------------- 蜂群

func _sweep(dt: float) -> void:
	for l: Dictionary in locks:
		l.t -= dt if sim.sees(me, l.who) else dt * 6.0      # 躲到山後面，鎖定很快就掉
	locks = locks.filter(func(l: Dictionary) -> bool: return l.t > 0.0 and (l.who.flying() if l.who is Fighter else l.who.alive()) and l.who.pos.distance_to(me.pos) < SWARM_RANGE * 1.3)
	masked = false
	_lock_t -= dt
	if _lock_t > 0.0 or locks.size() >= int(swarm):
		return
	var best: Object
	var best_a := SWARM_CONE
	for f in sim.fighters:
		if f.team == 1 and f.flying():
			var to := f.pos - me.pos
			if to.length() < SWARM_RANGE and aim.angle_to(to) < best_a and _count(f) < (1 if f.npc else 2):
				if not sim.sees(me, f):
					masked = true
					continue
				best_a = aim.angle_to(to)
				best = f
	for g in sim.grounds:
		if g.team == 1 and g.place == "air" and g.alive():
			var to := g.pos - me.pos
			if to.length() < SWARM_RANGE and aim.angle_to(to) < best_a and _count(g) < (4 if g.asset else 1):
				if not sim.sees(me, g):
					masked = true
					continue
				best_a = aim.angle_to(to)
				best = g
	if best:
		locks.append({"who": best, "t": 7.0})
		_lock_t = 0.3 - 0.05 * sim.kit[0]
		sim._emit("seat_lock", me)


func _count(o: Object) -> int:
	return locks.filter(func(l: Dictionary) -> bool: return l.who == o).size()


func _launch_swarm() -> String:
	if locks.is_empty():
		return "masked" if masked else "no_lock"
	var i := 0
	for l: Dictionary in locks:
		if swarm < 1.0:
			break
		swarm -= 1.0
		var m := Missile.new()
		sim._mid += 1
		m.id = sim._mid
		m.owner = me
		m.mine = true
		m.swarm = true
		m.checked = true
		if l.who is Ground:
			m.ground = l.who
		else:
			m.target = l.who
		var out := me.basis.y + me.basis.x * (0.5 if i % 2 == 0 else -0.5)
		m.pos = me.pos + out * 5.0 + me.fwd() * (i * 2.5 - 6.0)
		m.prev_pos = m.pos
		m.dir = (out * 0.8 + me.pos.direction_to(l.who.pos)).normalized()
		m.speed = me.speed + 160.0
		m.life = 7.0
		sim.missiles.append(m)
		i += 1
	sim.score.shots += i
	locks.clear()
	sim._emit("swarm", me, {"count": i})
	return "ok"


# ---------------------------------------------------------------- 雷射導引彈

## 準星射線打到哪裡；附近有單位就吸過去
func _laser(dt: float) -> void:
	spot = null
	masked = false
	var best := 0.05
	for g in sim.grounds:
		if g.team == 1 and g.alive() and g.pos.distance_to(eye) < LASER_RANGE:
			var a := aim.angle_to(g.pos - eye) - g.radius / maxf(g.pos.distance_to(eye), 1.0) * 0.5
			if a < best:
				if not sim.sees(me, g):
					masked = true
					continue
				best = a
				spot = g
	if spot:
		sim.laser_at = spot.pos
	else:
		var d := 200.0
		while d < LASER_RANGE and (eye + aim * d).y > maxf(0.0, Terrain.height(eye + aim * d)):
			d += 90.0
		sim.laser_at = eye + aim * d
	for m in sim.missiles:
		if m.mine and m.ground and not m.swarm:
			if spot and spot != m.ground and m.pos.distance_to(spot.pos) > 500.0:      # 半路改目標
				m.ground = spot
			if spot == m.ground:
				m.lased += dt


func _launch_bomb() -> String:
	if bombs < 1.0:
		return "empty"
	if spot == null:
		return "masked" if masked else "no_spot"
	bombs -= 1.0
	_cd = 0.35
	var m := Missile.new()
	sim._mid += 1
	m.id = sim._mid
	m.owner = me
	m.mine = true
	m.ground = spot
	m.pos = me.pos - me.basis.y * 6.0
	m.prev_pos = m.pos
	m.dir = (me.fwd() * 0.6 + me.pos.direction_to(spot.pos)).normalized()
	m.speed = me.speed + 180.0
	sim.missiles.append(m)
	sim.score.shots += 1
	sim._emit("rifle", me, {"group": spot.name, "mine": true})
	return "ok"


# ---------------------------------------------------------------- 操作

func choose(a: Arm) -> void:
	if a == Arm.LASER and not can_ground():
		return
	if (a == Arm.LASER) != (arm == Arm.LASER):      # 空對空和對地盯的東西不一樣
		focus = null
		_seen_marks.clear()
	arm = a
	trigger = false
	lance_t = 0.0
	locks.clear()


## 按下發射。尾砲是按住連射，其他是按一下
func fire() -> String:
	if not me.flying():
		return ""
	trigger = true
	if climbing:
		return _launch_climb()
	match arm:
		Arm.GUN: return "hot" if jammed else ("arc" if not in_arc() else "ok")
		Arm.SWARM: return _launch_swarm()
		Arm.LANCE: return _launch_lance()
	return _launch_bomb()


func flare() -> bool:
	if flares < 1.0 or not me.flying():
		return false
	flares -= 1.0
	_flare_used = true
	sim._emit("flare", me)
	for m in sim.missiles:
		if m.target == me:
			var t := sim._time_to_hit(m)
			if sim.rng.randf() < ((0.92 if t < 3.0 else 0.5) * (0.6 if m.kind == Missile.Kind.LANCE else 1.0)):
				m.target = null
				m.life = minf(m.life, 1.5)
				sim.score.dodges += 1
				sim.bond(5.0)
				sim._emit("evaded", me)
	return true


# ---------------------------------------------------------------- 燕子的手勢

func _gestures(dt: float) -> void:
	if gesture.is_empty():
		_gest_t -= dt
		if sim.sync >= 100.0 and sim.rush == BattleSim.Rush.NONE and me.flying():      # 他把拳頭伸過來，等你碰
			if _gest_t <= 0.0:
				_gest_t = 3.5
				sim._emit("gesture", me, {"kind": "fist"})
			return
		if sim.rush != BattleSim.Rush.NONE:
			return
		if _gest_t <= 0.0 and me.flying():
			_ask()
		return
	gesture.t -= dt
	var w: Object = gesture.who
	var ok := false
	match gesture.kind:
		"flare": ok = _flare_used
		_: ok = not w.flying() if w is Fighter else not w.alive()
	if gesture.kind == "rear" and not ok and me.threat != w and gesture.t < gesture.full - 3.0:      # 甩開了也算
		ok = w.pos.distance_to(me.pos) > 3200.0
	if ok or gesture.t <= 0.0:
		sim.bond(13.0 if ok else -3.0)
		sim.score.asks += int(ok)
		sim._emit("gesture", me, {"kind": "nod" if ok else "shake"})
		gesture = {}
		_gest_t = sim.rng.randf_range(11.0, 19.0)


func _ask() -> void:
	_gest_t = 3.0
	_flare_used = false
	for m in sim.missiles:
		if m.target == me and sim._time_to_hit(m) < 5.0 and me.dodge_cd > 1.0 and flares >= 1.0:
			_start("flare", null, 4.0)
			return
	var rear: Fighter = me.threat if me.threat and me.threat.pos.distance_to(me.pos) < 2600.0 else null
	if rear:
		_start("rear", rear, 15.0)
		return
	var near := sim.fighters.filter(func(f: Fighter) -> bool: return f.team == 1 and f.flying() and f != me.target and f.pos.distance_to(me.pos) < 4200.0)
	if sim.op and not sim.op.targets().is_empty() and sim.rng.randf() < 0.6:
		var g: Ground = sim.op.targets()[0]
		if g.pos.distance_to(me.pos) < 5200.0:
			_start("point", g, 24.0)
			return
	if not near.is_empty():
		_start("point", near[sim.rng.randi() % near.size()], 16.0)


func _start(kind: String, who: Object, secs: float) -> void:
	gesture = {"kind": kind, "who": who, "t": secs, "full": secs}
	sim._emit("gesture", me, {"kind": kind, "at": who.pos if who else me.pos})


## 依戰況提醒該換哪種武器
func _suggest() -> void:
	hint = -1
	var behind := func(p: Vector3) -> bool: return me.fwd().dot(me.pos.direction_to(p)) < -0.2
	for m in sim.missiles:
		if m.target == me and behind.call(m.pos) and m.pos.distance_to(me.pos) < 4000.0:
			hint = Arm.GUN
	if hint < 0 and me.threat and me.threat.pos.distance_to(me.pos) < 1900.0:
		hint = Arm.GUN
	if hint < 0 and can_ground() and not sim.op.targets().is_empty():
		if arm != Arm.LASER and sim.op.targets()[0].pos.distance_to(me.pos) < LASER_RANGE and sim.sees(me, sim.op.targets()[0]):
			hint = Arm.LASER if sim.op.targets()[0].place != "air" else Arm.SWARM
	elif hint < 0:
		if lances >= 1.0 and focus and _in_air(focus) and focus.pos.distance_to(me.pos) > 3800.0:
			hint = Arm.LANCE
		elif swarm >= 3.0:
			hint = Arm.SWARM
	if hint == arm:
		hint = -1
