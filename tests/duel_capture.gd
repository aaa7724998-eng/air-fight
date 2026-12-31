extends "res://tests/capture.gd"
## 一對一測試場的操作測試： godot -s tests/duel_capture.gd -- <輸出資料夾> <種子>

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	out = a[0]
	seed(int(a[1]))
	main = load("res://duel.tscn").instantiate()
	root.add_child(main)
	_run("")


## 直接推進，並保持畫面同步
func _go(secs: float) -> void:
	for i in int(secs * 60):
		if main.sim.result != BattleSim.Result.ONGOING:
			return
		main._step()
		for e in main.sim.drain():
			main.view.handle(e)
			main.hud.handle(e)
		if i % 4 == 0:
			main.view.render(4.0 / 60.0, 4.0 / 60.0, 1.0)


func _run(_s: String) -> void:
	await _frames(4)
	await _press("關")
	await _press("我咬他")
	await _press("鬼牌")
	await _frames(2)
	await _shot("d_settings")
	await _press("用新設定開始")
	await _frames(3)
	_check(not main.sim.armed and main.sim.fighters.size() == 2 and main.sim.fighters[0].nick == "鬼牌" and main.sim.fighters[0].inert, "設定生效")
	for i in 6:
		_go(1.5)
		await _frames(2)
		await _shot("d_fight_%d" % i)
	await _press("0.25 倍")
	_check(main.speed == 0.25, "慢動作")
	await _press("記下這一刻")
	await _frames(2)
	var t: float = main.sim.time
	await _frames(5)
	_check(main.sim.time == t and str(main.code) in main._note.text, "停住並顯示編號")
	await _shot("d_mark")
	await _press("繼續")
	await _frames(20)
	_check(main.sim.time > t, "繼續")
	# 同一編號要重現同一場
	main._begin(false)
	for i in 600:
		main.sim.step(1.0 / 60.0)
	var p: Vector3 = main.sim.fighters[0].pos
	main._begin(false)
	for i in 600:
		main.sim.step(1.0 / 60.0)
	_check(p == main.sim.fighters[0].pos, "同一編號重現同一場")
	var code: int = main.code
	await _press("切換飛法")
	await _frames(2)
	_check(main.style == 1 and not main.sim.fighters[0].inert and main.code == code, "切換飛法保留編號")
	await _tap(main.hud._cells[main.sim.fighters[1]].get_center())
	await _frames(2)
	_check(main.view.rig.follow == main.sim.fighters[1], "可以跟拍對手")
	main.hud.mode_changed.emit(2)
	_go(1.0)
	await _frames(2)
	await _shot("d_foe_cockpit")
	main.hud.mode_changed.emit(1)
	for m in [Fighter.Move.COBRA, Fighter.Move.SCISSORS, Fighter.Move.JINK]:
		main._demos()
		await _frames(2)
		if m == Fighter.Move.COBRA:
			await _shot("d_demos")
		await _press(Fighter.MOVE_NAMES[m])
		await _frames(2)
		var peak := 0.0
		for i in 8:
			_go(0.35 if m == Fighter.Move.COBRA else 0.9)
			peak = maxf(peak, main.sim.fighters[0].aoa())
			await _frames(1)
			await _shot("d_%s_%d" % [Fighter.Move.keys()[m].to_lower(), i])
		if m == Fighter.Move.COBRA:
			_check(peak > 1.3, "眼鏡蛇機頭拉過垂直 (%d 度)" % rad_to_deg(peak))
	main.demo = 0
	main.armed = true
	main.foe = 0
	main._begin(true)
	_go(290.0)
	main.sim.time = maxf(main.sim.time, 299.9)
	main._end_t = 5.0
	await _frames(20)
	_check(_find(root, "再看一次") != null, "結束畫面")
	await _shot("d_end")
	quit()
