class_name Land
extends RefCounted
## 地表的規劃：哪裡是城鎮、森林、農田、濕地。地形著色、建築和樹木都看同一份，才會彼此對得上。
## 座標一律相對 Terrain.BASE。

const BLOCK := 64.0      ## 街區邊長，和 terrain.gdshader 的街道一致

static var cities: Array = []      ## [中心, 半徑, 密度, 是否首都]
static var _woods := FastNoiseLite.new()
static var _fields := FastNoiseLite.new()
static var climate := 0

## 地形網格，查表用；建築和道路貼的是看得見的網格，不是數學高度
static var _grid := PackedFloat32Array()
static var _cover := PackedColorArray()
static var _res := 0
static var _radius := 1.0


static func plan(c: int) -> void:
	climate = c
	cities = []
	_grid = PackedFloat32Array()
	var r := RandomNumberGenerator.new()
	r.seed = hash([Terrain.place, Terrain.shape, 41])
	_woods.seed = r.randi() % 10000
	_woods.frequency = 0.00042
	_woods.fractal_octaves = 3
	_fields.seed = r.randi() % 10000
	_fields.frequency = 0.00022
	_fields.fractal_octaves = 2
	if Terrain.shape == "sea" or Terrain.place < 0:
		return
	var capital: bool = Campaign.info(Terrain.place).capital
	var wants := []
	if capital:
		wants.append([1750.0, 1.0])
	wants.append_array([[820.0, 0.62], [620.0, 0.5], [420.0, 0.34], [420.0, 0.34], [360.0, 0.28], [360.0, 0.28], [300.0, 0.24]])
	if Terrain.shape in ["mesa", "mountain", "crater"]:
		wants = wants.slice(0, 5 if capital else 4)
	for w: Array in wants:
		var size: float = w[0]
		var best := Vector2.INF
		var lean := 13.0 if size > 450.0 else 21.0      # 小聚落可以蓋在山坡上
		var score := 0.62 if size > 700.0 else 0.5
		for i in 60:
			var out := r.randf_range(1000.0 + size, 1900.0 + size * 1.3) if cities.size() < 3 else r.randf_range(2200.0, 7600.0)
			if Terrain.shape in ["mesa", "mountain", "crater"]:
				out = r.randf_range(1000.0 + size, 7200.0)
			var at := Vector2.from_angle(r.randf() * TAU) * out
			if i % 2 and not Terrain.rivers.is_empty() and Terrain.shape in ["valley", "mesa", "mountain"]:      # 山區的聚落沿著河走
				var v: Dictionary = Terrain.rivers[0]
				var u := r.randf_range(-4200.0, 5200.0)
				at = v.dir * u
				at.y = v.off + v.amp * (sin(u * v.wave + v.ph) + 0.32 * sin(u * v.wave * 2.7 + v.ph * 2.0)) + r.randf_range(140.0, 330.0) * (1.0 if r.randf() < 0.5 else -1.0)
				if at.length() < 1000.0 + size:
					continue
			if absf(at.x) < size + 230.0 and at.y > -1000.0 or absf(at.y) < size + 230.0 and absf(at.x) < 4000.0 and Terrain.shape == "valley":
				continue
			if cities.any(func(o: Array) -> bool: return at.distance_to(o[0]) < size + float(o[1]) + 300.0):
				continue
			var good := 0
			for k in 13:
				var q := at + (Vector2.from_angle(k * 2.4) * size * sqrt(k / 13.0))
				var h := _raw(q)
				if h > 9.0 and h < (720.0 if Terrain.shape == "mesa" else 330.0) and absf(_raw(q + Vector2(70, 0)) - h) < lean and absf(_raw(q + Vector2(0, 70)) - h) < lean:
					good += 1
			var rate := good / 13.0 - 0.12 * float(at.distance_to(Vector2(0, -900)) > 3600.0 and size > 700.0)
			if rate > score:
				score = rate
				best = at
		if best != Vector2.INF:
			cities.append([best, size, w[1], size > 1500.0])


static func _raw(q: Vector2) -> float:
	return Terrain.height(Terrain.BASE + Vector3(q.x, 0, q.y))


## 城市密度 0~1，邊緣不規則
static func urban(p: Vector2) -> float:
	var best := 0.0
	for c: Array in cities:
		var d := p.distance_to(c[0])
		if d < float(c[1]) * 1.25:
			var ragged := d / float(c[1]) + _woods.get_noise_2d(p.x * 5.0, p.y * 5.0) * 0.3
			best = maxf(best, (1.0 - smoothstep(0.35, 1.0, ragged)) * float(c[2]))
	return best


