class_name Operation
extends RefCounted
## 一場戰役的作戰命令：一連串地點與目標，照順序完成。總部每次只下一項。
## 敵方精英分散在各階段登場；主要目標要等前面的據點清掉才輪到。

const TIME_LIMIT := 2100.0

var sim: BattleSim
var list: Array[Dictionary] = []      ## {"kind", "title", "why", "pos", "units", "squads", "done"}
var at := -1
var over := false
var t := 0.0                          ## 目前這一項進行了幾秒
var rest := 0.0                       ## 兩項之間的喘息
var main_t := 0.0                     ## 輪到主要目標後經過的秒數
var superior := false                 ## 這一項的空優拿到了沒有：拿到才輪到對地
var holding := false                  ## 守備機已經起飛，正在爭奪空優
var _hold_t := 0.0
var _clear_t := 0.0
var _waves := 0                       ## 守備機還有幾批
var _late := 0.0


func _init(battle: BattleSim) -> void:
	sim = battle
	_build()


func stage() -> Dictionary:
	return list[at] if at >= 0 and at < list.size() else {}


## 這一項有沒有需要後座打的地面目標
func ground_stage() -> bool:
	var s := stage()
	return not s.is_empty() and s.kind != "air" and not (s.kind == "main" and sim.mission.kind in [Theater.Kind.EVAC, Theater.Kind.DRONES])


## 空優到手，可以對地了
func ground_time() -> bool:
	return superior and not over and ground_stage() and not stage().done


## 還在跟我們搶這片天空的敵機
func rivals() -> Array:
	var s := stage()
	if s.is_empty():
		return []
	return sim.fighters.filter(func(f: Fighter) -> bool: return f.team == 1 and f.flying() and f.state != Fighter.State.RETREAT and (f.hunter or f.squad in s.squads or f.pos.distance_to(sim.seat.pos) < (2600.0 if f.npc else 4200.0)))


## 據點上空先有一場空戰：到了附近守備機升空，清乾淨才算拿到空優
func _contest(dt: float) -> void:
	if superior or not ground_stage() or sim.seat == null or not sim.seat.flying():
		return
	var s := stage()
	if not holding:
		if Vector2(s.pos.x - sim.seat.pos.x, s.pos.z - sim.seat.pos.z).length() < 6500.0 or t > 45.0:
			holding = true
			_hold_t = 0.0
			_clear_t = 0.0
			sim._scramble(4, true)
			_waves = int(at >= 1) + int(at >= 4)
		return
	_hold_t += dt
	_clear_t = _clear_t + dt if rivals().is_empty() else 0.0
	if _hold_t > 75.0:                # 拖太久：殘餘的敵機油料用盡，自己脫離
		for f: Fighter in rivals():
			f.state = Fighter.State.RETREAT
	if _clear_t > 1.0 and _waves > 0:
		_waves -= 1
		_hold_t = minf(_hold_t, 25.0)
		_clear_t = 0.0
		sim._scramble(3, true)
		return
	if _clear_t > 1.0 or _hold_t > 80.0:
		superior = true
		holding = true
		sim._emit("superior", sim.seat, {"pos": s.pos, "title": s.title})


func total() -> int:
	return list.size()


## 主要目標是不是已經輪到了（車隊、登陸艇、洲際飛彈倒數在那之前都先不動）
func reached_main() -> bool:
	return over or at >= 0 and list.slice(0, at + 1).any(func(s: Dictionary) -> bool: return s.kind in ["main", "line", "occupy"])


func _add(kind: String, title: String, why: String, pos: Vector3, units := [], squads := []) -> void:
	list.append({"kind": kind, "title": title, "why": why, "pos": pos, "units": units, "squads": squads, "done": false})


