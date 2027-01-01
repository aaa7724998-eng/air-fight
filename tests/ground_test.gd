extends SceneTree
## 各省戰場與地面戰。 godot --headless -s tests/ground_test.gd -- <第幾份> <共幾份> ：平行分攤
## 每種任務都要：地形放得下單位、派三隊至少兩場贏一場、放著不管會輸。（ACE 單獨出擊不再保證會贏）

var bad := 0


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var part := int(a[0]) if a.size() > 1 else 0
	var parts := int(a[1]) if a.size() > 1 else 1
	var jobs := []
	for i in Theater.PLACES.size():
		if Theater.kind(i) != Theater.Kind.AIRFIELD or i in [0, 15]:
			jobs.append([i, Theater.kind(i)])
	for d: Array in [[4, Theater.Kind.LANDING], [2, Theater.Kind.ARMOR], [17, Theater.Kind.DRONES], [22, Theater.Kind.LANDING], [5, Theater.Kind.ARMOR]]:
		jobs.append(d)
	for j in range(part, jobs.size(), parts):
		_try(jobs[j][0], jobs[j][1])
	quit(1 if bad else 0)


func _mission(place: int, kind: Theater.Kind) -> Mission:
	var m := Mission.new()
	m.place = place
	m.kind = kind
	m.base_name = Campaign.info(place).name
	m.defend = kind >= Theater.Kind.AIR_RAID
	m.cap = 1
	m.reserve = 0 if m.defend else 1
	m.aces = 4      # ACE 隊開局就到齊
	return m


func _try(place: int, kind: Theater.Kind) -> void:
	Terrain.prepare(place)
	var m := _mission(place, kind)
	var out := []
	var won := 0
	for s in 2:
		var sim := BattleSim.new(s, m, [Squad.Order.AUTO, Squad.Order.AUTO, 0, Squad.Order.AUTO])
		if s == 0:
			for g in sim.grounds:
				var h := Terrain.height(g.pos)
				if g.place == "sea" and h > 3.0 or g.place == "land" and (h < 5.0 or absf(Terrain.height(g.pos + Vector3(20, 0, 0)) - h) > 12.0):
					bad += 1
					print("FAIL %s的%s位置不對，地面高 %.0f" % [m.base_name, g.name, h])
		while sim.result == BattleSim.Result.ONGOING and not sim.done:      # 目標達成就算過關，不等空戰打完
			sim.step(1.0 / 60.0)
			sim.drain()
		out.append("%s %d 秒 剩 %d 防線 %d %s" % ["勝" if sim.done or sim.result == BattleSim.Result.WIN else "敗", sim.time, sim.base_left(), sim.front, sim.failure])
		won += int(sim.done or sim.result == BattleSim.Result.WIN)
		sim.dispose()
	bad += int(won == 0)
	# 燕子只管空戰、不理地面，看會不會真的有壓力
	var idle := BattleSim.new(9, m, [0, 0, 0, Squad.Order.AIR])
	idle.armed = false
	while idle.result == BattleSim.Result.ONGOING:
		idle.step(1.0 / 60.0)
		idle.drain()
	if idle.result == BattleSim.Result.WIN:
		bad += 1
		out.append("放著不管也會贏")
	idle.dispose()
	print("%s %s %s（%s）：%s" % ["FAIL" if won == 0 or "放著" in "".join(out) else "PASS", m.base_name, Theater.STYLE_NAMES[Theater.style(place)], m.title(), "；".join(out)])
