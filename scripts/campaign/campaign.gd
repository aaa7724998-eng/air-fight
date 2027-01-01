class_name Campaign
extends RefCounted
## 世界戰役的狀態。時間以小時為單位一直往前走（tick），所有戰線同時進行：
## 戰線與敵國參謀在 GeneralStaff，外交在 Diplomacy，新聞在 NewsDesk。這裡放狀態、查詢和玩家能做的事。

const SAVE := "user://campaign.json"
## skill 飛行員水準、tier 機型（見 Mission.TIERS）、bold 好戰程度、funds 玩家選它時的起始資金
const NATIONS := [
	{"name": "赫利昂聯邦", "short": "赫利昂", "color": Color("4a90e0"), "skill": 0.52, "tier": 1, "bold": 0.3, "funds": 300, "hard": "容易",
		"desc": "西方工業大國，本土隔海，物產豐富。兩面臨海、戰線單純，適合第一次上手。"},
	{"name": "格拉姆公國", "short": "格拉姆", "color": Color("c3ccd8"), "skill": 0.64, "tier": 2, "bold": 0.45, "funds": 250, "hard": "普通",
		"desc": "北方山地小國，空軍世界第一，王牌部隊 SHADOW 令各國聞風喪膽。土地不多，夾在東西兩大國之間。"},
	{"name": "伏洛斯聯盟", "short": "伏洛斯", "color": Color("d24b40"), "skill": 0.47, "tier": 0, "bold": 0.5, "funds": 200, "hard": "困難",
		"desc": "東方大陸的龐然大物，領土最多、機體老舊。國境線很長，處處要守。"},
	{"name": "薩維亞王國", "short": "薩維亞", "color": Color("e6b43c"), "skill": 0.52, "tier": 1, "bold": 0.35, "funds": 250, "hard": "普通",
		"desc": "掌握內海的古老王國，位在世界正中央。四面都是鄰國，也四面都是機會。"},
	{"name": "艾斯塔共和國", "short": "艾斯塔", "color": Color("3fb98a"), "skill": 0.55, "tier": 1, "bold": 0.25, "funds": 350, "hard": "普通",
		"desc": "東南海上的貿易國，有錢、機體新。島嶼易守，但離大陸遠、起步慢。"},
	{"name": "拉岡群島同盟", "short": "拉岡", "color": Color("a86ad8"), "skill": 0.54, "tier": 0, "bold": 0.2, "funds": 200, "hard": "困難",
		"desc": "海盜與傭兵組成的群島，國小民窮。每一架飛機都很珍貴。"},
]
## 各國王牌，都比 SHADOW 22 弱；格拉姆的王牌就是 SHADOW。id 給 Fighter.boss 用，順序固定
const BOSSES := {
	0: {"id": 1, "nick": "日晷", "skill": 0.86, "hp": 260.0, "desc": "沉穩的遠距狙擊手"},
	2: {"id": 2, "nick": "鐵冬", "skill": 0.78, "hp": 460.0, "desc": "厚重裝甲，硬扛到底"},
	3: {"id": 3, "nick": "白后", "skill": 0.9, "hp": 240.0, "desc": "高貴優雅的決鬥者"},
	4: {"id": 4, "nick": "信風", "skill": 0.88, "hp": 200.0, "desc": "世界上最快的一架"},
	5: {"id": 5, "nick": "獨眼鯊", "skill": 0.84, "hp": 250.0, "desc": "狡詐的海盜頭子"},
}
const HEGEMONY := 24            ## 擁有這麼多省份就算稱霸
const PLANE_COST := 30          ## 補一架飛機
const ACE_PLANE := 120          ## ACE 的特製座機
const GEARS := [1.0, 1.08, 1.16, 1.25]
const GEAR_NAMES := ["標準型", "改良型", "強化型", "王牌型"]
const GEAR_COST := [500, 1300, 3000]
const SQUADS := 6               ## 五支可招募的小隊，加上 ACE 隊（BattleSim.ACE_SQUAD）
const AIRSHIP := 6              ## 空中戰艦也要駐紮和移防，編號接在小隊後面
const UNITS := 7
const AIRSHIP_COST := [2000, 3500, 6000]
const AIRSHIP_REPAIR := 24.0 * 5
const HIRE_COST := [350, 700, 1200, 1800, 2500]
const AWACS_COST := [600, 1500, 3200]      ## 預警機「天眼」：招募、升級
const DEPTH := 3                ## 攻破幾個階段才會易主
const CAPITAL_DEPTH := 6
const HOME_DEPTH := 3
const ACE_WINS := [0, 0, 0, 0]  ## 累積打贏這麼多場，ACE 隊的第幾人歸隊；全是 0 = 開局就到齊
enum Force { LAND, SEA, AIR }
const FORCE_NAMES := ["陸軍", "海軍", "空軍"]
const FORCE_MAX := 9.0
const SQUAD_RANGE := 2          ## 精英小隊的出擊航程（隔幾個省份）
const ACE_RANGE := 3
const NAVAL_RANGE := 4
const HOP_HOURS := 3.0          ## 移防每隔一省要幾小時
const REST_HOURS := [8.0, 8.0, 8.0, 4.0, 8.0, 8.0, 12.0]     ## 出擊後的整備時間
const SORTIE_HOURS := 5         ## 一次出擊世界過了幾小時
const SHADOW_HOME := 1          ## SHADOW 屬於格拉姆；玩家自己選格拉姆時，他們叛逃到伏洛斯
## 每隊四個連號：22~25、34~37……
const SHADOWS := [22, 34, 54, 101, 211, 305, 452]

