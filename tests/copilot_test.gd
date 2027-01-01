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


func _drag(id: int, p: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = id
	e.position = root.get_final_transform() * p
	e.relative = root.get_final_transform().basis_xform(rel)
	Input.parse_input_event(e)


func _wait(secs: float) -> void:
	await _until(func() -> bool: return false, secs)


## 放一枚從後方逼近的飛彈
func _threat(sim: BattleSim) -> void:
	sim.missiles.clear()
	var m := Missile.new()
	m.team = 1
	m.target = sim.seat
	m.pos = sim.seat.pos - sim.seat.fwd() * 700.0 + sim.seat.basis.x * 120.0
	m.prev_pos = m.pos
	m.dir = m.pos.direction_to(sim.seat.pos)
	m.speed = 800.0
	sim.missiles.append(m)


func _all_seen(sim: BattleSim) -> bool:
	for f in sim.fighters:
		if f.flying() and f != sim.seat:
			var n: Node3D = main.view._planes.get(f)
			if n == null or not n.is_visible_in_tree() or n.global_position.distance_to(f.pos) > 120.0:
				print("看不見 ", f.callsign, " ", n, " ", n.visible if n else false, " ", n.global_position.distance_to(f.pos) if n else -1.0)
				return false
	return true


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
	main.show_brief = true
	board.pressed.emit()
	await process_frame
	var b0: BriefScreen = main._panel
	_check(b0 != null and b0.op != null and b0.op.total() >= 5, "簡報逐項說明 %d 項命令" % (b0.op.total() if b0 and b0.op else 0))
	for i in 5:
		b0._chars = 9999.0
		b0._next()
		await _until(func() -> bool: return false, 0.5)
	await _shot("c_brief")
	b0.finished.emit()
	await process_frame
	var sim: BattleSim = main.sim
	var hud: CopilotHud = main.hud
	var rig: CameraRig = main.view.rig
	_check(hud.visible and sim.seat != null and sim.crew != null and sim.op != null, "坐進燕子的後座，有一連串命令")
	await _until(func() -> bool: return false, 1.0)
	await _shot("c_start")
	_check(sim.entry.distance_to(Vector3.BACK) > 0.05 or main.mission.entry != Vector2.ZERO, "進場方向依世界地圖（%.1f, %.1f）" % [main.mission.entry.x, main.mission.entry.y])
	rig._hero_cd = 999.0
	var mid := root.get_visible_rect().size * 0.5
	var body := func() -> Basis: return main.view.plane_basis(sim.seat, 1.0)
	# 鏡頭：看正前方時整個畫面跟著飛機滾轉
	sim.crew.watch(null)
	rig.look_ahead()
	await _wait(0.8)
	var ahead: float = (-main.view.cam.global_basis.z).angle_to(-body.call().z)
	var level: float = main.view.cam.global_basis.y.angle_to(body.call().y)
	_check(ahead < 0.15 and level < 0.15, "看前面時鏡頭固定在飛機上，一起滾轉（偏 %.2f、傾 %.2f）" % [ahead, level])
	_check(main.view._planes[sim.seat].get_child(0).get_node("Back").visible, "座艙是實體，沒有透明")
	# 轉頭，放手回正
	_touch(0, mid, true)
	for i in 8:
		_drag(0, mid, Vector2(-60, 0))
		await process_frame
	_check(rig._sight_dir.angle_to(Vector3.FORWARD) > 0.2, "拖曳可以轉頭")
	await _shot("c_look")
	_touch(0, mid, false)
	await _wait(3.2)
	_check(rig._sight_dir.angle_to(Vector3.FORWARD) < 0.15 or sim.crew.focus != null, "放手後自己回正")
	# 第三人稱
	await _tap(0, hud._cam.get_center())
	await _wait(0.6)
	_check(rig.third and not rig.in_cockpit() and main.view.cam.global_position.distance_to(sim.seat.pos) > 20.0, "切換到第三人稱")
	await _shot("c_third")
	# 盯住目標
	_check(await _until(func() -> bool: return not sim.crew.marks().is_empty() and sim.team_flying(1).any(func(f: Fighter) -> bool: return f.pos.distance_to(sim.seat.pos) < 4400.0), 60.0), "有敵機可以盯")
	await _tap(0, hud._lock)
	_check(sim.crew.focus != null, "按「盯住」選到目標")
	await _wait(1.0)
	await _shot("c_third_lock")
	await _tap(0, hud._cam.get_center())
	await _wait(0.9)
	var who: Object = sim.crew.focus
	_check(who != null and (-main.view.cam.global_basis.z).angle_to(who.pos - main.view.cam.global_position) < 0.25, "頭會跟著盯住的敵機轉")
	await _shot("c_lock")
	await _tap(0, hud._lock)
	_check(sim.crew.marks().size() < 2 or sim.crew.focus != who, "再按一次換下一個")
	# 燕子自己挑獵物，不會被我的視線拉走
	var mine: Object = sim.crew.focus
	var apart := 0
	for i in 60:
		if sim.crew.focus and sim.seat.target and sim.seat.target != sim.crew.focus:
			apart += 1
		await process_frame
	_check(mine == null or sim.team_flying(1).size() < 2 or apart > 30, "我盯一架，燕子去打別架（%d/60）" % apart)
	# 提前量：三種武器不一樣
	var t: Object = sim.crew.focus if sim.crew.focus else sim.team_flying(1)[0]
	var leads := []
	for k: int in [SeatOps.Arm.SWARM, SeatOps.Arm.LANCE]:
		sim.crew.arm = k as SeatOps.Arm
		leads.append(sim.crew.flight_time(t))
	_check(leads[1] < leads[0], "提前量依武器計算 %s" % [leads])
	# 武器選單
	await _tap(0, hud._tabs[0].get_center())
	_check(sim.crew.arm == SeatOps.Arm.SWARM, "點選單換成蜂群")
	var got := await _until(func() -> bool:
		if sim.crew.focus == null:
			sim.crew.next_focus()
		return sim.crew.locks.size() >= 2, 25.0)
	await _shot("c_swarm")
	await _tap(1, hud._fire)
	_check(got and sim.missiles.any(func(x: Missile) -> bool: return x.swarm), "蜂群鎖定後全部射出")
	await _tap(0, hud._tabs[1].get_center())
	_check(sim.crew.arm == SeatOps.Arm.LANCE, "點選單換成長槍")
	var aimed := await _until(func() -> bool:
		if sim.crew.focus == null:
			sim.crew.next_focus()
		return sim.crew.lance_t >= SeatOps.LANCE_LOCK, 25.0)
	await _shot("c_lance")
	await _tap(1, hud._fire)
	_check(aimed and sim.missiles.any(func(x: Missile) -> bool: return x.mine and x.kind == Missile.Kind.LANCE), "長槍鎖定後發射")
	# 自動尾砲
	sim._quiet_t = 20.0
	sim.time = maxf(sim.time, 20.0)
	for f in sim.fighters:
		if f.team == 1 and not f.hunter and f.flying() and f.pos.distance_to(sim.seat.pos) < 3500.0:
			f.pos = sim.seat.pos + sim.seat.fwd() * 6000.0
			f.prev_pos = f.pos
	await _until(func() -> bool:
		sim._quiet_t = maxf(sim._quiet_t, 10.0)
		return sim.fighters.any(func(f: Fighter) -> bool: return f.hunter and f.flying() and f.pos.distance_to(sim.seat.pos) < 2200.0), 25.0)
	_check(_all_seen(sim), "每一架在飛的敵機都看得到模型")
	var fired := await _until(func() -> bool:
		for f in sim.fighters:        # 放一架到正後方，不靠運氣等追兵
			if f.team == 1 and f.flying():
				f.pos = sim.seat.pos - sim.seat.fwd() * 900.0
				f.prev_pos = f.pos
				break
		return sim.turret_hot > 0.0, 6.0)
	_check(fired, "有人咬上來，尾砲塔自己開火")
	await _shot("c_gun")
	# 對地要先有空優
	for k in 3:
		if sim.op.stage().kind != "site":
			sim.op.stage().done = true
			sim.op.rest = 0.0
			await process_frame
	await _until(func() -> bool: return hud._card_t > 0.5 and hud._card_t < 4.8, 3.0)
	await _shot("c_card")
	_check(sim.op.stage().kind == "site" and not sim.op.superior, "到了據點，空優還沒到手")
	await _tap(0, hud._tabs[2].get_center())
	_check(sim.crew.arm != SeatOps.Arm.LASER, "沒有空優不能對地鎖定")
	_check(await _until(func() -> bool: return sim.op.holding, 60.0), "守備機升空，爭奪空優")
	await _shot("c_contest")
	for f: Fighter in sim.op.rivals():
		f.fate = Fighter.Fate.WITHDRAWN
	_check(await _until(func() -> bool:
		for f: Fighter in sim.op.rivals():
			f.fate = Fighter.Fate.WITHDRAWN
		return sim.op.superior, 20.0), "清空之後取得空優")
	var near := await _until(func() -> bool: return sim.seat.pos.distance_to(sim.op.stage().pos) < 4200.0, 60.0)
	await _tap(0, hud._tabs[2].get_center())
	_check(near and sim.crew.arm == SeatOps.Arm.LASER, "有空優就能用導引彈")
	await _until(func() -> bool: return sim.crew.spot != null and rig.shot == CameraRig.Shot.POD, 8.0)
	_check(sim.crew.spot != null, "導引彈自動看向目標")
	await _shot("c_laser")
	await _tap(1, hud._fire)
	_check(sim.guiding() != null, "導引彈離架")
	var g := sim.guiding()
	await _until(func() -> bool: return sim.guiding() == null, 12.0)
	_check(g != null and sim._laser(g) > 0.5, "準星黏在目標上（照射 %d%%）" % (100.0 * sim._laser(g) if g else 0.0))
	# 碰拳：全攻擊
	sim.crew.gesture = {}
	sim.sync = 100.0
	sim.saved_once = false
	await process_frame
	await _shot("c_fist")
	await _tap(0, hud._fist)
	_check(sim.rush != BattleSim.Rush.NONE, "碰拳進入全攻擊模式")
	sim.seat.hp = sim.seat.max_hp
	# 慢動作：點掉飛彈
	sim.qte = {}
	_threat(sim)
	sim._ask_qte("tap", sim.missiles[-1], 1)
	await process_frame
	_check(rig.pace() < 0.3, "威脅逼近時進入慢動作")
	await _wait(0.5)
	await _shot("c_qte_tap")
	var dodged: int = sim.score.dodges
	await _tap(0, mid)
	_check(sim.qte.is_empty() and sim.score.dodges > dodged, "點一下就打掉飛彈")
	sim._qte_cd = 0.0
	_threat(sim)
	sim._ask_qte("swipe", sim.missiles[-1], 1)
	sim.qte.dir = Vector2.LEFT
	await _wait(0.3)
	await _shot("c_qte_swipe")
	_touch(0, mid, true)
	for i in 3:
		_drag(0, mid, Vector2(40, 0))
		await process_frame
	var wrong: bool = not sim.qte.is_empty()
	_touch(0, mid, false)
	_touch(0, mid, true)
	for i in 3:
		_drag(0, mid, Vector2(-40, 0))
		await process_frame
	_touch(0, mid, false)
	_check(wrong and sim.qte.is_empty(), "要往箭頭方向滑才算")
	_threat(sim)
	sim._ask_qte("tap", sim.missiles[-1], 1)
	sim.rush_cover = false            # 先拿掉雨傘的補漏
	var hp := sim.seat.hp
	await _until(func() -> bool: return sim.qte.is_empty(), 5.0)
	_check(sim.rush_miss == 1 and sim.seat.hp < hp, "沒處理到會中彈")
	# 俯衝和拉升
	_check(await _until(func() -> bool:
		sim._calm_t = 0.0
		sim._qte_cd = 5.0
		return sim.rush == BattleSim.Rush.DIVE and sim.seat.fwd().y < -0.3, 30.0), "燕子朝目標俯衝")
	await _shot("c_dive")
	_check(await _until(func() -> bool:
		sim._calm_t = 0.0
		sim._qte_cd = 5.0
		return sim.rush == BattleSim.Rush.CLIMB, 30.0) and sim.rail_left < BattleSim.RAIL_SHOTS, "打完軌道砲後拉起")
	_check(await _until(func() -> bool: return sim.crew.climb.size() >= 2 or sim.op.targets().is_empty(), 9.0), "拉升時可以一次鎖定多個地面目標")
	await _shot("c_climb")
	await _tap(1, hud._fire)
	_check(sim.missiles.any(func(x: Missile) -> bool: return x.mine and x.ground != null and x.lased > 19.0), "一次全部投下")
	sim._end_rush(false)
	# 燕子的手勢
	sim.crew.gesture = {}
	sim.sync = 10.0
	sim.crew.flares = 2.0
	sim.crew._start("flare", null, 4.0)
	await process_frame
	await process_frame
	var trust := sim.sync
	await _tap(0, hud._flare)
	await process_frame
	await process_frame
	_check(sim.sync > trust, "照燕子的手勢做，信任增加")
	sim.saved_once = false
	# 第一次被擊落會硬撐，第二次才跳傘；跳傘後快轉到結算
	sim._damage(sim.seat, 9999.0, null, true)
	_check(sim.seat.flying() and sim.saved_once, "第一次撐不住，燕子硬把飛機拉回來")
	sim._damage(sim.seat, 9999.0, null, true)
	_check(sim.seat.fate == Fighter.Fate.EJECTED, "第二次一定跳傘生還")
	_check(await _until(func() -> bool: return main._panel != null, 90.0), "跳傘後會快轉到結算，不會卡住")
	await _shot("c_result")
	var merit: int = main.campaign.merit
	for b: Button in main.find_children("*", "Button", true, false):
		if b.text == "回到世界地圖" and not b.is_queued_for_deletion():
			b.pressed.emit()
			break
	await process_frame
	_check(main.campaign.merit >= merit and main.campaign.sortie.is_empty() and map.visible, "回到地圖")
	Campaign.erase()
	quit(1 if bad else 0)
