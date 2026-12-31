class_name BattleSim
extends RefCounted
## 4 對 4 空戰模擬。不依賴場景樹，可以無畫面大量執行來調平衡。

const ARENA := 4500.0
const FLOOR := 350.0
const CEILING := 3800.0
const TIME_LIMIT := 240.0
const TURN_RATE := 0.6
const MISSILE_SPEED := 620.0
const MISSILE_TURN := 0.95
const GUN_RANGE := 750.0
const MISSILE_RANGE := 2300.0
const ORDER_TIME := 15.0
const CP_MAX := 3.0
const CP_REGEN := 1.0 / 13.0

enum Order { FOCUS, COVER, RETREAT }
enum Result { ONGOING, WIN, LOSE, DRAW }

const ROSTER := [
	{"callsign": "鐵砧", "persona": "vet", "tag": "老鳥", "skill": 0.62, "evasion": 0.65,
		"composure": 0.95, "aggression": 0.5, "obedience": 1.0},
	{"callsign": "麻雀", "persona": "rookie", "tag": "菜鳥", "skill": 0.4, "evasion": 0.42,
		"composure": 0.25, "aggression": 0.45, "obedience": 1.0},
	{"callsign": "鬼牌", "persona": "ace", "tag": "狂人", "skill": 0.8, "evasion": 0.55,
		"composure": 0.75, "aggression": 0.95, "obedience": 0.45},
	{"callsign": "燈塔", "persona": "care", "tag": "老媽子", "skill": 0.52, "evasion": 0.55,
		"composure": 0.7, "aggression": 0.4, "obedience": 1.0},
]

var rng := RandomNumberGenerator.new()
var fighters: Array[Fighter] = []
var missiles: Array[Missile] = []
var events: Array[Dictionary] = []   ## 每步累積，由外部呼叫 drain() 取走
var time := 0.0
var cp := 2.0
var result := Result.ONGOING
var focus: Fighter
var focus_t := 0.0
var ward: Fighter
var ward_t := 0.0
var _mid := 0


func _init(battle_seed: int, enemy_skill := 0.5) -> void:
	rng.seed = battle_seed
	for i in 4:
		var f := _spawn(i, 0)
		for k: String in ROSTER[i]:
			f.set(k, ROSTER[i][k])
	for i in 4:
		var f := _spawn(i, 1)
		f.callsign = "敵機" + "ABCD"[i]
		f.persona = "enemy"
		f.skill = enemy_skill + rng.randf_range(-0.1, 0.1)
		f.evasion = enemy_skill + rng.randf_range(-0.1, 0.1)
		f.aggression = 0.6
		f.composure = 1.0
		f.max_hp = 125.0
		f.hp = f.max_hp
	_emit("start", null)


func _spawn(i: int, team: int) -> Fighter:
	var f := Fighter.new()
	f.id = i + team * 4
	f.team = team
	var side := 1.0 if team == 0 else -1.0
	f.pos = Vector3((i - 1.5) * 260.0, 1700.0 + rng.randf_range(-150, 150), side * (2300.0 + absf(i - 1.5) * 120.0))
	f.basis = Basis.looking_at(Vector3(0, 0, -side))
	f.prev_pos = f.pos
	f.prev_basis = f.basis
	f.think = rng.randf() * 0.25
	fighters.append(f)
	return f


## 解除物件間的循環參照，否則 RefCounted 不會釋放
func dispose() -> void:
	for f in fighters:
		f.target = null
		f.threat = null
		f.ward = null
		f.saved_by = null
	missiles.clear()
	events.clear()
	fighters.clear()
	focus = null
	ward = null


func drain() -> Array[Dictionary]:
	var out := events
	events = []
	return out


func team_flying(team: int) -> Array[Fighter]:
	var out: Array[Fighter] = []
	for f in fighters:
		if f.team == team and f.flying():
			out.append(f)
	return out


func incoming(f: Fighter) -> Missile:
	var best: Missile
	var best_d := INF
	for m in missiles:
		if m.target == f:
			var d := m.pos.distance_squared_to(f.pos)
			if d < best_d:
				best_d = d
				best = m
	return best


# ---------------------------------------------------------------- 指令

func can_order(order: Order, t: Fighter) -> bool:
	if result != Result.ONGOING or cp < 1.0 or t == null or not t.flying():
		return false
	if order == Order.FOCUS:
		return t.team == 1
	if t.team != 0 or t.state == Fighter.State.RETREAT:
		return false
	return order == Order.RETREAT or team_flying(0).size() > 1


