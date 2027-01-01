extends SceneTree
## 副駕有沒有影響力： godot --headless -s tests/seat_test.gd -- <none | new | ok | pro> [場數]
## none = 什麼都不按；new = 手忙腳亂；ok = 反應普通；pro = 抓得準、反應快
## hq = 只推演 AI 總部能不能自己把戰役打完

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var who := a[0] if a.size() > 0 else "ok"
	var n := int(a[1]) if a.size() > 1 else 4
	var only := int(a[2]) if a.size() > 2 else -1      # 只跑第幾場，並印出每一項命令的時間
	if who == "hq":
		_hq(n)
		return
	var win := 0
	var down := 0
	var secs := 0.0
	var sum := {"shots": 0, "hits": 0, "dodges": 0, "kills": 0, "ground": 0, "asks": 0}
	for s in ([only] if only >= 0 else range(n)):
		var place: int = [0, 1, 11, 7, 17, 2, 5, 9][s % 8]
		var m := Mission.generate(RandomNumberGenerator.new(), 1)
		m.place = place
		m.kind = Theater.kind(place)
		m.style = Theater.style(place)
		m.stage = 1
		m.cap = 2
		m.reserve = 1
		m.allies = 8
		m.foes = 8
		m.entry = Vector2.from_angle(s * 2.1)
		if s >= 8:                    # 8 起是防守與撤退：登陸、裝甲、無人機、空襲、撤退掩護
			m.defend = true
			m.kind = [Theater.Kind.LANDING, Theater.Kind.ARMOR, Theater.Kind.DRONES, Theater.Kind.AIR_RAID, Theater.Kind.EVAC][(s - 8) % 5]
			m.place = [0, 2, 7, 17, 2][(s - 8) % 5]
			m.style = Theater.style(m.place)
			place = m.place
		Terrain.prepare(place, m.style, 1)
		var sim := BattleSim.new(s + 3, m, [6, 0, 0, 6, 0, 0])
		sim.board()
		if a.size() > 3:              # 拿掉某位寮機，看他有多重要（1 雨傘 2 節拍 3 紙鶴，9 全部）
			for f: Fighter in sim.seat.squad.members:
				if f.job == int(a[3]) or int(a[3]) == 9 and f != sim.seat:
					f.fate = Fighter.Fate.WITHDRAWN
		var r := RandomNumberGenerator.new()
		r.seed = s
		var n_step := 0
		var log := []
		var rushes := []
		var tally := {}
		var began := 0.0
		while sim.result == BattleSim.Result.ONGOING:
			sim.step(1.0 / 60.0)
			for e in sim.drain():
				if e.type == "op_stage":
					began = sim.time
				elif e.type == "op_done":
					log.append("%s %d 秒" % [e.title, sim.time - began])
				elif e.type == "superior":
					log.append("（空優 %d）" % (sim.time - began))
				elif e.type == "rush_end":
					rushes.append(("中斷" if e.broken else "") + str(int(sim.rush_all)))
				elif e.type in ["special", "shield", "snipe", "charge", "qte_ok", "qte_miss"]:
					tally[e.type] = tally.get(e.type, 0) + 1
				elif e.type == "down" and e.who == sim.seat:
					log.append("【被擊落 %d 秒】" % sim.time)
			n_step += 1
			if who != "none" and sim.seat.flying():
				_act(sim, who, r, n_step)
		win += int(sim.result == BattleSim.Result.WIN)
		down += int(sim.seat.fate == Fighter.Fate.EJECTED)
		secs += sim.time
		for k: String in sum:
			sum[k] += sim.score[k]
		print("　%s %s %d 秒　%d/%d 項：%s" % [Campaign.info(place).name, ["?", "勝", "敗", "逾時"][sim.result], sim.time, sim.op.at, sim.op.total(), "、".join(log)], "" if sim.op.over else "　卡在「%s」剩 %d" % [sim.op.stage().title, sim.op.targets().size()], " " + sim.failure, "　全攻擊 ", rushes, " ", tally)
		var wing := {}
		for f: Fighter in sim.seat.squad.members:
			if f != sim.seat:
				wing[f.nick] = str(f.kills + f.prey) + ("" if f.flying() else "✕")
		print("SUM %d %d %d %d %d" % [int(sim.result == BattleSim.Result.WIN), sim.time, sim.seat.kills - sim.score.kills, rushes.filter(func(x: String) -> bool: return "中斷" in x).size(), rushes.size()])
		print("　　寮機 ", wing, " ", tally)
		print("　　燕子 %d 架，每分鐘 %.1f 架；後座 %d 架" % [sim.seat.kills - sim.score.kills, (sim.seat.kills - sim.score.kills) * 60.0 / sim.time, sim.score.kills])
		sim.dispose()
	n = 1 if only >= 0 else n
	print("%s　勝 %d/%d　自己被擊落 %d　平均 %d 秒　每場命中 %.1f 擊落 %.1f 摧毀 %.1f 閃過/打掉飛彈 %.1f 完成燕子的請求 %.1f" % [{"none": "不操作", "new": "新手", "ok": "普通副駕", "pro": "熟練副駕"}[who], win, n, down, secs / n, sum.hits / float(n), sum.kills / float(n), sum.ground / float(n), sum.dodges / float(n), sum.asks / float(n)])
	quit()


