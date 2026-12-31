extends SceneTree
## 大規模戰鬥的運算量： godot --headless -s tests/scale_test.gd
## 32 架精英再加上雙方正規空軍，量每一步要幾毫秒（一秒跑 60 步，手機上最好在 6 毫秒以內）

func _init() -> void:
	for n: int in [0, 8, 12, 16]:
		Terrain.prepare(2)
		var m := Mission.new()
		m.place = 2
		m.kind = Theater.Kind.PUSH
		m.cap = 2
		m.reserve = 2
		m.sam = 3
		m.aaa = 3
		m.allies = n
		m.foes = n
		var sim := BattleSim.new(1, m, [1, 2, 3, 1])
		for q in sim.squads:
			if q.launch_at > 0.0:
				q.launch_at = 1.0
		var t0 := Time.get_ticks_usec()
		var steps := 0
		while steps < 3000 and sim.result == BattleSim.Result.ONGOING:
			sim.step(1.0 / 60.0)
			sim.drain()
			steps += 1
		var down := [0, 0]
		for f in sim.fighters:
			if f.npc and not f.flying():
				down[f.team] += 1
		print("正規軍各 %d 架　共 %d 架戰機、%d 個地面單位　每步 %.2f 毫秒　%d 秒內正規軍損失 我 %d 敵 %d" % [n, sim.fighters.size(), sim.grounds.size(),
			(Time.get_ticks_usec() - t0) / 1000.0 / steps, steps / 60, down[0], down[1]])
		sim.dispose()
	quit()
