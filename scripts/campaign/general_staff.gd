class_name GeneralStaff
extends RefCounted
## 各國參謀部與戰線推演。所有戰線每小時同時推進；每個國家每六小時重新下一次決心。
## 參謀會：集中兵力、佯攻、趁對手補給拉長時反攻、挑玩家精英趕不到的地方下手、
## 守不住就撤退換取時間、強敵太多就求和（見 Diplomacy）。

const HOUR_PUSH := 0.026        ## 兵力優勢每小時轉成多少推進
const BLEED := 0.0032           ## 交戰雙方每小時的損耗


# ---------------------------------------------------------------- 戰力

## i 省對 j 省發動攻擊時的力量
static func attack_power(c: Campaign, i: int, j: int) -> float:
	var n: int = c.owner[i]
	var p: float = c.forces[0][i] * (1.0 + 0.13 * c.forces[2][i])
	if Campaign.coastal(i) and Campaign.coastal(j):
		p += 0.55 * c.forces[1][i]
	if c.stretched[i] > c.clock:       # 剛佔領的地方補給跟不上
		p *= 0.5
	p *= 1.0 - 0.35 * c.weakness(n)
	return p * WEATHER_PUSH[c.weather(j)]


const WEATHER_PUSH := {"clear": 1.0, "cloud": 1.0, "rain": 0.8, "storm": 0.55, "fog": 0.75, "snow": 0.65}


static func defence_power(c: Campaign, j: int) -> float:
	var p := Campaign.info(j)
	var d: float = 0.5 + c.forces[0][j] * 1.25 + c.forces[2][j] * 0.55 + (0.5 * c.forces[1][j] if Campaign.coastal(j) else 0.0)
	if p.capital:
		d *= 1.45
	elif p.landmark != "" or Theater.style(j) in ["mountain", "valley", "mesa"]:
		d *= 1.2
	if c.stretched[j] > c.clock:
		d *= 0.7
	return d


## 目前正在打 j 的各國力量 {國家: 力量}
static func pressure(c: Campaign, j: int) -> Dictionary:
	var out := {}
	for i: int in Campaign.info(j).near:
		if c.orders[i] == j and c.at_war(c.owner[i], c.owner[j]):
			out[c.owner[i]] = out.get(c.owner[i], 0.0) + attack_power(c, i, j)
	return out


## 進攻方對防守方的力量比，沒有人在打就是 0
static func heat(c: Campaign, j: int) -> float:
	var best := 0.0
	for v: float in pressure(c, j).values():
		best = maxf(best, v)
	return best / defence_power(c, j)


# ---------------------------------------------------------------- 每小時的戰線

static func hour(c: Campaign) -> void:
	for j in c.owner.size():
		var press := pressure(c, j)
		if press.is_empty():
			c.siege[j] = maxf(0.0, c.siege[j] - 0.004)      # 沒人打，守方慢慢收復
			if c.siege[j] <= 0.0:
				c.siege_by[j] = -1
			continue
		var by: int = press.keys()[0]
		for n: int in press:
			if press[n] > press[by]:
				by = n
		var a: float = press[by]
		var d := defence_power(c, j)
		var ratio := a / d
		for i: int in Campaign.info(j).near:      # 雙方都在流血
			if c.orders[i] == j and c.owner[i] == by:
				c.forces[0][i] = maxf(0.0, c.forces[0][i] - BLEED * clampf(d / maxf(a, 0.1), 0.4, 2.2) * 1.5)
				c.forces[2][i] = maxf(0.0, c.forces[2][i] - BLEED * 0.5)
		c.forces[0][j] = maxf(0.0, c.forces[0][j] - BLEED * clampf(ratio, 0.3, 2.2) * 1.3)
		c.forces[2][j] = maxf(0.0, c.forces[2][j] - BLEED * 0.5)
		if c.siege_by[j] != by and c.siege[j] > 0.0:
			c.siege[j] = maxf(0.0, c.siege[j] - 0.02)
			if c.siege[j] <= 0.0:
				c.siege_by[j] = by
			continue
		c.siege_by[j] = by
		var before: float = c.siege[j]
		c.siege[j] = maxf(0.0, before + clampf((ratio - 0.85) * HOUR_PUSH, -0.005, 0.045))
		if c.owner[j] == c.nation:
			_alarm(c, j, by, before)
			c.siege[j] = minf(c.siege[j], c.depth(j) - 0.05)      # 我方省份不會默默失守，最後一定有一場仗
		elif c.siege[j] >= c.depth(j):
			c.take(j, by, false)


