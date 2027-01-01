extends SceneTree
## 用真實輸入事件操作遊戲並截圖： godot -s tests/capture.gd -- <輸出資料夾> <種子> <情境>
## 情境： orders = 作戰計劃與戰鬥中改派任務；full = 快轉打完整場到結算；
##       cams = 每種鏡位與座艙轉頭；crowd = 三隊出擊對上強敵，檢查介面擠不擠

var main: Node3D
var out := ""

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	out = a[0]
	seed(int(a[1]))
	main = load("res://main.tscn").instantiate()
	main.copilot = false
	main.battle_seed = int(a[1])
	main.level = 2 if a[2] == "crowd" else (0 if a[2] == "full" else 1)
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


func _role(i: int, order: int) -> Vector2:
	for b in root.find_children("Role_%d_%d*" % [i, order], "Button", true, false):
		if not b.is_queued_for_deletion():
			return b.get_global_rect().get_center()
	return Vector2.ZERO


func _check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)


## 世界地圖：選國家、選目標、打贏後領土轉移、被攻擊時防衛
func _world() -> void:
	Campaign.erase()
	var map: MapScreen = main.map
	map.open(null)
	await _frames(2)
	_check(map.visible and map.campaign == null, "開場先選國家")
	var stale := FileAccess.open(Campaign.SAVE, FileAccess.WRITE)      # 0.11 留下的存檔
	stale.store_string(JSON.stringify({"version": 2, "owner": []}))
	stale.close()
	map.open(null)
	await _frames(2)
	_check(_find(root, "繼續上次的戰役") == null and _find(root, "以赫利昂開戰") != null, "舊版存檔不會卡住，可以直接開新戰役")
	Campaign.erase()
	map.open(null)
	await _frames(2)
	await _tap(map.spot(6))
	await _frames(2)
	_check(map.sel == 1, "點地圖選國家")
	await _shot("w_nations")
	await _press("以格拉姆開戰")
	await _frames(3)
	var c: Campaign = map.campaign
	_check(c != null and c.nation == 1 and Campaign.has_save(), "開始戰役並存檔")
	await _shot("w_map")
	var goal := -1
	for i in c.owner.size():
		if c.can_attack(i) and (goal < 0 or c.garrison[i] < c.garrison[goal]):
			goal = i
	await _tap(map.spot(goal))
	await _frames(2)
	_check(map.sel == goal, "點省份看情報")
	await _shot("w_target")
	await _press("擬定作戰")
	await _frames(2)
	_check(Campaign.info(goal).name in main.mission.base_name and _find(root, "執行計劃") != null, "進入這個省份的作戰計劃")
	await _shot("w_brief")
	await _press("返回地圖")
	await _frames(2)
	_check(map.visible and c.day() == 1, "可以反悔回地圖")
	# 時間會自己走；快轉時按鈕也按得到
	map.speed = 0
	var stop := c.clock
	await _frames(5)
	_check(c.clock == stop, "暫停時世界停止")
	await _press("極快")
	for i in 60:
		await process_frame
		if not c.alerts.is_empty() or c.clock > stop + 5.0:
			break
	_check(c.clock > stop, "世界時間自己往前走（%.1f 小時）" % (c.clock - stop))
	map.speed = 3
	var tab: Button = map.find_child("Tab_3", true, false)
	var mid := tab.get_global_rect().get_center()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = root.get_final_transform() * mid
	press.global_position = press.position
	Input.parse_input_event(press)
	await _frames(25)                # 按住一陣子才放開
	var free: InputEventMouseButton = press.duplicate()
	free.pressed = false
	Input.parse_input_event(free)
	await _frames(3)
	_check(map.page == 3, "快轉中按鈕不會失靈")
	map.speed = 0
	c.alerts.clear()
	map.page = 0
	c = map.campaign
	if not c.can_attack(goal):
		for i in c.owner.size():
			if c.can_attack(i):
				goal = i
	await _tap(map.spot(goal))
	await _press("擬定作戰")
	await _frames(1)
	var flew := c.clock
	await _press("執行計劃")
	await _frames(4)
	_check(main.sim.mission.place == goal and Terrain.ISLANDS != Terrain.DEFAULT, "戰場地形依省份變化")
	_skip(6.0)
	await _frames(3)
	await _shot("w_fight")
	for g: Ground in main.sim.grounds:
		if g.key:
			main.sim._hit_ground(g, 999.0, null)
	main.sim._finish()
	main.sim.go_home()
	_skip(20.0)
	main._end_t = 20.0
	await _frames(4)
	await _shot("w_result")
	await _press("回到世界地圖")
	map.speed = 0
	await _frames(4)
	_check(c.owner[goal] != 1 and c.siege[goal] >= 0.8 and c.clock > flew + 3.0 and not c.ready(BattleSim.ACE_SQUAD, goal), "打贏一場推進一個階段，作戰期間世界照常走，小隊要整備")
	_check(absf(Campaign.load_save().siege[goal] - c.siege[goal]) < 0.01, "存檔同步")
	var first := c.attack_mission(goal).kind
	for i in c.depth(goal):
		if c.owner[goal] == 1:
			break
		c.finish_attack(goal, true, 4, [0, 0, 0, 0])
	_check(c.owner[goal] == 1 and c.siege[goal] < 0.01 and first != Theater.kind(goal), "攻破所有階段後領土轉移，各階段戰場不同")
	await _shot("w_after")
	# 部署：增援、調動、移防
	c.alerts.clear()
	map.open(c)
	map.speed = 0
	c.reserve = maxi(c.reserve, 2)
	c.forces[0][goal] = 2.0
	map._rebuild()
	var home: int = c.bases[BattleSim.ACE_SQUAD]
	await _tap(map.spot(goal))
	await _frames(3)
	await _shot("w_deploy")
	var land := c.force(0, goal)
	await _tap(map.find_child("Add_0", true, false).get_global_rect().get_center())
	await _frames(3)
	_check(c.force(0, goal) == land + 1, "預備隊增援陸軍")
	await _tap(map.find_child("Base_3", true, false).get_global_rect().get_center())
	await _frames(3)
	_check(not c.going[3].is_empty() and c.going[3].to == goal and home != goal, "ACE 移防要飛一段時間")
	await _tap(map.find_child("Out_0", true, false).get_global_rect().get_center())
	await _frames(3)
	await _shot("w_shift")
	c.forces[0][home] = 3.0
	await _tap(map.spot(home))
	await _frames(3)
	_check(is_equal_approx(c.forces[0][home], 4.0), "把陸軍調到別省")
	c.going[3] = {}
	c.bases[3] = goal
	# 編隊與招募頁
	c.wins = 12
	c.funds = 20000
	for q: int in [0, 1, 2, 4, 5]:
		c.hire(q)
	c.build_airship()
	c.hire_awacs()
	c.alerts.clear()
	map.open(c)
	map.speed = 0
	await _frames(3)
	await _press("編隊")
	await _frames(3)
	await _shot("w_muster")
	_check(_find(root, "升級 %d" % Campaign.AIRSHIP_COST[1]) != null, "編隊與招募頁")
	await _tap(map.spot(home))
	await _frames(3)
	await _shot("w_deploy_all")
	var port: int = range(30).filter(func(x: int) -> bool: return Campaign.coastal(x) and not c.mine(x) and Campaign.info(x).near.any(c.mine))[0]
	c.stance[c.nation][c.owner[port]] = -1      # 固定跟這個沿海國家交戰
	c.stance[c.owner[port]][c.nation] = -1
	var dock: int = Campaign.info(port).near.filter(c.mine)[0]
	for q in 7:
		c.bases[q] = dock
		c.rested[q] = 0.0
	for i in c.owner.size():
		if c.can_attack(i) and c.ready(Campaign.AIRSHIP, i):
			main.campaign = c
			main.target = i
			main._plan(c.attack_mission(i))
			break
	await _frames(3)
	await _shot("w_brief_all")
	_check(main.mission.airship == 1, "空中戰艦隨隊出擊")
	var go := _find(root, "執行計劃").get_global_rect()
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(go), "全部小隊都在時，執行鈕仍在畫面內")
	main._new_battle()
	main._close_panel()
	main.view.rig.set_mode(CameraRig.Mode.DIRECTOR)
	_skip(20.0)
	await _frames(4)
	var ship: Ground = main.sim.airship()
	var eye := Camera3D.new()
	eye.far = 26000.0
	root.add_child(eye)
	eye.position = ship.pos + Vector3(420, 130, -520)
	eye.look_at(ship.pos)
	eye.make_current()
	main.set_process(false)
	await _frames(2)
	await _shot("w_airship")
	main.set_process(true)
	eye.queue_free()
	c.hired[Campaign.AIRSHIP] = 0
	main._show_map(c)
	# 造一個來犯的敵人
	for i in c.owner.size():
		if not c.mine(i) and Campaign.info(i).near.any(c.mine):
			c.stance[c.nation][c.owner[i]] = -1
			c.stance[c.owner[i]][c.nation] = -1
			c.alerts = [{"from": i, "to": Campaign.info(i).near.filter(c.mine)[0], "squads": 2, "until": c.clock + 20.0, "asked": c.clock}]
			for q in 6:
				c.bases[q] = c.alerts[0].to
				c.rested[q] = 0.0
			break
	map.open(c)
	await _frames(8)
	await _shot("w_threat")
	await _press("出擊攔截")
	await _frames(2)
	_check(main.mission.defend and _find(root, "執行計劃") != null, "點出擊攔截進入防衛計劃")
	await _shot("w_defend_brief")
	await _press("執行計劃")
	await _frames(3)
	_check(main.sim.mission.defend and main.sim.squads.filter(func(q: Squad) -> bool: return q.team == 1 and q.index < BattleSim.REGULAR and not q.hidden).size() >= 2 and main.sim.waves_ahead() >= 1, "防衛戰有兩隊以上精銳，分波到達")
	_skip(12.0)
	await _frames(3)
	await _shot("w_defend")
	main.view.rig.set_follow(main.sim.fighters[0])
	for i in 4:                     # ACE 隊纏鬥
		_skip(1.5)
		await _frames(20)
		await _shot("w_ace_%d" % i)
	_skip(260.0)
	_check(main.sim.result != BattleSim.Result.ONGOING, "防衛戰會結束")
	main._end_t = 20.0
	await _frames(4)
	var kept: bool = main.sim.result == BattleSim.Result.WIN
	var town: int = main.mission.place
	var line: float = c.siege[town]
	await _press("回到世界地圖")
	await _frames(3)
	_check(c.alerts.all(func(a: Dictionary) -> bool: return a.to != town) and (c.siege[town] <= line + 0.5 if kept else c.siege[town] > line), "防衛結果寫回地圖")
	for i: int in [14, 12]:              # 沙漠與寒帶戰場
		main._plan(c.attack_mission(i))
		main._new_battle()
		main._close_panel()
		main.view.rig.set_mode(CameraRig.Mode.CHASE)
		main.view.rig.set_follow(main.sim.squads[1].members[0] if main.sim.squads[1].team == 0 else main.sim.fighters[0])
		_skip(26.0)
		await _frames(3)
		await _shot("w_climate_%d" % Campaign.info(i).climate)
	main._show_map(c)
	# 稱霸與滅亡畫面
	for i in Campaign.HEGEMONY + 1:
		c.owner[i] = 1
	map.open(c)
	await _frames(6)
	_check(_find(root, "繼續征服") != null, "稱霸畫面")
	await _shot("w_win")
	Campaign.erase()


