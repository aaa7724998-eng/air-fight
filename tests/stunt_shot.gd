extends SceneTree
## 特技鏡頭與介面截圖。 godot --fixed-fps 60 -s tests/stunt_shot.gd -- <輸出資料夾>
## 檢查：起因（咬尾的敵機或飛彈）和主角必須同時在畫面裡

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var main: Node3D = load("res://main.tscn").instantiate()
	main.copilot = false
	main.battle_seed = 7
	root.add_child(main)
	await process_frame
	main.map.hide()
	var m := Mission.generate(RandomNumberGenerator.new(), 1)
	m.place = 0
	m.kind = Theater.kind(0)
	m.style = Theater.style(0)
	m.base_name = Campaign.info(0).name
	m.cap = 3
	m.stage = 2
	m.allies = 12
	m.foes = 12
	m.boss = 3
	main.mission = m
	main.roles = [Squad.Order.AUTO, Squad.Order.NONE, Squad.Order.NONE, Squad.Order.AUTO, Squad.Order.NONE, Squad.Order.NONE]
	main._new_battle()
	main._close_panel()
	main.set_process(false)
	var rig: CameraRig = main.view.rig
	var size: Vector2 = root.get_visible_rect().size
	var both := 0
	var frames := 0
	var shots := 0
	var last := false
	RenderingServer.render_loop_enabled = false      # 只畫要存檔的那幾格，需搭配 --fixed-fps；若加入 GPU 粒子要拿掉
	for i in 9000:
		if main.sim.result != BattleSim.Result.ONGOING:
			break
		if rig.pace() > 0.99 or i % 2 == 0:
			main.sim.step(1.0 / 60.0)
			for e in main.sim.drain():
				main.view.handle(e)
				main.hud.handle(e)
				main.radio.handle(e)
		main.radio.update(1.0 / 60.0)
		main.view.render(1.0 / 60.0, 1.0 / 60.0, 1.0)
		main.hud.tick(1.0 / 60.0, 1.0)
		var on: bool = rig.shot == CameraRig.Shot.STUNT
		if on:
			frames += 1
			var ok := true
			for p: Vector3 in [rig.subject.pos, rig.cause_at]:
				ok = ok and not main.view.cam.is_position_behind(p) and Rect2(Vector2.ZERO, size).has_point(main.view.cam.unproject_position(p))
			both += int(ok)
		shots += int(on and not last)
		last = on
		if shots <= 5 and on and absf(rig._shot_t - 1.4) < 0.009 or i in [900, 2400]:
			RenderingServer.render_loop_enabled = true
			for k in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/st_%s.png" % [out, str(shots) if on else "n%d" % i])
			RenderingServer.render_loop_enabled = false
	print("%s 特技鏡頭 %d 次，起因和主角同框 %d%%" % ["PASS" if shots >= 2 and both > frames * 0.85 else "FAIL", shots, 100 * both / maxi(frames, 1)])
	quit()