## 下令。回傳是否成立；飛行員抗命時會退還指揮點。
func give_order(order: Order, t: Fighter) -> bool:
	if not can_order(order, t):
		return false
	cp -= 1.0
	_emit("order", null, {"order": order, "target": t})
	match order:
		Order.FOCUS:
			focus = t
			focus_t = ORDER_TIME
			for f in team_flying(0):
				f.think = 0.0
			_emit("ack_focus", _any_ally(null), {"target": t})
		Order.COVER:
			ward = t
			ward_t = ORDER_TIME
			var helpers := team_flying(0).filter(func(f: Fighter) -> bool:
				return f != t and f.state != Fighter.State.RETREAT)
			helpers.sort_custom(func(a: Fighter, b: Fighter) -> bool:
				return a.pos.distance_squared_to(t.pos) < b.pos.distance_squared_to(t.pos))
			var sent := 0
			for f: Fighter in helpers:
				if sent == 2:
					break
				if rng.randf() > f.obedience:
					_emit("refuse_cover", f, {"other": t})
					continue
				f.ward = t
				f.think = 0.0
				sent += 1
				if sent == 1:
					_emit("ack_cover", f, {"other": t})
			if sent == 0:
				ward = null
				cp += 1.0
			else:
				t.stress *= 0.5
				_emit("covered", t)
		Order.RETREAT:
			if t.hp > 35.0 and rng.randf() > t.obedience:
				cp += 1.0
				_emit("refuse_retreat", t)
			else:
				t.state = Fighter.State.RETREAT
				t.ward = null
				_emit("ack_retreat", t)
	return true


# ---------------------------------------------------------------- 主迴圈

func step(dt: float) -> void:
	if result != Result.ONGOING:
		return
	time += dt
	cp = minf(CP_MAX, cp + CP_REGEN * dt)
	focus_t -= dt
	if focus_t <= 0.0 or (focus and not focus.flying()):
		focus = null
	ward_t -= dt
	if ward and (ward_t <= 0.0 or not ward.flying()):
		ward = null
		for f in fighters:
			f.ward = null
	for f in fighters:
		f.prev_pos = f.pos
		f.prev_basis = f.basis
		if f.flying():
			_update_fighter(f, dt)
	for m in missiles:
		_update_missile(m, dt)
	missiles = missiles.filter(func(m: Missile) -> bool: return not m.dead)
	_check_end()


func _update_fighter(f: Fighter, dt: float) -> void:
	f.missile_cd -= dt
	f.gun_cd -= dt
	f.flare_cd -= dt
	f.jink_t -= dt
	f.panic_t -= dt
	f.defend_t -= dt
	f.stress = maxf(0.0, f.stress - dt * 2.5 * (0.5 + f.composure))
	f.think -= dt
	if f.think <= 0.0:
		f.think = 0.25
		_decide(f)
	_steer(f, dt)
	_weapons(f, dt)


func _decide(f: Fighter) -> void:
	var old_threat := f.threat
	f.threat = null
	for e in fighters:
		if e.team != f.team and e.flying() and e.target == f and _on_tail(e, f):
			f.threat = e
			break
	if f.threat:
		f.stress += 1.5 * (1.0 - f.composure)
		if old_threat == null:
			_emit("tailed", f, {"target": f.threat})

	if f.target == null or not f.target.flying() or rng.randf() < 0.06 or f.ward or (f.team == 1 and ward and f.target == ward) or (f.team == 0 and focus):
		var t := _pick_target(f)
		if t != f.target:
			f.target = t
			f.lock = 0.0

	if f.state == Fighter.State.RETREAT:
		return
	if incoming(f) and incoming(f).pos.distance_to(f.pos) < 1300.0:
		f.state = Fighter.State.EVADE
		return
	if f.panic_t > 0.0:
		f.state = Fighter.State.PANIC
		return
	if f.stress > 70.0 and rng.randf() > f.composure:
		f.panic_t = 7.0
		f.stress = 35.0
		f.state = Fighter.State.PANIC
		_emit("panic", f)
		return
	# 被咬住時，越好戰的人越可能硬撐著繼續攻擊
	if f.threat and f.defend_t < -2.0 and rng.randf() > f.aggression * 0.75:
		f.defend_t = rng.randf_range(2.5, 4.5)
	if f.defend_t > 0.0:
		f.state = Fighter.State.DEFEND
	elif f.ward:
		f.state = Fighter.State.COVER
	else:
		f.state = Fighter.State.ATTACK


