class_name BattleSim
extends RefCounted
## 小隊對小隊的空戰模擬。不依賴場景樹，可以無畫面大量執行來調平衡。

const ARENA := 8300.0
const CEILING := 5500.0
const TIME_LIMIT := 300.0

# 飛行模型（公尺、秒）。改這幾個數字就能調整能量感
const GRAVITY := 17.0          ## 位能與動能互換的比例，比現實的 9.8 誇張
const THRUST := 46.0           ## 全推力加速度
const TOP_SPEED := 600.0       ## 全推力平飛極速
const DRAG := THRUST / (TOP_SPEED * TOP_SPEED)
const CORNER_SPEED := 330.0    ## 轉彎率最高的速度；更快或更慢都轉不動
const TURN_RATE := 0.74        ## 最佳速度下的轉彎率（弧度/秒）
const TURN_COST := 82.0        ## 全力轉彎時每秒損失的速度
const STALL_SPEED := 160.0
const LOW_ENERGY := 245.0

const MISSILE_SPEED := 980.0
const MISSILE_TURN := 1.0
const MISSILE_RANGE := 3400.0
const GUN_RANGE := 1100.0
const MUZZLE_SPEED := 1100.0      ## 子彈相對於飛機的初速
const GUN_INTERVAL := 0.05
const GUN_DAMAGE := 5.0
const HIT_RADIUS := 9.0
const KIA_CHANCE := 0.08         ## 被擊落時來不及跳傘的機率；陣亡要少見才有份量
const MISSILE_DAMAGE := 52.0     ## 滿血 100，兩發擊落
const INGRESS := Vector3(5600, 1200, -2600)   ## 攻擊隊的側翼航點
const AGM_DAMAGE := 50.0
const AGM_RANGE := 2600.0
const SAM_RANGE := 3800.0
const AAA_RANGE := 1500.0

enum Result { ONGOING, WIN, LOSE, DRAW }

const ALLY_FLIGHTS := ["蒼鷺", "白鷗", "夜鷹"]
const ENEMY_FLIGHTS := ["赤蠍", "黑蟒", "灰狼", "血隼"]
## 每個小隊的 1~4 號機。nick 是隊友之間私下叫的綽號
const ROSTER := [[
	{"nick": "鐵砧", "persona": "vet", "tag": "老鳥", "skill": 0.62, "evasion": 0.65,
		"composure": 0.95, "aggression": 0.5, "obedience": 1.0},
	{"nick": "麻雀", "persona": "rookie", "tag": "菜鳥", "skill": 0.4, "evasion": 0.42,
		"composure": 0.25, "aggression": 0.45, "obedience": 1.0},
	{"nick": "鬼牌", "persona": "ace", "tag": "狂人", "skill": 0.8, "evasion": 0.55,
		"composure": 0.75, "aggression": 0.95, "obedience": 0.45},
	{"nick": "燈塔", "persona": "care", "tag": "老媽子", "skill": 0.52, "evasion": 0.55,
		"composure": 0.7, "aggression": 0.4, "obedience": 1.0},
], [
	{"nick": "野狗", "persona": "ace", "tag": "狂人", "skill": 0.74, "evasion": 0.6,
		"composure": 0.7, "aggression": 0.9, "obedience": 0.6},
	{"nick": "郵差", "persona": "care", "tag": "老好人", "skill": 0.55, "evasion": 0.55,
		"composure": 0.75, "aggression": 0.4, "obedience": 1.0},
	{"nick": "汽水", "persona": "rookie", "tag": "菜鳥", "skill": 0.45, "evasion": 0.45,
		"composure": 0.35, "aggression": 0.6, "obedience": 1.0},
	{"nick": "算盤", "persona": "vet", "tag": "老鳥", "skill": 0.58, "evasion": 0.62,
		"composure": 0.9, "aggression": 0.45, "obedience": 1.0},
], [
	{"nick": "掌櫃", "persona": "care", "tag": "老好人", "skill": 0.58, "evasion": 0.62,
		"composure": 0.85, "aggression": 0.4, "obedience": 1.0},
	{"nick": "小刀", "persona": "ace", "tag": "狂人", "skill": 0.72, "evasion": 0.55,
		"composure": 0.7, "aggression": 0.85, "obedience": 0.6},
	{"nick": "羅盤", "persona": "vet", "tag": "老鳥", "skill": 0.6, "evasion": 0.6,
		"composure": 0.9, "aggression": 0.5, "obedience": 1.0},
	{"nick": "豆花", "persona": "rookie", "tag": "菜鳥", "skill": 0.42, "evasion": 0.45,
		"composure": 0.3, "aggression": 0.45, "obedience": 1.0},
]]

var rng := RandomNumberGenerator.new()
var fighters: Array[Fighter] = []
var missiles: Array[Missile] = []
var bullets: Array[Bullet] = []
var events: Array[Dictionary] = []   ## 每步累積，由外部呼叫 drain() 取走
var time := 0.0
var mission: Mission
var grounds: Array[Ground] = []
var done := false              ## 機場已摧毀，正在返航
var done_t := 0.0
var result := Result.ONGOING
var squads: Array[Squad] = []
var _mid := 0


