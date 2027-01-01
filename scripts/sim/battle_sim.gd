class_name BattleSim
extends RefCounted
## 小隊對小隊的空戰模擬。不依賴場景樹，可以無畫面大量執行來調平衡。

const ARENA := 17000.0
const CEILING := 9500.0
const TIME_LIMIT := 600.0
const DEFEND_TIME := 240.0
const ICBM_TIME := 420.0         ## 洲際飛彈倒數
const REQUEST_TIME := 55.0
## 天氣對鎖定與防空射程的影響
const SIGHT := {"clear": 1.0, "cloud": 1.0, "rain": 0.8, "storm": 0.62, "fog": 0.5, "snow": 0.7}
const REARM_LINE := 10500.0       ## 飛回這條線以南就能補彈
const AFTER_TIME := 300.0        ## 目標達成後最多再打幾秒
const FRONT_DAMAGE := 0.12       ## 每架沒被纏住的敵機每秒對防線的傷害

# 飛行模型（公尺、秒）。改這幾個數字就能調整能量感
const GRAVITY := 17.0          ## 位能與動能互換的比例，比現實的 9.8 誇張
const THRUST := 64.0           ## 全推力加速度
const TOP_SPEED := 470.0       ## 全推力平飛極速
const DRAG := THRUST / (TOP_SPEED * TOP_SPEED)
const CORNER_SPEED := 275.0    ## 轉彎率最高的速度；更快或更慢都轉不動
const ROLL_RATE := 3.2          ## 滾轉率上限（弧度/秒）
## 有慣性的飛行另外用一組推力與急轉代價：全力轉彎撐不久，要用高度換速度，會越打越低
const THRUST_REAL := 42.0
const TURN_COST_REAL := 90.0
const AOA_MAX := 0.3            ## 正常飛行的攻角上限（弧度）
const PITCH_RATE := 1.45         ## 機頭俯仰速度上限
const PITCH_ACCEL := 4.6
const YAW_RATE := 0.45           ## 方向舵只能小幅修正，大角度要靠滾轉加拉桿
const PUSH_SHARE := 0.4          ## 推桿（負 G）只有拉桿的四成
const LIFT_LAG := 0.3            ## 機頭動了之後，航跡隔多久才跟上：越大越有重量感
const ROLL_ACCEL := 7.0
const TURN_RATE := 0.78        ## 最佳速度下的轉彎率（弧度/秒）
const TURN_COST := 68        ## 全力轉彎時每秒損失的速度
const STALL_SPEED := 135.0
const LOW_ENERGY := 205.0

const MISSILE_SPEED := 980.0
const SEEKER_LAG := 0.55
const MISSILE_CLOSE := 1300.0     ## 進到這個距離內，飛彈越來越來不及修正
const MISSILE_TURN := 0.74        ## 遠處夠靈活，靠近後就來不及修正
const MISSILE_RANGE := 7000.0
const MISSILE_LIFE := 15.0
const GUN_RANGE := 1500.0
const MUZZLE_SPEED := 1100.0      ## 子彈相對於飛機的初速
const GUN_INTERVAL := 0.05
const GUN_DAMAGE := 4.0
const HIT_RADIUS := 7.5
const KIA_CHANCE := 0.08         ## 被擊落時來不及跳傘的機率；陣亡要少見才有份量
const MISSILE_DAMAGE := 52.0     ## 滿血 100，兩發擊落
const INGRESS := Vector3(7600, 1300, -2600)   ## 攻擊隊的側翼航點
const AGM_DAMAGE := 50.0
const AGM_RANGE := 5000.0
const COVER_RANGE := 1100.0      ## 防空武器能掩護多遠的友軍
const SAM_RANGE := 9500.0
const AAA_RANGE := 2800.0

## 空中支援：轟炸機編隊沿目標投彈；遠程飛彈從戰場外齊射敵機
enum Support { BOMB, MISSILES }
const SUPPORT_DELAY := [3.0, 5.0]      ## 呼叫後幾秒進場
const AWACS_SKILL := 0.05       ## 預警機每一級給全隊的技術與閃避加成
const AWACS_RANGE := 0.12       ## 每一級增加的飛彈射程
const AIRSHIP_HP := 700.0
const AIRSHIP_HEIGHT := 1900.0
const AIRSHIP_WEAR := 2.2       ## 每架靠近的敵機每秒造成的損傷
const SUPPORT_WAIT := 25.0             ## 兩次呼叫之間的間隔
const BOMBS_EACH := 6
const BOMB_LANE := 330.0
const BOMBER_HEIGHT := 1000.0
const BOMB_RADIUS := 170.0
const BOMB_DAMAGE := 100.0
const SALVO := 8

enum Result { ONGOING, WIN, LOSE, DRAW }

const ALLY_FLIGHTS := ["蒼鷺", "白鷗", "夜鷹", "ACE", "重錘", "信天翁"]
const ACE_SQUAD := 3
const HEAVY_SQUAD := 4           ## 打擊機：耐打、對地飛彈多，空戰較弱
const NAVAL_SQUAD := 5           ## 艦載機：專剋軍艦
const MAX_SORTIE := 4            ## 一場最多幾隊精英出擊
const NAVAL_BONUS := 3.0
const HEAVY_BONUS := 2.0
const HUNTERS := 30             ## 專門追玩家座機的截擊機
const REGULAR := 10              ## 正規空軍的小隊編號從這裡開始
# ACE 隊的飛行：動作和一般戰機一樣是「先滾轉、再拉桿、畫弧線」，才看得懂；差別在轉得更緊、不掉速、不受重力影響
const WIND_TURN := 1.5         ## 轉彎能力是一般戰機的幾倍
const WIND_PITCH := 2.5         ## 機頭俯仰速度上限
const WIND_THRUST := 95.0
const WIND_TOP := 470.0
const WIND_AOA := 0.42
# 燕子專屬的可變翼空優戰機「夜燕」：更快、飛彈更多、鎖定和裝填更快
const PRIME_TOP := 500.0
const PRIME_MISSILES := 12
const PRIME_REARM := 7.0
## ACE 隊員的機體，依 Fighter.Job： 極速、轉彎、加速、受傷係數、血量、雷達距離
const JOB_TOP := [470.0, 440.0, 535.0, 480.0]
const JOB_TURN := [1.0, 1.0, 1.12, 0.78]
const JOB_THRUST := [95.0, 80.0, 150.0, 90.0]
const JOB_ARMOR := [0.58, 0.3, 0.52, 0.48]
const JOB_HP := [100.0, 170.0, 95.0, 110.0]
const JOB_SIGHT := [1.0, 1.0, 1.0, 1.6]
const TIRE_TIME := 10.0         ## 被 ACE1 緊咬這麼久，SHADOW 22 就會露出破綻
const WIND_REARM := 12.0        ## 幾秒補一發飛彈
const ENEMY_FLIGHTS := ["赤蠍", "黑蟒", "灰狼", "血隼"]
## 每個小隊的 1~4 號機。nick 是隊友之間私下叫的綽號
const ROSTER := [[
	{"nick": "鐵砧", "persona": "vet", "tag": "老鳥", "skill": 0.62, "evasion": 0.65,
		"composure": 0.95, "aggression": 0.5, "obedience": 1.0},
	{"nick": "麻雀", "persona": "rookie", "tag": "菜鳥", "skill": 0.4, "evasion": 0.42,
		"composure": 0.25, "aggression": 0.45, "obedience": 1.0},
	{"nick": "鬼牌", "persona": "ace", "tag": "狂人", "skill": 0.8, "evasion": 0.55,
		"composure": 0.75, "aggression": 0.95, "obedience": 0.45},
	{"nick": "燈塔", "persona": "care", "tag": "老媽子", "skill": 0.52, "evasion": 0.55,
		"composure": 0.7, "aggression": 0.4, "obedience": 1.0},
], [
	{"nick": "野狗", "persona": "ace", "tag": "狂人", "skill": 0.74, "evasion": 0.6,
		"composure": 0.7, "aggression": 0.9, "obedience": 0.6},
	{"nick": "郵差", "persona": "care", "tag": "老好人", "skill": 0.55, "evasion": 0.55,
		"composure": 0.75, "aggression": 0.4, "obedience": 1.0},
	{"nick": "汽水", "persona": "rookie", "tag": "菜鳥", "skill": 0.45, "evasion": 0.45,
		"composure": 0.35, "aggression": 0.6, "obedience": 1.0},
	{"nick": "算盤", "persona": "vet", "tag": "老鳥", "skill": 0.58, "evasion": 0.62,
		"composure": 0.9, "aggression": 0.45, "obedience": 1.0},
], [
	{"nick": "掌櫃", "persona": "care", "tag": "老好人", "skill": 0.58, "evasion": 0.62,
		"composure": 0.85, "aggression": 0.4, "obedience": 1.0},
	{"nick": "小刀", "persona": "ace", "tag": "狂人", "skill": 0.72, "evasion": 0.55,
		"composure": 0.7, "aggression": 0.85, "obedience": 0.6},
	{"nick": "羅盤", "persona": "vet", "tag": "老鳥", "skill": 0.6, "evasion": 0.6,
		"composure": 0.9, "aggression": 0.5, "obedience": 1.0},
	{"nick": "豆花", "persona": "rookie", "tag": "菜鳥", "skill": 0.42, "evasion": 0.45,
		"composure": 0.3, "aggression": 0.45, "obedience": 1.0},
], [
	{"nick": "燕子", "persona": "ace", "tag": "王牌", "quiet": true, "skill": 0.95, "evasion": 0.95,
		"composure": 1.0, "aggression": 0.95, "obedience": 1.0},
	{"nick": "雨傘", "persona": "care", "tag": "副隊長", "voice": "umbrella", "skill": 0.9, "evasion": 0.95,
		"composure": 1.0, "aggression": 0.6, "obedience": 1.0},
	{"nick": "節拍", "persona": "ace", "tag": "賭徒", "voice": "beat", "skill": 0.92, "evasion": 0.95,
		"composure": 1.0, "aggression": 0.8, "obedience": 1.0},
	{"nick": "紙鶴", "persona": "vet", "tag": "天才", "voice": "crane", "skill": 0.95, "evasion": 0.95,
		"composure": 1.0, "aggression": 0.7, "obedience": 1.0},
], [
	{"nick": "水泥", "persona": "vet", "tag": "老工頭", "skill": 0.5, "evasion": 0.45,
		"composure": 0.95, "aggression": 0.5, "obedience": 1.0},
	{"nick": "推土機", "persona": "ace", "tag": "暴脾氣", "skill": 0.55, "evasion": 0.4,
		"composure": 0.8, "aggression": 0.9, "obedience": 0.7},
	{"nick": "棉被", "persona": "care", "tag": "老好人", "skill": 0.48, "evasion": 0.48,
		"composure": 0.85, "aggression": 0.4, "obedience": 1.0},
	{"nick": "螺絲", "persona": "rookie", "tag": "菜鳥", "skill": 0.42, "evasion": 0.42,
		"composure": 0.45, "aggression": 0.5, "obedience": 1.0},
], [
	{"nick": "船長", "persona": "vet", "tag": "老水手", "skill": 0.64, "evasion": 0.62,
		"composure": 0.92, "aggression": 0.55, "obedience": 1.0},
	{"nick": "海鹽", "persona": "care", "tag": "老好人", "skill": 0.58, "evasion": 0.6,
		"composure": 0.8, "aggression": 0.45, "obedience": 1.0},
	{"nick": "浪花", "persona": "ace", "tag": "狂人", "skill": 0.72, "evasion": 0.6,
		"composure": 0.75, "aggression": 0.85, "obedience": 0.65},
	{"nick": "漁網", "persona": "rookie", "tag": "菜鳥", "skill": 0.46, "evasion": 0.48,
		"composure": 0.4, "aggression": 0.5, "obedience": 1.0},
]]

var rng := RandomNumberGenerator.new()
var fighters: Array[Fighter] = []
var missiles: Array[Missile] = []
var bullets: Array[Bullet] = []
var events: Array[Dictionary] = []   ## 每步累積，由外部呼叫 drain() 取走
var time := 0.0
var mission: Mission
var grounds: Array[Ground] = []
var is_duel := false
var new_chase := true          ## 新版追擊：搶對方尾後，不再反覆對衝
var armed := true              ## 測試場可關掉武器，只看飛行
var front := 100.0             ## 防衛戰的防線；沒被纏住的敵機會一直打它，歸零就失守
var arrived := 0               ## 抵達目的地的我方戰車
var escaped := 0               ## 逃掉的補給車
var rail_aim := Vector3.ZERO   ## 軌道砲瞄準的位置
var _rail_target: Fighter
var support := 0               ## 剩餘的支援次數
var support_cd := 0.0
var _sent_home := false
var salvo_marks: Array = []      ## 飛彈齊射鎖定的敵機，給介面標示
var salvo_hits := 0
var _salvo_left := 0
var _tick := 0
var _views := {}               ## 視線快取：兩個單位的組合 -> [到期時間, 看不看得到]
var _inbound: Array[Dictionary] = []   ## 正在路上的支援
var phase := 0                 ## 0 摧毀目標、1 部隊進佔、2 達成
var _sight := 1.0
var _phase_t := 0.0
var seat: Fighter              ## 玩家坐在誰的後座；null = 沒有副駕
var crew: SeatOps               ## 後座的武器與互動
var op: Operation               ## 這場的一連串作戰命令
var entry := Vector3.BACK       ## 我方從哪個方向進場（戰場中心指向外側）
var turret_dir := Vector3.BACK ## 以下給畫面用：砲塔方向、剛開火、熱度、雷射落點
var turret_hot := 0.0
var gun_heat := 0.0
var laser_on := false
var laser_at := Vector3.ZERO
var _own_agm := 8.0
var _agm_back := 0.0
var _quiet_t := 0.0
var sync := 20.0               ## 和燕子的默契 0~100，滿了可以「交給你了」
## 全攻擊模式：燕子只管進攻，不閃飛彈也不閃機砲，威脅全部由後座處理
enum Rush { NONE, AIR, DIVE, CLIMB }
const RUSH_LIMIT := 70.0
const RAIL_SHOTS := 3
const CLIMB_TIME := 7.5
var rush := Rush.NONE
var rush_t := 0.0              ## 目前這個階段經過的秒數
var rush_all := 0.0            ## 整段模式經過的秒數
var rush_cover := false        ## 雨傘還能替後座補一次漏
var rush_miss := 0             ## 後座漏掉幾次威脅，兩次就結束
var rail_left := 0
var _rail_cd := 0.0
var _runs := 0
var rush_at: Ground            ## 這次俯衝的目標
var qte := {}                  ## 正在處理的威脅 {"kind": tap / swipe, "dir", "who", "need", "t", "full"}
var _qte_cd := 0.0
var _calm_t := 0.0             ## 全攻擊時多久沒有威脅了
var kit: Array = [0, 0, 0, 0]  ## 後座裝備等級：雷達、熱焰彈、干擾器、導引莢艙
var score := {"shots": 0, "hits": 0, "dodges": 0, "lase": 0.0, "lased": 0, "calls": 0, "kills": 0, "ground": 0, "asks": 0}
var _ally_t := 6.0
var _assets := {}              ## 還活著的重點目標種類
var _shield_told := -99.0
var _down_for := 0.0           ## 玩家座機被擊落後經過的秒數
var saved_once := false        ## 燕子已經救過一次
var _credit := false           ## 這次傷害是後座玩家造成的
var front_call := {}           ## 另一條戰線求援 {"name", "t"}
var diverted := false          ## 已分兵去支援
var _waves_left: Array = []
var request := {}              ## 目前的支援請求：name、unit、foe、foe_name、t、taken、by
var favour := 0                ## 幫過幾次忙
var _request_t := 22.0
var bounty := 0                ## 這場累積的戰果獎金
var twisted := false           ## 突發狀況已發生
var jam_t := 0.0               ## 通訊干擾的剩餘秒數
var _twist_at := 60.0
var _boss_shown := false
var _told := false             ## 已通報簡報有誤
var _plan_t := 6.0
var _waves := 0
var _wave_t := 0.0
var _lines_left := 3
var done := false              ## 任務目標已達成；空戰可以繼續，直到玩家返航或敵機清光
var homebound := false         ## 已下令返航，準備結算
var done_t := 0.0
var home_t := 0.0
var result := Result.ONGOING
var failure := ""              ## 特殊的失敗原因，給結算畫面
var squads: Array[Squad] = []
var _mid := 0


## roles：每個我方小隊的任務，Order.NONE 代表留守不出擊
func _init(battle_seed: int, m: Mission = null, roles: Array = [Squad.Order.AIR, Squad.Order.STRIKE]) -> void:
	rng.seed = battle_seed
	mission = m if m else Mission.new()
	Terrain.make_clouds(mission.place + mission.stage * 31, mission.weather)
	_sight = SIGHT[mission.weather] * (0.85 if mission.night else 1.0)
	if mission.entry != Vector2.ZERO:
		entry = Vector3(mission.entry.x, 0, mission.entry.y).normalized()
	var going := roles.filter(func(o: int) -> bool: return o != Squad.Order.NONE).size()
	var lane := 0
	for g in roles.size():
		if roles[g] == Squad.Order.NONE:
			continue
		var sq := _squad(0, g, ALLY_FLIGHTS[g])
		for i in (mission.aces if g == ACE_SQUAD else 4):
			var f := _spawn(sq, i, lane, going)
			for k: String in ROSTER[g][i]:
				f.set(k, ROSTER[g][i][k])
			f.gear = mission.gears[g]
			f.skill = clampf(f.skill * f.gear + AWACS_SKILL * mission.awacs, 0.1, 0.95)      # 預警機報點，看得早、閃得早
			f.evasion = clampf(f.evasion * f.gear + AWACS_SKILL * mission.awacs, 0.1, 0.95)
			f.wind = g == ACE_SQUAD
			if g == HEAVY_SQUAD:
				f.max_hp = 160.0
				f.hp = 160.0
			f.prime = f.wind and i == 0
			if f.wind and not f.prime:
				f.job = i as Fighter.Job
				f.max_hp = JOB_HP[f.job]
				f.hp = f.max_hp
				f.flares = 8 if f.job == Fighter.Job.GUARD else f.flares
		lane += 1
		_loadout(sq, roles[g])
	for g in mini(4, mission.cap + mission.reserve):
		var number: int = mission.shadows[g] if g < mission.shadows.size() else 0
		var sq := _squad(1, g, "SHADOW %d" % number if number else ENEMY_FLIGHTS[g])
		var waiting := g >= mission.cap
		if waiting:
			sq.launch_at = 45.0 + 40.0 * (g - mission.cap)
		for i in 4:
			var f := _spawn(sq, i, g, mission.cap)
			f.nick = f.callsign
			f.persona = "enemy"
			f.gear = mission.gear()
			f.skill = clampf(mission.skill * f.gear + rng.randf_range(-0.1, 0.1), 0.1, 0.95)
			f.evasion = clampf(mission.skill * f.gear + rng.randf_range(-0.1, 0.1), 0.1, 0.95)
			f.aggression = 0.6
			f.composure = 1.0
			if number:
				_make_shadow(f, number + i)
			if waiting:
				f.fate = Fighter.Fate.HANGAR
	support = mission.support
	if mission.has_targets() or mission.entry != Vector2.ZERO:
		_build_base()
	if mission.airship > 0:
		_launch_airship()
	if mission.twist in ["ambush", "shadow"]:
		_hide_ambush()
	if mission.boss >= 0:
		_make_boss()
	_count_assets()
	_friendly_fleet()
	_twist_at = rng.randf_range(35.0, 80.0)
	for team in 2:
		_regulars(team, mission.allies if team == 0 else mission.foes)
	_waves_left = mission.waves.duplicate()
	for w: Dictionary in _waves_left:     # 鄰省趕來的正規軍，先不露面
		var was := fighters.size()
		_regulars(w.team, 4)
		for f in fighters.slice(was):
			f.fate = Fighter.Fate.HANGAR
			f.squad.hidden = true
	_emit("start", null)


## 伏兵：先藏著，突發狀況發生時才現身
func _hide_ambush() -> void:
	var number := 0
	if mission.twist == "shadow":
		number = [101, 211, 305][rng.randi() % 3]
	var sq := _squad(1, mission.cap + mission.reserve, "SHADOW %d" % number if number else "禿鷹")
	sq.hidden = true
	for i in 4:
		var f := _spawn(sq, i, 0, 1)
		f.nick = f.callsign
		f.persona = "enemy"
		f.gear = mission.gear()
		f.skill = clampf(mission.skill * f.gear + 0.05, 0.1, 0.95)
		f.evasion = f.skill
		f.aggression = 0.7
		f.composure = 1.0
		if number:
			_make_shadow(f, number + i)
		f.fate = Fighter.Fate.HANGAR


## 我方艦隊：在沿海和外海的戰鬥裡一起推進開火
func _friendly_fleet() -> void:
	if mission.kind not in [Theater.Kind.FLEET, Theater.Kind.PORT, Theater.Kind.LANDING]:
		return
	var n := clampi(mission.fleet, 0, 4)
	if mission.kind == Theater.Kind.FLEET:
		n = maxi(n, 2)
	var south := 5200.0 if not mission.defend else 1500.0
	for i in n:
		var g := Ground.make(["DESTROYER", "DESTROYER", "BATTLESHIP", "CARRIER"][i])
		g.team = 0
		g.pos = _settle(g, Terrain.BASE + Vector3((i - (n - 1) * 0.5) * 700.0, 0, south + (900.0 if g.kind == "CARRIER" else 0.0)))
		if Terrain.height(g.pos) > 0.0:
			continue
		g.home = g.pos
		g.goal = g.pos if mission.defend else g.pos - Vector3(0, 0, 1700.0)
		g.speed = 14.0
		g.moving = not mission.defend
		g.heading = Vector3.FORWARD if not mission.defend else Vector3.BACK
		g.charge = rng.randf_range(4.0, 9.0)
		g.shot_cd = rng.randf_range(4.0, 9.0)
		grounds.append(g)


## 敵方王牌帶領第一隊。各有所長，但都比 SHADOW 22 弱
func _make_boss() -> void:
	var b: Dictionary = Campaign.BOSSES[mission.boss]
	for sq in squads:
		if sq.team == 1 and not sq.members.is_empty() and sq.members[0].shadow == 0:
			var f: Fighter = sq.members[0]
			f.boss = b.id
			f.nick = "「%s」" % b.nick
			f.callsign = "王牌%s" % b.nick
			f.skill = b.skill
			f.evasion = [0.0, 0.8, 0.55, 0.95, 0.9, 0.85][b.id]
			f.gear = [0.0, 1.2, 1.15, 1.25, 1.55, 1.2][b.id]
			f.max_hp = b.hp
			f.hp = b.hp
			f.missiles = 8
			f.flares = 12 if b.id == 5 else 6
			f.aggression = 0.85
			return


## 正規空軍：四架一組，從精英小隊後方跟上來
func _regulars(team: int, count: int) -> void:
	for n in count:
		if n % 4 == 0:
			var made := _squad(team, REGULAR + n / 4, "友軍" if team == 0 else "敵軍")
			made.order = Squad.Order.AIR
			made.post = _sector(team, squads.size())
		var sq: Squad = squads[-1]
		var f := _spawn(sq, n % 4, n / 4, ceili(count / 4.0))
		f.callsign = "%s%d" % [sq.name, n + 1]
		f.nick = f.callsign
		f.persona = "npc"
		f.npc = true
		f.inert = false               # 用較簡單的飛行模型，省運算
		f.skill = 0.28
		f.evasion = 0.25
		f.composure = 1.0
		f.aggression = 0.6
		f.max_hp = 50.0
		f.hp = 50.0
		f.missiles = 2
		f.flares = 1
		f.pos = sq.post + Vector3((f.slot - 1.5) * 260.0, rng.randf_range(-250, 250), (1600.0 if team == 0 else -1600.0) + rng.randf_range(-300, 300))
		f.prev_pos = f.pos


## 正規軍各守一個空域，沿著戰線一字排開，雙方在自己的空域交火
func _sector(team: int, salt: int) -> Vector3:
	var lanes := [-9600.0, 8900.0, -5000.0, 4600.0, 0.0]
	var n := squads.filter(func(q: Squad) -> bool: return q.team == team and q.index >= REGULAR).size() - 1
	var x: float = lanes[n % lanes.size()]
	return Vector3(x + rng.randf_range(-400, 400), 1800.0 + 1350.0 * (salt % 4), 400.0 + rng.randf_range(-2200, 2200) + (n / lanes.size()) * 3600.0)


## SHADOW：編號越小越強，22 能和 ACE 隊較量
func _make_shadow(f: Fighter, number: int) -> void:
	var k := Mission.shadow_rank(number)
	f.shadow = number
	f.drift = number == Mission.TOP_SHADOW
	f.callsign = "SHADOW %d" % number
	f.nick = f.callsign
	f.skill = Mission.shadow_skill(k)
	f.evasion = f.skill
	f.gear = Mission.shadow_gear(k)
	f.aggression = 0.8
	f.missiles = 8 if f.drift else 6
	f.flares = 6 if k > 0.8 else 4


