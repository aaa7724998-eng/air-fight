class_name Campaign
extends RefCounted
## 世界戰役：誰擁有哪個省份、駐軍、資金、機體等級，以及其他國家的行動。
## 一回合 = 一週：玩家打一場或整備一次，然後各國行動。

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
const HEGEMONY := 28            ## 擁有這麼多省份就算稱霸
const REINFORCE := 0.09         ## 各國每週依產值增加的駐軍
const PLANE_COST := 30          ## 補一架飛機
const GEARS := [1.0, 1.08, 1.16, 1.25]
const GEAR_NAMES := ["標準型", "改良型", "強化型", "王牌型"]
const GEAR_COST := [500, 1300, 3000]
const SQUADS := 6               ## 五支可招募的小隊，加上 ACE 隊（BattleSim.ACE_SQUAD）
const AIRSHIP := 6              ## 空中戰艦也要駐紮和移防，編號接在小隊後面
const UNITS := 7
const AIRSHIP_COST := [2000, 3500, 6000]
const AIRSHIP_REPAIR := 5       ## 被打壞要修幾週
const NAVAL_RANGE := 4
const HIRE_COST := [350, 700, 1200, 1800, 2500]
## 領土推進：一個省份要連打好幾個階段才拿得下來，每階段戰場不同
const DEPTH := 3
const CAPITAL_DEPTH := 6
const HOME_DEPTH := 2           ## 敵人攻破我方省份需要的次數
const RECOVER := 6              ## 幾週沒人進攻，守方就收復一個階段
const ACE_WINS := [0, 0, 0, 0]  ## 累積打贏這麼多場，ACE 隊的第幾人歸隊；全是 0 = 開局就到齊
const AWACS_COST := [600, 1500, 3200]      ## 預警機「天眼」：招募、升級
## 正規軍：每省各有陸海空兵力（0~5），玩家用預備隊增援、每週調動幾次；精英小隊則要駐紮在航程內才能出擊
enum Force { LAND, SEA, AIR }
const FORCE_NAMES := ["陸軍", "海軍", "空軍"]
const FORCE_MAX := 5
const SHIFTS := 3               ## 每週可調動正規軍幾次
const SQUAD_RANGE := 2          ## 精英小隊的出擊航程（隔幾個省份）
const ACE_RANGE := 3
const SHADOW_HOME := 1          ## SHADOW 屬於格拉姆；玩家自己選格拉姆時，他們叛逃到伏洛斯
## 每隊四個連號：22~25、34~37……
const SHADOWS := [22, 34, 54, 101, 211, 305, 452]

var nation := 0
var turn := 1
var funds := 0
var owner: Array[int] = []
var shadows: Array[int] = []    ## 還在服役的 SHADOW 編隊（起始編號），全滅就除名
var garrison: Array[int] = []   ## 駐守的戰機小隊數
var pool: Array[float] = []     ## 各國累積中的增援
var siege: Array[int] = []      ## 各省已被攻破的階段數
var siege_by: Array[int] = []   ## 正在推進的國家，-1 = 沒有
var siege_at: Array[int] = []   ## 最後一次推進是第幾週
var gear: Array[int] = [0, 0, 0, 0, 0, 0, 0]
var hired: Array[int] = [0, 0, 0, 1, 0, 0, 0]
var forces: Array = [[], [], []]     ## [陸, 海, 空][省份]
var reserve := 2                ## 還沒部署的預備隊
var shifts := SHIFTS
var bases: Array[int] = [0, 0, 0, 0, 0, 0, 0]     ## 各精英小隊駐紮的省份
var moved: Array[int] = [0, 0, 0, 0, 0, 0, 0]     ## 上次移防是第幾週，一週一次
var airship := 0                ## 空中戰艦等級
var airship_back := 0           ## 修好的週數
var strain: Array[float] = []   ## 各國的空軍耗損，越高補充越慢，每週慢慢恢復
var awacs := 0                  ## 預警機等級
var wins := 0                   ## 進攻和防守打贏的場數
var lost: Array[int] = [0, 0, 0, 0, 0, 0, 0]          ## 各小隊還沒補的飛機
var threat := {}                ## 等待玩家處理的進攻：{"to", "from", "squads"}
var news: Array[String] = []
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
		c._clear_siege()
	for i in c.owner.size():
		if not WorldData.PROVINCES[i].capital and c.is_border(i) and c.rng.randf() < 0.7:
			c.garrison[i] = 2
	for n in NATIONS:
		c.pool.append(0.0)
		c.strain.append(0.0)
	c._muster()
	c.shadows.assign(SHADOWS)
	c.news = ["%s宣布動員，世界大戰開始。" % NATIONS[player].name]
	if player == SHADOW_HOME:
		c.news.append("王牌部隊 SHADOW 叛逃，投靠%s。" % NATIONS[c.shadow_nation()].short)
	return c