## roles：每個我方小隊的任務，Order.NONE 代表留守不出擊
func _init(battle_seed: int, m: Mission = null, roles: Array = [Squad.Order.AIR, Squad.Order.STRIKE]) -> void:
	rng.seed = battle_seed
	mission = m if m else Mission.new()
	var going := roles.filter(func(o: int) -> bool: return o != Squad.Order.NONE).size()
	var lane := 0
	for g in roles.size():
		if roles[g] == Squad.Order.NONE:
			continue
		var sq := _squad(0, g, ALLY_FLIGHTS[g])
		for i in 4:
			var f := _spawn(sq, i, lane, going)
			for k: String in ROSTER[g][i]:
				f.set(k, ROSTER[g][i][k])
		lane += 1
		_loadout(sq, roles[g])
	for g in mission.cap + mission.reserve:
		var sq := _squad(1, g, ENEMY_FLIGHTS[g])
		var waiting := g >= mission.cap
		if waiting:
			sq.launch_at = 45.0 + 40.0 * (g - mission.cap)
		for i in 4:
			var f := _spawn(sq, i, g, mission.cap)
			f.nick = f.callsign
			f.persona = "enemy"
			f.gear = mission.gear()
			f.skill = clampf(mission.skill * f.gear + rng.randf_range(-0.1, 0.1), 0.1, 0.95)
			f.evasion = clampf(mission.skill * f.gear + rng.randf_range(-0.1, 0.1), 0.1, 0.95)
			f.aggression = 0.6
			f.composure = 1.0
			if waiting:
				f.fate = Fighter.Fate.HANGAR
	_build_base()
	_emit("start", null)


func _squad(team: int, index: int, title: String) -> Squad:
	var sq := Squad.new()
	sq.team = team
	sq.index = index
	sq.name = title
	squads.append(sq)
	return sq


## 任務決定掛載：對地隊帶對地飛彈，只留兩發空對空自衛
func _loadout(sq: Squad, order: int) -> void:
	sq.order = order as Squad.Order
	for f in sq.members:
		f.agm = 4 if order == Squad.Order.STRIKE else 0
		f.missiles = 2 if order == Squad.Order.STRIKE else 6
		if order in [Squad.Order.STRIKE, Squad.Order.ESCORT]:   # 牽制隊先接敵，攻擊隊晚一步從側翼進場
			f.pos += Vector3(1500.0, -900.0, 1500.0)
			f.prev_pos = f.pos


func _build_base() -> void:
	var list := [["RUNWAY", "跑道", Vector2(0, 0), true], ["HANGAR", "機庫", Vector2(-330, 190), true],
		["HANGAR", "機庫", Vector2(300, 200), true], ["TOWER", "塔台", Vector2(20, 230), true], ["FUEL", "油庫", Vector2(-560, -200), true]]
	var sams := [Vector2(620, -330), Vector2(-700, 380), Vector2(80, -520)]
	var guns := [Vector2(330, -220), Vector2(-250, 420), Vector2(600, 330)]
	for i in mission.sam:
		list.append(["SAM", "防空飛彈", sams[i], false])
	for i in mission.aaa:
		list.append(["AAA", "防空砲", guns[i], false])
	for d: Array in list:
		var g := Ground.new()
		g.kind = d[0]
		g.name = d[1]
		g.pos = Terrain.BASE + Vector3(d[2].x, 6.0, d[2].y)
		g.key = d[3]
		if not g.key:
			g.hp = 50.0
		g.cd = rng.randf_range(0.0, 6.0)
		grounds.append(g)


func _spawn(sq: Squad, slot: int, lane: int, lanes: int) -> Fighter:
	var f := Fighter.new()
	f.id = fighters.size()
	f.team = sq.team
	f.squad = sq
	f.flight = sq.index
	f.slot = slot
	f.callsign = "%s%d" % [sq.name, slot + 1]
	var mine := sq.team == 0
	f.pos = Vector3((slot - 1.5) * 260.0 + (lane - (lanes - 1) * 0.5) * 1700.0,
		2600.0 + rng.randf_range(-250, 250), (6200.0 if mine else -2200.0) + absf(slot - 1.5) * (120.0 if mine else -120.0))
	f.basis = Basis.looking_at(Vector3(0, 0, -1.0 if mine else 1.0))
	f.prev_pos = f.pos
	f.prev_basis = f.basis
	f.think = rng.randf() * 0.25
	fighters.append(f)
	sq.members.append(f)
	return f


## 解除物件間的循環參照，否則 RefCounted 不會釋放
func dispose() -> void:
	for f in fighters:
		f.target = null
		f.threat = null
		f.ward = null
		f.saved_by = null
		f.squad = null
		f.goal = null
	for sq in squads:
		sq.members.clear()
		sq.led_by = null
	squads.clear()
	grounds.clear()
	missiles.clear()
	bullets.clear()
	events.clear()
	fighters.clear()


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

func can_order(order: Squad.Order, sq: Squad) -> bool:
	return result == Result.ONGOING and not done and sq != null and sq.team == 0 and sq.leader() != null \
		and (sq.order != order or (order == Squad.Order.STRIKE and sq.agm() == 0 and not sq.strafe))


## 改派任務。沒有次數限制；隊長可能抗命，那時回傳 false。
func give_order(order: Squad.Order, sq: Squad) -> bool:
	if not can_order(order, sq):
		return false
	var ldr := sq.leader()
	var info := {"order": order, "squad": sq.name, "group": _strikers_name(sq)}
	_emit("order", null, info.duplicate())
	# 還有戰力時，不服輸的隊長可能不肯護航或撤退
	if order in [Squad.Order.ESCORT, Squad.Order.WITHDRAW] and sq.fighting().size() > 2 and rng.randf() > ldr.obedience:
		_emit("refuse_support" if order == Squad.Order.ESCORT else "refuse_withdraw", ldr, info)
		return false
	_assign(sq, order)
	sq.strafe = order == Squad.Order.STRIKE and sq.agm() == 0
	_emit(["", "ack_air", "ack_strike", "ack_escort", "ack_withdraw"][order], ldr, info)
	return true


