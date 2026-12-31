class_name Hud
extends Control
## 戰鬥介面：全部自繪，觸控區用矩形判定。

signal order_given(order: int, target: Fighter)
signal follow_requested(f: Fighter)
signal pause_requested

const ALLY := Color("7fd4ff")
const FOE := Color("ff6b5a")
const WARN := Color("ffc44d")
const PANEL := Color(0.02, 0.06, 0.1, 0.62)
const NAMES := ["集火", "掩護", "脫離"]
const HINTS := ["選一架敵機，全隊優先攻擊", "選一位隊友，最近的兩人會去救", "選一位隊友，讓他活著離開戰場"]

var sim: BattleSim
var view: BattleView
var pending := -1              ## 正在選目標的指令，-1 = 無
var alpha := 0.0               ## 模擬內插
var toast := ""
var _toast_t := 0.0
var _font: Font
var _log: Array[Dictionary] = []
var _line_t := 0.0
var _t := 0.0
var _cards := {}               ## Fighter -> Rect2
var _btns: Array[Rect2] = []
var _pause := Rect2()
var _auto := Rect2()


func setup(battle: BattleSim, v: BattleView) -> void:
	sim = battle
	view = v
	_font = ThemeDB.get_project_theme().default_font if ThemeDB.get_project_theme() and ThemeDB.get_project_theme().default_font else load("res://assets/fonts/NotoSansTC-subset.ttf")
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP


func say(who: String, persona: String, text: String, duration: float) -> void:
	_log.append({"who": who, "persona": persona, "text": text})
	if _log.size() > 3:
		_log.pop_front()
	_line_t = duration + 1.5


func show_toast(text: String) -> void:
	toast = text
	_toast_t = 1.8


func tick(real: float, a: float) -> void:
	alpha = a
	_t += real
	_toast_t -= real
	_line_t -= real
	if pending >= 0 and sim.cp < 1.0:
		pending = -1
	_layout()
	queue_redraw()


## 避開瀏海與圓角
static func safe_margins(c: Control) -> Vector2:
	var win := Vector2(DisplayServer.window_get_size())
	var left := 0.0
	var right := 0.0
	if OS.has_feature("mobile") and win.x > 0:
		var safe := DisplayServer.get_display_safe_area()
		left = maxf(0.0, safe.position.x)
		right = maxf(0.0, win.x - safe.end.x)
	var k := c.size.x / maxf(win.x, 1.0)
	return Vector2(maxf(28.0, left * k + 10.0), maxf(28.0, right * k + 10.0))


func _layout() -> void:
	var m := safe_margins(self)
	_cards.clear()
	for f in sim.fighters:
		if f.team == 0:
			_cards[f] = Rect2(m.x, 96 + f.id * 104, 262, 94)
		else:
			_cards[f] = Rect2(size.x - m.y - 218, 96 + (f.id - 4) * 82, 218, 74)
	_btns.clear()
	for i in 3:
		_btns.append(Rect2(size.x - m.y - (3 - i) * 138 + 10, size.y - 128, 128, 108))
	_pause = Rect2(size.x - m.y - 72, 16, 72, 64)
	_auto = Rect2(m.x, size.y - 92, 170, 64)


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_tap(ev.position)


func _tap(p: Vector2) -> void:
	if _pause.has_point(p):
		pause_requested.emit()
		return
	for i in 3:
		if _btns[i].has_point(p):
			if pending == i:
				pending = -1
			elif sim.cp < 1.0:
				show_toast("指揮點不足")
			else:
				pending = i
			return
	if _auto.has_point(p) and view.follow:
		follow_requested.emit(null)
		return
	var hit: Fighter
	for f: Fighter in _cards:
		if _cards[f].has_point(p):
			hit = f
	if hit == null:   # 也可以直接點畫面上的飛機
		var best := 80.0
		for f in sim.fighters:
			if f.flying() and not view.cam.is_position_behind(f.pos):
				var d := view.cam.unproject_position(view.pose(f, alpha)).distance_to(p)
				if d < best and (pending < 0 or _valid(f)):
					best = d
					hit = f
	if pending >= 0:
		if hit and _valid(hit):
			var o := pending
			pending = -1
			order_given.emit(o, hit)
		elif hit:
			show_toast("這個指令不能用在%s" % hit.callsign)
		else:
			pending = -1
	elif hit and hit.team == 0 and hit.flying():
		follow_requested.emit(null if view.follow == hit else hit)


