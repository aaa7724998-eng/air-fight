class_name PilotHud
extends RefCounted
## 座艙視角的抬頭顯示器。俯仰梯和機砲瞄準點對準真實方向，會隨機身滾轉、隨轉頭離開畫面；
## 速度、高度、航向固定在視野裡（頭盔顯示），轉頭看敵機時也讀得到。

const GREEN := Color(0.5, 1.0, 0.6, 0.92)
const LADDER_R := 235.0         ## 俯仰梯只畫在機頭附近這個半徑內

var h: Hud
var cam: Camera3D


func _init(hud: Hud) -> void:
	h = hud


func draw() -> void:
	cam = h.view.cam
	var f := h.view.rig.subject
	var body := h.view.plane_basis(f, h.alpha)
	var mid := Vector2(h.size.x * 0.5, h.size.y * 0.46)
	_ladder(f, -body.z)
	_tapes(f, mid)
	_heading(-body.z, mid)
	_gun(f)
	_warnings(f, mid)


func _seen(dir: Vector3) -> bool:
	return -cam.global_basis.z.dot(dir) > 0.25


func _at(dir: Vector3) -> Vector2:
	return cam.unproject_position(cam.global_position + dir * 1000.0)


func _line(a: Vector2, b: Vector2, c := GREEN, w := 2.0) -> void:
	h.draw_line(a, b, Color(0, 0.05, 0.02, 0.6 * c.a), w + 2.5)
	h.draw_line(a, b, c, w)


## 俯仰梯、地平線、機頭標記
func _ladder(f: Fighter, nose: Vector3) -> void:
	if not _seen(nose):
		return
	var o := _at(nose)
	# 機頭標記
	for s: float in [-1.0, 1.0]:
		_line(o + Vector2(s * 30, 0), o + Vector2(s * 12, 0))
		_line(o + Vector2(s * 12, 0), o + Vector2(s * 6, 8))
		_line(o + Vector2(s * 6, 8), o)
	# 飛行方向標記：機頭和它的距離就是攻角
	if f.inert and _seen(f.track):
		var q := _at(f.track)
		h.draw_arc(q, 9, 0, TAU, 20, Color(0, 0.05, 0.02, 0.6), 4.5)
		h.draw_arc(q, 9, 0, TAU, 20, GREEN, 2.0)
		_line(q + Vector2(-20, 0), q + Vector2(-9, 0))
		_line(q + Vector2(9, 0), q + Vector2(20, 0))
		_line(q + Vector2(0, -16), q + Vector2(0, -9))
	var flat := Vector3(nose.x, 0, nose.z)
	if flat.length() < 0.12:
		return
	flat = flat.normalized()
	var side := flat.cross(Vector3.UP)
	var pitch := rad_to_deg(asin(clampf(nose.y, -1.0, 1.0)))
	for i in range(-8, 9):
		var deg := i * 10
		if absf(deg - pitch) > 28.0:
			continue
		var up := flat * cos(deg_to_rad(deg)) + Vector3.UP * sin(deg_to_rad(deg))
		if not _seen(up):
			continue
		var c := _at(up)
		var x := (_at((up + side * 0.05).normalized()) - c).normalized()      # 沿地平線方向
		var down := (_at((up + Vector3.DOWN * 0.05).normalized()) - c).normalized()
		var fade := clampf((LADDER_R - c.distance_to(o)) / 60.0, 0.0, 1.0)
		if fade <= 0.0:
			continue
		var col := Color(GREEN, GREEN.a * fade)
		for s: float in [-1.0, 1.0]:
			var from := c + x * s * 46.0
			var to := c + x * s * (190.0 if deg == 0 else 104.0)
			if deg < 0:                    # 俯角用虛線
				for k in 3:
					_line(from.lerp(to, k / 3.0), from.lerp(to, k / 3.0 + 0.2), col)
			else:
				_line(from, to, col)
			if deg != 0:
				_line(to, to + down * (10.0 if deg > 0 else -10.0), col)
				h._text(to + x * s * 16.0 + Vector2(-20, 6), str(absi(deg)), 17, col, HORIZONTAL_ALIGNMENT_CENTER, 40)


## 左：速度帶；右：高度帶
func _tapes(f: Fighter, mid: Vector2) -> void:
	_tape(mid + Vector2(-300, 0), -1.0, f.speed * 3.6, 100.0, 0.34, f.speed < BattleSim.LOW_ENERGY)
	_tape(mid + Vector2(300, 0), 1.0, f.pos.y, 200.0, 0.17, false)
	var g := 1.0 + f.turn_accel.length() / maxf(f.speed, 1.0) / BattleSim.TURN_RATE * 8.0
	h._text(mid + Vector2(-388, 150), "G %.1f" % g, 21, Hud.WARN if g > 7.0 else GREEN)
	if f.inert:
		var aoa := rad_to_deg(f.aoa())
		h._text(mid + Vector2(-388, 202), "AOA %d" % aoa, 21, Hud.WARN if aoa > 20.0 else GREEN)
	h._text(mid + Vector2(-388, 176), "M %.2f" % (f.speed / 340.0), 21, GREEN)
	h._text(mid + Vector2(308, 150), "MSL %d" % f.missiles, 21, GREEN if f.missiles > 0 else Hud.WARN)
	h._text(mid + Vector2(308, 176), "FLR %d" % f.flares, 21, GREEN if f.flares > 0 else Hud.WARN)
	if f.agm > 0:
		h._text(mid + Vector2(308, 202), "AGM %d" % f.agm, 21, GREEN)


