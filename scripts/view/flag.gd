class_name Flag
extends RefCounted
## 六國的國旗與國徽，全部用程式畫，圖案皆為原創。nation 是 Campaign.NATIONS 的編號：
## 0 赫利昂（日出與晷線）、1 格拉姆（立劍）、2 伏洛斯（雪峰）、3 薩維亞（王冠與麥穗）、4 艾斯塔（羅盤與季風）、5 拉岡（群島與浪）

const INK := Color(0.02, 0.03, 0.05)


## 橫式國旗，建議長寬比 3:2；會加上一點布料的明暗
static func draw(canvas: CanvasItem, rect: Rect2, nation: int) -> void:
	var o := rect.position
	var w := rect.size.x
	var h := rect.size.y
	var box := func(x: float, y: float, bw: float, bh: float, c: Color) -> void: canvas.draw_rect(Rect2(o + Vector2(x * w, y * h), Vector2(bw * w, bh * h)), c)
	var poly := func(pts: Array, c: Color) -> void:
		var out := PackedVector2Array()
		for p: Vector2 in pts:
			out.append(o + p * rect.size)
		canvas.draw_colored_polygon(out, c)
	match nation:
		-1:      # 沒有國家：素面灰旗
			box.call(0, 0, 1, 1, Color("3a4048"))
		0:
			box.call(0, 0, 1, 1, Color("1f4f8f"))
			box.call(0, 0.74, 1, 0.26, Color("e9e4d4"))
			box.call(0, 0.74, 1, 0.05, Color("e8b23a"))
			_sun(canvas, o + Vector2(0.5 * w, 0.74 * h), h * 0.3, Color("f0bd45"))
		1:
			box.call(0, 0, 1, 1, Color("4a525b"))
			box.call(0, 0, 0.3, 1, Color("23282e"))
			box.call(0.3, 0, 0.025, 1, Color("d9dee2"))
			_sword(canvas, o + Vector2(0.15 * w, 0.5 * h), h * 0.4, Color("e6eaed"))
			box.call(0.325, 0.44, 0.675, 0.12, Color("8f9aa5"))
		2:
			box.call(0, 0, 1, 1, Color("8e2620"))
			poly.call([Vector2(0, 1), Vector2(0, 0.86), Vector2(0.22, 0.5), Vector2(0.34, 0.66), Vector2(0.52, 0.27), Vector2(0.7, 0.62), Vector2(0.8, 0.5), Vector2(1, 0.84), Vector2(1, 1)], Color("4b1512"))
			_peak(canvas, o + Vector2(0.52 * w, 0.27 * h), h * 0.26, Color("f1f3f4"))
			canvas.draw_circle(o + Vector2(0.8 * w, 0.24 * h), h * 0.09, Color("f1f3f4"))
		3:
			box.call(0, 0, 1, 1, Color("d3a02c"))
			box.call(0.34, 0, 0.32, 1, Color("6d1f2e"))
			box.call(0.325, 0, 0.015, 1, Color("f4ead0"))
			box.call(0.66, 0, 0.015, 1, Color("f4ead0"))
			_crown(canvas, o + Vector2(0.5 * w, 0.42 * h), h * 0.23, Color("f0c556"))
			for s: float in [-1.0, 1.0]:
				_ear(canvas, o + Vector2(0.5 * w, 0.88 * h), h * 0.3, s, Color("f0c556"))
		4:
			box.call(0, 0, 1, 1, Color("1f7a5a"))
			for i in 3:
				_wind(canvas, o + Vector2(0.42 * w, (0.3 + i * 0.2) * h), w * 0.52, h * 0.05, Color("dff1e6"))
			poly.call([Vector2(0, 0), Vector2(0.4, 0.5), Vector2(0, 1)], Color("12463a"))
			_compass(canvas, o + Vector2(0.15 * w, 0.5 * h), h * 0.2, Color("f3e7b8"))
		_:
			box.call(0, 0, 1, 1, Color("5b3585"))
			box.call(0, 0.66, 1, 0.34, Color("24163b"))
			for i in 3:
				_isle(canvas, o + Vector2((0.27 + i * 0.23) * w, 0.66 * h), h * (0.2 if i != 1 else 0.33), Color("efe6d2"))
			_wave(canvas, o + Vector2(0.015 * w, 0.76 * h), w * 0.97, h * 0.055, Color("b99be0"))
			_wave(canvas, o + Vector2(0.015 * w, 0.89 * h), w * 0.97, h * 0.045, Color("8663b5"))
	# 布料起伏與邊
	for i in 12:
		var fold := [0.0, 0.0]
		for k in 2:
			fold[k] = 0.09 + 0.09 * sin((i + k) / 12.0 * 13.0)
		var x0 := o.x + i / 12.0 * w
		var x1 := o.x + (i + 1) / 12.0 * w
		canvas.draw_polygon([Vector2(x0, o.y), Vector2(x1, o.y), Vector2(x1, o.y + h), Vector2(x0, o.y + h)],
			[Color(0, 0, 0, fold[0]), Color(0, 0, 0, fold[1]), Color(0, 0, 0, fold[1]), Color(0, 0, 0, fold[0])])
	canvas.draw_rect(rect, Color(INK, 0.55), false, maxf(1.0, h * 0.015))


