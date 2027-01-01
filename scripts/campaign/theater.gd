class_name Theater
extends RefCounted
## 每個省份的戰場：地形樣式與戰鬥類型，依大地圖上的位置決定。

## 進攻：打機場、襲港、艦隊決戰、地面推進、攔截車隊、軌道砲、洲際飛彈；防守：空襲、登陸、裝甲、無人機
enum Kind { AIRFIELD, PORT, FLEET, PUSH, CONVOY, RAILGUN, MISSILE, AIR_RAID, LANDING, ARMOR, DRONES, EVAC }
## 地形： isles 群島、sea 外海、bay 海灣、plain 平原、mountain 山地、valley 谷地、mesa 台地、crater 火山口湖
const PLACES := [
	["bay", Kind.AIRFIELD], ["bay", Kind.PORT], ["plain", Kind.PUSH], ["plain", Kind.PUSH], ["bay", Kind.PORT],
	["valley", Kind.CONVOY], ["mountain", Kind.AIRFIELD], ["mountain", Kind.MISSILE], ["valley", Kind.CONVOY], ["mountain", Kind.RAILGUN],
	["plain", Kind.AIRFIELD], ["sea", Kind.FLEET], ["plain", Kind.PUSH], ["valley", Kind.AIRFIELD], ["mesa", Kind.MISSILE],
	["crater", Kind.AIRFIELD], ["bay", Kind.PORT], ["plain", Kind.AIRFIELD], ["sea", Kind.FLEET], ["valley", Kind.CONVOY],
	["plain", Kind.PUSH], ["mesa", Kind.RAILGUN], ["isles", Kind.AIRFIELD], ["sea", Kind.FLEET], ["bay", Kind.PORT],
	["isles", Kind.MISSILE], ["bay", Kind.PORT], ["isles", Kind.AIRFIELD], ["isles", Kind.RAILGUN], ["sea", Kind.FLEET],
]
const STYLE_NAMES := {"isles": "群島", "sea": "外海", "bay": "海灣", "plain": "平原", "mountain": "山地", "valley": "谷地",
	"mesa": "台地", "crater": "火山口湖"}
## 名稱、目標的稱呼（無線電用）、作戰說明
const INFO := {
	Kind.AIRFIELD: ["攻擊機場", "機場", "摧毀跑道、機庫、塔台和油庫。炸掉跑道，敵方增援就上不來"],
	Kind.PORT: ["襲擊港口", "港口", "摧毀起重機、油庫、倉庫和停泊的運輸艦，小心驅逐艦的防空飛彈"],
	Kind.FLEET: ["艦隊決戰", "艦隊", "擊沉航空母艦和護航艦。打沉航母，艦載機就飛不起來"],
	Kind.PUSH: ["地面推進", "敵軍", "我方戰車縱隊會往前推進。清掉前方的戰車和碉堡，縱隊全滅就失敗"],
	Kind.CONVOY: ["攔截車隊", "車隊", "補給車隊正在穿越谷地，逃掉三輛以上就失敗"],
	Kind.RAILGUN: ["軌道砲陣地", "軌道砲", "軌道砲充能後會射穿直線上的飛機。先打電源或直接摧毀砲身"],
	Kind.MISSILE: ["洲際飛彈基地", "發射井", "倒數結束前摧毀所有發射井，只要有一枚升空就失敗"],
	Kind.AIR_RAID: ["攔截空襲", "敵機", "把來犯的敵機趕走"],
	Kind.LANDING: ["反登陸", "登陸艇", "登陸艇正駛向海岸，每上岸一艘防線就會受損"],
	Kind.ARMOR: ["阻擋裝甲部隊", "敵軍", "敵方戰車正逼近城市，每突破一輛防線就會受損"],
	Kind.EVAC: ["撤退掩護", "追兵", "掩護撤退車隊離開，五輛以上脫身就成功。土地會讓出去，但部隊保得住"],
	Kind.DRONES: ["無人機蜂群", "無人機", "大批自殺無人機朝城市飛來，在抵達前打下來"],
}


static func style(place: int) -> String:
	return "isles" if place < 0 else PLACES[place][0]


static func kind(place: int) -> Kind:
	return Kind.AIRFIELD if place < 0 else PLACES[place][1]