## 我方省份被攻破一段，或一開始遭到攻擊時，跳出緊急通報
static func _alarm(c: Campaign, j: int, by: int, before: float) -> void:
	if c.alerts.any(func(a: Dictionary) -> bool: return a.to == j) or c.clock < c.quiet_until[j]:
		return
	if int(before) == int(c.siege[j]) and before > 0.08 and c.siege[j] < c.depth(j) - 0.1:
		return
	if c.siege[j] < 0.06:
		return
	var from := -1
	for i: int in Campaign.info(j).near:
		if c.orders[i] == j and c.owner[i] == by and (from < 0 or c.forces[0][i] > c.forces[0][from]):
			from = i
	if from < 0:
		return
	var squads := clampi(roundi(1.0 + heat(c, j) * 0.9 + (0.5 if c.day() > 40 else 0.0)), 1, mini(4, c.garrison[from] + 1))
	c.alerts.append({"from": from, "to": j, "squads": squads, "until": c.clock + 20.0, "asked": c.clock})
	NewsDesk.post(c, "alert", "offensive", by, c.nation, Campaign.info(j).name, true)


## 突擊：不等戰線推進，直接派精銳打玩家的弱點。
## 專挑王牌趕不到、守備薄弱的省份；好幾國同時和玩家交戰時，會約好同一天動手
static func raids(c: Campaign) -> void:
	if c.day() < 4:
		return
	var foes := range(Campaign.NATIONS.size()).filter(func(n: int) -> bool: return c.at_war(n, c.nation) and not c.provinces(n).is_empty())
	var joint := false
	for n: int in foes:
		var urge: float = 0.2 + 0.25 * Campaign.NATIONS[n].bold + 0.15 * c._alarmed(n)
		if not joint and c.rng.randf() > urge * (1.0 - 0.6 * c.weakness(n)):
			continue
		if joint and c.rng.randf() > 0.6:
			continue
		var best := -1
		var from := -1
		var best_s := 0.0
		for i: int in c.provinces(n):
			for j: int in Campaign.info(i).near:
				if not c.mine(j) or c.clock < c.quiet_until[j] or c.alerts.any(func(a: Dictionary) -> bool: return a.to == j):
					continue
				var s: float = 4.0 + Campaign.info(j).value * 0.5 - defence_power(c, j) * 0.7 + c.garrison[i] * 0.4 + c.rng.randf() * 1.5
				if not range(Campaign.SQUADS).any(func(q: int) -> bool: return c.hired[q] == 1 and c.hops(c.bases[q], j) <= c.range_of(q)):
					s += 3.0            # 王牌顧不到的地方
				if s > best_s:
					best_s = s
					best = j
					from = i
		if best < 0:
			continue
		c.alerts.append({"from": from, "to": best, "squads": clampi(1 + c.rng.randi() % 2 + int(c.day() > 30), 1, 4), "until": c.clock + 22.0, "asked": c.clock})
		c.siege_by[best] = n
		c.siege[best] = maxf(c.siege[best], 0.1)
		c.orders[from] = best
		NewsDesk.post(c, "alert", "offensive", n, c.nation, Campaign.info(best).name, true)
		joint = foes.size() > 1


# ---------------------------------------------------------------- 參謀部

static func think(c: Campaign, n: int) -> void:
	var own := c.provinces(n)
	if own.is_empty():
		return
	var foes := range(Campaign.NATIONS.size()).filter(func(x: int) -> bool: return c.at_war(n, x))
	if foes.is_empty():
		for i: int in own:
			c.orders[i] = -1
		_spread(c, n, own)
		return
	if n != c.nation:
		_give_ground(c, n, own)
		own = c.provinces(n)
		if own.is_empty():
			return
	_choose_target(c, n, own, foes)
	_march(c, n, own)


## 守不住就撤：外圍陷落過半、兵力懸殊、後面還有路，便保存部隊讓出土地，讓對方補給線拉長
static func _give_ground(c: Campaign, n: int, own: Array) -> void:
	if own.size() <= 1:
		return
	for j: int in own:
		if Campaign.info(j).capital or c.siege_by[j] < 0 or c.siege[j] < c.depth(j) * 0.55:
			continue
		if heat(c, j) < 1.7 or c.rng.randf() > 0.4:
			continue
		var by: int = c.siege_by[j]
		if c.withdraw(j):
			NewsDesk.post(c, "front", "retreat", by, n, Campaign.info(j).name, true)
			c.take(j, by, false, true)
			return


## 選主攻方向。分數考慮價值、難易、是不是自己的故土、對方補給是否拉長、盟友是否也在打，
## 以及（對玩家）精英小隊趕不趕得到
static func _choose_target(c: Campaign, n: int, own: Array, foes: Array) -> void:
	var plan: Dictionary = c.plans[n]
	var stale: bool = plan.target < 0 or c.owner[plan.target] == n or c.owner[plan.target] not in foes or c.clock - plan.since > 24.0 * 6.0
	if not stale and not Campaign.info(plan.target).near.any(func(i: int) -> bool: return c.owner[i] == n):
		stale = true
	if n == c.nation and c.objective >= 0:       # 玩家指定的主攻方向
		if c.owner[c.objective] in foes and Campaign.info(c.objective).near.any(c.mine):
			c.plans[n] = {"target": c.objective, "since": c.clock, "feint": false, "asked": false}
			return
	if not stale:
		return
	var best := -1
	var best_s := -INF
	for j in c.owner.size():
		if c.owner[j] not in foes or not Campaign.info(j).near.any(func(i: int) -> bool: return c.owner[i] == n):
			continue
		var s := score(c, n, j)
		if s > best_s:
			best_s = s
			best = j
	if best < 0:
		c.plans[n] = {"target": -1, "since": c.clock, "feint": false, "asked": false}
		return
	var old: int = plan.target
	c.plans[n] = {"target": best, "since": c.clock, "feint": n != c.nation and c.rng.randf() < 0.3, "asked": false}
	if best != old and n != c.nation and c.owner[best] != c.nation and c.rng.randf() < 0.6:
		NewsDesk.post(c, "front", "counter" if c.stretched[best] > c.clock else "offensive", c.owner[best] if c.stretched[best] > c.clock else n, n if c.stretched[best] > c.clock else c.owner[best], Campaign.info(best).name)


