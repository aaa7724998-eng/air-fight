class_name Squad
extends RefCounted
## 四機小隊。高塔只指派任務，怎麼執行由隊長決定（見 BattleSim._lead）。

## AIR 牽制敵機、STRIKE 攻擊機場、ESCORT 護航攻擊隊、WITHDRAW 撤退
enum Order { NONE, AIR, STRIKE, ESCORT, WITHDRAW }

var team := 0
var index := 0
var name := ""
var members: Array[Fighter] = []
var order := Order.NONE
var led_by: Fighter       ## 目前的隊長
var think := 0.0
var launch_at := -1.0     ## 敵方待命小隊的起飛時間，-1 = 已在空中
var strafe := false       ## 對地飛彈用完後，玩家仍要求用機砲掃射


func active() -> Array[Fighter]:
	return members.filter(func(f: Fighter) -> bool: return f.flying())


## 還在作戰的成員（不含正在脫離的）
func fighting() -> Array[Fighter]:
	return members.filter(func(f: Fighter) -> bool: return f.flying() and f.state != Fighter.State.RETREAT)


## 編號最前面、還在作戰的人就是隊長
func leader() -> Fighter:
	var f := fighting()
	return null if f.is_empty() else f[0]


func agm() -> int:
	var n := 0
	for f in fighting():
		n += f.agm
	return n


func centre() -> Vector3:
	var a := active()
	var p := Vector3.ZERO
	for f in a:
		p += f.pos / a.size()
	return p