## 推進到第幾階段打什麼仗： [地形, 類型]。最後一階段固定是這個省份的主戰場，前面依地理位置輪替
const COAST := [["sea", Kind.FLEET], ["isles", Kind.RAILGUN], ["bay", Kind.PORT], ["isles", Kind.AIRFIELD], ["bay", Kind.MISSILE]]
const INLAND := [["plain", Kind.PUSH], ["valley", Kind.CONVOY], ["mesa", Kind.AIRFIELD], ["mountain", Kind.MISSILE], ["plain", Kind.AIRFIELD], ["valley", Kind.RAILGUN]]


static func stage(place: int, n: int, total: int) -> Array:
	if n >= total - 1:
		return PLACES[place]
	var pool := (COAST if style(place) in ["isles", "sea", "bay"] else INLAND).filter(func(f: Array) -> bool: return f[1] != kind(place))
	return pool[(absi(hash([place, 31])) + n) % pool.size()]


## 防守戰的類型：臨海的地方會遇到登陸，內陸會遇到裝甲部隊，到處都可能有空襲和無人機
static func defence(place: int, turn: int) -> Kind:
	if turn <= 4:
		return Kind.AIR_RAID
	var surface: Kind = Kind.LANDING if style(place) in ["isles", "sea", "bay"] else (Kind.ARMOR if style(place) in ["plain", "valley"] else Kind.DRONES)      # 山地和台地戰車開不進來
	return [Kind.AIR_RAID, surface, surface, Kind.DRONES][absi(hash([place, turn, 17])) % 4]


## 隨機挑一個戰場，給單場出擊用
static func any_place(rng: RandomNumberGenerator) -> int:
	return rng.randi() % PLACES.size()


## 目標打掉之後，要不要派部隊進佔
static func occupied(k: Kind) -> bool:
	return k in [Kind.AIRFIELD, Kind.PORT, Kind.RAILGUN, Kind.MISSILE]


## 這場戰役的重點目標（給敵方加成的設施與兵器）。由地點和階段決定，越後面越多
static func assets(m: Mission) -> Array:
	if m.kind == Kind.EVAC:
		return ["RAILAA"] if m.entry != Vector2.ZERO else []
	var r := RandomNumberGenerator.new()
	r.seed = hash([m.place, m.stage, m.kind, 91])
	if m.defend and m.entry != Vector2.ZERO:      # 擋下進攻之後，乘勝拿下敵方的前進陣地
		return ["COMMAND", "FORTRESS"] if r.randf() < 0.5 else ["COMMAND", "RAILAA"]
	if m.defend:
		return ["EYE"] if m.tier > 0 and r.randf() < 0.5 else []
	if m.kind == Kind.FLEET:
		return ["CRUISER", "EYE"] + (["CRUISER"] if m.stage > 0 or m.tier > 1 else [])
	var n := clampi(2 + int(m.stage > 0) + int(m.stage > 2) + int(m.tier > 1), 2, 4)
	if m.entry != Vector2.ZERO:        # 一連串據點，照順序打
		n = clampi(n + 1, 3, 5)
	var out := []
	if m.kind == Kind.CONVOY:
		n = 3 if m.entry != Vector2.ZERO else 2
	elif m.kind != Kind.PUSH:
		out.append("ABM")              # 主要目標一定有反飛彈掩護，得先拆掉
	else:
		out.append("FORTRESS")
	var pool := ["RAILAA", "FORTRESS", "EWR", "JAMMER", "COMMAND", "EYE"] if m.kind != Kind.CONVOY else ["EWR", "JAMMER", "EYE", "COMMAND"]
	if m.kind == Kind.RAILGUN:
		pool.erase("RAILAA")
	while out.size() < n:
		var k: String = pool[r.randi() % pool.size()]
		pool.erase(k)
		if k not in out:
			out.append(k)
	return out


## 重點目標擺在哪裡：依用途佈陣，前方是防空堡壘，兩翼是軌道砲和雷達，後方是指揮所
const SITES := {"FORTRESS": Vector2(900, 3900), "RAILAA": Vector2(3700, 2000), "ABM": Vector2(-1700, 1500), "EWR": Vector2(-4700, -300),
	"JAMMER": Vector2(4400, -1100), "COMMAND": Vector2(-2300, -3600), "EYE": Vector2(0, -7500), "CRUISER": Vector2(-2600, 2600)}


