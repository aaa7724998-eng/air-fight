class_name Portrait
extends RefCounted
## 無線電頭像：程式畫的剪影，沒有臉。靠頭部裝備、配色和一個小記號分辨是誰。
## 每幀在別人的 _draw 裡呼叫 Portrait.draw(canvas, 範圍, 名字, 是否正在說話)。

enum Head { PILOT, HEADSET, CAP, TANKER, TROOPER, RADAR }

## 名字片段 -> [頭部, 主色, 面罩或鏡片色, 記號]
const CAST := {
	"燕子": [Head.PILOT, Color(0.2, 0.245, 0.32), Color(0.16, 0.62, 0.5), "swallow"],
	"雨傘": [Head.PILOT, Color(0.27, 0.42, 0.33), Color(0.55, 0.85, 0.62), "umbrella"],
	"節拍": [Head.PILOT, Color(0.5, 0.36, 0.15), Color(1.0, 0.78, 0.32), "beat"],
	"紙鶴": [Head.PILOT, Color(0.62, 0.68, 0.76), Color(0.45, 0.75, 1.0), "crane"],
	"高塔": [Head.HEADSET, Color(0.2, 0.32, 0.4), Color(1.0, 0.77, 0.3), "tower"],
	"天眼": [Head.RADAR, Color(0.25, 0.36, 0.48), Color(0.5, 0.85, 1.0), "eye"],
	"敵軍指揮官": [Head.CAP, Color(0.3, 0.14, 0.13), Color(1.0, 0.42, 0.35), "chevron"],
	"地面縱隊": [Head.TANKER, Color(0.33, 0.37, 0.24), Color(0.8, 0.85, 0.6), "track"],
	"艦隊": [Head.CAP, Color(0.72, 0.77, 0.82), Color(0.45, 0.72, 0.95), "anchor"],
	"空降部隊": [Head.TROOPER, Color(0.3, 0.38, 0.28), Color(0.65, 0.85, 0.55), "chute"],
	"友軍": [Head.PILOT, Color(0.36, 0.43, 0.5), Color(0.5, 0.83, 1.0), "chevron"],
	"日晷": [Head.PILOT, Color(0.55, 0.5, 0.4), Color(0.95, 0.75, 0.35), "sundial"],
	"鐵冬": [Head.PILOT, Color(0.3, 0.33, 0.36), Color(0.75, 0.9, 1.0), "frost"],
	"白后": [Head.PILOT, Color(0.8, 0.77, 0.7), Color(0.85, 0.62, 0.22), "crown"],
	"信風": [Head.PILOT, Color(0.24, 0.42, 0.42), Color(0.6, 1.0, 0.86), "wind"],
	"獨眼鯊": [Head.PILOT, Color(0.24, 0.22, 0.32), Color(1.0, 0.18, 0.12), "shark"],
	"SHADOW": [Head.PILOT, Color(0.5, 0.48, 0.45), Color(0.75, 0.12, 0.1), "ash"],
}
const PLAIN := [Color(0.31, 0.46, 0.62), Color(0.6, 0.5, 0.22), Color(0.56, 0.26, 0.23), Color(0.3, 0.5, 0.36)]


static func look(who: String) -> Array:
	for key: String in CAST:
		if key in who:
			return CAST[key]
	var c: Color = PLAIN[absi(hash(who)) % PLAIN.size()]
	return [Head.PILOT, c.darkened(0.2), c.lightened(0.45), "stripe"]


## 敵方的名字；也可以直接在 draw 的 side 指定 0 我方、1 敵方
static func hostile(who: String) -> bool:
	for k: String in ["敵", "王牌", "SHADOW", "日晷", "鐵冬", "白后", "信風", "獨眼鯊"] + BattleSim.ENEMY_FLIGHTS:
		if k in who:
			return true
	return false