# ---------------------------------------------------------------- 查詢

static func info(i: int) -> Dictionary:
	return WorldData.PROVINCES[i]


func mine(i: int) -> bool:
	return owner[i] == nation


func provinces(n: int) -> Array:
	return range(owner.size()).filter(func(i: int) -> bool: return owner[i] == n)


func is_border(i: int) -> bool:
	return info(i).near.any(func(j: int) -> bool: return owner[j] != owner[i])


## 敵國省份，而且和我方領土相鄰
func can_attack(i: int) -> bool:
	return threat.is_empty() and not mine(i) and info(i).near.any(mine)


## 要攻破幾個階段才會易主
func depth(i: int) -> int:
	if mine(i):
		return HOME_DEPTH
	return CAPITAL_DEPTH if info(i).capital else DEPTH


## 某國在這個省份已推進幾個階段
func progress(i: int, by: int) -> int:
	return siege[i] if siege_by[i] == by else 0


func _clear_siege() -> void:
	siege.append(0)
	siege_by.append(-1)
	siege_at.append(0)


## 推進一個階段；攻破最後一個階段才會易主，回傳是否拿下
func _advance(i: int, by: int, by_hand: bool) -> bool:
	siege[i] = progress(i, by) + 1
	siege_by[i] = by
	siege_at[i] = turn
	if siege[i] >= depth(i):
		_transfer(i, by, by_hand)
		return true
	if by_hand:
		news.append("%s在%s推進到第 %d 階段（共 %d）。" % [NATIONS[by].short, info(i).name, siege[i], depth(i)])
	return false


## 太久沒有進攻，守方會把失地一段段收回去
func _recover() -> void:
	for i in owner.size():
		if siege[i] > 0 and turn - siege_at[i] >= RECOVER:
			siege[i] -= 1
			siege_at[i] = turn
			if siege_by[i] == nation:
				news.append("%s收復了%s的部分陣地。" % [NATIONS[owner[i]].short, info(i).name])
			if siege[i] == 0:
				siege_by[i] = -1


func shadow_nation() -> int:
	return SHADOW_HOME if nation != SHADOW_HOME else 2


## 這支敵軍裡有哪些 SHADOW 編隊。首都一定有最強的；別處通常是三位數，戰爭越久越常遇到強的
func _shadows_at(i: int, squads: int, attacking := false) -> Array:
	if owner[i] != shadow_nation() or shadows.is_empty():
		return []
	var r := RandomNumberGenerator.new()
	r.seed = hash([i, turn / 8, attacking, 91])      # 同一地點每八週換防一次
	var by_rank := shadows.duplicate()
	by_rank.sort()
	if info(i).capital and not attacking:
		return by_rank.slice(0, mini(2, squads))
	if r.randf() > 0.65:
		return []
	var from := maxi(0, by_rank.size() - 3 - turn / 20)
	return [by_rank[from + r.randi() % (by_rank.size() - from)]]


## 四架全被打下來的 SHADOW 編隊就此除名
func shadow_down(number: int) -> void:
	shadows.erase(number)
	news.append("SHADOW %d 編隊全滅！%s" % [number, "天空換了主人。" if number == Mission.TOP_SHADOW else ""])