func _valid(f: Fighter) -> bool:
	return pending >= 0 and sim.can_order(pending, f)


# ---------------------------------------------------------------- 繪製

func _text(p: Vector2, s: String, sz: int, c: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	draw_string_outline(_font, p, s, align, w, sz, 5, Color(0, 0, 0, 0.55 * c.a))
	draw_string(_font, p, s, align, w, sz, c)


func _box(r: Rect2, fill: Color, edge: Color, w := 2.0) -> void:
	draw_rect(r, fill)
	draw_rect(r, edge, false, w)


func _draw() -> void:
	if sim == null or _btns.is_empty():
		return
	_draw_markers()
	if pending >= 0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.08, 0.14, 0.32))
	for f: Fighter in _cards:
		if f.team == 0:
			_ally_card(f, _cards[f])
		else:
			_foe_card(f, _cards[f])
	_draw_top()
	_draw_buttons()
	_draw_radio()


func _draw_markers() -> void:
	var screen := Rect2(Vector2.ZERO, size).grow(-30)
	for f in sim.fighters:
		if not f.flying():
			continue
		var c := FOE if f.team == 1 else ALLY
		if f == sim.focus:
			c = WARN
		var pos := view.pose(f, alpha)
		var behind := view.cam.is_position_behind(pos)
		var p := view.cam.unproject_position(pos)
		var dist := view.cam.global_position.distance_to(pos)
		if behind or not screen.has_point(p):
			if f.team == 0 and f != sim.ward:
				continue
			# 畫面外的敵機用箭頭指示
			var local := view.cam.global_transform.affine_inverse() * pos
			var dir := Vector2(local.x, -local.y).normalized()
			var half := Vector2(size.x * 0.27, size.y * 0.3)
			var tip := Vector2(size.x * 0.5, size.y * 0.42) + dir * half
			var n := dir.orthogonal()
			draw_colored_polygon([tip + dir * 14, tip - dir * 8 + n * 10, tip - dir * 8 - n * 10], Color(c, 0.75))
			continue
		if f == view.subject and f.team == 0:
			continue
		var s := clampf(9000.0 / dist, 13.0, 44.0)
		if f.team == 1:
			draw_rect(Rect2(p - Vector2.ONE * s, Vector2.ONE * s * 2), c, false, 2.0)
			if view.subject and view.subject.target == f and view.subject.lock > 0.3:
				var k := clampf(view.subject.lock / 1.8, 0.0, 1.0)
				draw_arc(p, s + 24.0 * (1.0 - k) + 6.0, _t * 3.0, _t * 3.0 + TAU * k, 24, WARN, 3.0)
		else:
			draw_polyline([p + Vector2(-s * 0.6, -s), p + Vector2(0, -s * 0.5), p + Vector2(s * 0.6, -s)], c, 2.0)
		if _valid(f):
			draw_arc(p, s + 16 + sin(_t * 8.0) * 4.0, 0, TAU, 32, Color.WHITE, 3.0)
		_text(p + Vector2(-90, -s - 10), f.callsign.right(1) if f.team == 1 else f.callsign, 22, Color(c, 0.95), HORIZONTAL_ALIGNMENT_CENTER, 180)
	for m in sim.missiles:
		if m.target and m.target.team == 0 and not view.cam.is_position_behind(m.pos):
			var p := view.cam.unproject_position(m.prev_pos.lerp(m.pos, alpha))
			draw_colored_polygon([p + Vector2(0, -9), p + Vector2(9, 0), p + Vector2(0, 9), p + Vector2(-9, 0)], FOE)