## 只留兩種色調：我方藍、敵方紅。原本的配色只取明暗，人物靠剪影和記號分辨
static func _tone(c: Color, foe: bool, bright: bool) -> Color:
	var v := c.get_luminance()
	if bright:
		return Color(1.0, 0.45, 0.36) if foe else Color(0.45, 0.76, 1.0)
	return (Color(0.62, 0.15, 0.13) if foe else Color(0.16, 0.36, 0.58)).darkened(0.35).lerp(Color(0.95, 0.55, 0.48) if foe else Color(0.6, 0.8, 0.98), clampf(v * 0.85 - 0.12, 0.0, 0.7))


static func draw(canvas: CanvasItem, rect: Rect2, who: String, talking: bool, side := -1) -> void:
	var d := look(who)
	var foe := hostile(who) if side < 0 else side == 1
	var main := _tone(d[1], foe, false)
	var lit := _tone(d[2], foe, true)
	var t := Time.get_ticks_msec() / 1000.0
	var k := minf(rect.size.x, rect.size.y) / 100.0
	var o := rect.get_center() - Vector2.ONE * 50.0 * k      # 以 100×100 為設計格
	var at := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * k
	var shape := func(pts: Array, c: Color) -> void:
		var out := PackedVector2Array()
		for p: Vector2 in pts:
			out.append(o + p * k)
		canvas.draw_colored_polygon(out, c)
	# 底：色調漸層與掃描線
	var back := Color(0.12, 0.035, 0.04) if foe else Color(0.025, 0.065, 0.1)
	canvas.draw_rect(rect, back)
	canvas.draw_polygon([rect.position + Vector2(0, rect.size.y), rect.end, rect.position + Vector2(rect.size.x, rect.size.y * 0.3), rect.position + Vector2(0, rect.size.y * 0.3)],
		[Color(lit, 0.2), Color(lit, 0.2), Color(lit, 0.0), Color(lit, 0.0)])
	# 肩膀與領口
	shape.call([Vector2(4, 100), Vector2(12, 82), Vector2(34, 73), Vector2(66, 73), Vector2(88, 82), Vector2(96, 100)], main.darkened(0.45))
	shape.call([Vector2(38, 72), Vector2(62, 72), Vector2(56, 92), Vector2(44, 92)], main.darkened(0.62))
	for s: float in [-1.0, 1.0]:
		canvas.draw_line(at.call(50 + s * 27, 77), at.call(50 + s * 15, 100), main.darkened(0.15), 4.0 * k, true)
	match d[0]:
		Head.PILOT: _pilot(canvas, o, k, shape, main, lit, d[3])
		Head.HEADSET: _headset(canvas, o, k, shape, main, lit, false)
		Head.RADAR: _headset(canvas, o, k, shape, main, lit, true)
		Head.CAP: _cap(canvas, o, k, shape, main, lit)
		Head.TANKER: _tanker(canvas, o, k, shape, main, lit)
		Head.TROOPER: _trooper(canvas, o, k, shape, main, lit)
	_sign(canvas, o + Vector2(83, 17) * k, 10.5 * k, d[3], lit)
	# 說話時：麥克風燈閃動，下緣聲波跳動
	var beat := absf(sin(t * 17.0) * sin(t * 7.3)) if talking else 0.0
	canvas.draw_circle(at.call(50, 69), (2.6 + beat * 1.6) * k, Color(lit, 0.35 + 0.65 * beat))
	if talking:
		canvas.draw_circle(at.call(50, 69), 7.5 * k, Color(lit, 0.22 * beat))
	for i in 11:
		var h := (1.5 + 8.0 * absf(sin(t * (9.0 + i * 1.7) + i * 2.1)) if talking else 1.2) * k
		canvas.draw_rect(Rect2(rect.position.x + rect.size.x * (0.07 + i * 0.08), rect.end.y - 3.0 * k - h, 3.6 * k, h), Color(lit, 0.75 if talking else 0.3))
	canvas.draw_rect(rect, Color(lit, 0.9 if talking else 0.4), false, 2.0 * maxf(k, 0.7))


