extends SceneTree
## 重點目標與 ACE 的脆弱程度。 godot --headless -s tests/siege_test.gd -- [第幾種] [場數]
## 比較「直衝主要目標」和「先拆加成設施」；印出 ACE 被擊落幾架、花多久

const KINDS := [[0, 0], [1, 1], [7, 7], [9, 9], [11, 11], [2, 2], [12, 2], [20, 2]]


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var only := int(a[0]) if a.size() > 0 else -1
	var n := int(a[1]) if a.size() > 1 else 4
	for i in KINDS.size():
		if only >= 0 and i != only:
			continue
		var rows := []
		for rush: bool in [true, false]:
			if rush and a.size() > 2:        # 第三個參數：只跑先拆
				rows.append([0, 0, 0, 0, ""])
				continue
			rows.append(_try(KINDS[i][0], n, rush))
		print("%s　%s　直衝：勝 %d%% %d 秒 ACE 損失 %.1f 被攔截 %.1f　|　先拆：勝 %d%% %d 秒 ACE 損失 %.1f 被攔截 %.1f" % ([Campaign.info(KINDS[i][0]).name, rows[1][4]] + rows[0].slice(0, 4) + rows[1].slice(0, 4)))
	quit()


func _try(place: int, n: int, rush: bool) -> Array:
	var win := 0.0
	var secs := 0.0
	var lost := 0.0
	var blocked := 0.0
	var names := ""
	for s in n:
		var m := Mission.generate(RandomNumberGenerator.new(), 1)
		m.place = place
		m.kind = Theater.kind(place)
		m.style = Theater.style(place)
		m.cap = 2
		m.reserve = 1
		m.sam = 2
		m.aaa = 2
		m.stage = 2
		m.allies = 8
		m.foes = 8
		Terrain.prepare(place, m.style, m.stage)
		var sim := BattleSim.new(s * 7 + 1, m, [1, 0, 0, Squad.Order.AUTO])
		names = "、".join(sim.asset_list().map(func(g: Ground) -> String: return g.name))
		var ace: Squad = sim.squads.filter(func(q: Squad) -> bool: return q.index == BattleSim.ACE_SQUAD)[0]
		while sim.result == BattleSim.Result.ONGOING and sim.time < 600.0:
			if rush and not sim.done:     # 玩家硬指定主要目標
				for g in sim.grounds:
					if g.key and g.alive():
						if ace.aim_ground == null or not ace.aim_ground.alive():
							sim.command(Squad.Cmd.ATTACK, ace, g)
						break
			sim.step(1.0 / 60.0)
			for e in sim.drain():
				blocked += int(e.type == "shielded")
			if sim.done:
				sim.go_home()
		win += float(sim.result == BattleSim.Result.WIN)
		secs += sim.time
		lost += ace.members.filter(func(f: Fighter) -> bool: return f.fate in [Fighter.Fate.EJECTED, Fighter.Fate.KIA]).size()
		sim.dispose()
	return [win / n * 100.0, secs / n, lost / n, blocked / n, names]