## 一對一測試場：start 0 對頭、1 我咬他、2 他咬我；who 是蒼鷺隊的第幾人
static func duel(battle_seed: int, start: int, who: int, enemy_skill: float, armed: bool, style := 2) -> BattleSim:
	var s := BattleSim.new(battle_seed, null, [])
	s.is_duel = true
	s.armed = armed
	s.new_chase = style > 0
	s.fighters.clear()
	s.squads.clear()
	s.grounds.clear()
	s.drain()
	for team in 2:
		var sq := s._squad(team, 0, ALLY_FLIGHTS[0] if team == 0 else ENEMY_FLIGHTS[0])
		sq.order = Squad.Order.AIR
		var f := s._spawn(sq, who if team == 0 else 0, 0, 1)
		if team == 0:
			for k: String in ROSTER[0][who]:
				f.set(k, ROSTER[0][who][k])
		else:
			f.nick = f.callsign
			f.persona = "enemy"
			f.skill = enemy_skill
			f.evasion = enemy_skill
			f.aggression = 0.6
			f.composure = 1.0
		f.missiles = 6
		f.speed = 380.0
		f.inert = style == 2
		var ahead := (team == 0) == (start == 2)          # 誰在前面被追
		f.basis = Basis.looking_at(Vector3(0, 0, -1.0 if team == 0 or start > 0 else 1.0))
		f.pos = Vector3(0, 3000, (1700.0 if team == 0 else -1700.0) if start == 0 else (-450.0 if ahead else 450.0))
		f.prev_pos = f.pos
		f.prev_basis = f.basis
		f.track = f.fwd()
	return s


func _squad(team: int, index: int, title: String) -> Squad:
	var sq := Squad.new()
	sq.team = team
	sq.index = index
	sq.name = title
	squads.append(sq)
	return sq


## 任務決定掛載：對地隊帶對地飛彈，只留兩發空對空自衛
func _loadout(sq: Squad, order: int) -> void:
	sq.cmd = Squad.Cmd.HOLD if order == Squad.Order.HOLD else (Squad.Cmd.COVER if order == Squad.Order.ESCORT else Squad.Cmd.ATTACK)
	if order == Squad.Order.AUTO:
		order = _best_attack(sq)
	sq.order = order as Squad.Order
	sq.post = Terrain.BASE + Vector3(0, 2600.0, 5200.0)
	for f in sq.members:
		if f.wind:                    # 兩種飛彈都帶，邊打邊補
			f.agm = 6
			f.missiles = PRIME_MISSILES if f.prime else 8
			continue
		f.agm = 4 if order == Squad.Order.STRIKE else 2      # 每架都帶兩種，隊長才能臨機應變
		f.missiles = 4 if order == Squad.Order.STRIKE else 6
		if sq.index == HEAVY_SQUAD and order == Squad.Order.STRIKE:
			f.agm = 8
		if order in [Squad.Order.STRIKE, Squad.Order.ESCORT]:   # 牽制隊先接敵，攻擊隊晚一步從側翼進場
			f.pos += Vector3(1500.0, -900.0, 1500.0)
			f.prev_pos = f.pos


func _build_base() -> void:
	var list := Theater.layout(mission)
	if mission.kind == Theater.Kind.AIRFIELD:
		list = [["RUNWAY", Vector2(0, 0), true, 1, null], ["HANGAR", Vector2(-330, 190), true, 1, null], ["HANGAR", Vector2(300, 200), true, 1, null],
			["TOWER", Vector2(20, 230), true, 1, null], ["FUEL", Vector2(-560, -200), true, 1, null]] + list
	for d: Array in list:
		var g := Ground.make(d[0])
		g.key = d[2]
		g.team = d[3]
		g.pos = _settle(g, Terrain.BASE + Vector3(d[1].x, 0.0, d[1].y))
		g.home = g.pos
		g.goal = g.pos
		if d[4] != null:
			g.goal = Terrain.BASE + Vector3(d[4].x, 0.0, d[4].y)
			g.moving = true
			g.heading = Vector3(g.goal.x - g.pos.x, 0, g.goal.z - g.pos.z).normalized()
		elif g.place == "sea":
			g.heading = Vector3.RIGHT
		if mission.fleet > 0 and g.team == 1 and not mission.defend:      # 艦砲先轟過一輪
			g.hp *= 1.0 - 0.15 * mini(mission.fleet, 3)
		g.cd = rng.randf_range(0.0, 6.0)
		if g.reach > 0.0:
			g.shot_cd = rng.randf_range(0.5, 3.0)
		grounds.append(g)


## 讓單位貼著地面、海面，或停在低空
func _settle(g: Ground, at: Vector3) -> Vector3:
	match g.place:
		"sea": at.y = 6.0
		"air": at.y = maxf(Terrain.height(at), 0.0) + (150.0 if g.kind == "HELI" else 260.0)
		_: at.y = Terrain.height(at) + 6.0
	return at


func _spawn(sq: Squad, slot: int, lane: int, lanes: int) -> Fighter:
	var f := Fighter.new()
	f.id = fighters.size()
	f.team = sq.team
	f.squad = sq
	f.flight = sq.index
	f.slot = slot
	f.callsign = "%s%d" % [sq.name, slot + 1]
	var mine := sq.team == 0
	f.pos = Vector3((slot - 1.5) * 260.0 + (lane - (lanes - 1) * 0.5) * 2600.0,
		2800.0 + (lane % 3) * 1100.0 + rng.randf_range(-250, 250), ((5500.0 if mission.defend else 12000.0) if mine else -3200.0) + absf(slot - 1.5) * (120.0 if mine else -120.0))
	f.basis = Basis.looking_at(Vector3(0, 0, -1.0 if mine else 1.0))
	if mission.entry != Vector2.ZERO and mine and sq.index < REGULAR:      # 從世界地圖上出發省份的方向進場
		var side := entry.cross(Vector3.UP)
		var at := Terrain.BASE + entry * (11000.0 if mission.defend else 16500.0) - side * f.pos.x
		f.pos = Vector3(at.x, f.pos.y, at.z)
		f.basis = Basis.looking_at(-entry)
	f.prev_pos = f.pos
	f.prev_basis = f.basis
	f.inert = true
	f.track = f.fwd()
	f.think = rng.randf() * 0.25
	fighters.append(f)
	sq.members.append(f)
	return f


## 解除物件間的循環參照，否則 RefCounted 不會釋放
func dispose() -> void:
	for f in fighters:
		f.target = null
		f.threat = null
		f.ward = null
		f.saved_by = null
		f.squad = null
		f.goal = null
		f.seen_who = null
		f.why_foe = null
		f.why_missile = null
	seat = null
	crew = null
	op = null
	for sq in squads:
		sq.aim_ground = null
		sq.aim_squad = null
		sq.guard_ground = null
		sq.guard_squad = null
		sq.focus = null
		sq.avoid = null
		sq.mark = null
		sq.members.clear()
		sq.led_by = null
	squads.clear()
	grounds.clear()
	_rail_target = null
	request = {}
	salvo_marks = []
	missiles.clear()
	bullets.clear()
	events.clear()
	fighters.clear()


func drain() -> Array[Dictionary]:
	var out := events
	events = []
	return out


## 還在飛的精英（不含正規空軍），勝負只看他們
func team_flying(team: int) -> Array[Fighter]:
	var out: Array[Fighter] = []
	for f in fighters:
		if f.team == team and f.flying() and not f.npc:
			out.append(f)
	return out


func incoming(f: Fighter) -> Missile:
	var best: Missile
	var best_d := INF
	for m in missiles:
		if m.target == f:
			var d := m.pos.distance_squared_to(f.pos)
			if d < best_d:
				best_d = d
				best = m
	return best


# ---------------------------------------------------------------- 指令

func can_order(order: Squad.Order, sq: Squad) -> bool:
	if base_total() == 0 and order == Squad.Order.STRIKE:
		return false
	return can_command(sq) and (sq.order != order or (order == Squad.Order.STRIKE and sq.agm() == 0 and not sq.strafe))


func can_command(sq: Squad) -> bool:
	return result == Result.ONGOING and not homebound and sq != null and sq.team == 0 and sq.index < REGULAR and sq.leader() != null


## 玩家下令：待命、攻擊、掩護、撤退。aim 是點選的對象（Ground、Squad 或 Fighter，可為 null）。
## 沒有指定對象時由隊長自己挑。隊長可能抗命，那時回傳 false。
func command(cmd: Squad.Cmd, sq: Squad, aim: Object = null) -> bool:
	if not can_command(sq):
		return false
	var ldr := sq.leader()
	if aim is Fighter:
		aim = aim.squad
	var what := "" if aim == null else str(aim.name)
	_emit("order", null, {"order": cmd, "squad": sq.name, "group": what})
	if cmd in [Squad.Cmd.COVER, Squad.Cmd.WITHDRAW] and sq.fighting().size() > 2 and rng.randf() > ldr.obedience:
		_emit("refuse_support" if cmd == Squad.Cmd.COVER else "refuse_withdraw", ldr, {"group": what})
		return false
	sq.cmd = cmd
	sq.aim_ground = aim as Ground if cmd == Squad.Cmd.ATTACK and aim is Ground else null
	sq.aim_squad = aim as Squad if cmd == Squad.Cmd.ATTACK and aim is Squad else null
	sq.guard_ground = aim as Ground if cmd == Squad.Cmd.COVER and aim is Ground else null
	sq.guard_squad = aim as Squad if cmd == Squad.Cmd.COVER and aim is Squad else null
	sq.own_t = 0.0
	sq.strafe = sq.aim_ground != null
	match cmd:
		Squad.Cmd.HOLD:
			sq.post = sq.centre()
			sq.post.y = clampf(sq.post.y, 1800.0, 3600.0)
			_assign(sq, Squad.Order.HOLD)
		Squad.Cmd.ATTACK:
			_assign(sq, _best_attack(sq))
		Squad.Cmd.COVER:
			_assign(sq, Squad.Order.ESCORT)
		Squad.Cmd.WITHDRAW:
			_assign(sq, Squad.Order.WITHDRAW)
	_emit(["ack_hold", "ack_strike" if sq.order == Squad.Order.STRIKE else "ack_air", "ack_escort", "ack_withdraw"][cmd], ldr, {"group": what if what != "" else _strikers_name(sq)})
	return true


## 「攻擊」時該對空還是對地：先看指定的目標，沒指定就看掛載、專長和眼前的威脅
# ---------------------------------------------------------------- 重點目標

## 敵方還活著的加成設施
func has_asset(kind: String) -> bool:
	return _assets.has(kind)


func asset_list() -> Array:
	return grounds.filter(func(g: Ground) -> bool: return g.asset)


## 主要目標有沒有反飛彈掩護
func shielded() -> bool:
	return _assets.has("ABM") or _assets.has("CRUISER")


func _count_assets() -> void:
	_assets = {}
	for g in grounds:
		if g.asset and g.alive():
			_assets[g.kind] = true


func _best_attack(sq: Squad) -> Squad.Order:
	if sq.aim_ground and sq.aim_ground.alive():
		return Squad.Order.STRIKE
	if sq.aim_squad and not sq.aim_squad.fighting().is_empty():
		return Squad.Order.AIR
	if not enemy_grounds() or base_total() == 0:
		return Squad.Order.AIR
	var foes := team_flying(1).size()
	if foes == 0:
		return Squad.Order.STRIKE
	if sq.index in [HEAVY_SQUAD, NAVAL_SQUAD]:
		return Squad.Order.STRIKE
	if sq.index == ACE_SQUAD:             # 王牌補人手不足的那一邊
		return Squad.Order.AIR if striker_squad(sq) else Squad.Order.STRIKE
	var others := squads.filter(func(q: Squad) -> bool: return q.team == 0 and q.index < REGULAR and q != sq and q.leader() != null)
	var air := others.filter(func(q: Squad) -> bool: return q.order in [Squad.Order.AIR, Squad.Order.ESCORT]).size()
	return Squad.Order.STRIKE if air * 5 >= foes and sq.agm() > 0 else Squad.Order.AIR


## 隊長每秒重新判斷一次：目標打完換下一個、攻擊隊被咬死就先反擊、友軍有難就順手去救
## 我方一般小隊打完彈藥就回後方補，補完自己回來，不會在天上空轉
func _check_ammo(f: Fighter) -> void:
	if f.team != 0 or f.npc or f.manned or is_duel or homebound or f.state == Fighter.State.RETREAT:
		f.resupply = false
		return
	var full := Vector2i(6, 8) if f.wind else (Vector2i(4, 4) if f.squad.index != HEAVY_SQUAD else Vector2i(8, 4))      # [對地, 對空]
	if f.resupply and (f.pos - Terrain.BASE).dot(entry) > (REARM_LINE + 4500.0 if mission.entry == Vector2.ZERO else 11500.0):
		f.agm = maxi(f.agm, full.x)
		f.missiles = maxi(f.missiles, full.y)
		f.resupply = false
		if f == f.squad.leader():
			_emit("rearmed", f)
		return
	var dry := f.missiles == 0 or f.agm == 0 and (f.resupply or f.squad.agm() * 4 <= f.squad.fighting().size()) and f.squad.order != Squad.Order.ESCORT and work_left()
	var busy := f.threat != null and not f.threat.npc or f.target != null and not f.target.npc and f.target.flying() and f.missiles > 0 and f.target.pos.distance_to(f.pos) < 6000.0
	var go := dry and not busy
	if go and not f.resupply and f == f.squad.leader():
		_emit("rearm", f)
	f.resupply = go


func _adapt(sq: Squad) -> void:
	var ldr := sq.leader()
	if sq.aim_ground and not sq.aim_ground.alive():
		sq.aim_ground = null
	if sq.aim_squad and sq.aim_squad.fighting().is_empty():
		sq.aim_squad = null
	if sq.guard_ground and not sq.guard_ground.alive():
		sq.guard_ground = null
	if sq.guard_squad and sq.guard_squad.leader() == null:
		sq.guard_squad = null
	if sq.cmd == Squad.Cmd.HOLD and sq.order != Squad.Order.HOLD or sq.cmd != Squad.Cmd.ATTACK:
		return
	if sq.own_t > 0.0:
		sq.own_t -= 1.0
		if sq.own_t > 0.0:
			return
	var mine := sq.fighting()
	var bitten := mine.filter(func(f: Fighter) -> bool: return f.threat != null and not f.wind).size()
	if sq.order == Squad.Order.STRIKE and bitten * 2 >= mine.size() and bitten > 0 and rng.randf() < ldr.composure:
		sq.own_t = 14.0                   # 被咬死了還投彈是送死，先回頭打
		_switch(sq, Squad.Order.AIR)
		_emit("adapt_fight", ldr)
		return
	var want := _best_attack(sq)
	if want != sq.order:
		_switch(sq, want)
		if want == Squad.Order.STRIKE:
			_emit("adapt_strike", ldr)


func _switch(sq: Squad, order: Squad.Order) -> void:
	sq.order = order
	for f in sq.fighting():
		f.think = 0.0
		f.goal = null


func _assign(sq: Squad, order: Squad.Order) -> void:
	sq.order = order
	sq.think = 0.0
	for f in sq.fighting():
		f.think = 0.0
		f.ward = null
		f.goal = null
		if order == Squad.Order.WITHDRAW:
			f.state = Fighter.State.RETREAT


## 護航對象：還在執行對地任務的小隊
func striker_squad(except: Squad = null) -> Squad:
	for q in squads:
		if q.team == 0 and q != except and q.order == Squad.Order.STRIKE and q.leader():
			return q
	return null


func _strikers_name(sq: Squad) -> String:
	var q := striker_squad(sq)
	return q.name if q else "攻擊隊"


func base_left() -> int:
	return grounds.filter(func(g: Ground) -> bool: return g.key and g.alive()).size()


## 還有沒有地面工作：主要目標，或佔領階段擋住登陸部隊的防空
func work_left() -> bool:
	return base_left() > 0 or phase == 1 and not done and grounds.any(func(g: Ground) -> bool: return g.team == 1 and g.alive() and (g.asset and g.kind != "EYE" or g.weapon != ""))


func base_total() -> int:
	return grounds.filter(func(g: Ground) -> bool: return g.key).size()


## 敵方增援從哪裡起飛：跑道或航空母艦。沒有的話增援從戰場外飛來，擋不住
func launcher() -> Ground:
	for g in grounds:
		if g.kind in ["RUNWAY", "CARRIER"]:
			return g
	return null


func runway_ok() -> bool:
	var g := launcher()
	return g == null or g.alive()


## 還有幾波敵機沒到
func waves_ahead() -> int:
	return squads.filter(func(q: Squad) -> bool: return q.launch_at >= 0.0).size() if runway_ok() else 0


func enemy_grounds() -> bool:
	return grounds.any(func(g: Ground) -> bool: return g.team == 1 and g.alive())


## 我方推進的戰車還剩幾輛
func column_left() -> int:
	return grounds.filter(func(g: Ground) -> bool: return g.team == 0 and g.kind == "TANK" and g.alive()).size()


func time_limit() -> float:
	if mission.defend:
		return DEFEND_TIME
	if op:
		return Operation.TIME_LIMIT
	return ICBM_TIME if mission.kind == Theater.Kind.MISSILE else TIME_LIMIT


# ---------------------------------------------------------------- 隊長

## 隊長每秒分配一次：派人救援、叫重傷的隊員回家、回報彈藥
func _lead(sq: Squad, dt: float) -> void:
	var ldr := sq.leader()
	if ldr == null:
		return
	if sq.led_by != ldr:
		if sq.led_by:
			_emit("take_lead", ldr, {"other": sq.led_by, "group": sq.name})
		sq.led_by = ldr
	sq.think -= dt
	if sq.think > 0.0 or ldr.panic_t > 0.0:   # 隊長慌了，全隊就沒人指揮
		return
	sq.think = 1.0
	_adapt(sq)
	if sq.order == Squad.Order.STRIKE and sq.agm() == 0 and not sq.strafe and not _agm_in_air(sq):
		_emit("no_agm", ldr)
		sq.order = Squad.Order.AIR            # 掛載用完，自動轉為空戰
	elif sq.order in [Squad.Order.AIR, Squad.Order.ESCORT] and sq.guard_ground == null and sq.guard_squad == null and team_flying(1).is_empty() and work_left() and striker_squad(sq) == null:
		sq.order = Squad.Order.STRIKE         # 天上沒敵機了，用機砲收掉剩下的設施
		sq.strafe = true
		_emit("ack_strike", ldr)
	var mine := sq.fighting()
	for f in mine:
		if f != ldr and f.hp < 30.0 and f.in_danger() and rng.randf() < ldr.composure * (1.0 - ldr.aggression * 0.6) \
				and rng.randf() < f.obedience:
			f.state = Fighter.State.RETREAT
			f.ward = null
			_emit("lead_home", ldr, {"other": f})
			_emit("ack_retreat", f)
			return
	# 一次處理一個救援；對地隊專心投彈，不回頭救人；護航隊先救攻擊隊
	if sq.order == Squad.Order.STRIKE or mine.any(func(f: Fighter) -> bool: return f.ward != null):
		return
	var pool := mine.duplicate()
	var strikers := striker_squad(sq)
	if sq.order == Squad.Order.ESCORT and strikers:
		pool = strikers.fighting() + mine
	for v: Fighter in pool:
		if v.prime or v.threat == null or v.covered_t > 0.0:
			continue
		if rng.randf() > ldr.composure * (1.0 - ldr.aggression * 0.4):
			continue
		var helpers := mine.filter(func(f: Fighter) -> bool: return f != v and f.threat == null)
		helpers.sort_custom(func(a: Fighter, b: Fighter) -> bool:
			return a.pos.distance_squared_to(v.pos) < b.pos.distance_squared_to(v.pos))
		var count := 2 if sq.order == Squad.Order.ESCORT else 1
		for h: Fighter in helpers.slice(0, count):
			h.ward = v
			h.ward_t = 9.0
			h.think = 0.0
			v.covered_t = 9.0
		if not helpers.is_empty():
			_emit("lead_cover", ldr if ldr != v else helpers[0], {"other": v})
		return


func _agm_on(g: Ground) -> int:
	return missiles.filter(func(m: Missile) -> bool: return m.ground == g).size()


func _agm_in_air(sq: Squad) -> bool:
	return missiles.any(func(m: Missile) -> bool: return m.ground != null and m.owner and m.owner.squad == sq)


# ---------------------------------------------------------------- 空中支援

func can_support(kind: Support) -> bool:
	if has_asset("JAMMER"):
		return false
	if result != Result.ONGOING or homebound or support <= 0 or support_cd > 0.0 or jam_t > 0.0:
		return false
	return enemy_grounds() if kind == Support.BOMB else not team_flying(1).is_empty()


func call_support(kind: Support) -> bool:
	if not can_support(kind):
		return false
	support -= 1
	support_cd = SUPPORT_WAIT
	_inbound.append({"kind": kind, "t": SUPPORT_DELAY[kind], "left": 0})
	if kind == Support.MISSILES:
		salvo_marks = _salvo_targets()
	_emit("support_call", null, {"kind": kind})
	return true


## 找敵方地面單位最密集的地方；任務目標比較值錢
func _bomb_spot() -> Vector3:
	var best := Terrain.BASE
	var best_n := 0.0
	for g in grounds:
		if g.team != 1 or not g.alive():
			continue
		var n := 0.0
		for o in grounds:
			if o.team == 1 and o.alive() and absf(o.pos.x - g.pos.x) < BOMB_LANE + BOMB_RADIUS and absf(o.pos.z - g.pos.z) < 300.0:
				n += 2.0 if o.key else 1.0
		if n > best_n:
			best_n = n
			best = g.pos
	return best


func _update_support(dt: float) -> void:
	support_cd -= dt
	for s in _inbound:
		s.t -= dt
		if s.t > 0.0:
			continue
		if s.kind == Support.MISSILES:
			_salvo()
		else:
			_send_bombers()
	_inbound = _inbound.filter(func(s: Dictionary) -> bool: return s.t > 0.0)
	for g in grounds:
		if g.kind == "BOMBER" and g.alive():
			_bomber(g, dt)


## 三架轟炸機從我方那側飛進戰場，要一路飛到目標上空；途中會被防空火力和敵機攔截
func _send_bombers() -> void:
	var at := _bomb_spot()
	for i in 3:
		var g := Ground.make("BOMBER")
		g.team = 0
		var side := (i - 1) * BOMB_LANE     # 三架並排，各炸一條
		g.goal = Vector3(at.x + side, 0, at.z)
		g.pos = Vector3(at.x + side, BOMBER_HEIGHT + absf(i - 1) * -40.0, at.z + 7200.0 + absf(i - 1) * 220.0)
		g.home = g.pos
		g.burst = BOMBS_EACH
		g.moving = true
		g.heading = Vector3(g.goal.x - g.pos.x, 0, g.goal.z - g.pos.z).normalized()
		grounds.append(g)
		_emit("unit_spawn", null, {"ground": g})
	_emit("bombers_in", null)


func bombers() -> Array:
	return grounds.filter(func(g: Ground) -> bool: return g.kind == "BOMBER" and g.alive())


func _bomber(g: Ground, dt: float) -> void:
	g.pos += g.heading * g.speed * dt
	for f in fighters:                # 敵機靠近就會開火，附近有我方護航時傷害減半
		if f.team == 1 and f.flying() and f.pos.distance_squared_to(g.pos) < 1690000.0:
			g.hp -= dt * (1.0 if f.npc else 2.3) * (0.35 if f.threat else 1.0) * (1.0 if g.burst > 0 else 0.15)      # 投完彈就不值得追了
	for o in grounds:
		if o.team == 1 and o.weapon == "AAA" and o.alive() and Vector2(o.pos.x - g.pos.x, o.pos.z - g.pos.z).length() < AAA_RANGE:
			g.hp -= dt * 7.0
			if rng.randf() < dt * 4.0:
				_emit("flak", null, {"pos": g.pos + Vector3(rng.randf_range(-60, 60), rng.randf_range(-40, 40), rng.randf_range(-60, 60))})
	if g.hp <= 0.0:
		_emit("bomber_down", null, {"pos": g.pos})
		return
	var left := (g.goal - g.pos).dot(g.heading)
	if g.burst > 0 and left < (BOMBS_EACH * 0.5 - (BOMBS_EACH - g.burst)) * 85.0 + 40.0:
		g.burst -= 1
		var at := g.pos + Vector3(rng.randf_range(-35, 35), 0, 0)
		at.y = maxf(Terrain.height(at), 0.0) + 5.0
		_emit("bomb", null, {"pos": at})
		for o in grounds:
			if o.team == 1 and o.alive() and Vector2(o.pos.x - at.x, o.pos.z - at.z).length() < BOMB_RADIUS:
				_hit_ground(o, BOMB_DAMAGE * (0.3 if o.key and shielded() else 1.0), null)
	if left < -5000.0:
		g.gone = true


## 遠程飛彈齊射：分散打不同的敵機
func _salvo_targets() -> Array:
	var foes := team_flying(1)
	foes.sort_custom(func(a: Fighter, b: Fighter) -> bool: return a.hp < b.hp)
	return foes.slice(0, SALVO / 2)


