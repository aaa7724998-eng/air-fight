extends SceneTree
## 用真實輸入事件操作遊戲並截圖： godot -s tests/capture.gd -- <輸出資料夾> <種子> <情境>
## 情境： orders = 下三種指令；full = 快轉打完整場到結算再重來；
##       cams = 每種鏡位與座艙轉頭；crowd = 每方三個小隊，檢查介面擠不擠

var main: Node3D
var out := ""

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	out = a[0]
	seed(int(a[1]))
	main = load("res://main.tscn").instantiate()
	main.battle_seed = int(a[1])
	main.flights = 3 if a[2] == "crowd" else 2
	root.add_child(main)
	_run(a[2])


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _tap(p: Vector2) -> void:
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = root.get_final_transform() * p
		e.global_position = e.position
		Input.parse_input_event(e)
		await process_frame


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## 不畫圖，直接推進模擬
func _skip(secs: float) -> void:
	for i in int(secs * 60):
		if main.sim.result != BattleSim.Result.ONGOING:
			return
		main.sim.step(1.0 / 60.0)
		for e in main.sim.drain():
			main.radio.handle(e)
			if e.type != "flare":
				main.view.handle(e)
				main.hud.handle(e)
		if i % 4 == 0:
			main.radio.update(4.0 / 60.0)
			main.view.render(4.0 / 60.0, 4.0 / 60.0, 1.0)


func _find(node: Node, text: String) -> Button:
	for c in node.find_children("*", "Button", true, false):
		if c.text == text and not c.is_queued_for_deletion():
			return c
	return null


func _press(text: String) -> void:
	var b := _find(root, text)
	assert(b != null, "找不到按鈕 " + text)
	await _tap(b.get_global_rect().get_center())


func _check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)


