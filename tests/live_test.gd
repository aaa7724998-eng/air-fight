extends SceneTree
## 戰場新機制：撤退掩護、王牌、天氣與雲、鄰省增援、分兵。 godot --headless -s tests/live_test.gd

var bad := 0


func _init() -> void:
	_evac()
	_boss()
	_sky()
	_link()
	quit(1 if bad else 0)


func _check(ok: bool, what: String) -> void:
	bad += int(not ok)
	print(("PASS " if ok else "FAIL ") + what)


func _run(m: Mission, roles: Array, s: int, limit := 300.0, armed := true) -> Array:
	Terrain.prepare(m.place, m.style, m.stage)
	var sim := BattleSim.new(s, m, roles)
	sim.armed = armed
	var seen := {}
	while sim.result == BattleSim.Result.ONGOING and sim.time < limit:
		sim.step(1.0 / 60.0)
		for e in sim.drain():
			seen[e.type] = seen.get(e.type, 0) + 1
	return [sim, seen]


func _evac() -> void:
	var m := Mission.new()
	m.place = 2
	m.style = "plain"
	m.kind = Theater.Kind.EVAC
	m.defend = true
	m.cap = 1
	m.reserve = 0
	var won := 0
	var out := 0
	for s in 3:
		var r := _run(m, [0, 0, 0, Squad.Order.AUTO], s)
		won += int(r[0].result == BattleSim.Result.WIN)
		out += r[0].arrived
		r[0].dispose()
	var idle := _run(m, [0, 0, 0, Squad.Order.HOLD], 1, 300.0, false)
	_check(won >= 2 and idle[0].arrived < out / 3.0, "撤退掩護：3 場成功 %d 場，平均 %.1f 輛脫身；沒人掩護時只有 %d 輛" % [won, out / 3.0, idle[0].arrived])
	idle[0].dispose()


func _boss() -> void:
	var rows := []
	for n: int in Campaign.BOSSES:
		var fell := 0
		var hurt := 0.0
		for s in 3:
			var m := Mission.new()
			m.defend = true
			m.kind = Theater.Kind.AIR_RAID
			m.cap = 1
			m.reserve = 0
			m.boss = n
			var r := _run(m, [1, 0, 0, 0], s, 150.0)
			var top: Fighter = r[0].squads[1].members[0]
			fell += int(not top.flying())
			hurt += 4 - r[0].team_flying(0).size()
			r[0].dispose()
		rows.append([n, fell, hurt / 3.0])
	var ace := 0
	for n: int in Campaign.BOSSES:
		var m := Mission.new()
		m.defend = true
		m.kind = Theater.Kind.AIR_RAID
		m.cap = 1
		m.reserve = 0
		m.boss = n
		var r := _run(m, [0, 0, 0, 1], 2, 200.0)
		ace += int(not r[0].squads[1].members[0].flying())
		r[0].dispose()
	_check(rows.all(func(x: Array) -> bool: return x[2] >= 0.6) and ace >= 4, "王牌：對蒼鷺隊 " + "、".join(rows.map(func(x: Array) -> String: return "%s 平均打下 %.1f 架" % [Campaign.BOSSES[x[0]].nick, x[2]])) + "；ACE 隊能擊落其中 %d/5 位" % ace)


func _sky() -> void:
	var first := {}
	for w: String in ["clear", "storm", "fog"]:
		var sum := 0.0
		var hide := 0
		for s in 4:
			var m := Mission.new()
			m.defend = true
			m.kind = Theater.Kind.AIR_RAID
			m.cap = 2
			m.reserve = 0
			m.weather = w
			Terrain.prepare(17)
			var sim := BattleSim.new(s, m, [1, 1, 0, 0])
			var opened := false
			while sim.result == BattleSim.Result.ONGOING and sim.time < 80.0:
				sim.step(1.0 / 60.0)
				for e in sim.drain():
					if e.type == "launch" and not opened:
						opened = true
						sum += e.who.pos.distance_to(e.target.pos) / 4.0
					hide += int(e.type == "cloud_escape")
			sim.dispose()
		first[w] = [sum, hide]
	_check(first.clear[0] > first.fog[0] * 1.4 and first.clear[0] > first.storm[0] and first.storm[1] + first.clear[1] + first.fog[1] > 0,
		"天氣：晴天首發 %d 公尺、雷雨 %d、霧 %d；鑽雲甩掉飛彈 %d 次" % [first.clear[0], first.storm[0], first.fog[0], first.clear[1] + first.storm[1] + first.fog[1]])


func _link() -> void:
	var m := Mission.new()
	m.place = 17
	m.cap = 2
	m.reserve = 0
	m.allies = 8
	m.foes = 8
	m.waves = [{"team": 0, "t": 20.0, "from": "灰橋", "nation": "薩維亞"}, {"team": 1, "t": 30.0, "from": "鋼都", "nation": "伏洛斯"}]
	m.other_front = {"to": 3, "name": "鹽湖台地"}
	Terrain.prepare(17)
	var sim := BattleSim.new(1, m, [1, 2, 0, 1])
	var npc := func() -> int: return sim.fighters.filter(func(f: Fighter) -> bool: return f.npc and f.fate != Fighter.Fate.HANGAR).size()
	var at0: int = npc.call()
	var seen := {}
	var gone := false
	var spread := 0.0
	while sim.time < 60.0 and sim.result == BattleSim.Result.ONGOING:
		sim.step(1.0 / 60.0)
		for e in sim.drain():
			seen[e.type] = seen.get(e.type, 0) + 1
		if not sim.front_call.is_empty() and not gone:
			gone = sim.divert(sim.squads[0])
		if sim.time > 15.0 and spread == 0.0:
			var xs := sim.fighters.filter(func(f: Fighter) -> bool: return f.npc and f.flying()).map(func(f: Fighter) -> float: return f.pos.x)
			spread = xs.max() - xs.min()
	_check(seen.get("wave", 0) == 2 and npc.call() == at0 + 8, "鄰省增援趕到：正規軍 %d → %d 架" % [at0, npc.call()])
	_check(gone and sim.diverted and sim.squads[0].order == Squad.Order.WITHDRAW, "另一條戰線告急，可以分兵")
	_check(spread > 5000.0, "正規軍分散在 %.1f 公里寬的戰線上交火" % (spread / 1000.0))
	sim.dispose()