func income(n: int) -> int:
	var s := 0
	for i: int in provinces(n):
		s += info(i).value
	return s * 6


# ---------------------------------------------------------------- 部署

static func coastal(i: int) -> bool:
	return Theater.style(i) in ["isles", "sea", "bay"]


## 開戰時的兵力；精英小隊都在首都
func _muster() -> void:
	forces = [[], [], []]
	for i in owner.size():
		var big := int(info(i).capital)
		forces[Force.LAND].append(1 + big + int(is_border(i)))
		forces[Force.SEA].append(1 + big if coastal(i) else 0)
		forces[Force.AIR].append(1 + big)
	for s in UNITS:
		bases[s] = _refuge()


## 首都還在就回首都，否則找還握有的省份
func _refuge() -> int:
	var own := provinces(nation)
	for i: int in own:
		if info(i).capital and info(i).nation == nation:
			return i
	return 0 if own.is_empty() else own[0]


func force(kind: Force, i: int) -> int:
	return forces[kind][i]


## 周圍我方省份的兵力總和，進攻時能派上用場
func support_from(kind: Force, i: int) -> int:
	var n := 0
	for j: int in info(i).near:
		if mine(j):
			n += forces[kind][j]
	return n


## 只穿過我方領土，從 a 到 b 隔幾個省份；到不了回傳 99
func hops(a: int, b: int) -> int:
	var seen := {a: 0}
	var line := [a]
	while not line.is_empty():
		var i: int = line.pop_front()
		if i == b:
			return seen[i]
		if not mine(i):
			continue
		for j: int in info(i).near:
			if not seen.has(j):
				seen[j] = seen[i] + 1
				line.append(j)
	return 99


## 這支精英小隊能不能到那個省份作戰
func ready(squad: int, at: int) -> bool:
	if not available(squad):
		return false
	if squad == BattleSim.NAVAL_SQUAD:      # 艦載機跟著海軍走：從有艦隊的沿海省份起飛，只打沿海
		return coastal(at) and _harbour(bases[squad]) and hops(bases[squad], at) <= NAVAL_RANGE
	return hops(bases[squad], at) <= (ACE_RANGE if squad == BattleSim.ACE_SQUAD else SQUAD_RANGE)


func _harbour(i: int) -> bool:
	return coastal(i) and forces[Force.SEA][i] > 0


func can_rebase(squad: int, to: int) -> bool:
	return threat.is_empty() and hired[squad] == 1 and mine(to) and bases[squad] != to and moved[squad] != turn and (squad != BattleSim.NAVAL_SQUAD or _harbour(to))


func rebase(squad: int, to: int) -> bool:
	if not can_rebase(squad, to):
		return false
	bases[squad] = to
	moved[squad] = turn
	return true


func _can_hold(kind: Force, i: int) -> bool:
	return mine(i) and forces[kind][i] < FORCE_MAX and (kind != Force.SEA or coastal(i))


func can_reinforce(kind: Force, i: int) -> bool:
	return threat.is_empty() and reserve > 0 and _can_hold(kind, i)


func reinforce(kind: Force, i: int) -> bool:
	if not can_reinforce(kind, i):
		return false
	reserve -= 1
	forces[kind][i] += 1
	return true


func can_shift(kind: Force, from: int, to: int) -> bool:
	return threat.is_empty() and shifts > 0 and from != to and mine(from) and forces[kind][from] > 0 and _can_hold(kind, to) and hops(from, to) < 99


func shift(kind: Force, from: int, to: int) -> bool:
	if not can_shift(kind, from, to):
		return false
	shifts -= 1
	forces[kind][from] -= 1
	forces[kind][to] += 1
	return true


## 沒有精英能趕到時，當地守軍守住的機率
func ground_odds() -> float:
	var i: int = threat.to
	return clampf(0.2 + 0.08 * forces[Force.LAND][i] + 0.06 * forces[Force.AIR][i] + 0.05 * forces[Force.SEA][i] - 0.05 * (threat.squads - 1), 0.1, 0.85)