## 每架鎖定的敵機兩枚，從我方這側同一個方向齊飛過來
func _salvo() -> void:
	var marks := salvo_marks.filter(func(f: Fighter) -> bool: return f.flying())
	if marks.is_empty():
		marks = _salvo_targets()
	if marks.is_empty():
		return
	salvo_marks = marks
	salvo_hits = 0
	var mid := Vector3.ZERO
	for f: Fighter in marks:
		mid += f.pos / marks.size()
	for i in SALVO:
		var t: Fighter = marks[i % marks.size()]
		var m := Missile.new()
		_mid += 1
		m.id = _mid
		m.team = 0
		m.target = t
		m.salvo = true
		m.pos = mid + Vector3((i - SALVO * 0.5) * 90.0, 500.0 + absf(i - SALVO * 0.5) * 25.0, 3000.0)
		m.prev_pos = m.pos
		m.dir = m.pos.direction_to(t.pos)
		m.speed = 700.0
		missiles.append(m)
	_salvo_left = SALVO
	_emit("salvo", null, {"missile": missiles[-SALVO / 2], "count": SALVO})


# ---------------------------------------------------------------- 機場

func _update_base(dt: float) -> void:
	if homebound and not _sent_home:       # 任務完成，正規軍也收兵
		_sent_home = true
		for f in fighters:
			if f.npc:
				f.state = Fighter.State.RETREAT
	for sq in squads:
		if sq.launch_at >= 0.0 and time >= sq.launch_at and runway_ok():
			sq.launch_at = -1.0
			for f in sq.members:
				f.fate = Fighter.Fate.FLYING
				var pad := launcher()
				if pad:
					f.pos = Vector3(pad.pos.x, 45.0, pad.pos.z) + Vector3((f.slot - 1.5) * 170.0, 420.0 + f.slot * 60.0, 250.0)
				else:                 # 沒有機場，從戰場外飛來
					f.pos = Vector3((f.slot - 1.5) * 260.0, 3400.0, -11500.0)
				f.prev_pos = f.pos
				f.speed = 300.0
				f.basis = Basis.looking_at(Vector3(0, 0.25 if pad else 0.0, 1).normalized())
				f.track = f.fwd()
			_emit("reinforce", null, {"group": sq.name})
	_tick += 1
	for i in grounds.size():
		var g := grounds[i]
		if not g.alive():
			continue
		if g.kind == "AIRSHIP":
			_airship(g, dt)
			continue
		if g.kind == "BOMBER":        # 由空中支援那邊推進
			continue
		if g.kind == "EYE":
			_enemy_eye(g, dt)
			continue
		if g.kind in ["RAILGUN", "RAILAA"]:
			_railgun(g, dt)
			continue
		if (i + _tick) % 3 != 0:      # 地面單位輪流更新，三步算一次就夠
			continue
		if g.moving or g.kind in ["HELI", "DRONE"]:
			_move_ground(g, dt * 3.0)
		if g.reach > 0.0:
			_ground_fire(g, dt * 3.0)
		if g.weapon != "" and g.team == 1:
			_flak(g, dt * 3.0)
		elif g.weapon != "" and g.place == "sea":
			_ship_air(g, dt * 3.0)


func _move_ground(g: Ground, dt: float) -> void:
	if op and g.moving and not op.reached_main() and not g.asset:      # 還沒輪到的目標先不動
		return
	if not g.moving:                  # 直升機和無人機在原地繞圈警戒
		var spin := time * g.speed / 260.0 + g.home.x
		var at := g.home + Vector3(cos(spin), 0, sin(spin)) * 260.0
		g.heading = Vector3(-sin(spin), 0, cos(spin))
		g.pos = _settle(g, at)
		return
	if g.team == 0 and g.kind == "TANK" and mission.kind == Theater.Kind.PUSH and has_asset("FORTRESS") and (op != null or time < 200.0):      # 防空堡壘擋在路上，縱隊先等空軍開路
		return
	# 推進的部隊遇到前方有敵人就停下來打
	if g.team == 0 and g.kind == "TANK" and grounds.any(func(o: Ground) -> bool: return o.team == 1 and o.alive() and o.place == "land" and o.key and o.pos.distance_to(g.pos) < g.reach * 0.85):
		return
	var to := Vector3(g.goal.x - g.pos.x, 0, g.goal.z - g.pos.z)
	if to.length() < g.speed * dt * 2.0 + 5.0:
		_arrive(g)
		return
	g.heading = to.normalized()
	g.pos = _settle(g, g.pos + g.heading * g.speed * dt)


## 抵達目的地：我方推進成功、車隊逃脫，或防線受到衝擊
func _arrive(g: Ground) -> void:
	g.moving = false
	if g.team == 0:
		arrived += int(g.place != "sea")
		g.gone = g.kind == "TRUCK"      # 撤退車隊離開戰場
		return
	if mission.defend:
		g.gone = true
		if mission.kind == Theater.Kind.EVAC:
			return
		front = maxf(0.0, front - (7.0 if g.kind == "DRONE" else 11.0) / (1.0 + 0.25 * mission.fortify))
		_emit("breach", null, {"pos": g.pos, "group": g.name})
	elif mission.kind == Theater.Kind.CONVOY:
		g.gone = true
		escaped += int(g.key)


# ---------------------------------------------------------------- 空中戰艦

func _launch_airship() -> void:
	var g := Ground.make("AIRSHIP")
	g.team = 0
	g.hp = AIRSHIP_HP * (1.0 + 0.35 * (mission.airship - 1))
	g.pos = Terrain.BASE + Vector3(-1300.0, 0, 7600.0)
	g.pos.y = AIRSHIP_HEIGHT
	g.home = g.pos
	g.goal = Terrain.BASE + Vector3(-900.0, 0, 2600.0)
	g.heading = Vector3(g.goal.x - g.pos.x, 0, g.goal.z - g.pos.z).normalized()
	g.moving = true
	g.shot_cd = 14.0
	grounds.append(g)


func airship(team := 0) -> Ground:
	for g in grounds:
		if g.kind == "AIRSHIP" and g.team == team:
			return g
	return null


## 緩緩飛進戰場後停住：防空砲打近的、飛彈打遠的、主砲轟地面。被敵機圍攻會受損
func _airship(g: Ground, dt: float) -> void:
	var to := Vector2(g.goal.x - g.pos.x, g.goal.z - g.pos.z)
	if g.moving and to.length() > 60.0:
		g.pos += g.heading * g.speed * dt
	else:
		g.moving = false
	var near: Fighter
	var near_d := INF
	for f in fighters:
		if f.team != g.team and f.flying():
			var d := f.pos.distance_to(g.pos)
			if d < 1500.0 and g.team == 0:
				g.hp -= AIRSHIP_WEAR * dt * (0.5 if f.npc else 1.0)
			if d < near_d:
				near_d = d
				near = f
	if g.hp <= 0.0:
		g.hp = 0.0
		if g.team == 0:
			_emit("airship_down", null, {"pos": g.pos})
		return
	var power := 1.0 + 0.3 * (mission.airship - 1) if g.team == 0 else 0.8
	g.cd -= dt
	if near and near_d < 1700.0 and g.cd <= 0.0:
		g.burst += 1
		g.cd = 0.07 if g.burst % 18 != 0 else 1.6
		var b := Bullet.new()
		b.team = g.team
		b.pos = g.pos + Vector3(rng.randf_range(-50, 50), 20.0, rng.randf_range(-90, 90))
		b.prev_pos = b.pos
		var aim := (near.pos + near.vel() * near_d / 1000.0 - b.pos).normalized()
		b.vel = (aim + Vector3(rng.randfn(0, 0.03), rng.randfn(0, 0.03), rng.randfn(0, 0.03))).normalized() * 1000.0
		b.life = 1.8
		b.damage = 5.0 * power
		_add_bullet(b)
	g.charge -= dt
	if near and near_d < 4200.0 and g.charge <= 0.0:
		g.charge = 7.0 / power
		var m := Missile.new()
		_mid += 1
		m.id = _mid
		m.team = g.team
		m.target = near
		m.pos = g.pos + Vector3.UP * 30.0
		m.prev_pos = m.pos
		m.dir = m.pos.direction_to(near.pos)
		m.speed = 420.0
		missiles.append(m)
	g.shot_cd -= dt
	if g.shot_cd <= 0.0 and not done and g.team == 0:
		g.shot_cd = 9.0 / power
		var best: Ground
		var best_d := 5200.0
		for o in grounds:
			if o.team == 1 and o.alive():
				var d := o.pos.distance_to(g.pos) - (1500.0 if o.key else 0.0)
				if d < best_d:
					best_d = d
					best = o
		if best:
			_emit("shell", null, {"pos": g.pos - Vector3.UP * 25.0, "to": best.pos})
			_emit("bomb", null, {"pos": best.pos})
			_hit_ground(best, 45.0 * power, null)


## 地面部隊互相射擊
func _ground_fire(g: Ground, dt: float) -> void:
	g.shot_cd -= dt
	if g.shot_cd > 0.0:
		return
	g.shot_cd = rng.randf_range(2.6, 4.2)
	var best: Ground
	var best_d := g.reach
	for o in grounds:
		if o.team != g.team and o.alive() and (o.place == "land" or g.place == "sea" and o.place == "sea"):
			var d := o.pos.distance_to(g.pos)
			if d < best_d:
				best_d = d
				best = o
	if best == null:
		return
	_emit("shell", null, {"pos": g.pos + Vector3.UP * 4.0, "to": best.pos})
	if rng.randf() < (0.45 if g.team == 0 else 0.42):      # 沒有空中支援，我方戰車打不過
		_hit_ground(best, g.power, null)


## 軌道砲：先充能瞄準，再沿直線瞬間貫穿。充能結束前改變方向就躲得掉
func _railgun(g: Ground, dt: float) -> void:
	var powered := g.kind == "RAILAA" or grounds.any(func(o: Ground) -> bool: return o.kind == "POWER" and o.alive())
	if g.charge > 0.0:
		g.charge -= dt
		if g.charge > 0.6:            # 最後 0.6 秒鎖死方向
			rail_aim = _rail_target.pos + _rail_target.vel() * 0.6 if _rail_target.flying() else rail_aim
		if g.charge <= 0.0:
			var from := g.pos + Vector3.UP * 30.0
			var dir := from.direction_to(rail_aim)
			_emit("rail", null, {"pos": from, "to": from + dir * 12000.0})
			for f in fighters:
				if f.team == 0 and f.flying():
					var near := Geometry3D.get_closest_point_to_segment(f.pos, from, from + dir * 12000.0)
					if near.distance_to(f.pos) < 24.0:
						_damage(f, 130.0, null, true)
		return
	g.cd -= dt
	if g.cd > 0.0 or not powered:     # 電源被毀就再也打不出來
		return
	var pool := team_flying(0).filter(func(f: Fighter) -> bool: return f.pos.y > g.pos.y + 350.0)      # 貼地飛就瞄不到
	if pool.is_empty():
		g.cd = 1.0
		return
	g.cd = 11.0 if g.kind == "RAILGUN" else 15.0
	g.charge = 3.0
	_rail_target = pool[rng.randi() % pool.size()]
	rail_aim = _rail_target.pos
	_emit("rail_charge", _rail_target, {"pos": g.pos, "to": rail_aim})


## 敵方預警機：在後方高空繞大圈
func _enemy_eye(g: Ground, dt: float) -> void:
	var a := time * g.speed / 1700.0
	var at := g.home + Vector3(cos(a), 0, sin(a) * 0.5) * 1700.0
	g.heading = Vector3(-sin(a), 0, cos(a) * 0.5).normalized()
	g.pos = Vector3(at.x, 3600.0, at.z)


## 我方軍艦對空射擊
func _ship_air(g: Ground, dt: float) -> void:
	g.charge -= dt
	if g.charge > 0.0:
		return
	g.charge = 1.0
	var best: Fighter
	var best_d := SAM_RANGE
	for f in fighters:
		if f.team == 1 and f.flying():
			var d := f.pos.distance_to(g.pos)
			if d < best_d:
				best_d = d
				best = f
	if best == null:
		return
	g.charge = 11.0
	var m := Missile.new()
	_mid += 1
	m.id = _mid
	m.target = best
	m.pos = g.pos + Vector3.UP * 25.0
	m.prev_pos = m.pos
	m.dir = m.pos.direction_to(best.pos)
	m.speed = 380.0
	missiles.append(m)


## 目標附近還活著的防空武器，攔下對地飛彈的機率
func _cover(at: Ground) -> float:
	var miss := 1.0
	for o in grounds:
		if o.team == 1 and o.weapon != "" and o.alive() and o.pos.distance_to(at.pos) < COVER_RANGE:
			miss *= 1.0 - (0.16 if o.weapon == "AAA" else 0.1)
	return minf(1.0 - miss, 0.5)


## 被防空火力逼得放棄這次進場，繞一圈再來
func _driven_off(f: Fighter) -> void:
	if f.state != Fighter.State.STRIKE or f.egress_t > 0.0 or f.shy_t > 0.0:
		return
	f.egress_t = 3.0
	f.shy_t = 14.0
	f.jink = f.basis.x * (1.0 if rng.randf() < 0.5 else -1.0)
	_emit("driven_off", f)


## 兩個單位之間沒有山擋著。鎖定、發射和導引都要先通過這一關；結果短暫快取，手機才跑得動
func sees(a: Object, b: Object) -> bool:
	var key := [mini(a.get_instance_id(), b.get_instance_id()), maxi(a.get_instance_id(), b.get_instance_id())]
	var old: Array = _views.get(key, [])
	if old and old[0] > time:
		return old[1]
	if _views.size() > 1500:
		_views.clear()
	var ok := Terrain.clear(a.pos, b.pos)
	_views[key] = [time + 0.3 + 0.02 * (_views.size() % 8), ok]      # 錯開到期時間，不會擠在同一幀重算
	return ok


func _flak(g: Ground, dt: float) -> void:
	g.cd -= dt
	if g.cd > 0.0:
		return
	var reach := (SAM_RANGE if g.weapon == "SAM" else AAA_RANGE) * _sight * (1.35 if has_asset("EWR") else 1.0)
	var best: Fighter
	var best_d := reach
	for f in fighters:
		if f.team == 0 and f.flying():
			var d := f.pos.distance_to(g.pos)
			if d < best_d and f.pos.y > g.pos.y + 100.0 and (f.hidden_t <= 0.0 or d < reach * 0.35) and sees(g, f):
				best_d = d
				best = f
	var bomber: Ground                # 轟炸機又大又慢，防空飛彈優先打它
	if g.weapon == "SAM":
		for o in grounds:
			if o.kind == "BOMBER" and o.alive() and o.pos.distance_to(g.pos) < reach and sees(g, o):
				bomber = o
				break
	if bomber:
		g.cd = 7.0
		var b := Missile.new()
		_mid += 1
		b.id = _mid
		b.team = 1
		b.ground = bomber
		b.life = 14.0
		b.pos = g.pos + Vector3.UP * 8.0
		b.prev_pos = b.pos
		b.dir = b.pos.direction_to(bomber.pos)
		b.speed = 400.0
		missiles.append(b)
		_emit("sam", null, {"pos": b.pos})
	elif best == null:
		g.cd = 0.5
	elif g.weapon == "SAM":
		g.cd = (6.0 if g.kind in ["FORTRESS", "CRUISER"] else 9.0) * (1.6 if op else 1.0) * (0.7 if has_asset("EWR") else 1.0)
		var m := Missile.new()
		_mid += 1
		m.id = _mid
		m.team = 1
		m.target = best
		m.pos = g.pos + Vector3.UP * 8.0
		m.prev_pos = m.pos
		m.dir = m.pos.direction_to(best.pos)
		m.speed = 420.0
		missiles.append(m)
		_emit("sam", best, {"pos": m.pos})
	else:
		var b := Bullet.new()
		b.team = 1
		b.pos = g.pos + Vector3.UP * 5.0
		b.prev_pos = b.pos
		var tof := best_d / 1000.0
		var spread := 0.035
		var aim := (best.pos + best.vel() * tof - b.pos).normalized()
		b.vel = (aim + Vector3(rng.randfn(0, spread), rng.randfn(0, spread), rng.randfn(0, spread))).normalized() * 1000.0
		b.life = 2.9
		b.damage = 5.0
		_add_bullet(b)
		g.burst += 1
		g.cd += 0.09 if g.burst % 14 != 0 else 2.2


func _hit_ground(g: Ground, amount: float, by: Fighter, pierce := false) -> void:
	if not g.alive():
		return
	if op and g.team == 1:
		if mission.defend and g.key and not op.reached_main():      # 還沒進入戰區
			return
		if op.guarded(g) and not pierce:             # 周圍防空還在，打不太動
			amount *= 0.15
		if not _credit and by != seat:      # 其他小隊只是牽制，主攻是我們
			amount *= 0.35
	g.hp -= amount
	if g.alive():
		return
	_emit("ground_down", by if by and by.flying() else null, {"ground": g, "pos": g.pos, "group": g.name})
	if g.team == 0:
		return
	if _credit:
		score.ground += 1
		bond(3.0)
		_emit("my_kill", seat, {"pos": g.pos, "name": g.name})
	if g.asset:
		_count_assets()
		_emit("asset_down", by if by and by.flying() else null, {"kind": g.kind, "pos": g.pos, "text": Ground.ASSETS[g.kind][1], "left": asset_list().filter(func(o: Ground) -> bool: return o.alive()).size()})
	_reward({"BATTLESHIP": 80, "CARRIER": 60, "DESTROYER": 30, "AIRSHIP": 200}.get(g.kind, 35 if g.asset else (8 if g.key else 3)), g.pos)
	if g.kind in ["RUNWAY", "CARRIER"] and squads.any(func(q: Squad) -> bool: return q.launch_at >= 0.0):
		_emit("runway_down", null)
	if base_left() == 0 and escaped == 0 and not mission.defend and mission.kind != Theater.Kind.PUSH:
		_targets_down()


## 擊落與摧毀都有獎金，戰後匯進國庫
func _reward(amount: int, at: Vector3) -> void:
	bounty += amount
	_emit("reward", null, {"amount": amount, "pos": at})


## 主要目標全毀：有些戰場還要等部隊進佔，敵人也會反撲
func _targets_down() -> void:
	if done or phase > 0:
		return
	if not Theater.occupied(mission.kind):
		_finish()
		return
	phase = 1
	_emit("phase", null, {"text": "目標摧毀，空降部隊進場佔領"})
	_wave()
	# 反撲：直升機和防空車從四周趕來
	for d: Array in [["HELI", 700.0, -500.0], ["HELI", -700.0, -450.0], ["HELI", 0.0, -750.0], ["SPAA", 480.0, -420.0], ["SPAA", -520.0, 300.0]]:
		_reinforce_ground(d[0], Vector3(d[1], 0, d[2]), 1)


func _reinforce_ground(kind: String, off: Vector3, team: int) -> Ground:
	var g := Ground.make(kind)
	g.team = team
	g.pos = _settle(g, Terrain.BASE + off)
	g.home = g.pos
	g.goal = g.pos
	g.cd = rng.randf_range(2.0, 5.0)
	g.shot_cd = rng.randf_range(1.0, 4.0)
	grounds.append(g)
	_emit("unit_spawn", null, {"ground": g})
	return g


## 一波六架運輸直升機飛向目標；到兩架就算佔領
func _wave() -> void:
	_waves += 1
	for i in 6:
		var g := _reinforce_ground("HELI", Vector3((i % 3 - 1) * 170.0, 0, 4600.0 + (i / 3) * 220.0), 0)
		g.name = "空降部隊"
		g.reach = 0.0
		g.speed = 62.0
		g.hp = 60.0
		g.goal = Terrain.BASE + Vector3((i % 3 - 1) * 90.0, 0, 120.0)
		g.moving = true
		g.heading = Vector3.FORWARD


func landing_party() -> Array:
	return grounds.filter(func(g: Ground) -> bool: return g.team == 0 and g.kind == "HELI" and g.alive())


func _update_occupy(dt: float) -> void:
	if phase != 1:
		return
	var left := landing_party()
	for g: Ground in left:            # 防空和敵機會攔截
		for o in grounds:
			if o.team == 1 and o.weapon == "AAA" and o.alive() and Vector2(o.pos.x - g.pos.x, o.pos.z - g.pos.z).length() < 1100.0:
				g.hp -= dt * 3.0
		for f in fighters:
			if f.team == 1 and f.flying() and f.pos.distance_squared_to(g.pos) < 810000.0:
				g.hp -= dt * 2.0
		if g.moving and (has_asset("FORTRESS") or has_asset("RAILAA")):      # 重型防空沒清掉，登陸部隊過不來
			g.hp -= dt * 7.0
		if g.hp <= 0.0:
			_emit("ground_down", null, {"ground": g, "pos": g.pos, "group": g.name})
	_phase_t += dt
	if arrived >= 2 or _phase_t > 150.0 and team_flying(1).is_empty() and not (has_asset("FORTRESS") or has_asset("RAILAA")):      # 已經沒人擋路，就不再拖下去
		phase = 2
		_finish()
	elif left.filter(func(g: Ground) -> bool: return g.moving).is_empty():
		_wave_t += dt
		if _wave_t > 6.0:
			_wave_t = 0.0
			arrived = 0
			_emit("phase", null, {"text": "%s，第 %d 波出發" % ["防空堡壘還在，空降部隊被打退" if has_asset("FORTRESS") else ("軌道高射砲還在，空降部隊被打退" if has_asset("RAILAA") else "空降部隊受阻"), _waves + 1]})
			_wave()


## 0~1 的推進進度，畫成進度條
func progress() -> float:
	if done:
		return 1.0
	if op:
		return op.progress()
	if mission.kind == Theater.Kind.EVAC:
		return clampf(arrived / 5.0, 0.0, 1.0)
	if mission.defend:
		return clampf(1.0 - float(base_left()) / base_total(), 0.0, 1.0) if base_total() > 0 else clampf(time / DEFEND_TIME, 0.0, 1.0)
	if mission.kind == Theater.Kind.EVAC:
		return clampf(arrived / 5.0, 0.0, 1.0)
	if mission.kind == Theater.Kind.PUSH:
		var best := 2550.0
		for g in grounds:
			if g.team == 0 and g.kind == "TANK" and g.alive():
				best = minf(best, g.pos.z - Terrain.BASE.z)
		return clampf((2550.0 - best) / 2900.0, 0.0, 1.0)
	var hit := 1.0 - float(base_left()) / maxf(base_total(), 1.0)
	if not Theater.occupied(mission.kind):
		return hit
	if phase == 0:
		return hit * 0.65
	var near := 4600.0
	for g: Ground in landing_party():
		near = minf(near, g.pos.z - Terrain.BASE.z)
	return 0.65 + 0.35 * clampf(1.0 - near / 4600.0, 0.0, 1.0)


## 進度條上的分段點
func milestones() -> Array:
	if mission.kind == Theater.Kind.PUSH:
		return [[0.31, "第一線"], [0.59, "第二線"], [0.86, "核心"]]
	return [[0.65, "進佔"]] if Theater.occupied(mission.kind) and not mission.defend else []


## 這個單位屬於第幾道防線（0 最外層）
func line_of(g: Ground) -> int:
	var z := g.home.z - Terrain.BASE.z
	return 0 if z > 1300.0 else (1 if z > 400.0 else 2)


## 地面推進：每突破一道防線就通報
func _update_lines() -> void:
	if mission.kind != Theater.Kind.PUSH or done or _tick % 20 != 0:
		return
	var counts := [0, 0, 0]
	for g in grounds:
		if g.team == 1 and g.key and g.alive():
			var z := g.home.z - Terrain.BASE.z
			counts[0 if z > 1300.0 else (1 if z > 400.0 else 2)] += 1
	var left := 3
	for c: int in counts:
		if c > 0:
			break
		left -= 1
	if left < _lines_left:
		_lines_left = left
		_emit("phase", null, {"text": ["核心陣地攻破，全線推進", "第二道防線突破，直逼核心陣地", "第一道防線突破，縱隊繼續前進"][left]})
		if left == 1:                 # 敵人派預備隊反攻
			for i in 3:
				_reinforce_ground("HELI", Vector3((i - 1) * 420.0, 0, -500.0), 1)


# ---------------------------------------------------------------- 突發狀況

func _update_waves(dt: float) -> void:
	for w: Dictionary in _waves_left.duplicate():
		if time < w.t:
			continue
		_waves_left.erase(w)
		for sq in squads:
			if sq.hidden and sq.index >= REGULAR and sq.team == w.team:
				sq.hidden = false
				var south := 1.0 if w.team == 0 else -1.0
				var x := rng.randf_range(-5000, 5000)
				for f in sq.members:
					f.fate = Fighter.Fate.FLYING
					f.pos = Vector3(x + (f.slot - 1.5) * 240.0, 2600.0 + f.slot * 60.0, south * 15000.0)
					f.prev_pos = f.pos
					f.basis = Basis.looking_at(Vector3(0, 0, -south))
					f.track = f.fwd()
					f.speed = 430.0
				break
		_emit("wave", null, {"team": w.team, "from": w.from, "nation": w.nation})
	if front_call.is_empty():
		if not mission.other_front.is_empty() and not diverted and time > 38.0 and time < 39.0:
			front_call = {"name": mission.other_front.name, "t": 40.0}
			_emit("front_call", null, {"name": front_call.name})
	else:
		front_call.t -= dt
		if front_call.t <= 0.0:
			front_call = {}