var nation := 0
var clock := 6.0                ## 開戰後經過的小時
var funds := 0
var owner: Array[int] = []
var garrison: Array[int] = []   ## 各省的敵方精銳小隊數
var pool: Array[float] = []     ## 各國累積中的精銳增援
var forces: Array = [[], [], []]     ## [陸, 海, 空][省份]，小數代表部分兵力
var siege: Array[float] = []    ## 各省被攻破的程度，滿 depth 就易主
var siege_by: Array[int] = []   ## 正在推進的國家，-1 = 沒有
var orders: Array[int] = []     ## 各省部隊正在進攻哪一省，-1 = 防守
var posture: Array[int] = []    ## 玩家對各省的指示：0 固守、1 由參謀決定
var stretched: Array[float] = []     ## 補給線拉長到第幾小時為止
var quiet_until: Array[float] = []   ## 打完一仗後，這裡暫時不會再有新的攻勢警報
var plans: Array = []           ## 各國的主攻計畫 {"target", "since", "feint", "asked"}
var objective := -1             ## 玩家指定給陸海軍的主攻方向
var relation: Array = []        ## 交情 [國][國]
var stance: Array = []          ## -1 交戰、0 中立、1 同盟
var truce_until: Array = []
var weary: Array[float] = []    ## 厭戰程度
var strain: Array[float] = []   ## 各國的空軍耗損，越高補充越慢
var offers: Array = []          ## 其他國家的提議
var envoy_at := 0.0             ## 使節何時能再出發
var alerts: Array = []          ## 我方省份遭攻擊的緊急通報 {"from", "to", "squads", "until"}
var threat := {}                ## 正在處理的那一則通報
var feed: Array = []            ## 新聞
var trails: Array = []          ## 部隊調動軌跡，給地圖畫箭頭 {"a", "b", "k", "n", "t"}
var shadows: Array[int] = []    ## 還在服役的 SHADOW 編隊（起始編號）；國家滅亡才除名
var bosses: Array[int] = []     ## 各國王牌（以國家編號表示）；被擊落會跳傘養傷，國家滅亡才消失
var healing := {}               ## 養傷中的王牌：「b國家」或「s編號」-> 復出的時刻
var gear: Array[int] = [0, 0, 0, 0, 0, 0, 0]
var hired: Array[int] = [0, 0, 0, 1, 0, 0, 0]
var lost: Array[int] = [0, 0, 0, 0, 0, 0, 0]          ## 各小隊還沒補的飛機
var bases: Array[int] = [0, 0, 0, 0, 0, 0, 0]         ## 各精英小隊駐紮的省份
var going: Array = [{}, {}, {}, {}, {}, {}, {}]       ## 移防中 {"from", "to", "start", "eta"}
var rested: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]      ## 整備到第幾小時
var reserve := 3                ## 還沒部署的預備隊
var airship := 0                ## 空中戰艦等級
var airship_back := 0.0         ## 修好的時刻
var awacs := 0                  ## 預警機等級
var wins := 0
var sortie := {}                ## 總部給 ACE 隊的出擊命令 {"kind", "at", "until", "why"}
var seated := false             ## 副駕戰役：戰場有一連串據點，進場方向依地圖
var merit := 0                  ## 副駕的功勳，用來升級後座裝備
var kit: Array[int] = [0, 0, 0, 0]      ## 雷達、熱焰彈、干擾器、導引莢艙
var log_seat := {"sorties": 0, "wins": 0, "hits": 0, "dodges": 0}
var ace_hurt := 0               ## 上一場 ACE 被擊落幾架，決定要養傷多久
var news: Array[String] = []    ## 上一場之後的摘要，給結算用
var crowned := false            ## 已宣布稱霸，之後可以繼續打
var rng := RandomNumberGenerator.new()


static func start(player: int, game_seed: int = -1) -> Campaign:
	var c := Campaign.new()
	c.rng.randomize()
	if game_seed >= 0:
		c.rng.seed = game_seed
	c.nation = player
	c.funds = NATIONS[player].funds
	for i in WorldData.PROVINCES.size():
		var p: Dictionary = WorldData.PROVINCES[i]
		c.owner.append(p.nation)
		c.garrison.append(4 if p.capital else 1)
		c._blank_province()
	for n in NATIONS.size():
		c.pool.append(0.0)
		c.strain.append(0.0)
		c.weary.append(0.0)
		c.plans.append({"target": -1, "since": -999.0, "feint": false, "asked": false})
		if BOSSES.has(n) and n != player:
			c.bosses.append(n)
	for i in c.owner.size():
		var big := int(info(i).capital)
		c.forces[Force.LAND].append(1.2 + big * 1.6 + 0.8 * int(c.is_border(i)))
		c.forces[Force.SEA].append(1.0 + big if coastal(i) else 0.0)
		c.forces[Force.AIR].append(1.0 + big)
		if not big and c.is_border(i) and c.rng.randf() < 0.7:
			c.garrison[i] = 2
	for s in UNITS:
		c.bases[s] = c._refuge()
	c.shadows.assign(SHADOWS)
	Diplomacy.setup(c)
	NewsDesk.plain(c, "war", "%s任命特任飛行隊指揮官，直接聽命於總部。" % NATIONS[player].name, true)
	if player == SHADOW_HOME:
		NewsDesk.plain(c, "alert", "王牌部隊 SHADOW 叛逃，投靠%s！" % NATIONS[c.shadow_nation()].short, true)
	for n in NATIONS.size():
		GeneralStaff.think(c, n)
	return c


