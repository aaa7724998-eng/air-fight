class_name Extra
extends Control
## 「世界日報」號外：重大事件時旋入畫面，約 2.5 秒後淡出。同時多則會排隊。不擋觸控。
## kind： war 宣戰與陷落、dip 外交、front 戰線、ace 王牌、alert 警報

const PAPER := Vector2(560, 372)
const INK := Color(0.09, 0.08, 0.075)
const RED := Color(0.6, 0.1, 0.08)
const SPIN := 0.55
const HOLD := 2.6

var _queue: Array[Array] = []
var _t := -1.0
var _font: Font
var _seed := 0


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_font = load("res://assets/fonts/NotoSansTC-subset.ttf")


func show_extra(title: String, sub: String, kind: String) -> void:
	_queue.append([title, sub, kind])
	if _t < 0.0:
		_next()


func busy() -> bool:
	return _t >= 0.0


func _next() -> void:
	_t = 0.0 if not _queue.is_empty() else -1.0
	_seed = randi() % 1000
	queue_redraw()


func _process(dt: float) -> void:
	if _t < 0.0:
		return
	_t += dt
	if _t > SPIN + HOLD + 0.45:
		_queue.pop_front()
		_next()
	queue_redraw()


func _draw() -> void:
	if _t < 0.0 or _queue.is_empty():
		return
	var d: Array = _queue[0]
	var k := clampf(_t / SPIN, 0.0, 1.0)
	var ease := 1.0 - pow(1.0 - k, 3.0)
	var out := clampf((_t - SPIN - HOLD) / 0.45, 0.0, 1.0)
	var bump := 1.0 + 0.07 * sin(clampf((_t - SPIN) / 0.18, 0.0, 1.0) * PI)      # 落定時頓一下
	var fit := minf(1.0, minf(size.x / 760.0, size.y / 470.0))
	var zoom := lerpf(0.12, 1.0, ease) * bump * fit * (1.0 + out * 0.08)
	var turn := lerpf(-TAU * 1.6, -0.052, ease)
	var a := clampf(k * 4.0, 0.0, 1.0) * (1.0 - out)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0.01, 0.02, 0.45 * ease * (1.0 - out)))
	var mid := size * 0.5
	draw_set_transform(mid + Vector2(14, 18) * zoom, turn, Vector2.ONE * zoom)
	draw_rect(Rect2(-PAPER * 0.5, PAPER), Color(0, 0, 0, 0.4 * a))
	draw_set_transform(mid, turn, Vector2.ONE * zoom)
	_paper(d, a)
	draw_set_transform(Vector2.ZERO)


func _fit(s: String, width: float, big: int) -> int:
	var n := big
	while n > 14 and _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, n).x > width:
		n -= 2
	return n


func _paper(d: Array, a: float) -> void:
	var o := -PAPER * 0.5
	var w := PAPER.x
	var h := PAPER.y
	draw_rect(Rect2(o, PAPER), Color(0.9, 0.87, 0.79, a))
	for i in 14:      # 紙張的舊漬與摺痕
		var p := o + Vector2(fposmod(sin(i * 91.7 + _seed) * 4375.8, 1.0) * w, fposmod(sin(i * 47.3 + _seed) * 9137.1, 1.0) * h)
		draw_circle(p.clamp(o + Vector2.ONE * 26, -o - Vector2.ONE * 26), 8.0 + i, Color(0.6, 0.5, 0.33, 0.045 * a))
	draw_line(o + Vector2(0, h * 0.5), o + Vector2(w, h * 0.5), Color(0.4, 0.35, 0.27, 0.16 * a), 2.0)
	var ink := Color(INK, a)
	# 報頭
	draw_rect(Rect2(o + Vector2(20, 17), Vector2(82, 40)), Color(RED, a))
	draw_string(_font, o + Vector2(20, 47), "號外", HORIZONTAL_ALIGNMENT_CENTER, 82, 29, Color(0.96, 0.93, 0.86, a))
	draw_string(_font, o + Vector2(0, 51), "世界日報", HORIZONTAL_ALIGNMENT_CENTER, w, 38, ink)
	draw_line(o + Vector2(20, 66), o + Vector2(w - 20, 66), ink, 3.0)
	draw_line(o + Vector2(20, 71), o + Vector2(w - 20, 71), ink, 1.0)
	# 標題
	var n := _fit(d[0], w - 44, 52)
	draw_string(_font, o + Vector2(0, 124), d[0], HORIZONTAL_ALIGNMENT_CENTER, w, n, Color(RED if d[2] in ["war", "alert"] else INK, a))
	draw_string(_font, o + Vector2(0, 156), d[1], HORIZONTAL_ALIGNMENT_CENTER, w, _fit(d[1], w - 60, 22), ink)
	draw_line(o + Vector2(20, 169), o + Vector2(w - 20, 169), ink, 1.0)
	# 插圖與內文
	var pic := Rect2(o + Vector2(24, 182), Vector2(292, 168))
	draw_rect(pic, Color(0.72, 0.68, 0.6, a))
	_picture(pic, d[2], a)
	draw_rect(pic, ink, false, 2.0)
	for col in 2:
		for row in 14:
			var len := 1.0 if row % 5 != 4 else 0.35 + 0.3 * fposmod(sin(row * 7.7 + col + _seed) * 99.1, 1.0)
			draw_rect(Rect2(o + Vector2(332 + col * 106, 184 + row * 12), Vector2(94 * len, 5)), Color(INK, 0.5 * a))