func _on_tail(e: Fighter, f: Fighter) -> bool:
	var to := f.pos - e.pos
	return to.length() < 1300.0 and e.fwd().angle_to(to) < 0.5 and f.fwd().dot(to.normalized()) > 0.2


func _pick_target(f: Fighter) -> Fighter:
	if f.team == 0 and focus and f.ward == null:
		return focus
	if f.team == 1 and ward and ward == f.target and rng.randf() < 0.5:
		# 掩護火力會逼咬尾的敵機轉頭應付
		for a in team_flying(0):
			if a.ward and a.target == f and a.pos.distance_to(f.pos) < 1800.0:
				return a
	var best: Fighter
	var best_s := INF
	for e in fighters:
		if e.team == f.team or not e.flying():
			continue
		var to := e.pos - f.pos
		var s := to.length() * (1.0 + f.fwd().angle_to(to) * 0.5)
		if f.ward:
			s = e.pos.distance_to(f.ward.pos)
			if e.target == f.ward:
				s *= 0.2
		else:
			for a in fighters:   # 分散火力
				if a != f and a.team == f.team and a.flying() and a.target == e:
					s *= 1.35
			if f.persona == "care" and e.target and e.target.threat == e:
				s *= 0.5
			if e.state == Fighter.State.RETREAT:
				s *= 3.0   # 脫離中的敵人通常不值得追
		if s < best_s:
			best_s = s
			best = e
	return best


func _steer(f: Fighter, dt: float) -> void:
	var want := f.fwd()
	var spd := 240.0
	var agility := 0.85 + f.evasion * 0.3
	match f.state:
		Fighter.State.RETREAT:
			# 往最近的邊界衝，但避開追兵的方向
			want = Vector3(f.pos.x, 0, f.pos.z).normalized() * 0.6 + Vector3(0, 0.05, 0.4)
			if f.threat:
				want += (f.pos - f.threat.pos).normalized() * 0.5
			spd = 370.0
			var m := incoming(f)
			if m and m.pos.distance_to(f.pos) < 900.0:
				want = _break_dir(f, m.dir)
		Fighter.State.EVADE:
			var m := incoming(f)
			if m:
				want = _break_dir(f, m.dir)
				spd = 290.0
				agility *= 1.15
		Fighter.State.DEFEND, Fighter.State.PANIC:
			if f.jink_t <= 0.0:
				f.jink_t = rng.randf_range(1.0, 2.4)
				var s := 1.0 if rng.randf() < 0.5 else -1.0
				f.jink = f.basis.x * s + Vector3.UP * rng.randf_range(-0.5, 0.6)
			want = f.fwd() * 0.3 + f.jink
			spd = 270.0
			if f.state == Fighter.State.PANIC:
				agility *= 0.8
		_:
			if f.target:
				var to := f.target.pos - f.pos
				var d := to.length()
				want = to + f.target.vel() * clampf(d / 1000.0, 0.0, 1.2)
				spd = 320.0 if d > 1500.0 else clampf(f.target.speed + (d - 350.0) * 0.12, 190.0, 310.0)
				if d < 220.0 and f.fwd().dot(f.target.fwd()) < 0.3:
					want = f.fwd() + f.basis.y * 0.8   # 避免對撞
				elif f.state == Fighter.State.COVER:
					agility *= 1.2
	want = want.normalized()
	# 友機間隔
	for a in fighters:
		if a != f and a.flying():
			var away := f.pos - a.pos
			var d2 := away.length()
			if d2 < 130.0 and d2 > 0.1:
				want += away / d2 * (1.0 - d2 / 130.0) * 1.2
	# 邊界
	if f.state != Fighter.State.RETREAT:
		var flat := Vector3(f.pos.x, 0, f.pos.z)
		if flat.length() > ARENA:
			want += -flat.normalized() * clampf((flat.length() - ARENA) / 400.0, 0.0, 3.0)
	var floor_gap := f.pos.y + f.vel().y * 1.8 - FLOOR
	if floor_gap < 250.0:
		want.y += clampf((250.0 - floor_gap) / 200.0, 0.0, 3.0)
	if f.pos.y > CEILING:
		want.y -= clampf((f.pos.y - CEILING) / 200.0, 0.0, 3.0)
	if want.length_squared() < 0.0001:
		want = f.fwd()
	_rotate_to(f, want.normalized(), TURN_RATE * agility, dt)
	f.speed = move_toward(f.speed, spd, 60.0 * dt)
	f.pos += f.vel() * dt
	f.pos.y = maxf(f.pos.y, 60.0)


