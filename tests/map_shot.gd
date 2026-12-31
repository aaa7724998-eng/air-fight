extends SceneTree
## 世界地圖截圖： godot -s tests/map_shot.gd -- <輸出資料夾>

var main: Node3D


func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	main = load("res://main.tscn").instantiate()
	main.battle_seed = 7
	root.add_child(main)
	await process_frame
	var map: MapScreen = main.map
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
	map.page = 3
	map._paint()
	map._rebuild()
	await _shot(out + "/m_news.png")
	map.page = 1
	map._rebuild()
	await _shot(out + "/m_units.png")
	quit()


func _shot(path: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
