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


func gear() -> float:
	return TIERS[tier][1]


## 單機戰力。平均的飛行員開主力機約為 100
static func power(skill_value: float, evade: float, gear_value: float) -> float:
	return 100.0 * gear_value * gear_value * (0.35 + 0.65 * (skill_value + evade))


## 敵方空中戰力；待命小隊來得晚，跑道被炸就來不了，所以打折
func air_power() -> float:
	return 4.0 * power(skill, skill, gear()) * (cap + reserve * 0.6)


func ground_power() -> float:
	return sam * 60.0 + aaa * 25.0


static func squad_power(index: int) -> float:
	var s := 0.0
	for p: Dictionary in BattleSim.ROSTER[index]:
		s += power(p.skill, p.evasion, 1.0)
	return s


## 預估成功率。係數由 tests/run_campaign.sh 的大量模擬擬合而來
func predict(roles: Array) -> float:
	if Squad.Order.STRIKE not in roles:
		return 0.02           # 沒人帶對地飛彈，只能靠機砲掃射
	return clampf(_logit(FIT, features(roles)), 0.02, 0.98)


## 預估損失幾架（被擊落，含跳傘獲救）
func predict_loss(roles: Array) -> float:
	var going := roles.filter(func(o: int) -> bool: return o != Squad.Order.NONE).size()
	return _logit(LOSS, features(roles)) * going * 4.0


static func _logit(w: Array, x: Array[float]) -> float:
	var z: float = w[0]
	for i in x.size():
		z += w[i + 1] * x[i]
	return 1.0 / (1.0 + exp(-z))


const FIT := [-3.82, 4.94, 1.63, 1.08, 1.34, 1.59]
const LOSS := [1.59, -3.42, -0.04, -1.06, -1.03, -0.45]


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


static func our_power(roles: Array) -> int:
	var s := 0.0
	for i in roles.size():
		if roles[i] != Squad.Order.NONE:
			s += squad_power(i)
	return roundi(s)


func pilots() -> String:
	return "新手" if skill < 0.5 else ("普通" if skill < 0.6 else "老練")