## 派一隊離開這裡，去救另一條戰線
func divert(sq: Squad) -> bool:
	if front_call.is_empty() or not can_command(sq):
		return false
	diverted = true
	front_call = {}
	sq.cmd = Squad.Cmd.WITHDRAW
	_assign(sq, Squad.Order.WITHDRAW)
	_emit("diverted", _speaker(sq), {"name": mission.other_front.name})
	return true


func _update_twist(dt: float) -> void:
	jam_t -= dt
	if mission.boss >= 0 and not _boss_shown and time > 7.0 and fighters.any(func(f: Fighter) -> bool: return f.boss > 0 and f.flying()):
		_boss_shown = true
		_emit("boss_in", null, {"name": Campaign.BOSSES[mission.boss].nick, "id": Campaign.BOSSES[mission.boss].id})
	if not _told and time > 12.0:
		_told = true
		if not mission.intel.is_empty():
			_emit("bad_intel", null)
	if twisted or mission.twist == "" or time < _twist_at or done:
		return
	twisted = true
	match mission.twist:
		"ambush", "shadow":
			for sq in squads:
				if sq.hidden and sq.index < REGULAR:
					sq.hidden = false
					var side := 1.0 if rng.randf() < 0.5 else -1.0
					for f in sq.members:
						f.fate = Fighter.Fate.FLYING
						f.pos = Vector3(side * 10000.0, 4200.0 + f.slot * 60.0, (f.slot - 1.5) * 260.0)
						f.prev_pos = f.pos
						f.basis = Basis.looking_at(Vector3(-side, 0, 0))
						f.track = f.fwd()
						f.speed = 420.0
		"flak":
			for at: Vector3 in [Vector3(-560, 0, 560), Vector3(560, 0, 620), Vector3(0, 0, -640)]:
				if Terrain.height(Terrain.BASE + at) > 5.0:
					var g := _reinforce_ground("SPAA", at, 1)
					g.name = "隱藏防空車"
					g.weapon = "SAM"
		"airship":
			_enemy_airship()
		"allies":
			support += 2
			for f in fighters:
				if f.team == 0 and f.flying():
					f.hp = minf(f.max_hp, f.hp + 40.0)
					f.missiles = maxi(f.missiles, 4)
		"jam":
			jam_t = 40.0
	_emit("twist", null, {"kind": mission.twist})


func _enemy_airship() -> void:
	var g := Ground.make("AIRSHIP")
	g.name = "敵方空中戰艦"
	g.hp = 420.0
	g.pos = Terrain.BASE + Vector3(1600.0, 0, -3400.0)
	g.pos.y = AIRSHIP_HEIGHT
	g.home = g.pos
	g.goal = Terrain.BASE + Vector3(700.0, 0, 1500.0)
	g.heading = Vector3(g.goal.x - g.pos.x, 0, g.goal.z - g.pos.z).normalized()
	g.moving = true
	grounds.append(g)
	_emit("unit_spawn", null, {"ground": g})


# ---------------------------------------------------------------- 臨時支援請求

## 地面、海上或友軍喊救命：打掉威脅他們的東西就完成。沒人理的話，隊員可能自告奮勇
func _update_requests(dt: float) -> void:
	if is_duel or done and phase != 1:
		request = {}
		return
	if request.is_empty():
		_request_t -= dt
		if _request_t <= 0.0:
			_request_t = rng.randf_range(24.0, 40.0)
			_new_request()
		return
	request.t -= dt
	var foe: Object = request.foe
	var dead: bool = not foe.alive() if foe is Ground else not foe.flying()
	var friend: Object = request.unit
	var gone: bool = not friend.alive() if friend is Ground else not friend.flying()
	if dead:
		_reward(35, friend.pos)
		favour += 1
		if friend is Ground:
			friend.hp *= 1.4
		if favour % 3 == 0:               # 幫夠多忙，他們會還人情
			support += 1
		_emit("request_done", null, {"name": request.name, "bonus": favour % 3 == 0})
		request = {}
	elif gone or request.t <= 0.0:
		if not gone and friend is Ground:
			_hit_ground(friend, friend.hp * 0.6, null)
		_emit("request_failed", null, {"name": request.name})
		request = {}
	elif not request.taken and request.t < REQUEST_TIME - 11.0:
		for sq in squads:                 # 沒指定目標的小隊會主動接手
			if sq.team == 0 and sq.index < REGULAR and sq.leader() and sq.cmd == Squad.Cmd.ATTACK and sq.aim_ground == null and sq.aim_squad == null:
				answer_request(sq, true)
				return


func answer_request(sq: Squad, by_self := false) -> bool:
	if request.is_empty() or not can_command(sq):
		return false
	request.taken = true
	request.by = sq
	sq.cmd = Squad.Cmd.ATTACK
	sq.aim_ground = request.foe as Ground if request.foe is Ground else null
	sq.aim_squad = (request.foe as Fighter).squad if request.foe is Fighter else null
	sq.strafe = sq.aim_ground != null
	_assign(sq, _best_attack(sq))
	_emit("request_taken", _speaker(sq), {"name": request.name, "self": by_self})
	return true


func _speaker(sq: Squad) -> Fighter:
	for f in sq.fighting():
		if not f.quiet:
			return f
	return sq.leader()


func _new_request() -> void:
	var options := []
	for g in grounds:
		if g.team != 0 or not g.alive() or g.kind in ["BOMBER"]:
			continue
		var worst: Ground
		var worst_d := 5200.0
		for o in grounds:
			if o.team == 1 and o.alive() and (o.weapon != "" or o.reach > 0.0) and (g.place != "sea" or o.place == "sea") and (g.place != "land" or o.place != "sea"):
				var d := o.pos.distance_to(g.pos)
				if d < worst_d:
					worst_d = d
					worst = o
		if worst:
			options.append([g, worst])
	for f in fighters:
		if f.npc and f.team == 0 and f.flying() and f.threat and f.threat.flying():
			options.append([f, f.threat])
	if options.is_empty():
		return
	var o: Array = options[rng.randi() % options.size()]
	var unit: Object = o[0]
	var title := "友軍飛行隊" if unit is Fighter else {"TANK": "地面縱隊", "HELI": "空降部隊", "AIRSHIP": "蒼穹號"}.get(unit.kind, "艦隊") as String
	request = {"name": title, "unit": unit, "foe": o[1], "foe_name": "敵機" if o[1] is Fighter else o[1].name, "t": REQUEST_TIME, "taken": false, "by": null}
	_emit("request", null, {"name": title, "foe": request.foe_name, "pos": unit.pos})


# ---------------------------------------------------------------- 副駕（玩家）

## 玩家坐進燕子的後座。chain = 有一連串作戰命令（戰役），false = 沒有
func board(levels: Array = [0, 0, 0, 0], chain := true) -> void:
	for f in fighters:
		if f.prime:
			seat = f
			f.manned = true
			f.agm = 6
	kit = levels.duplicate()
	crew = SeatOps.new(self, seat)
	if chain and not is_duel:
		op = Operation.new(self)


func bond(d: float) -> void:
	if rush == Rush.NONE:             # 全攻擊期間不累積，打完才重新開始
		sync = clampf(sync + d * (0.42 if d > 0.0 else 1.0), 0.0, 100.0)


## 這枚對地飛彈被穩定照射的比例 0~1
func _laser(m: Missile) -> float:
	return clampf(m.lased / maxf(m.flown * 0.6, 0.6), 0.0, 1.0) if m.mine else 0.0


## 正在飛、需要雷射照射的導引彈
func guiding() -> Missile:
	for m in missiles:
		if m.mine and m.ground and not m.swarm and not m.dead and m.lased < 19.0:
			return m
	return null


func _time_to_hit(m: Missile) -> float:
	return m.pos.distance_to(seat.pos) / maxf(m.speed - seat.vel().dot(m.dir), 150.0)


## 喊閃避： side 是機身座標的方向（x 右、y 上）。抓準時機（命中前 0.6~1.9 秒）幾乎一定甩得掉
func call_break(side: Vector2) -> String:
	if seat == null or not seat.flying() or seat.call_t > 0.0:
		return ""
	score.calls += 1
	seat.call_dir = (seat.basis.x * side.x + seat.basis.y * side.y + seat.fwd() * 0.25).normalized()
	seat.call_t = 1.3
	var verdict := "none"
	for m in missiles:
		if m.target != seat:
			continue
		var t := _time_to_hit(m)
		if t > 2.8:
			verdict = "early" if verdict == "none" else verdict
			continue
		var good := 0.96 if t > 0.55 and t < 1.9 else 0.6
		if rng.randf() < good:
			m.target = null
			m.life = minf(m.life, 1.5)
			score.dodges += 1
			verdict = "good"
			bond(9.0)
			_emit("evaded", seat)
		elif verdict != "good":
			verdict = "late"
	_emit("called", seat, {"verdict": verdict})
	return verdict


## 碰拳：燕子完全信任後座，進入全攻擊模式
func unleash() -> bool:
	if seat == null or not seat.flying() or sync < 100.0 or rush != Rush.NONE or done:
		return false
	rush_all = 0.0
	rush_miss = 0
	rush_cover = wingman(Fighter.Job.GUARD) != null
	_runs = 0
	qte = {}
	_qte_cd = 1.5
	_calm_t = 1.0
	if crew.arm == SeatOps.Arm.LASER:
		crew.choose(SeatOps.Arm.SWARM)
	_emit("unleash", seat)
	_set_rush(Rush.DIVE if op and op.ground_time() and not _rush_targets().is_empty() else Rush.AIR)
	return true


func _set_rush(r: Rush) -> void:
	rush = r
	rush_t = 0.0
	seat.move = Fighter.Move.NONE
	match r:
		Rush.DIVE:
			rail_left = RAIL_SHOTS
			_rail_cd = 0.0
			rush_at = _rush_targets()[0]
		Rush.CLIMB:
			_runs += 1
			crew.begin_climb()
	_emit("rush", seat, {"phase": r})


func _end_rush(broken: bool) -> void:
	if rush == Rush.CLIMB:
		crew.end_climb()
	rush = Rush.NONE
	qte = {}
	sync = 0.0 if broken else 20.0
	seat.dodge_cd = 0.0
	_emit("rush_end", seat, {"broken": broken})


func _rush_targets() -> Array:
	if op == null or not op.ground_time():
		return []
	return op.targets().filter(func(g: Ground) -> bool: return g.team == 1 and g.place != "air" and not g.gone)


func _update_rush(dt: float) -> void:
	rush_t += dt
	rush_all += dt
	_qte_cd -= dt
	match rush:
		Rush.AIR:
			seat.lock = maxf(seat.lock, 1.2)
			seat.missile_cd = minf(seat.missile_cd, 0.9)
			seat.missiles = maxi(seat.missiles, 4)
			if op and op.ground_time() and not _rush_targets().is_empty():
				_set_rush(Rush.DIVE)
				return
		Rush.DIVE:
			if rush_at == null or not rush_at.alive():
				var left := _rush_targets()
				if left.is_empty():
					rail_left = 0
				else:
					rush_at = left[0]
			_rail_cd -= dt
			var to := (rush_at.pos - seat.pos) if rush_at else Vector3.DOWN
			if rail_left > 0 and _rail_cd <= 0.0 and to.length() < 3000.0 and seat.fwd().angle_to(to) < 0.16:
				_rail_strike(rush_at)
			if rail_left <= 0 or seat.pos.y - maxf(Terrain.height(seat.pos), 0.0) < 750.0 and to.length() < 1500.0 or rush_t > 22.0:
				_set_rush(Rush.CLIMB)
				return
		Rush.CLIMB:
			if rush_t > CLIMB_TIME:
				crew.end_climb()
				if rush_all > 50.0 or _runs >= 4:
					_end_rush(false)
				elif _rush_targets().is_empty():      # 這裡清空了，趁勢殺去下一個地方
					crew.end_climb()
					_set_rush(Rush.AIR)
				else:
					_set_rush(Rush.DIVE)
				return
	if rush == Rush.AIR and rush_all > RUSH_LIMIT:
		_end_rush(false)
		return
	_update_qte(dt)


## 燕子機首的軌道砲：俯衝時一發一個，貫穿掩護，周圍一起掀翻
func _rail_strike(g: Ground) -> void:
	rail_left -= 1
	_rail_cd = 0.5
	var from := seat.pos + seat.fwd() * 14.0
	_emit("rail_own", seat, {"pos": from, "to": g.pos})
	var hit: Array = grounds.filter(func(o: Ground) -> bool: return o.team == 1 and o.alive() and o.place != "air" and (o == g or o.pos.distance_to(g.pos) < 150.0))
	for o: Ground in hit:
		_hit_ground(o, 115.0 if o == g else 35.0, seat, true)
	var left := _rush_targets()
	left.sort_custom(func(a: Ground, b: Ground) -> bool: return seat.fwd().angle_to(a.pos - seat.pos) < seat.fwd().angle_to(b.pos - seat.pos))
	rush_at = left[0] if not left.is_empty() else null


# ---- 慢動作處理威脅

func _update_qte(dt: float) -> void:
	if not qte.is_empty():
		qte.t -= dt
		var gone: bool = qte.who.dead or qte.who.target != seat if qte.who is Missile else not qte.who.flying()
		if gone:
			qte = {}
			_qte_cd = 1.0
		elif qte.t <= 0.0:
			_qte_fail()
		return
	_calm_t += dt
	if _calm_t > 4.0:
		_provoke()
	if _qte_cd > 0.0:
		return
	var near := 1.25
	var who: Object
	for m in missiles:
		if m.target == seat and not m.dead and _time_to_hit(m) < near:
			near = _time_to_hit(m)
			who = m
	if who:
		var behind := seat.fwd().dot(seat.pos.direction_to(who.pos)) < 0.2
		if behind and rng.randf() < 0.6:
			_ask_qte("tap", who, 1)
		else:
			_ask_qte("swipe", who, 1)
		return
	for f in fighters:
		if f.team == 1 and f.flying() and f.target == seat and f.pos.distance_to(seat.pos) < 850.0 and _on_tail(f, seat):
			_ask_qte("tap", f, 3)
			return


## 燕子不閃不躲地往前衝，所有人都會把火力轉過來：太久沒有威脅時，最近的敵人會朝我們開火
func _provoke() -> void:
	if missiles.any(func(m: Missile) -> bool: return m.target == seat):
		return
	_calm_t = 1.5
	var from: Object
	var best := 6500.0
	for f in fighters:
		if f.team == 1 and f.flying() and f.pos.distance_to(seat.pos) < best and f.fwd().angle_to(seat.pos - f.pos) < 1.3 and sees(f, seat):
			best = f.pos.distance_to(seat.pos)
			from = f
	for g in grounds:
		if g.team == 1 and g.alive() and g.pos.distance_to(seat.pos) < best and sees(g, seat):
			best = g.pos.distance_to(seat.pos)
			from = g
	if from == null or best < 700.0:
		return
	var m := Missile.new()
	_mid += 1
	m.id = _mid
	m.team = 1
	m.owner = from if from is Fighter else null
	m.target = seat
	m.pos = from.pos + Vector3.UP * (8.0 if from is Ground else -6.0)
	m.prev_pos = m.pos
	m.dir = m.pos.direction_to(seat.pos)
	m.speed = 620.0
	missiles.append(m)
	if from is Fighter:
		_emit("missile_in", seat, {"target": from})
	else:
		_emit("sam", seat, {"pos": m.pos})


func _ask_qte(kind: String, who: Object, need: int) -> void:
	_calm_t = 0.0
	qte = {"kind": kind, "who": who, "need": need, "t": 0.36, "full": 0.36, "dir": [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN][rng.randi() % 3]}
	_emit("qte", seat, {"kind": kind})


## 玩家的回應。kind： tap 點威脅、swipe 往指定方向滑。回傳這次算不算數
func answer(kind: String, dir := Vector2.ZERO) -> bool:
	if qte.is_empty() or qte.kind != kind or kind == "swipe" and dir.normalized().dot(qte.dir) < 0.6:
		return false
	qte.need -= 1
	_emit("qte_hit", seat, {"pos": qte.who.pos})
	if qte.need > 0:
		return true
	var who: Object = qte.who
	qte = {}
	_qte_cd = 2.2
	score.dodges += 1
	if kind == "swipe":
		_emit("flare", seat)
	else:
		turret_dir = seat.pos.direction_to(who.pos)
		turret_hot = 0.3
	for m in missiles:                # 連同緊跟在後的一起解決
		if m.target == seat and (m == who or _time_to_hit(m) < 2.6):
			m.target = null
			if kind == "tap":
				m.dead = true
				_emit("missile_shot", seat, {"pos": m.pos})
			else:
				m.life = minf(m.life, 1.2)
	if who is Fighter:
		_credit = true
		_damage(who, 90.0, seat, true)
		_credit = false
		who.target = null
	_emit("qte_ok", seat)
	return true


func _qte_fail() -> void:
	var who: Object = qte.who
	qte = {}
	_qte_cd = 2.2
	var guard := wingman(Fighter.Job.GUARD)
	if guard and rush_cover:          # 你漏掉的第一個，雨傘替你補上
		rush_cover = false
		if who is Missile:
			who.dead = true
		else:
			_damage(who, 120.0, guard, true)
		_emit("shield", guard, {"pos": who.pos, "saved": true})
		return
	rush_miss += 1
	if who is Missile:
		who.dead = true
		_emit("boom", null, {"pos": seat.pos + seat.basis.y * 6.0})
	seat.hp = maxf(seat.hp - 20.0, 12.0)
	_emit("qte_miss", seat, {"left": 2 - rush_miss})
	if rush_miss >= 2:
		_end_rush(true)


func _update_seat(dt: float) -> void:
	if op:
		op.update(dt)
	if not seat.flying():
		_down_for += dt
		if op and not op.over and _down_for > 75.0 and result == Result.ONGOING:      # 主攻倒了，別隊最多再撐一小段就分勝負，不讓玩家乾等
			if op.progress() > 0.8:
				op.over = true
				_finish()
			else:
				failure = "燕子的座機被擊落，攻勢中止"
				result = Result.LOSE
				_emit("lose", _any_ally(null))
		rush = Rush.NONE
		qte = {}
		laser_on = false
		return
	crew.update(dt)
	_harass(dt)
	_update_wing(dt)
	if rush != Rush.NONE:
		_update_rush(dt)
	elif not seat.in_danger():
		bond(0.35 * dt)
	# 燕子自己的對地飛彈：到了據點就會自己發射，不用玩家管
	_own_agm -= dt
	if op and op.ground_time() and rush == Rush.NONE and _own_agm <= 0.0 and seat.agm > 0 and not done:
		var list := op.targets().filter(func(g: Ground) -> bool: return g.pos.distance_to(seat.pos) < 4600.0 and seat.fwd().angle_to(g.pos - seat.pos) < 1.2 and _agm_on(g) == 0 and g != crew.spot)
		if not list.is_empty():
			_own_agm = 13.0
			seat.agm -= 1
			var g: Ground = list[list.size() - 1]
			var m := Missile.new()
			_mid += 1
			m.id = _mid
			m.owner = seat
			m.ground = g
			m.pos = seat.pos - seat.basis.y * 6.0
			m.prev_pos = m.pos
			m.dir = (seat.fwd() + seat.pos.direction_to(g.pos)).normalized()
			m.speed = seat.speed + 150.0
			missiles.append(m)
			_emit("rifle", seat, {"group": g.name})
	if seat.agm <= 0:
		_agm_back += dt
		if _agm_back > 45.0:
			_agm_back = 0.0
			seat.agm = 4


## 追兵：沒人咬我們太久時，敵方截擊機會從後方撲上來
func _harass(dt: float) -> void:
	if done or op == null or op.over or time < 18.0 or op.holding or rush >= Rush.DIVE:
		return
	var chasing := fighters.any(func(f: Fighter) -> bool: return f.team == 1 and f.flying() and f.pos.distance_to(seat.pos) < 2600.0)
	_quiet_t = 0.0 if chasing else _quiet_t + dt
	if _quiet_t < 9.0 or fighters.filter(func(f: Fighter) -> bool: return f.hunter and f.flying()).size() > 2:
		return
	_quiet_t = -6.0
	_scramble(2 + int(op.at >= 2) + int(op.at >= 4), false)


## 派截擊機上場。guard = 守在據點上空迎面攔截，否則從後面追上來
func _scramble(n: int, guard: bool) -> void:
	var sq: Squad
	for q in squads:                  # 重複使用同一批飛機，場上數量才不會一直增加
		if q.index == HUNTERS:
			sq = q
	if sq == null:
		sq = _squad(1, HUNTERS, "截擊機")
		sq.order = Squad.Order.AIR
		for i in 4:
			var f := _spawn(sq, i, 0, 1)
			f.npc = true
			f.hunter = true
			f.persona = "enemy"
			f.nick = f.callsign
			f.fate = Fighter.Fate.EJECTED
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	for i in 4:
		var f := sq.members[i]
		if f.flying():
			continue
		if i >= n:
			break
		f.fate = Fighter.Fate.FLYING
		f.hp = 130.0 if guard else 80.0
		f.max_hp = f.hp
		f.missiles = 2
		f.flares = 0
		f.skill = 0.42
		f.evasion = 0.25
		f.aggression = 0.9
		f.composure = 1.0
		f.state = Fighter.State.ATTACK
		f.pos = seat.pos - seat.fwd() * (3000.0 + i * 260.0) + seat.basis.x * side * (500.0 + i * 340.0) + Vector3.UP * (200.0 + 90.0 * i)
		if guard:
			var c: Vector3 = op.stage().pos
			f.pos = Vector3(c.x, 0, c.z) + Vector3(c.x - seat.pos.x, 0, c.z - seat.pos.z).normalized().rotated(Vector3.UP, (i - 1.5) * 0.5) * 1500.0
			f.pos.y = maxf(Terrain.height(f.pos), 0.0) + 2300.0 + 160.0 * i
		f.pos.y = maxf(f.pos.y, Terrain.height(f.pos) + 500.0)
		f.prev_pos = f.pos
		f.basis = Basis.looking_at(f.pos.direction_to(seat.pos))
		f.prev_basis = f.basis
		f.track = f.fwd()
		f.speed = 400.0
		f.target = seat
	sq.post = seat.pos
	_emit("guards" if guard else "hunters", seat, {"count": n})


# ---------------------------------------------------------------- 我方指揮官「高塔」（AI）

## 玩家是副駕時，其他小隊由高塔調度：殘隊撤回、派人護航、打重點目標、呼叫支援、分兵
func _command_ally(dt: float) -> void:
	_ally_t -= dt
	if _ally_t > 0.0 or done or is_duel:
		return
	_ally_t = 9.0
	var free: Array[Squad] = []
	for sq in squads:
		if sq.team == 0 and sq.index < REGULAR and sq != seat.squad and sq.leader() and sq.cmd != Squad.Cmd.WITHDRAW:
			free.append(sq)
	for sq in free.duplicate():
		var mine: Array[Fighter] = sq.fighting()
		if mine.size() == 1 and mine[0].hp < mine[0].max_hp * 0.45 and free.size() > 1:
			command(Squad.Cmd.WITHDRAW, sq)
			free.erase(sq)
	if not front_call.is_empty() and free.size() > 1:
		divert(free.pop_back())
		return
	var foes := team_flying(1)
	if can_support(Support.MISSILES) and foes.size() >= 5:
		call_support(Support.MISSILES)
	elif can_support(Support.BOMB) and not shielded() and base_left() > 2 and foes.size() <= 4 and (op == null or op.reached_main()):
		call_support(Support.BOMB)
	if free.is_empty():
		return
	# 一次只改一隊的命令，聽起來才像在指揮
	var want := []
	var assets: Array = op.targets() if op else asset_list().filter(func(g: Ground) -> bool: return g.alive() and g.kind != "EYE")
	for i in free.size():
		var sq := free[i]
		if sq.aim_ground or sq.aim_squad or request.get("by") == sq:
			continue
		if i == 0 and seat.flying() and seat.threat and sq.cmd != Squad.Cmd.COVER:
			want.append([Squad.Cmd.COVER, sq, seat.squad])
		elif i % 2 == 1 and not assets.is_empty() and sq.agm() > 0:
			want.append([Squad.Cmd.ATTACK, sq, assets[rng.randi() % assets.size()]])
		elif sq.cmd == Squad.Cmd.COVER and not seat.in_danger():
			want.append([Squad.Cmd.ATTACK, sq, null])
	if not want.is_empty():
		var w: Array = want[rng.randi() % want.size()]
		command(w[0], w[1], w[2])


# ---------------------------------------------------------------- 敵軍指揮官