func _assign(sq: Squad, order: Squad.Order) -> void:
	sq.order = order
	sq.think = 0.0
	for f in sq.fighting():
		f.think = 0.0
		f.ward = null
		f.goal = null
		if order == Squad.Order.WITHDRAW:
			f.state = Fighter.State.RETREAT


## 護航對象：還在執行對地任務的小隊
func striker_squad(except: Squad = null) -> Squad:
	for q in squads:
		if q.team == 0 and q != except and q.order == Squad.Order.STRIKE and q.leader():
			return q
	return null


func _strikers_name(sq: Squad) -> String:
	var q := striker_squad(sq)
	return q.name if q else "攻擊隊"


func base_left() -> int:
	return grounds.filter(func(g: Ground) -> bool: return g.key and g.alive()).size()


func base_total() -> int:
	return grounds.filter(func(g: Ground) -> bool: return g.key).size()


func runway_ok() -> bool:
	return grounds[0].alive()


# ---------------------------------------------------------------- 隊長

## 隊長每秒分配一次：派人救援、叫重傷的隊員回家、回報彈藥
func _lead(sq: Squad, dt: float) -> void:
	var ldr := sq.leader()
	if ldr == null:
		return
	if sq.led_by != ldr:
		if sq.led_by:
			_emit("take_lead", ldr, {"other": sq.led_by, "group": sq.name})
		sq.led_by = ldr
	sq.think -= dt
	if sq.think > 0.0 or ldr.panic_t > 0.0:   # 隊長慌了，全隊就沒人指揮
		return
	sq.think = 1.0
	if sq.order == Squad.Order.STRIKE and sq.agm() == 0 and not sq.strafe and not _agm_in_air(sq):
		_emit("no_agm", ldr)
		sq.order = Squad.Order.AIR            # 掛載用完，自動轉為空戰
	elif sq.order in [Squad.Order.AIR, Squad.Order.ESCORT] and team_flying(1).is_empty() and base_left() > 0 and striker_squad(sq) == null:
		sq.order = Squad.Order.STRIKE         # 天上沒敵機了，用機砲收掉剩下的設施
		sq.strafe = true
		_emit("ack_strike", ldr)
	var mine := sq.fighting()
	for f in mine:
		if f != ldr and f.hp < 30.0 and f.in_danger() and rng.randf() < ldr.composure * (1.0 - ldr.aggression * 0.6) \
				and rng.randf() < f.obedience:
			f.state = Fighter.State.RETREAT
			f.ward = null
			_emit("lead_home", ldr, {"other": f})
			_emit("ack_retreat", f)
			return
	# 一次處理一個救援；對地隊專心投彈，不回頭救人；護航隊先救攻擊隊
	if sq.order == Squad.Order.STRIKE or mine.any(func(f: Fighter) -> bool: return f.ward != null):
		return
	var pool := mine.duplicate()
	var strikers := striker_squad(sq)
	if sq.order == Squad.Order.ESCORT and strikers:
		pool = strikers.fighting() + mine
	for v: Fighter in pool:
		if v.threat == null or v.covered_t > 0.0:
			continue
		if rng.randf() > ldr.composure * (1.0 - ldr.aggression * 0.4):
			continue
		var helpers := mine.filter(func(f: Fighter) -> bool: return f != v and f.threat == null)
		helpers.sort_custom(func(a: Fighter, b: Fighter) -> bool:
			return a.pos.distance_squared_to(v.pos) < b.pos.distance_squared_to(v.pos))
		var count := 2 if sq.order == Squad.Order.ESCORT else 1
		for h: Fighter in helpers.slice(0, count):
			h.ward = v
			h.ward_t = 9.0
			h.think = 0.0
			v.covered_t = 9.0
		if not helpers.is_empty():
			_emit("lead_cover", ldr if ldr != v else helpers[0], {"other": v})
		return


func _agm_on(g: Ground) -> int:
	return missiles.filter(func(m: Missile) -> bool: return m.ground == g).size()


func _agm_in_air(sq: Squad) -> bool:
	return missiles.any(func(m: Missile) -> bool: return m.ground != null and m.owner and m.owner.squad == sq)


# ---------------------------------------------------------------- 機場

func _update_base(dt: float) -> void:
	for sq in squads:
		if sq.launch_at >= 0.0 and time >= sq.launch_at and runway_ok():
			sq.launch_at = -1.0
			for f in sq.members:
				f.fate = Fighter.Fate.FLYING
				f.pos = Terrain.BASE + Vector3((f.slot - 1.5) * 170.0, 420.0 + f.slot * 60.0, 250.0)
				f.prev_pos = f.pos
				f.speed = 300.0
				f.basis = Basis.looking_at(Vector3(0, 0.25, 1).normalized())
			_emit("reinforce", null, {"group": sq.name})
	for g in grounds:
		if not g.alive() or g.kind not in ["SAM", "AAA"]:
			continue
		g.cd -= dt
		if g.cd > 0.0:
			continue
		var reach := SAM_RANGE if g.kind == "SAM" else AAA_RANGE
		var best: Fighter
		var best_d := reach
		for f in fighters:
			if f.team == 0 and f.flying():
				var d := f.pos.distance_to(g.pos)
				if d < best_d and f.pos.y > g.pos.y + 100.0:
					best_d = d
					best = f
		if best == null:
			g.cd = 0.5
		elif g.kind == "SAM":
			g.cd = 13.0
			var m := Missile.new()
			_mid += 1
			m.id = _mid
			m.team = 1
			m.target = best
			m.pos = g.pos + Vector3.UP * 8.0
			m.prev_pos = m.pos
			m.dir = m.pos.direction_to(best.pos)
			m.speed = 350.0
			missiles.append(m)
			_emit("sam", best, {"pos": m.pos})
		else:
			var b := Bullet.new()
			b.team = 1
			b.pos = g.pos + Vector3.UP * 5.0
			b.prev_pos = b.pos
			var tof := best_d / 1000.0
			var spread := 0.035
			var aim := (best.pos + best.vel() * tof - b.pos).normalized()
			b.vel = (aim + Vector3(rng.randfn(0, spread), rng.randfn(0, spread), rng.randfn(0, spread))).normalized() * 1000.0
			b.life = 1.6
			b.damage = 4.0
			bullets.append(b)
			g.burst += 1
			g.cd = 0.09 if g.burst % 14 != 0 else 2.2