func _run(scenario: String) -> void:
	await _frames(4)
	if scenario == "world":
		await _world()
		quit()
		return
	main.map.quick_requested.emit()          # 其他情境走單場出擊
	await _frames(3)
	if scenario == "orders":
		await _shot("1_briefing")
		main.roles[BattleSim.ACE_SQUAD] = Squad.Order.NONE
		var before: float = main.mission.predict(main.roles)
		await _tap(_role(2, Squad.Order.ESCORT))
		await _frames(2)
		_check(main.roles[2] == Squad.Order.ESCORT and main.mission.predict(main.roles) > before, "加派小隊會提高預估成功率")
		await _tap(_role(0, Squad.Order.NONE))
		await _tap(_role(1, Squad.Order.NONE))
		await _tap(_role(2, Squad.Order.NONE))
		await _frames(2)
		_check(_find(root, "執行計劃").disabled, "沒人出擊時不能執行")
		var old: Mission = main.mission
		main.battle_seed += 1
		await _press("放棄，換下一個目標")
		await _frames(2)
		_check(main.mission != old and main.sim.time < 0.1, "可以放棄並換目標")
		await _tap(_role(0, Squad.Order.HOLD))
		await _frames(2)
		_check(main.roles[0] == Squad.Order.HOLD, "作戰計劃可選待命")
		main.roles[0] = Squad.Order.AIR
		main.roles[1] = Squad.Order.STRIKE
		await _shot("1_plan")
	elif scenario != "full":
		main.roles = [Squad.Order.AIR, Squad.Order.STRIKE, Squad.Order.ESCORT if scenario == "crowd" else Squad.Order.NONE, Squad.Order.NONE]
	await _press("執行計劃")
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
		_check(sim.squads[0].cmd == Squad.Cmd.ATTACK and sim.squads[1].agm() > 0 and sim.squads[1].members[0].missiles > 0, "兩種飛彈都帶，隊長自己判斷")
		await _tap(hud._rows[sim.squads[1]].position + Vector2(20, 10))
		_check(hud.sel == sim.squads[1] and main.view.rig.follow == null, "點隊名選小隊，不鎖鏡頭")
		var q: Squad = sim.squads[1]
		for f in q.members:            # 測介面，不測抗命
			f.obedience = 1.0
		await _tap(hud._btns[0].get_center())
		_check(q.cmd == Squad.Cmd.HOLD and q.order == Squad.Order.HOLD, "待命")
		hud._choose(sim.grounds[1])
		await _frames(2)
		await _shot("2_aim")
		await _tap(hud._btns[1].get_center())
		_check(q.cmd == Squad.Cmd.ATTACK and q.aim_ground == sim.grounds[1] and q.order == Squad.Order.STRIKE, "點地面目標再按攻擊，自動對地")
		hud._choose(sim.team_flying(1)[0])
		await _tap(hud._btns[1].get_center())
		_check(q.aim_squad == sim.team_flying(1)[0].squad and q.order == Squad.Order.AIR, "點敵機再按攻擊，自動對空")
		hud._choose(sim.squads[0].members[0])
		await _tap(hud._btns[2].get_center())
		_check(q.cmd == Squad.Cmd.COVER and q.guard_squad == sim.squads[0], "點友隊再按掩護")
		await _tap(hud._btns[1].get_center())
		var calls: int = sim.support
		await _tap(hud._aid[0].get_center())
		_check(sim.support == calls - 1 and sim.support_cd > 0.0, "呼叫轟炸支援")
		_skip(7.5)
		await _frames(12)
		await _shot("support")
		await _tap(hud._radar)
		await _frames(3)
		await _shot("3_map")
		hud.map_open = false
		var pal: Fighter = hud.sel.active()[0]
		await _tap(hud._rows[hud.sel].get_center())
		await _frames(2)
		pal = main.view.rig.follow
		_check(pal != null and pal.squad == hud.sel, "再點一次選中的小隊，鏡頭跟著隊員")
		for i in 60:
			_skip(0.5)
			if pal.goal and pal.pos.distance_to(pal.goal.pos) < 1900.0 and pal.egress_t <= 0.0 or not pal.flying():
				break
		for i in 3:
			await _frames(2)
			await _shot("4_strike_%d" % i)
			_skip(1.2)
		main.view.rig.set_follow(null)
		for g: Ground in sim.grounds:      # 固定在任務進行中測撤退；目標打完後那顆鈕會變成「返航」
			if g.key:
				g.hp = 100.0
		sim.done = false
		var leaving := hud.sel
		await _tap(hud._btns[3].get_center())
		_check(leaving.order != Squad.Order.WITHDRAW, "撤退要再確認一次")
		await _tap(hud._btns[3].get_center())
		await _frames(2)
		_check(leaving.fighting().is_empty() or leaving.leader().obedience < 1.0, "整隊撤退（隊長可能抗命）")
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
		_check(main.sim.time > t or main.sim.result != BattleSim.Result.ONGOING, "繼續後恢復")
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
		main._new_battle()
		main._close_panel()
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
					if m.team == 0 and m.target and m.life > 7.0:
						rig._missile = m
						rig._begin(CameraRig.Shot.MISSILE)
						break
			for s: Array in [["missile", CameraRig.Shot.MISSILE], ["side", CameraRig.Shot.SIDE]]:
				if not got.has(s[0]) and rig.shot == s[1] and rig._shot_t > 0.9:
					got[s[0]] = true
					await _frames(1)
					await _shot(s[0])
		_check(got.has("guns"), "拍到機砲射擊")
		main._new_battle()
		main._close_panel()
		rig = main.view.rig
		var stayed := 9.0
		for i in 900:              # 飛彈被甩掉後，跟拍鏡頭要立刻切走
			_skip(0.1)
			var live: Array = main.sim.missiles.filter(func(m: Missile) -> bool: return m.target != null and m.life > 6.5)
			if not live.is_empty():
				rig._missile = live[0]
				rig._begin(CameraRig.Shot.MISSILE)
				_skip(0.2)
				var held: bool = rig.shot == CameraRig.Shot.MISSILE
				live[0].target = null
				for k in 30:
					_skip(1.0 / 15.0)
					if rig.shot != CameraRig.Shot.MISSILE:
						stayed = (k + 1) / 15.0 if held else 9.0
						break
				break
		_check(stayed < 0.6, "飛彈落空後鏡頭切走 (%.1f 秒)" % stayed)
		for i in 240:              # 拍一張熱焰彈
			_skip(0.1)
			var pop: Array = main.sim.team_flying(0).filter(func(f: Fighter) -> bool: return f.flare_cd > 2.05)
			if not pop.is_empty():
				main.view.rig.set_mode(CameraRig.Mode.CHASE)
				main.view.rig.set_follow(pop[0])
				_skip(0.2)
				await _frames(2)
				await _shot("flare")
				break
		main._new_battle()
		main._close_panel()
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
			if gaze.size() >= 4:
				break
			if main.sim.result != BattleSim.Result.ONGOING:     # 一場不一定被咬住，換一場繼續看
				main.battle_seed += 1
				main._new_battle()
				main._close_panel()
				rig = main.view.rig
			if not rig.in_cockpit():
				continue
			widest = maxf(widest, rig.head.angle_to(Quaternion.IDENTITY))
			if not gaze.has(rig._gaze) and rig._gaze_t < 0.9 and (rig._gaze == 0 or rig.head.get_angle() > 0.4):
				gaze[rig._gaze] = true
				await _frames(2)
				await _shot("head_%d" % rig._gaze)
		print("導播 座艙看過 ", gaze.keys())
		_check(gaze.size() >= 3, "座艙會看前方、目標、後方")
		_check(widest > 1.6, "頭會轉到側後方 (%.0f 度)" % rad_to_deg(widest))
	elif scenario == "crowd":
		_skip(12.0)
		await _frames(3)
		await _shot("crowd")
		await _tap(main.hud._radar)
		await _frames(3)
		await _shot("crowd_map")
		var pal: Fighter = main.sim.squads[2].leader()
		await _tap(main.hud._map_point(pal.pos))
		_check(main.hud.aim is Squad and main.hud.aim.team == 0 and main.hud.aim != main.hud.sel, "在戰術地圖上點友機，設為掩護對象")
		var other: Squad = main.hud.aim
		await _tap(main.hud._map_point(pal.pos))
		_check(main.hud.sel == other, "再點一次改為指揮那一隊")
	else:
		var shot := false
		var late := false
		while main.sim.result == BattleSim.Result.ONGOING:
			_skip(0.4)
			await _frames(1)
			for f: Fighter in main.sim.squads[1].active():     # 跟著攻擊隊拍機場
				if f.goal and f.goal.key and f.pos.distance_to(f.goal.pos) < 1700.0 and f.egress_t <= 0.0:
					if not shot:
						main.view.rig.set_mode(CameraRig.Mode.CHASE)
						main.view.rig.set_follow(f)
						_skip(0.6)
						await _frames(2)
						await _shot("7_base")
						main.view.rig.set_follow(null)
						main.view.rig.set_mode(CameraRig.Mode.DIRECTOR)
					shot = true
			if shot and main.sim.base_left() <= 2 and not late:
				late = true
				var cam: Camera3D = main.view.cam
				cam.global_position = Terrain.BASE + Vector3(700, 380, 1000)
				cam.look_at(Terrain.BASE)
				main.view.set_process(false)
				await RenderingServer.frame_post_draw
				await _shot("7_burning")
		await _frames(2)
		await _shot("8_last")
		main._end_t = 20.0
		await _frames(4)
		_check(_find(root, "下一份敵情") != null, "結算畫面")
		await _shot("9_result")
		await _press("下一份敵情")
		await _frames(5)
		_check(_find(root, "執行計劃") != null and main.sim.result == 0, "回到作戰計劃")
	quit()
