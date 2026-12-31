class_name Mission
extends RefCounted
## 一次攻擊機場的情報，以及軍力評估。

const BASES := ["北礁", "鹽岬", "灰石", "鐵灣", "長沙洲", "霧港", "斷崖", "白浪"]
const TIERS := [["舊式機", 0.8], ["主力機", 1.0], ["精銳機", 1.2]]

var base_name := "北礁"
var cap := 1              ## 已在空中巡邏的小隊數
var reserve := 1          ## 在機場待命、會陸續起飛的小隊數
var tier := 1
var skill := 0.55
var sam := 1
var aaa := 2
var kind := Theater.Kind.AIRFIELD
var style := ""           ## 這場的地形；空白 = 省份原本的地形
var stage := 0            ## 推進到第幾階段，換階段就換一張地圖
var defend := false       ## 防衛戰：沒有機場可打，把來犯的敵機趕走
var foe := ""             ## 敵國名稱
var climate := 0          ## 0 溫帶 1 沙漠 2 寒帶
var place := -1           ## 世界地圖上的省份，決定戰場地形
var gears: Array = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0]     ## 我方各小隊的機體等級
var shadows: Array = []   ## 敵方前幾隊是 SHADOW：各隊的起始編號，例如 [22, 101]
var allies := 0           ## 我方正規空軍架數
var foes := 0             ## 敵方正規空軍架數
var tanks := 10            ## 地面推進時我方戰車數
var fortify := 0          ## 防守時當地陸軍，讓防線更耐打
var fleet := 0            ## 附近的我方海軍，開戰前先砲擊沿海目標
## 簡報上寫的數字，可能和實際不同；空白表示完全正確
var intel := {}
var boss := -1            ## 敵方王牌屬於哪一國，-1 = 沒有
var weather := "clear"
var night := false
var other_front := {}     ## 同時告急的另一省 {"to", "name"}
var waves := []           ## 從地圖鄰省趕來的正規軍 {"team", "t", "from", "nation"}
var twist := ""           ## 突發狀況：ambush 伏兵、shadow、flak 隱藏防空、airship 敵方戰艦、allies 友軍來援、jam 通訊干擾
var crowd := 12           ## 正規空軍的上限，也決定地面部隊的規模
var support := 2          ## 可以呼叫幾次空中支援
var airship := 0          ## 空中戰艦等級，0 = 沒來
var awacs := 0            ## 預警機等級，0 = 沒有
var aces := 4             ## ACE 隊目前有幾個人


## 戰場規模設定：正規空軍每邊最多幾架
const CROWDS := [8, 12, 16]
const CROWD_NAMES := ["普通", "大型", "超大型"]
static var crowd_setting := 12
const ACE_POWER := 450.0
const TOP_SHADOW := 22


static func generate(rng: RandomNumberGenerator, level: int) -> Mission:
	var m := Mission.new()
	m.base_name = BASES[rng.randi() % BASES.size()]
	# level 0 弱、1 相當、2 強
	m.cap = [1, 1 + rng.randi() % 2, 2][level]
	m.reserve = [rng.randi() % 2, rng.randi() % 2, 1][level]
	m.tier = [rng.randi() % 2, 1, 1 + rng.randi() % 2][level]
	m.skill = snappedf([0.45, 0.52, 0.58][level] + rng.randf_range(-0.04, 0.04), 0.01)
	m.sam = [rng.randi() % 2, 1 + rng.randi() % 2, 2 + rng.randi() % 2][level]
	m.aaa = [1, 2, 3][level]
	return m


## 情報的可信度；預警機能提高
func trust() -> float:
	return minf(0.62 + 0.12 * awacs, 0.95)


## 決定簡報哪裡寫錯。實際的敵情不變，只有玩家看到的數字會錯
func muddle(r: RandomNumberGenerator) -> void:
	if r.randf() < trust():
		return
	for k: String in [["reserve"], ["sam", "aaa"], ["cap"], ["reserve", "sam"]][r.randi() % 4]:
		var real: int = get(k)
		intel[k] = maxi(1 if k == "cap" else 0, real + (-1 if real > 0 and r.randf() < 0.7 else 1))
	if not shadows.is_empty() and r.randf() < 0.5:
		intel["shadows"] = true          # 沒偵查到 SHADOW


func seen(k: String) -> int:
	return intel.get(k, get(k))


## 抽突發狀況
func surprise(r: RandomNumberGenerator, late: bool, shadow_foe := false) -> void:
	if r.randf() > 0.7:
		return
	var pool := ["jam", "allies"]
	if cap + reserve <= 3:
		pool.append_array(["ambush", "ambush"])
		if shadow_foe:
			pool.append("shadow")
	if not defend and kind not in [Theater.Kind.FLEET, Theater.Kind.CONVOY]:
		pool.append_array(["flak", "flak"])
	if late:
		pool.append_array(["airship", "airship"])
	twist = pool[r.randi() % pool.size()]


func title() -> String:
	return Theater.INFO[kind][0]


## 目標在無線電和介面上的稱呼
func word() -> String:
	return Theater.INFO[kind][1]


func help() -> String:
	return Theater.INFO[kind][2]


## 有沒有地面目標可打（單純的空襲沒有）
func has_targets() -> bool:
	return kind != Theater.Kind.AIR_RAID


func gear() -> float:
	return TIERS[tier][1]


## 單機戰力。平均的飛行員開主力機約為 100
static func power(skill_value: float, evade: float, gear_value: float) -> float:
	return 100.0 * gear_value * gear_value * (0.35 + 0.65 * (skill_value + evade))