func _blank_province() -> void:
	siege.append(0.0)
	siege_by.append(-1)
	orders.append(-1)
	posture.append(1)
	stretched.append(0.0)
	quiet_until.append(0.0)


# ---------------------------------------------------------------- 時間

func day() -> int:
	return int(clock / 24.0) + 1


func hour() -> int:
	return int(clock) % 24


func night() -> bool:
	return hour() < 5 or hour() >= 20


## 世界往前走。所有戰線、調動、外交都在這裡同時發生
func tick(hours: float) -> void:
	var goal := clock + hours
	while clock < goal - 0.0001:
		var step := minf(1.0, goal - clock)
		var old := int(clock)
		clock += step
		if int(clock) != old:
			_hour()


func _hour() -> void:
	for s in UNITS:
		if not going[s].is_empty() and clock >= going[s].eta:
			bases[s] = going[s].to if mine(going[s].to) else _refuge()
			going[s] = {}
	GeneralStaff.hour(self)
	for a: Dictionary in alerts.duplicate():
		if not mine(a.to) or not at_war(owner[a.from], nation):
			alerts.erase(a)
		elif clock > a.until:           # 沒人處理：當地守軍自己打
			threat = a
			defend_by_ground()
	var h := int(clock)
	for n in NATIONS.size():
		if h % 6 == n:
			GeneralStaff.think(self, n)
	if h % 24 == 0:
		_new_day()
	trails = trails.filter(func(t: Dictionary) -> bool: return clock - t.t < 10.0)


func _new_day() -> void:
	funds += income(nation)
	reserve = mini(12, reserve + 1 + provinces(nation).size() / 9)
	for i in lost.size():
		while lost[i] > 0 and funds >= PLANE_COST:
			lost[i] -= 1
			funds -= PLANE_COST
	for n in NATIONS.size():
		if provinces(n).is_empty():
			continue
		strain[n] = maxf(0.0, strain[n] * 0.93 - 0.2)
		_recruit(n)
	Diplomacy.daily(self)
	GeneralStaff.raids(self)
	NewsDesk.daily(self)
	if rng.randf() < 0.18:
		var i := rng.randi() % owner.size()
		if weather(i) in ["storm", "fog", "snow"]:
			NewsDesk.post(self, "home", "weather", -1, -1, info(i).name)


## 每天的新兵與精銳補充；玩家的部分走預備隊
func _recruit(n: int) -> void:
	var own := provinces(n)
	var vigour := 1.0 - weakness(n)
	if n != nation:
		var units := (1.1 + income(n) / 6.0 * 0.13) * vigour * (1.0 + 0.5 * _alarmed(n))
		var spots := own.filter(is_border)
		if spots.is_empty():
			spots = own
		while units > 0.0:
			var at: int = spots[rng.randi() % spots.size()]
			var k: int = [0, 0, 0, 2, 2, 1][rng.randi() % 6]
			if k != Force.SEA or coastal(at):
				forces[k][at] = minf(FORCE_MAX, forces[k][at] + minf(0.5, units))
			units -= 0.5
	pool[n] += income(n) / 6.0 * 0.05 * vigour
	while pool[n] >= 1.0:
		pool[n] -= 1.0
		var spots := own.filter(func(i: int) -> bool: return garrison[i] < (4 if info(i).capital or day() > 14 else 3) and is_border(i))
		if spots.is_empty():
			return
		spots.sort_custom(func(a: int, b: int) -> bool: return garrison[a] < garrison[b])
		garrison[spots[0]] += 1


## 玩家越強，還在打仗的國家動員得越徹底（0~1）
func _alarmed(n: int) -> float:
	return clampf((provinces(nation).size() - 7) / 14.0, 0.0, 1.0) if at_war(n, nation) else 0.0


func trail(a: int, b: int, k: int, n: int) -> void:
	if trails.size() < 60:
		trails.append({"a": a, "b": b, "k": k, "n": n, "t": clock})


## 天氣：依氣候帶和時間緩慢變化，相鄰省份通常相似
func weather(i: int) -> String:
	var p := info(i)
	var x := sin(p.pos.x * 0.011 + clock * 0.021) + sin(p.pos.y * 0.013 - clock * 0.017 + 2.0) + 0.7 * sin(clock * 0.043 + p.pos.x * 0.03)
	if p.climate == 1:
		return "storm" if x > 2.2 else ("fog" if x < -2.1 else ("cloud" if x > 1.0 else "clear"))      # 沙漠：沙塵當成霧
	if p.climate == 2:
		return "snow" if x > 0.9 else ("fog" if x < -1.7 else ("cloud" if x > 0.0 else "clear"))
	return "storm" if x > 1.8 else ("rain" if x > 1.05 else ("cloud" if x > 0.2 else ("fog" if x < -2.0 else "clear")))


const WEATHER_NAMES := {"clear": "晴", "cloud": "多雲", "rain": "雨", "storm": "雷雨", "fog": "霧", "snow": "雪"}


