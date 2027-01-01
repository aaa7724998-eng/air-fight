class_name Fighter
extends RefCounted
## 單架戰機的狀態。只存資料，行為都在 BattleSim。

enum State { ATTACK, DEFEND, EVADE, COVER, PANIC, RETREAT, STRIKE }
enum Fate { FLYING, WITHDRAWN, EJECTED, KIA, HANGAR }

var id := 0
var team := 0            ## 0 = 我方, 1 = 敵方
var flight := 0          ## 第幾個小隊
var slot := 0            ## 小隊內 0~3，對應 1~4 號機
var callsign := ""       ## 小隊呼號加編號，例如「蒼鷺2」
var nick := ""           ## 綽號，隊友私下用
var persona := ""        ## 對應無線電台詞的個性
var tag := ""
var voice := ""          ## ACE 隊員的專屬台詞（見 AceLines）
var quiet := false       ## 從不主動開口，隊友問話才答「是」或「不是」

# 能力 (0~1)
var skill := 0.5
var evasion := 0.5
var composure := 0.5
var aggression := 0.5
var obedience := 1.0

var max_hp := 100.0
var hp := 100.0
var missiles := 4
var agm := 0             ## 對地飛彈
var gear := 1.0          ## 機體等級，影響瞄準、閃避、推力
## 空戰機動：急轉、亂晃、剪刀、桶滾、減速桶滾、破 S、英麥曼
enum Move { NONE, BREAK, JINK, SCISSORS, BARREL, BRAKE, SPLIT_S, LOOP, COBRA, KULBIT, J_TURN }
const MOVE_NAMES := ["", "急轉", "蛇行", "剪刀機動", "桶滾", "減速翻滾", "破 S", "英麥曼", "眼鏡蛇", "庫爾比特", "J 轉彎"]
var move := Move.NONE
var move_t := 0.0        ## 已進行秒數
var move_len := 0.0
var move_cd := 0.0
var move_side := 1.0
var move_ref := Vector3.FORWARD   ## 開始時的航向
var move_power := 1.0    ## 做得多到位，影響轉彎率
## ACE 隊員的專長，機體性能也照專長調過：護衛、搶攻、狙擊
enum Job { NONE, GUARD, STRIKER, SNIPER }
const JOB_NAMES := ["", "護衛", "搶攻", "狙擊"]
var job := Job.NONE
var job_cd := 6.0        ## 專長能力的冷卻
var charge_t := 0.0      ## 節拍衝刺的剩餘秒數
var special := 0         ## 王牌的特殊飛彈種類（Missile.Kind），0 = 沒有
var special_cd := 8.0
var boss := 0            ## 各國王牌：1 日晷、2 鐵冬、3 白后、4 信風、5 獨眼鯊；0 = 不是
var npc := false         ## 正規空軍：不歸玩家指揮，不算進勝負，數量多、技術差
var wind := false        ## ACE 隊：轉得更緊、更會閃，但一樣有慣性、會被擊落；飛行員一定生還
var prime := false       ## ACE1：全世界最強，連 SHADOW 22 也贏不了他
var rearm_t := 0.0
var shadow := 0          ## SHADOW 的編號，越小越強；0 = 不是 SHADOW
var drift := false       ## SHADOW 22：飛法和 ACE 隊同級，但會被擊落
var dodge_cd := 0.0
var pressure := 0.0      ## SHADOW 22 被 ACE1 緊咬的累積秒數
var tired_t := 0.0       ## 體力透支、露出破綻的剩餘秒數
var hunter := false       ## 專追玩家座機的截擊機
var manned := false       ## 玩家坐在後座：武器、熱焰彈、干擾由玩家操作，燕子負責飛
var call_t := 0.0         ## 後座喊的閃避方向，剩餘秒數
var call_dir := Vector3.ZERO
var resupply := false    ## 彈藥用完，正飛回後方補彈
var hidden_t := 0.0      ## 剛在雲裡，還沒被重新看見的剩餘秒數
var shy_t := 0.0         ## 剛被防空逼退，短時間內不會再被逼退一次
var stagger_t := 0.0     ## ACE 被 SHADOW 22 逼退的剩餘秒數，期間無法開火
var sweep := 0.0         ## 可變翼：0 全展開，1 收成三角形
var inert := false       ## 有慣性：機頭先動，航跡慢慢跟上
var track := Vector3.FORWARD
var spin := Vector3.ZERO ## 機頭的角速度
var power := 0.8         ## 引擎實際推力，跟著油門慢慢變
var flip := 0.0          ## 庫爾比特已翻過的角度
var lift := 0.0          ## 目前實際建立起來的升力（0~1），會慢半拍跟上攻角
var stick := Vector3.ZERO ## 操縱面：x 滾轉（正 = 右滾）、y 俯仰（正 = 拉）、z 偏航（正 = 右）
var why_foe: Fighter     ## 為了誰做這個機動
var why_missile: Missile ## 或是為了躲哪一枚飛彈
var why := ""            ## 這個機動想達成什麼，給鏡頭字幕用
var roll_v := 0.0        ## 目前滾轉角速度
var dodged := -1         ## 已經對哪一枚飛彈做過最後閃避
var dodge_at := 0.0      ## 這枚飛彈打算在命中前幾秒閃
var dodge_at_id := -1
var pass_t := 0.0        ## 交錯轉彎的剩餘時間
var pass_side := 1.0
var tilt := 0.0          ## 纏鬥時偏好的高低
var tilt_t := 0.0
var seen_speed := 0.0    ## 我以為對方現在多快；對方突然減速時會慢半拍才發現
var seen_who: Fighter
var goal: Ground         ## 正在攻擊的地面目標
var egress_t := 0.0      ## 投彈後拉開的剩餘時間
var flares := 3
var stress := 0.0
var fate := Fate.FLYING