## 正南方的海岸線離戰場中心多遠
static func _shore() -> float:
	var z := 600.0
	while z < 9000.0:
		var wet := true
		for x: float in [-700.0, -350.0, 0.0, 350.0, 700.0]:
			wet = wet and Terrain.height(Terrain.BASE + Vector3(x, 0, z + 250.0)) < 2.0
		if wet:
			return z
		z += 100.0
	return 600.0


static func _dry(at: Vector2) -> bool:
	var h := Terrain.height(Terrain.BASE + Vector3(at.x, 0, at.y))
	return h > 8.0 and absf(Terrain.height(Terrain.BASE + Vector3(at.x + 90.0, 0, at.y)) - h) < 45.0 and absf(Terrain.height(Terrain.BASE + Vector3(at.x, 0, at.y + 90.0)) - h) < 45.0


## 從理想位置開始找，找不到平地就往戰場中心靠
static func _site(kind: String, flip: float, taken: Array, spread := 1.0) -> Vector2:
	var want: Vector2 = SITES[kind] * Vector2(flip, 1.0) * spread
	if kind in ["EYE", "CRUISER"]:
		return want if taken.all(func(o: Vector2) -> bool: return o.distance_to(want) > 600.0) else want * Vector2(-1.0, 1.0)
	for pull: float in [1.0, 0.88, 0.76, 0.64, 0.52, 0.4, 0.3, 0.22]:
		for turn: float in [0.0, 0.3, -0.3, 0.6, -0.6, 1.0, -1.0, 1.5, -1.5, 2.2, -2.2]:
			var at := want.rotated(turn) * pull
			if at.length() > 620.0 and _dry(at) and taken.all(func(o: Vector2) -> bool: return o.distance_to(at) > 520.0):
				return at
	return want * 0.4


static func _add_assets(m: Mission, add: Callable) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash([m.place, m.stage, 57])
	var flip := 1.0 if r.randf() < 0.5 else -1.0
	var taken := []
	for k: String in assets(m):
		var at := _site(k, flip, taken, 1.35 if m.entry != Vector2.ZERO else 1.0)
		if k == "FORTRESS" and m.kind == Kind.PUSH:
			at = Vector2(120.0 * flip, 1250.0)
		taken.append(at)
		if k == "FORTRESS" and m.kind != Kind.PUSH:
			add.call(k, at.x, at.y, false, 1, at * 0.72)      # 會慢慢移動，不是固定靶
		else:
			add.call(k, at.x, at.y)
		if k in ["EYE", "CRUISER"]:
			continue
		if m.entry != Vector2.ZERO:    # 副駕戰役：每個據點都是一場小戰鬥，有防空圈、戰車和補給
			for d: Array in [["AAA", -210.0, 60.0], ["AAA", 190.0, -150.0], ["SAM", 40.0, -260.0], ["TANK", 150.0, 200.0], ["TANK", -120.0, 230.0], ["SPAA", -260.0, -140.0]]:
				var w := at + Vector2(d[1], d[2])
				if _dry(w):
					add.call(d[0], w.x, w.y)
			continue
		for i in 2:                   # 每個據點都有自己的守衛
			var g := at + Vector2(110.0 if i == 0 else -120.0, 90.0)
			if _dry(g):
				add.call("SPAA" if i == 0 and k in ["ABM", "RAILAA", "COMMAND"] else "TANK", g.x, g.y)


## 前線：我方先頭部隊和敵軍對峙，天上打的時候地面也在打
static func _add_front(m: Mission, add: Callable) -> void:
	if m.kind in [Kind.FLEET, Kind.CONVOY, Kind.PUSH] or m.entry != Vector2.ZERO:
		return
	for i in 4:
		var x := (i - 1.5) * 420.0
		if _dry(Vector2(x, 5100.0)) and _dry(Vector2(x, 4500.0)):
			add.call("TANK", x, 5100.0, false, 0)
			add.call("TANK" if i % 3 != 1 else "BUNKER", x + 60.0, 4500.0)