# ---------------------------------------------------------------- 查詢

static func info(i: int) -> Dictionary:
	return WorldData.PROVINCES[i]


static func coastal(i: int) -> bool:
	return Theater.style(i) in ["isles", "sea", "bay"]


func mine(i: int) -> bool:
	return owner[i] == nation


func at_war(a: int, b: int) -> bool:
	return stance[a][b] == -1


func provinces(n: int) -> Array:
	return range(owner.size()).filter(func(i: int) -> bool: return owner[i] == n)


func is_border(i: int) -> bool:
	return info(i).near.any(func(j: int) -> bool: return owner[j] != owner[i])


## 交戰國的省份，而且和我方領土相鄰
func can_attack(i: int) -> bool:
	return at_war(nation, owner[i]) and info(i).near.any(mine)


func depth(i: int) -> int:
	return CAPITAL_DEPTH if info(i).capital and not mine(i) else DEPTH


## 某國在這個省份已推進幾個階段
func progress(i: int, by: int) -> int:
	return mini(int(siege[i] + 0.6), depth(i) - 1) if siege_by[i] == by else 0


func income(n: int) -> int:
	var s := 0
	for i: int in provinces(n):
		s += info(i).value
	return s * 6


## 國力，外交判斷用
func strength(n: int) -> float:
	var s := 0.0
	for i: int in provinces(n):
		s += forces[0][i] + forces[1][i] * 0.6 + forces[2][i] * 0.8 + garrison[i] * 0.7 + info(i).value * 0.4
	return s


func force(kind: Force, i: int) -> int:
	return roundi(forces[kind][i])


## 周圍我方省份的兵力總和，進攻時能派上用場
func support_from(kind: Force, i: int) -> int:
	var n := 0.0
	for j: int in info(i).near:
		if mine(j):
			n += forces[kind][j]
	return roundi(n)


func alive() -> bool:
	return not provinces(nation).is_empty()


## 首都還在就回首都，否則找還握有的省份
func _refuge() -> int:
	var own := provinces(nation)
	for i: int in own:
		if info(i).capital and info(i).nation == nation:
			return i
	return 0 if own.is_empty() else own[0]


# ---------------------------------------------------------------- 精英小隊

## 只穿過我方與盟國領土，從 a 到 b 隔幾個省份；到不了回傳 99
func hops(a: int, b: int) -> int:
	var seen := {a: 0}
	var line := [a]
	while not line.is_empty():
		var i: int = line.pop_front()
		if i == b:
			return seen[i]
		if not mine(i) and stance[nation][owner[i]] != 1:
			continue
		for j: int in info(i).near:
			if not seen.has(j):
				seen[j] = seen[i] + 1
				line.append(j)
	return 99


func available(squad: int) -> bool:
	return hired[squad] == 1 and lost[squad] == 0 and (squad != AIRSHIP or clock >= airship_back)


func range_of(squad: int) -> int:
	return ACE_RANGE if squad == BattleSim.ACE_SQUAD else (NAVAL_RANGE if squad == BattleSim.NAVAL_SQUAD else SQUAD_RANGE)


## 這支精英小隊現在能不能到那個省份作戰
func ready(squad: int, at: int) -> bool:
	if not available(squad) or not going[squad].is_empty() or clock < rested[squad]:
		return false
	if squad == BattleSim.NAVAL_SQUAD and not (coastal(at) and _harbour(bases[squad])):
		return false                  # 艦載機跟著海軍走：從有艦隊的沿海省份起飛，只打沿海
	return hops(bases[squad], at) <= range_of(squad)


## 不能出擊的原因，給介面顯示
func why_not(squad: int, at: int) -> String:
	if lost[squad] > 0:
		return "缺 %d 架" % lost[squad]
	if not going[squad].is_empty():
		return "移防中，剩 %d 小時" % ceili(going[squad].eta - clock)
	if clock < rested[squad]:
		return "整備中，剩 %d 小時" % ceili(rested[squad] - clock)
	return "在%s，不在航程內" % info(bases[squad]).name


func _harbour(i: int) -> bool:
	return coastal(i) and forces[Force.SEA][i] >= 0.5


func can_rebase(squad: int, to: int) -> bool:
	return hired[squad] == 1 and mine(to) and bases[squad] != to and going[squad].is_empty() and hops(bases[squad], to) < 99 and (squad != BattleSim.NAVAL_SQUAD or _harbour(to))


func rebase(squad: int, to: int) -> bool:
	if not can_rebase(squad, to):
		return false
	going[squad] = {"from": bases[squad], "to": to, "start": clock, "eta": clock + HOP_HOURS * hops(bases[squad], to) * (1.6 if squad == AIRSHIP else 1.0)}
	return true


# ---------------------------------------------------------------- 正規軍

func _can_hold(kind: Force, i: int) -> bool:
	return mine(i) and forces[kind][i] < FORCE_MAX - 0.5 and (kind != Force.SEA or coastal(i))


func can_reinforce(kind: Force, i: int) -> bool:
	return reserve > 0 and _can_hold(kind, i)


func reinforce(kind: Force, i: int) -> bool:
	if not can_reinforce(kind, i):
		return false
	reserve -= 1
	forces[kind][i] += 1.0
	return true


func can_shift(kind: Force, from: int, to: int) -> bool:
	return from != to and mine(from) and forces[kind][from] >= 1.0 and _can_hold(kind, to) and hops(from, to) < 99


