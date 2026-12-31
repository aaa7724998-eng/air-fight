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
	"BOMBER": ["轟炸機", 180, 40, 230, "", 0, "air"],
	"AIRSHIP": ["空中戰艦", 700, 110, 115, "", 0, "air"],
	"HELI": ["攻擊直升機", 50, 22, 35, "", 900, "air"], "DRONE": ["無人機", 12, 16, 62, "", 0, "air"],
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
	g.power = {"DESTROYER": 16.0, "BATTLESHIP": 34.0}.get(k, 9.0)
	return g


func alive() -> bool:
	return hp > 0.0 and not gone


func vel() -> Vector3:
	return heading * speed if moving and alive() else Vector3.ZERO