func _break_dir(f: Fighter, threat_dir: Vector3) -> Vector3:
	var side := f.fwd() - threat_dir * f.fwd().dot(threat_dir)
	if side.length() < 0.2:
		side = f.basis.x
	return side.normalized() + Vector3.UP * 0.15


func _rotate_to(f: Fighter, want: Vector3, rate: float, dt: float) -> void:
	var fw := f.fwd()
	var ang := fw.angle_to(want)
	var turn := want - fw * fw.dot(want)
	var hard := clampf(ang / 0.35, 0.0, 1.0)
	var new_fw := fw
	if ang > 0.0005:
		var axis := fw.cross(want)
		if axis.length() < 0.001:
			axis = f.basis.x
		new_fw = fw.rotated(axis.normalized(), minf(ang, rate * (0.25 + 0.75 * hard) * dt)).normalized()
	# 機身往轉彎方向壓坡度
	var up := Vector3.UP
	if turn.length() > 0.001:
		up += turn.normalized() * hard * 3.0
	up = up - new_fw * up.dot(new_fw)
	var cur := f.basis.y - new_fw * f.basis.y.dot(new_fw)
	if up.length() < 0.15:
		up = cur
	var blended := cur.normalized().lerp(up.normalized(), 1.0 - exp(-4.0 * dt))
	if blended.length() < 0.05:
		blended = cur + f.basis.x * 0.2
	f.basis = Basis.looking_at(new_fw, blended.normalized())


# ---------------------------------------------------------------- 武器

func _weapons(f: Fighter, dt: float) -> void:
	f.firing = false
	var t := f.target
	if t == null or not t.flying() or f.state in [Fighter.State.EVADE, Fighter.State.PANIC, Fighter.State.RETREAT]:
		f.lock = 0.0
	else:
		var to := t.pos - f.pos
		var d := to.length()
		var ang := f.fwd().angle_to(to)
		var ordered := 1.0
		if f.team == 0 and (t == focus or f.state == Fighter.State.COVER):
			ordered = 1.7
		# 飛彈鎖定
		if d < MISSILE_RANGE and d > 350.0 and ang < 0.4:
			f.lock += dt * (0.4 + f.skill) * ordered
			if f.lock > 1.8 and f.missiles > 0 and f.missile_cd <= 0.0:
				_launch(f, t)
		else:
			f.lock = maxf(0.0, f.lock - dt * 2.0)
		# 機砲
		var lead := to + t.vel() * (d / 1000.0) - f.vel() * (d / 1000.0) * 0.3
		if d < GUN_RANGE and f.fwd().angle_to(lead) < 0.12:
			f.firing = true
			if f.gun_cd <= 0.0:
				f.gun_cd = 0.12
				if rng.randf() < (0.12 + f.skill * 0.32) * ordered * (1.0 - t.evasion * 0.35) * _shelter(t):
					_damage(t, 4.0, f, false)
	var m := incoming(f)
	if m and f.flares > 0 and f.flare_cd <= 0.0 and m.pos.distance_to(f.pos) < 650.0:
		f.flares -= 1
		f.flare_cd = 2.2
		_emit("flare", f)
		for k in missiles:
			if k.target == f and rng.randf() < 1.0 - (0.7 - f.evasion * 0.45) * _shelter(f):
				k.target = null
				k.life = minf(k.life, 1.5)


## 被掩護或奉命脫離的人比較難被打中（1 = 沒有保護）
func _shelter(f: Fighter) -> float:
	return 0.5 if f == ward or f.state == Fighter.State.RETREAT else 1.0


func _launch(f: Fighter, t: Fighter) -> void:
	f.missiles -= 1
	f.missile_cd = 7.0
	f.lock = 0.0
	var m := Missile.new()
	_mid += 1
	m.id = _mid
	m.owner = f
	m.target = t
	m.pos = f.pos - f.basis.y * 6.0
	m.prev_pos = m.pos
	m.dir = f.fwd()
	missiles.append(m)
	_emit("launch", f, {"target": t})
	_emit("missile_in", t, {"target": f})
	t.stress += 25.0 * (1.0 - t.composure)
	if f.missiles == 0:
		_emit("no_missiles", f)


