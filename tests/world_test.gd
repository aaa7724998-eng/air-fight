extends SceneTree
## 戰役規則測試：機器人玩家照預估成功率打，不跑實際空戰。看會不會太快結束、各國消長、存檔往返。
## godot --headless -s tests/world_test.gd -- [每國場數]

func _init() -> void:
	var n := int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 20
	var bad := 0
	for nation in Campaign.NATIONS.size():
		var win := 0
		var dead := 0
		var turns := 0
		var at10 := 0
		var threats := 0
		var skipped := 0
		var fights := 0
		var dominant := 0
		for s in n:
			var c := Campaign.start(nation, s)
			while c.alive() and c.provinces(nation).size() < Campaign.HEGEMONY and c.turn < 400:
				var best := -1
				var best_p := 0.55
				var roles := []
				for i in c.owner.size():
					if c.can_attack(i):
						# 機器人先讓精英移防到旁邊，預備隊也往那裡放
						var beside: int = Campaign.info(i).near.filter(c.mine)[0]
						if best < 0:
							for q in Campaign.SQUADS:
								c.rebase(q, beside)
							while c.reinforce(2, beside) or c.reinforce(0, beside):
								pass
						roles = _roles(c, i, false)
						if roles.count(0) == 4:
							continue
						var m := c.attack_mission(i)
						m.gears = c.gears()
						var p := m.predict(roles)
						if p > best_p:
							best_p = p
							best = i
				for q in 3:
					c.hire(q)
					if c.funds > 250 and c.can_upgrade(q):
						c.upgrade(q)
				if best < 0:
					c.rest()
					skipped += 1
				else:
					var m := c.attack_mission(best)
					m.gears = c.gears()
					roles = _roles(c, best, false)
					fights += 1
					var won := c.rng.randf() < m.predict(roles)
					c.finish_attack(best, won, 4, _losses(m.predict_loss(roles), roles))
				c.end_turn()
				if not c.threat.is_empty():
					threats += 1
					var m := c.defend_mission()
					m.gears = c.gears()
					var r := _roles(c, c.threat.to, true)
					if r.count(0) == 4:
						c.defend_by_ground()
					else:
						c.finish_defence(c.rng.randf() < m.predict(r), _losses(m.predict_loss(r), r))
				if c.turn == 40:
					at10 += c.provinces(nation).size()
				for i in c.owner.size():
					bad += int(c.garrison[i] < 1 or c.garrison[i] > 4)
			turns += c.turn
			win += int(c.provinces(nation).size() >= Campaign.HEGEMONY)
			dead += int(not c.alive())
			for k in Campaign.NATIONS.size():
				if k != nation:
					dominant = maxi(dominant, c.provinces(k).size())
			if s == 0:
				c.save()
				var d := Campaign.load_save()
				bad += int(d == null or d.owner != c.owner or d.funds != c.funds or d.rng.state != c.rng.state or d.threat != c.threat or d.wins != c.wins or d.forces != c.forces or d.bases != c.bases or d.reserve != c.reserve or d.siege != c.siege or d.siege_by != c.siege_by or d.hired != c.hired)
				Campaign.erase()
		print("%s 稱霸 %d%% 亡國 %d%% 平均 %d 週，第 40 週 %.1f 省，每場戰役 %.0f 戰、整備 %.0f 週、被攻 %.0f 次，最大敵國 %d 省" % [Campaign.NATIONS[nation].short,
			100 * win / n, 100 * dead / n, turns / n, at10 / float(n), fights / float(n), skipped / float(n), threats / float(n), dominant])
	print("PASS 規則" if bad == 0 else "FAIL 規則 %d" % bad)
	quit(1 if bad else 0)


func _roles(c: Campaign, at: int, defend: bool) -> Array:
	var want: Array = [1, 1, 1] if defend else [1, 3, 2]
	var ready := range(Campaign.SQUADS).filter(func(i: int) -> bool: return c.ready(i, at))
	var out := [0, 0, 0, 0]
	if defend:
		for i: int in ready:
			out[i] = 1
	else:
		if BattleSim.ACE_SQUAD in ready:
			out[BattleSim.ACE_SQUAD] = 2
		for i: int in ready:
			if i != BattleSim.ACE_SQUAD:
				out[i] = want[i]
	return out


func _losses(total: float, roles: Array) -> Array:
	var going := range(3).filter(func(i: int) -> bool: return roles[i] != 0)
	var out := [0, 0, 0, 0]
	if going.is_empty():
		return out
	for k in roundi(total):
		out[going[k % going.size()]] = mini(4, out[going[k % going.size()]] + 1)
	return out
