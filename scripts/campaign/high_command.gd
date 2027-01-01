class_name HighCommand
extends RefCounted
## 總部的 AI 指揮官。玩家是燕子的副駕，不再下令：招募、移防、外交、選戰場都由這裡決定，
## 需要 ACE 隊時就發出出擊命令（c.sortie），其他小隊自己能處理的戰鬥直接在背後打完。


## 每過一小時呼叫一次。有新的出擊命令時回傳 true
static func think(c: Campaign) -> bool:
	if not c.sortie.is_empty():
		if _valid(c):
			return false
		c.sortie = {}
	_manage(c)
	return _urgent(c) or _attack(c)


static func _valid(c: Campaign) -> bool:
	var o: Dictionary = c.sortie
	if o.kind == "attack":
		return c.can_attack(o.at)
	return c.mine(o.at) and c.alerts.any(func(a: Dictionary) -> bool: return a.to == o.at)


## 花錢與人事：先補齊小隊，再升級；外交提議照交情和戰況回覆
static func _manage(c: Campaign) -> void:
	if int(c.clock) % 6 != 0:
		return
	for q: int in [0, 4, 1, 5, 2]:
		if c.hire(q):
			_note(c, "總部招募%s隊，即日起編入戰鬥序列" % BattleSim.ALLY_FLIGHTS[q])
			break
	if c.funds > 1400:
		if c.hire_awacs():
			_note(c, "預警機「天眼」%s" % ("服役" if c.awacs == 1 else "完成升級"))
		for q: int in [BattleSim.ACE_SQUAD, 0, 4, 1]:
			if c.funds > 1800 and c.upgrade(q):
				break
		if c.funds > 3500 and c.build_airship():
			_note(c, "空中戰艦蒼穹號%s" % ("升空" if c.airship == 1 else "完成改裝"))
	var wars := range(Campaign.NATIONS.size()).filter(func(n: int) -> bool: return c.at_war(c.nation, n)).size()
	for o: Dictionary in c.offers.duplicate():
		var yes: bool = o.kind == "pact" or o.kind == "truce" and (wars > 1 or c.provinces(c.nation).size() < 6) or o.kind == "aid" and c.funds > 800
		_note(c, "總部%s：%s" % ["同意" if yes else "婉拒", Diplomacy.offer_text(o).trim_suffix("。")])
		Diplomacy.answer(c, o, yes)
	if int(c.clock) % 24 == 12 and c.clock >= c.envoy_at:
		_envoy(c, wars)
	for i: int in c.provinces(c.nation):
		if c.is_border(i) and c.reserve > 0:
			c.reinforce(0 if c.forces[0][i] <= c.forces[2][i] + 1.0 else 2, i)


## 敵人太多就求和，沒有敵人就挑一個最弱的鄰國開戰，關係好的找來結盟
static func _envoy(c: Campaign, wars: int) -> void:
	var near := {}
	for i: int in c.provinces(c.nation):
		for j: int in Campaign.info(i).near:
			if not c.mine(j):
				near[c.owner[j]] = true
	if wars == 0:
		var weak := -1
		for n: int in near:
			if c.stance[c.nation][n] == 0 and Diplomacy.can_act(c, n, "war") and (weak < 0 or c.strength(n) < c.strength(weak)):
				weak = n
		if weak >= 0:
			Diplomacy.act(c, weak, "war")
		return
	for n in Campaign.NATIONS.size():
		if n == c.nation or c.provinces(n).is_empty():
			continue
		if wars > 2 and c.at_war(c.nation, n) and Diplomacy.can_act(c, n, "truce"):
			Diplomacy.act(c, n, "truce")
			return
		if c.stance[c.nation][n] == 0 and c.relation[c.nation][n] > 35.0 and Diplomacy.can_act(c, n, "pact"):
			Diplomacy.act(c, n, "pact")
			return


