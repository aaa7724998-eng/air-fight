class_name MapFx
extends Control
## 世界地圖的動態視覺：戰火、行軍箭頭、部隊圖示，以及畫在省份裡的戰線。
## 用法：疊在地圖上層。每幀先 begin()，再呼叫 draw_battle / draw_arrow / draw_unit / draw_ping 排入要畫的東西，
## 位置都是本 Control 的座標。戰線與日夜用 set_fronts / set_clock 寫進 world_map.gdshader 的材質。

enum Unit { ARMY, FLEET, WING, ACE, FOE_ACE, AIRSHIP, CONVOY, LANDING }

const INK := Color(0.02, 0.05, 0.09, 0.88)
const EMBER := Color(1.0, 0.5, 0.16)

var scale_px := 1.0            ## 圖示與特效的整體大小
var _items: Array[Array] = []
var _t := 0.0
var _glow := Control.new()     ## 火光用加亮混色，獨立一層
var _puff: Texture2D
static var _span := {}         ## 省份編號 -> 取樣到的像素位置


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_glow.mouse_filter = MOUSE_FILTER_IGNORE
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = add
	_glow.draw.connect(_draw_glow)


func _ready() -> void:
	_puff = World.puff_texture()
	add_child(_glow)
	_glow.set_anchors_and_offsets_preset(PRESET_FULL_RECT)


func _process(dt: float) -> void:
	_t += dt
	if is_visible_in_tree():
		queue_redraw()
		_glow.queue_redraw()


## 清掉上一幀排入的內容
func begin() -> void:
	_items.clear()


## 交戰地點。strength 0~1 決定爆炸密度與煙的大小；air = 空戰（纏鬥尾跡），sea = 海戰（水柱）
func draw_battle(pos: Vector2, strength: float, kind := "land") -> void:
	_items.append(["battle", pos, clampf(strength, 0.0, 1.0), kind])


## 行軍箭頭。progress 0~1 = 隊伍走到哪；bend 讓路線彎曲，避免重疊
func draw_arrow(from: Vector2, to: Vector2, color: Color, progress := 1.0, bend := 0.16, retreat := false) -> void:
	_items.append(["arrow", from, to, color, clampf(progress, 0.0, 1.0), bend, retreat])


## 部隊圖示。heading 是行進方向（零向量 = 靜止）；pick = 被選取
func draw_unit(pos: Vector2, unit: Unit, color: Color, heading := Vector2.ZERO, pick := false, hp := 1.0) -> void:
	_items.append(["unit", pos, unit, color, heading, pick, hp])


## 提醒用的擴散圓圈，例如剛發生的新聞地點
func draw_ping(pos: Vector2, color: Color) -> void:
	_items.append(["ping", pos, color])


## 箭頭路線上的一點，部隊圖示要沿著同一條線走時用
static func along(from: Vector2, to: Vector2, t: float, bend := 0.16) -> Vector2:
	var mid := (from + to) * 0.5 + (to - from).orthogonal() * bend
	return from.lerp(mid, t).lerp(mid.lerp(to, t), t)


# ---------------------------------------------------------------- 地圖材質

## list 每項： {"province": 編號, "from": 進攻方所在的地圖座標（WorldData 的 pos）, "color": 進攻方顏色, "taken": 已攻下 0~1, "heat": 激烈程度 0~1}
static func set_fronts(mat: ShaderMaterial, ids: Image, list: Array) -> void:
	var war := PackedFloat32Array()
	var invader := PackedColorArray()
	var front := PackedVector4Array()
	war.resize(32)
	invader.resize(32)
	front.resize(32)
	for d: Dictionary in list:
		var i: int = d.province
		var here: Vector2 = WorldData.PROVINCES[i].pos
		var dir := (here - Vector2(d.from)).normalized()
		var lo := INF
		var hi := -INF
		for p: Vector2 in _pixels(ids, i):
			var k := p.dot(dir)
			lo = minf(lo, k)
			hi = maxf(hi, k)
		if lo > hi:
			continue
		war[i] = d.get("heat", 0.6)
		invader[i] = d.color
		front[i] = Vector4(dir.x, dir.y, lerpf(lo - 4.0, hi + 4.0, clampf(d.taken, 0.0, 1.0)), 1.0)
	mat.set_shader_parameter("war", war)
	mat.set_shader_parameter("invader", invader)
	mat.set_shader_parameter("front", front)


## hour 0~24（負值 = 關閉日夜），clouds 0~1
static func set_clock(mat: ShaderMaterial, hour: float, clouds := 0.5) -> void:
	mat.set_shader_parameter("hour", hour)
	mat.set_shader_parameter("overcast", clouds)


