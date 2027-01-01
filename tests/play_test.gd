extends SceneTree
## 從頭玩：用真正的主程式連打好幾場，戰役與戰鬥之間的每個環節都走一遍。
## godot --headless -s tests/play_test.gd -- <種子> <場數>

var main: Node3D
var bad := 0


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var game_seed := int(a[0]) if a.size() > 0 else 1
	var games := int(a[1]) if a.size() > 1 else 5
	main = load("res://main.tscn").instantiate()
	main.copilot = false
	main.battle_seed = 7
	root.add_child(main)
	await process_frame
	main.set_process(false)
	var c := Campaign.start(game_seed % 6, game_seed)
	c.funds = 5000
	c.hire(0)
	c.hire(1)
	main._show_map(c)
	var kinds := {}
	for g in games:
		c = main.campaign
		if not c.alive():
			break
		var guard := 0
		while guard < 400 and c.alerts.is_empty() and not _spot(c, g) >= 0:
			c.tick(1.0)
			guard += 1
		var what := "attack"
		if not c.alerts.is_empty():
			c.threat = c.alerts[0]
			for q: int in [0, 1, 3]:           # 測流程，不測移防
				c.bases[q] = c.threat.to
				c.rested[q] = 0.0
				c.going[q] = {}
			for i: int in c.provinces(c.nation):      # 另一條戰線同時告急，戰鬥中會來求援
				if i != c.threat.to and c.alerts.size() == 1 and g >= 2:
					c.alerts.append({"from": c.threat.from, "to": i, "squads": 1, "until": c.clock + 20.0, "asked": c.clock})
			what = "evac" if g % 2 == 1 and c.provinces(c.nation).size() > 1 else "defend"
			(main.map.evac_requested if what == "evac" else main.map.defend_requested).emit()
		else:
			main.map.attack_requested.emit(_spot(c, g))
		var place: int = main.mission.place
		var before: float = c.clock
		var owner_was: int = c.owner[place]
		var line: float = c.siege[place]
		if main.roles.all(func(o: int) -> bool: return o == Squad.Order.NONE):
			main.roles[BattleSim.ACE_SQUAD] = Squad.Order.AUTO
		main._brief()
		var steps := 0
		while main.sim.result == BattleSim.Result.ONGOING and steps < 45000:
			steps += 1
			main.sim.step(1.0 / 60.0)
			for e in main.sim.drain():
				main.radio.handle(e)
				main.view.handle(e)
				main.hud.handle(e)
			if not main.sim.front_call.is_empty() and main.sim.squads[0].team == 0:
				main.sim.divert(main.sim.squads[0])
			if main.sim.done:
				main.sim.go_home()
		var won: bool = main.sim.result == BattleSim.Result.WIN
		main._show_result()
		for b: Button in main.find_children("*", "Button", true, false):
			if b.text == "回到世界地圖":
				b.pressed.emit()
				break
		await process_frame
		var ok: bool = main.sim.result != BattleSim.Result.ONGOING and c.clock > before
		if what == "evac":
			ok = ok and c.owner[place] != c.nation
		elif what == "attack" and won:
			ok = ok and (c.owner[place] == c.nation or c.siege[place] > line)
		if main.sim.diverted:
			ok = ok and c.alerts.all(func(x: Dictionary) -> bool: return x.to != main.mission.other_front.to)
		kinds[what] = kinds.get(what, 0) + 1
		bad += int(not ok)
		print("%s 第 %d 天 %s %s %s　%d 秒　天氣 %s%s　王牌 %d　增援 %d　分兵 %s　領土 %d" % ["PASS" if ok else "FAIL", c.day(), {"attack": "進攻", "defend": "攔截", "evac": "掩護撤退"}[what],
			Campaign.info(place).name, "贏" if won else "輸", main.sim.time, main.mission.weather, " 夜" if main.mission.night else "", main.mission.boss, main.mission.waves.size(), main.sim.diverted, c.provinces(c.nation).size()])
		var same := Campaign.load_save()
		if same == null or same.owner != c.owner:
			bad += 1
			print("FAIL 存檔讀不回來")
	print("走過的任務 ", kinds)
	Campaign.erase()
	quit(1 if bad else 0)


func _spot(c: Campaign, g: int) -> int:
	if g % 3 != 0:                    # 有時專等警報
		return -1 if c.clock < 24.0 * 20 else _any(c)
	return _any(c)


func _any(c: Campaign) -> int:
	for i in c.owner.size():
		if c.can_attack(i) and c.ready(BattleSim.ACE_SQUAD, i):
			return i
	return -1