## 盾形國徽，r 是半高；適合小尺寸
static func crest(canvas: CanvasItem, c: Vector2, r: float, nation: int) -> void:
	var back: Array = [["1f4f8f", "173a69"], ["4a525b", "2b3138"], ["8e2620", "5a1814"], ["d3a02c", "6d1f2e"], ["1f7a5a", "12463a"], ["5b3585", "24163b"], ["3a4048", "2c3138"]][nation if nation >= 0 else 6]
	var edge := _shield(c, r)
	canvas.draw_colored_polygon(edge, Color(back[0]))
	var half := PackedVector2Array([c + Vector2(0, -r)])
	for p in edge:
		if p.x >= c.x - 0.01:
			half.append(p)
	half.append(c + Vector2(0, r))
	canvas.draw_colored_polygon(_shield_half(c, r), Color(back[1]))
	match nation:
		-1: pass
		0: _sun(canvas, c + Vector2(0, r * 0.28), r * 0.52, Color("f0bd45"))
		1: _sword(canvas, c, r * 0.68, Color("e6eaed"))
		2: _peak(canvas, c + Vector2(0, -r * 0.42), r * 0.8, Color("f1f3f4"))
		3: _crown(canvas, c + Vector2(0, -r * 0.05), r * 0.5, Color("fbf2d6"))
		4: _compass(canvas, c - Vector2(0, r * 0.05), r * 0.56, Color("f3e7b8"))
		_:
			_isle(canvas, c + Vector2(0, r * 0.2), r * 0.62, Color("efe6d2"))
			_wave(canvas, c + Vector2(-r * 0.5, r * 0.42), r, r * 0.11, Color("b99be0"))
	edge.append(edge[0])
	canvas.draw_polyline(edge, Color(0.93, 0.93, 0.9), maxf(1.4, r * 0.075), true)