## 前線中點的地圖座標，戰火要畫在這裡才會跟著推移
static func front_point(ids: Image, province: int, from: Vector2, taken: float) -> Vector2:
	var dir := (Vector2(WorldData.PROVINCES[province].pos) - from).normalized()
	var lo := INF
	var hi := -INF
	var list := _pixels(ids, province)
	for p in list:
		var k := p.dot(dir)
		lo = minf(lo, k)
		hi = maxf(hi, k)
	var want := lerpf(lo, hi, clampf(taken, 0.08, 0.92))
	var sum := Vector2.ZERO
	var n := 0
	for p in list:
		if absf(p.dot(dir) - want) < 7.0:
			sum += p
			n += 1
	return sum / n if n else Vector2(WorldData.PROVINCES[province].pos)


static func _pixels(ids: Image, province: int) -> PackedVector2Array:
	if _span.is_empty():      # 每 5 像素取樣一次，只在第一次做
		for y in range(0, WorldData.SIZE.y, 5):
			for x in range(0, WorldData.SIZE.x, 5):
				var id := roundi(ids.get_pixel(x, y).r * 255.0)
				if id < WorldData.PROVINCES.size():
					if not _span.has(id):
						_span[id] = PackedVector2Array()
					_span[id].append(Vector2(x, y))
	return _span.get(province, PackedVector2Array())


# ---------------------------------------------------------------- 繪製

func _rand(a: float, b: float) -> float:
	return fposmod(sin(a * 127.1 + b * 311.7) * 43758.5453, 1.0)


func _spot(p: Vector2, r: float, c: Color, on: CanvasItem) -> void:
	on.draw_texture_rect(_puff, Rect2(p - Vector2.ONE * r, Vector2.ONE * r * 2.0), false, c)


func _draw() -> void:
	for d in _items:
		match d[0]:
			"arrow": _arrow(d)
	for d in _items:
		match d[0]:
			"battle": _smoke(d)
			"ping": _ping(d)
	for d in _items:
		if d[0] == "unit":
			_unit(d)


## 煙柱：幾團煙從不同位置升起、飄散
func _smoke(d: Array) -> void:
	var at: Vector2 = d[1]
	var k: float = d[2]
	var key := at.x * 0.37 + at.y * 0.73
	if d[3] == "air":
		_dogfight(at, k, key)
		return
	var n := 3 + int(k * 5.0)
	for i in n:
		var life := 2.6 + _rand(key, i) * 1.8
		var phase := _t / life + _rand(i, key)
		var age := fposmod(phase, 1.0)
		var cycle := floorf(phase)
		var base := at + Vector2(_rand(key + cycle, i) - 0.5, _rand(i + cycle, key + 5.0) - 0.5) * Vector2(44, 26) * (0.4 + k * 0.6) * scale_px
		var col := Color(0.62, 0.7, 0.74) if d[3] == "sea" else Color(0.1, 0.095, 0.1)
		_spot(base + Vector2(age * 15.0, -age * 25.0) * scale_px, (5.0 + age * 15.0) * (0.6 + k * 0.6) * scale_px, Color(col, sin(age * PI) * (0.4 + 0.3 * k)), self)


## 空戰：互相咬尾的弧線
func _dogfight(at: Vector2, k: float, key: float) -> void:
	for i in 2 + int(k * 3.0):
		var r := (9.0 + i * 5.0) * scale_px
		var spin := (1.0 if i % 2 == 0 else -1.0) * (1.7 - i * 0.16)
		var a := _t * spin + _rand(key, i) * TAU
		var centre := at + Vector2(sin(_t * 0.7 + i), cos(_t * 0.5 + i * 2.0)) * 6.0 * scale_px
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		for s in 12:
			pts.append(centre + Vector2.from_angle(a - signf(spin) * s * 0.13) * Vector2(r, r * 0.62))
			cols.append(Color(1, 1, 1, 0.75 * (1.0 - s / 11.0)))
		draw_polyline_colors(pts, cols, 1.8 * scale_px, true)
		draw_circle(pts[0], 2.2 * scale_px, Color.WHITE if i % 2 == 0 else Color(1.0, 0.45, 0.35))


