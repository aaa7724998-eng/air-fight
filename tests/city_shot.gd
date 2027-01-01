extends SceneTree
## 城市空拍，在真正的戰場裡拍。 godot --rendering-method mobile -s tests/city_shot.gd -- <輸出資料夾>

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var main: Node3D = load("res://main.tscn").instantiate()
	main.copilot = false
	main.battle_seed = 7
	root.add_child(main)
	await process_frame
	main.map.hide()
	for d: Array in [[17, "clear", false], [17, "cloud", true], [2, "clear", false]]:
		var m := Mission.generate(RandomNumberGenerator.new(), 1)
		m.place = d[0]
		m.kind = Theater.kind(d[0])
		m.style = Theater.style(d[0])
		m.climate = Campaign.info(d[0]).climate
		m.weather = d[1]
		m.night = d[2]
		main.mission = m
		main.roles = [Squad.Order.AUTO, 0, 0, 0, 0, 0]
		main._new_battle()
		main._close_panel()
		for i in 3:
			await process_frame
		main.set_process(false)
		main.hud.hide()
		var at: Vector2 = Land.cities[0][0]
		var c := Terrain.BASE + Vector3(at.x, 0, at.y)
		c.y = Terrain.height(c)
		var eye := Camera3D.new()
		eye.far = 38000.0
		eye.fov = 55.0
		root.add_child(eye)
		eye.position = c + Vector3(900, 420, 1500)
		eye.look_at(c + Vector3(0, 60, 0))
		eye.make_current()
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/cs_%d_%s.png" % [out, d[0], "night" if d[2] else "day"])
		eye.queue_free()
		main.set_process(true)
	quit()