func _act(sim: BattleSim, who: String, r: RandomNumberGenerator, n: int) -> void:
	var pro := who == "pro"
	var c := sim.crew
	var me := sim.seat
	c.eye = me.pos
	if n % (15 if pro else 90 if who == "new" else 40) == 0:       # 人的反應速度
		if c.hint >= 0:
			c.choose(c.hint as SeatOps.Arm)
		for m in sim.missiles:
			if m.target == me and sim.rush == BattleSim.Rush.NONE and sim._time_to_hit(m) < (1.7 if pro else 2.6) and me.dodge_cd > 0.5:
				c.flare()
				break
		if c.focus == null:
			c.next_focus()
		if sim.sync >= 100.0:
			sim.unleash()
	if not sim.qte.is_empty() and sim.qte.t < 0.2 and not sim.qte.has("tried"):      # 慢動作裡的反應：普通人八成做得到
		sim.qte.tried = true
		if r.randf() < (0.97 if pro else 0.45 if who == "new" else 0.8):
			while not sim.qte.is_empty() and sim.answer(sim.qte.kind, sim.qte.dir):
				pass
	if c.climbing:
		if not sim.op.targets().is_empty():
			c.aim = me.pos.direction_to(sim.op.targets()[0].pos)
		if c.climb.size() >= 5 or sim.rush_t > 5.0:
			c.fire()
		return
	# 瞄準：朝該打的東西轉過去，帶一點人手的誤差
	var want := c.aim
	match c.arm:
		SeatOps.Arm.SWARM:
			var d := 5000.0
			if c.focus and c.focus.pos.distance_to(me.pos) < d and c._count(c.focus) < 2:
				d = 0.0
				want = me.pos.direction_to(c.focus.pos)
			for f in sim.fighters:
				if f.team == 1 and f.flying() and f.pos.distance_to(me.pos) < d and c._count(f) == 0:
					d = f.pos.distance_to(me.pos)
					want = me.pos.direction_to(f.pos)
		SeatOps.Arm.LASER:
			if not sim.op.targets().is_empty():
				want = me.pos.direction_to(sim.op.targets()[0].pos)
		SeatOps.Arm.LANCE:
			if c.focus:
				want = me.pos.direction_to(c.focus.pos)
				if n % 30 == 0:
					c.fire()
	var off := 0.01 if pro else 0.08 if who == "new" else 0.035
	want = (want + Vector3(sin(n * 0.07), cos(n * 0.05), sin(n * 0.043)) * off).normalized()
	c.aim = c.aim.slerp(want, 0.12 if pro else 0.06).normalized() if c.aim.dot(want) > -0.99 else want
	match c.arm:
		SeatOps.Arm.SWARM:
			if c.locks.size() >= (4 if pro else 3) or not c.locks.is_empty() and n % 150 == 0:
				c.fire()
		SeatOps.Arm.LASER:
			if c.spot and c.bombs >= 1.0 and sim.missiles.filter(func(m: Missile) -> bool: return m.mine and m.ground == c.spot).size() < 2 and n % 30 == 0:
				c.fire()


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
