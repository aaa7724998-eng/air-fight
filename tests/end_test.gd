extends SceneTree
## 每場戰役都要能自己結束並跳出結算。 godot --headless -s tests/end_test.gd -- <第幾份> <共幾份>
## 用真正的主程式每格推進，不按任何按鈕；印出玩家實際要等多久

var bad := 0


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var part := int(a[0]) if a.size() > 1 else 0
	var parts := int(a[1]) if a.size() > 1 else 1
	var main: Node3D = load("res://main.tscn").instantiate()
	main.copilot = false
	main.battle_seed = 7
	root.add_child(main)
	await process_frame
	main.map.hide()
	main.set_process(false)
	var n := 0
	for place: int in [0, 1, 2, 5, 7, 9, 11, 14, 15, 20, 22, 25]:
		n += 1
		if n % parts != part:
			continue
		for defend: bool in [false, true]:
			var m := Mission.generate(RandomNumberGenerator.new(), 1)
			m.place = place
			m.kind = Theater.defence(place, 20) if defend else Theater.kind(place)
			m.defend = defend
			m.style = Theater.style(place)
			m.stage = 1
			m.allies = 8
			m.foes = 8
			main.mission = m
			main.battle_seed = 7 + place
			main.roles = [6, 0, 0, 6, 0, 0]
			main._new_battle()
			main._close_panel()
			main._end_t = 0.0
			main.set_process(false)
			var real := 0.0
			var done_at := -1.0
			while main._panel == null and real < 1500.0:
				main._process(1.0 / 30.0)
				real += 1.0 / 30.0
				if done_at < 0.0 and main.sim.done:
					done_at = real
			var ok: bool = main._panel != null and real < 700.0
			bad += int(not ok)
			print("%s %s %s：實際等 %d 秒（遊戲內 %d 秒）　目標達成於 %d 秒　結果 %d phase %d 剩 %d 敵 %d" % ["PASS" if ok else "FAIL", Campaign.info(place).name, m.title(), real, main.sim.time, done_at, main.sim.result, main.sim.phase, main.sim.base_left(), main.sim.team_flying(1).size()])
			main._close_panel()
	quit(1 if bad else 0)
