class_name Squad
extends RefCounted
## 四機小隊。高塔只對小隊下令，細節由隊長分配（見 BattleSim._lead）。

enum Order { NONE, ATTACK, SUPPORT, WITHDRAW }

var team := 0
var index := 0
var name := ""
var members: Array[Fighter] = []
var order := Order.NONE
var other: Squad          ## 攻擊的敵隊或支援的友隊
var boost_t := 0.0        ## 剛接到命令的協同加成剩餘秒數
var prime: Fighter        ## 隊長指定優先攻擊的敵機
var led_by: Fighter       ## 目前的隊長
var think := 0.0


func active() -> Array[Fighter]:
	return members.filter(func(f: Fighter) -> bool: return f.flying())


## 還在作戰的成員（不含正在脫離的）
func fighting() -> Array[Fighter]:
	return members.filter(func(f: Fighter) -> bool: return f.flying() and f.state != Fighter.State.RETREAT)


## 編號最前面、還在作戰的人就是隊長
func leader() -> Fighter:
	var f := fighting()
	return null if f.is_empty() else f[0]


func centre() -> Vector3:
	var a := active()
	var p := Vector3.ZERO
	for f in a:
		p += f.pos / a.size()
	return p