func _tape(at: Vector2, s: float, value: float, step: float, px: float, low: bool) -> void:
	const HALF := 112.0
	_line(at + Vector2(0, -HALF), at + Vector2(0, HALF), Color(GREEN, 0.7))
	var first := ceili((value - HALF / px) / step * 2.0)
	for i in range(first, floori((value + HALF / px) / step * 2.0) + 1):
		var y := (value - i * step * 0.5) * px
		var major := i % 2 == 0
		_line(at + Vector2(0, y), at + Vector2(s * (14 if major else 7), y), Color(GREEN, 0.8))
		if major and i >= 0 and absf(y) > 24.0:
			h._text(at + Vector2(s * 48.0 - 30.0, y + 6), str(int(i * step * 0.5)), 16, Color(GREEN, 0.75), HORIZONTAL_ALIGNMENT_CENTER, 60)
	var c := Hud.FOE if low else GREEN
	var r := Rect2(at + Vector2(6 if s > 0 else -92, -17), Vector2(86, 34))
	h.draw_rect(r, Color(0, 0.08, 0.04, 0.6))
	h.draw_rect(r, c, false, 2.0)
	h._text(r.position + Vector2(0, 25), str(int(value)), 24, c, HORIZONTAL_ALIGNMENT_CENTER, 86)


func _heading(nose: Vector3, mid: Vector2) -> void:
	var o := mid + Vector2(0, -196)
	var yaw := fposmod(rad_to_deg(atan2(nose.x, -nose.z)), 360.0)
	for i in range(ceili((yaw - 28.0) / 5.0), floori((yaw + 28.0) / 5.0) + 1):
		var x := (i * 5.0 - yaw) * 6.0
		var major := i % 2 == 0
		_line(o + Vector2(x, 0), o + Vector2(x, 10 if major else 6), Color(GREEN, 0.8))
		if major:
			var d := posmod(i * 5, 360)
			var n: String = {0: "N", 90: "E", 180: "S", 270: "W"}.get(d, "%02d" % (d / 10))
			h._text(o + Vector2(x - 20, -5), n, 17, GREEN, HORIZONTAL_ALIGNMENT_CENTER, 40)
	h.draw_colored_polygon([o + Vector2(0, 13), o + Vector2(-7, 24), o + Vector2(7, 24)], GREEN)


## 機砲瞄準點：把機頭移到圈裡就打得到；距離用圓弧表示
func _gun(f: Fighter) -> void:
	var t := f.target
	if t == null or not t.flying() or f.state == Fighter.State.STRIKE:
		return
	var d := t.pos.distance_to(f.pos)
	var to := (h.view.pose(t, h.alpha) - cam.global_position).normalized()
	if d < BattleSim.GUN_RANGE * 1.3:
		var aim := h.sim.gun_aim(f, t).normalized()
		if _seen(aim):
			var p := _at(aim)
			var c := Hud.WARN if f.firing else GREEN
			h.draw_arc(p, 26, 0, TAU, 32, Color(c, 0.45), 2.0)
			h.draw_arc(p, 26, -PI * 0.5, -PI * 0.5 + TAU * clampf(d / BattleSim.GUN_RANGE, 0.0, 1.0), 32, c, 4.0)
			h.draw_circle(p, 3.0, c)
			if _seen(to):
				_line(p, _at(to), Color(c, 0.35), 1.5)
	if _seen(to) and f.lock > 1.7 and f.missiles > 0:
		h._text(_at(to) + Vector2(-60, 62), "LOCK", 22, Hud.WARN, HORIZONTAL_ALIGNMENT_CENTER, 120)


## 威脅方向箭頭與飛彈警告
func _warnings(f: Fighter, mid: Vector2) -> void:
	if f.threat:
		_pointer(mid, h.view.pose(f.threat, h.alpha), Hud.FOE, "%.1f" % (f.threat.pos.distance_to(f.pos) / 1000.0))
	var m := h.sim.incoming(f)
	if m == null:
		return
	var left := m.pos.distance_to(f.pos) / maxf(m.speed - f.vel().dot(m.dir), 100.0)
	_pointer(mid, h.view.missile_pos(m, h.alpha), Hud.WARN, "")
	if fmod(h._t, 0.3) < 0.2:
		h._text(mid + Vector2(-150, 118), "MISSILE　%.1f" % left, 32, Hud.FOE, HORIZONTAL_ALIGNMENT_CENTER, 300)


## 指向畫面外的東西；在視野中央附近就不畫
func _pointer(mid: Vector2, pos: Vector3, c: Color, note: String) -> void:
	var v := cam.global_basis.inverse() * (pos - cam.global_position)
	var flat := Vector2(v.x, -v.y)
	if v.z < 0.0 and flat.length() < -v.z * 0.45:
		return
	var dir := flat.normalized() if flat.length() > 0.01 else Vector2.DOWN
	var p := mid + dir * 178.0
	var n := dir.orthogonal()
	h.draw_colored_polygon([p + dir * 20.0, p + n * 13.0, p + dir * 5.0, p - n * 13.0], c)
	if note != "":
		h._text(p - dir * 24.0 + Vector2(-30, 7), note, 19, c, HORIZONTAL_ALIGNMENT_CENTER, 60)
