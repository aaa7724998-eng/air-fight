extends SceneTree
## 即時世界的推演：機器人指揮官照預估成功率打，不跑實際空戰。
## 看各國是不是自己打得起來、會撤退反攻、有外交變化，以及一場戰役多長。
## godot --headless -s tests/world_test.gd -- [每國場數] [idle：玩家完全不動，看世界自己怎麼演變]

var bad := 0


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var n := int(a[0]) if a.size() > 0 else 2
	var idle := a.size() > 1 and a[1] == "idle"
	for nation in Campaign.NATIONS.size():
		var sum := {"days": 0.0, "fights": 0, "defend": 0, "evac": 0, "ground": 0, "win": 0, "dead": 0, "flips": 0, "retreats": 0, "wars": 0, "truces": 0, "pacts": 0, "alerts2": 0, "at30": 0}
		for s in n:
			_play(nation, s, idle, sum)
		print("%s　稱霸 %d/%d 亡國 %d　%d 天（第 30 天 %.1f 省）　出擊 %d 攔截 %d 撤退 %d 交給守軍 %d　世界：易主 %d、主動撤退 %d、宣戰 %d、停火 %d、結盟 %d、同時多處告急 %d 次" % [Campaign.NATIONS[nation].short,
			sum.win, n, sum.dead, sum.days / n, sum.at30 / float(n), sum.fights / n, sum.defend / n, sum.evac / n, sum.ground / n, sum.flips / n, sum.retreats / n, sum.wars / n, sum.truces / n, sum.pacts / n, sum.alerts2 / n])
	print("PASS 世界推演規則" if bad == 0 else "FAIL 世界推演規則 %d" % bad)
	quit(1 if bad else 0)


func _play(nation: int, s: int, idle: bool, sum: Dictionary) -> void:
	var c := Campaign.start(nation, s)
	var before := c.owner.duplicate()
	var seen := 0
	var multi := false
	while c.alive() and c.provinces(nation).size() < Campaign.HEGEMONY and c.day() < 260:
		var acted := false
		if not idle:
			acted = _command(c, sum)
		if not acted:
			c.tick(3.0)
		for i in c.owner.size():
			if c.owner[i] != before[i]:
				sum.flips += 1
				before[i] = c.owner[i]
			for k in 3:
				bad += int(not is_finite(c.forces[k][i]) or c.forces[k][i] < 0.0)
			bad += int(c.siege[i] < 0.0 or c.siege[i] > c.depth(i) + 0.01)
		var raw := c.feed.slice(-12)
		for f: Dictionary in raw:
			if f.t <= c.clock - 0.001 and f.t > seen:
				for k: Array in [["retreat", "retreats"], ["declare", "wars"], ["truce", "truces"], ["pact", "pacts"]]:
					sum[k[1]] += int(f.raw in NewsDesk.LINES[k[0]])
		seen = c.clock
		if c.alerts.size() > 1 and not multi:
			sum.alerts2 += 1
		multi = c.alerts.size() > 1
		if c.day() == 30 and not c.has_meta("d30"):
			c.set_meta("d30", true)
			sum.at30 += c.provinces(nation).size()
	sum.days += c.day()
	sum.win += int(c.provinces(nation).size() >= Campaign.HEGEMONY)
	sum.dead += int(not c.alive())
	if s == 0:
		c.save()
		var d := Campaign.load_save()
		bad += int(d == null)
		if d:
			for k: String in ["owner", "siege_by", "orders", "stance", "hired", "bases", "plans", "bosses", "clock"]:
				if JSON.stringify(Campaign._ints(d.get(k))) != JSON.stringify(Campaign._ints(JSON.parse_string(JSON.stringify(c.get(k))))):
					bad += 1
					print("FAIL 存檔不一致 ", k)
			d.tick(48.0)              # 讀回來要能繼續走
		Campaign.erase()


## 機器人指揮官：先救火，再進攻，沒事就移防、招募、外交
func _command(c: Campaign, sum: Dictionary) -> bool:
	for q: int in [0, 1, 2, 4, 5]:
		c.hire(q)
		c.upgrade(q)
	c.hire_awacs()
	c.build_airship()
	for o: Dictionary in c.offers.duplicate():
		Diplomacy.answer(c, o, o.kind in ["truce", "pact"] and c.rng.randf() < 0.5 or o.kind == "aid" and c.rng.randf() < 0.5)
	for al: Dictionary in c.alerts.duplicate():
		c.threat = al
		var able := range(Campaign.SQUADS).filter(func(q: int) -> bool: return c.ready(q, al.to)).slice(0, 4)
		if able.is_empty():
			if al.until - c.clock > 3.0:
				continue
			if c.ground_odds(al) < 0.3 and c.siege[al.to] > 1.5 and c.retreat(al.to, false):
				sum.evac += 1
			else:
				sum.ground += 1
				c.defend_by_ground()
			return true
		var m := c.defend_mission()
		m.gears = c.gears()
		sum.defend += 1
		c.finish_defence(c.rng.randf() < m.predict(_roles(able, m)), _losses(m, able))
		c.after_sortie(able)
		return true
	var best := -1
	var best_n := 0
	for i in c.owner.size():
		if c.can_attack(i):
			var able := range(Campaign.SQUADS).filter(func(q: int) -> bool: return c.ready(q, i)).size() * 10 + c.progress(i, c.nation) * 4 - c.garrison[i]
			if able > best_n and able >= 6:
				best_n = able
				best = i
	if best >= 0:
		var able := range(Campaign.SQUADS).filter(func(q: int) -> bool: return c.ready(q, best)).slice(0, 4)
		var m := c.attack_mission(best)
		m.gears = c.gears()
		c.objective = best
		sum.fights += 1
		var won := c.rng.randf() < m.predict(_roles(able, m)) - 0.05
		c.finish_attack(best, won, 5, _losses(m, able))
		c.spoils(90, c.owner[best] if not c.mine(best) else -1, 5, 6)
		c.after_sortie(able)
		return true
	for i in c.owner.size():          # 打不到就往前線移
		if c.mine(i) and Campaign.info(i).near.any(func(j: int) -> bool: return c.can_attack(j)):
			for q in Campaign.SQUADS:
				if not range(c.owner.size()).any(func(j: int) -> bool: return c.can_attack(j) and c.hops(c.bases[q], j) <= c.range_of(q)):
					c.rebase(q, i)
			while c.reinforce(0, i) or c.reinforce(2, i):
				pass
			break
	return false


func _roles(able: Array, m: Mission) -> Array:
	var out := [0, 0, 0, 0, 0, 0]
	for q: int in able:
		out[q] = Squad.Order.AUTO
	return out


func _losses(m: Mission, able: Array) -> Array:
	var out := [0, 0, 0, 0, 0, 0]
	var going := able.filter(func(q: int) -> bool: return q != BattleSim.ACE_SQUAD)
	if going.is_empty():
		return out
	for k in roundi(m.predict_loss(_roles(able, m))):
		out[going[k % going.size()]] = mini(4, out[going[k % going.size()]] + 1)
	return out