func _hit_ground(g: Ground, amount: float, by: Fighter) -> void:
	if not g.alive():
		return
	g.hp -= amount
	if g.alive():
		return
	_emit("ground_down", by if by and by.flying() else null, {"ground": g, "pos": g.pos, "group": g.name})
	if g.kind == "RUNWAY" and squads.any(func(q: Squad) -> bool: return q.launch_at >= 0.0):
		_emit("runway_down", null)
	if base_left() == 0 and not done:
		done = true
		_emit("base_down", _any_ally(null))
		for sq in squads:
			if sq.team == 0 and sq.leader():
				_assign(sq, Squad.Order.WITHDRAW)


## 選地面目標：先壓制防空和跑道，並避免全隊擠同一個
func _pick_ground(f: Fighter) -> Ground:
	var best: Ground
	var best_s := INF
	for g in grounds:
		if not g.alive():
			continue
		var s := 1000.0 + f.pos.distance_to(g.pos) * 0.2
		if g.kind == "RUNWAY":
			s -= 500.0
		elif g.kind == "SAM":
			s -= 450.0 if f.slot % 2 == 0 else 0.0
		elif g.kind == "AAA":
			s += 700.0
		for a in f.squad.members:
			if a != f and a.flying() and a.goal == g:
				s += 350.0
		for m in missiles:            # 已經有足夠的飛彈在路上
			if m.ground == g:
				s += 500.0
		if s < best_s:
			best_s = s
			best = g
	return best


# ---------------------------------------------------------------- 主迴圈

func step(dt: float) -> void:
	if result != Result.ONGOING:
		return
	time += dt
	for sq in squads:
		if sq.team == 0:
			_lead(sq, dt)
	_update_base(dt)
	for f in fighters:
		f.prev_pos = f.pos
		f.prev_basis = f.basis
		if f.flying():
			_update_fighter(f, dt)
	_update_bullets(dt)
	for m in missiles:
		_update_missile(m, dt)
	missiles = missiles.filter(func(m: Missile) -> bool: return not m.dead)
	_check_end()


func _update_fighter(f: Fighter, dt: float) -> void:
	f.missile_cd -= dt
	f.gun_cd -= dt
	f.burst_t -= dt
	f.flare_cd -= dt
	f.jink_t -= dt
	f.panic_t -= dt
	f.defend_t -= dt
	f.extend_t -= dt
	f.egress_t -= dt
	f.covered_t -= dt
	f.ward_t -= dt
	if f.ward and (f.ward_t <= 0.0 or not f.ward.flying()):
		f.ward = null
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

	if f.target == null or not f.target.flying() or rng.randf() < 0.06 or f.ward or (f.team == 1 and f.target.covered_t > 0.0):
		var t := _pick_target(f)
		if t != f.target:
			f.target = t
			f.lock = 0.0

	if f.state == Fighter.State.RETREAT:
		return
	if incoming(f) and incoming(f).pos.distance_to(f.pos) < 2300.0:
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
	# 看到曳光彈就變向：打亂對方的提前量
	if f.threat and f.threat.firing and f.panic_t <= 0.0 and rng.randf() < 0.35 + f.evasion * 0.6 - f.aggression * 0.2:
		f.defend_t = maxf(f.defend_t, 1.6)
		f.jink_t = minf(f.jink_t, rng.randf_range(0.0, 0.7))
	f.aim_err = Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * (1.0 - f.skill) * 0.03
	# 速度耗光時先放掉急轉，把能量補回來
	if f.speed < LOW_ENERGY and f.extend_t <= 0.0:
		var close: bool = f.target != null and f.target.pos.distance_to(f.pos) < 700.0 \
			and f.fwd().angle_to(f.target.pos - f.pos) < 0.35
		if not close:
			f.extend_t = rng.randf_range(3.5, 5.5)
			_emit("low_energy", f)
	if f.defend_t > 0.0:
		f.state = Fighter.State.DEFEND
	elif f.squad.order == Squad.Order.STRIKE and grounds.any(func(g: Ground) -> bool: return g.alive()):
		f.state = Fighter.State.STRIKE
		if f.goal == null or not f.goal.alive() or f.egress_t > 0.0:
			f.goal = _pick_ground(f)
		elif f.agm > 0 and _agm_on(f.goal) * AGM_DAMAGE >= f.goal.hp:
			f.goal = _pick_ground(f)      # 路上的飛彈已經夠了，換下一個
	elif f.ward:
		f.state = Fighter.State.COVER
	else:
		f.state = Fighter.State.ATTACK


func _on_tail(e: Fighter, f: Fighter) -> bool:
	var to := f.pos - e.pos
	return to.length() < 1900.0 and e.fwd().angle_to(to) < 0.5 and f.fwd().dot(to.normalized()) > 0.2