func shift(kind: Force, from: int, to: int) -> bool:
	if not can_shift(kind, from, to):
		return false
	forces[kind][from] -= 1.0
	forces[kind][to] += 1.0
	trail(from, to, kind, nation)
	return true


## 把部隊撤到後方；沒有退路就回傳 false
func withdraw(i: int, keep := 0.85) -> bool:
	var n := owner[i]
	var back := info(i).near.filter(func(j: int) -> bool: return owner[j] == n) as Array
	if back.is_empty():
		return false
	back.sort_custom(func(a: int, b: int) -> bool: return siege[a] < siege[b])
	for k in 3:
		var to: int = back[0]
		for j: int in back:
			if k != Force.SEA or coastal(j):
				to = j
				break
		if k == Force.SEA and not coastal(to):
			continue
		forces[k][to] = minf(FORCE_MAX, forces[k][to] + forces[k][i] * keep)
		if forces[k][i] > 0.3:
			trail(i, to, k, n)
		forces[k][i] = 0.0
	return true


# ---------------------------------------------------------------- 易主

## 省份易主。retreat = 對方主動撤走，佔領者的補給線會拉長
func take(i: int, to: int, by_hand: bool, retreat := false) -> void:
	var from := owner[i]
	var fallen: bool = info(i).capital and info(i).nation == from
	if not retreat:
		withdraw(i, 0.45)
	owner[i] = to
	garrison[i] = 1
	siege[i] = 0.0
	siege_by[i] = -1
	orders[i] = -1
	posture[i] = 1
	stretched[i] = clock + (120.0 if retreat else 48.0)
	quiet_until[i] = clock + 30.0
	for k in 3:
		forces[k][i] = 0.0
	for j: int in info(i).near:       # 進攻的部隊開進去
		if owner[j] == to and orders[j] == i or owner[j] == to and by_hand:
			var move: float = forces[0][j] * 0.4
			forces[0][j] -= move
			forces[0][i] += move
			orders[j] = -1
	forces[0][i] = maxf(forces[0][i], 0.6)
	if objective == i:
		objective = -1
	if from == nation:
		for s in UNITS:
			if bases[s] == i:
				bases[s] = _refuge()
	alerts = alerts.filter(func(a: Dictionary) -> bool: return a.to != i)
	Diplomacy.shift(self, from, to, -8.0)
	if not retreat:
		NewsDesk.post(self, "front", "capital" if fallen else "capture", to, from, info(i).name, from == nation or to == nation or fallen)
	if fallen:                        # 首都陷落：軍心動搖
		strain[from] += 8.0
		weary[from] = minf(100.0, weary[from] + 35.0)
	if provinces(from).is_empty():
		NewsDesk.post(self, "front", "fall", from, -1, "", true)
		for x in NATIONS.size():
			if stance[from][x] != 0 and x != from:
				Diplomacy._set_stance(self, from, x, 0)
		if bosses.has(from):          # 王牌與國家共存亡
			bosses.erase(from)
			NewsDesk.plain(self, "ace", "王牌「%s」隨%s一同走入歷史" % [BOSSES[from].nick, NATIONS[from].short], true)
		if from == shadow_nation() and not shadows.is_empty():
			shadows.clear()
			NewsDesk.plain(self, "ace", "祖國已亡，SHADOW 的番號就此封存", true)


# ---------------------------------------------------------------- 任務

## 進攻這個省份的敵情。同一天同一地點內容固定。
func attack_mission(i: int) -> Mission:
	var foe: Dictionary = NATIONS[owner[i]]
	var m := _mission(i, owner[i])
	var r := RandomNumberGenerator.new()
	r.seed = hash([i, 77])
	m.cap = ceili(garrison[i] / 2.0)
	m.reserve = garrison[i] - m.cap
	m.tier = foe.tier
	m.sam = 3 if info(i).capital else 1 + r.randi() % 2
	m.aaa = 3 if info(i).capital else 2 + r.randi() % 2
	if info(i).landmark != "":
		m.sam = mini(3, m.sam + 1)
	m.stage = progress(i, nation)
	m.shadows = _shadows_at(i, garrison[i])
	m.allies = clampi(4 + support_from(Force.AIR, i), 4, Mission.crowd_setting)
	m.foes = clampi(4 + roundi(2 * forces[Force.AIR][i]), 4, Mission.crowd_setting)
	m.tanks = clampi(8 + support_from(Force.LAND, i), 8, 15)
	m.fleet = support_from(Force.SEA, i) if coastal(i) else 0
	var field := Theater.stage(i, m.stage, depth(i))
	m.style = field[0]
	m.kind = field[1]
	if boss_fit(owner[i]) and (info(i).capital or m.stage >= depth(i) - 1):      # 最後防線由王牌坐鎮
		m.boss = owner[i]
	_finish_mission(m, i, owner[i])
	return m