## 戰後把正規軍的損失算進兵力。air = [我方, 敵方] 被擊落的正規戰機；tanks = 我方戰車損失
func wear(at: int, air: Array, tanks := 0, won := false) -> void:
	var defending := not threat.is_empty()
	for n in air[0] / 3:
		_drain(Force.AIR, [at] if defending else info(at).near.filter(mine))
	if tanks >= 4:
		_drain(Force.LAND, info(at).near.filter(mine))
	_drain_n(Force.AIR, threat.from if defending else at, air[1] / 3)
	if won:
		_drain_n(Force.LAND, threat.from if defending else at, 1)


func _drain(kind: Force, spots: Array) -> void:
	spots = spots.filter(func(i: int) -> bool: return forces[kind][i] > 0)
	if not spots.is_empty():
		spots.sort_custom(func(a: int, b: int) -> bool: return forces[kind][a] > forces[kind][b])
		forces[kind][spots[0]] -= 1


func _drain_n(kind: Force, i: int, n: int) -> void:
	forces[kind][i] = maxi(0, forces[kind][i] - n)


func gear_value(squad: int) -> float:
	return GEARS[gear[squad]]


func gears() -> Array:
	return range(SQUADS).map(gear_value)


func available(squad: int) -> bool:
	return hired[squad] == 1 and lost[squad] == 0 and (squad != AIRSHIP or turn >= airship_back)


## ACE 隊目前的人數
func aces() -> int:
	return ACE_WINS.filter(func(w: int) -> bool: return wins >= w).size()


## ACE 隊到齊後才開始招募
func can_hire(squad: int) -> bool:
	return hired[squad] == 0 and aces() == 4 and funds >= hire_cost()


func hire_cost() -> int:
	return HIRE_COST[clampi(hired.slice(0, SQUADS).count(1) - 1, 0, HIRE_COST.size() - 1)]


func can_upgrade(squad: int) -> bool:
	return squad != BattleSim.ACE_SQUAD and hired[squad] == 1 and gear[squad] < GEAR_COST.size() and funds >= GEAR_COST[gear[squad]]


func alive() -> bool:
	return not provinces(nation).is_empty()


## 進攻這個省份的敵情。同一週同一地點內容固定。
func attack_mission(i: int) -> Mission:
	var p := info(i)
	var foe: Dictionary = NATIONS[owner[i]]
	var m := Mission.new()
	var r := RandomNumberGenerator.new()
	r.seed = hash([i, 77])
	m.aces = aces()
	m.awacs = awacs
	m.support = supports()
	m.airship = airship if ready(AIRSHIP, i) else 0
	m.base_name = p.name
	m.climate = p.climate
	m.place = i
	m.foe = foe.name
	m.cap = ceili(garrison[i] / 2.0)
	m.reserve = garrison[i] - m.cap
	m.tier = foe.tier
	m.skill = _skill(owner[i])
	m.sam = 3 if p.capital else 1 + r.randi() % 2
	m.aaa = 3 if p.capital else 2 + r.randi() % 2
	if p.landmark != "":
		m.sam = mini(3, m.sam + 1)
	m.shadows = _shadows_at(i, garrison[i])
	m.stage = progress(i, nation)
	var most := Mission.crowd_setting
	m.allies = clampi(4 + 2 * support_from(Force.AIR, i), 4, most)      # 盟軍至少會派一個分隊
	m.foes = clampi(4 + 2 * forces[Force.AIR][i], 4, most)
	m.tanks = clampi(8 + support_from(Force.LAND, i), 8, 15)
	m.fleet = support_from(Force.SEA, i) if coastal(i) else 0
	var field := Theater.stage(i, m.stage, depth(i))
	m.style = field[0]
	m.kind = field[1]
	_fog(m, i, owner[i])
	return m