static func _arc(o: Vector2, k: float, c: Vector2, r: Vector2, from: float, to: float, n := 18) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n + 1:
		var a := lerpf(from, to, float(i) / n)
		pts.append(o + (c + Vector2(cos(a), sin(a)) * r) * k)
	return pts


## 飛行頭盔：遮陽鏡、氧氣面罩、供氧管
static func _pilot(canvas: CanvasItem, o: Vector2, k: float, shape: Callable, main: Color, lit: Color, mark: String) -> void:
	var dome := _arc(o, k, Vector2(50, 42), Vector2(29, 31), PI * 0.93, TAU + PI * 0.07)
	dome.append(o + Vector2(74, 66) * k)
	dome.append(o + Vector2(62, 75) * k)
	dome.append(o + Vector2(38, 75) * k)
	dome.append(o + Vector2(26, 66) * k)
	canvas.draw_colored_polygon(dome, main)
	canvas.draw_colored_polygon(_arc(o, k, Vector2(50, 42), Vector2(29, 31), PI * 1.5, TAU + PI * 0.07) + PackedVector2Array([o + Vector2(66, 40) * k, o + Vector2(56, 20) * k]), main.darkened(0.2))
	# 耳罩
	for s: float in [-1.0, 1.0]:
		canvas.draw_circle(o + Vector2(50 + s * 25, 54) * k, 8.5 * k, main.darkened(0.35))
		canvas.draw_circle(o + Vector2(50 + s * 25, 54) * k, 4.0 * k, main.darkened(0.1))
	# 遮陽鏡
	var glass := _arc(o, k, Vector2(50, 47), Vector2(23.5, 15), PI, TAU)
	for p: Vector2 in [Vector2(72, 56), Vector2(60, 61), Vector2(40, 61), Vector2(28, 56)]:
		glass.append(o + p * k)
	canvas.draw_colored_polygon(glass, Color(0.03, 0.045, 0.06))
	shape.call([Vector2(31, 45), Vector2(43, 36), Vector2(50, 35.5), Vector2(36, 55), Vector2(31, 53)], Color(lit, 0.42))
	shape.call([Vector2(56, 36.5), Vector2(60, 38), Vector2(47, 57), Vector2(43, 57)], Color(lit, 0.2))
	canvas.draw_polyline(_arc(o, k, Vector2(50, 47), Vector2(24, 15.6), PI, TAU), main.lightened(0.3), 1.8 * k, true)
	# 氧氣面罩
	shape.call([Vector2(37, 58), Vector2(63, 58), Vector2(61, 73), Vector2(55, 81), Vector2(45, 81), Vector2(39, 73)], Color(0.15, 0.165, 0.18))
	shape.call([Vector2(44, 62), Vector2(56, 62), Vector2(54, 76), Vector2(46, 76)], Color(0.24, 0.26, 0.28))
	var hose := PackedVector2Array()
	for i in 9:
		var h := i / 8.0
		hose.append(o + Vector2(52 + sin(h * 2.4) * 17.0, 79 + h * 22.0) * k)
	canvas.draw_polyline(hose, Color(0.12, 0.13, 0.145), 6.0 * k, true)
	# 各人頭盔上的裝飾
	match mark:
		"shark":      # 只有一隻眼
			canvas.draw_circle(o + Vector2(40, 49) * k, 6.0 * k, Color(lit, 0.3))
			canvas.draw_circle(o + Vector2(40, 49) * k, 3.4 * k, lit)
			shape.call([Vector2(47, 12), Vector2(60, 1), Vector2(57, 14)], main.lightened(0.08))
		"crown":
			shape.call([Vector2(35, 17), Vector2(32, 5), Vector2(42, 12), Vector2(50, 2), Vector2(58, 12), Vector2(68, 5), Vector2(65, 17)], lit)
		"frost":
			for x: float in [30.0, 40.0, 50.0, 60.0, 70.0]:
				canvas.draw_line(o + Vector2(x, 24 - absf(x - 50) * -0.18) * k, o + Vector2(x, 31 + fmod(x, 7.0)) * k, Color(lit, 0.75), 2.2 * k, true)
		"ash":
			canvas.draw_line(o + Vector2(50, 11) * k, o + Vector2(50, 31) * k, Color(0.07, 0.06, 0.06), 9.0 * k, true)
		"wind", "swallow":
			canvas.draw_polyline(_arc(o, k, Vector2(50, 44), Vector2(24, 27), PI * 1.12, PI * 1.62), lit, 2.2 * k, true)
		"stripe", "chevron":
			canvas.draw_line(o + Vector2(43, 12.5) * k, o + Vector2(43, 31.5) * k, Color(lit, 0.8), 3.4 * k, true)
			canvas.draw_line(o + Vector2(57, 12.5) * k, o + Vector2(57, 31.5) * k, Color(lit, 0.8), 3.4 * k, true)
		_:
			canvas.draw_line(o + Vector2(50, 11) * k, o + Vector2(50, 31) * k, Color(lit, 0.8), 4.4 * k, true)


