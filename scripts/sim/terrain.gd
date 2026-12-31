class_name Terrain
extends RefCounted
## 島嶼高度。模擬（避免撞山）、3D 地形和小地圖共用同一份資料。

## [中心 xz, 半徑, 高度, 種子]
const ISLANDS := [[Vector2(-2300, -1300), 2400.0, 700.0, 3], [Vector2(3900, 1900), 1700.0, 480.0, 8],
	[Vector2(1300, -6000), 2900.0, 420.0, 14], [Vector2(-6200, 4000), 2200.0, 620.0, 21]]

## 敵方機場，位在第 3 座島中央的平地
const BASE := Vector3(1300, 45, -6000)
const BASE_ISLAND := 2

static var _noise: Array[FastNoiseLite] = []
static var _coast: Array[PackedVector2Array] = []


static func _setup() -> void:
	for d: Array in ISLANDS:
		var n := FastNoiseLite.new()
		n.seed = d[3]
		n.frequency = 1.6 / d[1]
		n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
		n.fractal_octaves = 5
		_noise.append(n)


## 第 i 座島在局部座標的高度，海平面以下為負
static func island_height(i: int, x: float, z: float) -> float:
	if _noise.is_empty():
		_setup()
	var radius: float = ISLANDS[i][1]
	var len := Vector2(x, z).length() / radius
	if len >= 1.35:
		return -18.0
	var n := _noise[i]
	var fall := clampf(1.0 - len * (1.0 + 0.25 * n.get_noise_2d(x * 0.5, 999.0)), 0.0, 1.0)
	var h: float = fall * fall * (3.0 - 2.0 * fall) * (0.75 + 0.5 * n.get_noise_2d(x, z)) * ISLANDS[i][2] - 18.0
	if i == BASE_ISLAND:
		h = lerpf(BASE.y, h, smoothstep(0.32, 0.5, len))
	return h


static func height(p: Vector3) -> float:
	var h := 0.0
	for i in ISLANDS.size():
		var c: Vector2 = ISLANDS[i][0]
		var r: float = ISLANDS[i][1] * 1.35
		if absf(p.x - c.x) < r and absf(p.z - c.y) < r:
			h = maxf(h, island_height(i, p.x - c.x, p.z - c.y))
	return h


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