## 處理告急的省份：ACE 隊趕得到就派你去，趕不到就交給別隊或守軍
static func _urgent(c: Campaign) -> bool:
	for a: Dictionary in c.alerts.duplicate():
		if c.ready(BattleSim.ACE_SQUAD, a.to):
			c.threat = a
			var m := c.defend_mission()
			m.gears = c.gears()
			var odds := m.predict(team(c, a.to, m))
			var evac: bool = odds < 0.3 and c.siege[a.to] > 1.2 and c.provinces(c.nation).size() > 2
			c.sortie = {"kind": "evac" if evac else "defend", "at": a.to, "until": a.until,
				"why": "守不住了，掩護部隊和居民撤出來" if evac else "%s正在進攻，其他人擋不住" % Campaign.NATIONS[c.owner[a.from]].short}
			return true
		var hurry: float = a.until - c.clock
		if hurry > 6.0:
			continue                   # 再等等，說不定 ACE 隊趕得上
		c.threat = a
		var able := range(Campaign.SQUADS).filter(func(q: int) -> bool: return q != BattleSim.ACE_SQUAD and c.ready(q, a.to)).slice(0, 3)
		if able.is_empty():
			if c.ground_odds(a) < 0.3 and c.siege[a.to] > 1.5 and c.provinces(c.nation).size() > 2:
				c.retreat(a.to, false)
			else:
				c.defend_by_ground()
		else:                          # 別的小隊自己去打，結果上日報
			var m := c.defend_mission()
			m.gears = c.gears()
			var roles := [0, 0, 0, 0, 0, 0]
			for q: int in able:
				roles[q] = Squad.Order.AUTO
			var lost := [0, 0, 0, 0, 0, 0]
			for k in roundi(m.predict_loss(roles)):
				lost[able[k % able.size()]] = mini(4, lost[able[k % able.size()]] + 1)
			c.finish_defence(c.rng.randf() < m.predict(roles), lost)
			for q: int in able:
				c.rested[q] = c.clock + Campaign.REST_HOURS[q]
			c.threat = {}
	return false


## 挑下一個進攻目標：接近攻破的、守備弱的、能拿首都的優先
static func _attack(c: Campaign) -> bool:
	var best := -1
	var best_s := -INF
	for i in c.owner.size():
		if not c.can_attack(i) or not c.ready(BattleSim.ACE_SQUAD, i):
			continue
		var m := c.attack_mission(i)
		m.gears = c.gears()
		var s: float = m.predict(team(c, i, m)) * 4.0 + c.siege[i] * 1.3 + Campaign.info(i).value * 0.25 + (1.5 if Campaign.info(i).capital else 0.0)
		if s > best_s:
			best_s = s
			best = i
	if best >= 0:
		var why := "只差一步就能拿下" if c.siege[best] >= c.depth(best) - 1.4 else ("拿下首都，這個國家就撐不住了" if Campaign.info(best).capital else ("趁守備薄弱打開缺口" if c.garrison[best] <= 2 else "不打下這裡，戰線就推不動"))
		c.objective = best
		c.sortie = {"kind": "attack", "at": best, "until": c.clock + 48.0, "why": why}
		return true
	if c.going[BattleSim.ACE_SQUAD].is_empty() and c.clock >= c.rested[BattleSim.ACE_SQUAD]:
		_move_up(c)
	return false


## ACE 隊打不到任何敵人時，往最近的前線移防，其他隊跟上
static func _move_up(c: Campaign) -> void:
	var front := c.provinces(c.nation).filter(func(i: int) -> bool: return Campaign.info(i).near.any(func(j: int) -> bool: return c.can_attack(j)))
	if front.is_empty():
		return
	var ace: int = c.bases[BattleSim.ACE_SQUAD]
	front.sort_custom(func(a: int, b: int) -> bool: return c.hops(ace, a) < c.hops(ace, b))
	for q in Campaign.SQUADS:
		if c.hired[q] and c.bases[q] != front[0] and c.going[q].is_empty():
			c.rebase(q, front[0])


## 這場派誰去： ACE 隊一定在，再帶上趕得到的小隊，三隊以上時留一隊護航
static func team(c: Campaign, at: int, m: Mission) -> Array:
	var out := [0, 0, 0, 0, 0, 0]
	out[BattleSim.ACE_SQUAD] = Squad.Order.AUTO
	var n := 1
	for q: int in [4, 0, 1, 5, 2] if m.has_targets() and not m.defend else [0, 1, 2, 5, 4]:
		if n < BattleSim.MAX_SORTIE and c.ready(q, at):
			out[q] = Squad.Order.AUTO
			n += 1
	if n >= 4 and not m.defend:
		for q: int in [2, 1, 0]:
			if out[q] == Squad.Order.AUTO:
				out[q] = Squad.Order.ESCORT
				break
	return out


static func _note(c: Campaign, text: String) -> void:
	NewsDesk.plain(c, "war", text)
