extends SceneTree
## 副駕模式：用真實觸控事件操作並截圖。 xvfb-run godot --fixed-fps 20 -s tests/copilot_test.gd -- <輸出資料夾>

var main: Node3D
var out := ""
var bad := 0


func _check(ok: bool, what: String) -> void:
	bad += int(not ok)
	print("PASS " if ok else "FAIL ", what)


func _touch(id: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = id
	e.position = root.get_final_transform() * p
	e.pressed = down
	Input.parse_input_event(e)


func _tap(id: int, p: Vector2) -> void:
	_touch(id, p, true)
	await process_frame
	_touch(id, p, false)
	await process_frame


func _shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	RenderingServer.render_loop_enabled = false      # 只畫要存檔的那幾格，需搭配 --fixed-fps；若加入 GPU 粒子要拿掉


func _until(f: Callable, secs: float) -> bool:
	for i in int(secs * 20.0):
		if f.call():
			return true
		await process_frame
	return false


func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	Campaign.erase()
	main = load("res://main.tscn").instantiate()
	main.battle_seed = 7
	root.add_child(main)
	RenderingServer.render_loop_enabled = false
	await process_frame
	var map: MapScreen = main.map
	map._begin()
	_check(await _until(func() -> bool: return not map.campaign.sortie.is_empty(), 30.0), "總部自己下出擊命令")
	await process_frame
	await _shot("c_order")
	var board: Button
	for b: Button in map.find_children("*", "Button", true, false):
		if b.text == "登機" and not b.is_queued_for_deletion():
			board = b
	_check(board != null, "看得到登機鈕")
	board.pressed.emit()
	await process_frame
	var sim: BattleSim = main.sim
	var hud: CopilotHud = main.hud
	_check(main.hud.visible and sim.seat != null and sim.seat.manned, "坐進燕子的後座")
	await _until(func() -> bool: return false, 2.0)
	await _shot("c_start")
	# 換目標、標定
	await _tap(0, hud._next)
	_check(sim.seat.wish != null, "換目標鈕會標定")
	# 兩指同時：左手閃避、右手按住干擾
	_touch(0, hud._jam, true)
	await process_frame
	await process_frame
	_touch(1, hud._pad + Vector2(60, 0), true)
	await process_frame
	await process_frame
	_check(sim.jamming and sim.seat.call_t > 0.0, "兩指同時操作：按住干擾，同時喊右閃")
	await _shot("c_break")
	_touch(1, hud._pad, false)
	_touch(0, hud._jam, false)
	await process_frame
	await process_frame
	_check(not sim.jamming, "放開就停止干擾")
	# 對空
	var foe: Fighter = sim.team_flying(1)[0]
	sim.mark(foe)
	var ready := await _until(func() -> bool: return sim.shot_state() == "ok" and sim.prey_now() is Fighter, 40.0)
	await _shot("c_lock")
	var n := sim.seat.missiles
	await _tap(1, hud._fire)
	_check(ready and sim.seat.missiles < n, "鎖定後按發射，空對空飛彈離架")
	# 對地與導引
	for g: Ground in sim.asset_list():
		if g.alive() and g.kind != "EYE":
			sim.mark(g)
			break
	if sim.seat.wish is Ground:
		ready = await _until(func() -> bool: return sim.shot_state() == "ok", 70.0)
		await _tap(1, hud._fire)
		await process_frame
		var pod := await _until(func() -> bool: return main.view.rig.shot == CameraRig.Shot.POD, 2.0)
		_check(ready and pod, "發射對地飛彈後切到導引莢艙")
		await _until(func() -> bool: return false, 0.8)
		await _shot("c_pod")
		var m := sim.guiding()
		for i in 120:                 # 用拖曳把準星拉回目標
			if sim.guiding() == null or main.view.rig.shot != CameraRig.Shot.POD:
				break
			var off: Vector2 = main.view.rig._pod
			var d := InputEventScreenDrag.new()
			if i == 0:
				_touch(0, root.get_visible_rect().size * 0.5, true)
				await process_frame
			d.index = 0
			d.position = root.get_final_transform() * (root.get_visible_rect().size * 0.5)
			d.relative = root.get_final_transform().basis_xform(off * 40.0)
			Input.parse_input_event(d)
			await process_frame
		_touch(0, root.get_visible_rect().size * 0.5, false)
		_check(m == null or sim._laser(m) > 0.5, "拖曳能把準星壓在目標上（照射 %d%%）" % (100.0 * sim._laser(m) if m else 0.0))
	await _until(func() -> bool: return main.view.rig.shot != CameraRig.Shot.POD, 6.0)
	# 飛彈來襲
	sim.seat.hp = 100.0
	var k := Missile.new()
	k.team = 1
	k.target = sim.seat
	k.pos = sim.seat.pos + sim.seat.fwd() * 5200.0 + sim.seat.basis.x * 2600.0
	k.prev_pos = k.pos
	k.dir = k.pos.direction_to(sim.seat.pos)
	k.speed = 900.0
	sim.missiles.append(k)
	_check(await _until(func() -> bool: return sim._time_to_hit(k) < 1.7, 12.0), "飛彈來襲")
	await _shot("c_threat")
	await _tap(0, hud._pad + Vector2(0, -60))
	_check(k.target == null, "抓準時機喊閃避，甩掉飛彈（%s）" % hud._verdict)
	# 王牌時刻
	sim.sync = 100.0
	await process_frame
	await _shot("c_ready")
	await _tap(0, hud._rage.get_center())
	_check(sim.rage_t > 0.0 and main.view.rig.pace() < 0.5, "交給你了：時間變慢")
	for f: Fighter in sim.team_flying(1).slice(0, 3):
		sim.paint(f)
	await process_frame
	await _shot("c_rage")
	var flying := sim.missiles.size()
	await _tap(1, hud._fire)
	_check(sim.missiles.size() > flying and sim.rage_t <= 0.0, "一次齊射所有標定的目標")
	main.hud.mode_changed.emit(CameraRig.Mode.CHASE)
	await _until(func() -> bool: return false, 1.0)
	await _shot("c_chase")
	# 跳傘後快轉到結束，並跳出結算
	sim.seat.hp = 1.0
	sim._damage(sim.seat, 999.0, null, true)
	_check(sim.seat.fate == Fighter.Fate.EJECTED, "被擊落一定跳傘生還")
	_check(await _until(func() -> bool: return main._panel != null, 60.0), "跳傘後會快轉到結算，不會卡住")
	await _shot("c_result")
	var merit: int = main.campaign.merit
	for b: Button in main.find_children("*", "Button", true, false):
		if b.text == "回到世界地圖" and not b.is_queued_for_deletion():
			b.pressed.emit()
			break
	await process_frame
	_check(main.campaign.merit > merit and main.campaign.sortie.is_empty() and map.visible, "功勳入帳，回到地圖")
	main.campaign.merit = 200
	map.page = 1
	map._rebuild()
	await process_frame
	await _shot("c_kit")
	Campaign.erase()
	quit(1 if bad else 0)
