extends SceneTree
## 世界地圖截圖： godot -s tests/map_shot.gd -- <輸出資料夾>

var main: Node3D


func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	main = load("res://main.tscn").instantiate()
	main.copilot = false
	main.battle_seed = 7
	root.add_child(main)
	await process_frame
	var map: MapScreen = main.map
	map.sel = 4
	map._rebuild()
	await _shot(out + "/m_nation.png")
	var c := Campaign.start(3, 5)
	c.funds = 9000
	for q: int in [0, 1, 2, 4, 5]:
		c.hire(q)
	c.build_airship()
	map.open(c)
	map.speed = 0
	for i in 200:                     # 跑到有警報為止
		c.tick(2.0)
		if c.alerts.size() > 0 and c.day() > 6:
			break
	map.open(c)
	await _shot(out + "/m_alert.png")
	map.sel = -1
	map.page = 0
	map._rebuild()
	await _shot(out + "/m_world.png")
	for i in c.owner.size():
		if c.can_attack(i):
			map.sel = i
	map._rebuild()
	await _shot(out + "/m_enemy.png")
	map.sel = c.bases[3]
	map._rebuild()
	await _shot(out + "/m_own.png")
	Diplomacy.offer(c, 4, "pact")
	map.page = 2
	map.sel = 2 + 8
	map._paint()
	map._rebuild()
	await _shot(out + "/m_dip.png")
	map.sel = -1
	map._rebuild()
	await _shot(out + "/m_dip2.png")
	map.page = 3
	map._paint()
	map._rebuild()
	await _shot(out + "/m_news.png")
	map.page = 1
	map._rebuild()
	await _shot(out + "/m_units.png")
	map.page = 0
	Diplomacy.war(c, c.nation, 2 if c.nation != 2 else 1)      # 暫停中宣戰也要出號外
	for i in 200:
		await process_frame
		if map._extra._t > 1.0:
			break
	print("PASS" if map._extra.busy() else "FAIL", " 宣戰出號外")
	await _shot(out + "/m_extra.png")
	# 陣前簡報與天氣
	for i in c.owner.size():
		if c.can_attack(i):
			main.campaign = c
			main.target = i
	main.show_brief = true
	main._plan(c.attack_mission(main.target))
	main.mission.weather = "storm"
	main.mission.boss = 4
	await _shot(out + "/b_plan.png")
	main._brief()
	var b: BriefScreen = main._panel
	for i in 6:
		b._chars = 999.0
		b._next()
		await _shot(out + "/b_tmp.png")
	b._t += 3.0
	await _shot(out + "/b_brief.png")
	b.finished.emit()
	main.view.rig.set_mode(CameraRig.Mode.CHASE)
	for i in 700:
		main.sim.step(1.0 / 60.0)
		for e in main.sim.drain():
			main.view.handle(e)
			main.hud.handle(e)
			main.radio.handle(e)
	await _shot(out + "/b_storm.png")
	quit()


func _shot(path: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
