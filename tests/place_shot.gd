extends SceneTree
## 各省戰場截圖： godot -s tests/place_shot.gd -- <輸出資料夾> <省份,省份…> [推進秒數]

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var main: Node3D = load("res://main.tscn").instantiate()
	main.copilot = false
	main.battle_seed = 7
	root.add_child(main)
	await process_frame
	var c := Campaign.start(1 if int(a[1].get_slice(",", 0)) > 9 else 2, 3)
	main.campaign = c
	for x in a[1].split(","):
		main._plan(c.attack_mission(int(x)))
		main.roles = [0, 0, 0, Squad.Order.STRIKE]      # 截圖用，不管航程
		await process_frame
		if x == a[1].get_slice(",", 0):
			await _shot("%s/p%s_brief.png" % [a[0], x])
		main._new_battle()
		main._close_panel()
		for i in int(float(a[2] if a.size() > 2 else "30") * 60.0):
			main.sim.step(1.0 / 60.0)
			for e in main.sim.drain():
				main.view.handle(e)
				main.hud.handle(e)
		for i in 6:
			await process_frame
		await _shot("%s/p%s_play.png" % [a[0], x])
		var eye := Camera3D.new()             # 俯瞰戰場
		eye.far = 26000.0
		eye.fov = 55.0
		root.add_child(eye)
		eye.position = Terrain.BASE + Vector3(1100, 750, 2300)
		eye.look_at(Terrain.BASE + Vector3(0, 0, 350))
		eye.make_current()
		main.hud.hide()
		main.set_process(false)
		await process_frame
		await process_frame
		await _shot("%s/p%s_field.png" % [a[0], x])
		main.set_process(true)
		eye.queue_free()
	quit()


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