func _build() -> void:
	var m := sim.mission
	var e := sim.entry
	var foes: Array = sim.squads.filter(func(q: Squad) -> bool: return q.team == 1 and q.index < BattleSim.REGULAR and not q.hidden)
	foes.sort_custom(func(a: Squad, b: Squad) -> bool: return _rank(a) < _rank(b))      # 王牌和 SHADOW 壓軸
	for q: Squad in foes:
		q.launch_at = -1.0
		q.held = true
		for f in q.members:
			f.fate = Fighter.Fate.HANGAR
	for q in sim.squads:              # 敵方精英耐打一點，空戰才有來有往
		if q.team == 1 and q.index < BattleSim.REGULAR:
			for f in q.members:
				f.max_hp *= 1.5 if f.boss > 0 else 2.0
				f.hp = f.max_hp
	for g in sim.grounds:
		if g.team == 1:
			g.hp *= 1.5 if g.kind == "EYE" else 6.0 if g.asset else (2.2 if g.key else (2.0 if g.weapon != "" else 1.0))
			g.full = g.hp
		elif g.kind in ["TANK", "TRUCK"]:
			g.hp *= 2.0
	var last: Squad = foes.pop_back() if foes.size() > 1 else null
	if m.kind == Theater.Kind.EVAC:
		_add("air", "掃清退路上空", "車隊要上路了，先把追來的戰機趕走", Terrain.BASE + e * 2500.0, [], foes.slice(0, 1))
		for g: Ground in sim.asset_list():
			_site(g, "它封住了退路，不拆掉車隊走不了")
		_add("main", "掩護車隊突圍", "五輛以上脫身就算成功", Terrain.BASE + Vector3(0, 0, 2200), sim.grounds.filter(func(g: Ground) -> bool: return g.key))
	elif m.defend:
		_add("air", "攔截第一波", "%s的前鋒已經越界，在他們碰到%s之前擋下來" % [m.foe, m.base_name], Terrain.BASE + Vector3(0, 0, -5000), [], foes.slice(0, 1))
		if m.has_targets():
			_add("main", {Theater.Kind.LANDING: "擊沉登陸艇", Theater.Kind.ARMOR: "擋住裝甲部隊", Theater.Kind.DRONES: "擊落無人機群"}.get(m.kind, m.title()), "他們的主力來了，一個都不能放過去", _middle(sim.grounds.filter(func(g: Ground) -> bool: return g.key)), sim.grounds.filter(func(g: Ground) -> bool: return g.key))
		for q: Squad in foes.slice(1):
			_add("air", "攔截第二波", "敵人還有餘力，新的機群接近中", Terrain.BASE + Vector3(3500, 0, -4500), [], [q])
		for g: Ground in sim.asset_list():
			_site(g, "他們的攻勢垮了，趁現在反擊，把前進陣地拿下來")
	else:
		_add("air", "突破外圍巡邏", "他們的巡邏機擋在路上，先打開一條通道", Terrain.BASE + e * 9000.0, [], foes.slice(0, 1))
		var sites := sim.asset_list()
		var route := []                # 從進場方向開始，每次走最近的下一個；反飛彈陣地固定排在主要目標前
		var here := Terrain.BASE + e * 9000.0
		while not sites.is_empty():
			sites.sort_custom(func(a: Ground, b: Ground) -> bool: return a.pos.distance_to(here) - _last(a) < b.pos.distance_to(here) - _last(b))
			route.append(sites.pop_front())
			here = route[-1].pos
		sites = route
		var n := 0
		for g: Ground in sites:
			var with_squad: Array = foes.slice(1 + n, 2 + n) if n % 2 == 1 else []
			_site(g, str(Ground.ASSETS[g.kind][0]) + "，不除掉它後面會很難打", with_squad)
			n += 1
		if m.kind == Theater.Kind.PUSH:
			for i in 3:
				_add("line", ["突破第一道防線", "突破第二道防線", "攻下核心陣地"][i], "地面縱隊跟在你們後面，替他們開路", Vector3.ZERO, sim.grounds.filter(func(g: Ground) -> bool: return g.key and sim.line_of(g) == i))
				list[-1].pos = _middle(list[-1].units)
		else:
			_add("main", m.title(), m.help(), _middle(sim.grounds.filter(func(g: Ground) -> bool: return g.key)), sim.grounds.filter(func(g: Ground) -> bool: return g.key))
			if Theater.occupied(m.kind):
				_add("occupy", "掩護部隊佔領", "空降部隊進場了，別讓任何東西碰到他們", Terrain.BASE)
	if last:
		var who := "擊退最後的反撲"
		if last.members[0].boss > 0:
			who = "擊敗「%s」" % Campaign.BOSSES[m.boss].nick
		elif last.members[0].shadow > 0:
			who = "擊敗 SHADOW %d 編隊" % last.members[0].shadow
		_add("air", who, "他們把最強的留到最後", Terrain.BASE + Vector3(0, 0, -3500), [], [last])
	_next()


## 一個據點：主體加上周圍的防空
func _site(g: Ground, why: String, squads := []) -> void:
	var units: Array = [g] + sim.grounds.filter(func(o: Ground) -> bool: return o.team == 1 and o != g and not o.key and not o.asset and o.home.distance_to(g.pos) < 620.0 and o.weapon != "")
	_add("site", "%s%s" % ["擊落" if g.kind == "EYE" else "摧毀", g.name], why, g.pos, units, squads)


func _rank(q: Squad) -> float:
	return 3.0 if q.members.any(func(f: Fighter) -> bool: return f.boss > 0) else (2.0 + (1000 - q.members[0].shadow) / 1000.0 if q.members[0].shadow > 0 else q.index * 0.1)


## 反飛彈陣地緊接在主要目標前
func _last(g: Ground) -> float:
	return -20000.0 if g.kind in ["ABM", "CRUISER"] else 0.0


func _middle(units: Array) -> Vector3:
	if units.is_empty():
		return Terrain.BASE
	var sum := Vector3.ZERO
	for g: Ground in units:
		sum += g.pos / units.size()
	return sum


