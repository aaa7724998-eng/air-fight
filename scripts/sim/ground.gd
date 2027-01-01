class_name Ground
extends RefCounted
## 地面與海上單位，也包含低空的直升機和無人機。任務目標（key）全毀就算達成；有武器的會還擊。

## 名稱、血量、命中半徑、移動速度、對空武器（SAM / AAA / 空）、對地射程、所在（land / sea / air）
const TYPES := {
	"RUNWAY": ["跑道", 100, 70, 0, "", 0, "land"], "HANGAR": ["機庫", 100, 28, 0, "", 0, "land"],
	"TOWER": ["塔台", 100, 26, 0, "", 0, "land"], "FUEL": ["油庫", 100, 30, 0, "", 0, "land"],
	"SAM": ["防空飛彈", 50, 26, 0, "SAM", 0, "land"], "AAA": ["防空砲", 50, 26, 0, "AAA", 0, "land"],
	"CRANE": ["起重機", 50, 28, 0, "", 0, "land"], "DEPOT": ["倉庫", 100, 40, 0, "", 0, "land"],
	"BUNKER": ["碉堡", 100, 22, 0, "", 800, "land"], "RADAR": ["雷達站", 50, 26, 0, "", 0, "land"],
	"POWER": ["電源", 100, 30, 0, "", 0, "land"], "RAILGUN": ["軌道砲", 200, 34, 0, "", 0, "land"],
	"SILO": ["發射井", 100, 28, 0, "", 0, "land"],
	"TANK": ["戰車", 50, 18, 17, "", 750, "land"], "SPAA": ["自走防空砲", 50, 18, 22, "AAA", 0, "land"],
	"TRUCK": ["補給車", 50, 18, 24, "", 0, "land"],
	"CARRIER": ["航空母艦", 250, 90, 6, "AAA", 0, "sea"], "DESTROYER": ["驅逐艦", 150, 55, 7, "SAM", 3600, "sea"],
	"BATTLESHIP": ["戰艦", 420, 80, 6, "AAA", 4600, "sea"],
	"CARGO": ["運輸艦", 100, 50, 0, "", 0, "sea"], "LANDER": ["登陸艇", 50, 24, 30, "", 0, "sea"],
	# 重點目標：活著時會給敵方加成，見 ASSETS
	"EWR": ["預警雷達", 150, 36, 0, "", 0, "land"], "JAMMER": ["電戰干擾車", 100, 28, 0, "", 0, "land"],
	"ABM": ["反飛彈陣地", 150, 40, 0, "", 0, "land"], "COMMAND": ["前進指揮所", 150, 45, 0, "", 0, "land"],
	"RAILAA": ["軌道高射砲", 200, 34, 0, "", 0, "land"], "FORTRESS": ["防空堡壘", 300, 40, 8, "SAM", 1000, "land"],
	"CRUISER": ["防空巡洋艦", 250, 75, 7, "SAM", 3600, "sea"], "EYE": ["敵方預警機", 150, 48, 150, "", 0, "air"],
	"BOMBER": ["轟炸機", 260, 40, 230, "", 0, "air"],
	"AIRSHIP": ["空中戰艦", 700, 110, 115, "", 0, "air"],
	"HELI": ["攻擊直升機", 50, 22, 35, "", 900, "air"], "DRONE": ["無人機", 12, 16, 62, "", 0, "air"],
}

## 重點目標：[給敵方的加成, 摧毀後的通報]
const ASSETS := {
	"ABM": ["攔截飛向主要目標的飛彈和炸彈", "反飛彈陣地摧毀！主要目標沒有掩護了！"],
	"CRUISER": ["替艦隊攔截飛彈，防空飛彈射程遠", "防空巡洋艦沉沒！艦隊失去飛彈防護！"],
	"EWR": ["防空武器看得更遠、裝填更快", "預警雷達摧毀！他們的防空瞎了一半！"],
	"JAMMER": ["我方鎖定距離大減，無法呼叫支援", "干擾消失！鎖定恢復，支援可以進場了！"],
	"COMMAND": ["敵機協同作戰，鎖定更快、火力更準", "指揮所摧毀！敵機開始各打各的！"],
	"RAILAA": ["遠距離狙擊飛機，登陸部隊無法靠近", "軌道高射砲沉默了！天空安全了！"],
	"FORTRESS": ["密集防空飛彈，登陸部隊無法靠近", "防空堡壘擊破！地面部隊可以前進了！"],
	"EYE": ["敵方飛彈射程增加，雲和天氣擋不住他們", "敵方預警機墜落！他們失去空中的眼睛！"],
}

var kind := ""
var name := ""
var team := 1
var key := false
var pos := Vector3.ZERO
var home := Vector3.ZERO
var goal := Vector3.ZERO  ## 移動的目的地
var moving := false
var heading := Vector3.FORWARD
var hp := 100.0
var radius := 26.0
var speed := 0.0
var weapon := ""
var reach := 0.0          ## 對地射程
var place := "land"
var cd := 0.0
var shot_cd := 0.0
var burst := 0
var power := 9.0          ## 對地火力
var line := 0             ## 地面推進時屬於第幾道防線
var gone := false         ## 已抵達目的地或逃離，不再出現
var full := 0.0           ## 滿血量，給介面畫剩餘血量
var asset := false        ## 重點目標
var charge := 0.0         ## 軌道砲充能的剩餘秒數


static func make(k: String) -> Ground:
	var g := Ground.new()
	var t: Array = TYPES[k]
	g.kind = k
	g.name = t[0]
	g.hp = t[1]
	g.radius = t[2]
	g.speed = t[3]
	g.weapon = t[4]
	g.reach = t[5]
	g.place = t[6]
	g.asset = ASSETS.has(k)
	g.power = {"DESTROYER": 16.0, "BATTLESHIP": 34.0}.get(k, 9.0)
	return g


func alive() -> bool:
	return hp > 0.0 and not gone


func vel() -> Vector3:
	return heading * speed if moving and alive() else Vector3.ZERO
