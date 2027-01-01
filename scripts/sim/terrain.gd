class_name Terrain
extends RefCounted
## 島嶼高度。模擬（避免撞山）、3D 地形和小地圖共用同一份資料。

## [中心 xz, 半徑, 高度, 種子]
const DEFAULT := [[Vector2(-2300, -1300), 2400.0, 700.0, 3], [Vector2(3900, 1900), 1700.0, 480.0, 8],
	[Vector2(1300, -6000), 2900.0, 420.0, 14], [Vector2(-6200, 4000), 2200.0, 620.0, 21]]

static var ISLANDS: Array = DEFAULT

## 敵方機場，位在第 3 座島中央的平地
const BASE := Vector3(1300, 45, -6000)
static var BASE_ISLAND := 2
static var shape := "isles"

static var place := -1
## 主島上的河：dir 流向、side 垂直方向、off 離基地的偏移、amp / wave / ph 蜿蜒、from 源頭湖的位置、lake 湖半徑（座標相對 BASE）
static var rivers: Array = []
static var _course: Array[PackedFloat32Array] = []      ## 同一份資料攤平，查詢用

static var _noise: Array[FastNoiseLite] = []
static var _coast: Array[PackedVector2Array] = []


## 依世界地圖上的地點產生戰場；戰場中心固定在 BASE，周圍地形依省份的樣式變化
static func prepare(where: int, style := "", stage := 0) -> void:
	place = where
	rivers = []
	_course = []
	_noise = []
	_coast = []
	ISLANDS = DEFAULT
	BASE_ISLAND = 2
	shape = "isles"
	if place < 0:
		return
	shape = style if style != "" else Theater.style(place)
	var r := RandomNumberGenerator.new()
	r.seed = hash([place, 5]) + stage * 7919
	var at := Vector2(BASE.x, BASE.z)
	var list := []
	var small := 5                     # 周圍再撒幾座小島
	match shape:
		"sea":
			BASE_ISLAND = -1
		"isles":
			BASE_ISLAND = 0
			list.append([at, r.randf_range(4300.0, 5100.0), 760.0, r.randi() % 1000])
		"bay":
			BASE_ISLAND = 0
			list.append([at, r.randf_range(7000.0, 8000.0), r.randf_range(700.0, 1100.0), r.randi() % 1000])
			small = 4
		_:                               # 整片陸地
			BASE_ISLAND = 0
			var tall: float = {"plain": 380.0, "mountain": 2000.0, "valley": 1500.0, "mesa": 900.0, "crater": 1500.0}[shape]
			list.append([at, r.randf_range(12500.0, 13500.0), tall * r.randf_range(0.85, 1.15), r.randi() % 1000])
			small = 0
	for k in small:
		for attempt in 40:
			var p := Vector2(r.randf_range(-13000, 13000), r.randf_range(-11000, 12000))
			var radius := r.randf_range(1600.0, 3400.0)
			var clear := p.distance_to(at) > radius + 3000.0
			if clear and list.all(func(o: Array) -> bool: return p.distance_to(o[0]) > (radius + o[1]) * 0.95):
				list.append([p, radius, r.randf_range(450.0, 1100.0), r.randi() % 1000])
				break
	ISLANDS = list
	_dig(stage)