static func _face(canvas: CanvasItem, o: Vector2, k: float, shape: Callable, c: Color) -> void:
	shape.call([Vector2(33, 34), Vector2(67, 34), Vector2(66, 58), Vector2(58, 73), Vector2(42, 73), Vector2(34, 58)], c)


## 管制員：耳機與麥克風臂，背後有雷達圈
static func _headset(canvas: CanvasItem, o: Vector2, k: float, shape: Callable, main: Color, lit: Color, radar: bool) -> void:
	if radar:
		var a := Time.get_ticks_msec() / 1000.0 * 1.4
		for r: float in [18.0, 32.0, 46.0]:
			canvas.draw_arc(o + Vector2(50, 42) * k, r * k, 0, TAU, 40, Color(lit, 0.2), 1.3 * k, true)
		canvas.draw_line(o + Vector2(50, 42) * k, o + (Vector2(50, 42) + Vector2.from_angle(a) * 46.0) * k, Color(lit, 0.5), 2.0 * k, true)
	_face(canvas, o, k, shape, Color(0.075, 0.095, 0.12))
	canvas.draw_colored_polygon(_arc(o, k, Vector2(50, 37), Vector2(21, 23), PI * 0.98, TAU + PI * 0.02), main.darkened(0.3))
	canvas.draw_polyline(_arc(o, k, Vector2(50, 42), Vector2(25, 29), PI * 1.02, TAU - PI * 0.02), main.lightened(0.25), 4.0 * k, true)
	for s: float in [-1.0, 1.0]:
		canvas.draw_circle(o + Vector2(50 + s * 24, 47) * k, 9.0 * k, main.lightened(0.1))
		canvas.draw_circle(o + Vector2(50 + s * 24, 47) * k, 5.0 * k, main.darkened(0.45))
	canvas.draw_polyline([o + Vector2(27, 53) * k, o + Vector2(32, 66) * k, o + Vector2(48, 69) * k], main.lightened(0.25), 2.6 * k, true)


## 大盤帽軍官
static func _cap(canvas: CanvasItem, o: Vector2, k: float, shape: Callable, main: Color, lit: Color) -> void:
	_face(canvas, o, k, shape, Color(0.075, 0.08, 0.1))
	shape.call([Vector2(16, 24), Vector2(28, 11), Vector2(50, 6), Vector2(72, 11), Vector2(84, 24), Vector2(70, 32), Vector2(30, 32)], main)
	shape.call([Vector2(30, 30), Vector2(70, 30), Vector2(69, 39), Vector2(31, 39)], main.darkened(0.45))
	shape.call([Vector2(29, 38), Vector2(71, 38), Vector2(64, 46), Vector2(50, 48), Vector2(36, 46)], Color(0.035, 0.04, 0.05))
	shape.call([Vector2(50, 14), Vector2(56, 21), Vector2(50, 28), Vector2(44, 21)], lit)
	for s: float in [-1.0, 1.0]:      # 肩章
		shape.call([Vector2(50 + s * 30, 78), Vector2(50 + s * 43, 84), Vector2(50 + s * 42, 89), Vector2(50 + s * 28, 83)], lit)