func defend_mission() -> Mission:
	var foe: int = owner[threat.from]
	var m := _mission(threat.to, foe)
	m.defend = true
	m.cap = threat.squads
	m.reserve = 0
	m.tier = NATIONS[foe].tier
	m.sam = 0
	m.aaa = 0
	m.shadows = _shadows_at(threat.from, m.cap, true)
	m.allies = clampi(4 + roundi(2 * forces[Force.AIR][threat.to]), 4, Mission.crowd_setting)
	m.foes = clampi(4 + roundi(2 * forces[Force.AIR][threat.from]), 4, Mission.crowd_setting)
	m.fortify = roundi(forces[Force.LAND][threat.to])
	m.fleet = roundi(forces[Force.SEA][threat.to])
	m.kind = Theater.defence(threat.to, day())
	if m.has_targets():               # 地面部隊來犯時，空中掩護少一隊
		m.cap = maxi(1, m.cap - 1)
	m.reserve = mini(4 - mini(m.cap, 4), 1 + int(day() > 12))      # 一波一波來，不會一次打完
	if boss_fit(foe) and siege[threat.to] > 1.5 and m.shadows.is_empty():
		m.boss = foe
	_finish_mission(m, threat.to, foe)
	return m


## 撤退掩護：讓出土地，但把部隊和居民帶走
func evac_mission() -> Mission:
	var m := defend_mission()
	m.kind = Theater.Kind.EVAC
	m.cap = maxi(1, m.cap)
	return m


func _mission(i: int, foe: int) -> Mission:
	var m := Mission.new()
	m.aces = aces()
	m.awacs = awacs
	m.support = supports()
	m.airship = airship if ready(AIRSHIP, i) else 0
	m.base_name = info(i).name
	m.climate = info(i).climate
	m.place = i
	m.foe = NATIONS[foe].name
	m.skill = _skill(foe)
	m.weather = weather(i)
	m.night = night()
	return m


## 簡報誤差、突發狀況，以及從鄰省趕來的增援。同一天同一地點固定，反覆打開簡報不會變
## 我方從哪個方向進場：世界地圖上最近的我方省份在哪一邊，就從哪一邊來
func _entry(i: int) -> Vector2:
	var sum := Vector2.ZERO
	for j: int in info(i).near:
		if mine(j):
			sum += (info(j).pos - info(i).pos).normalized()
	return sum.normalized() if sum.length() > 0.2 else Vector2(0, 1)


func _finish_mission(m: Mission, i: int, foe: int) -> void:
	m.entry = _entry(i) if seated else Vector2.ZERO
	if seated and m.kind != Theater.Kind.EVAC:      # 開場一隊、壓軸一隊
		m.cap = maxi(1, m.cap)
		m.reserve = maxi(1, m.reserve)
	var r := RandomNumberGenerator.new()
	r.seed = hash([i, day(), 53])
	m.crowd = Mission.crowd_setting
	m.surprise(r, day() > 12 or info(i).capital, foe == shadow_nation() and not shadows_fit().is_empty())
	m.muddle(r)
	for j: int in info(i).near:       # 地圖上的鄰省有空軍，戰鬥中就會真的趕來
		var friend: bool = mine(j) or stance[nation][owner[j]] == 1
		var enemy: bool = owner[j] == foe
		if (friend or enemy) and forces[Force.AIR][j] >= 1.4 and m.waves.size() < 3:
			m.waves.append({"team": 0 if friend else 1, "t": 55.0 + 40.0 * m.waves.size() + r.randf() * 20.0, "from": info(j).name, "nation": NATIONS[owner[j]].short})


## 這支敵軍裡有哪些 SHADOW 編隊。首都一定有最強的；別處通常是三位數，戰爭越久越常遇到強的
func _shadows_at(i: int, squads: int, attacking := false) -> Array:
	if owner[i] != shadow_nation() or shadows_fit().is_empty():
		return []
	var r := RandomNumberGenerator.new()
	r.seed = hash([i, day() / 6, attacking, 91])      # 同一地點每六天換防一次
	var by_rank := shadows_fit()
	by_rank.sort()
	if info(i).capital and not attacking:
		return by_rank.slice(0, mini(2, squads))
	if r.randf() > 0.65:
		return []
	var from := maxi(0, by_rank.size() - 3 - day() / 15)
	return [by_rank[from + r.randi() % (by_rank.size() - from)]]


## 沒有精英能趕到時，當地守軍守住的機率
func ground_odds(a: Dictionary) -> float:
	var i: int = a.to
	return clampf(0.75 - 0.32 * GeneralStaff.heat(self, i) + 0.03 * forces[0][i], 0.08, 0.85)


## 戰果：獎金進國庫，被打掉的飛機讓對方國力受損
func spoils(money: int, foe: int, elites: int, regulars: int) -> void:
	funds += money
	if money > 0:
		news.append("戰果獎金 +%d。" % money)
	var hurt := elites + regulars * 0.3
	if foe < 0 or hurt < 1.0:
		return
	strain[foe] += hurt
	weary[foe] = minf(100.0, weary[foe] + hurt * 0.4)
	news.append("%s損失 %d 架戰機，補充變慢%s。" % [NATIONS[foe].short, elites + regulars, "，士氣崩潰" if strain[foe] > 25.0 else ("，飛行員短缺" if strain[foe] > 12.0 else "")])


## 損耗越重，補充越慢、替補的飛行員越嫩
func weakness(n: int) -> float:
	return clampf(strain[n] / 30.0, 0.0, 0.75)


## 戰爭越久，各國飛行員越老練
func _skill(n: int) -> float:
	return minf(NATIONS[n].skill + day() * 0.0014, 0.72) - 0.1 * weakness(n)


