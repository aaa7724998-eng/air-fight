extends SceneTree
## ACE 隊：最強但打得下來、飛行員一定生還、守不住也會輸，以及歸隊與招募的規則。
## godot --headless -s tests/ace_test.gd -- [basic | shadow | support | flak | war | units | top]，不指定就全部跑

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
	if only in ["", "flak"]:
		_flak()
	if only in ["", "war"]:
		_war()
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
		_check(f.fate != Fighter.Fate.KIA and (sim.result != BattleSim.Result.WIN or f.flying() or f.fate == Fighter.Fate.WITHDRAWN), "單機硬闖強敵機場：%s，人一定活著 (%d 秒)" % ["打贏" if sim.result == BattleSim.Result.WIN else "被打下來", sim.time])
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
	_check(lost.result == BattleSim.Result.LOSE and lost.fighters[0].fate != Fighter.Fate.KIA, "一個人守不住四隊敵機，但人活著")
	lost.dispose()
	var c := Campaign.start(1, 1)
	c.funds = 5000
	_check(c.aces() == 4 and c.hire(0) and c.available(0) and c.funds == 5000 - Campaign.HIRE_COST[0], "開局 ACE 隊就到齊，可以招募")


## 空中支援與預警機
## 防空有沒有用：同一座機場，防空重的要打比較久，而且會攔下飛彈、逼退 ACE
func _flak() -> void:
	var secs := [0.0, 0.0]
	var stopped := 0
	var pushed := 0
	var fell := [0, 0]
	for heavy in 2:
		for s in 5:
			var m := Mission.new()
			m.cap = 1
			m.reserve = 0
			m.aces = 1
			m.sam = heavy * 3
			m.aaa = heavy * 3
			var sim := BattleSim.new(s, m, [0, 0, 0, Squad.Order.STRIKE])
			while not sim.done and sim.result == BattleSim.Result.ONGOING:
				sim.step(1.0 / 60.0)
				for e in sim.drain():
					stopped += int(e.type == "intercept")
					pushed += int(e.type == "driven_off")
			secs[heavy] += sim.time / 5.0
			fell[heavy] += int(not sim.fighters[0].flying())
			sim.dispose()
	_check(fell[1] > fell[0] and stopped > 5 and pushed > 5, "防空有阻止效果：燕子單機硬闖，沒防空被擊落 %d/5、重防空 %d/5，攔下 %d 枚飛彈、逼退 %d 次" % (fell + [stopped, pushed]))
	# 目標達成後空戰繼續，按返航才結算
	var m := Mission.new()
	m.cap = 2
	m.reserve = 0
	var sim := BattleSim.new(1, m, [1, 0, 0, 0])
	for g in sim.grounds:
		if g.key:
			sim._hit_ground(g, 999.0, null)
	sim._finish()
	for i in 60 * 5:
		sim.step(1.0 / 60.0)
	var going := sim.done and sim.result == BattleSim.Result.ONGOING and not sim.homebound
	sim.go_home()
	for i in 60 * 12:
		sim.step(1.0 / 60.0)
	_check(going and sim.result == BattleSim.Result.WIN, "目標達成後可以繼續打，按返航才結算")
	sim.dispose()


