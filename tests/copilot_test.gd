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
	# 拖曳移動準星，點按鈕不會誤拖
	var was: Vector3 = sim.crew.aim
	var mid := root.get_visible_rect().size * 0.5
	_touch(0, mid, true)
	await process_frame
	for i in 6:
		_drag(0, mid, Vector2(-40, 0))
		await process_frame
	_touch(0, mid, false)
	await process_frame
	_check(was.angle_to(sim.crew.aim) > 0.08, "拖曳會移動準星")
	# 鏡頭：不管往哪裡看，自己的飛機都還在；擋住準星時探頭或透視
	var seen := []
	for d: Vector3 in [Vector3(0.8, -0.5, -0.6), Vector3(-0.8, -0.5, -0.6), Vector3(0.0, -0.6, -0.8), Vector3(0.0, 0.1, -1.0), Vector3(0.1, -0.4, 1.0)]:
		for k in 16:
			rig._set_aim((main.view.plane_basis(sim.seat, 1.0) * d).normalized())
			rig._glide_t = 0.0
			await process_frame
		seen.append([rig._eye.x, rig.ghost if rig.ghost < 0.1 or main.view._ghost._on else 0.0, rig.in_cockpit() and main.view._planes[sim.seat].get_child(0).get_node("Back").visible])
	_check(seen.all(func(v: Array) -> bool: return v[2]), "往任何方向看都不會把飛機藏起來")
	_check(seen[0][0] > 0.4 and seen[1][0] < -0.4 and absf(seen[3][0]) < 0.1, "往側下方看會往那一側探頭")
	_check(seen[2][1] > 0.8 and seen[4][1] > 0.8 and seen[3][1] < 0.1 and main.view._ghost._mats.size() >= 2 and not main.view._ghost._slots.is_empty(), "機身擋住準星時變透視，平視時是實體")
	rig._idle_t = 9.0
	rig._hero_cd = 0.0
	sim.missiles.clear()
	rig.hero(0.8)
	await process_frame
	var out_side: bool = rig.shot == CameraRig.Shot.HERO
	await _until(func() -> bool: return false, 1.2)
	_check(out_side and rig.shot == CameraRig.Shot.COCKPIT, "機外短鏡頭會自己回到座艙")
	rig._hero_cd = 0.0
	sim.missiles.clear()
	rig._idle_t = 9.0
	rig.hero(3.0)
	_touch(0, mid, true)
	_drag(0, mid, Vector2(-30, 0))
	await process_frame
	await process_frame
	_touch(0, mid, false)
	_check(rig.shot == CameraRig.Shot.COCKPIT, "手一碰畫面，機外鏡頭馬上還給玩家")
	rig._hero_cd = 999.0
	# 蜂群：放一隊敵機在後方，轉過去掃，鎖住、一次射出
	await _tap(0, hud._tabs[1])
	_check(await _until(func() -> bool: return not sim.team_flying(1).is_empty() and sim.team_flying(1)[0].pos.distance_to(sim.seat.pos) < 4400.0, 60.0), "敵機進入蜂群射程")
	await _tap(0, hud._tabs[1])
	var got := await _until(func() -> bool:
		if sim.team_flying(1).is_empty():
			return true
		if sim.crew.locks.is_empty():
			rig.look_to(sim.team_flying(1)[0].pos - sim.seat.pos)
		return sim.crew.locks.size() >= 3, 20.0)
	await _shot("c_swarm")
	var had := sim.missiles.size()
	await _tap(1, hud._fire)
	_check(got and sim.missiles.filter(func(x: Missile) -> bool: return x.swarm).size() >= 2, "準星掃過鎖定，按發射一次全部射出")
	# 尾砲：自動轉身，按住連射，同一根手指可以拖
	var h: Fighter = sim.team_flying(1)[0] if not sim.team_flying(1).is_empty() else null
	sim._quiet_t = 20.0
	sim.time = maxf(sim.time, 20.0)
	await _until(func() -> bool: return sim.fighters.any(func(f: Fighter) -> bool: return f.hunter and f.flying()), 12.0)
	await _until(func() -> bool: return sim.fighters.any(func(f: Fighter) -> bool: return f.hunter and f.flying() and f.pos.distance_to(sim.seat.pos) < 1700.0), 14.0)
	_check(_all_seen(sim), "每一架在飛的敵機都看得到模型，包括中途加入的截擊機")
	await _tap(0, hud._tabs[0])
	await _until(func() -> bool: return false, 0.8)
	_check(rig.seat_rear(), "選尾砲會自動轉身看後面")
	_touch(1, hud._fire, true)
	await _until(func() -> bool: return false, 0.5)
	_check(sim.crew.trigger and sim.crew.heat > 0.02, "按住發射會連射並發熱")
	await _shot("c_gun")
	_touch(1, hud._fire, false)
	await process_frame
	await process_frame
	_check(not sim.crew.trigger, "放開就停火")
	await _tap(0, hud._flip)
	await _until(func() -> bool: return false, 0.8)
	_check(not rig.seat_rear(), "回頭鈕會轉回前面")
	for f in sim.fighters:            # 打光截擊機，讓同一批飛機重新上場
		if f.hunter and f.flying():
			sim._damage(f, 9999.0, sim.seat, true)
	await _until(func() -> bool: return false, 1.0)
	sim._quiet_t = 30.0
	await _until(func() -> bool:
		for f in sim.fighters:        # 附近有別的敵機時截擊機不會出場，先把它們移遠
			if f.team == 1 and not f.hunter and f.flying() and f.pos.distance_to(sim.seat.pos) < 3500.0:
				f.pos = sim.seat.pos + sim.seat.fwd() * 6000.0
				f.prev_pos = f.pos
		sim._quiet_t = maxf(sim._quiet_t, 10.0)
		return sim.fighters.any(func(f: Fighter) -> bool: return f.hunter and f.flying()), 20.0)
	await _until(func() -> bool: return false, 0.5)
	_check(sim.fighters.any(func(f: Fighter) -> bool: return f.hunter and f.flying()) and _all_seen(sim), "截擊機重新上場後也看得到")
	# 對燕子喊話
	await _tap(0, hud._pad + Vector2(0, 60))
	_check(sim.crew.steady_t > 0.0, "喊「穩住」，燕子平飛")
	await _tap(0, hud._pad + Vector2(-60, 0))
	_check(sim.seat.call_t > 0.0, "喊「左閃」，燕子照做")
	# 導引彈：跳到第一個據點
	for k in 3:
		if sim.op.stage().kind != "site":
			sim.op.stage().done = true
			sim.op.rest = 0.0
			await process_frame
	await _until(func() -> bool: return hud._card_t > 0.5 and hud._card_t < 4.8, 3.0)
	await _shot("c_card")
	var site: Dictionary = sim.op.stage()
	_check(site.kind == "site" and site.units.size() >= 3, "據點「%s」有 %d 個單位" % [site.title, site.units.size()])
	var near := await _until(func() -> bool: return sim.seat.pos.distance_to(sim.op.stage().pos) < 4200.0, 90.0)
	await _tap(0, hud._tabs[2])
	await process_frame
	await process_frame
	_check(rig.shot == CameraRig.Shot.COCKPIT and rig._dive > 0.0, "導引彈先低頭看螢幕，再進熱影像")
	await _until(func() -> bool: return false, 1.2)
	if sim.crew.spot == null and not sim.op.targets().is_empty():
		rig.look_to(sim.op.targets()[0].pos - sim.seat.pos)
		await _until(func() -> bool: return sim.crew.spot != null, 3.0)
	_check(near and sim.crew.spot != null, "選導引彈會自動看向目標")
	await _shot("c_laser")
	var mark: Ground = sim.crew.spot
	await _tap(1, hud._fire)
	_check(sim.guiding() != null, "導引彈離架")
	await _until(func() -> bool: return false, 1.0)
	await _shot("c_guide")
	var g := sim.guiding()
	await _until(func() -> bool: return sim.guiding() == null, 12.0)
	_check(g != null and sim._laser(g) > 0.5, "準星黏在目標上，飛機動也不會跑掉（照射 %d%%）" % (100.0 * sim._laser(g) if g else 0.0))
	# 燕子的手勢
	sim.crew.gesture = {}
	sim.crew._start("flare", null, 4.0)
	await process_frame
	await process_frame
	await _shot("c_gest")
	var trust := sim.sync
	await _tap(0, hud._flare)
	await process_frame
	await process_frame
	_check(sim.sync > trust, "照燕子的手勢做，默契增加")
	sim.sync = 100.0
	await process_frame
	await _tap(0, hud._rage.get_center())
	_check(sim.rage_t > 0.0, "燕子，交給你了")
	await _shot("c_rage")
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
