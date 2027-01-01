extends SceneTree
## 戰場新機制：撤退掩護、王牌、天氣與雲、鄰省增援、分兵。 godot --headless -s tests/live_test.gd

var bad := 0


## 可指定只跑一項： evac | boss | sky | link | slaughter
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var only := a[0] if a.size() > 0 else ""
	for t: Array in [["evac", _evac], ["boss", _boss], ["sky", _sky], ["link", _link], ["slaughter", _slaughter], ["mask", _mask], ["wing", _wing]]:
		if only in ["", t[0]]:
			t[1].call()
	quit(1 if bad else 0)


## 寮機的專長：各做各的事，性能也真的不同
func _wing() -> void:
	var m := Mission.new()
	m.place = 0
	m.stage = 1
	m.cap = 2
	m.reserve = 1
	m.allies = 8
	m.foes = 8
	m.entry = Vector2.UP
	Terrain.prepare(0, m.style, 1)
	var sim := BattleSim.new(3, m, [6, 0, 0, 6, 0, 0])
	sim.board()
	var w := {}
	for j: int in [1, 2, 3]:
		w[j] = {"f": sim.wingman(j), "top": 0.0, "far": 0.0, "high": 0.0, "n": 0}
	var seen := {}
	for i in 60 * 120:
		sim.step(1.0 / 60.0)
		if i > 60 * 50 and not sim.op.stage().units.any(func(g: Ground) -> bool: return g.weapon != ""):      # 推進到有防空的據點，紙鶴才有東西打
			sim.op.stage().done = true
			sim.op.rest = 0.0
		for e in sim.drain():
			seen[e.type] = seen.get(e.type, 0) + 1
		for j: int in w:
			var f: Fighter = w[j].f
			if f and f.flying() and sim.time > 15.0:
				w[j].top = maxf(w[j].top, f.speed)
				w[j].far += f.pos.distance_to(sim.seat.pos)
				w[j].high += f.pos.y
				w[j].n += 1
	var far := func(j: int) -> float: return w[j].far / maxf(w[j].n, 1)
	_check(w[2].top > w[1].top + 40.0 and w[2].top > w[3].top, "節拍衝最快（雨傘 %d、節拍 %d、紙鶴 %d）" % [w[1].top, w[2].top, w[3].top])
	_check(far.call(1) < far.call(2) and far.call(1) < far.call(3), "雨傘守在燕子身邊（平均 %d 公尺，節拍 %d、紙鶴 %d）" % [far.call(1), far.call(2), far.call(3)])
	_check(w[3].high / w[3].n > w[1].high / w[1].n, "紙鶴飛得比較高（%d 對 %d 公尺）" % [w[3].high / w[3].n, w[1].high / w[1].n])
	_check(w[1].f.max_hp > w[2].f.max_hp * 1.5, "雨傘最耐打")
	_check(seen.has("charge") and seen.has("snipe"), "節拍衝鋒 %d 次、紙鶴遠距狙擊 %d 次" % [seen.get("charge", 0), seen.get("snipe", 0)])
	sim.dispose()
	# 補漏：第一次由雨傘擋下，第二次才算你的；他不在就沒有
	for absent: bool in [false, true]:
		var b := BattleSim.new(3, m, [6, 0, 0, 6, 0, 0])
		b.board()
		if absent:
			b.wingman(Fighter.Job.GUARD).fate = Fighter.Fate.WITHDRAWN
		b.sync = 100.0
		b.unleash()
		var miss := func() -> void:
			var k := Missile.new()
			k.team = 1
			k.target = b.seat
			k.pos = b.seat.pos + Vector3.UP * 300.0
			b.missiles.append(k)
			b._ask_qte("tap", k, 1)
			b._qte_fail()
		miss.call()
		if absent:
			_check(b.rush_miss == 1, "雨傘不在，第一次漏掉就中彈")
		else:
			_check(b.rush_miss == 0 and b.seat.hp >= b.seat.max_hp, "第一次漏掉由雨傘補上")
			miss.call()
			_check(b.rush_miss == 1, "第二次漏掉就要自己承擔")
		b.dispose()