func hire_cost() -> int:
	return HIRE_COST[clampi(hired.slice(0, SQUADS).count(1) - 1, 0, HIRE_COST.size() - 1)]


## 戰艦被打壞，進廠修理
func airship_wrecked() -> void:
	airship_back = clock + AIRSHIP_REPAIR
	news.append("空中戰艦蒼穹號受損返航，要修 %d 天。" % roundi(AIRSHIP_REPAIR / 24.0))


const KIT_NAMES := ["蜂群飛彈", "熱焰彈", "自動尾砲", "導引彈"]
const KIT_DESC := ["每級多 2 發，鎖定更快", "每級多 1 組", "每級能連續射擊更久", "每級多 1 發，照射時威力更大"]
const KIT_COST := [60, 150, 320]


func can_kit(i: int) -> bool:
	return kit[i] < KIT_COST.size() and merit >= KIT_COST[kit[i]]


func buy_kit(i: int) -> bool:
	if not can_kit(i):
		return false
	merit -= KIT_COST[kit[i]]
	kit[i] += 1
	return true


func boss_fit(n: int) -> bool:
	return bosses.has(n) and clock >= healing.get("b%d" % n, 0.0)


func shadows_fit() -> Array:
	return shadows.filter(func(n: int) -> bool: return clock >= healing.get("s%d" % n, 0.0))


## 王牌被擊落：一定跳傘獲救，養傷八天後再回來
func boss_down(n: int) -> void:
	healing["b%d" % n] = clock + 24.0 * 8
	strain[n] += 10.0
	weary[n] = minf(100.0, weary[n] + 20.0)
	NewsDesk.post(self, "ace", "boss_down", n, -1, BOSSES[n].nick, true)


# ---------------------------------------------------------------- 戰鬥結果

## 出擊過的小隊要整備，世界也往前走了幾小時
func after_sortie(used: Array) -> void:
	sortie = {}
	for s: int in used:
		rested[s] = clock + SORTIE_HOURS + REST_HOURS[s] + (14.0 * ace_hurt if s == BattleSim.ACE_SQUAD else 0.0)      # ACE 被擊落要養傷
	ace_hurt = 0
	threat = {}
	tick(SORTIE_HOURS)


func finish_attack(i: int, won: bool, downed: int, losses: Array) -> void:
	_take_losses(losses)
	garrison[i] = maxi(1, garrison[i] - downed / 6)      # 打掉的飛機不會馬上補回來
	var foe := owner[i]
	if won:
		wins += 1
		if siege_by[i] != nation:
			siege[i] = 0.0
		siege_by[i] = nation
		siege[i] = minf(depth(i), siege[i] + 1.0)
		forces[0][i] = maxf(0.0, forces[0][i] - 0.8)
		forces[2][i] = maxf(0.0, forces[2][i] - 0.6)
		NewsDesk.post(self, "war", "win", nation, foe, info(i).name, true)
		if siege[i] >= depth(i) - 0.35:
			take(i, nation, true)
		else:
			news.append("%s推進到第 %d 階段（共 %d）。" % [info(i).name, progress(i, nation), depth(i)])
	else:
		NewsDesk.post(self, "war", "loss", nation, foe, info(i).name)
		news.append("進攻%s失敗。" % info(i).name)


func finish_defence(held: bool, losses: Array, fought := true) -> void:
	_take_losses(losses)
	var at: int = threat.to
	var from: int = threat.from
	alerts.erase(threat)
	quiet_until[at] = clock + (26.0 if held else 14.0)
	if held:
		siege[at] = maxf(0.0, siege[at] - (1.0 if fought else 0.4))
		forces[0][from] = maxf(0.0, forces[0][from] - (1.0 if fought else 0.4))
		garrison[from] = maxi(1, garrison[from] - int(fought))
		NewsDesk.post(self, "war", "held", nation, owner[from], info(at).name, fought)
		news.append("%s守住了。" % info(at).name)
		wins += int(fought)
	else:
		siege_by[at] = owner[from]
		siege[at] += 0.9
		forces[0][at] = maxf(0.0, forces[0][at] - 0.6)
		news.append("%s的防線被突破。" % info(at).name)
		if siege[at] >= depth(at):
			take(at, owner[from], false)
	threat = {}


## 不出擊，交給地面守軍
func defend_by_ground() -> bool:
	var held := rng.randf() < ground_odds(threat)
	finish_defence(held, [], false)
	return held


## 放棄這個省份。covered = 飛行隊掩護成功，部隊幾乎全數帶走；否則只撤出一半
func retreat(at: int, covered: bool) -> bool:
	var by: int = owner[threat.from] if not threat.is_empty() else siege_by[at]
	if by < 0 or not withdraw(at, 0.97 if covered else 0.55):
		return false
	NewsDesk.post(self, "front", "evac" if covered else "retreat", by, nation, info(at).name, true)
	take(at, by, false, true)
	reserve += 1 if covered else 0
	threat = {}
	return true


## 戰後把正規軍的損失算進兵力。air = [我方, 敵方] 被擊落的正規戰機；tanks = 我方戰車損失
func wear(at: int, air: Array, tanks := 0, won := false) -> void:
	var defending := not threat.is_empty()
	var ours: Array = [at] if defending else info(at).near.filter(mine)
	_drain(Force.AIR, ours, air[0] * 0.18)
	_drain(Force.LAND, ours, tanks * 0.12)
	_drain_n(Force.AIR, threat.from if defending else at, air[1] * 0.18)
	if won:
		_drain_n(Force.LAND, threat.from if defending else at, 0.4)