func _blob(pts: Array, at: Vector2, k: float, c: Color) -> void:
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		out.append(at + p * k)
	draw_colored_polygon(out, c)


## 一格剪影插圖
func _picture(r: Rect2, kind: String, a: float) -> void:
	var dark := Color(0.17, 0.155, 0.14, a)
	var mid := Color(0.45, 0.41, 0.36, a)
	var pale := Color(0.86, 0.82, 0.73, a)
	var c := r.get_center()
	var base := r.end.y - 34.0
	match kind:
		"war":      # 燃燒的城市
			for i in 5:
				_blob([Vector2(-16, 0), Vector2(-9, -34), Vector2(-20, -66), Vector2(8, -96), Vector2(24, -58), Vector2(13, -30), Vector2(16, 0)], Vector2(r.position.x + 40 + i * 55, base), 0.55 + 0.2 * (i % 3), mid)
			for i in 12:
				var t := 22.0 + 46.0 * fposmod(sin(i * 12.9) * 437.5, 1.0)
				draw_rect(Rect2(r.position.x + 4 + i * 24, base - t, 20, t + 32), dark)
				if i % 3 == 0:
					draw_rect(Rect2(r.position.x + 9 + i * 24, base - t + 9, 4, 5), pale)
		"dip":      # 握手，背後兩面旗
			for s: float in [-1.0, 1.0]:
				var pole := c + Vector2(s * 104, 0)
				draw_line(pole + Vector2(0, -66), pole + Vector2(0, 80), dark, 4.0)
				_blob([Vector2(0, -64), Vector2(-s * 60, -54), Vector2(-s * 52, -34), Vector2(-s * 62, -14), Vector2(0, -22)], pole, 1.0, mid)
				_blob([Vector2(s * 146, 26), Vector2(s * 58, 14), Vector2(s * 22, 8), Vector2(-s * 12, 14), Vector2(-s * 20, 26), Vector2(s * 4, 42), Vector2(s * 58, 48), Vector2(s * 146, 66)], c, 1.0, dark if s < 0.0 else Color(0.28, 0.255, 0.23, a))
			for i in 4:
				draw_line(c + Vector2(-16 + i * 10, 14), c + Vector2(-20 + i * 10, 34), pale, 2.0, true)
		"front":    # 戰車與砲火
			_blob([Vector2(-146, 10), Vector2(-90, -14), Vector2(-20, 2), Vector2(60, -22), Vector2(146, 0), Vector2(146, 84), Vector2(-146, 84)], c, 1.0, mid)
			for i in 3:
				var at := Vector2(r.position.x + 62 + i * 88, base + 6 + (i % 2) * 12)
				_blob([Vector2(-34, 4), Vector2(-28, 16), Vector2(28, 16), Vector2(34, 4), Vector2(24, -4), Vector2(-26, -4)], at, 1.0, dark)
				_blob([Vector2(-14, -4), Vector2(-8, -18), Vector2(12, -18), Vector2(17, -4)], at, 1.0, dark)
				draw_line(at + Vector2(12, -13), at + Vector2(46, -19), dark, 4.0, true)
			_star(Vector2(r.end.x - 26, r.position.y + 48), 22.0, pale)
		"ace":      # 俯衝的戰機與長煙
			_blob([Vector2(-150, -40), Vector2(20, -4), Vector2(24, 4), Vector2(-150, -14)], c, 1.0, Color(mid, 0.7 * a))
			var turn := PackedVector2Array()
			for p: Vector2 in [Vector2(66, 0), Vector2(20, -9), Vector2(-14, -52), Vector2(-28, -52), Vector2(-16, -9), Vector2(-42, -24), Vector2(-52, -24), Vector2(-44, 0), Vector2(-52, 24), Vector2(-42, 24), Vector2(-16, 9), Vector2(-28, 52), Vector2(-14, 52), Vector2(20, 9)]:
				turn.append(c + Vector2(40, 12) + p.rotated(0.32) * 1.15)
			draw_colored_polygon(turn, dark)
		_:          # 警報：探照燈與機群
			for i in 3:
				var foot := Vector2(r.position.x + 50 + i * 96, r.end.y - 2)
				_blob([Vector2(-3, 0), Vector2(-46 + i * 34, -162), Vector2(-8 + i * 34, -162), Vector2(3, 0)], foot, 1.0, Color(pale, 0.55 * a))
			for i in 6:
				var at := r.position + Vector2(56 + (i % 3) * 84 + (i / 3) * 38, 38 + (i / 3) * 40)
				_blob([Vector2(16, 0), Vector2(-4, -3), Vector2(-12, -15), Vector2(-10, 0), Vector2(-12, 15), Vector2(-4, 3)], at, 1.0, dark)
			_blob([Vector2(-146, 58), Vector2(-60, 50), Vector2(40, 60), Vector2(146, 48), Vector2(146, 84), Vector2(-146, 84)], c, 1.0, dark)


func _star(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 16:
		pts.append(c + Vector2.from_angle(TAU * i / 16.0) * (r if i % 2 == 0 else r * 0.45))
	draw_colored_polygon(pts, col)