var pos := Vector3.ZERO
var basis := Basis.IDENTITY
var speed := 380.0
var accel := 0.0         ## 目前加減速，給介面顯示能量趨勢
var throttle := 1.0
var prev_pos := Vector3.ZERO
var prev_basis := Basis.IDENTITY

var state := State.ATTACK
var target: Fighter
var ward: Fighter        ## 隊長派我去救誰
var ward_t := 0.0
var covered_t := 0.0     ## 有人來救我的剩餘時間
var squad: Squad
var threat: Fighter      ## 誰咬住我

var think := 0.0
var lock := 0.0
var missile_cd := 0.0
var gun_cd := 0.0
var flare_cd := 0.0
var jink_t := 0.0
var jink := Vector3.ZERO
var panic_t := 0.0
var defend_t := 0.0
var extend_t := 0.0      ## 放掉急轉、補回速度的剩餘時間
var burst_t := 0.0
var turn_accel := Vector3.ZERO  ## 目前的速度變化，射手用來預判
var aim_err := Vector3.ZERO     ## 瞄準誤差（弧度），技術越差越大
var firing := false

var kills := 0
var prey := 0            ## 擊落的正規軍數，給王牌屠殺戰績用
var saves := 0
var saved_by: Fighter


func flying() -> bool:
	return fate == Fate.FLYING


func fwd() -> Vector3:
	return -basis.z


func vel() -> Vector3:
	return track * speed if inert else fwd() * speed


## 飛行方向。有慣性時和機頭方向不同，兩者的夾角就是攻角
func path() -> Vector3:
	return track if inert else fwd()


## 總能量（動能 + 位能），以開場的 380 m/s、3000 公尺為 1
func energy() -> float:
	return (speed * speed * 0.5 + 17.0 * pos.y) / 123200.0


func aoa() -> float:
	return fwd().angle_to(track) if inert else 0.0


## 目前是否有立即危險（給介面和鏡頭用）
func in_danger() -> bool:
	return threat != null or state == State.EVADE