func _pick_target(f: Fighter) -> Fighter:
	if f.team == 1 and f.target and f.target.covered_t > 0.0 and rng.randf() < 0.5:
		# 掩護火力會逼咬尾的敵機轉頭應付
		for a in team_flying(0):
			if a.ward == f.target and a.target == f and a.pos.distance_to(f.pos) < 2600.0:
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
			if f.team == 1:
				if e.target == f and to.length() < 3500.0:
					s *= 0.3       # 有人纏著我，沒空去管別人：這就是牽制
				elif e.squad.order == Squad.Order.STRIKE:
					s *= 0.5       # 沒被纏住就去攔截攻擊隊
			elif f.squad.order == Squad.Order.ESCORT:
				var q := striker_squad(f.squad)
				if q:
					if e.pos.distance_to(q.centre()) > 3600.0:
						continue   # 不追遠，守在攻擊隊旁邊
					if e.target and e.target.squad == q:
						s *= 0.3
			elif f.squad.order == Squad.Order.AIR and e.target and e.target.squad.order == Squad.Order.STRIKE:
				s *= 0.7
			if e.target and e.target.threat == e and e.target.squad == f.squad:
				s *= 0.5   # 正咬著自己小隊的敵機不能放著不管
			if e.state == Fighter.State.RETREAT:
				s *= 3.0   # 脫離中的敵人通常不值得追
		if s < best_s:
			best_s = s
			best = e
	return best