## 依戰鬥類型排出地面單位： [種類, 相對戰場中心的位置, 是否為任務目標, 陣營, 目的地（可省略）]
static func layout(m: Mission) -> Array:
	var out := []
	var add := func(k: String, x: float, z: float, key := false, team := 1, to: Variant = null) -> void:
		out.append([k, Vector2(x, z), key, team, to])
	match m.kind:
		Kind.PORT:
			for x: float in [-420.0, 0.0, 420.0]:
				add.call("CRANE", x, 560.0, true)
			add.call("FUEL", -560.0, 60.0, true)
			add.call("DEPOT", 300.0, 120.0, true)
			add.call("CARGO", -300.0, 1050.0, true)
			add.call("CARGO", 380.0, 1150.0, true)
			add.call("DESTROYER", 0.0, 1750.0)
			if m.tier > 0:
				add.call("DESTROYER", -650.0, 1700.0)
			add.call("HELI", 200.0, 600.0)
			add.call("HELI", -260.0, 520.0)
			add.call("CARGO", 60.0, 1300.0, true)
			if m.tier > 1 or m.crowd > 12:
				add.call("BATTLESHIP", 650.0, 2300.0, true)
			for i in 6:
				add.call("TRUCK", -300.0 + i * 95.0, 330.0)
		Kind.FLEET:
			add.call("CARRIER", 0.0, 0.0, true)
			for p: Vector2 in [Vector2(-900, 500), Vector2(900, 500), Vector2(-500, -900), Vector2(600, -1000)].slice(0, 3 + int(m.tier > 0)):
				add.call("DESTROYER", p.x, p.y, true)
			add.call("BATTLESHIP", 0.0, 1300.0, true)
			add.call("CARGO", 1300.0, -600.0)
			add.call("CARGO", -1300.0, -500.0)
			add.call("HELI", -300.0, 400.0)
			add.call("HELI", 300.0, 500.0)
		Kind.PUSH:
			for i in m.tanks + 2:
				add.call("TANK", (i % 5 - 2) * 130.0, 2550.0 + (i / 5) * 120.0, false, 0, Vector2((i % 5 - 2) * 130.0, -350.0))
			# 三道防線，由外到內；縱隊要一道一道突破
			for i in 5:
				add.call("TANK", (i - 2) * 230.0, 1650.0 + (i % 2) * 90.0, true)
			for i in 4:
				add.call("TANK", (i - 1.5) * 260.0, 850.0, true)
			for x: float in [-420.0, 420.0]:
				add.call("BUNKER", x, 780.0, true)
			for x: float in [-420.0, 0.0, 420.0]:
				add.call("BUNKER", x, 60.0, true)
			for i in 3:
				add.call("TANK", (i - 1) * 300.0, -120.0, true)
			for p: Vector2 in [Vector2(-300, 1500), Vector2(340, 700), Vector2(-340, -60)]:
				add.call("SPAA", p.x, p.y)
			for i in 3:
				add.call("HELI", i * 600.0 - 600.0, 300.0 + i * 350.0)
			for i in 5:
				add.call("TRUCK", -240.0 + i * 110.0, -330.0)
		Kind.CONVOY:
			for i in 8:
				add.call("TRUCK", -2600.0 - i * 110.0, 0.0, true, 1, Vector2(3300.0, 0.0))
			for i in 2:
				add.call("SPAA", -2500.0 - i * 480.0, 45.0, false, 1, Vector2(3300.0, 45.0))
			add.call("TANK", -2400.0, -45.0, false, 1, Vector2(3300.0, -45.0))
			for i in 2:
				add.call("HELI", -2500.0 - i * 400.0, 200.0 - i * 400.0, false, 1, Vector2(3300.0, 200.0 - i * 400.0))
			add.call("TANK", -3300.0, 45.0, false, 1, Vector2(3300.0, 45.0))
		Kind.RAILGUN:
			add.call("RAILGUN", 0.0, 0.0, true)
			add.call("POWER", -430.0, -160.0, true)
			add.call("RADAR", 420.0, -200.0, true)
			for i in 4:
				add.call("TANK", -300.0 + i * 200.0, 480.0)
			for i in 6:
				add.call("DRONE", cos(TAU * i / 6.0) * 700.0, sin(TAU * i / 6.0) * 700.0)
		Kind.MISSILE:
			for x: float in [-480.0, 0.0, 480.0]:
				add.call("SILO", x, 0.0, true)
			add.call("RADAR", 0.0, -420.0)
			add.call("BUNKER", 250.0, 380.0)
			add.call("HELI", -200.0, 500.0)
			for i in 5:
				add.call("TRUCK", -260.0 + i * 120.0, 240.0)
			for i in 3:
				add.call("TANK", -300.0 + i * 300.0, 600.0)
		Kind.LANDING:
			var shore := _shore()            # 島大小不同，從真正的海岸線外開始搶灘
			for i in 13 - mini(m.fleet, 3):       # 近海的我方艦隊先擋掉幾艘
				add.call("LANDER", (i % 4 - 1.5) * 260.0, shore + 3700.0 + (i / 4) * 420.0, true, 1, Vector2((i % 4 - 1.5) * 200.0, shore))
			add.call("DESTROYER", -700.0, shore + 4300.0)
			add.call("BATTLESHIP", 500.0, shore + 4800.0)
		Kind.ARMOR:
			for i in 9:
				add.call("TANK", (i % 3 - 1) * 160.0, 2700.0 + (i / 3) * 260.0, true, 1, Vector2((i % 3 - 1) * 160.0, 0.0))
			add.call("SPAA", 260.0, 2900.0, false, 1, Vector2(260.0, 100.0))
			add.call("HELI", -300.0, 2700.0, false, 1, Vector2(-300.0, 400.0))
		Kind.EVAC:                     # 車隊往南撤，追兵從北邊壓過來
			for i in 9:
				add.call("TRUCK", (i % 3 - 1) * 90.0, 100.0 + (i / 3) * 130.0, false, 0, Vector2((i % 3 - 1) * 90.0, 3600.0))
			for i in 3:
				add.call("TANK", (i - 1) * 200.0, -120.0, false, 0)
			for i in 4:                   # 追兵
				add.call("TANK", (i - 1.5) * 200.0, -900.0, true, 1, Vector2((i - 1.5) * 150.0, 3000.0))
			for i in 4:                   # 埋伏在退路兩側，不清掉就過不去
				add.call("TANK", (-1.0 if i % 2 == 0 else 1.0) * 420.0, 1250.0 + i * 420.0, true)
			for i in 4:
				add.call("HELI", (i - 1.5) * 500.0, -1300.0, true, 1, Vector2((i - 1.5) * 160.0, 2900.0))
		Kind.DRONES:
			for i in 14:
				add.call("DRONE", (i % 7 - 3) * 170.0, 6300.0 + (i / 7) * 800.0, true, 1, Vector2((i % 7 - 3) * 60.0, 0.0))
	if m.kind == Kind.ARMOR and m.style == "valley":      # 谷地是東西向，戰車沿著谷底來
		for d: Array in out:
			d[1] = Vector2(-d[1].y, d[1].x)
			d[4] = Vector2(-d[4].y, d[4].x)
	_add_assets(m, add)
	if m.defend:
		# 守城的友軍：會跟來犯的部隊互相射擊
		if m.kind in [Kind.ARMOR, Kind.LANDING]:
			for i in 2 + mini(m.fortify, 4):
				add.call("TANK", (i - 2.5) * 190.0, 330.0 if m.kind == Kind.LANDING else 260.0, false, 0)
		return out
	if m.kind == Kind.AIRFIELD:
		for i in 4:
			add.call("TANK", -300.0 + i * 200.0, 520.0)
		for i in 4:
			add.call("TRUCK", -180.0 + i * 120.0, 330.0)
		add.call("HELI", 420.0, 520.0)
	_add_front(m, add)
	# 固定的防空陣地：艦隊靠軍艦自己防空，車隊有自走砲隨行
	var sams := [Vector2(620, -330), Vector2(-700, 380), Vector2(80, -520)]
	var guns := [Vector2(330, -220), Vector2(-250, 420), Vector2(600, 330)]
	if m.kind not in [Kind.FLEET, Kind.CONVOY]:
		for i in m.sam:
			add.call("SAM", sams[i].x, sams[i].y)
		for i in m.aaa:
			add.call("AAA", guns[i].x, guns[i].y)
	return out