func _status(f: Fighter) -> Array:
	match f.fate:
		Fighter.Fate.KIA: return ["陣亡", Color(0.6, 0.6, 0.62)]
		Fighter.Fate.EJECTED: return ["已跳傘", Color(0.75, 0.75, 0.78)]
		Fighter.Fate.WITHDRAWN: return ["已脫離", Color(0.6, 0.85, 0.7)]
	if f.state == Fighter.State.RETREAT:
		return ["脫離中", Color(0.6, 0.95, 0.7)]
	if f.state == Fighter.State.EVADE:
		return ["飛彈來襲！", FOE]
	if f.state == Fighter.State.PANIC:
		return ["恐慌", WARN]
	if f.threat:
		return ["被%s咬住" % f.threat.callsign, FOE]
	if f.ward:
		return ["掩護%s" % f.ward.callsign, ALLY]
	if f.target:
		return ["追擊%s" % f.target.callsign, Color(0.85, 0.92, 1.0)]
	return ["巡航", Color.WHITE]


func _edge(f: Fighter) -> Color:
	if _valid(f):
		return Color.WHITE.lerp(WARN, 0.5 + 0.5 * sin(_t * 8.0))
	return Color(1, 1, 1, 0.14)


func _hp_bar(r: Rect2, f: Fighter) -> void:
	var k := f.hp / f.max_hp
	draw_rect(r, Color(1, 1, 1, 0.14))
	var c := Color("66e08a") if k > 0.6 else (WARN if k > 0.35 else FOE)
	draw_rect(Rect2(r.position, Vector2(r.size.x * k, r.size.y)), c)


func _ally_card(f: Fighter, r: Rect2) -> void:
	var alive := f.flying()
	var fill := PANEL
	if alive and f.in_danger():
		fill = PANEL.lerp(Color(0.6, 0.08, 0.05, 0.7), 0.5 + 0.5 * sin(_t * 9.0))
	var dim := 1.0 if alive and (pending < 0 or _valid(f)) else 0.45
	_box(r, fill, _edge(f), 4.0 if _valid(f) else 2.0)
	var accent: Color = BattleView.ACCENTS[f.id]
	draw_rect(Rect2(r.position, Vector2(7, r.size.y)), Color(accent, dim))
	_text(r.position + Vector2(20, 32), f.callsign, 27, Color(1, 1, 1, dim))
	_text(r.position + Vector2(82, 30), f.tag, 19, Color(accent, dim))
	if f.kills > 0:
		_text(r.position + Vector2(150, 30), "擊落 %d" % f.kills, 20, Color(WARN, dim), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 162)
	var st := _status(f)
	_text(r.position + Vector2(20, 60), st[0], 21, Color(st[1], maxf(dim, 0.7)))
	if alive:
		_hp_bar(Rect2(r.position + Vector2(20, 74), Vector2(r.size.x - 100, 9)), f)
		for i in 4:
			draw_rect(Rect2(r.position + Vector2(r.size.x - 66 + i * 14, 68), Vector2(7, 16)), Color(1, 1, 1, 0.85 if i < f.missiles else 0.15))
	if view.follow == f:
		draw_colored_polygon([r.position + Vector2(r.size.x + 6, 36), r.position + Vector2(r.size.x + 20, 47), r.position + Vector2(r.size.x + 6, 58)], Color.WHITE)


func _foe_card(f: Fighter, r: Rect2) -> void:
	var alive := f.flying()
	var dim := 1.0 if alive and (pending < 0 or _valid(f)) else 0.4
	_box(r, PANEL, WARN if f == sim.focus else _edge(f), 4.0 if _valid(f) or f == sim.focus else 2.0)
	_text(r.position + Vector2(14, 30), f.callsign, 23, Color(FOE, dim))
	if not alive:
		_text(r.position + Vector2(90, 30), "擊落", 20, Color(1, 1, 1, 0.5), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 104)
		return
	if f == sim.focus:
		_text(r.position + Vector2(90, 30), "集火 %d" % ceili(sim.focus_t), 20, WARN, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 104)
	elif f.target:
		_text(r.position + Vector2(90, 30), "→%s" % f.target.callsign, 20, Color(1, 1, 1, 0.75 * dim), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 104)
	_hp_bar(Rect2(r.position + Vector2(14, 48), Vector2(r.size.x - 28, 9)), f)