## 每幾秒重新分派一次：攔轟炸機、攔攻擊隊、圍攻落單的小隊、守基地、讓殘隊重整
func _command_enemy(dt: float) -> void:
	_plan_t -= dt
	if _plan_t > 0.0 or is_duel:
		return
	_plan_t = 7.0
	var free: Array[Squad] = []
	for sq in squads:
		if sq.team == 1 and sq.index < REGULAR and not sq.fighting().is_empty():
			free.append(sq)
	var fresh := free.filter(func(q: Squad) -> bool: return q.fighting().size() > 2 or free.size() == 1)
	for sq in free:
		if sq not in fresh:
			_set_plan(sq, Squad.Plan.REGROUP)
	var aces: Squad                   # 玩家最強的一隊：能避就避，派人牽制
	var weak: Squad                   # 其他隊伍裡最弱的，集中火力先打掉
	for q in squads:
		if q.team == 0 and q.index < REGULAR and q.leader():
			if q.index == ACE_SQUAD:
				aces = q
			elif weak == null or _worth(q) < _worth(weak):
				weak = q
	for sq in free:                   # 只剩一架又帶傷，而且還有別隊在打：叫他回去
		var last := sq.fighting()
		if last.size() == 1 and free.size() > 1 and last[0].hp < last[0].max_hp * 0.5 and not is_ace(last[0]):
			_set_plan(sq, Squad.Plan.PULL_OUT)
			for f in last:
				f.state = Fighter.State.RETREAT
	var big: Ground
	for g in grounds:
		if g.team == 0 and g.alive() and (g.kind == "BOMBER" and g.burst > 0 or g.kind == "AIRSHIP" and big == null):
			big = g
	if big and not fresh.is_empty() and (fresh.size() > 1 or big.kind == "BOMBER"):
		_set_plan(fresh.pop_back(), Squad.Plan.BIG_GAME, null, big, aces)
	var hit: Ground                   # 哪個據點正被攻擊，就派人去掩護
	for f in team_flying(0):
		if f.goal and f.goal.alive() and f.goal.asset and f.state == Fighter.State.STRIKE and f.pos.distance_to(f.goal.pos) < 7000.0:
			hit = f.goal
	if hit and not fresh.is_empty():
		_set_plan(fresh.pop_front(), Squad.Plan.SCREEN, null, hit)
	var strikers := striker_squad()
	if strikers and not fresh.is_empty():
		_set_plan(fresh.pop_front(), Squad.Plan.INTERCEPT, strikers, null, aces if strikers != aces else null)
	if aces and weak and fresh.size() > 1:
		_set_plan(fresh.pop_front(), Squad.Plan.PIN, aces)
	if fresh.size() > 1 and not mission.defend:
		if time < 45.0:
			_set_plan(fresh.pop_back(), Squad.Plan.STANDBY)
		else:
			_set_plan(fresh.pop_back(), Squad.Plan.GUARD)
	for sq: Squad in fresh:
		if weak:
			_set_plan(sq, Squad.Plan.HUNT, weak, null, aces)
		elif aces:
			_set_plan(sq, Squad.Plan.HUNT, aces)
		else:
			_set_plan(sq, Squad.Plan.FREE)


func _worth(q: Squad) -> float:
	return (1000.0 if q.index == ACE_SQUAD else 0.0) + q.fighting().size() * 100.0


func _set_plan(sq: Squad, plan: Squad.Plan, focus: Squad = null, mark: Ground = null, avoid: Squad = null) -> void:
	var changed := sq.plan != plan or sq.focus != focus and plan in [Squad.Plan.HUNT, Squad.Plan.PIN] or sq.mark != mark and plan == Squad.Plan.SCREEN
	sq.avoid = avoid if avoid != focus else null
	sq.plan = plan
	sq.focus = focus
	sq.mark = mark
	if changed:
		for f in sq.members:
			f.think = 0.0
			f.target = null
		_emit("enemy_plan", null, {"squad": sq, "plan": plan, "group": focus.name if focus else (mark.name if mark else ""), "avoid": sq.avoid.name if sq.avoid else ""})


## 目標達成，全隊返航
func _finish() -> void:
	if done or op and not op.over:     # 還有後續命令，不能收工
		return
	done = true
	_emit("base_down", _any_ally(null))
	for sq in squads:                 # 對地任務結束，剩下的時間打空戰
		if sq.team == 0 and sq.leader() and sq.order in [Squad.Order.STRIKE, Squad.Order.ESCORT]:
			_assign(sq, Squad.Order.AIR)


## 目標達成後，玩家決定收兵
func go_home() -> void:
	if not done or homebound:
		return
	homebound = true
	_emit("homebound", _any_ally(null))
	for sq in squads:
		if sq.team == 0 and sq.leader():
			_assign(sq, Squad.Order.WITHDRAW)


## 選地面目標：先壓制防空和跑道，並避免全隊擠同一個
func _pick_ground(f: Fighter) -> Ground:
	if f.squad.aim_ground and f.squad.aim_ground.alive():
		return f.squad.aim_ground
	var best: Ground
	var best_s := INF
	var lead := 2550.0 - 2900.0 * progress() if mission.kind == Theater.Kind.PUSH else 0.0
	var allowed: Array = op.targets() if op and not op.over and f.team == 0 else []
	for g in grounds:
		if not g.alive() or g.team == 0 or not allowed.is_empty() and g not in allowed:
			continue
		var s := 1000.0 + f.pos.distance_to(g.pos) * 0.2
		if g.asset:                   # 先拆掉敵方的加成設施，反飛彈陣地最優先
			s -= 1300.0 if g.kind in ["ABM", "CRUISER"] else (700.0 if g.kind != "EYE" else 100.0)
		elif g.key and shielded() and mission.kind not in [Theater.Kind.PUSH, Theater.Kind.CONVOY]:
			s += 900.0                # 主要目標還有掩護，現在打只是浪費飛彈
		elif g.kind in ["RUNWAY", "POWER"] or g.kind == "CARRIER" and mission.reserve > 0:
			s -= 500.0
		elif g.weapon == "SAM":
			s -= 450.0 if f.slot % 2 == 0 else 0.0
		elif not g.key and g.weapon == "":
			s += 700.0
		elif not g.key:                # 防空砲會攔截飛彈，先清掉一部分
			s += 100.0 if f.slot % 2 == 1 else 500.0
		if mission.kind == Theater.Kind.PUSH and not g.asset:      # 先清掉擋在縱隊前面的防線
			s += clampf(lead - (g.pos.z - Terrain.BASE.z), 0.0, 3000.0) * 0.8
		if g.moving:                  # 先攔最接近目的地的
			s += minf(Vector2(g.goal.x - g.pos.x, g.goal.z - g.pos.z).length() * 0.25, 1200.0)
		for a in f.squad.members:
			if a != f and a.flying() and a.goal == g:
				s += 350.0
		for m in missiles:            # 已經有足夠的飛彈在路上
			if m.ground == g:
				s += 500.0
		if s < best_s:
			best_s = s
			best = g
	return best


# ---------------------------------------------------------------- 主迴圈

func step(dt: float) -> void:
	if result != Result.ONGOING:
		return
	time += dt
	Terrain.drift_clouds(dt)
	for sq in squads:
		if sq.team == 0 and sq.index < REGULAR:
			_lead(sq, dt)
	_update_base(dt)
	_update_support(dt)
	_update_occupy(dt)
	_update_lines()
	_update_twist(dt)
	_update_waves(dt)
	_command_enemy(dt)
	if seat:
		_command_ally(dt)
		_update_seat(dt)
	_update_requests(dt)
	for f in fighters:
		f.prev_pos = f.pos
		f.prev_basis = f.basis
		if f.flying():
			_update_fighter(f, dt)
	_update_bullets(dt)
	for m in missiles:
		_update_missile(m, dt)
	if _salvo_left > 0:
		_salvo_left = missiles.filter(func(m: Missile) -> bool: return m.salvo and not m.dead and m.target != null).size()
		if _salvo_left == 0:
			salvo_marks = []
			_emit("salvo_end", null, {"kills": salvo_hits})
	missiles = missiles.filter(func(m: Missile) -> bool: return not m.dead)
	_check_end()


func _update_fighter(f: Fighter, dt: float) -> void:
	f.missile_cd -= dt
	f.gun_cd -= dt
	f.burst_t -= dt
	f.flare_cd -= dt
	f.move_cd -= dt
	f.panic_t -= dt
	f.defend_t -= dt
	f.extend_t -= dt
	f.egress_t -= dt
	f.covered_t -= dt
	f.ward_t -= dt
	f.hidden_t -= dt
	if (_tick + f.id) % 45 == 0:
		_check_ammo(f)
		if f.special == 0 and is_ace(f):
			f.special = _special_of(f)
	if (_tick + f.id) % 8 == 0 and Terrain.in_cloud(f.pos):
		if incoming(f) and rng.randf() < (0.5 if f.hidden_t <= 0.0 else 0.12):      # 鑽進雲裡甩掉飛彈；待在雲裡也持續有機會
			for m in missiles:
				if m.target == f:
					m.target = null
					m.life = minf(m.life, 2.0)
			_emit("cloud_escape", f)
		f.hidden_t = 1.2
	if f.ward and (f.ward_t <= 0.0 or not f.ward.flying()):
		f.ward = null
	f.stress = maxf(0.0, f.stress - dt * 2.5 * (0.5 + f.composure))
	f.think -= dt
	if f.think <= 0.0:
		f.think = 0.6 if f.npc else 0.25
		_decide(f)
	if f.team == 1 and is_ace(f):     # 王牌的僚機一直送彈藥上來，不會打光
		f.rearm_t += dt
		if f.rearm_t > 9.0 and f.missiles < 8:
			f.rearm_t = 0.0
			f.missiles += 1
	if f.wind:
		_wind(f, dt)
	elif f.drift:
		_drift(f, dt)
	_steer(f, dt)
	_weapons(f, dt)


func _decide(f: Fighter) -> void:
	var old_threat := f.threat
	f.threat = null
	for e in fighters:
		if e.team != f.team and e.flying() and e.target == f and _on_tail(e, f):
			f.threat = e
			break
	if f.threat:
		f.stress += 1.5 * (1.0 - f.composure)
		if old_threat == null:
			_emit("tailed", f, {"target": f.threat})

	if f.target == null or not f.target.flying() or rng.randf() < (0.3 if f.team == 1 and is_ace(f) else 0.06) or f.ward or (f.team == 1 and f.target.covered_t > 0.0):
		var t := _pick_target(f)
		if t != f.target:
			f.target = t
			f.lock = 0.0

	if f.state == Fighter.State.RETREAT:
		return
	if f.manned:
		f.aim_err = Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.002
		f.state = Fighter.State.ATTACK
		_hunt(f)
		if op and op.ground_time():      # 拿到空優後：繞著目標飛，讓後座好瞄準
			f.target = null if f.target and f.target.pos.distance_to(f.pos) > 2600.0 else f.target
		return
	elif f.wind and f.dodge_cd > 0.0 and incoming(f) and incoming(f).pos.distance_to(f.pos) < 2000.0:      # 剛閃過一枚，這枚只能老實躲
		f.state = Fighter.State.EVADE
		return
	if f.wind or f.drift:             # 王牌很少被逼成守勢
		f.aim_err = Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.002
		if f.squad.order == Squad.Order.STRIKE and enemy_grounds():
			f.state = Fighter.State.STRIKE
			if f.goal == null or not f.goal.alive() or f.egress_t > 0.0 or _agm_on(f.goal) * AGM_DAMAGE >= f.goal.hp:
				f.goal = _pick_ground(f)
		else:
			f.state = Fighter.State.COVER if f.ward else Fighter.State.ATTACK
		if on_wing(f):
			f.state = Fighter.State.ATTACK
			_wing_job(f)
		_wind_move(f)
		return
	if incoming(f) and incoming(f).pos.distance_to(f.pos) < 2300.0:
		f.state = Fighter.State.EVADE
		return
	if f.panic_t > 0.0:
		f.state = Fighter.State.PANIC
		return
	if f.stress > 70.0 and rng.randf() > f.composure:
		f.panic_t = 7.0
		f.stress = 35.0
		f.state = Fighter.State.PANIC
		_emit("panic", f)
		return
	# 被咬住時，越好戰的人越可能硬撐著繼續攻擊
	if f.threat and f.defend_t < -2.0 and not (f.threat.npc and is_ace(f)) and rng.randf() > f.aggression * 0.75:      # 王牌不理會雜兵
		f.defend_t = rng.randf_range(2.5, 4.5)
	# 看到曳光彈就做機動：打亂對方的提前量
	if f.threat and f.threat.firing and f.panic_t <= 0.0 and rng.randf() < 0.35 + f.evasion * 0.6 - f.aggression * 0.2:
		f.defend_t = maxf(f.defend_t, 1.6)
		if f.move == Fighter.Move.NONE and f.move_cd <= 0.0:
			_defensive_move(f, 1.1 + f.evasion * 0.25)
	f.aim_err = Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * (1.0 - f.skill) * (0.03 if f.team == 1 and has_asset("COMMAND") else 0.045)
	# 速度耗光時先放掉急轉，把能量補回來
	var stuck := f.inert and f.target != null and f.target.pos.distance_to(f.pos) < 1300.0      # 纏在一起時脫不了身，只能壓低機頭換速度
	if f.speed < LOW_ENERGY and f.extend_t <= 0.0 and not stuck:
		var close: bool = f.target != null and f.target.pos.distance_to(f.pos) < 700.0 \
			and f.fwd().angle_to(f.target.pos - f.pos) < 0.35
		if not close:
			f.extend_t = rng.randf_range(3.5, 5.5)
			_emit("low_energy", f)
	if f.defend_t > 0.0:
		f.state = Fighter.State.DEFEND
	elif f.squad.order == Squad.Order.STRIKE and enemy_grounds():
		f.state = Fighter.State.STRIKE
		if f.goal == null or not f.goal.alive() or f.egress_t > 0.0:
			f.goal = _pick_ground(f)
		elif f.agm > 0 and _agm_on(f.goal) * AGM_DAMAGE >= f.goal.hp:
			f.goal = _pick_ground(f)      # 路上的飛彈已經夠了，換下一個
	elif f.ward:
		f.state = Fighter.State.COVER
	else:
		f.state = Fighter.State.ATTACK
	if f.move == Fighter.Move.NONE and f.move_cd <= 0.0 and f.state in [Fighter.State.ATTACK, Fighter.State.COVER] and f.target and f.target.pos.distance_to(f.pos) < 2200.0:
		_attack_move(f)


## ---- 寮機的專長（只有玩家坐在燕子後座時）

func on_wing(f: Fighter) -> bool:
	return seat != null and f.job != Fighter.Job.NONE and f.squad == seat.squad


func wingman(job: int) -> Fighter:
	if seat:
		for f in seat.squad.members:
			if f.job == job and f.flying():
				return f
	return null


func _wing_job(f: Fighter) -> void:
	if not seat.flying():
		return
	var best: Fighter
	var best_s := INF
	for t in fighters:
		if t.team == 0 or not t.flying() or t.state == Fighter.State.RETREAT or t == seat.target or t == crew.focus:
			continue
		var d := t.pos.distance_to(f.pos)
		var near := t.pos.distance_to(seat.pos)
		var s := d / 1000.0
		match f.job:
			Fighter.Job.GUARD:            # 只管靠近燕子的人，咬在後面的最優先
				if near > 3600.0:
					continue
				s = near / 1000.0 - (4.0 if t == seat.threat else 2.0 if t.target == seat else 0.0)
			Fighter.Job.STRIKER:          # 衝最前面、離燕子遠的那群
				if d > 10000.0:
					continue
				s = d / 2500.0 - clampf(near / 1500.0, 0.0, 3.0) - (1.5 if t.hunter or op and t.squad in op.stage().get("squads", []) else 0.0)
			Fighter.Job.SNIPER:           # 遠遠地打難纏的
				if d < 1800.0 and t != f.threat:
					s += 3.0
				s -= 2.5 if is_ace(t) else 0.0
		if t == f.threat:
			s -= 1.0
		if t == f.target:
			s -= 0.8
		if s < best_s and not _doomed(t):
			best_s = s
			best = t
	if best != f.target:
		f.target = best
		f.lock = 0.0


## 專長能力：雨傘擋飛彈、紙鶴敲防空、節拍衝刺
func _update_wing(dt: float) -> void:
	for f: Fighter in seat.squad.members:
		if f.job == Fighter.Job.NONE or not f.flying():
			continue
		f.job_cd -= dt
		f.charge_t -= dt
		if f.job_cd > 0.0:
			continue
		match f.job:
			Fighter.Job.GUARD:
				if rush != Rush.NONE:     # 全攻擊時留著補你漏掉的那一次
					continue
				for m in missiles:
					if m.target == seat and not m.dead and _time_to_hit(m) < 2.4 and f.pos.distance_to(seat.pos) < 2600.0:
						f.job_cd = 17.0
						m.dead = true
						_emit("shield", f, {"pos": m.pos, "saved": false})
						break
			Fighter.Job.SNIPER:
				if op == null or not op.ground_stage():
					continue
				var list: Array = op.stage().units.filter(func(g: Ground) -> bool: return g.team == 1 and g.alive() and g.weapon != "" and not g.asset and g.place != "air" and _agm_on(g) == 0 and g.pos.distance_to(f.pos) < 9500.0 and g != crew.spot)
				list = list.filter(func(g: Ground) -> bool: return sees(f, g))
				if list.is_empty():
					f.job_cd = 1.5
					continue
				list.sort_custom(func(a: Ground, b: Ground) -> bool: return int(a.weapon == "SAM") > int(b.weapon == "SAM"))
				f.job_cd = 13.0
				var m := Missile.new()
				_mid += 1
				m.id = _mid
				m.owner = f
				m.ground = list[0]
				m.kind = Missile.Kind.LANCE
				m.checked = true
				m.life = 20.0
				m.pos = f.pos - f.basis.y * 6.0
				m.prev_pos = m.pos
				m.dir = (f.fwd() + f.pos.direction_to(list[0].pos)).normalized()
				m.speed = f.speed + 250.0
				missiles.append(m)
				_emit("snipe", f, {"pos": list[0].pos, "group": list[0].name})
			Fighter.Job.STRIKER:
				if f.target and f.target.pos.distance_to(f.pos) > 2500.0 and f.target.pos.distance_to(f.pos) < 8000.0:
					f.job_cd = 26.0
					f.charge_t = 8.0
					_emit("charge", f, {"target": f.target})


## 已經飛向這架敵機的飛彈夠不夠解決他。夠了就別再為他浪費時間
func _doomed(t: Fighter) -> bool:
	var sum := 0.0
	for m in missiles:
		if m.target == t and not m.dead:
			sum += 38.0 if m.swarm else 95.0 if m.mine else MISSILE_DAMAGE * (1.8 if m.owner and m.owner.manned else 1.0)
	return sum * 0.7 >= t.hp


## 燕子自己挑獵物：算出「多快能解決」，挑最快的那一架。後座正在打的留給後座
func _hunt(f: Fighter) -> void:
	var best: Fighter
	var best_s := INF
	var wanted: Array = op.stage().get("squads", []) if op else []
	for t in fighters:
		if t.team == f.team or not t.flying() or t.state == Fighter.State.RETREAT:
			continue
		var to := t.pos - f.pos
		var d := to.length()
		if d > 11000.0:
			continue
		var s := f.fwd().angle_to(to) * 2.2 + maxf(0.0, d - 2200.0) / 450.0 + t.hp / 70.0
		if t.hunter or t.squad in wanted:      # 擋著任務的先解決
			s -= 3.0
		if t == f.threat:
			s -= 1.5
		if t == f.target:                  # 快解決了就別換
			s -= 1.2
		if t == crew.focus:
			s += 3.0
		if _doomed(t):
			s += 9.0
		if s < best_s:
			best_s = s
			best = t
	if best != f.target:
		f.target = best
		f.lock *= 0.6


## 燕子的飛彈：前方扇面裡任何一架沒有飛彈照顧的都打，不必先把機頭轉到主目標
func _ace_fire(f: Fighter) -> void:
	if f.missile_cd > 0.0 or f.missiles <= 0:
		return
	var best: Fighter
	var best_s := 1.1
	for t in fighters:
		if t.team == f.team or not t.flying() or t.hidden_t > 0.0 or t == crew.focus and crew.lance_t > 0.3:
			continue
		var to := t.pos - f.pos
		var d := to.length()
		if d < 500.0 or d > 5200.0 * _sight:
			continue
		var s := f.fwd().angle_to(to) + d / 9000.0 - (0.3 if t == f.target else 0.0)
		if s < best_s and not _doomed(t) and sees(f, t):
			best_s = s
			best = t
	if best:
		var keep := f.lock
		_launch(f, best)
		f.lock = keep
		f.missile_cd = 1.3


## 進攻時的機動：敵機在身後就翻過去，衝太快就桶滾消掉速度差
func _attack_move(f: Fighter) -> void:
	var to := f.target.pos - f.pos
	var d := to.length()
	var ang := f.fwd().angle_to(to)
	if f.inert and ang > 2.0 and _can_stall(f) and f.speed < 330.0 and d < 1500.0 and rng.randf() < 0.3:
		_begin_move(f, Fighter.Move.J_TURN)
	elif ang > 1.9 and d > 350.0:
		if _can_loop(f) and to.y > -400.0:
			_begin_move(f, Fighter.Move.LOOP)
		elif _can_split(f) and to.y < 300.0:
			_begin_move(f, Fighter.Move.SPLIT_S)
	elif new_chase and f.fwd().dot(f.target.fwd()) < 0.5:
		return                       # 只有真的跟在後面衝過頭才桶滾
	elif d < 600.0 and ang < 0.8 and (f.vel() - f.target.vel()).dot(to / maxf(d, 1.0)) > 100.0 and not f.firing:
		_begin_move(f, Fighter.Move.BARREL)


func _on_tail(e: Fighter, f: Fighter) -> bool:
	var to := f.pos - e.pos
	return to.length() < 1900.0 and e.fwd().angle_to(to) < 0.5 and f.fwd().dot(to.normalized()) > 0.2


func _pick_target(f: Fighter) -> Fighter:
	if f.hunter and seat and seat.flying():
		if f.slot % 2 == 0:               # 節拍衝進來搗亂時，一半的人會轉去追他
			var bait := wingman(Fighter.Job.STRIKER)
			if bait and bait.pos.distance_to(f.pos) < 3800.0:
				return bait
		return seat
	if f.team == 1 and f.target and f.target.covered_t > 0.0 and rng.randf() < 0.5:
		# 掩護火力會逼咬尾的敵機轉頭應付
		for a in team_flying(0):
			if a.ward == f.target and a.target == f and a.pos.distance_to(f.pos) < 2600.0:
				return a
	var best: Fighter
	var best_s := INF
	for e in fighters:
		if e.team == f.team or not e.flying():
			continue
		var to := e.pos - f.pos
		var s := to.length() * (1.0 + f.fwd().angle_to(to) * 0.5)
		if f.ward:
			s = e.pos.distance_to(f.ward.pos)
			if e.target == f.ward:
				s *= 0.2
		else:
			for a in fighters:   # 分散火力
				if a != f and a.team == f.team and a.flying() and a.target == e:
					s *= 1.35
			if f.persona == "care" and e.target and e.target.threat == e:
				s *= 0.5
			if f.team == 1 and not f.npc:
				if f.squad.focus and e.squad == f.squad.focus:
					s *= 0.3       # 指揮官指定的對象
				if f.squad.avoid and e.squad == f.squad.avoid and f.threat != e:
					s *= 3.5       # 指揮官交代不要去惹的對手
				if f.squad.plan == Squad.Plan.SCREEN and f.squad.mark and e.goal == f.squad.mark:
					s *= 0.25      # 正在打那個據點的人
			if f.team == 1:
				if e.target == f and to.length() < 3500.0:
					s *= 0.3       # 有人纏著我，沒空去管別人：這就是牽制
				elif e.squad.order == Squad.Order.STRIKE:
					s *= 0.5       # 沒被纏住就去攔截攻擊隊
			elif f.squad.order == Squad.Order.HOLD:
				if e.pos.distance_to(f.squad.post) > 4200.0 and e.target != f:
					continue           # 待命：只打進到責任區的
			elif f.squad.order == Squad.Order.ESCORT and f.squad.guard_ground:
				if e.pos.distance_to(f.squad.guard_ground.pos) > 5000.0:
					continue
			elif f.squad.order == Squad.Order.ESCORT:
				var q := f.squad.guard_squad if f.squad.guard_squad else striker_squad(f.squad)
				if q:
					if e.pos.distance_to(q.centre()) > 4500.0:
						continue   # 不追遠，守在攻擊隊旁邊
					if e.target and e.target.squad == q:
						s *= 0.3
			elif f.squad.order == Squad.Order.AIR and e.target and e.target.squad.order == Squad.Order.STRIKE:
				s *= 0.7
			if e.target and e.target.threat == e and e.target.squad == f.squad:
				s *= 0.5   # 正咬著自己小隊的敵機不能放著不管
			if f.team == 0 and f.squad.aim_squad and e.squad == f.squad.aim_squad:
				s *= 0.2           # 玩家指定的敵機小隊
			if f.npc and e.pos.distance_to(f.squad.post) > 6500.0 and e.target != f:
				continue               # 正規軍守自己的空域，不會全場亂追
			if f.team == 1 and e.job == Fighter.Job.STRIKER and on_wing(e) and not f.npc:      # 節拍很吵，大家都想先打他
				s *= 0.55
			if e.npc != f.npc:                     # 正規軍找正規軍打，精英優先對付精英
				if f.npc:
					s *= 2.0
				elif f.boss > 0 or f.shadow > 0:      # 敵方王牌專挑友軍下手，直到有人來對付他
					s *= (0.8 if f.threat and not f.threat.npc else 0.12) * (1.0 + 1.6 * f.fwd().angle_to(to)) * (3.0 if to.length() < 700.0 and f.fwd().angle_to(to) > 0.9 else 1.0)      # 掠襲：打前面的，擦身而過就換下一個
				else:
					s *= 1.4
			if e.state == Fighter.State.RETREAT:
				s *= 3.0   # 脫離中的敵人通常不值得追
		if s < best_s:
			best_s = s
			best = e
	return best