func _update_missile(m: Missile, dt: float) -> void:
	m.prev_pos = m.pos
	m.life -= dt
	if m.life <= 0.0:
		m.dead = true
		return
	if m.target and not m.target.flying():
		m.target = null
	if m.target:
		var to := m.target.pos - m.pos
		var lead := to + m.target.vel() * (to.length() / MISSILE_SPEED) * 0.8
		var ang := m.dir.angle_to(lead)
		if ang > 1.3:
			m.target = null
		elif ang > 0.0005:
			m.dir = m.dir.rotated(m.dir.cross(lead).normalized(), minf(ang, MISSILE_TURN * dt)).normalized()
	m.pos += m.dir * MISSILE_SPEED * dt
	if m.target and Geometry3D.get_closest_point_to_segment(m.target.pos, m.prev_pos, m.pos).distance_to(m.target.pos) < 22.0:
		m.dead = true
		_emit("boom", null, {"pos": m.pos})
		_damage(m.target, rng.randf_range(36.0, 54.0), m.owner, true)


func _damage(t: Fighter, amount: float, by: Fighter, big: bool) -> void:
	if not t.flying():
		return
	var before := t.hp
	t.hp -= amount
	t.stress += amount * 0.9 * (1.0 - t.composure)
	if t.hp > 0.0:
		if before > 35.0 and t.hp <= 35.0:
			_emit("hp_low", t)
		elif big:
			_emit("hit", t)
		if big:
			var saved_one := _rescue(t, by)
			if saved_one:   # 咬尾的敵機被打到，只能放棄追擊
				t.defend_t = 5.0
				saved_one.threat = null
		return
	t.hp = 0.0
	t.threat = null
	t.fate = Fighter.Fate.EJECTED if rng.randf() < 0.45 else Fighter.Fate.KIA
	by.kills += 1
	_emit("down", t, {"target": by, "pos": t.pos})
	_emit("kill" if by.kills == 1 else "kill_multi", by, {"target": t})
	_rescue(t, by)
	if t.team == 0:
		_emit("eject" if t.fate == Fighter.Fate.EJECTED else "kia", t)
		for f in team_flying(0):
			f.stress += 45.0 * (1.0 - f.composure)
		var mourner: Fighter = _any_ally(t)
		for f in team_flying(0):
			if f.saved_by == t:
				mourner = f
		_emit("ally_eject" if t.fate == Fighter.Fate.EJECTED else "ally_kia", mourner, {"other": t})
		if team_flying(0).size() == 1:
			_emit("alone", team_flying(0)[0])
	elif team_flying(1).size() == 1:
		_emit("last_enemy", _any_ally(null), {"target": team_flying(1)[0]})


## by 打中了正咬著隊友的 pursuer → 記為救援，回傳被救的人
func _rescue(pursuer: Fighter, by: Fighter) -> Fighter:
	var v := pursuer.target
	if v == null or v == by or v.team != by.team or not v.flying() or v.pos.distance_to(pursuer.pos) > 1800.0:
		return null
	if v.threat != pursuer and v != ward and pursuer.fwd().angle_to(v.pos - pursuer.pos) > 0.9:
		return null
	if v.saved_by != by:
		by.saves += 1
		_emit("saved", v, {"other": by})
	v.saved_by = by
	return v


func _check_end() -> void:
	for f in fighters:
		if f.flying() and f.state == Fighter.State.RETREAT and Vector2(f.pos.x, f.pos.z).length() > ARENA + 500.0:
			f.fate = Fighter.Fate.WITHDRAWN
			f.threat = null
			_emit("withdrawn", f)
	if team_flying(1).is_empty():
		result = Result.WIN
	elif team_flying(0).is_empty():
		result = Result.LOSE
	elif time > TIME_LIMIT:
		result = Result.DRAW
	if result != Result.ONGOING:
		_emit(["", "win", "lose", "draw"][result], _any_ally(null))


func _any_ally(exclude: Fighter) -> Fighter:
	var pool := team_flying(0).filter(func(f: Fighter) -> bool: return f != exclude)
	return null if pool.is_empty() else pool[rng.randi() % pool.size()]


func _emit(type: String, who: Fighter, extra := {}) -> void:
	extra["type"] = type
	extra["who"] = who
	events.append(extra)
