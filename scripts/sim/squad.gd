class_name Squad
extends RefCounted
## 四機小隊。高塔只指派任務，怎麼執行由隊長決定（見 BattleSim._lead）。

## AIR 牽制敵機、STRIKE 攻擊機場、ESCORT 護航攻擊隊、WITHDRAW 撤退
enum Order { NONE, AIR, STRIKE, ESCORT, WITHDRAW, HOLD, AUTO }
## 玩家下的指令。怎麼執行（對空還是對地、打誰、護誰）由隊長依目標和戰況決定
enum Cmd { HOLD, ATTACK, COVER, WITHDRAW }
const CMD_NAMES := ["待命", "攻擊", "掩護", "撤退"]
var cmd := Cmd.ATTACK
var aim_ground: Ground    ## 玩家指定的地面目標
var aim_squad: Squad      ## 玩家指定的敵方小隊
var guard_ground: Ground  ## 指定掩護的部隊、船艦或大型機
var guard_squad: Squad    ## 指定掩護的小隊
var post := Vector3.ZERO  ## 待命的位置
var own_t := 0.0          ## 隊長自己改變作法的剩餘時間

var team := 0
var index := 0
var name := ""
var members: Array[Fighter] = []
var order := Order.NONE
var led_by: Fighter       ## 目前的隊長
var think := 0.0
var launch_at := -1.0     ## 敵方待命小隊的起飛時間，-1 = 已在空中
## 敵方小隊由敵軍指揮官分派：自由、攔截攻擊隊、圍攻一隊、守備、打大型目標、重整、牽制（保持距離纏住）、掩護據點、待命、撤退
enum Plan { FREE, INTERCEPT, HUNT, GUARD, BIG_GAME, REGROUP, PIN, SCREEN, STANDBY, PULL_OUT }
const PLAN_NAMES := ["自由交戰", "攔截攻擊隊", "圍攻", "守備基地", "攔截大型目標", "後撤重整", "牽制", "掩護", "待命", "撤退"]
var avoid: Squad          ## 指揮官交代要避開的對手
var plan := Plan.FREE
var focus: Squad          ## 圍攻的對象
var mark: Ground          ## 要打的轟炸機或空中戰艦
var held := false         ## 還沒輪到這一階段，先不登場
var hidden := false       ## 伏兵：現身前不顯示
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