func _steer(f: Fighter, dt: float) -> void:
	var fw := f.path()
	var want := fw
	var throttle := 1.0
	var agility := 0.88 + f.evasion * 0.24
	var m := incoming(f)
	var ground := Terrain.height(f.pos)
	match f.state:
		Fighter.State.RETREAT:
			# 往最近的邊界衝，但避開追兵的方向，並用高度換速度
			want = Vector3(f.pos.x, 0, f.pos.z).normalized() * 0.6 + Vector3(0, -0.06 if f.pos.y - ground > 1200.0 else 0.02, 0.4)
			if f.threat:
				want += (f.pos - f.threat.pos).normalized() * 0.5
			if m and m.pos.distance_to(f.pos) < 1300.0:
				want = _break_dir(f, m.dir)
		Fighter.State.EVADE:
			if m:
				# 先橫切飛彈來向耗它的能量，最後一刻再用力閃
				want = _break_dir(f, m.dir)
				var shelter := _near_cloud(f)      # 旁邊有雲就往雲裡鑽
				if shelter != Vector3.ZERO:
					want = (want.normalized() * 0.6 + f.pos.direction_to(shelter)).normalized()
				var left := m.pos.distance_to(f.pos) / maxf(m.speed - f.vel().dot(m.dir), 100.0)
				if f.dodge_at_id != m.id:         # 每枚飛彈判斷一次時機：技術不夠就反應太慢
					f.dodge_at_id = m.id
					f.dodge_at = (1.9 if f.inert else 1.35) if rng.randf() < f.evasion * 0.55 else rng.randf_range(0.4, 0.75)
				if left < f.dodge_at and f.dodged != m.id:
					f.dodged = m.id
					var kinds: Array[Fighter.Move] = [Fighter.Move.BREAK, Fighter.Move.BREAK]
					if not f.inert:           # 有慣性時桶滾偏得不夠遠，躲不掉飛彈
						kinds.append(Fighter.Move.BARREL)
					if _can_split(f):
						kinds.append(Fighter.Move.SPLIT_S)
					if _can_loop(f):
						kinds.append(Fighter.Move.LOOP)
					_begin_move(f, kinds[rng.randi() % kinds.size()], 1.5)
		Fighter.State.DEFEND, Fighter.State.PANIC:
			if f.move == Fighter.Move.NONE:
				if f.state == Fighter.State.PANIC:
					_begin_move(f, Fighter.Move.JINK, 0.85)
				elif f.move_cd <= 0.0:
					_defensive_move(f)
				elif f.threat:                # 花招用過了：用力轉向對方，逼他衝過頭，同時準備反咬
					want = (f.threat.pos - f.pos).normalized() + f.basis.x * f.move_side * 0.4
		_ when f.job == Fighter.Job.GUARD and on_wing(f) and seat.flying() and (f.target == null or f.pos.distance_to(seat.pos) > 3000.0):
			var post := seat.pos - seat.fwd() * 420.0 + seat.basis.x * 260.0 + Vector3.UP * 90.0      # 沒事就跟在燕子右後方
			want = post - f.pos + seat.vel() * 1.2
			throttle = clampf(0.3 + (f.pos.distance_to(post) - 250.0) / 600.0 + (seat.speed - f.speed) / 120.0, -0.8, 1.0)
		_ when f.job == Fighter.Job.SNIPER and on_wing(f) and seat.flying() and f.threat == null and (f.target == null or f.target.pos.distance_to(f.pos) < 2800.0 or f.pos.distance_to(seat.pos) > 7000.0):
			var c: Vector3 = op.stage().pos if op and not op.stage().is_empty() else seat.pos      # 高高待在外圍，不下去纏鬥
			var out := Vector3(f.pos.x - c.x, 0, f.pos.z - c.z)
			want = out.normalized().cross(Vector3.UP) + out.normalized() * clampf((4600.0 - out.length()) / 1200.0, -1.0, 1.0) + Vector3.UP * clampf((maxf(ground, 0.0) + 4300.0 - f.pos.y) / 1500.0, -0.4, 0.5)
		_ when f.manned and rush >= Rush.DIVE:
			agility = 1.7
			if rush == Rush.CLIMB:        # 拉起：機尾對著目標，後座低頭就是整片地面
				want = Vector3(fw.x, 0, fw.z).normalized() * 0.55 + Vector3.UP
			elif rush_at:
				var to := rush_at.pos - f.pos
				var flat := Vector2(to.x, to.z).length()
				if -to.y < flat * 0.55 and flat > 900.0 and to.length() > 2600.0 or -to.y < 1100.0 and flat < 2600.0 and rush_t < 9.0:      # 太低或太遠：先爬到目標上方
					want = Vector3(to.x, 0, to.z).normalized() * 0.8 + Vector3.UP * 0.75
				else:
					want = to
		_ when f.manned and crew and _circling(f):
			if true:
				var c: Vector3 = op.stage().pos
				var out := Vector3(f.pos.x - c.x, 0, f.pos.z - c.z)
				var d := out.length()
				var high := clampf((maxf(ground, c.y) + 1500.0 - f.pos.y) / 1800.0, -0.35, 0.35)
				if d > 3600.0:            # 還沒到：直接飛過去
					want = -out.normalized() + Vector3.UP * high * 0.6
				else:                     # 到了：以目標為圓心平穩盤旋，後座隨時看得到它
					want = out.normalized().cross(Vector3.UP) * f.move_side + out.normalized() * clampf((2300.0 - d) / 900.0, -0.8, 0.8) + Vector3.UP * high
					throttle = 0.0 if f.speed < 270.0 else -0.25
		_ when f.resupply:            # 回後方補彈，走高空直線，不繞圈
			want = (Vector3(f.pos.x * 0.7, 2600.0, REARM_LINE + 1200.0) if mission.entry == Vector2.ZERO else Terrain.BASE + entry * 13000.0 + Vector3.UP * 2600.0) - f.pos
		Fighter.State.STRIKE:
			var to := f.goal.pos + f.goal.vel() * 0.8 - f.pos if f.goal else Vector3.FORWARD
			var flat := Vector2(to.x, to.z).length()
			if f.egress_t > 0.0:
				want = Vector3(fw.x, 0, fw.z).normalized() + Vector3.UP * 0.35 + f.jink * 0.5
			elif flat > 3600.0:
				# 低空從側翼繞過空戰區，再轉向機場
				if op == null and f.pos.z > INGRESS.z + 700.0 and not mission.defend and not f.wind and f.goal and f.goal.pos.z < INGRESS.z:
					to = INGRESS - f.pos
				want = Vector3(to.x, (INGRESS.y - f.pos.y) * 1.2, to.z)
			else:
				want = to
				if flat < 750.0 or fw.angle_to(to) > 1.2 and flat < 1500.0:
					f.egress_t = rng.randf_range(5.0, 7.0)
					f.jink = f.basis.x * (1.0 if rng.randf() < 0.5 else -1.0)
		_ when f.team == 1 and f.squad.plan == Squad.Plan.BIG_GAME and f.squad.mark and f.squad.mark.alive() and f.squad.mark.pos.distance_to(f.pos) > 700.0:
			want = f.squad.mark.pos - f.pos          # 直撲轟炸機或空中戰艦
		_ when f.team == 1 and f.squad.plan == Squad.Plan.PIN and f.threat == null and f.target and f.target.squad == f.squad.focus and f.target.pos.distance_to(f.pos) < 2300.0 and f.target.target != f:
			var away := f.target.pos.direction_to(f.pos)      # 牽制：保持距離繞著打，不靠近纏鬥
			want = away * 0.7 + away.cross(Vector3.UP).normalized() * (1.0 if f.slot % 2 == 0 else -1.0)
		_ when f.team == 1 and f.squad.plan == Squad.Plan.SCREEN and f.squad.mark and f.threat == null and (f.target == null or f.target.pos.distance_to(f.squad.mark.pos) > 5000.0) and f.pos.distance_to(f.squad.mark.pos) > 2400.0:
			want = f.squad.mark.pos + Vector3.UP * 1700.0 - f.pos
		_ when f.team == 1 and f.squad.plan == Squad.Plan.STANDBY and f.threat == null and (f.target == null or f.target.pos.distance_to(f.pos) > 5500.0) and f.pos.distance_to(Terrain.BASE + Vector3(0, 3000, -2600)) > 1200.0:
			want = Terrain.BASE + Vector3(0, 3000, -2600) - f.pos
		_ when f.team == 1 and f.squad.plan == Squad.Plan.REGROUP and f.threat == null and f.pos.distance_to(Terrain.BASE + Vector3.UP * 2600.0) > 1800.0:
			want = Terrain.BASE + Vector3.UP * 2600.0 - f.pos
		_ when f.team == 1 and f.squad.plan == Squad.Plan.GUARD and f.threat == null and Vector2(f.pos.x - Terrain.BASE.x, f.pos.z - Terrain.BASE.z).length() > 3400.0:
			want = Terrain.BASE + Vector3.UP * 2000.0 - f.pos
		_:
			if f.target == null or not f.target.flying():
				# 沒有目標：護航跟著攻擊隊，其他人在機場上空盤旋
				var q: Squad = null
				if f.squad.order == Squad.Order.ESCORT:
					q = f.squad.guard_squad if f.squad.guard_squad else striker_squad(f.squad)
				var post := (q.centre() + Vector3.UP * 350.0) if q else Terrain.BASE + Vector3.UP * 2200.0
				if f.squad.order == Squad.Order.ESCORT and f.squad.guard_ground:
					post = f.squad.guard_ground.pos + Vector3.UP * (300.0 if f.squad.guard_ground.place == "air" else 1300.0)
				elif f.squad.order == Squad.Order.HOLD or f.npc:
					post = f.squad.post
				post += Vector3((f.slot - 1.5) * 240.0, f.slot * 60.0, 0)      # 四機散開巡邏，不擠成一團
				if f.pos.distance_to(post) > 900.0:
					want = post - f.pos
				else:
					want = fw + f.basis.x * 0.3
				throttle = 0.8
			elif new_chase and f.target.pos.distance_to(f.pos) < 2200.0:
				var c := _chase(f, dt)
				want = c[0]
				throttle = c[1]
			elif f.target:
				var to := f.target.pos - f.pos
				var d := to.length()
				var ang := fw.angle_to(to)
				want = to + f.target.vel() * minf(d / (MUZZLE_SPEED + f.speed), 1.4)
				if d < 1500.0:
					want = gun_aim(f, f.target)
					# 咬尾：配合對方速度，留在機砲距離內
					var spd := clampf(f.target.speed + (d - 420.0) * 0.22, 230.0, TOP_SPEED)
					throttle = clampf(0.5 + (spd - f.speed) * 0.03, -0.8, 1.0)
					var closing := (f.vel() - f.target.vel()).dot(to / maxf(d, 1.0))
					if ang > 0.6 and closing > 90.0 and f.speed > CORNER_SPEED:
						want += Vector3.UP * d * 0.55     # 高位 Yo-Yo：拉高減速，避免衝過頭
					if d < maxf(130.0, closing * 0.75) and f.fwd().dot(f.target.fwd()) < 0.5:
						want = fw + f.basis.y * 0.8       # 避免對撞
				elif d > 3000.0:
					want.y += 250.0                       # 接敵前先存高度
				elif f.speed < 280.0 and f.pos.y - ground > 1500.0:
					want.y -= d * 0.25                    # 低位 Yo-Yo：俯衝追速度
				if f.state == Fighter.State.COVER:
					agility *= 1.15
	want = want.normalized()
	if f.call_t > 0.0:                # 後座喊了閃避方向，立刻照做
		f.call_t -= dt
		f.move = Fighter.Move.NONE
		want = f.call_dir
		agility *= 1.5
	var moving := f.move != Fighter.Move.NONE
	if moving and f.state == Fighter.State.STRIKE and f.move < Fighter.Move.COBRA:
		f.move = Fighter.Move.NONE
		moving = false
	if moving and f.move >= Fighter.Move.COBRA:
		want = fw
		throttle = 1.0 if f.move == Fighter.Move.J_TURN else 0.5
	elif moving:
		want = _move_dir(f, dt).normalized()
		agility *= f.move_power
		throttle = -1.0 if f.move == Fighter.Move.BRAKE and f.speed > 220.0 else (-0.6 if f.inert and f.move == Fighter.Move.SCISSORS and f.speed > 215.0 else 1.0)
	elif f.extend_t > 0.0 and f.state != Fighter.State.EVADE:
		var dive := -0.28 if f.pos.y - ground > 1100.0 else 0.0
		want = (Vector3(fw.x, 0, fw.z).normalized() + Vector3.UP * dive).normalized().lerp(want, 0.18).normalized()
		throttle = 1.0
		if f.speed > 400.0:
			f.extend_t = 0.0
	# 友機間隔
	for a in (f.squad.members if f.npc else fighters):
		if a != f and a.flying():
			var away := f.pos - a.pos
			var gap := away.length()
			if gap < 150.0 and gap > 0.1:
				want += away / gap * (1.0 - gap / 150.0) * 1.2
	# 邊界
	if f.state != Fighter.State.RETREAT:
		var flat := Vector3(f.pos.x, 0, f.pos.z)
		if flat.length() > ARENA:
			want += -flat.normalized() * clampf((flat.length() - ARENA) / 500.0, 0.0, 3.0)
	if f.pos.y > CEILING:
		want.y -= clampf((f.pos.y - CEILING) / 300.0, 0.0, 3.0)
	if f.speed < STALL_SPEED + 30.0:
		want.y = minf(want.y, -0.35)                      # 快失速，機頭自然下沉
	# 地面：算出改平需要多少高度，不夠就優先拉起
	var turn := TURN_RATE * agility * _turn_factor(f.speed)
	if f.npc:                         # 正規軍的老機體轉得鈍
		turn *= 0.62
	elif f.boss > 0 or f.shadow > 0 and f.shadow < 100:
		turn *= 1.35
	var ahead := maxf(ground, maxf(Terrain.height(f.pos + f.vel() * 1.5), Terrain.height(f.pos + f.vel() * 3.5)))
	var dive_ang := maxf(0.0, -asin(clampf(fw.y, -1.0, 1.0)))
	var need := f.speed / turn * (1.0 - cos(dive_ang)) * 1.35 + (95.0 + f.speed * 0.25 if f.inert else 230.0 + f.speed * 0.35)   # 慣性版願意貼著海面打
	var room := f.pos.y - ahead - need
	var margin := 110.0 if f.inert else 200.0
	if room < margin:
		var pull := clampf((margin - room) / margin, 0.0, 1.0)
		var level := Vector3(fw.x, 0, fw.z)
		if level.length() < 0.05:
			level = Vector3(f.basis.y.x, 0, f.basis.y.z)
		want = want.normalized().lerp(level.normalized() + Vector3.UP * (0.15 + pull * 0.6), pull)
	if want.length_squared() < 0.0001:
		want = fw
	# 速度不足又沒有立即威脅時，只用撐得住的轉彎率，不硬拉
	if f.state != Fighter.State.EVADE and not moving and room > 200.0:
		var ease := 0.55
		if f.inert and f.target and f.target.pos.distance_to(f.pos) < 1300.0:
			ease = 0.85                   # 纏在一起時誰先鬆手誰輸，硬拉到沒能量為止
		turn *= clampf(remap(f.speed, 230.0, 370.0, ease, 1.0), ease, 1.0)
	# 進入機砲距離時收緊瞄準，否則機頭會一直落後提前點
	var aiming: bool = f.state in [Fighter.State.ATTACK, Fighter.State.COVER] and f.target != null \
		and f.target.pos.distance_to(f.pos) < 1300.0
	if f.wind or f.drift:
		var k := _wind_power(f)
		_fly(f, want.normalized(), TURN_RATE * WIND_TURN * k * (1.35 if f.manned and rush != Rush.NONE else 1.0), throttle, room, dt)
		return
	if f.inert:
		_fly(f, want.normalized(), turn, throttle, room, dt)
		return
	var old_vel := f.vel()
	var used := _rotate_to(f, want.normalized(), turn, dt, 0.04 if aiming else 0.1)
	# 能量：推力 - 空氣阻力 - 轉彎誘導阻力 - 爬升
	var accel := THRUST * maxf(throttle, 0.0) + 26.0 * minf(throttle, 0.0)
	if f.agm > 0:
		accel -= 5.0                      # 對地掛載很重，飛不快
	accel -= DRAG * f.speed * f.speed / f.gear
	accel -= TURN_COST * pow(used / TURN_RATE, 2.0)
	accel -= GRAVITY * f.fwd().y
	f.accel = lerpf(f.accel, accel, 1.0 - exp(-4.0 * dt))
	f.throttle = throttle
	f.speed = clampf(f.speed + accel * dt, STALL_SPEED - 20.0, 720.0)
	f.turn_accel = f.turn_accel.lerp((f.vel() - old_vel) / dt, 1.0 - exp(-2.2 * dt))   # 射手看到的轉彎有延遲，變向就能騙過提前量
	f.pos += f.vel() * dt
	f.pos.y = maxf(f.pos.y, Terrain.height(f.pos) + 40.0)


## 對地階段沒有敵機貼近時，繞著目標盤旋
func _circling(f: Fighter) -> bool:
	if op == null or op.over or op.stage().is_empty():
		return false
	if not op.ground_time():
		return op.stage().done or f.target == null or f.target.pos.distance_to(f.pos) > 7000.0
	return f.target == null or f.target.pos.distance_to(f.pos) > 2600.0 or f.fwd().angle_to(f.target.pos - f.pos) > 1.0


func _near_cloud(f: Fighter) -> Vector3:
	for c: Array in Terrain.clouds:
		var to: Vector3 = c[0] + Terrain.cloud_drift - f.pos
		if to.length_squared() < 9000000.0 and f.path().dot(to.normalized()) > -0.2:
			return c[0] + Terrain.cloud_drift
	return Vector3.ZERO


## 近距離纏鬥。回傳 [方向, 油門]
func _chase(f: Fighter, dt: float) -> Array:
	var t := f.target
	var to := t.pos - f.pos
	var d := maxf(to.length(), 1.0)
	var dir := to / d
	var ang := f.fwd().angle_to(to)
	var behind := t.fwd().dot(dir)                    # 1 = 我在他正後方，-1 = 迎面
	var closing := (f.vel() - t.vel()).dot(dir)
	if f.seen_who != t:
		f.seen_who = t
		f.seen_speed = t.speed
	f.seen_speed = lerpf(f.seen_speed, t.speed, 1.0 - exp(-(0.35 + 0.9 * f.skill) * dt))
	f.pass_t -= dt
	f.tilt_t -= dt
	if f.tilt_t <= 0.0:                               # 每隔幾秒換一種高低走法，才不會繞同一個圓
		f.tilt_t = rng.randf_range(2.0, 4.0)
		f.tilt = rng.randf_range(-0.5, 0.5) * (1.1 - f.skill) + (0.35 if f.speed > CORNER_SPEED + 60.0 else (-0.35 if f.speed < CORNER_SPEED - 50.0 else 0.0))
	if f.inert and f.speed < CORNER_SPEED - 30.0:     # 越慢越想往下換速度
		f.tilt = minf(f.tilt, remap(f.speed, 300.0, 200.0, -0.3, -1.0))
	if behind < -0.5 and ang < 0.7 and d < 900.0 and f.pass_t <= 0.0:
		# 快要交錯：提早往對方尾後的方向轉，技術越好轉得越早
		if d < 450.0 + 450.0 * f.skill:
			f.pass_t = 2.2
			var right := f.basis.x
			f.pass_side = signf(right.dot(to)) if absf(right.dot(dir)) > 0.05 else (1.0 if rng.randf() < 0.5 else -1.0)
	if f.pass_t > 0.0 and behind < 0.2 and ang < 1.2:
		var fw := f.path()
		var right := Vector3(-fw.z, 0, fw.x).normalized()
		return [fw * 0.5 + right * f.pass_side + Vector3.UP * f.tilt, 0.2 if f.speed > CORNER_SPEED else 1.0]
	if d < maxf(110.0, closing * 0.4) and ang < 1.0:
		return [f.fwd() + f.basis.y * 0.9, 0.0]       # 避免相撞
	if behind > 0.25 and ang < 1.0 or ang < 0.35:
		# 咬到了：瞄準提前點，配合對方速度留在機砲距離
		var spd := clampf(t.speed + (d - 380.0) * 0.2, 220.0, TOP_SPEED)
		if f.inert:                                   # 不想把速度耗光；技術越差越捨不得慢下來
			spd = clampf(f.seen_speed + (d - 380.0) * 0.2, 330.0 - 120.0 * f.skill, TOP_SPEED)
		var aim := gun_aim(f, t)
		if closing > 90.0 and d < 600.0 and ang > 0.35:
			aim += Vector3.UP * d * 0.5               # 高位 Yo-Yo，免得衝過頭
		return [aim, clampf(0.5 + (spd - f.speed) * 0.03, -1.0, 1.0)]
	# 還在搶位置：往對方尾後切，煞到最會轉的速度
	var slot := t.pos + t.vel() * minf(d / 700.0, 1.2) - t.fwd() * minf(d * 0.5, 380.0) + Vector3.UP * f.tilt * d * 0.6
	var brake := f.speed > CORNER_SPEED + 25.0 and ang > 0.7
	return [slot - f.pos, -1.0 if brake else 1.0]


## 轉彎能力隨速度變化：慢時升力不足，快時受 G 力限制
func _turn_factor(speed: float) -> float:
	return speed / CORNER_SPEED if speed < CORNER_SPEED else CORNER_SPEED / speed


func _break_dir(f: Fighter, threat_dir: Vector3) -> Vector3:
	var side := f.path() - threat_dir * f.path().dot(threat_dir)
	if side.length() < 0.2:
		side = f.basis.x
	return side.normalized() + Vector3.UP * 0.15


## 先滾轉、再沿機背方向拉桿，回傳實際用掉的轉彎率
func _rotate_to(f: Fighter, want: Vector3, rate: float, dt: float, soft := 0.1) -> float:
	var fw := f.fwd()
	var ang := fw.angle_to(want)
	var turn := (want - fw * fw.dot(want)).normalized()
	# 滾轉：把機背轉向要去的方向；航向已對準時回到水平
	var up := Vector3.UP + turn * clampf(ang / 0.25, 0.0, 1.0) * 4.0
	up -= fw * up.dot(fw)
	var roll := 0.0
	if up.length() > 0.15:
		roll = f.basis.y.signed_angle_to(up, fw)
	f.roll_v = move_toward(f.roll_v, clampf(roll * 8.0, -ROLL_RATE, ROLL_RATE), 32.0 * dt)
	var b := f.basis.rotated(fw, f.roll_v * dt)
	# 拉桿：機背還沒對準時使不上力；小角度修正靠方向舵
	var grip := lerpf(1.0, clampf(b.y.dot(turn), 0.12, 1.0), clampf((ang - 0.06) / 0.15, 0.0, 1.0))
	var step := minf(ang, rate * grip * clampf(ang / soft, 0.0, 1.0) * dt)
	if ang > 0.0005:
		var axis := fw.cross(want)
		axis = b.x if axis.length() < 0.001 else axis.normalized()
		b = b.rotated(axis, step)
	f.basis = b.orthonormalized()
	_set_stick(f, roll, step / dt / maxf(rate, 0.01), 0.0, dt)
	return step / dt


