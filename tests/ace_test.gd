extends SceneTree
## ACE 隊：不會被擊落、單機就能打下機場、守不住也會輸，以及歸隊與招募的規則。
## godot --headless -s tests/ace_test.gd -- [basic | shadow | support | units | top]，不指定就全部跑

var bad := 0


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var only := a[0] if a.size() > 0 else ""
	if only in ["", "basic"]:
		_basic()
	if only in ["", "shadow"]:
		_shadow_rules()
	if only in ["", "support"]:
		_support()
	if only in ["", "units"]:
		_units()
	if only in ["", "top"]:
		_top()
	quit(1 if bad else 0)


func _basic() -> void:
	for s in 3:
		var m := Mission.generate(_rng(s), 2)
		m.aces = 1
		var sim := _play(s, m, [0, 0, 0, Squad.Order.STRIKE])
		var f := sim.fighters[0]
		_check(sim.result == BattleSim.Result.WIN and f.hp == 100.0, "單機打下強敵機場，毫髮無傷 (%d 秒)" % sim.time)
		sim.dispose()
	# 掉頭：用完整的 J 轉彎把航向反過來，途中不掉高度
	var d := BattleSim.new(1, null, [0, 0, 0, 1])
	var a := d.fighters[0]
	a.speed = 380.0
	var from := a.pos
	var back := a.basis.z
	var t := 0.0
	d._begin_move(a, Fighter.Move.J_TURN)
	while a.fwd().angle_to(back) > 0.3 and t < 6.0:
		d._fly(a, back, BattleSim.TURN_RATE * BattleSim.WIND_TURN, 1.0, 2000.0, 1.0 / 60.0)
		t += 1.0 / 60.0
	_check(t < 3.0 and t > 0.9 and a.pos.y > from.y - 60.0, "%.2f 秒完成掉頭，看得清楚、不掉高度" % t)
	d.dispose()
	var swarm := Mission.new()
	swarm.defend = true
	swarm.cap = 4
	swarm.reserve = 0
	swarm.skill = 0.65
	swarm.aces = 1
	var lost := _play(5, swarm, [0, 0, 0, 1])
	_check(lost.result == BattleSim.Result.LOSE and lost.fighters[0].flying(), "一個人守不住四隊敵機，但人活著")
	lost.dispose()
	var c := Campaign.start(1, 1)
	c.funds = 5000
	_check(c.aces() == 1 and not c.hire(0) and not c.available(0), "開局只有一人，還不能招募")
	for i in 12:
		c._win()
	_check(c.aces() == 4 and c.hire(0) and c.available(0) and c.funds == 5000 - Campaign.HIRE_COST[0], "十二勝後到齊，可以招募")