func _drain(kind: Force, spots: Array, amount: float) -> void:
	if spots.is_empty():
		return
	spots.sort_custom(func(a: int, b: int) -> bool: return forces[kind][a] > forces[kind][b])
	forces[kind][spots[0]] = maxf(0.0, forces[kind][spots[0]] - amount)


func gear_value(squad: int) -> float:
	return GEARS[gear[squad]]


func gears() -> Array:
	return range(SQUADS).map(gear_value)


## ACE 隊目前的人數
func aces() -> int:
	return ACE_WINS.filter(func(w: int) -> bool: return wins >= w).size()


## ACE 隊到齊後才開始招募
func can_hire(squad: int) -> bool:
	return hired[squad] == 0 and aces() == 4 and funds >= hire_cost()


func can_upgrade(squad: int) -> bool:
	return squad != BattleSim.ACE_SQUAD and hired[squad] == 1 and gear[squad] < GEAR_COST.size() and funds >= GEAR_COST[gear[squad]]


func hire(squad: int) -> bool:
	if not can_hire(squad):
		return false
	funds -= hire_cost()
	hired[squad] = 1
	return true


func can_awacs() -> bool:
	return aces() == 4 and awacs < AWACS_COST.size() and funds >= AWACS_COST[awacs]


## 招募預警機，之後再付錢就是升級
func hire_awacs() -> bool:
	if not can_awacs():
		return false
	funds -= AWACS_COST[awacs]
	awacs += 1
	return true


## 基本一次，預警機每級多一次
func supports() -> int:
	return 1 + awacs


func can_airship() -> bool:
	return aces() == 4 and airship < AIRSHIP_COST.size() and funds >= AIRSHIP_COST[airship]


## 建造空中戰艦，之後再付錢就是升級
func build_airship() -> bool:
	if not can_airship():
		return false
	funds -= AIRSHIP_COST[airship]
	airship += 1
	hired[AIRSHIP] = 1
	return true


func upgrade(squad: int) -> bool:
	if not can_upgrade(squad):
		return false
	funds -= GEAR_COST[gear[squad]]
	gear[squad] += 1
	return true


func shadow_nation() -> int:
	return SHADOW_HOME if nation != SHADOW_HOME else 2


## 四架全被打下來的 SHADOW 編隊就此除名
func shadow_down(number: int) -> void:
	healing["s%d" % number] = clock + 24.0 * (12 if number == Mission.TOP_SHADOW else 8)
	news.append("SHADOW %d 編隊全數被擊落，跳傘撤離。%s" % [number, "但他們還會回來。"])


func _take_losses(losses: Array) -> void:
	for i in losses.size():
		if i == BattleSim.ACE_SQUAD:      # ACE 一定生還；座機特製，重造很貴，錢不夠會先欠著
			ace_hurt = losses[i]
			funds = maxi(0, funds - ACE_PLANE * losses[i])
		else:
			lost[i] += losses[i]


static func has_save() -> bool:
	return FileAccess.file_exists(SAVE)


static func erase() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


func _drain_n(kind: Force, i: int, n: float) -> void:
	forces[kind][i] = maxf(0.0, forces[kind][i] - n)


# ---------------------------------------------------------------- 存檔

const SAVED := ["nation", "clock", "funds", "owner", "garrison", "pool", "forces", "siege", "siege_by", "orders", "posture", "stretched", "quiet_until",
	"plans", "objective", "relation", "stance", "truce_until", "weary", "strain", "offers", "envoy_at", "alerts", "feed", "shadows", "bosses", "healing", "sortie", "merit", "kit", "log_seat",
	"gear", "hired", "lost", "bases", "going", "rested", "reserve", "airship", "airship_back", "awacs", "wins", "news", "crowned"]


func save() -> void:
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		var d := {"version": 3, "rng": str(rng.state)}
		for k: String in SAVED:
			d[k] = get(k)
		f.store_string(JSON.stringify(d))


## 讀不懂的存檔回傳 null。舊版（回合制）的存檔規則不同，不能沿用
static func load_save() -> Campaign:
	if not has_save():
		return null
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if not d is Dictionary or int(d.get("version", 0)) != 3 or d.owner.size() != WorldData.PROVINCES.size():
		return null
	var c := Campaign.new()
	for k: String in SAVED:
		if d.has(k):
			c.set(k, _shape(d[k], c.get(k)))
	c.rng.state = int(d.rng)
	return c


## JSON 的數字全是小數，依原本的型別轉回來
static func _shape(v: Variant, like: Variant) -> Variant:
	if like is int:
		return int(v)
	if like is Array and like.is_typed():
		var a: Array = like.duplicate()
		a.clear()
		for x: Variant in v:
			a.append(int(x) if like.get_typed_builtin() == TYPE_INT else x)
		return a
	return _ints(v)


## 整數值的小數轉回整數，巢狀資料裡的索引才能直接用
static func _ints(v: Variant) -> Variant:
	if v is float and v == floorf(v) and absf(v) < 1.0e9:
		return int(v)
	if v is Array:
		return v.map(_ints)
	if v is Dictionary:
		var out := {}
		for k: Variant in v:
			out[k] = _ints(v[k])
		return out
	return v