func _run(scenario: String) -> void:
	await _frames(4)
	if scenario == "orders":
		await _shot("1_briefing")
	await _press("出擊")
	await _frames(3)
	_check(main.hud.visible, "出擊後顯示介面")
	if scenario == "orders":
		_skip(1.5)
		await _frames(4)
		await _shot("2_start")
		_skip(9.0)
		await _frames(3)
		var hud: Hud = main.hud
		var sim: BattleSim = main.sim
		await _tap(hud._rows[sim.squads[1]].position + Vector2(20, 10))
		_check(hud.sel == sim.squads[1] and main.view.rig.follow == null, "點隊名選小隊，不鎖鏡頭")
		await _tap(hud._btns[0].get_center())
		_check(hud.pending == 0, "點攻擊進入選目標")
		await _frames(8)
		_check(main._scale < 0.5, "選目標時慢動作")
		await _shot("3_attack_pick")
		await _tap(hud._cells[sim.squads[2].members[2]].get_center())
		await _frames(3)
		_check(sim.squads[1].order == Squad.Order.ATTACK and sim.squads[1].other == sim.squads[2], "整隊攻擊敵隊")
		_check(sim.squads[0].order == Squad.Order.NONE, "另一隊不受影響")
		sim.cp = 3.0
		await _tap(hud._rows[sim.squads[0]].position + Vector2(20, 10))
		await _tap(hud._btns[1].get_center())
		_check(sim.squads[0].order == Squad.Order.SUPPORT and sim.squads[0].other == sim.squads[1], "只有一個友隊時支援直接下達")
		for i in 3:
			_skip(4.0)
			await _frames(3)
			await _shot("4_fight_%d" % i)
		var pal: Fighter = hud.sel.active()[0]
		await _tap(hud._cells[pal].get_center())
		await _frames(2)
		_check(main.view.rig.follow == pal, "點選中小隊的隊員會跟拍")
		main.sim.cp = 3.0
		var leaving := hud.sel
		await _tap(hud._btns[2].get_center())
		_check(leaving.order != Squad.Order.WITHDRAW, "脫離要再確認一次")
		await _tap(hud._btns[2].get_center())
		await _frames(2)
		_check(leaving.fighting().is_empty() and hud.sel != leaving, "整隊脫離，並自動改選下一隊")
		await _frames(3)
		await _shot("5_retreat")
		await _tap(main.hud._pause.get_center())
		await _frames(3)
		_check(main._paused, "暫停")
		await _shot("6_pause")
		var t: float = main.sim.time
		await _frames(5)
		_check(is_equal_approx(t, main.sim.time), "暫停時模擬停止")
		await _press("繼續")
		await _frames(3)
		_check(main.sim.time > t, "繼續後恢復")
	elif scenario == "cams":
		_skip(2.0)
		var rig: CameraRig = main.view.rig
		var seen := {}
		for i in 260:              # 導播自己選鏡位，每種各拍一張
			_skip(0.5)
			if not seen.has(rig.shot) and rig._shot_t > 0.8:
				seen[rig.shot] = true
				await _frames(2)
				await _shot("cam_" + CameraRig.Shot.keys()[rig.shot].to_lower())
			if seen.size() >= 6 or main.sim.result != BattleSim.Result.ONGOING:
				break
		print("導播用過的鏡位 ", seen.keys().map(func(k: int) -> String: return CameraRig.Shot.keys()[k]))
		_check(seen.size() >= 4, "導播會換鏡位")
		main._restart()
		main.view.rig.set_mode(CameraRig.Mode.CHASE)
		var got := {}
		for i in 900:              # 用機砲追尾、跟拍飛彈、側拍各拍一張
			_skip(0.1)
			rig = main.view.rig
			if main.sim.result != BattleSim.Result.ONGOING or got.size() == 3:
				break
			if not got.has("guns") and rig.subject.firing and rig.subject.burst_t > 0.25 and rig.subject.target.pos.distance_to(rig.subject.pos) < 800.0:
				got["guns"] = true
				for k in 3:
					await _frames(1)
					await _shot("guns_%d" % k)
				rig.set_mode(CameraRig.Mode.DIRECTOR)
			if got.has("guns") and not got.has("missile") and rig.shot != CameraRig.Shot.MISSILE:
				for m: Missile in main.sim.missiles:
					if m.owner.team == 0 and m.target and m.life > 7.0:
						rig._missile = m
						rig._begin(CameraRig.Shot.MISSILE)
						break
			for s: Array in [["missile", CameraRig.Shot.MISSILE], ["side", CameraRig.Shot.SIDE]]:
				if not got.has(s[0]) and rig.shot == s[1] and rig._shot_t > 0.9:
					got[s[0]] = true
					await _frames(1)
					await _shot(s[0])
		_check(got.has("guns"), "拍到機砲射擊")
		main._restart()
		await _frames(3)
		await _tap(main.hud._mode.get_center())
		await _tap(main.hud._mode.get_center())
		await _frames(2)
		_check(main.view.rig.in_cockpit(), "切到座艙視角")
		rig = main.view.rig
		var gaze := {}
		var widest := 0.0
		for i in 200:
			_skip(0.4)
			if main.sim.result != BattleSim.Result.ONGOING:
				break
			if not rig.in_cockpit():
				continue
			widest = maxf(widest, rig.head.angle_to(Quaternion.IDENTITY))
			if not gaze.has(rig._gaze) and rig._gaze_t < 0.9 and (rig._gaze == 0 or rig.head.get_angle() > 0.4):
				gaze[rig._gaze] = true
				await _frames(2)
				await _shot("head_%d" % rig._gaze)
		_check(gaze.size() >= 3, "座艙會看前方、目標、後方")
		_check(widest > 1.6, "頭會轉到側後方 (%.0f 度)" % rad_to_deg(widest))
	elif scenario == "crowd":
		_skip(12.0)
		await _frames(3)
		await _shot("crowd")
		await _tap(main.hud._btns[0].get_center())
		await _frames(8)
		await _shot("crowd_map")
		var foe: Fighter = main.sim.team_flying(1)[5]
		await _tap(main.hud._map_point(foe.pos))
		await _frames(2)
		_check(main.sim.squads[0].order == Squad.Order.ATTACK, "在戰術地圖上點敵隊攻擊")
	else:
		var shot := false
		while main.sim.result == BattleSim.Result.ONGOING:
			_skip(0.4)
			await _frames(1)
			if not shot and main.view.rig.shot == CameraRig.Shot.WRECK:
				shot = true
				await _frames(2)
				await _shot("7_down")
		await _frames(2)
		await _shot("8_last")
		main._end_t = 20.0
		await _frames(4)
		_check(_find(root, "再次出擊") != null, "結算畫面")
		await _shot("9_result")
		await _press("再次出擊")
		await _frames(5)
		_check(main.hud.visible and main.sim.time < 2.0 and main.sim.result == 0, "重新開始")
	quit()