func defend_mission() -> Mission:
	var m := Mission.new()
	m.defend = true
	m.aces = aces()
	m.awacs = awacs
	m.support = supports()
	m.airship = airship if ready(AIRSHIP, threat.to) else 0
	m.place = threat.to
	m.base_name = info(threat.to).name
	m.climate = info(threat.to).climate
	m.foe = NATIONS[owner[threat.from]].name
	m.cap = threat.squads
	m.reserve = 0
	m.tier = NATIONS[owner[threat.from]].tier
	m.skill = _skill(owner[threat.from])
	m.sam = 0
	m.aaa = 0
	m.shadows = _shadows_at(threat.from, m.cap, true)
	m.allies = clampi(4 + 2 * forces[Force.AIR][threat.to], 4, Mission.crowd_setting)
	m.foes = clampi(4 + 2 * forces[Force.AIR][threat.from], 4, Mission.crowd_setting)
	m.fortify = forces[Force.LAND][threat.to]
	m.fleet = forces[Force.SEA][threat.to]
	m.kind = Theater.defence(threat.to, turn)
	if m.has_targets():               # 地面部隊來犯時，空中掩護少一隊
		m.cap = maxi(1, m.cap - 1)
	_fog(m, threat.to, owner[threat.from])
	return m


## 簡報誤差與突發狀況；同一週同一地點固定，反覆打開簡報不會變
func _fog(m: Mission, i: int, foe: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash([i, turn, 53])
	m.crowd = Mission.crowd_setting
	m.surprise(r, turn > 10 or info(i).capital, foe == shadow_nation() and not shadows.is_empty())
	m.muddle(r)


## 戰果：獎金進國庫，被打掉的飛機讓對方國力受損
func spoils(money: int, foe: int, elites: int, regulars: int) -> void:
	funds += money
	if money > 0:
		news.append("戰果獎金 +%d。" % money)
	var hurt := elites + regulars * 0.3
	if foe < 0 or hurt < 1.0:
		return
	strain[foe] += hurt
	news.append("%s損失 %d 架戰機，補充變慢%s。" % [NATIONS[foe].short, elites + regulars, "，士氣崩潰" if strain[foe] > 25.0 else ("，飛行員短缺" if strain[foe] > 12.0 else "")])


## 損耗越重，補充越慢、替補的飛行員越嫩
func weakness(n: int) -> float:
	return clampf(strain[n] / 30.0, 0.0, 0.75)


## 戰爭越久，各國飛行員越老練
func _skill(n: int) -> float:
	return minf(NATIONS[n].skill + turn * 0.0012, 0.72) - 0.1 * weakness(n)


# ---------------------------------------------------------------- 玩家行動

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


## 戰艦被打壞，進廠修理
func airship_wrecked() -> void:
	airship_back = turn + AIRSHIP_REPAIR
	news.append("空中戰艦蒼穹號受損返航，要修 %d 週。" % AIRSHIP_REPAIR)


func _win() -> void:
	var before := aces()
	wins += 1
	if aces() > before:
		news.append("%s歸隊，ACE 隊現在有 %d 人。" % [BattleSim.ROSTER[BattleSim.ACE_SQUAD][before].nick, aces()])
		if aces() == 4:
			news.append("ACE 隊到齊，各地飛官慕名而來，可以招募小隊了。")


func upgrade(squad: int) -> bool:
	if not can_upgrade(squad):
		return false
	funds -= GEAR_COST[gear[squad]]
	gear[squad] += 1
	return true


## 進攻結束。downed = 擊落的敵機數
func finish_attack(i: int, won: bool, downed: int, losses: Array) -> void:
	_take_losses(losses)
	garrison[i] = maxi(1, garrison[i] - downed / 6)      # 打掉的飛機不會馬上補回來
	if won:
		_advance(i, nation, true)
		_win()
	else:
		news.append("進攻%s失敗。" % info(i).name)


func finish_defence(held: bool, losses: Array, fought := true) -> void:
	_take_losses(losses)
	var from: int = threat.from
	if held:
		news.append("%s守住了。" % info(threat.to).name)
		garrison[from] = maxi(1, garrison[from] - 1)
		siege[threat.to] = maxi(0, siege[threat.to] - 1)      # 守住就把陣地搶回來
		if fought:
			_win()
	else:
		_advance(threat.to, owner[from], true)
	threat = {}


## 不出擊，交給地面守軍
func defend_by_ground() -> bool:
	var held := rng.randf() < ground_odds()
	finish_defence(held, [], false)
	return held


func _take_losses(losses: Array) -> void:
	for i in losses.size():
		lost[i] += losses[i]


## 整備：這週不出擊，多拿半份收入
func rest() -> void:
	funds += income(nation) / 2


## 一週結束：收入、補機、各國行動
func end_turn() -> void:
	turn += 1
	news.clear()
	_recover()
	funds += income(nation)
	reserve += 1 + provinces(nation).size() / 6
	shifts = SHIFTS
	for i in SQUADS:
		while lost[i] > 0 and funds >= PLANE_COST:
			lost[i] -= 1
			funds -= PLANE_COST
	var order := range(NATIONS.size())
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var tmp: int = order[i]
		order[i] = order[j]
		order[j] = tmp
	for n: int in order:
		if n != nation and not provinces(n).is_empty():
			_reinforce(n)
			_act(n)


# ---------------------------------------------------------------- 其他國家

func _reinforce(n: int) -> void:
	strain[n] = maxf(0.0, strain[n] * 0.9 - 0.2)
	if rng.randf() < 0.5 * (1.0 - weakness(n)):             # 正規軍也慢慢補到前線
		var front := provinces(n).filter(is_border)
		if not front.is_empty():
			var at: int = front[rng.randi() % front.size()]
			var kind := rng.randi() % 3
			if kind != Force.SEA or coastal(at):
				forces[kind][at] = mini(FORCE_MAX - 1, forces[kind][at] + 1)
	pool[n] += income(n) / 6.0 * REINFORCE * (1.0 - weakness(n))
	while pool[n] >= 1.0:
		pool[n] -= 1.0
		var spots := provinces(n).filter(func(i: int) -> bool: return garrison[i] < (4 if info(i).capital or turn > 12 else 3) and is_border(i))
		if spots.is_empty():
			return
		spots.sort_custom(func(a: int, b: int) -> bool: return garrison[a] < garrison[b])
		garrison[spots[0]] += 1


func _act(n: int) -> void:
	var fear := provinces(nation).size() / float(HEGEMONY)      # 玩家越強，各國越急著聯手反攻
	if rng.randf() > NATIONS[n].bold + 0.15 + fear * 0.35:
		return
	var spare := not threat.is_empty() or turn <= 3 or rng.randf() < 0.4 - fear * 0.35      # 這次不打玩家，免得每週都要防守
	var best := {}
	var best_s := 0.0
	for a: int in provinces(n):
		if garrison[a] < 2:
			continue
		for b: int in info(a).near:
			if owner[b] == n or owner[b] == nation and spare:
				continue
			var s := float(info(b).value) + (garrison[a] - _defence(b)) * 1.5 + rng.randf() * 4.0 + (fear * 4.0 if owner[b] == nation else 0.0)
			if s > best_s:
				best_s = s
				best = {"from": a, "to": b, "squads": garrison[a]}
	if best.is_empty():
		return
	var to: int = best.to
	if owner[to] == nation:
		best.squads = clampi(garrison[best.from] + int(fear > 0.5), 1, 4)
		threat = best
		return
	var odds := clampf(0.4 + 0.17 * (garrison[best.from] - garrison[to]) + (NATIONS[n].skill - NATIONS[owner[to]].skill) * 1.5
		+ (NATIONS[n].tier - NATIONS[owner[to]].tier) * 0.08 - (0.15 if info(to).capital else 0.0), 0.08, 0.8)
	garrison[best.from] -= 1
	if rng.randf() < odds:
		_advance(to, n, false)
	else:
		garrison[to] = maxi(1, garrison[to] - 1)


## 玩家的省份看起來有多難打
func _defence(i: int) -> int:
	return clampi(1 + (forces[Force.LAND][i] + forces[Force.AIR][i]) / 2, 1, 4) if mine(i) else garrison[i]


func _transfer(i: int, to: int, by_hand: bool) -> void:
	var from := owner[i]
	owner[i] = to
	garrison[i] = 1
	for kind in 3:                    # 佔領軍先進駐，海空軍要另外調
		forces[kind][i] = int(kind == Force.LAND or to != nation and (kind == Force.AIR or coastal(i)))
	if from == nation:
		for s in UNITS:
			if bases[s] == i:
				bases[s] = _refuge()
	siege[i] = 0
	siege_by[i] = -1
	news.append("%s攻佔%s的%s。" % [NATIONS[to].short, NATIONS[from].short, info(i).name])
	# 首都陷落：接壤的省份軍心動搖，各讓出一個階段
	if info(i).capital and info(i).nation == from:
		for j: int in info(i).near:
			if owner[j] == from and progress(j, to) + 1 < depth(j):
				_advance(j, to, false)
		news.append("%s首都陷落，周圍的省份軍心動搖。" % NATIONS[from].short)
	if provinces(from).is_empty():
		news.append("%s滅亡。" % NATIONS[from].name)


# ---------------------------------------------------------------- 存檔

func save() -> void:
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"version": 2, "hired": hired, "wins": wins, "forces": forces, "reserve": reserve, "shifts": shifts, "bases": bases, "moved": moved, "awacs": awacs, "strain": strain, "airship": airship, "airship_back": airship_back, "shadows": shadows, "nation": nation, "turn": turn, "funds": funds, "owner": owner, "garrison": garrison,
			"pool": pool, "siege": siege, "siege_by": siege_by, "siege_at": siege_at, "gear": gear, "lost": lost, "threat": threat, "news": news, "crowned": crowned, "rng": str(rng.state)}))