func _next() -> void:
	at += 1
	t = 0.0
	_late = 0.0
	superior = false
	holding = false
	if at >= list.size():
		over = true
		sim._emit("op_over", null)
		sim._finish()
		return
	var s := stage()
	for q: Squad in s.squads:
		_release(q, s.pos)
	sim._emit("op_stage", null, {"pos": s.pos, "title": s.title, "why": s.why, "index": at, "total": list.size(), "kind": s.kind})


## 這一階段的敵方小隊進場：從目標後方迎面而來
func _release(q: Squad, pos: Vector3) -> void:
	q.held = false
	var from := pos - sim.entry * 5200.0
	for f in q.members:
		f.fate = Fighter.Fate.FLYING
		f.pos = Vector3(from.x, 0, from.z) + sim.entry.cross(Vector3.UP) * (f.slot - 1.5) * 260.0
		f.pos.y = maxf(Terrain.height(f.pos) + 900.0, 2600.0 + f.slot * 70.0)
		f.prev_pos = f.pos
		f.basis = Basis.looking_at(sim.entry)
		f.track = f.fwd()
		f.speed = 330.0
	sim._emit("reinforce", null, {"group": q.name})


func _finished(s: Dictionary) -> bool:
	match s.kind:
		"air":
			var left: Array = []
			for q: Squad in s.squads:
				left.append_array(q.fighting())
			if left.size() == 1 and t > 50.0:        # 最後一架撐不住就撤退，不用全場追
				left[0].state = Fighter.State.RETREAT
			return left.is_empty() and t > 12.0
		"occupy":
			return sim.phase == 2
		"main" when sim.mission.kind == Theater.Kind.EVAC:
			return sim.arrived >= 5
		"main" when sim.mission.kind == Theater.Kind.CONVOY:
			return sim.base_left() == 0
	return s.units.all(func(g: Ground) -> bool: return not g.alive())


func update(dt: float) -> void:
	if over or sim.result != BattleSim.Result.ONGOING:
		return
	t += dt
	if reached_main():
		main_t += dt
	var s := stage()
	if s.done:
		rest -= dt
		if rest <= 0.0:
			_next()
		return
	_contest(dt)
	# 據點的位置跟著會動的目標走
	if s.kind in ["site", "line"] or s.kind == "main" and sim.mission.kind in [Theater.Kind.CONVOY, Theater.Kind.ARMOR, Theater.Kind.LANDING, Theater.Kind.DRONES]:
		var alive: Array = s.units.filter(func(g: Ground) -> bool: return g.alive())
		if not alive.is_empty():
			s.pos = alive[0].pos if s.kind == "site" else _middle(alive)
	if s.kind == "site" and not s.units[0].alive():      # 主體毀了，剩下的防空拖太久就不管
		_late += dt
		if _late > 25.0:
			for g: Ground in s.units:
				if g.alive():
					sim._hit_ground(g, 999.0, null)
	if _finished(s):
		s.done = true
		rest = 5.0
		if sim.seat and sim.seat.flying():      # 轉場時整備：補血、補彈
			sim.seat.hp = minf(sim.seat.max_hp, sim.seat.hp + 25.0)
			sim.seat.missiles = maxi(sim.seat.missiles, 8)
			for f: Fighter in sim.seat.squad.members:
				if f != sim.seat and f.flying():
					f.hp = minf(f.max_hp, f.hp + f.max_hp * 0.5)
		sim._emit("op_done", null, {"pos": s.pos, "title": s.title, "index": at, "total": list.size()})


## 據點主體有沒有被周圍的防空護著：要先清掉外圍才打得動
func guarded(g: Ground) -> bool:
	if not g.asset or over:
		return false
	for s in list:
		if s.kind == "site" and s.units[0] == g:
			return s.units.slice(1).any(func(o: Ground) -> bool: return o.alive())
	return false


## 自己人該打的地面目標。據點先打外圍防空，最後才是主體
func targets() -> Array:
	var s := stage()
	if s.is_empty() or s.done:
		return []
	if s.kind == "occupy":
		return sim.grounds.filter(func(g: Ground) -> bool: return g.team == 1 and g.alive() and g.weapon != "" and g.pos.distance_to(Terrain.BASE) < 3000.0 or g.team == 1 and g.alive() and g.asset and g.kind != "EYE")
	var out: Array = s.units.filter(func(g: Ground) -> bool: return g.alive())
	if s.kind == "site" and out.size() > 1 and out[0] == s.units[0]:
		out.append(out.pop_front())
	return out


func progress() -> float:
	return 1.0 if over else clampf((at + (1.0 if stage().get("done", false) else _share())) / float(maxi(1, list.size())), 0.0, 1.0)


func _share() -> float:
	var s := stage()
	if s.is_empty() or s.units.is_empty():
		return 0.0
	return 1.0 - float(s.units.filter(func(g: Ground) -> bool: return g.alive()).size()) / s.units.size()
