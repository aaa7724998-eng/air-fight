extends SceneTree
## 各種天氣的戰鬥截圖，並檢查王牌名牌不會留在選單上。 godot --fixed-fps 60 -s tests/sky_shot.gd -- <輸出資料夾>

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var main: Node3D = load("res://main.tscn").instantiate()
	main.copilot = false
	main.battle_seed = 7
	root.add_child(main)
	await process_frame
	main.map.hide()
	for d: Array in [["fog", false, 8], ["snow", false, 11], ["rain", false, 2], ["cloud", true, 17]]:
		var m := Mission.generate(RandomNumberGenerator.new(), 1)
		m.place = d[2]
		m.kind = Theater.kind(d[2])
		m.style = Theater.PLACES[d[2]][0]
		m.climate = Campaign.info(d[2]).climate
		m.base_name = Campaign.info(d[2]).name
		m.weather = d[0]
		m.night = d[1]
		m.boss = 2
		m.allies = 8
		m.foes = 8
		main.mission = m
		main.roles = [Squad.Order.AUTO, Squad.Order.NONE, Squad.Order.NONE, Squad.Order.AUTO, Squad.Order.NONE, Squad.Order.NONE]
		main._new_battle()
		main._close_panel()
		main.view.rig.set_mode(CameraRig.Mode.CHASE)
		RenderingServer.render_loop_enabled = false      # 只畫要存檔的那幾格，需搭配 --fixed-fps；若加入 GPU 粒子要拿掉
		for i in 1500:
			main.sim.step(1.0 / 60.0)
			for e in main.sim.drain():
				main.view.handle(e)
				main.hud.handle(e)
				main.radio.handle(e)
			if i % 4 == 0:
				main.view.render(4.0 / 60.0, 4.0 / 60.0, 1.0)
		RenderingServer.render_loop_enabled = true
		for i in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/sky_%s.png" % [out, d[0]])
		main._show_briefing()
		await process_frame
		await process_frame
		print("PASS" if get_nodes_in_group("boss_card").is_empty() else "FAIL", " 名牌不殘留 ", d[0])
	quit()