## 決定河道。離基地至少 1.2 公里，不切過戰車和車隊走的南北、東西中線
static func _dig(stage: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash([place, stage, 77])
	var plan: Array = {"plain": [-1900.0, 320.0, -5600.0, 620.0], "mountain": [-2300.0, 380.0, -5200.0, 560.0], "mesa": [-2100.0, 420.0, -7200.0, 480.0],
		"valley": [-1350.0, 130.0, -6200.0, 420.0], "bay": [-2300.0, 300.0, -3000.0, 460.0], "isles": [-1750.0, 170.0, -1300.0, 300.0]}.get(shape, [])
	if plan.is_empty():
		return
	var flip := 1.0 if r.randf() < 0.5 else -1.0
	var dir := Vector2(flip, 0).rotated(r.randf_range(-0.1, 0.1))
	rivers.append({"dir": dir, "side": Vector2(0, 1), "off": plan[0], "amp": plan[1], "wave": r.randf_range(0.0016, 0.0021), "ph": r.randf() * TAU, "from": plan[2], "lake": plan[3]})
	if shape in ["plain", "mountain"]:      # 遠處的第二條，南北向
		rivers.append({"dir": Vector2(0, 1), "side": Vector2(1, 0), "off": 5600.0 * flip, "amp": 420.0, "wave": 0.0013, "ph": r.randf() * TAU, "from": -3600.0, "lake": 380.0})
	for v: Dictionary in rivers:
		_course.append(PackedFloat32Array([v.dir.x, v.dir.y, v.side.x, v.side.y, v.off, v.amp, v.wave, v.ph, v.from, v.lake]))


## 離河岸或湖岸多遠（公尺，相對 BASE 的座標）；負值在水裡，沒有河時是很大的數。
## reach 以外的河直接略過，模擬每步要問上百次
static func river_dist(x: float, z: float, reach := 1.0e8) -> float:
	var best := 1.0e9
	for q: PackedFloat32Array in _course:      # dir.x dir.y side.x side.y off amp wave ph from lake
		var across := x * q[2] + z * q[3]
		if absf(across - q[4]) > q[5] * 1.35 + reach * 1.14 + 110.0 + q[9]:
			continue
		var u := x * q[0] + z * q[1]
		var from := q[8]
		if from - u > reach * 1.14 + q[9] * 1.3:
			continue
		var k := maxf(u, from)
		var off := across - q[4] - q[5] * (sin(k * q[6] + q[7]) + 0.32 * sin(k * q[6] * 2.7 + q[7] * 2.0))
		var width := 46.0 + clampf((k - from) * 0.004, 0.0, 44.0)
		best = minf(best, (absf(off) if u >= from else sqrt((from - u) * (from - u) + off * off)) * 0.88 - width)
		u -= from
		if u < q[9] * 1.3 + reach and u < 3000.0:
			var turn := atan2(off, u)
			best = minf(best, sqrt(u * u + off * off) - q[9] * (1.0 + 0.16 * sin(turn * 3.0 + q[7]) + 0.08 * sin(turn * 5.0)))
	return best


## 世界座標的這一點是不是水面（海、河、湖）
static func is_water(p: Vector3) -> bool:
	return height(p) <= 0.5


## 雲：[中心, 半徑]。模擬和畫面共用；躲進雲裡不容易被鎖定
static var clouds: Array = []


static func make_clouds(cloud_seed: int, weather: String) -> void:
	clouds = []
	var r := RandomNumberGenerator.new()
	r.seed = hash([cloud_seed, weather, 11])
	cloud_drift = Vector3.ZERO
	_wind = Vector3.RIGHT.rotated(Vector3.UP, r.randf() * TAU) * r.randf_range(8.0, 22.0)
	var count: int = {"clear": 26, "cloud": 74, "rain": 80, "storm": 92, "fog": 40, "snow": 70}.get(weather, 40)
	var banks := []                    # 雲會成群，群與群之間是開闊的天空
	for i in maxi(4, count / 9):
		banks.append(Vector2(r.randf_range(-15500, 15500), r.randf_range(-15500, 14500)))
	for i in count:
		var at: Vector2 = banks[i % banks.size()] + Vector2(r.randfn(0.0, 2100.0), r.randfn(0.0, 2100.0))
		var tier := r.randf()          # 低層雲海、中層積雲、高層塔狀雲
		var y := r.randf_range(1400, 2300) if tier < 0.42 else (r.randf_range(2900, 4700) if tier < 0.8 else r.randf_range(5400, 7600))
		var size := r.randf_range(380.0, 760.0) if r.randf() < 0.65 else r.randf_range(850.0, 1500.0)
		clouds.append([Vector3(at.x, y, at.y), size])


## 雲隨風飄移；畫面和模擬都要加上這個位移
static var cloud_drift := Vector3.ZERO
static var _wind := Vector3.ZERO


static func drift_clouds(dt: float) -> void:
	cloud_drift += _wind * dt


static func in_cloud(p: Vector3) -> bool:
	for c: Array in clouds:
		var d: Vector3 = p - cloud_drift - c[0]
		d.y /= 0.62                   # 雲是扁的，和畫面同樣的比例
		if d.length_squared() < c[1] * c[1]:
			return true
	return false


static func _setup() -> void:
	for d: Array in ISLANDS:
		var n := FastNoiseLite.new()
		n.seed = d[3]
		n.frequency = 1.6 / d[1]
		n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
		n.fractal_octaves = 5
		_noise.append(n)


## 第 i 座島在局部座標的高度，海平面以下為負。主島會再切出河谷和湖盆
static func island_height(i: int, x: float, z: float) -> float:
	var h := _land_height(i, x, z)
	if i != BASE_ISLAND or rivers.is_empty() or h < -8.0 or x * x + z * z < 640000.0:
		return h
	var reach := 300.0 + sqrt(maxf(h, 0.0)) * 46.0      # 這個高度要離河多近才會被切到
	var d := river_dist(x, z, reach)
	if d > reach:
		return h
	var slope := maxf(d - 260.0, 0.0)      # 兩岸先是平緩的河階，再往上接山坡
	return minf(h, -9.0 + minf(d, 0.0) * 0.05 + 24.0 * smoothstep(0.0, 70.0, d) + maxf(d, 0.0) * 0.05 + slope * slope * 0.0005)


static func _land_height(i: int, x: float, z: float) -> float:
	if _noise.is_empty():
		_setup()
	var radius: float = ISLANDS[i][1]
	var len := Vector2(x, z).length() / radius
	if len >= 1.35:
		return -18.0
	var n := _noise[i]
	var fall := clampf(1.0 - len * (1.0 + 0.25 * n.get_noise_2d(x * 0.5, 999.0)), 0.0, 1.0)
	var h: float = fall * fall * (3.0 - 2.0 * fall) * (0.75 + 0.5 * n.get_noise_2d(x, z)) * ISLANDS[i][2] - 18.0
	if i != BASE_ISLAND:
		return h
	var d := Vector2(x, z).length()
	match shape:
		"plain":
			return lerpf(BASE.y, h, smoothstep(2600.0, 4200.0, d))
		"mountain":
			return lerpf(BASE.y, h, smoothstep(850.0, 2300.0, d))
		"valley":                        # 東西向的谷地貫穿全島
			return lerpf(BASE.y, h, maxf(smoothstep(350.0, 1700.0, absf(z)), smoothstep(6200.0, 8200.0, absf(x)))) if d < 10500.0 else h
		"mesa":                          # 一層層的台地
			var step := 170.0
			var k := h / step
			h = (floorf(k) + smoothstep(0.75, 1.0, k - floorf(k))) * step if h > 0.0 else h
			return lerpf(BASE.y, h + 20.0 if h > 0.0 else h, smoothstep(850.0, 1400.0, d))
		"crater":                        # 環形山，中間是湖，基地在湖心島上
			if d > 3400.0:
				return h * clampf(1.6 - absf(d - 4200.0) / 2600.0, 0.5, 1.6)
			var lake := lerpf(-18.0, h * 1.1, smoothstep(2200.0, 3400.0, d))
			return lerpf(BASE.y, lake, smoothstep(900.0, 1150.0, d))
		"bay":                           # 往 +z 開口的海灣，港口在灣底
			h = lerpf(BASE.y, h, smoothstep(900.0, 1600.0, d))
			var cut := smoothstep(620.0, 760.0, z) * (1.0 - smoothstep(1000.0, 1500.0, absf(x) + (sin(z * 0.0021) * 210.0 + sin(z * 0.0049 + signf(x)) * 130.0 - 340.0) * smoothstep(1100.0, 2000.0, z)))
			return lerpf(h, -18.0, cut)
	return lerpf(BASE.y, h, smoothstep(0.32, 0.5, len))


static func height(p: Vector3) -> float:
	var h := 0.0
	for i in ISLANDS.size():
		var c: Vector2 = ISLANDS[i][0]
		var r: float = ISLANDS[i][1] * 1.35
		if absf(p.x - c.x) < r and absf(p.z - c.y) < r:
			h = maxf(h, island_height(i, p.x - c.x, p.z - c.y))
	return h


## 兩點之間有沒有被山擋住。兩端各留一小段不算，地面單位才不會被自己腳下的地面擋住
static func clear(a: Vector3, b: Vector3) -> bool:
	var peak := 0.0
	for d: Array in ISLANDS:
		peak = maxf(peak, d[2] * 1.9)
	if minf(a.y, b.y) > peak:
		return true
	var d := b - a
	var length := d.length()
	var t := 120.0
	while t < length - 120.0:
		var p := a + d * (t / length)
		var gap := 400.0
		if p.y < peak:
			gap = p.y + 12.0 - height(p)
			if gap < 0.0:
				return false
		t += clampf(gap * 0.6, 90.0, 400.0)      # 離地越高，下一步跨越大
	return true


## 海岸線多邊形（世界 xz），給小地圖用
static func coasts() -> Array[PackedVector2Array]:
	if _coast.is_empty():
		for i in ISLANDS.size():
			var poly := PackedVector2Array()
			var c: Vector2 = ISLANDS[i][0]
			var radius: float = ISLANDS[i][1]
			for k in 40:
				var dir := Vector2.from_angle(TAU * k / 40.0)
				var r := radius * 1.3
				while r > 60.0 and island_height(i, dir.x * r, dir.y * r) < 0.0:
					r -= radius * 0.03
				poly.append(c + dir * r)
			_coast.append(poly)
	return _coast