## 車長：軟盔與護目鏡
static func _tanker(canvas: CanvasItem, o: Vector2, k: float, shape: Callable, main: Color, lit: Color) -> void:
	_face(canvas, o, k, shape, Color(0.08, 0.085, 0.08))
	canvas.draw_colored_polygon(_arc(o, k, Vector2(50, 42), Vector2(27, 29), PI, TAU) + PackedVector2Array([o + Vector2(77, 62) * k, o + Vector2(66, 66) * k, o + Vector2(66, 42) * k, o + Vector2(34, 42) * k, o + Vector2(34, 66) * k, o + Vector2(23, 62) * k]), main)
	for x: float in [38.0, 50.0, 62.0]:
		canvas.draw_line(o + Vector2(x, 15) * k, o + Vector2(x, 32) * k, main.darkened(0.3), 5.0 * k, true)
	canvas.draw_line(o + Vector2(24, 38) * k, o + Vector2(76, 38) * k, Color(0.07, 0.07, 0.06), 5.0 * k)
	for s: float in [-1.0, 1.0]:
		canvas.draw_circle(o + Vector2(50 + s * 11, 39) * k, 9.6 * k, Color(0.1, 0.1, 0.09))
		canvas.draw_circle(o + Vector2(50 + s * 11, 39) * k, 7.2 * k, Color(lit, 0.55))
		canvas.draw_circle(o + Vector2(48 + s * 11, 37) * k, 2.2 * k, Color(1, 1, 1, 0.6))


## 空降兵：帶護網的鋼盔與頤帶
static func _trooper(canvas: CanvasItem, o: Vector2, k: float, shape: Callable, main: Color, lit: Color) -> void:
	_face(canvas, o, k, shape, Color(0.08, 0.09, 0.08))
	canvas.draw_colored_polygon(_arc(o, k, Vector2(50, 38), Vector2(31, 29), PI, TAU) + PackedVector2Array([o + Vector2(80, 44) * k, o + Vector2(20, 44) * k]), main)
	for i in 5:
		canvas.draw_line(o + Vector2(28 + i * 11, 13 + absf(i - 2) * 4) * k, o + Vector2(24 + i * 13, 43) * k, Color(main.darkened(0.35), 0.8), 1.4 * k, true)
	canvas.draw_line(o + Vector2(20, 43) * k, o + Vector2(80, 43) * k, main.darkened(0.4), 3.6 * k)
	canvas.draw_polyline([o + Vector2(27, 45) * k, o + Vector2(38, 68) * k, o + Vector2(62, 68) * k, o + Vector2(73, 45) * k], main.darkened(0.3), 3.4 * k, true)
	shape.call([Vector2(34, 50), Vector2(66, 50), Vector2(63, 60), Vector2(37, 60)], Color(lit, 0.3))