## 山後面的目標：不能鎖定、不能打，飛彈會跟丟或撞山；移到看得到的地方就恢復
func _mask() -> void:
	var m := Mission.new()
	m.place = 7
	m.style = "mountain"
	m.stage = 1
	m.cap = 2
	m.reserve = 1
	m.allies = 8
	m.foes = 8
	m.entry = Vector2.UP
	Terrain.prepare(7, "mountain", 1)
	var sim := BattleSim.new(1, m, [6, 0, 0, 6, 0, 0])
	sim.board()
	var top := 0.0
	var me := sim.seat
	var foe: Fighter = sim.fighters.filter(func(f: Fighter) -> bool: return f.team == 1)[0]
	# 找一道夠高的山脊，兩架飛機各在一邊
	var ends := []
	for i in 6000:
		var a := Terrain.BASE + Vector3(sim.rng.randf_range(-8000, 8000), 0, sim.rng.randf_range(-8000, 8000))
		var b := a + Vector3.FORWARD.rotated(Vector3.UP, sim.rng.randf() * TAU) * 3400.0
		a.y = maxf(Terrain.height(a), Terrain.height(b)) + 150.0
		b.y = a.y
		top = 0.0
		for k in 35:
			top = maxf(top, Terrain.height(a.lerp(b, k / 34.0)))
		if top > a.y + 200.0:
			ends = [a, b]
			break
	var others := sim.fighters.filter(func(f: Fighter) -> bool: return f != me and f != foe)
	for f: Fighter in others:
		f.pos = Vector3(0, 9000, 40000)
	for g in sim.grounds:
		g.pos = Vector3(0, 0, 60000)
	me.pos = ends[0]
	me.speed = 0.0              # 靶機停在原地，飛彈才不會因為提前量打偏
	foe.pos = ends[1]
	sim.crew.arm = SeatOps.Arm.SWARM
	var count := func() -> int:
		sim._views.clear()
		sim.crew.locks.clear()
		sim.crew.aim = me.pos.direction_to(foe.pos)
		for i in 60:
			sim.crew._sweep(1.0 / 60.0)
		return sim.crew.locks.size()
	var hid: int = count.call()
	var said: bool = sim.crew.masked and sim.crew.fire() == "masked"
	var fly := func() -> Missile:
		sim._views.clear()
		var k := Missile.new()
		k.owner = foe
		k.team = 1
		k.target = me
		k.pos = foe.pos
		k.prev_pos = k.pos
		k.dir = foe.pos.direction_to(me.pos)
		for i in 360:
			sim.time += 1.0 / 60.0
			sim._tick += 1
			if k.target and not k.dead:
				sim._update_missile(k, 1.0 / 60.0)
		return k
	var lost: Missile = fly.call()
	var hp := me.hp
	var safe := me.hp == hp and (lost.target == null or lost.dead)
	me.pos.y = top + 900.0
	foe.pos.y = top + 900.0
	var open: int = count.call()
	_check(hid == 0 and said and open > 0, "山擋住就鎖不到（山高 %d，鎖定 %d → 飛高後 %d），而且會提示原因" % [top, hid, open])
	var hit: Missile = fly.call()
	_check(ends.size() == 2 and safe and hit.dead and me.hp < hp, "飛彈追不到山後面的目標，同樣距離沒有山就打得中")
	var t := Time.get_ticks_usec()
	for i in 400:
		Terrain.clear(ends[0] + Vector3(i, 0, 0), ends[1])
	print("一次視線計算 %.0f 微秒" % ((Time.get_ticks_usec() - t) / 400.0))
	sim.dispose()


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
		for s in 5:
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
		rows.append([n, fell, hurt / 5.0])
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
		for s in 6:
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
						sum += e.who.pos.distance_to(e.target.pos) / 6.0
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


## 敵方王牌要在友軍裡大開殺戒，但所有王牌被打下來都活著
func _slaughter() -> void:
	var rows := []
	var dead := 0
	for n: int in Campaign.BOSSES.keys() + [-22]:
		var prey := 0
		var mins := 0.0
		for s in 2:
			var m := Mission.new()
			m.defend = true
			m.kind = Theater.Kind.AIR_RAID
			m.cap = 2
			m.reserve = 0
			m.allies = 12
			m.foes = 8
			if n > 0 or n == 0:
				m.boss = n
			else:
				m.shadows = [22]
			var r := _run(m, [1, 0, 0, 0], s, 120.0)
			prey += r[0].squads[1].members[0].prey
			mins += r[0].time / 60.0
			for f: Fighter in r[0].fighters:
				dead += int(BattleSim.is_ace(f) and f.fate == Fighter.Fate.KIA)
			r[0].dispose()
		rows.append([n, prey / mins])
	_check(rows.all(func(x: Array) -> bool: return x[1] >= 1.2) and dead == 0, "王牌每分鐘屠殺友軍：" + "、".join(rows.map(func(x: Array) -> String: return "%s %.1f 架" % ["SHADOW 22" if x[0] < 0 else Campaign.BOSSES[x[0]].nick, x[1]])) + "；王牌陣亡 %d" % dead)
	var c := Campaign.start(3, 1)
	c.boss_down(2)
	var out := c.boss_fit(2)
	c.clock += 24.0 * 9
	var back := c.boss_fit(2)
	for i: int in c.provinces(2):
		c.take(i, 3, true)
	_check(not out and back and not c.bosses.has(2), "王牌被擊落要養傷、之後會回來；國家滅亡才消失")