func _draw_glow() -> void:
	for d in _items:
		if d[0] != "battle":
			continue
		var at: Vector2 = d[1]
		var k: float = d[2]
		var key := at.x * 0.37 + at.y * 0.73
		var beat := 0.75 + 0.25 * sin(_t * 7.0 + key) * sin(_t * 3.1 + key * 2.0)
		_spot(at, (26.0 + 26.0 * k) * scale_px, Color(1.0, 0.36, 0.1, (0.16 + 0.24 * k) * beat), _glow)
		for i in 3 + int(k * 7.0):      # 砲火閃光
			var life := 0.55 + _rand(i, key) * 1.1
			var phase := _t / life + _rand(key, i * 3.0)
			var age := fposmod(phase, 1.0)
			if age > 0.42:
				continue
			var cycle := floorf(phase)
			var p := at + Vector2(_rand(key + cycle * 1.7, i) - 0.5, _rand(i, key + cycle * 2.3) - 0.5) * Vector2(58, 36) * (0.45 + k * 0.55) * scale_px
			var f := 1.0 - age / 0.42
			_spot(p, (4.0 + 9.0 * _rand(cycle, i)) * (1.3 - f * 0.4) * scale_px, Color(1.0, 0.62 + 0.3 * f, 0.25 + 0.5 * f, f), _glow)
			if i % 3 == 0 and d[3] != "sea":      # 曳光
				var dir := Vector2.from_angle(_rand(cycle, key + i) * TAU)
				_glow.draw_line(p, p + dir * (8.0 + age * 40.0) * scale_px, Color(1.0, 0.7, 0.3, f * 0.7), 1.4 * scale_px)


func _arrow(d: Array) -> void:
	var from: Vector2 = d[1]
	var to: Vector2 = d[2]
	var col: Color = d[3]
	var length := from.distance_to(to)
	if length < 8.0:
		return
	const N := 22
	var mid := PackedVector2Array()
	for i in N + 1:
		mid.append(along(from, to, lerpf(0.05, 1.0 - 16.0 * scale_px / length, float(i) / N), d[5]))
	var whole := _band(mid, 0, N)
	draw_polyline(whole + PackedVector2Array([whole[0]]), Color(0, 0.01, 0.03, 0.55), 3.0, true)
	draw_colored_polygon(whole, Color(col.darkened(0.35), 0.42))
	var done := int(round(d[4] * N))
	if done > 0:
		draw_colored_polygon(_band(mid, 0, done), Color(col, 0.88))
	# 流動的箭紋，撤退時反向
	var flow := fposmod(_t * (-0.55 if d[6] else 0.55), 1.0)
	for i in range(0, N, 3):
		var x := i + flow * 3.0
		if x >= N - 1:
			continue
		var j := int(x)
		var p := mid[j].lerp(mid[j + 1], x - j)
		var dir := (mid[j + 1] - mid[j]).normalized() * (-1.0 if d[6] else 1.0)
		var w := _girth(x / N) * 0.62
		draw_polyline([p - dir * w + dir.orthogonal() * w, p, p - dir * w - dir.orthogonal() * w], Color(1, 1, 1, 0.6 if x <= done else 0.2), 1.7 * scale_px, true)
	var tip := (mid[N] - mid[N - 1]).normalized()
	var side := tip.orthogonal() * 11.0 * scale_px
	var head := PackedVector2Array([mid[N] + tip * 15.0 * scale_px, mid[N] + side, mid[N] - side])
	draw_colored_polygon(head, col if d[4] > 0.97 else Color(col, 0.7))
	draw_polyline(head + PackedVector2Array([head[0]]), Color(0, 0.01, 0.03, 0.6), 1.5, true)


func _girth(k: float) -> float:
	return lerpf(2.6, 6.2, k) * scale_px


func _band(mid: PackedVector2Array, a: int, b: int) -> PackedVector2Array:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in range(a, b + 1):
		var n := (mid[mini(i + 1, mid.size() - 1)] - mid[maxi(i - 1, 0)]).normalized().orthogonal() * _girth(float(i) / (mid.size() - 1))
		left.append(mid[i] + n)
		right.append(mid[i] - n)
	right.reverse()
	return left + right


func _ping(d: Array) -> void:
	for i in 2:
		var k := fposmod(_t * 0.7 + i * 0.5, 1.0)
		draw_arc(d[1], (8.0 + k * 34.0) * scale_px, 0, TAU, 40, Color(d[2], (1.0 - k) * 0.85), 2.4 * scale_px, true)


# ---------------------------------------------------------------- 部隊圖示