static func has_save() -> bool:
	return FileAccess.file_exists(SAVE)


static func erase() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


## 讀不懂的存檔回傳 null
static func load_save() -> Campaign:
	if not has_save():
		return null
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if not d is Dictionary or int(d.get("version", 0)) not in [1, 2] or d.owner.size() != WorldData.PROVINCES.size():
		return null
	var c := Campaign.new()
	c.nation = int(d.nation)
	c.turn = int(d.turn)
	c.funds = int(d.funds)
	for k: String in ["owner", "garrison", "gear", "lost"]:
		var a: Array[int] = []
		for x: float in d[k]:
			a.append(int(x))
		c.set(k, a)
	for x: float in d.pool:
		c.pool.append(x)
	for i in WorldData.PROVINCES.size():
		c._clear_siege()
		if d.has("siege"):
			c.siege[i] = int(d.siege[i])
			c.siege_by[i] = int(d.siege_by[i])
			c.siege_at[i] = int(d.siege_at[i])
	for k: String in d.threat:
		c.threat[k] = int(d.threat[k])
	for s: String in d.news:
		c.news.append(s)
	if int(d.version) == 1:          # 舊存檔：原本三支小隊都留著，再加入 ACE 隊
		c.hired = [1, 1, 1, 1, 0, 0, 0]
		c.wins = ACE_WINS[-1]
	else:
		for i in d.hired.size():
			c.hired[i] = int(d.hired[i])
		c.wins = int(d.wins)
	for x: float in d.get("shadows", SHADOWS):
		c.shadows.append(int(x))
	while c.gear.size() < UNITS:      # 舊存檔沒有後來加的單位
		c.gear.append(0)
	while c.lost.size() < UNITS:
		c.lost.append(0)
	c.airship = int(d.get("airship", 0))
	c.airship_back = int(d.get("airship_back", 0))
	c.awacs = int(d.get("awacs", 0))
	for n in NATIONS.size():
		c.strain.append(float(d.strain[n]) if d.has("strain") else 0.0)
	c._muster()
	if d.has("forces"):
		for kind in 3:
			for i in c.owner.size():
				c.forces[kind][i] = int(d.forces[kind][i])
		c.reserve = int(d.reserve)
		c.shifts = int(d.shifts)
		for s in d.bases.size():
			c.bases[s] = int(d.bases[s])
			c.moved[s] = int(d.moved[s])
	c.crowned = d.crowned
	c.rng.state = int(d.rng)
	return c