func _draw_top() -> void:
	var left := maxi(0, ceili(BattleSim.TIME_LIMIT - sim.time))
	_text(Vector2(size.x * 0.5 - 100, 44), "%d:%02d" % [left / 60, left % 60], 32, WARN if left < 30 else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 200)
	if pending >= 0:
		_text(Vector2(size.x * 0.5 - 300, 90), HINTS[pending], 26, WARN, HORIZONTAL_ALIGNMENT_CENTER, 600)
	elif _toast_t > 0.0:
		_text(Vector2(size.x * 0.5 - 300, 90), toast, 26, Color(WARN, minf(1.0, _toast_t * 2.0)), HORIZONTAL_ALIGNMENT_CENTER, 600)
	_box(_pause, PANEL, Color(1, 1, 1, 0.2))
	for i in 2:
		draw_rect(Rect2(_pause.position + Vector2(25 + i * 14, 19), Vector2(8, 26)), Color.WHITE)
	if view.follow:
		_box(_auto, PANEL, Color(1, 1, 1, 0.3))
		_text(_auto.position + Vector2(0, 41), "自動運鏡", 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, _auto.size.x)


func _draw_buttons() -> void:
	var ready := sim.cp >= 1.0
	for i in 3:
		var r := _btns[i]
		var on := pending == i
		var fill := Color(0.95, 0.7, 0.2, 0.9) if on else (Color(0.05, 0.2, 0.32, 0.85) if ready else PANEL)
		_box(r, fill, Color(1, 1, 1, 0.55 if ready else 0.15), 3.0)
		_text(r.position + Vector2(0, 65), "取消" if on else NAMES[i], 34, Color(1, 1, 1, 1.0 if ready else 0.4), HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	# 指揮點
	var o := Vector2(_btns[0].position.x, _btns[0].position.y - 26)
	_text(o + Vector2(0, 11), "指揮點", 21, Color(1, 1, 1, 0.85))
	for i in 3:
		var b := Rect2(o + Vector2(80 + i * 106, -5), Vector2(98, 14))
		draw_rect(b, Color(1, 1, 1, 0.15))
		draw_rect(Rect2(b.position, Vector2(b.size.x * clampf(sim.cp - i, 0, 1), b.size.y)), WARN if sim.cp >= i + 1 else Color(WARN, 0.45))


static func persona_color(p: String) -> Color:
	match p:
		"vet": return BattleView.ACCENTS[0]
		"rookie": return BattleView.ACCENTS[1]
		"ace": return Color("ff8a7a")
		"care": return BattleView.ACCENTS[3]
	return Color.WHITE


func _draw_radio() -> void:
	if _log.is_empty() or _line_t <= -2.0:
		return
	var m := safe_margins(self)
	var x := m.x + 280.0
	var w := _btns[0].position.x - x - 24.0
	var y := size.y - 34.0
	var fade := clampf((_line_t + 2.0) / 1.0, 0.0, 1.0)
	for i in range(_log.size() - 1, -1, -1):
		var l := _log[i]
		var now := i == _log.size() - 1
		var sz := 29 if now else 21
		var a := fade * (1.0 if now else 0.72)
		var tw := _font.get_string_size("%s　%s" % [l.who, l.text], HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
		if tw > w:
			sz = int(sz * w / tw)
		var full := _font.get_string_size("%s　%s" % [l.who, l.text], HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
		var name_w := _font.get_string_size(l.who + "　", HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
		var px := x + (w - full) * 0.5
		if now:
			draw_rect(Rect2(px - 16, y - 34, full + 32, 48), Color(0, 0.03, 0.06, 0.55 * fade))
		_text(Vector2(px, y), l.who, sz, Color(persona_color(l.persona), a))
		_text(Vector2(px + name_w, y), l.text, sz, Color(1, 1, 1, a))
		y -= 50 if now else 32