## 空中支援與預警機
func _units() -> void:
	# 打擊機對地、艦載機打船
	var hit := func(squad: int, place: int, kind: Theater.Kind) -> float:
		Terrain.prepare(place)
		var secs := 0.0
		for s in 6:
			var m := Mission.new()
			m.place = place
			m.kind = kind
			m.cap = 1
			m.reserve = 0
			m.aaa = 0
			m.sam = 0
			var roles := [0, 0, 0, 0, 0, 0]
			roles[squad] = Squad.Order.STRIKE
			var sim := BattleSim.new(s, m, roles)
			while sim.result == BattleSim.Result.ONGOING and not sim.done and sim.time < 200.0:
				sim.step(1.0 / 60.0)
				sim.drain()
			secs += sim.time + (100.0 * sim.base_left() / sim.base_total())
			sim.dispose()
		return secs / 6.0
	var heavy: float = hit.call(4, 0, Theater.Kind.AIRFIELD)
	var plain: float = hit.call(2, 0, Theater.Kind.AIRFIELD)
	_check(heavy < plain, "打擊機打機場比戰鬥機快（%d 對 %d，越低越好）" % [heavy, plain])
	var naval: float = hit.call(5, 11, Theater.Kind.FLEET)
	var other: float = hit.call(2, 11, Theater.Kind.FLEET)
	_check(naval < other, "艦載機打艦隊比戰鬥機快（%d 對 %d）" % [naval, other])
	# 空中戰艦：會進場、會開火、會被打壞
	var m := Mission.new()
	m.cap = 2
	m.reserve = 0
	m.airship = 1
	var sim := BattleSim.new(2, m, [1, 0, 0, 0])
	var ship := sim.airship()
	var from := ship.pos
	for i in 60 * 80:
		if sim.result != BattleSim.Result.ONGOING:
			break
		sim.step(1.0 / 60.0)
		sim.drain()
	_check(ship.pos.distance_to(from) > 1500.0 and (sim.base_left() < 5 or sim.team_flying(1).size() < 8), "蒼穹號進場開火（剩 %d 目標、%d 敵機，耐久 %d）" % [sim.base_left(), sim.team_flying(1).size(), ship.hp])
	ship.hp = 0.5
	ship.pos = sim.team_flying(1)[0].pos if not sim.team_flying(1).is_empty() else ship.pos
	sim.dispose()
	# 規則：沒有海軍的省份放不了艦載機；戰艦壞了要修
	var c := Campaign.start(0, 1)
	c.wins = 12
	c.funds = 30000
	_check(c.hire(4) and c.hire(5) and c.build_airship() and c.airship == 1, "招募打擊機、艦載機，建造空中戰艦")
	var inland := range(30).filter(func(i: int) -> bool: return c.mine(i) and not Campaign.coastal(i))[0] as int
	_check(not c.can_rebase(5, inland) and c.can_rebase(4, inland), "艦載機只能駐紮在有海軍的沿海省份")
	c.airship_wrecked()
	_check(not c.available(Campaign.AIRSHIP), "戰艦受損要修理")
	c.save()
	var d := Campaign.load_save()
	_check(d.hired == c.hired and d.airship == 1 and d.airship_back == c.airship_back and d.bases == c.bases, "存檔往返")
	Campaign.erase()


func _support() -> void:
	var m := Mission.new()
	m.cap = 2
	m.reserve = 0
	m.aaa = 0
	m.support = 2
	var sim := BattleSim.new(3, m, [1, 0, 0, 0])
	sim.armed = false
	var before := sim.base_left()
	_check(sim.call_support(BattleSim.Support.BOMB) and not sim.call_support(BattleSim.Support.MISSILES), "支援有間隔，不能連續呼叫")
	for i in 60 * 26:
		sim.step(1.0 / 60.0)
		sim.drain()
	_check(sim.base_left() < before, "轟炸摧毀 %d 個目標" % (before - sim.base_left()))
	var foes := sim.team_flying(1).size()
	var hurt := func() -> float: return sim.squads[1].members.reduce(func(s: float, f: Fighter) -> float: return s + f.hp, 0.0) + sim.squads[2].members.reduce(func(s: float, f: Fighter) -> float: return s + f.hp, 0.0)
	var hp: float = hurt.call()
	var called := sim.call_support(BattleSim.Support.MISSILES)
	for i in 60 * 14:
		sim.step(1.0 / 60.0)
		sim.drain()
	_check(called and hurt.call() < hp and sim.support == 0, "飛彈齊射打掉 %d 點血、擊落 %d 架" % [hp - hurt.call(), foes - sim.team_flying(1).size()])
	sim.dispose()
	var c := Campaign.start(0, 1)
	c.funds = 9999
	_check(not c.hire_awacs() and c.supports() == 1, "ACE 隊到齊前招募不到預警機")
	c.wins = 12
	_check(c.hire_awacs() and c.hire_awacs() and c.supports() == 3, "預警機可招募、升級，每級多一次支援")
	# 同一隊有沒有預警機的差別
	var kept := [0, 0]
	for level in 2:
		for s in 12:
			var d := Mission.new()
			d.defend = true
			d.cap = 1
			d.reserve = 0
			d.awacs = level * 3
			var b := _play(s, d, [1, 0, 0, 0])
			kept[level] += b.team_flying(0).size() - b.team_flying(1).size()
			b.dispose()
	_check(kept[1] > kept[0], "預警機讓戰力提升（剩餘戰機差 %d → %d）" % kept)