## 右上角的小記號
static func _sign(canvas: CanvasItem, c: Vector2, r: float, mark: String, col: Color) -> void:
	canvas.draw_circle(c, r * 1.25, Color(0.01, 0.02, 0.035, 0.85))
	var w := maxf(1.2, r * 0.17)
	var line := func(pts: Array) -> void:
		var out := PackedVector2Array()
		for p: Vector2 in pts:
			out.append(c + p * r)
		canvas.draw_polyline(out, col, w, true)
	match mark:
		"swallow": line.call([Vector2(-0.9, -0.35), Vector2(-0.3, -0.3), Vector2(0, 0.05), Vector2(0.3, -0.3), Vector2(0.9, -0.35)]); line.call([Vector2(-0.3, 0.8), Vector2(0, 0.05), Vector2(0.3, 0.8)])
		"umbrella": canvas.draw_arc(c, r * 0.8, PI, TAU, 16, col, w, true); line.call([Vector2(-0.8, 0), Vector2(0.8, 0)]); line.call([Vector2(0, 0), Vector2(0, 0.7), Vector2(0.28, 0.7)])
		"beat": line.call([Vector2(-0.6, 0.75), Vector2(-0.25, -0.75), Vector2(0.25, -0.75), Vector2(0.6, 0.75), Vector2(-0.6, 0.75)]); line.call([Vector2(0, 0.45), Vector2(0.55, -0.6)])
		"crane": line.call([Vector2(-0.9, 0.1), Vector2(-0.1, 0.45), Vector2(0.15, -0.8), Vector2(0.4, 0.4), Vector2(0.9, -0.35)]); line.call([Vector2(-0.1, 0.45), Vector2(0.4, 0.4)])
		"tower": line.call([Vector2(-0.4, 0.8), Vector2(-0.18, -0.2), Vector2(0.18, -0.2), Vector2(0.4, 0.8)]); line.call([Vector2(-0.5, -0.2), Vector2(-0.35, -0.7), Vector2(0.35, -0.7), Vector2(0.5, -0.2), Vector2(-0.5, -0.2)])
		"eye": line.call([Vector2(-0.9, 0), Vector2(0, -0.55), Vector2(0.9, 0), Vector2(0, 0.55), Vector2(-0.9, 0)]); canvas.draw_circle(c, r * 0.24, col)
		"track": line.call([Vector2(-0.8, 0.4), Vector2(-0.55, -0.1), Vector2(0.55, -0.1), Vector2(0.8, 0.4), Vector2(-0.8, 0.4)]); line.call([Vector2(-0.1, -0.4), Vector2(0.95, -0.4)])
		"anchor": line.call([Vector2(0, -0.8), Vector2(0, 0.8)]); canvas.draw_arc(c, r * 0.75, 0.25, PI - 0.25, 14, col, w, true); line.call([Vector2(-0.4, -0.4), Vector2(0.4, -0.4)])
		"chute": canvas.draw_arc(c + Vector2(0, -r * 0.1), r * 0.75, PI, TAU, 16, col, w, true); line.call([Vector2(-0.75, -0.1), Vector2(0, 0.8), Vector2(0.75, -0.1), Vector2(-0.75, -0.1)])
		"sundial": canvas.draw_arc(c, r * 0.8, 0, TAU, 24, col, w, true); line.call([Vector2(0, 0.1), Vector2(0.45, -0.45)])
		"frost":
			for i in 3:
				var v := Vector2.from_angle(PI * i / 3.0) * 0.8
				line.call([-v, v])
		"crown": line.call([Vector2(-0.8, 0.5), Vector2(-0.8, -0.4), Vector2(-0.35, 0.05), Vector2(0, -0.65), Vector2(0.35, 0.05), Vector2(0.8, -0.4), Vector2(0.8, 0.5), Vector2(-0.8, 0.5)])
		"wind":
			for y: float in [-0.45, 0.0, 0.45]:
				line.call([Vector2(-0.8, y), Vector2(0.45 - absf(y) * 0.5, y), Vector2(0.75 - absf(y) * 0.5, y - 0.22)])
		"shark": line.call([Vector2(-0.8, 0.5), Vector2(0.35, -0.8), Vector2(0.45, 0.5), Vector2(-0.8, 0.5)])
		"ash": line.call([Vector2(-0.6, -0.6), Vector2(0.6, 0.6)]); line.call([Vector2(0.6, -0.6), Vector2(-0.6, 0.6)])
		_: line.call([Vector2(-0.6, 0.35), Vector2(0, -0.35), Vector2(0.6, 0.35)])