func _steer(f: Fighter, dt: float) -> void:
	var fw := f.fwd()
	var want := fw
	var throttle := 1.0
	var agility := 0.88 + f.evasion * 0.24
	var m := incoming(f)
	var ground := Terrain.height(f.pos)
	match f.state:
		Fighter.State.RETREAT:
			# 往最近的邊界衝，但避開追兵的方向，並用高度換速度
			want = Vector3(f.pos.x, 0, f.pos.z).normalized() * 0.6 + Vector3(0, -0.06 if f.pos.y - ground > 1200.0 else 0.02, 0.4)
			if f.threat:
				want += (f.pos - f.threat.pos).normalized() * 0.5
			if m and m.pos.distance_to(f.pos) < 1300.0:
				want = _break_dir(f, m.dir)
		Fighter.State.EVADE:
			if m:
				want = _break_dir(f, m.dir)
				agility *= 1.12
		Fighter.State.DEFEND, Fighter.State.PANIC:
			if f.jink_t <= 0.0:
				f.jink_t = rng.randf_range(1.2, 2.8)
				var s := 1.0 if rng.randf() < 0.5 else -1.0
				# 有速度就往上拉換高度，沒速度就俯衝換速度
				var climb := rng.randf_range(0.2, 0.9) if f.speed > 340.0 else rng.randf_range(-0.8, 0.1)
				f.jink = f.basis.x * s + Vector3.UP * climb
			want = fw * 0.3 + f.jink
			if f.state == Fighter.State.PANIC:
				agility *= 0.8
		Fighter.State.STRIKE:
			var to := f.goal.pos - f.pos if f.goal else Vector3.FORWARD
			var flat := Vector2(to.x, to.z).length()
			if f.egress_t > 0.0:
				want = Vector3(fw.x, 0, fw.z).normalized() + Vector3.UP * 0.35 + f.jink * 0.5
			elif flat > 3600.0:
				# 低空從側翼繞過空戰區，再轉向機場
				if f.pos.z > INGRESS.z + 700.0:
					to = INGRESS - f.pos
				want = Vector3(to.x, (INGRESS.y - f.pos.y) * 1.2, to.z)
			else:
				want = to
				if flat < 750.0 or fw.angle_to(to) > 1.2 and flat < 1500.0:
					f.egress_t = rng.randf_range(5.0, 7.0)
					f.jink = f.basis.x * (1.0 if rng.randf() < 0.5 else -1.0)
		_:
			if f.target == null or not f.target.flying():
				# 沒有目標：護航跟著攻擊隊，其他人在機場上空盤旋
				var q := striker_squad(f.squad) if f.squad.order == Squad.Order.ESCORT else null
				var post := (q.centre() + Vector3.UP * 350.0) if q else Terrain.BASE + Vector3.UP * 2200.0
				if f.pos.distance_to(post) > 900.0:
					want = post - f.pos
				else:
					want = fw + f.basis.x * 0.3
				throttle = 0.8
			elif f.target:
				var to := f.target.pos - f.pos
				var d := to.length()
				var ang := fw.angle_to(to)
				want = to + f.target.vel() * minf(d / (MUZZLE_SPEED + f.speed), 1.4)
				if d < 1500.0:
					want = gun_aim(f, f.target)
					# 咬尾：配合對方速度，留在機砲距離內
					var spd := clampf(f.target.speed + (d - 420.0) * 0.22, 230.0, TOP_SPEED)
					throttle = clampf(0.5 + (spd - f.speed) * 0.03, -0.8, 1.0)
					var closing := (f.vel() - f.target.vel()).dot(to / maxf(d, 1.0))
					if ang > 0.6 and closing > 90.0 and f.speed > CORNER_SPEED:
						want += Vector3.UP * d * 0.55     # 高位 Yo-Yo：拉高減速，避免衝過頭
					if d < maxf(130.0, closing * 0.75) and f.fwd().dot(f.target.fwd()) < 0.5:
						want = fw + f.basis.y * 0.8       # 避免對撞
				elif d > 3000.0:
					want.y += 250.0                       # 接敵前先存高度
				elif f.speed < 280.0 and f.pos.y - ground > 1500.0:
					want.y -= d * 0.25                    # 低位 Yo-Yo：俯衝追速度
				if f.state == Fighter.State.COVER:
					agility *= 1.15
	want = want.normalized()
	if f.extend_t > 0.0 and f.state != Fighter.State.EVADE:
		var dive := -0.28 if f.pos.y - ground > 1100.0 else 0.0
		want = (Vector3(fw.x, 0, fw.z).normalized() + Vector3.UP * dive).normalized().lerp(want, 0.18).normalized()
		throttle = 1.0
		if f.speed > 400.0:
			f.extend_t = 0.0
	# 友機間隔
	for a in fighters:
		if a != f and a.flying():
			var away := f.pos - a.pos
			var gap := away.length()
			if gap < 150.0 and gap > 0.1:
				want += away / gap * (1.0 - gap / 150.0) * 1.2
	# 邊界
	if f.state != Fighter.State.RETREAT:
		var flat := Vector3(f.pos.x, 0, f.pos.z)
		if flat.length() > ARENA:
			want += -flat.normalized() * clampf((flat.length() - ARENA) / 500.0, 0.0, 3.0)
	if f.pos.y > CEILING:
		want.y -= clampf((f.pos.y - CEILING) / 300.0, 0.0, 3.0)
	if f.speed < STALL_SPEED + 30.0:
		want.y = minf(want.y, -0.35)                      # 快失速，機頭自然下沉
	# 地面：算出改平需要多少高度，不夠就優先拉起
	var turn := TURN_RATE * agility * _turn_factor(f.speed)
	var ahead := maxf(ground, maxf(Terrain.height(f.pos + f.vel() * 1.5), Terrain.height(f.pos + f.vel() * 3.5)))
	var dive_ang := maxf(0.0, -asin(clampf(fw.y, -1.0, 1.0)))
	var need := f.speed / turn * (1.0 - cos(dive_ang)) * 1.35 + 230.0
	var room := f.pos.y - ahead - need
	if room < 200.0:
		var pull := clampf((200.0 - room) / 200.0, 0.0, 1.0)
		var level := Vector3(fw.x, 0, fw.z)
		if level.length() < 0.05:
			level = Vector3(f.basis.y.x, 0, f.basis.y.z)
		want = want.normalized().lerp(level.normalized() + Vector3.UP * (0.15 + pull * 0.6), pull)
	if want.length_squared() < 0.0001:
		want = fw
	# 速度不足又沒有立即威脅時，只用撐得住的轉彎率，不硬拉
	if f.state != Fighter.State.EVADE and room > 200.0:
		turn *= clampf(remap(f.speed, 230.0, 370.0, 0.55, 1.0), 0.55, 1.0)
	# 進入機砲距離時收緊瞄準，否則機頭會一直落後提前點
	var aiming: bool = f.state in [Fighter.State.ATTACK, Fighter.State.COVER] and f.target != null \
		and f.target.pos.distance_to(f.pos) < 1300.0
	var old_vel := f.vel()
	var used := _rotate_to(f, want.normalized(), turn, dt, 0.04 if aiming else 0.1)
	# 能量：推力 − 空氣阻力 − 轉彎誘導阻力 − 爬升
	var accel := THRUST * maxf(throttle, 0.0) + 26.0 * minf(throttle, 0.0)
	if f.agm > 0:
		accel -= 5.0                      # 對地掛載很重，飛不快
	accel -= DRAG * f.speed * f.speed / f.gear
	accel -= TURN_COST * pow(used / TURN_RATE, 2.0)
	accel -= GRAVITY * f.fwd().y
	f.accel = lerpf(f.accel, accel, 1.0 - exp(-4.0 * dt))
	f.throttle = throttle
	f.speed = clampf(f.speed + accel * dt, STALL_SPEED - 20.0, 720.0)
	f.turn_accel = f.turn_accel.lerp((f.vel() - old_vel) / dt, 1.0 - exp(-10.0 * dt))
	f.pos += f.vel() * dt
	f.pos.y = maxf(f.pos.y, Terrain.height(f.pos) + 40.0)


## 轉彎能力隨速度變化：慢時升力不足，快時受 G 力限制
func _turn_factor(speed: float) -> float:
	return speed / CORNER_SPEED if speed < CORNER_SPEED else CORNER_SPEED / speed


func _break_dir(f: Fighter, threat_dir: Vector3) -> Vector3:
	var side := f.fwd() - threat_dir * f.fwd().dot(threat_dir)
	if side.length() < 0.2:
		side = f.basis.x
	return side.normalized() + Vector3.UP * 0.15


## 轉向 want，回傳實際用掉的轉彎率
func _rotate_to(f: Fighter, want: Vector3, rate: float, dt: float, soft := 0.1) -> float:
	var fw := f.fwd()
	var ang := fw.angle_to(want)
	var turn := want - fw * fw.dot(want)
	var step := minf(ang, rate * clampf(ang / soft, 0.0, 1.0) * dt)
	var new_fw := fw
	if ang > 0.0005:
		var axis := fw.cross(want)
		if axis.length() < 0.001:
			axis = f.basis.x
		new_fw = fw.rotated(axis.normalized(), step).normalized()
	# 機身往轉彎方向壓坡度
	var up := Vector3.UP
	if turn.length() > 0.001:
		up += turn.normalized() * clampf(ang / 0.3, 0.0, 1.0) * 3.0
	up = up - new_fw * up.dot(new_fw)
	var cur := f.basis.y - new_fw * f.basis.y.dot(new_fw)
	if up.length() < 0.15:
		up = cur
	var blended := cur.normalized().lerp(up.normalized(), 1.0 - exp(-4.0 * dt))
	if blended.length() < 0.05:
		blended = cur + f.basis.x * 0.2
	f.basis = Basis.looking_at(new_fw, blended.normalized())
	return step / dt