## 頂點色： r 森林、g 農田、b 濕潤、a 城市
static func cover(x: float, z: float, h: float, steep: float, near_base: bool) -> Color:
	if h < 1.0:
		return Color(0, 0, 0, 0)
	var town := urban(Vector2(x, z)) if near_base else 0.0
	var wet := clampf(1.0 - h / 34.0, 0.0, 1.0) * 0.5
	if near_base and not Terrain.rivers.is_empty():
		wet = maxf(wet, 1.0 - smoothstep(20.0, 420.0, Terrain.river_dist(x, z)))
	var base_x := x if near_base else x + 9000.0
	var field := smoothstep(-0.05, 0.2, _fields.get_noise_2d(base_x, z) + (0.45 if Terrain.shape == "plain" else 0.0) + (wet - 0.3) * 0.5)
	field *= (1.0 - smoothstep(0.02, 0.05, steep)) * smoothstep(8.0, 18.0, h) * (1.0 - smoothstep(200.0, 320.0, h))
	field *= [1.0, wet, 0.7][climate]
	var wood := smoothstep(-0.02, 0.16, _woods.get_noise_2d(base_x, z) - 0.02 + wet * 0.14 + (0.1 if steep > 0.03 and h > 60.0 else 0.0))
	wood *= (1.0 - smoothstep(0.2, 0.32, steep)) * smoothstep(5.0, 14.0, h) * (1.0 - smoothstep(560.0, 820.0, h))
	wood *= [1.0, wet * 0.8, 0.85][climate]
	if near_base and x * x + z * z < 1.0e6 and absf(z) < 700.0:
		wood = 0.0
		town = 0.0
	wood *= 1.0 - smoothstep(0.02, 0.12, town)
	field *= 1.0 - maxf(wood * 0.9, smoothstep(0.02, 0.1, town))
	return Color(wood, field, wet, town)


## 網格的格線往中心集中：u 為 -1~1，回傳 -1~1
static func warp(u: float, tight: float) -> float:
	return u * (tight + (1.0 - tight) * absf(u))


static func unwarp(v: float, tight: float) -> float:
	var b := 1.0 - tight
	return signf(v) * (-tight + sqrt(tight * tight + 4.0 * b * absf(v))) / (2.0 * b) if b > 0.001 else v


static func remember(h: PackedFloat32Array, res: int, radius: float) -> void:
	_grid = h
	_res = res
	_radius = radius


## 離這點最近的格點的地表分布
static func cover_at(p: Vector2, tight: float) -> Color:
	var gx := clampi(roundi((unwarp(p.x / _radius, tight) + 1.0) * 0.5 * _res), 0, _res)
	var gz := clampi(roundi((unwarp(p.y / _radius, tight) + 1.0) * 0.5 * _res), 0, _res)
	return _cover[gz * (_res + 1) + gx]


## 主島網格表面的高度（世界 y），和畫出來的三角形完全一致
static func surface(p: Vector2, tight: float) -> float:
	if _grid.is_empty() or maxf(absf(p.x), absf(p.y)) > _radius * 0.98:
		return _raw(p)
	var gx := (unwarp(p.x / _radius, tight) + 1.0) * 0.5 * _res
	var gz := (unwarp(p.y / _radius, tight) + 1.0) * 0.5 * _res
	var ix := int(gx)
	var iz := int(gz)
	var x0 := warp(float(ix) / _res * 2.0 - 1.0, tight) * _radius
	var x1 := warp(float(ix + 1) / _res * 2.0 - 1.0, tight) * _radius
	var z0 := warp(float(iz) / _res * 2.0 - 1.0, tight) * _radius
	var z1 := warp(float(iz + 1) / _res * 2.0 - 1.0, tight) * _radius
	var fx := clampf((p.x - x0) / (x1 - x0), 0.0, 1.0)
	var fz := clampf((p.y - z0) / (z1 - z0), 0.0, 1.0)
	var n := _res + 1
	var a := _grid[iz * n + ix]
	var b := _grid[iz * n + ix + 1]
	var c := _grid[(iz + 1) * n + ix + 1]
	var d := _grid[(iz + 1) * n + ix]
	return a + (b - a) * fx + (c - b) * fz if fx > fz else a + (c - d) * fx + (d - a) * fz