## 敵方空中戰力；待命小隊來得晚，跑道被炸就來不了，所以打折
func air_power() -> float:
	var s := 0.0
	for i in cap + reserve:
		var each := power(skill, skill, gear())
		if i < shadows.size():
			var k := shadow_rank(shadows[i])
			each = power(shadow_skill(k), shadow_skill(k), shadow_gear(k)) * (1.5 if shadows[i] == TOP_SHADOW else 1.0)
		s += 4.0 * each * (1.0 if i < cap else 0.6)
	return s


## SHADOW 的實力（0~1）：22 最強，三位數越大越弱
static func shadow_rank(number: int) -> float:
	return 1.0 if number == TOP_SHADOW else clampf(0.92 - (number - 23) / 500.0 * 0.6, 0.3, 0.92)


static func shadow_skill(rank: float) -> float:
	return lerpf(0.55, 0.92, rank)


static func shadow_gear(rank: float) -> float:
	return lerpf(1.05, 1.35, rank)


## 「SHADOW 22 編隊、SHADOW 101 編隊」
func shadow_text() -> String:
	if intel.has("shadows"):
		return ""
	return "、".join(shadows.map(func(n: int) -> String: return "SHADOW %d 編隊" % n))


func ground_power() -> float:
	return sam * 60.0 + aaa * 25.0


func squad_power(index: int) -> float:
	var s := 0.0
	if index == BattleSim.ACE_SQUAD:
		return ACE_POWER * aces
	for p: Dictionary in BattleSim.ROSTER[index]:
		s += power(p.skill + BattleSim.AWACS_SKILL * awacs, p.evasion + BattleSim.AWACS_SKILL * awacs, gears[index])
	return s


## 預估成功率。係數由 tests/run_campaign.sh 的大量模擬擬合而來
func predict(raw: Array) -> float:
	var roles := resolve(raw)
	if defend:
		var hold := clampf(_logit(HOLD, features(roles).slice(0, 1)), 0.02, 0.98)
		if with_aces(roles):      # ACE 隊不會輸，只怕人手太少、顧不到整條防線
			hold = maxf(hold, clampf(1.5 - 0.32 * cap / aces, 0.1, 0.98) if cap > aces * 2 else 0.95)
		return hold
	if with_aces(roles):
		return 0.98
	if Squad.Order.STRIKE not in roles:
		return 0.02           # 沒人帶對地飛彈，只能靠機砲掃射
	return clampf(_logit(FIT, features(roles)), 0.02, 0.98)


## 預估損失幾架（被擊落，含跳傘獲救）
func predict_loss(raw: Array) -> float:
	var roles := resolve(raw)
	var going := range(roles.size()).filter(func(i: int) -> bool: return i != BattleSim.ACE_SQUAD and roles[i] != Squad.Order.NONE).size()      # ACE 隊不會有損失
	if defend:
		return _logit(HOLD_LOSS, features(roles).slice(0, 1)) * going * 4.0
	return _logit(LOSS, features(roles)) * going * 4.0


## 「攻擊」和「待命」換算成擬合時用的任務：重錘、信天翁對地，ACE 補缺，其他對空
func resolve(raw: Array) -> Array:
	var out := raw.duplicate()
	for i in out.size():
		if out[i] == Squad.Order.HOLD:
			out[i] = Squad.Order.AIR
		elif out[i] == Squad.Order.AUTO:
			out[i] = Squad.Order.STRIKE if i in [BattleSim.HEAVY_SQUAD, BattleSim.NAVAL_SQUAD] and has_targets() else Squad.Order.AIR
	if has_targets() and Squad.Order.STRIKE not in out:
		for i: int in [BattleSim.ACE_SQUAD, 1, 0, 2]:
			if i < out.size() and out[i] == Squad.Order.AIR and raw[i] == Squad.Order.AUTO:
				out[i] = Squad.Order.STRIKE
				break
	return out


func with_aces(roles: Array) -> bool:
	return roles.size() > BattleSim.ACE_SQUAD and roles[BattleSim.ACE_SQUAD] != Squad.Order.NONE and aces > 0


static func _logit(w: Array, x: Array[float]) -> float:
	var z: float = w[0]
	for i in x.size():
		z += w[i + 1] * x[i]
	return 1.0 / (1.0 + exp(-z))


## 防衛戰只看軍力比
const HOLD := [0.21, 5.82]
const HOLD_LOSS := [0.27, -4.88]
const FIT := [-5.7, 3.68, 2.89, 2.75, 2.72, 1.27]
const LOSS := [2.62, -2.56, -0.87, -1.81, -1.41, -0.35]


## [ln(我方總空戰力 / 敵方總戰力), 對地小隊數, 牽制小隊數, 護航小隊數, 牽制與護航是否都有]
func features(roles: Array) -> Array[float]:
	var mine := 1.0
	for i in roles.size():
		if roles[i] != Squad.Order.NONE:
			mine += squad_power(i)
	var strike := float(roles.count(Squad.Order.STRIKE))
	var air := float(roles.count(Squad.Order.AIR))
	var escort := float(roles.count(Squad.Order.ESCORT))
	return [log(mine / (air_power() + ground_power())), strike, air, escort, minf(minf(air, escort), 1.0)]


func enemy_power() -> int:
	return roundi(air_power() + ground_power())


func our_power(roles: Array) -> int:
	var s := 0.0
	for i in roles.size():
		if roles[i] != Squad.Order.NONE:
			s += squad_power(i)
	return roundi(s)


func pilots() -> String:
	return "新手" if skill < 0.5 else ("普通" if skill < 0.6 else "老練")
