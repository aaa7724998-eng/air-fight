class_name Diplomacy
extends RefCounted
## 各國之間的交情與盟約。relation -100~100；stance：-1 交戰、0 中立、1 同盟。

const ACTS := {"gift": "送援助", "truce": "提議停火", "pact": "提議結盟", "joint": "請求共同進攻", "war": "宣戰"}
const GIFT := 150


static func setup(c: Campaign) -> void:
	var n := Campaign.NATIONS.size()
	c.relation = []
	c.stance = []
	c.truce_until = []
	for a in n:
		c.relation.append([])
		c.stance.append([])
		c.truce_until.append([])
		for b in n:
			c.relation[a].append(0.0)
			c.stance[a].append(0)
			c.truce_until[a].append(0.0)
	for a in n:
		for b in range(a + 1, n):
			var close := borders(c, a, b)
			_set_rel(c, a, b, c.rng.randf_range(-45.0, 5.0) if close else c.rng.randf_range(-15.0, 30.0))
	# 開戰：玩家和交情最差的鄰國已經打起來，世界另一頭也有一場
	var foe := -1
	for b in n:
		if b != c.nation and borders(c, c.nation, b) and (foe < 0 or c.relation[c.nation][b] < c.relation[c.nation][foe]):
			foe = b
	if foe >= 0:
		war(c, foe, c.nation, true)
	var others := range(n).filter(func(x: int) -> bool: return x != c.nation and x != foe)
	for a: int in others:
		for b: int in others:
			if a < b and borders(c, a, b) and not at_war_any(c, a) and not at_war_any(c, b):
				war(c, a, b, true)


static func borders(c: Campaign, a: int, b: int) -> bool:
	return c.provinces(a).any(func(i: int) -> bool: return Campaign.info(i).near.any(func(j: int) -> bool: return c.owner[j] == b))


static func at_war_any(c: Campaign, a: int) -> bool:
	return c.stance[a].has(-1)


static func _set_rel(c: Campaign, a: int, b: int, v: float) -> void:
	v = clampf(v, -100.0, 100.0)
	c.relation[a][b] = v
	c.relation[b][a] = v


static func shift(c: Campaign, a: int, b: int, d: float) -> void:
	if a != b:
		_set_rel(c, a, b, c.relation[a][b] + d)


static func _set_stance(c: Campaign, a: int, b: int, v: int) -> void:
	c.stance[a][b] = v
	c.stance[b][a] = v


static func war(c: Campaign, a: int, b: int, quiet := false) -> void:
	if a == b or c.stance[a][b] == -1:
		return
	var betrayed: bool = c.stance[a][b] == 1
	_set_stance(c, a, b, -1)
	_set_rel(c, a, b, minf(c.relation[a][b], -45.0))
	NewsDesk.post(c, "dip", "break" if betrayed else "declare", a, b, "", true)
	if betrayed:                      # 背信的國家，誰都不敢信
		for x in Campaign.NATIONS.size():
			shift(c, a, x, -18.0)
	if quiet:
		return
	for x in Campaign.NATIONS.size():     # 被打的那方，盟友可能參戰
		if x not in [a, b, c.nation] and c.stance[x][b] == 1 and c.stance[x][a] != -1 and c.rng.randf() < 0.75:
			_set_stance(c, x, a, -1)
			_set_rel(c, x, a, minf(c.relation[x][a], -40.0))
			NewsDesk.post(c, "dip", "join", x, a, "", true)
		elif x == c.nation and c.stance[x][b] == 1 and c.stance[x][a] != -1:
			offer(c, b, "aid", a)


static func truce(c: Campaign, a: int, b: int) -> void:
	_set_stance(c, a, b, 0)
	_set_rel(c, a, b, maxf(c.relation[a][b], -20.0))
	c.truce_until[a][b] = c.clock + 24.0 * 9.0
	c.truce_until[b][a] = c.truce_until[a][b]
	c.weary[a] *= 0.4
	c.weary[b] *= 0.4
	for i in c.owner.size():          # 停火：互相佔住的外圍陣地歸還
		if c.siege_by[i] >= 0 and [c.owner[i], c.siege_by[i]] in [[a, b], [b, a]]:
			c.siege[i] = 0.0
			c.siege_by[i] = -1
	c.alerts = c.alerts.filter(func(al: Dictionary) -> bool: return c.owner[al.from] not in [a, b] or c.owner[al.to] not in [a, b])
	NewsDesk.post(c, "dip", "truce", a, b, "", true)


