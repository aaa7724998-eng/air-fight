extends SceneTree
## ACE 隊：不會被擊落、單機就能打下機場、守不住也會輸，以及歸隊與招募的規則。
## godot --headless -s tests/ace_test.gd -- [basic | shadow | top]，不指定就全部跑

var bad := 0


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var only := a[0] if a.size() > 0 else ""
	if only in ["", "basic"]:
		_basic()
	if only in ["", "shadow"]:
		_shadow_rules()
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
	# 掉頭：原地把機頭甩向後方要多久，途中不掉高度
	var d := BattleSim.new(1, null, [0, 0, 0, 1])
	var a := d.fighters[0]
	a.speed = 600.0
	var from := a.pos
	var back := a.basis.z
	var t := 0.0
	while a.fwd().angle_to(back) > 0.1 and t < 5.0:
		d._fly_wind(a, back, 1.0, 1.0 / 60.0)
		t += 1.0 / 60.0
	_check(t < 1.0 and a.pos.y > from.y - 60.0, "%.2f 秒內掉頭，不掉高度" % t)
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
		while sim.result == BattleSim.Result.ONGOING and top.flying():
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