## 戰局：進佔階段、突發狀況、敵方指揮官、獎懲、錯誤情報
func _war() -> void:
	var plans := {}
	var seen := {}
	for t: String in ["ambush", "flak", "airship", "allies", "jam", "shadow"]:
		Terrain.prepare(17)
		var m := Mission.new()
		m.place = 17
		m.cap = 2
		m.reserve = 0
		m.twist = t
		m.allies = 12
		m.foes = 12
		m.intel = {"cap": 1}
		var sim := BattleSim.new(4, m, [1, 2, 0, 1])
		while sim.time < 110.0 and sim.result == BattleSim.Result.ONGOING:
			sim.step(1.0 / 60.0)
			for e in sim.drain():
				seen[e.type] = seen.get(e.type, 0) + 1
				if e.type == "enemy_plan":
					plans[e.plan] = true
				if e.type == "twist":
					seen["twist_" + e.kind] = 1
		sim.dispose()
	_check(["ambush", "flak", "airship", "allies", "jam", "shadow"].all(func(k: String) -> bool: return seen.has("twist_" + k)) and seen.get("bad_intel", 0) == 6, "六種突發狀況和簡報出錯都會發生")
	_check(plans.size() >= 3 and seen.get("reward", 0) > 10, "敵方指揮官用了 %d 種調度，戰果獎金 %d 次" % [plans.size(), seen.get("reward", 0)])
	# 三道防線與進度
	Terrain.prepare(2)
	var p := Mission.new()
	p.place = 2
	p.kind = Theater.Kind.PUSH
	p.tanks = 12
	p.cap = 1
	p.reserve = 0
	var push := BattleSim.new(1, p, [0, 0, 0, Squad.Order.STRIKE])
	var steps := 0
	var last := 0.0
	var back := false
	while push.result == BattleSim.Result.ONGOING and not push.done:
		push.step(1.0 / 60.0)
		for e in push.drain():
			steps += int(e.type == "phase")
		back = back or push.progress() < last - 0.25
		last = push.progress()
	_check(push.done and steps >= 3 and not back, "地面推進突破 %d 道防線，進度一路向前（%d 秒）" % [steps, push.time])
	push.dispose()
	# 進佔階段會自己完成
	var o := Mission.new()
	o.cap = 1
	o.reserve = 0
	Terrain.prepare(17)
	o.place = 17
	var occ := BattleSim.new(2, o, [1, 0, 0, Squad.Order.STRIKE])
	var phased := 0.0
	while occ.result == BattleSim.Result.ONGOING and not occ.done and occ.time < 590.0:
		occ.step(1.0 / 60.0)
		for e in occ.drain():
			if e.type == "phase" and phased == 0.0:
				phased = occ.time
	_check(occ.done and phased > 0.0 and occ.time > phased + 30.0, "目標摧毀（%d 秒）後還要掩護空降部隊進佔（%d 秒完成，%d 波）" % [phased, occ.time, occ._waves])
	occ.dispose()
	# 我方艦隊會開火
	Terrain.prepare(11)
	var f := Mission.new()
	f.place = 11
	f.kind = Theater.Kind.FLEET
	f.fleet = 4
	f.cap = 1
	f.reserve = 0
	var sea := BattleSim.new(1, f, [1, 0, 0, 0])
	sea.armed = false
	var ours := sea.grounds.filter(func(g: Ground) -> bool: return g.team == 0).size()
	var shells := 0
	for i in 60 * 120:
		if sea.result != BattleSim.Result.ONGOING:
			break
		sea.step(1.0 / 60.0)
		for e in sea.drain():
			shells += int(e.type == "shell")
	_check(ours == 4 and shells > 20, "艦隊對轟：我方 %d 艘，兩分鐘內開火 %d 次，剩 %d 個敵方目標" % [ours, shells, sea.base_left()])
	sea.dispose()
	# 敵國會因損失變弱
	var c := Campaign.start(0, 1)
	var money := c.funds
	c.spoils(300, 2, 14, 10)
	_check(c.funds == money + 300 and c.weakness(2) > 0.4 and c._skill(2) < Campaign.start(0, 1)._skill(2), "擊落有獎金，敵國補充變慢 %d%%" % roundi(c.weakness(2) * 100.0))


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
			roles[0] = Squad.Order.AIR          # 兩邊都有同一隊護航，只比轟炸效率
			var sim := BattleSim.new(s, m, roles)
			while sim.result == BattleSim.Result.ONGOING and sim.base_left() > 0 and sim.time < 200.0:      # 只比摧毀目標，不含進佔
				sim.step(1.0 / 60.0)
				sim.drain()
			secs += sim.time + (100.0 * sim.base_left() / sim.base_total())
			sim.dispose()
		return secs / 6.0
	var heavy: float = hit.call(4, 0, Theater.Kind.AIRFIELD)
	var plain: float = hit.call(2, 0, Theater.Kind.AIRFIELD)
	_check(heavy < plain, "有護航時，打擊機打機場比戰鬥機快（%d 對 %d，越低越好）" % [heavy, plain])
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
	# 防空越密，轟炸機活得越少、炸得越少
	var bombed := []
	for guns: int in [0, 3]:
		var hit := 0
		var alive := 0
		for s in 4:
			var q := Mission.new()
			q.cap = 1
			q.reserve = 0
			q.support = 1
			q.sam = guns
			q.aaa = guns
			var b := BattleSim.new(s, q, [1, 0, 0, 0])
			b.armed = false
			for g: Ground in b.asset_list():      # 先清掉干擾車和反飛彈，只看防空的影響
				g.hp = 0.0
			b._count_assets()
			b.call_support(BattleSim.Support.BOMB)
			for i in 60 * 45:
				b.step(1.0 / 60.0)
				b.drain()
			hit += b.base_total() - b.base_left()
			alive += b.grounds.filter(func(g: Ground) -> bool: return g.kind == "BOMBER" and g.hp > 0.0).size()
			b.dispose()
		bombed.append([hit, alive])
	_check(bombed[0][0] > bombed[1][0] and bombed[0][1] > bombed[1][1] and bombed[0][0] >= 6, "轟炸會被防空擋下：沒防空炸毀 %d、剩 %d/12 架；重防空炸毀 %d、剩 %d/12 架" % (bombed[0] + bombed[1]))
	var sim := BattleSim.new(3, m, [1, 0, 0, 0])
	sim.armed = false
	_check(sim.call_support(BattleSim.Support.BOMB) and not sim.call_support(BattleSim.Support.MISSILES), "支援有間隔，不能連續呼叫")
	for i in 60 * 26:
		sim.step(1.0 / 60.0)
		sim.drain()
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
	_check(c.hire_awacs() and c.hire_awacs() and c.supports() == 3, "預警機可招募、升級，每級多一次支援")
	# 同一隊有沒有預警機的差別
	var kept := [0, 0]
	for level in 2:
		for s in 20:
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
		if sim.done:                  # 測試只看目標，不等空戰打完
			sim.go_home()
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
			var sim := BattleSim.new(s, m, [1, 0, 0, 0])
			while sim.result == BattleSim.Result.ONGOING and sim.time < 180.0:      # 三分鐘內的戰果就分得出強弱
				sim.step(1.0 / 60.0)
				sim.drain()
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
	_check(fell >= 6, "ACE1 最強：和 SHADOW 22 的 8 場較量贏 %d 場，平均 %d 秒，自己受傷 %d 場" % [fell, secs, hurt])
	# 其他 ACE 排在 22 後面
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
		_check(sim.fighters[1].fate != Fighter.Fate.KIA, "ACE2 面對 22 一定生還")
		sim.dispose()
	_check(beat <= 1, "22 第二強：ACE2 在 4 場裡被逼退 %d 次，只贏 %d 場" % [pushed, beat])


func _dogfight(number: int, aces: int) -> Mission:
	var m := Mission.new()
	m.defend = true
	m.cap = 1
	m.reserve = 0
	m.shadows = [number]
	m.aces = aces
	return m