static func pact(c: Campaign, a: int, b: int) -> void:
	_set_stance(c, a, b, 1)
	_set_rel(c, a, b, maxf(c.relation[a][b], 55.0))
	NewsDesk.post(c, "dip", "pact", a, b, "", true)


## 其他國家向玩家提議。kind：truce 停火、pact 結盟、aid 盟友求援（about = 對誰宣戰）、tribute 勒索
static func offer(c: Campaign, from: int, kind: String, about := -1) -> void:
	if c.offers.size() >= 3 or c.offers.any(func(o: Dictionary) -> bool: return o.from == from):
		return
	c.offers.append({"from": from, "kind": kind, "about": about, "until": c.clock + 40.0})


static func offer_text(o: Dictionary) -> String:
	var who: String = Campaign.NATIONS[o.from].short
	match o.kind:
		"truce": return "%s提議停火九天。" % who
		"pact": return "%s希望與我國結盟，互相防衛。" % who
		"aid": return "盟友%s遭%s攻擊，請求我國參戰。" % [who, Campaign.NATIONS[o.about].short]
		"tribute": return "%s索取 %d 資金，否則「後果自負」。" % [who, GIFT]
	return ""


static func answer(c: Campaign, o: Dictionary, yes: bool) -> void:
	c.offers.erase(o)
	var a: int = o.from
	if yes:
		match o.kind:
			"truce": truce(c, a, c.nation)
			"pact": pact(c, a, c.nation)
			"aid":
				war(c, c.nation, o.about)
				shift(c, c.nation, a, 25.0)
			"tribute":
				c.funds = maxi(0, c.funds - GIFT)
				shift(c, c.nation, a, 12.0)
	else:
		shift(c, c.nation, a, {"truce": -6.0, "pact": -10.0, "aid": -40.0, "tribute": -16.0}[o.kind])
		if o.kind == "aid":            # 見死不救，盟約作廢
			_set_stance(c, c.nation, a, 0)
			NewsDesk.post(c, "dip", "break", c.nation, a)
		elif o.kind == "tribute" and c.rng.randf() < 0.5 and c.clock > c.truce_until[a][c.nation]:
			war(c, a, c.nation)


## 玩家的外交行動，回傳對方的回覆
static func act(c: Campaign, n: int, what: String) -> String:
	var rel: float = c.relation[c.nation][n]
	var who: String = Campaign.NATIONS[n].short
	c.envoy_at = c.clock + 12.0        # 使節來回要時間
	match what:
		"gift":
			c.funds -= GIFT
			shift(c, c.nation, n, 18.0)
			return "%s收下援助，態度軟化。" % who
		"truce":
			if c.rng.randf() * 100.0 < _want_peace(c, n, c.nation):
				truce(c, c.nation, n)
				return "%s同意停火。" % who
			shift(c, c.nation, n, 2.0)
			return "%s拒絕停火：「你們先退兵。」" % who
		"pact":
			if rel >= 45.0 and c.rng.randf() < 0.45 + rel / 150.0:
				pact(c, c.nation, n)
				return "%s同意結盟。" % who
			return "%s婉拒：「我們的交情還不到那一步。」" % who
		"joint":
			if c.objective >= 0 and c.stance[n][c.owner[c.objective]] == -1:
				c.plans[n] = {"target": c.objective, "since": c.clock, "feint": false, "asked": true}
				return "%s答應向%s進軍。" % [who, Campaign.info(c.objective).name]
			return "%s：「我們和那個國家並沒有在打仗。」" % who
		"war":
			war(c, c.nation, n)
			return "使節已撤回。我國對%s宣戰。" % who
	return ""