static func score(c: Campaign, n: int, j: int) -> float:
	var p := Campaign.info(j)
	var reach := 0.0
	for i: int in p.near:
		if c.owner[i] == n:
			reach += c.forces[0][i] + 0.4 * c.forces[2][i]
	var s: float = p.value * 0.9 + reach * 0.8 - defence_power(c, j) * 1.1 + c.rng.randf() * 1.8
	if p.nation == n:
		s += 3.0                        # 收復故土
	if c.stretched[j] > c.clock:
		s += 2.6                        # 對方剛站穩，最好打
	if c.siege_by[j] == n:
		s += c.siege[j] * 1.2
	elif c.siege_by[j] >= 0 and c.stance[n][c.siege_by[j]] >= 0:
		s += 1.4                        # 有人先打了，一起上
	if p.capital:
		s += 1.5 if defence_power(c, j) < reach * 1.2 else -3.0
	if c.owner[j] == c.nation and n != c.nation:
		if not range(Campaign.SQUADS).any(func(q: int) -> bool: return c.ready(q, j)):
			s += 2.8                    # 玩家的王牌趕不到的地方
	return s


## 調兵：內陸往前線送，前線往主攻方向集中，並下達攻擊命令
static func _march(c: Campaign, n: int, own: Array) -> void:
	var plan: Dictionary = c.plans[n]
	var danger := {}
	for i: int in own:
		danger[i] = 0.0
		for j: int in Campaign.info(i).near:
			if c.at_war(n, c.owner[j]):
				danger[i] += c.forces[0][j] * (1.6 if c.orders[j] == i else 0.5)
	var stage := own.filter(func(i: int) -> bool: return plan.target >= 0 and plan.target in Campaign.info(i).near)
	for i: int in own:                # 每六小時每省最多動半個單位
		var want: float = 0.4 + danger[i] * 0.55 + (1.8 if i in stage else 0.0)
		for k in [0, 2, 1]:
			var spare: float = c.forces[k][i] - (want if k == 0 else want * 0.4)
			if spare < 0.5 or c.siege[i] > 0.5 and c.siege_by[i] >= 0:
				continue
			var to := -1
			var best := 0.0
			for j: int in Campaign.info(i).near:
				if c.owner[j] != n or k == 1 and not Campaign.coastal(j) or c.forces[k][j] >= Campaign.FORCE_MAX:
					continue
				var need: float = (0.4 + danger[j] * 0.55 + (1.8 if j in stage else 0.0)) - c.forces[k][j] + _toward(c, n, j, stage) * 0.5
				if need > best:
					best = need
					to = j
			if to >= 0:
				var amount := minf(0.5, spare)
				c.forces[k][i] -= amount
				c.forces[k][to] += amount
				c.trail(i, to, k, n)
	var reach := 0.0
	for i: int in stage:
		reach += attack_power(c, i, plan.target)
	var strong: bool = plan.target >= 0 and reach > defence_power(c, plan.target) * (0.92 - 0.3 * Campaign.NATIONS[n].bold)
	for i: int in own:
		c.orders[i] = -1
		if n == c.nation and c.posture[i] == 0:      # 玩家要求固守
			continue
		if i in stage and strong and danger[i] < c.forces[0][i] * 2.2:
			c.orders[i] = plan.target
	if plan.feint and not stage.is_empty():          # 佯攻：在別處也開打，掩蓋真正的方向
		for i: int in own:
			if c.orders[i] == -1 and c.forces[0][i] > 1.2:
				var fake: Array = Campaign.info(i).near.filter(func(j: int) -> bool: return j != plan.target and c.at_war(n, c.owner[j]))
				if not fake.is_empty():
					c.orders[i] = fake[0]
					break


## 離集結地越近越好，讓後方的兵一站一站往前送
static func _toward(c: Campaign, n: int, i: int, stage: Array) -> float:
	if stage.is_empty() or i in stage:
		return 1.0
	return 0.6 if Campaign.info(i).near.any(func(j: int) -> bool: return j in stage) else 0.0


static func _spread(c: Campaign, n: int, own: Array) -> void:
	for i: int in own:
		for j: int in Campaign.info(i).near:
			if c.owner[j] == n and c.forces[0][i] > c.forces[0][j] + 1.2:
				c.forces[0][i] -= 0.4
				c.forces[0][j] += 0.4