## 有慣性的飛行：機頭先轉出攻角，升力再把航跡慢慢拉過去。
## turn 是航跡在最大攻角時的轉彎率。
func _fly(f: Fighter, want: Vector3, turn: float, throttle: float, room: float, dt: float) -> void:
	var v := f.track
	var nose := f.fwd()
	var old_vel := f.vel()
	var ace := f.wind or f.drift
	var aoa_max := WIND_AOA if ace else AOA_MAX
	var pitch := WIND_PITCH * _wind_power(f) if ace else PITCH_RATE
	var stall := f.move >= Fighter.Move.COBRA
	if stall and room < 250.0:                        # 太低就放棄花式動作
		f.move = Fighter.Move.NONE
		stall = false
	# 機頭目標：朝要去的方向，但攻角不超過上限
	var err := v.angle_to(want)
	var aim := want
	if err > aoa_max:
		var axis := v.cross(want)
		axis = f.basis.x if axis.length() < 0.001 else axis.normalized()
		aim = v.rotated(axis, aoa_max)
	var pull := (want - v * v.dot(want)).normalized()
	var roll := 0.0
	var spin := Vector3.ZERO
	if stall:
		spin = _stall_spin(f, dt)
	else:
		var up := Vector3.UP + pull * clampf(err / 0.25, 0.0, 1.0) * 4.0
		up -= nose * up.dot(nose)
		if up.length() > 0.15:
			roll = f.basis.y.signed_angle_to(up, nose)
			# 左右換邊時從正面滾過去，不要翻到機腹朝天那側
			var level := Vector3.UP - nose * nose.y
			if level.length() > 0.3:
				var now := level.signed_angle_to(f.basis.y, nose)
				var goal := level.signed_angle_to(up, nose)
				if absf(now) < 2.3 and absf(goal) < 2.3:
					roll = goal - now
		# 三軸分開控制：升降舵管上下、方向舵管左右，滾轉由副翼負責
		var body := f.basis.inverse() * aim
		var up_err := atan2(body.y, maxf(-body.z, 0.05))
		var side_err := atan2(-body.x, maxf(-body.z, 0.05))
		var grip := lerpf(1.0, clampf(f.basis.y.dot(pull), 0.0, 1.0), clampf((err - 0.06) / 0.15, 0.0, 1.0))      # 機背還沒轉到位時先不拉
		var elevator := clampf(up_err * 7.0, -pitch * PUSH_SHARE, pitch) * grip
		var rudder := clampf(side_err * 5.0, -YAW_RATE, YAW_RATE)
		spin = f.basis.x * elevator + f.basis.y * rudder
	f.spin = f.spin.move_toward(spin, PITCH_ACCEL * dt)
	f.roll_v = move_toward(f.roll_v, clampf(roll * 6.0, -ROLL_RATE, ROLL_RATE), ROLL_ACCEL * dt)
	var b := f.basis.rotated(nose, f.roll_v * dt)
	if f.spin.length() > 0.0001:
		b = b.rotated(f.spin.normalized(), f.spin.length() * dt)
	f.basis = b.orthonormalized()
	nose = f.fwd()
	_set_stick(f, roll, f.spin.dot(f.basis.x) / pitch, -f.spin.dot(f.basis.y) / YAW_RATE, dt)
	# 升力：攻角越大轉得越快，超過臨界就失速、只剩阻力
	var aoa := v.angle_to(nose)
	var lift := aoa / aoa_max if aoa < aoa_max else lerpf(1.0, 0.25, clampf((aoa - aoa_max) / 0.6, 0.0, 1.0))
	f.lift = lerpf(f.lift, lift, 1.0 - exp(-dt / (LIFT_LAG * (0.7 if ace else 1.0))))      # 升力要時間建立，航跡才有慣性
	var used := minf(turn * f.lift, aoa / dt)
	if aoa > 0.0005:
		var axis := v.cross(nose)
		if axis.length() > 0.0005:
			v = v.rotated(axis.normalized(), used * dt)
	if ace:
		f.track = v.normalized()
		if not stall:
			_wind_speed(f, throttle, err, dt)
			f.speed = maxf(170.0, f.speed - (GRAVITY * v.y * 0.8 + 52.0 * pow(used / (TURN_RATE * WIND_TURN), 2.0)) * dt)      # 王牌也逃不過重力和轉彎的代價
		else:                                         # 花式動作時機身當減速板，停在半空
			f.speed = move_toward(f.speed, 150.0, 170.0 * dt * clampf(aoa, 0.0, 1.0))
			f.sweep = move_toward(f.sweep, 0.0, 1.5 * dt)
		f.turn_accel = f.turn_accel.lerp((f.vel() - old_vel) / dt, 1.0 - exp(-2.2 * dt))
		f.pos += f.vel() * dt
		f.pos.y = maxf(f.pos.y, Terrain.height(f.pos) + 40.0)
		return
	f.power = move_toward(f.power, throttle, 1.6 * dt)      # 引擎和減速板反應都要時間
	var thrust := THRUST_REAL * f.gear * maxf(f.power, 0.0)
	var drag := DRAG * f.speed * f.speed / f.gear + TURN_COST_REAL * pow(used / TURN_RATE, 2.0) - 34.0 * minf(f.power, 0.0)
	if aoa > aoa_max:
		drag += 210.0 * pow(sin(minf(aoa, PI * 0.5)), 2.0) * minf(pow(f.speed / 300.0, 2.0), 1.6)
	if f.agm > 0:
		drag += 5.0
	var vel := v * f.speed + nose * thrust * dt - v * drag * dt
	vel -= v * GRAVITY * v.y * dt
	vel.y -= GRAVITY * clampf((STALL_SPEED + 50.0 - f.speed) / 60.0, 0.0, 1.0) * dt     # 太慢就往下掉
	var now := clampf(vel.length(), 70.0, 720.0)
	f.accel = lerpf(f.accel, (now - f.speed) / dt, 1.0 - exp(-4.0 * dt))
	f.throttle = f.power
	f.track = vel.normalized()
	f.speed = now
	f.turn_accel = f.turn_accel.lerp((f.vel() - old_vel) / dt, 1.0 - exp(-2.2 * dt))
	f.pos += f.vel() * dt
	f.pos.y = maxf(f.pos.y, Terrain.height(f.pos) + 40.0)


## 操縱面的位置：滾轉看還差多少角度，俯仰和偏航看目前的角速度
func _set_stick(f: Fighter, roll: float, pitch: float, yaw: float, dt: float) -> void:
	var want := Vector3(clampf(roll * 2.2 - f.roll_v * 0.12, -1.0, 1.0), clampf(pitch, -1.0, 1.0), clampf(yaw, -1.0, 1.0))
	f.stick = f.stick.lerp(want, 1.0 - exp(-12.0 * dt))


## ACE 隊和 SHADOW 22 的能力倍率。排名：ACE1 > SHADOW 22 > 其他 ACE
func _wind_power(f: Fighter) -> float:
	if f.stagger_t > 0.0:
		return 0.55
	if f.tired_t > 0.0:
		return 0.3
	return 1.0 if f.prime else (0.92 if f.drift else 0.85 * JOB_TURN[f.job])


## 速度直接朝油門要的值靠攏：不受重力，轉彎也不掉速；但會主動收油門，讓弧線留在畫面裡
func _wind_speed(f: Fighter, throttle: float, err: float, dt: float) -> void:
	f.power = move_toward(f.power, throttle, 2.5 * dt)
	var top: float = PRIME_TOP if f.prime else JOB_TOP[f.job] + (70.0 if f.charge_t > 0.0 else 0.0)
	var goal := remap(clampf(f.power, -1.0, 1.0), -1.0, 1.0, 230.0, top)
	if err > 0.5:
		goal = minf(goal, 340.0)
	elif f.target and f.state != Fighter.State.STRIKE and f.target.pos.distance_to(f.pos) < 1800.0:
		goal = minf(goal, maxf(f.target.speed + 130.0, 380.0))      # 纏鬥時不要一閃而過
	if f.tired_t > 0.0:
		goal = minf(goal, 260.0)
	var now := move_toward(f.speed, goal, (WIND_THRUST if f.prime else JOB_THRUST[f.job]) * dt)
	f.accel = lerpf(f.accel, (now - f.speed) / dt, 1.0 - exp(-4.0 * dt))
	f.speed = now
	f.throttle = f.power
	# 可變翼：慢時展開好轉彎，快時收成三角形；做花式動作時全開
	var fold := 0.0 if f.move >= Fighter.Move.COBRA else smoothstep(360.0, 540.0, f.speed)
	f.sweep = move_toward(f.sweep, fold, 0.9 * dt)


## 花式動作：一次做一個、做完整，而且只在有意義的時候做
func _wind_move(f: Fighter) -> void:
	if f.move != Fighter.Move.NONE or f.move_cd > 0.0 or f.target == null or f.state == Fighter.State.STRIKE and f.egress_t <= 0.0:
		return
	if f.pos.y - Terrain.height(f.pos) < 700.0:
		return
	var to := f.target.pos - f.pos
	var ang := f.fwd().angle_to(to)
	if f.threat and f.threat.pos.distance_to(f.pos) < 550.0 and f.speed < 480.0 and f.fwd().angle_to(to) > 0.9:      # 正在打人時不耍花招；讓咬尾的敵機衝到前面
		_begin_move(f, Fighter.Move.COBRA if rng.randf() < 0.6 else Fighter.Move.KULBIT)
	elif ang > 2.1 and to.length() < 2600.0:                       # 目標在身後，停在半空掉頭
		_begin_move(f, Fighter.Move.J_TURN)
	else:
		return
	f.move_cd = rng.randf_range(12.0, 18.0)


## ACE 隊邊飛邊補飛彈；飛彈逼近時側閃讓它落空
func _wind(f: Fighter, dt: float) -> void:
	f.stagger_t -= dt
	f.shy_t -= dt
	f.stress = 0.0
	f.dodge_cd -= dt
	f.rearm_t += dt
	if f.rearm_t > (PRIME_REARM if f.prime else WIND_REARM):
		f.rearm_t = 0.0
		f.missiles = mini(f.missiles + 1, PRIME_MISSILES if f.prime else 8)
	for m in missiles:
		if m.target == f and f.dodge_cd <= 0.0 and m.pos.distance_to(f.pos) < 260.0:
			if f.manned and rush != Rush.NONE:      # 全攻擊：他不閃，交給後座
				continue
			if f.manned:                  # 燕子自己會閃一枚，接下來十幾秒要靠後座
				f.dodge_cd = 9.0
				_slip(f, m)
				continue
		if m.target == f and f.dodge_cd <= 0.0 and not f.manned and m.pos.distance_to(f.pos) < 260.0:      # 招牌側閃要喘口氣才能再用，連續飛彈就危險了
			f.dodge_cd = 4.5 if f.prime else 6.5
			if m.owner and m.owner.drift and rng.randf() < (0.15 if f.prime else 0.7):
				_stagger(f, m.owner)
			_slip(f, m)
			if m.owner == null:       # 地面發射的防空飛彈：閃得掉，但得放棄這次進場
				_driven_off(f)


## 側閃，讓飛彈從旁邊飛過去
func _slip(f: Fighter, m: Missile) -> void:
	m.target = null
	m.life = minf(m.life, 1.2)
	if f.move == Fighter.Move.NONE and f.state != Fighter.State.STRIKE:
		_begin_move(f, Fighter.Move.BARREL)          # 用一個桶滾從飛彈旁邊繞過去
		f.move_cd = 3.0
	_emit("evaded", f)


## SHADOW 22：也會側閃，但要喘口氣才能再閃，所以連續攻勢打得到他
func _drift(f: Fighter, dt: float) -> void:
	f.dodge_cd -= dt
	f.tired_t -= dt
	for a in fighters:                # 只有 ACE1 緊咬不放，才會把他逼到極限
		if a.prime and a.flying() and a.target == f and a.pos.distance_to(f.pos) < 2200.0:
			f.pressure += dt
	if f.pressure > TIRE_TIME:
		f.pressure = 0.0
		f.tired_t = 15.0
		_emit("tired", f)
	if f.tired_t > 0.0:
		return
	for m in missiles:
		if m.target == f and f.dodge_cd <= 0.0 and m.pos.distance_to(f.pos) < 260.0:
			f.dodge_cd = 5.0
			if m.owner and m.owner.prime and rng.randf() < 0.6:
				continue              # ACE1 的飛彈連 22 也常常閃不掉
			_slip(f, m)


## ACE 會被 SHADOW 22 逼退：一時轉不動，也開不了火
func _stagger(f: Fighter, by: Fighter) -> void:
	if f.stagger_t > -5.0:            # 逼退後有幾秒緩衝，不會被連續壓制
		return
	f.stagger_t = 2.5
	f.lock = 0.0
	_emit("clash", f, {"target": by})


## 過失速機動直接控制機頭，航跡靠慣性繼續往前
func _stall_spin(f: Fighter, dt: float) -> Vector3:
	f.move_t += dt
	var nose := f.fwd()
	var aoa := nose.angle_to(f.track)
	var t := f.move_t
	if t > f.move_len:
		f.move = Fighter.Move.NONE
	match f.move:
		Fighter.Move.COBRA:
			if t < 1.05:                      # 機頭拉過垂直，整架飛機當減速板
				return f.basis.x * clampf((1.8 - aoa) * 5.0, 0.0, 3.6)
			if aoa < 0.2:
				f.move = Fighter.Move.NONE
			return nose.cross(f.track).normalized() * minf(aoa * 4.0, 2.8)
		Fighter.Move.KULBIT:
			f.flip += f.spin.dot(f.basis.x) * dt
			if f.flip > TAU - 0.25:           # 原地翻一圈
				f.move = Fighter.Move.NONE
			return f.basis.x * clampf((TAU - f.flip) * 5.0, 0.6, 3.7)
		Fighter.Move.J_TURN:
			if t < 0.55:
				return f.basis.x * 2.8
			# 停在半空把機頭轉向後方，再用推力加速離開
			var goal := -Vector3(f.move_ref.x, 0, f.move_ref.z).normalized()
			if f.target and f.target.flying():
				goal = f.pos.direction_to(f.target.pos)
			var left := nose.angle_to(goal)
			if left < 0.2 and aoa < 0.5:
				f.move = Fighter.Move.NONE
			var axis := nose.cross(goal)
			return (f.basis.y if axis.length() < 0.05 else axis.normalized()) * minf(left * 4.0, 2.6)
	return Vector3.ZERO


# ---------------------------------------------------------------- 空戰機動

func _begin_move(f: Fighter, kind: Fighter.Move, power := 1.15) -> void:
	f.move = kind
	f.move_t = 0.0
	f.move_cd = rng.randf_range(7.0, 12.0)            # 花招不連發，做完一個就好好打
	f.move_power = power
	f.move_ref = f.path()
	f.flip = 0.0
	f.move_len = [0.0, rng.randf_range(1.4, 2.2), 4.5 if f.inert else 2.4, (7.0 if f.inert else rng.randf_range(3.0, 4.6)), 1.9, 2.3, 4.0, 4.0, 2.6, 2.6, 5.0][kind]
	f.move_side = 1.0 if rng.randf() < 0.5 else -1.0
	if f.threat and kind in [Fighter.Move.BREAK, Fighter.Move.SCISSORS]:
		# 迎著咬尾的敵機轉，逼對方衝過頭
		f.move_side = signf(f.basis.x.dot(f.threat.pos - f.pos))
		if f.move_side == 0.0:
			f.move_side = 1.0
	f.jink_t = 0.6 if f.inert and kind == Fighter.Move.SCISSORS else 0.0
	_explain(f, kind)
	if kind >= Fighter.Move.COBRA:
		_emit("stunt", f)
	elif not f.npc and f.why != "":
		_emit("maneuver", f)


## 記下這個機動是為了誰、想達成什麼，鏡頭和字幕才能把原因拍進來
func _explain(f: Fighter, kind: Fighter.Move) -> void:
	f.why = ""
	f.why_foe = null
	f.why_missile = null
	var m := incoming(f)
	if m and m.pos.distance_to(f.pos) < 1600.0:
		f.why_missile = m
		f.why = {Fighter.Move.BARREL: "桶滾，從飛彈旁邊繞過去", Fighter.Move.SPLIT_S: "俯衝換速度，讓飛彈追不上", Fighter.Move.LOOP: "拉高翻轉，逼飛彈大角度轉彎"}.get(kind, "最後一刻急轉，讓飛彈轉不過來")
		return
	if f.threat and f.threat.pos.distance_to(f.pos) < 1500.0:
		f.why_foe = f.threat
		var who := f.threat.callsign
		f.why = {Fighter.Move.COBRA: "急停，逼身後的%s衝過頭", Fighter.Move.KULBIT: "原地翻一圈，讓身後的%s衝到前面", Fighter.Move.J_TURN: "停在半空掉頭，正面迎向%s",
			Fighter.Move.BREAK: "急轉，甩掉咬尾的%s", Fighter.Move.JINK: "蛇行，讓%s瞄不準", Fighter.Move.SCISSORS: "剪刀機動，逼%s飛到自己前面", Fighter.Move.BARREL: "桶滾，躲開%s的射線",
			Fighter.Move.BRAKE: "減速翻滾，騙%s衝過頭", Fighter.Move.SPLIT_S: "往下翻，從%s眼前脫離", Fighter.Move.LOOP: "拉高翻轉，換到%s的上方"}.get(kind, "擺脫%s") % who
	elif f.target and f.target.flying() and f.target.pos.distance_to(f.pos) < 2600.0:
		f.why_foe = f.target
		f.why = {Fighter.Move.J_TURN: "%s在身後，原地掉頭反咬", Fighter.Move.LOOP: "%s在身後，翻上去再咬回來", Fighter.Move.SPLIT_S: "%s在身後，翻下去再咬回來",
			Fighter.Move.BARREL: "太快了，桶滾消掉速度，留在%s後面"}.get(kind, "搶到%s的六點鐘") % f.target.callsign


## 依個性、速度、高度挑一個防禦機動
func _defensive_move(f: Fighter, power := 1.15) -> void:
	var w := {Fighter.Move.BREAK: 1.0, Fighter.Move.JINK: 0.6, Fighter.Move.SCISSORS: 0.8, Fighter.Move.BARREL: 1.0}
	match f.persona:
		"vet": w[Fighter.Move.SCISSORS] = 1.8
		"rookie": w = {Fighter.Move.BREAK: 1.6, Fighter.Move.JINK: 1.6, Fighter.Move.BARREL: 0.4}
		"ace": w[Fighter.Move.BARREL] = 1.8
		"care": w[Fighter.Move.BREAK] = 1.6
	if f.threat and f.threat.pos.distance_to(f.pos) < 700.0 and f.speed > 300.0 and f.persona != "rookie":
		w[Fighter.Move.BRAKE] = 1.6
	if _can_split(f):
		w[Fighter.Move.SPLIT_S] = 1.3
	if _can_loop(f):
		w[Fighter.Move.LOOP] = 1.1
	if f.inert and f.threat:
		# 剪式要對方貼近才逼得出衝過頭；太遠就減速等於當靶子，該硬轉
		var gap := f.threat.pos.distance_to(f.pos)
		w[Fighter.Move.SCISSORS] = float(w.get(Fighter.Move.SCISSORS, 0.4)) * (2.0 if gap < 380.0 else 0.1)
		w[Fighter.Move.BREAK] = float(w[Fighter.Move.BREAK]) * (2.5 if gap > 380.0 else 0.8)
		w[Fighter.Move.JINK] = float(w[Fighter.Move.JINK]) * (1.5 if f.threat.firing else 0.3)
		if _can_stall(f) and gap < 650.0:
			w[Fighter.Move.COBRA] = 1.4
			w[Fighter.Move.KULBIT] = 0.7
	var total := 0.0
	for k: int in w:
		total += w[k]
	var x := rng.randf() * total
	for k: int in w:
		x -= w[k]
		if x <= 0.0:
			_begin_move(f, k as Fighter.Move, power)
			return


## 過失速機動只有王牌做得來，而且要有高度、不能太快
func _can_stall(f: Fighter) -> bool:
	return (f.persona == "ace" or f.shadow > 0 and f.shadow < 100) and f.speed > 230.0 and f.speed < 430.0 and f.pos.y - Terrain.height(f.pos) > 900.0


func _can_split(f: Fighter) -> bool:
	return f.speed < 450.0 and f.pos.y - Terrain.height(f.pos) > 1500.0


func _can_loop(f: Fighter) -> bool:
	return f.speed > 360.0 and f.pos.y < CEILING - 900.0


## 目前機動要飛的方向
func _move_dir(f: Fighter, dt: float) -> Vector3:
	var fw := f.path()
	f.move_t += dt
	if f.move_t > f.move_len:
		f.move = Fighter.Move.NONE
		return fw
	var right := Vector3(-fw.z, 0, fw.x)
	right = f.basis.x if right.length() < 0.2 else right.normalized()
	match f.move:
		Fighter.Move.BREAK:
			return fw * 0.2 + right * f.move_side + Vector3.UP * 0.12
		Fighter.Move.JINK when not f.inert:
			f.jink_t -= dt
			if f.jink_t <= 0.0:
				f.jink_t = rng.randf_range(0.5, 0.9)
				f.jink = right * (1.0 if rng.randf() < 0.5 else -1.0) + Vector3.UP * rng.randf_range(-0.9, 0.9)
			return fw * 0.4 + f.jink
		Fighter.Move.JINK when f.inert:
			# 蛇行：一定左右交替，每段長短不一、高低也變，讓對方抓不到節奏
			f.jink_t -= dt
			if f.jink_t <= 0.0:
				var first := f.move_t < 0.05
				if not first:
					f.move_side = -f.move_side
				f.jink_t = rng.randf_range(0.5, 0.65) if first else rng.randf_range(0.8, 1.25)
				f.jink = Vector3.UP * rng.randf_range(-0.45, 0.45)
			return fw * 0.2 + right * f.move_side + f.jink
		Fighter.Move.SCISSORS when f.inert:
			# 剪式：沿原航向這條軸線左右交叉，前進得比對方慢，等他衝到前面
			var axis := Vector3(f.move_ref.x, 0, f.move_ref.z).normalized()
			var flat := Vector3(fw.x, 0, fw.z).normalized()
			var off := flat.signed_angle_to(axis, Vector3.UP) * f.move_side       # 已經偏離軸線多少
			var foe := f.threat if f.threat else f.target
			f.jink_t -= dt
			if f.jink_t <= 0.0 and (off > 0.8 or f.move_t > 0.3 and foe and off > 0.35 and signf(axis.cross(Vector3.UP).dot(foe.pos - f.pos)) == -f.move_side):
				f.move_side = -f.move_side        # 切夠深，或他已經滑到另一側，就反轉
				f.jink_t = 0.8
			if foe and foe.flying() and f.move_t > 1.0:
				var to := foe.pos - f.pos
				if fw.dot(to.normalized()) > 0.35:       # 他衝到前面了，換我咬他
					f.move = Fighter.Move.NONE
					f.target = foe
					f.defend_t = 0.0
			return fw * 0.15 + right * f.move_side + Vector3.UP * 0.25
		Fighter.Move.SCISSORS:
			var s := f.move_side * (1.0 if fmod(f.move_t, 2.4) < 1.2 else -1.0)
			return fw * 0.25 + right * s + Vector3.UP * 0.2
		Fighter.Move.BARREL, Fighter.Move.BRAKE:
			# 機頭繞著原航向畫圓錐，整架飛機走螺旋
			var side := f.move_ref.cross(Vector3.UP)
			side = Vector3.RIGHT if side.length() < 0.1 else side.normalized()
			var spin := side.rotated(f.move_ref, f.move_side * (PI * 0.5 + 3.9 * f.move_t))
			return f.move_ref + spin * 0.36
		Fighter.Move.SPLIT_S, Fighter.Move.LOOP:
			var back := -Vector3(f.move_ref.x, 0, f.move_ref.z).normalized()
			if fw.dot(back) > 0.88:
				f.move = Fighter.Move.NONE
			var v := Vector3.DOWN if f.move == Fighter.Move.SPLIT_S else Vector3.UP
			return v + back * 0.12 if fw.dot(v) < 0.8 and fw.dot(back) < 0.1 else back
	return fw


# ---------------------------------------------------------------- 武器

func _weapons(f: Fighter, dt: float) -> void:
	f.firing = false
	if not armed or f.stagger_t > 0.0:
		return
	if f.state == Fighter.State.STRIKE and f.goal and f.egress_t <= 0.0:
		_strike_weapons(f)
	var t := f.target
	if t == null or not t.flying() or f.state in [Fighter.State.EVADE, Fighter.State.PANIC, Fighter.State.RETREAT]:
		f.lock = 0.0
	else:
		var to := t.pos - f.pos
		var d := to.length()
		var ang := f.fwd().angle_to(to)
		var ordered := 1.0
		f.special_cd -= dt
		if f.special > 0 and f.special_cd <= 0.0 and (_tick + f.id) % 10 == 0 and _special(f):
			return
		# 飛彈鎖定
		var reach: float = MISSILE_RANGE * (1.4 if f.boss == 1 else 1.0) * JOB_SIGHT[f.job]
		if f.team == 0:
			reach *= _sight * (1.0 + AWACS_RANGE * mission.awacs) * (0.55 if has_asset("JAMMER") else 1.0)
		else:
			reach *= 1.2 if has_asset("EYE") else _sight
		if t.hidden_t > 0.0:              # 躲在雲裡，很難鎖定
			reach *= 0.35
		if d < reach and d > 600.0 and ang < 0.45 and sees(f, t):
			f.lock += dt * (2.6 if f.prime else (1.6 if f.wind else 1.0)) * (0.4 + f.skill) * ordered * (1.35 if f.team == 1 and has_asset("COMMAND") else 1.0) * (1.0 + 0.2 * mission.awacs if f.team == 0 else 1.0) * (2.2 if t.npc and is_ace(f) else 1.0)
			if f.lock > 1.8 and f.missiles > 0 and f.missile_cd <= 0.0:
				_launch(f, t)
		else:
			f.lock = maxf(0.0, f.lock - dt * 2.0)
		# 機砲：機頭對準預判的提前點才開火，子彈沿機頭方向直線飛出
		var miss := f.fwd().angle_to(gun_aim(f, t))
		var window := 0.02 + 20.0 / maxf(d, 1.0)
		if d < GUN_RANGE and miss < window * (1.8 if f.burst_t > 0.0 else 1.0):
			if f.burst_t <= 0.0:
				_emit("guns", f, {"target": t})
			f.burst_t = 0.35       # 稍微偏離時仍把這一輪打完
		if f.burst_t > 0.0 and d < GUN_RANGE * 1.2:
			f.firing = true
			if f.gun_cd <= 0.0:
				f.gun_cd = GUN_INTERVAL
				_fire(f, ordered)
	if f.manned and not (op and op.ground_time()):
		_ace_fire(f)
	var m := incoming(f)
	if m and not f.manned and f.flares > 0 and f.tired_t <= 0.0 and f.flare_cd <= 0.0 and m.pos.distance_to(f.pos) < 950.0:
		f.flares -= 1
		f.flare_cd = 2.2
		_emit("flare", f)
		for k in missiles:
			if f.npc and k.owner and is_ace(k.owner):      # 熱焰彈騙不過王牌的飛彈
				continue
			if k.target == f and rng.randf() < 1.0 - (1.0 - f.evasion * 0.35) * _shelter(f) - (0.25 if k.kind == Missile.Kind.LANCE else 0.0):
				k.target = null
				k.life = minf(k.life, 1.5)
				_emit("evaded", f)