func _rng(s: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r


func _play(s: int, m: Mission, roles: Array) -> BattleSim:
	var sim := BattleSim.new(s, m, roles)
	while sim.result == BattleSim.Result.ONGOING:
		sim.step(1.0 / 60.0)
		sim.drain()
	return sim


func _check(ok: bool, what: String) -> void:
	bad += int(not ok)
	print(("PASS " if ok else "FAIL ") + what)


func _shadow_rules() -> void:
	var ok := true
	for n: int in Campaign.SHADOWS:
		ok = ok and n / 10 == (n + 3) / 10 and n >= 22
	_check(ok, "SHADOW 每隊四個連號、開頭相同，最小 22")
	var c := Campaign.start(0, 3)
	var cap := range(30).filter(func(i: int) -> bool: return Campaign.info(i).capital and c.owner[i] == 1)[0] as int
	_check(Mission.TOP_SHADOW in c.attack_mission(cap).shadows and c.attack_mission(cap).shadows == c.attack_mission(cap).shadows, "格拉姆首都由 SHADOW 22 把守")
	_check(range(30).all(func(i: int) -> bool: return c.owner[i] == 1 or c.attack_mission(i).shadows.is_empty()), "別的國家沒有 SHADOW")
	_check(Campaign.start(1, 3).shadow_nation() == 2, "玩家選格拉姆時 SHADOW 叛逃")
	# 強度：同樣四架對蒼鷺隊，編號越小贏越多；22 能逼退 ACE
	var rates := []
	for n: int in [452, 101, 22]:
		var w := 0
		for s in 14:
			var m := _dogfight(n, 4)
			m.gears = [1.25, 1.0, 1.0, 1.0]
			var sim := _play(s, m, [1, 0, 0, 0])
			w += sim.team_flying(1).size() - sim.team_flying(0).size()
			sim.dispose()
		rates.append(w)
	_check(rates[0] < rates[1] and rates[1] < rates[2], "編號越小越強（剩餘戰機差 %s）" % [rates])


## 排名：ACE1 > SHADOW 22 > 其他 ACE
func _top() -> void:
	var clash := 0
	var hurt := 0
	var fell := 0
	var secs := 0.0
	for s in 8:
		var sim := BattleSim.new(s, _dogfight(22, 1), [0, 0, 0, 1])
		var top := sim.squads[1].members[0]
		for mate: Fighter in sim.squads[1].members.slice(1):      # 真正的一對一
			mate.fate = Fighter.Fate.WITHDRAWN
		sim.mission.cap = 0
		while sim.result == BattleSim.Result.ONGOING and top.flying():
			sim.front = 100.0
			sim.step(1.0 / 60.0)
			for e in sim.drain():
				clash += int(e.type == "clash")
		secs += sim.time / 8.0
		fell += int(not top.flying())
		hurt += int(sim.fighters[0].hp < 100.0 or not sim.fighters[0].flying())
		sim.dispose()
	_check(fell >= 7 and hurt == 0, "ACE1 最強：和 SHADOW 22 的 8 場較量贏 %d 場，平均 %d 秒，被逼退 %d 次" % [fell, secs, clash])
	# 其他 ACE 不會被擊落，但實力排在 22 後面
	var pushed := 0
	var beat := 0
	for s in 4:
		var sim := BattleSim.new(s, _dogfight(22, 2), [0, 0, 0, 1])
		sim.fighters[0].fate = Fighter.Fate.WITHDRAWN
		var top := sim.squads[1].members[0]
		while sim.result == BattleSim.Result.ONGOING and top.flying() and sim.time < 70.0:
			sim.step(1.0 / 60.0)
			for e in sim.drain():
				pushed += int(e.type == "clash")
		beat += int(not top.flying())
		_check(sim.fighters[1].flying(), "ACE2 面對 22 仍不會被擊落")
		sim.dispose()
	_check(beat <= 1 and pushed > 4, "22 第二強：ACE2 在 4 場裡被逼退 %d 次，只贏 %d 場" % [pushed, beat])


func _dogfight(number: int, aces: int) -> Mission:
	var m := Mission.new()
	m.defend = true
	m.cap = 1
	m.reserve = 0
	m.shadows = [number]
	m.aces = aces
	return m
