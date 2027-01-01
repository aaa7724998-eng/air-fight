extends SceneTree
## 隨機情報 + 隨機任務分配，輸出每場結果供擬合預估勝率：
## godot --headless -s tests/campaign.gd -- <起始種子> <場數> [固定分配，例如 1,2,0]

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var rng := RandomNumberGenerator.new()
	for s in range(int(a[0]), int(a[0]) + int(a[1])):
		rng.seed = s
		var m := Mission.generate(rng, s % 3)
		# 涵蓋戰役裡會出現的情況：機體升級、大量駐軍、防衛戰
		m.gears = [Campaign.GEARS[rng.randi() % 4], Campaign.GEARS[rng.randi() % 4], Campaign.GEARS[rng.randi() % 4], 1.0]
		m.aces = 1 + rng.randi() % 4
		if s % 4 == 3:
			m.reserve += 1
		m.defend = OS.get_environment("DEFEND") == "1"
		if m.defend:
			m.cap = 1 + rng.randi() % 3
			m.reserve = mini(4 - m.cap, 1 + rng.randi() % 2)
			m.sam = 0
			m.aaa = 0
		m.allies = 8
		m.foes = 8
		m.weather = ["clear", "clear", "cloud", "rain", "storm", "fog"][rng.randi() % 6]
		m.place = rng.randi() % 30       # 各種地形、任務與重點目標都要涵蓋
		m.stage = rng.randi() % 4
		var field := Theater.stage(m.place, m.stage, 4)
		m.style = field[0]
		m.kind = field[1] if not m.defend else Theater.defence(m.place, 20)
		if m.defend and m.kind == Theater.Kind.AIR_RAID:
			m.sam = 0
		Terrain.prepare(m.place, m.style, m.stage)
		var roles := []
		if a.size() > 2:
			roles = Array(a[2].split(",")).map(func(x: String) -> int: return int(x))
		else:
			var picks := [Squad.Order.NONE, Squad.Order.AUTO, Squad.Order.AUTO, Squad.Order.ESCORT]      # 和遊戲裡玩家能選的一樣
			while roles.count(Squad.Order.AUTO) == 0:
				roles = [picks[rng.randi() % 4], picks[rng.randi() % 4], picks[rng.randi() % 4]]
		if a.size() <= 2:
			# 三分之一只有 ACE 隊，三分之一混編，三分之一沒有 ACE 隊
			if s / 3 % 3 == 0:
				roles = [0, 0, 0, Squad.Order.AUTO]
			else:
				roles.append(0 if s / 3 % 3 == 1 else Squad.Order.AUTO)
		if OS.get_environment("NOACE") == "1" and roles.size() > 3:      # 只看沒有 ACE 隊的出擊，擬合 FIT / LOSS 用
			while roles.slice(0, 3).count(Squad.Order.AUTO) == 0:
				roles = [Squad.Order.AUTO, [0, Squad.Order.AUTO, Squad.Order.ESCORT][rng.randi() % 3], [0, Squad.Order.AUTO, Squad.Order.ESCORT][rng.randi() % 3], 0]
			roles[3] = 0
		var sim := BattleSim.new(s, m, roles)
		var ev := {}
		var t0 := Time.get_ticks_usec()
		var steps := 0
		while sim.result == BattleSim.Result.ONGOING and steps < 40000:
			sim.step(1.0 / 60.0)
			steps += 1
			for e in sim.drain():
				ev[e.type] = ev.get(e.type, 0) + 1
		var lost := 0
		var kia := 0
		var bad := 0
		for f in sim.fighters:
			bad += int(not f.pos.is_finite())
			if f.team == 0 and not f.npc:
				kia += int(f.fate == Fighter.Fate.KIA)
				lost += int(f.fate in [Fighter.Fate.KIA, Fighter.Fate.EJECTED])
		print(JSON.stringify({"seed": s, "aces": m.aces if roles.size() > 3 and roles[3] != 0 else 0, "solo": int(roles.slice(0, 3).count(0) == 3), "front": sim.front, "level": s % 3, "roles": roles, "x": m.features(m.resolve(roles)).slice(0, 1 if m.defend else 5), "p": m.predict(roles), "pl": m.predict_loss(roles), "win": int(sim.result == 1),
			"res": sim.result, "time": sim.time, "lost": lost, "kia": kia, "n": sim.team_flying(0).size(), "left": sim.base_left(), "ev": ev, "bad": bad,
			"ms": (Time.get_ticks_usec() - t0) / 1000.0 / steps}))
		sim.dispose()
	quit()