## 被掩護或奉命脫離的人比較難被打中（1 = 沒有保護）
func _shelter(f: Fighter) -> float:
	if f.state == Fighter.State.RETREAT:
		return 0.5
	return 0.6 if f.covered_t > 0.0 else 1.0


## 對地：進入射程且機頭對準就發射，貼近時用機砲掃射
func _strike_weapons(f: Fighter) -> void:
	var to := f.goal.pos - f.pos
	var d := to.length()
	if d < 1300.0:                    # 掃射要瞄移動目標的前方
		to += f.goal.vel() * d / (MUZZLE_SPEED + f.speed)
	var ang := f.fwd().angle_to(to)
	if f.agm > 0 and not f.manned and d < AGM_RANGE and ang < 0.2 and f.missile_cd <= 0.0 and _agm_on(f.goal) * AGM_DAMAGE < f.goal.hp and sees(f, f.goal):
		f.agm -= 1
		f.missile_cd = 0.8 if (f.flight == HEAVY_SQUAD or f.flight == NAVAL_SQUAD and f.goal.place == "sea") and f.team == 0 else 2.2      # 打擊機一趟就能連射好幾發
		var m := Missile.new()
		_mid += 1
		m.id = _mid
		m.owner = f
		m.ground = f.goal
		m.pos = f.pos - f.basis.y * 6.0
		m.prev_pos = m.pos
		m.dir = f.fwd()
		m.speed = f.speed + 150.0
		missiles.append(m)
		_emit("rifle", f, {"group": f.goal.name})
	elif d < 1300.0 and ang < 0.06 and f.gun_cd <= 0.0:
		f.firing = true
		f.gun_cd = GUN_INTERVAL
		_fire(f)
	elif d < 1300.0 and ang < 0.06:
		f.firing = true


## 射手認為該瞄準的方向。用目標現在的速度，加上部分目前的轉彎來預判；
## 子彈飛行途中目標若改變動作，預判就會落空。
func gun_aim(f: Fighter, t: Fighter) -> Vector3:
	var to := t.pos - f.pos
	var tof := to.length() / (MUZZLE_SPEED + f.speed)
	for i in 2:
		tof = (to + t.vel() * tof).length() / (MUZZLE_SPEED + f.speed)
	var seen := t.vel() - t.turn_accel * (0.34 - 0.28 * f.skill)      # 判斷慢半拍，技術越好越接近實際
	var lead := to + seen * tof + t.turn_accel * (0.5 * tof * tof * (0.35 + 0.6 * f.skill))
	return lead + f.aim_err * lead.length()


func _fire(f: Fighter, ordered := 1.0) -> void:
	var b := Bullet.new()
	b.owner = f
	b.team = f.team
	b.pos = f.pos + f.fwd() * 18.0
	b.prev_pos = b.pos
	var spread := 0.0032
	var dir := f.fwd() + Vector3(rng.randfn(0, spread), rng.randfn(0, spread), rng.randfn(0, spread))
	b.vel = dir.normalized() * (MUZZLE_SPEED + f.speed)
	b.damage = GUN_DAMAGE * ordered
	_add_bullet(b)


## 子彈走直線，所以射出時就能排除掉離彈道太遠的目標，不必每一步檢查全場
func _add_bullet(b: Bullet) -> void:
	var dir := b.vel.normalized()
	var reach := b.vel.length() * b.life
	for t in fighters:
		if t.team == b.team or not t.flying():
			continue
		var to := t.pos - b.pos
		var along := to.dot(dir)
		if along > -200.0 and along < reach + 500.0 and (to - dir * along).length_squared() < 360000.0:
			b.near.append(t)
	if b.team == 0:
		for g in grounds:
			if g.team == 1 and g.alive():
				var to := g.pos - b.pos
				var along := to.dot(dir)
				if along > -50.0 and along < reach + 100.0 and (to - dir * along).length() < g.radius + 90.0:
					b.low.append(g)
	bullets.append(b)


func _update_bullets(dt: float) -> void:
	for b in bullets:
		b.prev_pos = b.pos
		b.pos += b.vel * dt
		b.life -= dt
		for t in b.near:
			if not t.flying():
				continue
			# 以目標為原點看子彈走過的線段，避免高速穿過去沒判定到
			var from := b.prev_pos - t.prev_pos
			var to := b.pos - t.pos
			if minf(from.length_squared(), to.length_squared()) > 10000.0:
				continue
			if Geometry3D.get_closest_point_to_segment(Vector3.ZERO, from, to).length() < HIT_RADIUS:
				b.life = 0.0
				_emit("gun_hit", t, {"pos": b.pos})
				_credit = b.mine
				if b.mine:
					crew.last_hit = 0.15
				_damage(t, b.damage * _shelter(t), b.owner, false)
				_credit = false
				break
		if b.team == 0 and b.life > 0.0 and b.pos.y < 1500.0:
			for g in b.low:
				if g.alive() and Geometry3D.get_closest_point_to_segment(g.pos, b.prev_pos, b.pos).distance_squared_to(g.pos) < g.radius * g.radius:
					b.life = 0.0
					_emit("ground_hit", null, {"pos": b.pos})
					_hit_ground(g, b.damage * 0.6, b.owner)
					break
			if b.pos.y < 0.0:
				b.life = 0.0
	bullets = bullets.filter(func(b: Bullet) -> bool: return b.life > 0.0)


static func _special_of(f: Fighter) -> int:
	if f.wind:                        # ACE1 多目標、雨傘空爆（逼退追兵）、節拍高機動、紙鶴長程
		return [Missile.Kind.MULTI, Missile.Kind.BURST, Missile.Kind.AGILE, Missile.Kind.LANCE][f.slot % 4]
	if f.boss > 0:                    # 日晷、鐵冬、白后、信風、獨眼鯊
		return [0, Missile.Kind.LANCE, Missile.Kind.BURST, Missile.Kind.MULTI, Missile.Kind.AGILE, Missile.Kind.BURST][f.boss]
	if f.drift:
		return Missile.Kind.AGILE
	return -1 if f.shadow >= 100 else (Missile.Kind.LANCE if f.shadow % 2 else Missile.Kind.MULTI)


## 王牌的特殊飛彈。距離和角度合適才用，冷卻很長，每次都是一個場面
func _special(f: Fighter) -> bool:
	var t := f.target
	var d := t.pos.distance_to(f.pos)
	var ang := f.fwd().angle_to(t.pos - f.pos)
	if t.npc and not (f.special == Missile.Kind.MULTI):      # 好東西不浪費在雜兵身上
		return false
	var at: Array = [t]
	match f.special:
		Missile.Kind.LANCE:
			if d < 3500.0 or d > 10500.0 or ang > 0.5:
				return false
		Missile.Kind.AGILE:
			if d > 2800.0 or d < 500.0 or ang > 1.3:
				return false
		Missile.Kind.BURST:
			if d > 5500.0 or d < 1300.0 or ang > 0.4:
				return false
		Missile.Kind.MULTI:
			at = fighters.filter(func(o: Fighter) -> bool: return o.team != f.team and o.flying() and o.pos.distance_to(f.pos) < 6500.0 and f.fwd().angle_to(o.pos - f.pos) < 0.9 and sees(f, o)).slice(0, 4)
			if at.size() < 2:
				return false
	if not sees(f, t):
		return false
	f.special_cd = rng.randf_range(24.0, 32.0)
	for i in at.size():
		var m := Missile.new()
		_mid += 1
		m.id = _mid
		m.owner = f
		m.team = f.team
		m.kind = f.special as Missile.Kind
		m.target = at[i]
		m.pos = f.pos - f.basis.y * 6.0 + f.basis.x * (i - (at.size() - 1) * 0.5) * 6.0
		m.prev_pos = m.pos
		m.dir = (f.fwd() + f.basis.x * (i - (at.size() - 1) * 0.5) * 0.18).normalized()
		m.speed = f.speed + 220.0
		m.life = 7.0 if f.special == Missile.Kind.AGILE else MISSILE_LIFE
		missiles.append(m)
		_emit("missile_in", at[i], {"target": f})
	_emit("special", f, {"target": t, "kind": f.special, "count": at.size()})
	return true


func _launch(f: Fighter, t: Fighter) -> void:
	f.missiles -= 1
	f.missile_cd = 1.6 if f.prime else 3.0 if f.wind else (2.6 if t.npc and is_ace(f) else (4.5 if f.drift else 7.0))
	f.lock = 0.0
	var m := Missile.new()
	_mid += 1
	m.id = _mid
	m.owner = f
	m.team = f.team
	m.target = t
	m.pos = f.pos - f.basis.y * 6.0
	m.prev_pos = m.pos
	m.dir = f.fwd()
	m.speed = f.speed + 200.0
	missiles.append(m)
	_emit("launch", f, {"target": t})
	_emit("missile_in", t, {"target": f})
	t.stress += 25.0 * (1.0 - t.composure)
	if f.missiles == 0:
		_emit("no_missiles", f)


func _update_missile(m: Missile, dt: float) -> void:
	m.prev_pos = m.pos
	m.life -= dt
	# 火箭燃燒 2.5 秒後開始減速，遠距離發射容易被甩掉
	m.speed = move_toward(m.speed, MISSILE_SPEED * (1.4 if m.kind == Missile.Kind.LANCE else 1.0), 420.0 * dt) if m.life > MISSILE_LIFE - 4.0 or (m.swarm or m.kind == Missile.Kind.AGILE) and m.life > 4.0 else m.speed - 62.0 * dt
	if m.life <= 0.0:
		m.dead = true
		return
	if m.ground:
		m.flown += dt
		if m.ground.team == 1 and not m.checked and m.pos.distance_to(m.ground.pos) < 900.0:
			m.checked = true
			var heavy := m.owner != null and m.owner.team == 0 and (m.owner.flight == HEAVY_SQUAD or m.owner.flight == NAVAL_SQUAD and m.ground.place == "sea")      # 重型飛彈和掠海飛彈較難攔截
			if shielded() and (m.ground.key or m.ground.asset) and m.ground.kind not in ["ABM", "CRUISER"] and rng.randf() < (0.82 if m.ground.key else 0.35) * (1.0 - 0.9 * _laser(m)):
				m.dead = true
				_emit("shielded", m.owner, {"pos": m.pos, "told": time - _shield_told > 14.0})
				if time - _shield_told > 14.0:
					_shield_told = time
				return
			if rng.randf() < _cover(m.ground) * (0.4 if heavy else 1.0):      # 防空火網把對地飛彈打下來
				m.dead = true
				_emit("intercept", m.owner, {"pos": m.pos})
				return
		if m.ground.gone:
			m.ground = null
			m.dead = true
			return
		var aim := m.ground.pos - m.pos
		var turn := m.dir.angle_to(aim)
		if turn > 0.0005:
			m.dir = m.dir.rotated(m.dir.cross(aim).normalized(), minf(turn, (3.2 if m.swarm else 1.4) * dt)).normalized()
		m.pos += m.dir * m.speed * dt
		if Geometry3D.get_closest_point_to_segment(m.ground.pos, m.prev_pos, m.pos).distance_to(m.ground.pos) < maxf(28.0, m.ground.radius * 0.6):
			m.dead = true
			_emit("boom", null, {"pos": m.pos})
			_credit = m.mine
			_hit_ground(m.ground, (34.0 if m.swarm else 80.0 if m.mine else 220.0 if m.owner and m.owner.job == Fighter.Job.SNIPER and m.kind == Missile.Kind.LANCE else AGM_DAMAGE) * (NAVAL_BONUS if m.ground.place == "sea" and m.owner and m.owner.team == 0 and m.owner.flight == NAVAL_SQUAD else (HEAVY_BONUS if m.owner and m.owner.team == 0 and m.owner.flight == HEAVY_SQUAD else 1.0)) * (1.0 + (0.9 + 0.2 * kit[3]) * _laser(m)), m.owner)
			if m.mine:
				score.hits += 1
				crew.last_hit = 0.3
				score.lase += _laser(m)
				score.lased += 1
				bond(2.0 + 3.0 * _laser(m))
			_credit = false
			if m.mine and not m.swarm:        # 導引彈有爆炸範圍
				for o in grounds:
					if o != m.ground and o.team == 1 and o.alive() and o.pos.distance_to(m.pos) < 130.0:
						_credit = true
						_hit_ground(o, 45.0, m.owner)
						_credit = false
		return
	if m.target and not m.target.flying():
		m.target = null
	if m.target and m.owner != m.target:
		m.blind = 0.0 if sees(m, m.target) else m.blind + dt
		if m.blind > 0.5:             # 目標躲到山後面，導引頭看不到了
			if m.target.manned:
				score.dodges += 1
			_emit("evaded", m.target)
			m.target = null
	if m.target:
		var to := m.target.pos - m.pos
		# 導引頭看到的目標速度有延遲：平穩飛行沒差，突然變向就會瞄錯地方
		m.seen_vel = m.seen_vel.lerp(m.target.vel(), 1.0 - exp(-dt / SEEKER_LAG)) if m.seen_vel else m.target.vel()
		var lead := to + m.seen_vel * (to.length() / m.speed)
		var ang := m.dir.angle_to(lead)
		var nimble: float = MISSILE_TURN * [1.0, 0.95, 0.9, 2.1, 0.8][m.kind] * (1.6 if m.owner and m.owner.manned and not m.mine else 1.0)      # 燕子只在會中的時候出手
		if m.swarm:
			m.dir = m.dir.rotated(m.dir.cross(lead).normalized(), minf(ang, 3.0 * dt)).normalized() if ang > 0.0005 else m.dir
		elif ang > 1.0:          # 目標甩出導引頭視野
			_emit("evaded", m.target)
			m.target = null
		elif ang > 0.0005:
			m.dir = m.dir.rotated(m.dir.cross(lead).normalized(), minf(ang, nimble * clampf(to.length() / MISSILE_CLOSE, 0.1, 1.0) * dt)).normalized()
	m.pos += m.dir * m.speed * dt
	if m.pos.y < 2500.0 and (_tick + m.id) % 4 == 0 and m.pos.y < Terrain.height(m.pos):      # 撞山
		m.dead = true
		_emit("boom", null, {"pos": m.pos})
		return
	if m.target and Geometry3D.get_closest_point_to_segment(m.target.pos, m.prev_pos, m.pos).distance_to(m.target.pos) < (95.0 if m.kind == Missile.Kind.BURST else 14.0):
		m.dead = true
		_emit("boom", null, {"pos": m.pos})
		var struck := m.target
		if m.mine:
			score.hits += 1
			crew.last_hit = 0.3
			bond(2.5)
		if struck.manned:
			bond(-8.0)
		_credit = m.mine
		_damage(struck, 38.0 if m.swarm else 95.0 if m.mine else MISSILE_DAMAGE * [1.0, 1.25, 0.8, 1.0, 0.7][m.kind] * (1.8 if m.owner and m.owner.manned else 1.0), m.owner, true)
		_credit = false
		salvo_hits += int(m.salvo and not struck.flying())


## 王牌：ACE 隊、各國王牌、SHADOW。被擊落也一定生還
static func is_ace(f: Fighter) -> bool:
	return f.wind or f.boss > 0 or f.shadow > 0


func _damage(t: Fighter, amount: float, by: Fighter, big: bool) -> void:
	if not t.flying():
		return
	if t.team == 0:                   # 預警機提早示警，來得及避開要害
		amount *= 1.0 - 0.1 * mission.awacs
	if t.npc and by and is_ace(by):      # 王牌對正規軍是一面倒的屠殺
		amount *= 2.2
	elif t.boss > 0 or t.shadow > 0 and t.shadow < 100:      # 雜兵傷不了王牌，要精英才壓得住
		amount *= 0.2 if by == null or by.npc else 0.65
	if t.wind:
		if by and by.drift and rng.randf() < (0.02 if t.prime else 0.15):
			_stagger(t, by)
		elif by == null and rng.randf() < 0.1:      # 防空砲逼得他拉開
			_driven_off(t)
		amount *= ((0.09 if rush != Rush.NONE else 0.25) if t.manned else 0.42) if t.prime else JOB_ARMOR[t.job]
		if t.manned and t.hp <= amount and not saved_once:      # 第一次撐不住，燕子硬把飛機拉回來
			saved_once = true
			t.hp = 32.0
			for k in missiles:
				if k.target == t:
					k.target = null
			_emit("last_stand", t)
			return
	if t.tired_t > 0.0 and by and by.prime:
		amount *= 2.5                 # 露出破綻時，ACE1 一擊就能分出勝負
	if t.drift and not (by and by.prime):
		amount *= 0.6                 # 22 總能避開要害，只有 ACE1 打得穿
	var before := t.hp
	t.hp -= amount
	t.stress += amount * 0.9 * (1.0 - t.composure)
	if t.hp > 0.0:
		if before > 35.0 and t.hp <= 35.0:
			_emit("hp_low", t)
		elif big:
			_emit("hit", t)
		if big:
			var saved_one: Fighter = _rescue(t, by) if by else null
			if saved_one:   # 咬尾的敵機被打到，只能放棄追擊
				t.defend_t = 5.0
				saved_one.threat = null
		return
	t.hp = 0.0
	t.threat = null
	if _credit:
		score.kills += 1
		bond(5.0)
		_emit("my_kill", seat, {"pos": t.pos, "name": t.callsign})
	t.fate = Fighter.Fate.KIA if not is_ace(t) and rng.randf() < KIA_CHANCE else Fighter.Fate.EJECTED
	if by:
		by.kills += 1
	_emit("down", t, {"target": by, "pos": t.pos})
	if by:
		_emit("kill" if by.kills == 1 else "kill_multi", by, {"target": t})
		_rescue(t, by)
	if t.team == 1:
		_reward(4 if t.npc else (250 if t.drift else (150 if t.boss else (40 if t.shadow else 12))), t.pos)
	if t.npc:
		if by and is_ace(by):
			by.prey += 1
			if by.team == 1 and by.prey % 3 == 0:
				_emit("slaughter", by, {"count": by.prey})
		return
	if t.team == 0:
		_emit("eject" if t.fate == Fighter.Fate.EJECTED else "kia", t)
		for f in team_flying(0):
			f.stress += 45.0 * (1.0 - f.composure)
		var mates := t.squad.active()
		var mourner: Fighter = _any_ally(t) if mates.is_empty() else mates[rng.randi() % mates.size()]
		for f in team_flying(0):
			if f.saved_by == t:
				mourner = f
		_emit("ally_eject" if t.fate == Fighter.Fate.EJECTED else "ally_kia", mourner, {"other": t})
		if team_flying(0).size() == 1 and not done:
			_emit("alone", team_flying(0)[0])
	elif team_flying(1).size() == 1 and squads.all(func(q: Squad) -> bool: return q.launch_at < 0.0 or not runway_ok()):
		_emit("last_enemy", _any_ally(null), {"target": team_flying(1)[0]})


## by 打中了正咬著隊友的 pursuer → 記為救援，回傳被救的人
func _rescue(pursuer: Fighter, by: Fighter) -> Fighter:
	var v := pursuer.target
	if v == null or v == by or v.team != by.team or not v.flying() or v.pos.distance_to(pursuer.pos) > 2600.0:
		return null
	if v.threat != pursuer and v.covered_t <= 0.0 and pursuer.fwd().angle_to(v.pos - pursuer.pos) > 0.9:
		return null
	if v.saved_by != by:
		by.saves += 1
		_emit("saved", v, {"other": by})
	v.saved_by = by
	return v


func _check_end() -> void:
	for f in fighters:
		if f.flying() and f.state == Fighter.State.RETREAT and Vector2(f.pos.x, f.pos.z).length() > ARENA + 500.0:
			f.fate = Fighter.Fate.WITHDRAWN
			f.threat = null
			_emit("withdrawn", f)
	if is_duel:
		if team_flying(0).is_empty() or team_flying(1).is_empty():
			result = Result.LOSE if team_flying(0).is_empty() else Result.WIN
	elif op and (mission.defend or mission.kind == Theater.Kind.EVAC):
		if op.stage().get("kind", "") != "" and mission.kind != Theater.Kind.EVAC:
			var loose := team_flying(1).filter(func(e: Fighter) -> bool: return e.threat == null and e.pos.distance_to(Terrain.BASE) < 4500.0).size()
			front = maxf(0.0, front - loose * FRONT_DAMAGE * 0.5 / 60.0 / (1.0 + 0.25 * mission.fortify))
		var carts := grounds.filter(func(g: Ground) -> bool: return g.team == 0 and g.kind == "TRUCK" and g.alive()).size()
		if team_flying(0).is_empty() or front <= 0.0:
			result = Result.LOSE
		elif mission.kind == Theater.Kind.EVAC and carts + arrived < 5:
			failure = "撤退車隊被攔截"
			result = Result.LOSE
		elif op.over or time > Operation.TIME_LIMIT:
			result = Result.WIN
	elif mission.kind == Theater.Kind.EVAC:
		var trucks := grounds.filter(func(g: Ground) -> bool: return g.team == 0 and g.kind == "TRUCK" and g.alive()).size()
		if arrived >= 5 and (trucks == 0 or arrived >= 9):
			result = Result.WIN
		elif trucks + arrived < 5 or team_flying(0).is_empty():
			failure = "撤退車隊被攔截"
			result = Result.LOSE
		elif time > DEFEND_TIME + 60.0:
			result = Result.WIN if arrived >= 5 else Result.LOSE
	elif mission.defend:
		# 打到剩四分之一以下，或撐過時限，來犯的敵機就撤退
		var loose := 0
		for e in team_flying(1):      # 有人盯著、而且靠得夠近，才算纏住
			if not fighters.any(func(a: Fighter) -> bool:
					return a.team == 0 and a.flying() and a.target == e and a.pos.distance_to(e.pos) < 3600.0):
				loose += 1
		if time > 20.0:
			front = maxf(0.0, front - loose * FRONT_DAMAGE / 60.0 / (1.0 + 0.25 * mission.fortify))
		var ahead := waves_ahead()
		if ahead > 0 and team_flying(1).is_empty():      # 打退一波，下一波提早到，防線趁空檔重整
			front = minf(100.0, front + 0.4 / 60.0)
			for q in squads:
				if q.launch_at >= 0.0:
					q.launch_at = minf(q.launch_at, time + 9.0)
					break
		if ahead == 0 and base_left() == 0 and team_flying(1).size() <= mission.cap:      # 剩四分之一就潰退，追不追隨你
			for e in team_flying(1):
				e.state = Fighter.State.RETREAT
		if team_flying(0).is_empty() or front <= 0.0:
			result = Result.LOSE
		elif ahead == 0 and base_left() == 0 and team_flying(1).is_empty() or time > DEFEND_TIME and base_left() == 0 or time > DEFEND_TIME + 60.0:
			result = Result.WIN
	elif done:
		done_t += 1.0 / 60.0
		var clear := team_flying(1).is_empty() and squads.all(func(q: Squad) -> bool: return q.launch_at < 0.0 or not runway_ok())
		if not homebound and (clear or done_t > (35.0 if seat else AFTER_TIME)):      # 天上清空了，或打太久，自動返航
			go_home()
			done_t = 0.0
		elif homebound:
			home_t += 1.0 / 60.0
		if team_flying(0).is_empty() or home_t > 10.0:
			result = Result.WIN
	elif team_flying(0).is_empty():
		result = Result.LOSE
	elif mission.kind == Theater.Kind.PUSH and (column_left() == 0 or arrived >= column_left()):
		if column_left() == 0 and op and op.list.slice(0, op.at).any(func(s: Dictionary) -> bool: return s.title == "攻下核心陣地"):
			pass                      # 陣地已經拿下，戰車打光也不算輸
		elif column_left() == 0:
			failure = "地面部隊全滅"
			result = Result.LOSE
		else:
			_finish()
	elif mission.kind == Theater.Kind.CONVOY and base_left() == 0:
		if escaped < 3:
			_finish()
		else:
			failure = "車隊逃脫"
			result = Result.LOSE
	elif mission.kind == Theater.Kind.MISSILE and (op.main_t if op else time) > ICBM_TIME and phase == 0:
		for g in grounds:
			if g.kind == "SILO" and g.alive():
				_emit("icbm", null, {"pos": g.pos})
		failure = "洲際飛彈升空"
		result = Result.LOSE
	elif time > (Operation.TIME_LIMIT if op else TIME_LIMIT):
		result = Result.DRAW
	if result != Result.ONGOING:
		_emit(["", "win_defend" if mission.defend else "win", "lose", "draw"][result], _any_ally(null))


func _any_ally(exclude: Fighter) -> Fighter:
	var pool := team_flying(0).filter(func(f: Fighter) -> bool: return f != exclude)
	return null if pool.is_empty() else pool[rng.randi() % pool.size()]


func _emit(type: String, who: Fighter, extra := {}) -> void:
	extra["type"] = type
	extra["who"] = who
	events.append(extra)