# ---------------------------------------------------------------- 武器

func _weapons(f: Fighter, dt: float) -> void:
	f.firing = false
	if f.state == Fighter.State.STRIKE and f.goal and f.egress_t <= 0.0:
		_strike_weapons(f)
	var t := f.target
	if t == null or not t.flying() or f.state in [Fighter.State.EVADE, Fighter.State.PANIC, Fighter.State.RETREAT]:
		f.lock = 0.0
	else:
		var to := t.pos - f.pos
		var d := to.length()
		var ang := f.fwd().angle_to(to)
		var ordered := 1.0
		# 飛彈鎖定
		if d < MISSILE_RANGE and d > 600.0 and ang < 0.45:
			f.lock += dt * (0.4 + f.skill) * ordered
			if f.lock > 1.8 and f.missiles > 0 and f.missile_cd <= 0.0:
				_launch(f, t)
		else:
			f.lock = maxf(0.0, f.lock - dt * 2.0)
		# 機砲：機頭對準預判的提前點才開火，子彈沿機頭方向直線飛出
		var miss := f.fwd().angle_to(gun_aim(f, t))
		var window := 0.02 + 20.0 / maxf(d, 1.0)
		if d < GUN_RANGE and miss < window * (1.8 if f.burst_t > 0.0 else 1.0):
			if f.burst_t <= 0.0:
				_emit("guns", f, {"target": t})
			f.burst_t = 0.35       # 稍微偏離時仍把這一輪打完
		if f.burst_t > 0.0 and d < GUN_RANGE * 1.2:
			f.firing = true
			if f.gun_cd <= 0.0:
				f.gun_cd = GUN_INTERVAL
				_fire(f, ordered)
	var m := incoming(f)
	if m and f.flares > 0 and f.flare_cd <= 0.0 and m.pos.distance_to(f.pos) < 950.0:
		f.flares -= 1
		f.flare_cd = 2.2
		_emit("flare", f)
		for k in missiles:
			if k.target == f and rng.randf() < 1.0 - (0.7 - f.evasion * 0.45) * _shelter(f):
				k.target = null
				k.life = minf(k.life, 1.5)


## 被掩護或奉命脫離的人比較難被打中（1 = 沒有保護）
func _shelter(f: Fighter) -> float:
	if f.state == Fighter.State.RETREAT:
		return 0.5
	return 0.6 if f.covered_t > 0.0 else 1.0


## 對地：進入射程且機頭對準就發射，貼近時用機砲掃射
func _strike_weapons(f: Fighter) -> void:
	var to := f.goal.pos - f.pos
	var d := to.length()
	var ang := f.fwd().angle_to(to)
	if f.agm > 0 and d < AGM_RANGE and ang < 0.2 and f.missile_cd <= 0.0 and _agm_on(f.goal) * AGM_DAMAGE < f.goal.hp:
		f.agm -= 1
		f.missile_cd = 2.2
		var m := Missile.new()
		_mid += 1
		m.id = _mid
		m.owner = f
		m.ground = f.goal
		m.pos = f.pos - f.basis.y * 6.0
		m.prev_pos = m.pos
		m.dir = f.fwd()
		m.speed = f.speed + 150.0
		missiles.append(m)
		_emit("rifle", f, {"group": f.goal.name})
	elif d < 1300.0 and ang < 0.06 and f.gun_cd <= 0.0:
		f.firing = true
		f.gun_cd = GUN_INTERVAL
		_fire(f)
	elif d < 1300.0 and ang < 0.06:
		f.firing = true


## 射手認為該瞄準的方向。用目標現在的速度，加上部分目前的轉彎來預判；
## 子彈飛行途中目標若改變動作，預判就會落空。
func gun_aim(f: Fighter, t: Fighter) -> Vector3:
	var to := t.pos - f.pos
	var tof := to.length() / (MUZZLE_SPEED + f.speed)
	for i in 2:
		tof = (to + t.vel() * tof).length() / (MUZZLE_SPEED + f.speed)
	var lead := to + t.vel() * tof + t.turn_accel * (0.5 * tof * tof * (0.35 + 0.6 * f.skill))
	return lead + f.aim_err * lead.length()


func _fire(f: Fighter, ordered := 1.0) -> void:
	var b := Bullet.new()
	b.owner = f
	b.team = f.team
	b.pos = f.pos + f.fwd() * 18.0
	b.prev_pos = b.pos
	var spread := 0.004
	var dir := f.fwd() + Vector3(rng.randfn(0, spread), rng.randfn(0, spread), rng.randfn(0, spread))
	b.vel = dir.normalized() * (MUZZLE_SPEED + f.speed)
	b.damage = GUN_DAMAGE * ordered
	bullets.append(b)