## 圖示輪廓，單位格約 ±10，朝右
const ARMY := [[Vector2(-10, 3), Vector2(-8, 6), Vector2(8, 6), Vector2(10, 3), Vector2(8, 1), Vector2(-9, 1)], [Vector2(-5, 0), Vector2(-3, -4), Vector2(3, -4), Vector2(4, 0)], [Vector2(3, -3), Vector2(11, -4), Vector2(11, -2.6), Vector2(4, -1.4)]]
const FLEET := [[Vector2(-11, 1), Vector2(-9, 6), Vector2(7, 6), Vector2(12, 1)], [Vector2(-5, 0), Vector2(-4, -4), Vector2(2, -4), Vector2(3, 0)], [Vector2(-2, -4), Vector2(-1.4, -9), Vector2(-0.4, -9), Vector2(0.2, -4)], [Vector2(4, 0), Vector2(5, -2), Vector2(10, -2.6), Vector2(10, -1.6), Vector2(8, 0)]]
const JET := [[Vector2(12, 0), Vector2(5, -1.6), Vector2(-9, -1.6), Vector2(-9, 1.6), Vector2(5, 1.6)], [Vector2(3, -1), Vector2(-5, -9), Vector2(-7.5, -9), Vector2(-4.5, -1)], [Vector2(3, 1), Vector2(-4.5, 1), Vector2(-7.5, 9), Vector2(-5, 9)], [Vector2(-6.5, -1), Vector2(-10, -5), Vector2(-11.5, -5), Vector2(-9.5, -1)], [Vector2(-6.5, 1), Vector2(-9.5, 1), Vector2(-11.5, 5), Vector2(-10, 5)]]
const DELTA := [[Vector2(13, 0), Vector2(-9, -8.5), Vector2(-7, -1.5), Vector2(-10, 0), Vector2(-7, 1.5), Vector2(-9, 8.5)]]
const SHIP := [[Vector2(13, 0), Vector2(8, -3), Vector2(-10, -3), Vector2(-12, 0), Vector2(-10, 3), Vector2(8, 3)], [Vector2(6, -4.6), Vector2(4, -7.4), Vector2(-9, -7.4), Vector2(-10, -4.6)], [Vector2(6, 4.6), Vector2(-10, 4.6), Vector2(-9, 7.4), Vector2(4, 7.4)]]
const TRUCKS := [[Vector2(-11, 4), Vector2(-11, -4), Vector2(2, -4), Vector2(2, 4)], [Vector2(3, 4), Vector2(3, -2), Vector2(7, -2), Vector2(10, 1), Vector2(10, 4)]]
const BOATS := [[Vector2(-10, -2), Vector2(-8, 4), Vector2(8, 4), Vector2(11, -3), Vector2(7, -1)], [Vector2(-7, -3), Vector2(-7, -7), Vector2(-2, -7), Vector2(-2, -3)]]


func _unit(d: Array) -> void:
	var at: Vector2 = d[1]
	var kind: int = d[2]
	var col: Color = d[3]
	var heading: Vector2 = d[4]
	var elite := kind in [Unit.ACE, Unit.FOE_ACE, Unit.AIRSHIP]
	var r := (16.0 if elite else 13.0) * scale_px
	if d[5]:
		draw_arc(at, r + (5.0 + sin(_t * 5.0) * 1.5) * scale_px, 0, TAU, 40, Color.WHITE, 2.4 * scale_px, true)
	# 底牌：一般部隊圓形，精英是菱形
	var plate := PackedVector2Array()
	for i in (4 if elite else 24):
		plate.append(at + Vector2.from_angle(TAU * i / (4 if elite else 24)) * r * (1.18 if elite else 1.0))
	draw_colored_polygon(plate, INK)
	plate.append(plate[0])
	draw_polyline(plate, col, (2.6 if elite else 2.0) * scale_px, true)
	if heading != Vector2.ZERO:      # 行進方向的小尖
		var h := heading.normalized()
		var tip := at + h * (r + 6.5 * scale_px) * (1.12 if elite else 1.0)
		draw_colored_polygon([tip, tip - h * 6.0 * scale_px + h.orthogonal() * 5.0 * scale_px, tip - h * 6.0 * scale_px - h.orthogonal() * 5.0 * scale_px], col)
	var shape: Array = [ARMY, FLEET, JET, DELTA, DELTA, SHIP, TRUCKS, BOATS][kind]
	var flying := kind in [Unit.WING, Unit.ACE, Unit.FOE_ACE, Unit.AIRSHIP]
	var turn := (heading.angle() if heading != Vector2.ZERO else -PI / 2) if flying else 0.0
	var flip := -1.0 if not flying and heading.x < -0.01 else 1.0
	var k := (0.82 if elite else 0.74) * scale_px
	for part: Array in shape:
		var pts := PackedVector2Array()
		for v: Vector2 in part:
			pts.append(at + Vector2(v.x * flip, v.y).rotated(turn) * k)
		draw_colored_polygon(pts, Color.WHITE if kind != Unit.FOE_ACE else Color(1.0, 0.55, 0.45))
	if d[6] < 0.995:      # 兵力
		var bar := Rect2(at + Vector2(-r, r + 3.0 * scale_px), Vector2(r * 2.0, 3.6 * scale_px))
		draw_rect(bar.grow(1.0), INK)
		bar.size.x *= maxf(d[6], 0.0)
		draw_rect(bar, Color("6fe08a") if d[6] > 0.5 else (Color("ffd34f") if d[6] > 0.25 else Color("ff6b5a")))
