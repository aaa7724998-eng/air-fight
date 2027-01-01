extends SceneTree
## 副駕有沒有影響力： godot --headless -s tests/seat_test.gd -- <none | ok | pro> [場數]
## none = 什麼都不按；ok = 反應普通；pro = 抓得準、會導引、會用王牌時刻
## hq = 只推演 AI 總部能不能自己把戰役打完

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var who := a[0] if a.size() > 0 else "ok"
	var n := int(a[1]) if a.size() > 1 else 4
	if who == "hq":
		_hq(n)
		return
	var win := 0
	var down := 0
	var secs := 0.0
	var sum := {"shots": 0, "hits": 0, "dodges": 0}
	for s in n:
		var place: int = [0, 1, 11, 7, 17, 2][s % 6]
		var m := Mission.generate(RandomNumberGenerator.new(), 1)
		m.place = place
		m.kind = Theater.kind(place)
		m.style = Theater.style(place)
		m.stage = 1
		m.cap = 2
		m.reserve = 1
		m.allies = 8
		m.foes = 8
		Terrain.prepare(place, m.style, 1)
		var sim := BattleSim.new(s + 3, m, [6, 0, 0, 6, 0, 0])
		sim.board()
		var r := RandomNumberGenerator.new()
		r.seed = s
		var n_step := 0
		while sim.result == BattleSim.Result.ONGOING:
			sim.step(1.0 / 60.0)
			sim.drain()
			n_step += 1
			if who != "none" and sim.seat.flying():
				_act(sim, who, r, n_step)
		win += int(sim.result == BattleSim.Result.WIN)
		down += int(sim.seat.fate == Fighter.Fate.EJECTED)
		secs += sim.time / n
		for k: String in sum:
			sum[k] += sim.score[k]
		sim.dispose()
	print("%s　勝 %d/%d　自己被擊落 %d　平均 %d 秒　每場發射 %.1f 命中 %.1f 閃過 %.1f" % [{"none": "不操作", "ok": "普通副駕", "pro": "熟練副駕"}[who], win, n, down, secs, sum.shots / float(n), sum.hits / float(n), sum.dodges / float(n)])
	quit()


func _act(sim: BattleSim, who: String, r: RandomNumberGenerator, n: int) -> void:
	var pro := who == "pro"
	if sim.guiding() and (pro or r.randf() < 0.55):
		sim.lase(1.0 / 60.0)
	if n % (20 if pro else 50) != 0:       # 人的反應速度
		return
	for m in sim.missiles:
		if m.target == sim.seat:
			var t := sim._time_to_hit(m)
			if t < (1.7 if pro else 2.6):
				if pro or r.randf() < 0.6:
					sim.call_break(Vector2(1 if r.randf() < 0.5 else -1, 0.3))
				elif r.randf() < 0.7:
					sim.pop_flares()
				break
			sim.set_jam(true)
	if sim.incoming(sim.seat) == null:
		sim.set_jam(false)
	if sim.seat.wish == null and n % 240 == 0:
		for g: Ground in sim.asset_list():
			if g.alive() and (g.kind != "EYE" or pro):
				sim.mark(g)
				break
	if sim.shot_state() == "ok" and sim.guiding() == null:
		sim.shoot()
	if pro and sim.sync >= 100.0:
		sim.unleash()


func _hq(n: int) -> void:
	for nation in n:
		var c := Campaign.start(nation, 3)
		var sorties := 0
		var won := 0
		var gap := 0.0
		var last := 0.0
		while c.alive() and c.provinces(nation).size() < Campaign.HEGEMONY and c.day() < 300:
			c.tick(1.0)
			HighCommand.think(c)
			if c.sortie.is_empty():
				continue
			gap = maxf(gap, c.clock - last)
			var o := c.sortie
			var m := c.attack_mission(o.at) if o.kind == "attack" else null
			if m == null:
				for al: Dictionary in c.alerts:
					if al.to == o.at:
						c.threat = al
				m = c.evac_mission() if o.kind == "evac" else c.defend_mission()
			m.gears = c.gears()
			var roles := HighCommand.team(c, o.at, m)
			var ok := c.rng.randf() < m.predict(roles) * 0.95
			var lost := [0, 0, 0, 0, 0, 0]
			if o.kind == "attack":
				c.finish_attack(o.at, ok, 6, lost)
			elif o.kind == "evac":
				c.retreat(o.at, ok)
			else:
				c.finish_defence(ok, lost)
			c.spoils(90, -1, 5, 6)
			sorties += 1
			won += int(ok)
			c.after_sortie(range(6).filter(func(q: int) -> bool: return roles[q] != 0))
			last = c.clock
		print("%s　%s　%d 天　出擊 %d 勝 %d　兩次出擊最久隔 %d 小時　領土 %d　小隊 %d　資金 %d" % [Campaign.NATIONS[nation].short, "稱霸" if c.provinces(nation).size() >= Campaign.HEGEMONY else ("亡國" if not c.alive() else "未完"), c.day(), sorties, won, gap, c.provinces(nation).size(), c.hired.count(1), c.funds])
	quit()