func _update_bullets(dt: float) -> void:
	for b in bullets:
		b.prev_pos = b.pos
		b.pos += b.vel * dt
		b.life -= dt
		for t in fighters:
			if t.team == b.team or not t.flying():
				continue
			# 以目標為原點看子彈走過的線段，避免高速穿過去沒判定到
			var from := b.prev_pos - t.prev_pos
			var to := b.pos - t.pos
			if minf(from.length_squared(), to.length_squared()) > 10000.0:
				continue
			if Geometry3D.get_closest_point_to_segment(Vector3.ZERO, from, to).length() < HIT_RADIUS:
				b.life = 0.0
				_emit("gun_hit", t, {"pos": b.pos})
				_damage(t, b.damage * _shelter(t), b.owner, false)
				break
		if b.team == 0 and b.pos.y < Terrain.BASE.y + 40.0 and b.life > 0.0:
			for g in grounds:
				var flat := Vector2(b.pos.x - g.pos.x, b.pos.z - g.pos.z).length()
				if g.alive() and flat < (70.0 if g.kind == "RUNWAY" else 26.0):
					b.life = 0.0
					_emit("ground_hit", null, {"pos": b.pos})
					_hit_ground(g, b.damage * 0.6, b.owner)
					break
			if b.pos.y < Terrain.BASE.y - 20.0:
				b.life = 0.0
	bullets = bullets.filter(func(b: Bullet) -> bool: return b.life > 0.0)


func _launch(f: Fighter, t: Fighter) -> void:
	f.missiles -= 1
	f.missile_cd = 7.0
	f.lock = 0.0
	var m := Missile.new()
	_mid += 1
	m.id = _mid
	m.owner = f
	m.team = f.team
	m.target = t
	m.pos = f.pos - f.basis.y * 6.0
	m.prev_pos = m.pos
	m.dir = f.fwd()
	m.speed = f.speed + 200.0
	missiles.append(m)
	_emit("launch", f, {"target": t})
	_emit("missile_in", t, {"target": f})
	t.stress += 25.0 * (1.0 - t.composure)
	if f.missiles == 0:
		_emit("no_missiles", f)


func _update_missile(m: Missile, dt: float) -> void:
	m.prev_pos = m.pos
	m.life -= dt
	# 火箭燃燒 2.5 秒後開始減速，遠距離發射容易被甩掉
	m.speed = move_toward(m.speed, MISSILE_SPEED, 420.0 * dt) if m.life > 5.5 else m.speed - 75.0 * dt
	if m.life <= 0.0:
		m.dead = true
		return
	if m.ground:
		var aim := m.ground.pos - m.pos
		var turn := m.dir.angle_to(aim)
		if turn > 0.0005:
			m.dir = m.dir.rotated(m.dir.cross(aim).normalized(), minf(turn, 1.4 * dt)).normalized()
		m.pos += m.dir * m.speed * dt
		if Geometry3D.get_closest_point_to_segment(m.ground.pos, m.prev_pos, m.pos).distance_to(m.ground.pos) < 28.0:
			m.dead = true
			_emit("boom", null, {"pos": m.pos})
			_hit_ground(m.ground, AGM_DAMAGE, m.owner)
		return
	if m.target and not m.target.flying():
		m.target = null
	if m.target:
		var to := m.target.pos - m.pos
		var lead := to + m.target.vel() * (to.length() / m.speed) * 0.8
		var ang := m.dir.angle_to(lead)
		if ang > 1.3:
			m.target = null
		elif ang > 0.0005:
			m.dir = m.dir.rotated(m.dir.cross(lead).normalized(), minf(ang, MISSILE_TURN * dt)).normalized()
	m.pos += m.dir * m.speed * dt
	if m.target and Geometry3D.get_closest_point_to_segment(m.target.pos, m.prev_pos, m.pos).distance_to(m.target.pos) < 24.0:
		m.dead = true
		_emit("boom", null, {"pos": m.pos})
		_damage(m.target, MISSILE_DAMAGE, m.owner, true)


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
			var saved_one: Fighter = _rescue(t, by) if by else null
			if saved_one:   # 咬尾的敵機被打到，只能放棄追擊
				t.defend_t = 5.0
				saved_one.threat = null
		return
	t.hp = 0.0
	t.threat = null
	t.fate = Fighter.Fate.KIA if rng.randf() < KIA_CHANCE else Fighter.Fate.EJECTED
	if by:
		by.kills += 1
	_emit("down", t, {"target": by, "pos": t.pos})
	if by:
		_emit("kill" if by.kills == 1 else "kill_multi", by, {"target": t})
		_rescue(t, by)
	if t.team == 0:
		_emit("eject" if t.fate == Fighter.Fate.EJECTED else "kia", t)
		for f in team_flying(0):
			f.stress += 45.0 * (1.0 - f.composure)
		var mates := t.squad.active()
		var mourner: Fighter = _any_ally(t) if mates.is_empty() else mates[rng.randi() % mates.size()]
		for f in team_flying(0):
			if f.saved_by == t:
				mourner = f
		_emit("ally_eject" if t.fate == Fighter.Fate.EJECTED else "ally_kia", mourner, {"other": t})
		if team_flying(0).size() == 1 and not done:
			_emit("alone", team_flying(0)[0])
	elif team_flying(1).size() == 1 and squads.all(func(q: Squad) -> bool: return q.launch_at < 0.0 or not runway_ok()):
		_emit("last_enemy", _any_ally(null), {"target": team_flying(1)[0]})


## by 打中了正咬著隊友的 pursuer → 記為救援，回傳被救的人
func _rescue(pursuer: Fighter, by: Fighter) -> Fighter:
	var v := pursuer.target
	if v == null or v == by or v.team != by.team or not v.flying() or v.pos.distance_to(pursuer.pos) > 2600.0:
		return null
	if v.threat != pursuer and v.covered_t <= 0.0 and pursuer.fwd().angle_to(v.pos - pursuer.pos) > 0.9:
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
	if done:
		done_t += 1.0 / 60.0
		if team_flying(0).is_empty() or done_t > 16.0:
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
