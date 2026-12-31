extends SceneTree
## 近拍重錘、信天翁、蒼穹號、轟炸機： godot -s tests/look_shot.gd -- <輸出資料夾>

var main: Node3D
var eye := Camera3D.new()


func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	main.battle_seed = 7
	root.add_child(main)
	await process_frame
	main.map.hide()
	var m := Mission.new()
	m.place = 16
	m.kind = Theater.Kind.PORT
	m.cap = 2
	m.reserve = 0
	m.sam = 3
	m.aaa = 3
	m.airship = 1
	main.mission = m
	main.roles = [0, 0, 0, 1, 2, 2]
	main._new_battle()
	main._close_panel()
	main.set_process(false)
	root.disable_3d = false
	eye.far = 26000.0
	eye.fov = 45.0
	root.add_child(eye)
	eye.make_current()
	main.hud.hide()
	var sim: BattleSim = main.sim
	_run(360)
	sim.call_support(BattleSim.Support.BOMB)
	var heavy: Fighter = sim.squads[1].members[0]
	await _snap("heavy", heavy.pos, heavy.basis * Vector3(26, 12, -24))
	var naval: Fighter = sim.squads[2].members[0]
	await _snap("naval", naval.pos, naval.basis * Vector3(26, 12, -24))
	var ship := sim.airship()
	await _snap("ship", ship.pos, Vector3(300, 70, -300))
	_run(60 * 14)
	var bomber: Ground = sim.bombers()[0]
	await _snap("bomber", bomber.pos, Vector3(150, 50, -190))
	bomber.hp = 0.5
	ship.hp = 0.5
	var at := ship.pos
	_run(150)
	await _snap("ship_down", at, Vector3(420, 120, -420))
	quit()


func _run(n: int) -> void:
	for i in n:
		main.sim.step(1.0 / 60.0)
		for e in main.sim.drain():
			main.view.handle(e)
		if i % 3 == 0:
			main.view.render(0.05, 0.05, 1.0)


func _snap(title: String, at: Vector3, off: Vector3) -> void:
	eye.position = at + off
	eye.look_at(at)
	eye.make_current()
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [OS.get_cmdline_user_args()[0], title])