static func can_act(c: Campaign, n: int, what: String) -> bool:
	if n == c.nation or c.provinces(n).is_empty() or c.clock < c.envoy_at:
		return false
	var s: int = c.stance[c.nation][n]
	match what:
		"gift": return s != -1 and c.funds >= GIFT
		"truce": return s == -1
		"pact": return s == 0
		"joint": return s == 1
		"war": return s != -1 and c.clock >= c.truce_until[c.nation][n]
	return false


## 想和談的程度 0~100：厭戰、耗損、多線作戰、佔下風
static func _want_peace(c: Campaign, a: int, b: int) -> float:
	var fronts: int = c.stance[a].count(-1)
	var losing := (c.strength(b) - c.strength(a)) * 0.6
	return clampf(c.weary[a] * 1.1 + c.strain[a] * 0.8 + (fronts - 1) * 18.0 + losing + c.relation[a][b] * 0.4, 0.0, 92.0)


## 每天：交情漂移、圍堵強權、宣戰、停火、結盟
static func daily(c: Campaign) -> void:
	c.offers = c.offers.filter(func(o: Dictionary) -> bool: return o.until > c.clock and not c.provinces(o.from).is_empty())
	var n := Campaign.NATIONS.size()
	var living := range(n).filter(func(x: int) -> bool: return not c.provinces(x).is_empty())
	var top: int = living[0]
	for x: int in living:
		if c.provinces(x).size() > c.provinces(top).size():
			top = x
	var big: bool = c.provinces(top).size() >= 11
	if big and c.rng.randf() < 0.06:
		NewsDesk.post(c, "dip", "coalition", top)
	for a: int in living:
		c.weary[a] = clampf(c.weary[a] + (1.3 if at_war_any(c, a) else -2.5), 0.0, 100.0)
		for b: int in living:
			if a >= b:
				continue
			var s: int = c.stance[a][b]
			var d := c.rng.randf_range(-1.2, 1.2)
			if s == -1:
				d -= 0.4
			elif borders(c, a, b):
				d -= 0.5
			if big and (a == top or b == top):
				d -= 1.3                # 誰太強，大家就防著誰
			elif big:
				d += 1.0
			for x: int in living:      # 敵人的敵人是朋友
				if x not in [a, b] and c.stance[a][x] == -1 and c.stance[b][x] == -1:
					d += 1.1
			shift(c, a, b, d)
			_daily_pair(c, a, b)


static func _daily_pair(c: Campaign, a: int, b: int) -> void:
	var s: int = c.stance[a][b]
	var rel: float = c.relation[a][b]
	var player := a == c.nation or b == c.nation
	var other := b if a == c.nation else a
	if s == -1:
		if player:
			if c.rng.randf() * 100.0 < _want_peace(c, other, c.nation) * 0.12:
				offer(c, other, "truce")
		elif c.rng.randf() * 100.0 < minf(_want_peace(c, a, b), _want_peace(c, b, a)) * 0.16:
			truce(c, a, b)
	elif s == 0:
		if rel > 55.0 and c.rng.randf() < 0.12:
			if player:
				offer(c, other, "pact")
			else:
				pact(c, a, b)
		elif rel < -38.0 and borders(c, a, b) and c.clock > c.truce_until[a][b]:
			for pair: Array in [[a, b], [b, a]]:      # 覺得打得贏、手上又不忙的那邊先動手
				var x: int = pair[0]
				var y: int = pair[1]
				if x == c.nation or c.stance[x].count(-1) >= 2:
					continue
				var edge := c.strength(x) / maxf(c.strength(y), 1.0)
				if c.rng.randf() < 0.05 * clampf(edge, 0.3, 2.0) * (0.6 + Campaign.NATIONS[x].bold):
					if y == c.nation and c.rng.randf() < 0.35:
						offer(c, x, "tribute")
					else:
						war(c, x, y)
					return
	elif rel < 15.0 and c.rng.randf() < 0.2:
		_set_stance(c, a, b, 0)
		NewsDesk.post(c, "dip", "break", a, b)


static func word(c: Campaign, a: int, b: int) -> String:
	if c.stance[a][b] == -1:
		return "交戰"
	if c.stance[a][b] == 1:
		return "同盟"
	var r: float = c.relation[a][b]
	return "友好" if r > 35.0 else ("中立" if r > -15.0 else ("交惡" if r > -45.0 else "敵視"))
