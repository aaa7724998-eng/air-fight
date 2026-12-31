extends SceneTree
## 機砲彈道： 子彈不轉彎、直飛目標打得到、變向躲得掉、貼近就難躲；再統計實戰命中率。

var bad := 0

func _check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)
	bad += int(not ok)


## 射手在正後方瞄準完美提前點連射 1 秒，目標以 turn（弧度/秒）轉彎，回傳命中率
func _trial(dist: float, turn: float) -> float:
	var sim := BattleSim.new(1)
	var a := sim.fighters[0]
	var t := sim.fighters[-1]
	for f in sim.fighters:
		if f != a and f != t:
			f.fate = Fighter.Fate.WITHDRAWN
	a.skill = 1.0
	t.fate = Fighter.Fate.FLYING
	a.inert = false          # 只驗彈道，不管飛行
	t.inert = false
	t.hp = 1e9
	a.pos = Vector3(0, 3000, 0)
	a.basis = Basis.IDENTITY
	a.speed = 350.0
	t.pos = Vector3(0, 3000, -dist)
	t.basis = Basis.IDENTITY
	t.speed = 350.0
	var dt := 1.0 / 60.0
	for i in 20:
		sim._fire(a)
	var dir := sim.bullets[0].vel
	for i in 60:
		t.prev_pos = t.pos
		t.basis = t.basis.rotated(Vector3.UP, turn * dt)
		t.pos += t.vel() * dt
		sim._update_bullets(dt)
		if not sim.bullets.is_empty() and turn > 0.0 and i == 5:
			_check(sim.bullets[0].vel == dir or sim.bullets.size() < 20, "子彈方向固定 (%d m)" % dist)
	var hits := sim.drain().filter(func(e: Dictionary) -> bool: return e.type == "gun_hit").size()
	sim.dispose()
	return hits / 20.0


## 飛彈從 2 公里外射來，目標在命中前 at 秒開始急轉（0 = 直飛），回傳命中率
func _missile(at: float) -> float:
	var hits := 0.0
	for k in 24:
		var sim := BattleSim.new(k)
		var a := sim.fighters[-1]
		var t := sim.fighters[0]
		for f in sim.fighters:
			f.fate = Fighter.Fate.WITHDRAWN
		a.fate = Fighter.Fate.FLYING
		t.fate = Fighter.Fate.FLYING
		sim.grounds.clear()
		var from := Vector3(sin(k * 0.35), 0, cos(k * 0.35))
		t.pos = Vector3(0, 3500, 0)
		t.basis = Basis.IDENTITY
		a.pos = from * 2000.0 + t.pos
		a.basis = Basis.looking_at(-from)
		a.speed = 360.0
		t.track = t.fwd()
		a.track = a.fwd()
		sim._launch(a, t)
		var m := sim.missiles[0]
		var began := false
		while not m.dead and m.target:
			var left := m.pos.distance_to(t.pos) / maxf(m.speed - t.vel().dot(m.dir), 100.0)
			t.speed = 360.0
			t.prev_pos = t.pos
			t.dodged = m.id
			if left < at and not began:
				began = true
				sim._begin_move(t, Fighter.Move.BREAK, 1.5)
			t.state = Fighter.State.EVADE if began else Fighter.State.ATTACK
			if began:
				sim._steer(t, 1.0 / 60.0)
			else:
				t.pos += t.vel() / 60.0
			sim._update_missile(m, 1.0 / 60.0)
		hits += float(t.hp < 100.0)
		sim.dispose()
	return hits / 24.0


func _init() -> void:
	var lazy := _missile(0.0)
	var timed := _missile(1.9)
	var late := _missile(0.4)
	print("飛彈命中率： 直飛 %.0f%%、抓準時機急轉 %.0f%%、太晚才轉 %.0f%%" % [lazy * 100, timed * 100, late * 100])
	_check(lazy > 0.8, "不閃的目標躲不掉飛彈")
	_check(timed < 0.45 and late > timed + 0.3, "抓準時機急轉多半甩得掉飛彈，遠比太晚轉好")      # 只靠一次急轉，不含熱焰彈和鑽雲
	_check(late > 0.5, "太晚才閃會中")
	var straight := _trial(700, 0.0)
	var far := _trial(700, 0.65)
	var near := _trial(180, 0.65)
	print("命中率： 700m 直飛 %.0f%%、700m 急轉 %.0f%%、180m 急轉 %.0f%%" % [straight * 100, far * 100, near * 100])
	_check(straight > 0.8, "直飛的目標打得到")
	_check(far < 0.2, "遠距離急轉躲得掉")
	_check(near > 0.8, "貼近後急轉也難躲")
	_check(ceili(100.0 / BattleSim.MISSILE_DAMAGE) == 2, "兩發飛彈擊落")
	print("連續命中 %.1f 秒擊落" % (100.0 / BattleSim.GUN_DAMAGE * BattleSim.GUN_INTERVAL))
	var shots := 0
	var hits := 0
	var fire := 0.0
	var total := 0.0
	for s in 6:
		var sim := BattleSim.new(s + 300)
		var last := {}
		while sim.result == BattleSim.Result.ONGOING:
			sim.step(1.0 / 60.0)
			for b in sim.bullets:
				if not last.has(b):
					shots += 1
					last[b] = true
			for f in sim.fighters:
				if f.flying():
					total += 1
					fire += int(f.firing)
			for e in sim.drain():
				hits += int(e.type == "gun_hit")
		last.clear()
		sim.dispose()
	print("實戰： 每場 %d 發，命中 %.1f%%，開火佔飛行時間 %.1f%%" % [shots / 6, 100.0 * hits / shots, 100 * fire / total])
	quit(1 if bad else 0)