static func _shield(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array([c + Vector2(-0.78, -0.86) * r, c + Vector2(0, -1.0) * r, c + Vector2(0.78, -0.86) * r])
	for i in 9:
		var k := i / 8.0
		pts.append(c + Vector2(0.78 * cos(k * PI * 0.5), 0.05 + 0.95 * sin(k * PI * 0.5)) * r)
	for i in range(7, -1, -1):
		var k := i / 8.0
		pts.append(c + Vector2(-0.78 * cos(k * PI * 0.5), 0.05 + 0.95 * sin(k * PI * 0.5)) * r)
	return pts


static func _shield_half(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array([c + Vector2(0, -1.0) * r, c + Vector2(0.78, -0.86) * r])
	for i in 9:
		var k := i / 8.0
		pts.append(c + Vector2(0.78 * cos(k * PI * 0.5), 0.05 + 0.95 * sin(k * PI * 0.5)) * r)
	return pts


# ---------------------------------------------------------------- 圖案

static func _tri(canvas: CanvasItem, a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
	canvas.draw_colored_polygon([a, b, c], col)


## 從地平線升起的半日，七道光芒長短不一，中間一根是晷針
static func _sun(canvas: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var disc := PackedVector2Array()
	for i in 21:
		disc.append(c - Vector2(cos(PI * i / 20.0), sin(PI * i / 20.0)) * r)
	canvas.draw_colored_polygon(disc, col)
	for i in 7:
		var d := Vector2.from_angle(-PI * (i + 0.5) / 7.0)
		var reach := 2.15 if i == 3 else 1.68
		_tri(canvas, c + d * r * 1.16 + d.orthogonal() * r * 0.1, c + d * r * 1.16 - d.orthogonal() * r * 0.1, c + d * r * reach, col)


static func _sword(canvas: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	canvas.draw_colored_polygon([c + Vector2(0, -1.0) * r, c + Vector2(0.1, -0.82) * r, c + Vector2(0.085, 0.42) * r, c + Vector2(-0.085, 0.42) * r, c + Vector2(-0.1, -0.82) * r], col)
	canvas.draw_line(c + Vector2(0, -0.8) * r, c + Vector2(0, 0.4) * r, col.darkened(0.35), maxf(1.0, r * 0.03))
	canvas.draw_colored_polygon([c + Vector2(-0.42, 0.4) * r, c + Vector2(-0.34, 0.33) * r, c + Vector2(0.34, 0.33) * r, c + Vector2(0.42, 0.4) * r, c + Vector2(0.3, 0.48) * r, c + Vector2(-0.3, 0.48) * r], col)
	canvas.draw_rect(Rect2(c + Vector2(-0.05, 0.48) * r, Vector2(0.1, 0.34) * r), col.darkened(0.25))
	canvas.draw_circle(c + Vector2(0, 0.9) * r, r * 0.1, col)


## 山頂積雪，邊緣鋸齒
static func _peak(canvas: CanvasItem, top: Vector2, r: float, col: Color) -> void:
	canvas.draw_colored_polygon([top, top + Vector2(0.62, 1.0) * r, top + Vector2(0.36, 0.78) * r, top + Vector2(0.2, 1.08) * r, top + Vector2(0.02, 0.76) * r, top + Vector2(-0.18, 1.12) * r, top + Vector2(-0.32, 0.8) * r, top + Vector2(-0.6, 1.02) * r], col)


static func _crown(canvas: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	canvas.draw_colored_polygon([c + Vector2(-0.9, 0.55) * r, c + Vector2(-1.0, -0.4) * r, c + Vector2(-0.48, 0.08) * r, c + Vector2(0, -0.78) * r, c + Vector2(0.48, 0.08) * r, c + Vector2(1.0, -0.4) * r, c + Vector2(0.9, 0.55) * r], col)
	canvas.draw_rect(Rect2(c + Vector2(-0.9, 0.64) * r, Vector2(1.8, 0.24) * r), col)
	for p: Vector2 in [Vector2(-1.0, -0.5), Vector2(0, -0.9), Vector2(1.0, -0.5)]:
		canvas.draw_circle(c + p * r, r * 0.13, col)


## 一枝彎向外側的麥穗
static func _ear(canvas: CanvasItem, foot: Vector2, r: float, side: float, col: Color) -> void:
	for i in 6:
		var k := i / 5.0
		var p := foot + Vector2(side * (0.1 + k * k * 0.42), -k * 0.62) * r
		var d := Vector2(side * (0.25 + k * 0.7), -1.0).normalized()
		canvas.draw_colored_polygon([p, p + (d * 0.13 + d.orthogonal() * 0.055) * r, p + d * 0.27 * r, p + (d * 0.13 - d.orthogonal() * 0.055) * r], col)


static func _compass(canvas: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	canvas.draw_arc(c, r * 0.74, 0, TAU, 36, col, maxf(1.2, r * 0.09), true)
	for i in 4:
		var d := Vector2.from_angle(PI * 0.5 * i - PI * 0.5)
		var long := 1.25 if i == 0 else 1.05
		_tri(canvas, c + d * r * long, c + d.orthogonal() * r * 0.2, c, col)
		_tri(canvas, c + d * r * long, c - d.orthogonal() * r * 0.2, c, col.darkened(0.3))


## 一道風：直線末端捲起
static func _wind(canvas: CanvasItem, from: Vector2, length: float, t: float, col: Color) -> void:
	var pts := PackedVector2Array([from])
	for i in 15:
		var k := i / 14.0
		pts.append(from + Vector2(length * 0.8 + sin(k * PI * 1.35) * length * 0.13, -(1.0 - cos(k * PI * 1.35)) * t * 1.25))
	canvas.draw_polyline(pts, col, maxf(1.2, t * 0.75), true)


## 小島：圓緩山丘加一棵傾斜的棕櫚
static func _isle(canvas: CanvasItem, foot: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 13:
		var a := PI * i / 12.0
		pts.append(foot + Vector2(-cos(a) * 0.62, -sin(a) * 0.42) * r)
	canvas.draw_colored_polygon(pts, col)
	var top := foot + Vector2(0.2, -1.12) * r
	canvas.draw_polyline([foot + Vector2(-0.02, -0.36) * r, foot + Vector2(0.06, -0.8) * r, top], col, maxf(1.2, r * 0.07), true)
	for a: float in [-2.75, -2.1, -1.2, -0.45, 0.25]:
		var d := Vector2.from_angle(a)
		var tip := top + d * r * 0.42 + Vector2(0, r * 0.12)
		_tri(canvas, top + d.orthogonal() * r * 0.06, top - d.orthogonal() * r * 0.06, tip, col)


static func _wave(canvas: CanvasItem, from: Vector2, width: float, t: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 41:
		var k := i / 40.0
		pts.append(from + Vector2(k * width, sin(k * TAU * 4.0) * t * 0.6))
	canvas.draw_polyline(pts, col, maxf(1.2, t * 0.75), true)
