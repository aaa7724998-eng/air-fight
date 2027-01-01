class_name BriefScreen
extends Control
## 陣前簡報：戰術地圖一段一段亮出來，高塔講解，隊友插話。點一下快轉，講完點一下起飛。
## 地圖畫的是「情報」：情報錯了，這裡也會跟著錯。

signal finished

const PACE := 26.0              ## 每秒幾個字
const INK := Color(0.015, 0.04, 0.06, 0.96)
const LINE := Color(0.45, 0.9, 0.8)

var mission: Mission
var roles: Array
var _font: Font = load("res://assets/fonts/NotoSansTC-subset.ttf")
var _steps: Array[Dictionary] = []      ## {"who", "text", "show"}
var _at := 0
var _chars := 0.0
var _t := 0.0
var _hold := 0.0
var _map := Rect2()
var _units: Array = []
var _shown := {}
var sfx: Sfx
var op: Operation               ## 副駕戰役的一連串命令；有的話簡報就照它講
var _stop := -1                 ## 正在講第幾項


func _init(m: Mission, r: Array) -> void:
	mission = m
	roles = r


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	_units = Theater.layout(mission)
	if op:
		_write_op()
	else:
		_write()
	_begin()


func _write() -> void:
	var m := mission
	var r := RandomNumberGenerator.new()
	r.seed = hash([m.base_name, m.stage, m.cap, m.kind])
	var say := func(who: String, text: String, show := "") -> void:
		_steps.append({"who": who, "text": text, "show": show})
	var crew := []
	for i in roles.size():
		if roles[i] != Squad.Order.NONE:
			for p: Dictionary in BattleSim.ROSTER[i]:
				if not p.get("quiet", false):
					crew.append(p.nick)
	var pal := func() -> String: return "隊員" if crew.is_empty() else crew[r.randi() % crew.size()]
	say.call("高塔", "各位，看這裡。%s，%s。%s%s。" % [m.base_name, m.title(), Campaign.WEATHER_NAMES[m.weather], "，夜間出擊" if m.night else ""], "land")
	if m.kind == Theater.Kind.EVAC:
		say.call("高塔", "我們決定讓出這裡。車隊載著部隊和居民往南走，你們的任務是讓他們活著離開。", "goal")
	elif m.defend:
		say.call("高塔", "%s的部隊正朝這裡過來。%s。" % [m.foe, m.help()], "goal")
	else:
		say.call("高塔", m.help() + "。", "goal")
	if m.defend:
		say.call("高塔", "空中估計有 %d 隊敵機%s。" % [m.seen("cap"), "，後面還有 %d 波，別把力氣一次用完" % m.seen("reserve") if m.seen("reserve") > 0 else ""], "air")
	else:
		say.call("高塔", "巡邏機估計 %d 隊%s。防空飛彈 %d 座，防空砲 %d 座，紅圈就是他們的射程。" % [m.seen("cap"), "，後備 %d 隊" % m.seen("reserve") if m.seen("reserve") > 0 else "", m.seen("sam"), m.seen("aaa")], "air")
	var first := Theater.assets(m)
	if not first.is_empty():
		say.call("高塔", "先別急著打主要目標。偵察機拍到%s。" % "、".join(first.map(func(k: String) -> String: return Ground.TYPES[k][0])), "assets")
		for k: String in first.slice(0, 2):
			say.call("高塔", "%s：%s。" % [Ground.TYPES[k][0], Ground.ASSETS[k][0]], "assets")
		if "ABM" in first or "CRUISER" in first:
			say.call(pal.call(), "也就是說，不先拆掉它，我們的飛彈都是煙火。", "")
	if m.shadow_text() != "":
		say.call("高塔", "還有壞消息。偵察機拍到了 %s。" % m.shadow_text(), "")
		say.call(pal.call(), ["……我就知道今天不該換幸運襪子。", "數字小的那些？太好了，真是太好了。", "他們也該累了吧？不會嗎？"][r.randi() % 3], "")
	if m.boss >= 0:
		say.call("高塔", "敵方王牌「%s」也在。%s，小心應付。" % [Campaign.BOSSES[m.boss].nick, Campaign.BOSSES[m.boss].desc], "")
	var sky := {"fog": "霧很濃，鎖定距離只剩一半，敵人也一樣看不清楚你們。", "storm": "雷雨正在上空，雷達會變鈍。雲多，必要時躲進去。", "rain": "下雨，視線差一點，注意高度。", "snow": "風雪不小，防空的眼睛也會被遮住。", "cloud": "雲層很厚，被飛彈咬住就往雲裡鑽。"}
	if sky.has(m.weather):
		say.call("高塔", sky[m.weather], "sky")
	for w: Dictionary in m.waves:
		if w.team == 0:
			say.call("高塔", "%s的友軍會在途中趕到。" % w.from, "")
			break
	if m.waves.any(func(w: Dictionary) -> bool: return w.team == 1):
		say.call("高塔", "%s方向的敵軍可能會派增援，動作要快。" % m.waves.filter(func(w: Dictionary) -> bool: return w.team == 1)[0].from, "")
	if m.fleet > 0 and not m.defend:
		say.call("艦隊", "艦隊已就射擊位置，會在你們進場前先轟一輪。", "")
	say.call("高塔", "從南邊進場。%s" % ("情報可信度 %d%%，現場若有出入，自行判斷。" % roundi(m.trust() * 100.0)), "route")
	say.call(pal.call(), ["問題只有一個：幾點可以吃飯？", "收到，去去就回。", "地圖上看起來很簡單。地圖上永遠都很簡單。", "大家活著回來再聊。", "我把遺書改成購物清單了。"][r.randi() % 5], "")
	if roles.size() > BattleSim.ACE_SQUAD and roles[BattleSim.ACE_SQUAD] != Squad.Order.NONE:
		say.call("高塔", "燕子，準備好了嗎？", "")
		say.call("燕子", "是。", "")
	say.call("高塔", "出發。", "")


## 逐項說明命令，地圖上同時畫出編號路線
func _write_op() -> void:
	var m := mission
	var say := func(who: String, text: String, show := "") -> void:
		_steps.append({"who": who, "text": text, "show": show})
	say.call("高塔", "目標%s，%s%s。這趟共有 %d 項命令，照順序來。" % [m.base_name, Campaign.WEATHER_NAMES[m.weather], "，夜間" if m.night else "", op.total()], "land")
	for i in op.total():
		say.call("高塔", "%s，%s。%s。" % [["第一項", "第二項", "第三項", "第四項", "第五項", "第六項", "第七項", "第八項", "第九項", "第十項"][mini(i, 9)], op.list[i].title, op.list[i].why], "op%d" % i)
	if m.boss >= 0:
		say.call("高塔", "敵方王牌「%s」也在。%s，小心應付。" % [Campaign.BOSSES[m.boss].nick, Campaign.BOSSES[m.boss].desc], "")
	if m.shadow_text() != "":
		say.call("高塔", "另外，確認 %s。" % m.shadow_text(), "")
	say.call("雨傘", "後座的，我守你們旁邊，節拍衝前面，紙鶴在上面敲防空。燕子就靠你了。", "")
	say.call("高塔", "出發。", "")


func _begin() -> void:
	_chars = 0.0
	_hold = 0.0
	var show_: String = _steps[_at].show
	if show_ != "":
		_shown[show_] = _t
	_stop = int(show_.trim_prefix("op")) if show_.begins_with("op") else _stop
	if sfx:
		sfx.radio(_steps[_at].text.length() / PACE)


func _process(dt: float) -> void:
	_t += dt
	_chars += dt * PACE
	if _chars >= _steps[_at].text.length():
		_hold += dt
		if _hold > 1.3:
			_next()
	queue_redraw()


func _next() -> void:
	if _at + 1 < _steps.size():
		_at += 1
		_begin()
	else:
		finished.emit()
		set_process(false)


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if Rect2(size.x - 210, 18, 180, 60).has_point(ev.position):
			finished.emit()
			set_process(false)
		elif _chars < _steps[_at].text.length():
			_chars = 9999.0
		else:
			_next()


func _spot(x: float, z: float) -> Vector2:
	var k := _map.size.y / 17500.0
	return _map.get_center() + Vector2(x - Terrain.BASE.x, z - Terrain.BASE.z - 3300.0) * k


func _age(k: String) -> float:
	return clampf((_t - _shown[k]) * 1.6, 0.0, 1.0) if _shown.has(k) else 0.0


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	var side := minf(size.y - 60.0, size.x * 0.5)
	_map = Rect2(50, 30, side, side)
	_draw_map()
	var x := _map.end.x + 44.0
	var w := size.x - x - 46.0
	_word(Vector2(x, 70), "陣前簡報", 34, LINE)
	_word(Vector2(x, 106), "%s　%s" % [mission.base_name, mission.title()], 22, Color(1, 1, 1, 0.75))
	draw_line(Vector2(x, 122), Vector2(x + w, 122), Color(LINE, 0.4), 2.0)
	var y := 160.0                     # 對話由上往下累積，太長就只留最近的
	for i in range(maxi(0, _at - 4), _at + 1):
		var s: Dictionary = _steps[i]
		var now := i == _at
		var a := 1.0 if now else 0.45
		if now:
			Portrait.draw(self, Rect2(size.x - 210, size.y - 200, 164, 164), s.who, _chars < s.text.length(), 0)
		_word(Vector2(x, y), s.who, 21, Color(Hud.ALLY, a))
		var text: String = s.text.left(int(_chars)) if now else s.text
		var h := _font.get_multiline_string_size(s.text, HORIZONTAL_ALIGNMENT_LEFT, w, 23).y
		draw_multiline_string(_font, Vector2(x, y + 30), text, HORIZONTAL_ALIGNMENT_LEFT, w, 23, -1, Color(1, 1, 1, a))
		y += h + 44.0
	draw_rect(Rect2(size.x - 210, 18, 180, 60), Color(1, 1, 1, 0.1))
	draw_string(_font, Vector2(size.x - 210, 56), "略過，直接出擊", HORIZONTAL_ALIGNMENT_CENTER, 180, 20, Color.WHITE)


func _word(p: Vector2, s: String, sz: int, c: Color) -> void:
	draw_string(_font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, c)


func _draw_map() -> void:
	draw_rect(_map, Color(0.01, 0.07, 0.09))
	for i in 11:
		var k := i / 10.0
		draw_line(_map.position + Vector2(k * _map.size.x, 0), _map.position + Vector2(k * _map.size.x, _map.size.y), Color(LINE, 0.08))
		draw_line(_map.position + Vector2(0, k * _map.size.y), _map.position + Vector2(_map.size.x, k * _map.size.y), Color(LINE, 0.08))
	var frame := PackedVector2Array([_map.position, Vector2(_map.end.x, _map.position.y), _map.end, Vector2(_map.position.x, _map.end.y)])
	var land := _age("land")
	if land > 0.0:
		for coast in Terrain.coasts():
			var poly := PackedVector2Array()
			for v in coast:
				poly.append(_spot(v.x, v.y))
			for piece in Geometry2D.intersect_polygons(poly, frame):
				if not Geometry2D.triangulate_polygon(piece).is_empty():
					draw_colored_polygon(piece, Color(0.12, 0.3, 0.27, 0.85 * land))
					draw_polyline(piece, Color(LINE, 0.55 * land), 1.5)
	var sky := _age("sky")
	if sky > 0.0:
		for c: Array in Terrain.clouds:
			var p := _spot(c[0].x, c[0].z)
			if _map.grow(-20).has_point(p):
				draw_circle(p, c[1] * _map.size.y / 17500.0, Color(0.8, 0.9, 1.0, 0.13 * sky))
	if op:
		_draw_route()
		draw_rect(_map, Color(LINE, 0.6), false, 2.0)
		return
	var base := Vector2(Terrain.BASE.x, Terrain.BASE.z)
	var goal := _age("goal")
	var air := _age("air")
	var sam: int = mission.seen("sam")
	var aaa: int = mission.seen("aaa")
	for u: Array in _units:
		var p := _spot(base.x + u[1].x, base.y + u[1].y)
		if not _map.has_point(p):
			continue
		var kind: String = u[0]
		if Ground.ASSETS.has(kind):    # 重點目標：閃爍的大紅點
			var k := _age("assets")
			if k > 0.0:
				draw_circle(p, 8.0 + 2.0 * sin(_t * 6.0), Color(1.0, 0.25, 0.2, k))
				draw_arc(p, 16.0, 0, TAU, 24, Color(1.0, 0.25, 0.2, 0.8 * k), 2.0)
				_word(p + Vector2(20, 6), Ground.TYPES[kind][0], 17, Color(1.0, 0.45, 0.4, k))
			continue
		if kind in ["SAM", "AAA"]:     # 防空依情報的數量畫，和實際可能不同
			if air <= 0.0 or kind == "SAM" and sam <= 0 or kind == "AAA" and aaa <= 0:
				continue
			if kind == "SAM":
				sam -= 1
				draw_arc(p, 96.0 * air, 0, TAU, 48, Color(1.0, 0.35, 0.3, 0.55), 1.5)
			else:
				aaa -= 1
				draw_arc(p, 46.0 * air, 0, TAU, 32, Color(1.0, 0.6, 0.3, 0.6), 1.5)
			draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), Color(1.0, 0.4, 0.3, air))
		elif goal > 0.0:
			var c := Hud.ALLY if u[3] == 0 else Hud.FOE
			draw_circle(p, (5.0 if u[2] else 3.0) * goal, Color(c, goal))
			if u[4] != null and u[2]:  # 會移動的目標畫出去向
				draw_dashed_line(p, _spot(base.x + u[4].x, base.y + u[4].y), Color(c, 0.35 * goal), 1.0, 5.0)
	if goal > 0.0:
		var c := _spot(base.x, base.y)
		draw_arc(c, 34.0 + 6.0 * sin(_t * 4.0), 0, TAU, 40, Color("ffc44d", goal), 2.5)
	if air > 0.0:
		for i in mission.seen("cap"):  # 敵機巡邏圈
			var c := _spot(base.x + (i - (mission.seen("cap") - 1) * 0.5) * 2200.0, base.y + 2500.0)
			for k in 4:
				var p := c + Vector2.from_angle(_t * 0.9 + k * 0.35 + i * 2.0) * 32.0
				draw_circle(p, 3.0, Color(1.0, 0.4, 0.35, air))
	var route := _age("route")
	if route > 0.0:
		var from := _spot(base.x, base.y + 11500.0)
		from.y = minf(from.y, _map.end.y - 8.0)
		var to := _spot(base.x, base.y + 700.0)
		var bend := Vector2(_map.size.x * 0.16, 0)
		var last := from
		for i in range(1, 25):
			var k := i / 24.0 * route
			var p := from.bezier_interpolate(from + bend + Vector2(0, -60), to + bend + Vector2(0, 80), to, k)
			draw_line(last, p, Color("7fd4ff"), 4.0)
			last = p
		var tip := fmod(_t * 0.5, 1.0) * route
		draw_circle(from.bezier_interpolate(from + bend + Vector2(0, -60), to + bend + Vector2(0, 80), to, tip), 6.0, Color.WHITE)
	draw_rect(_map, Color(LINE, 0.6), false, 2.0)
	var scan := _map.position.y + fmod(_t * 90.0, _map.size.y)
	draw_line(Vector2(_map.position.x, scan), Vector2(_map.end.x, scan), Color(LINE, 0.14), 3.0)


## 編號路線：從進場方向一路連到每一個目標
func _draw_route() -> void:
	var e := op.sim.entry
	var last := _spot(Terrain.BASE.x + e.x * 11000.0, Terrain.BASE.z + e.z * 11000.0)
	last = last.clamp(_map.position + Vector2.ONE * 16.0, _map.end - Vector2.ONE * 16.0)
	draw_colored_polygon([last + Vector2(0, -12), last + Vector2(10, 9), last + Vector2(-10, 9)], Hud.ALLY)
	for i in op.total():
		var k := _age("op%d" % i)
		if k <= 0.0:
			break
		var s: Dictionary = op.list[i]
		var p := _spot(s.pos.x, s.pos.z).clamp(_map.position + Vector2.ONE * 22.0, _map.end - Vector2.ONE * 22.0)
		if p.distance_to(last) < 26.0:    # 同一個地方的下一項，錯開一點才看得到編號
			p += Vector2(30.0, 20.0)
		draw_line(last, last.lerp(p, k), Color(Hud.ALLY, 0.85), 4.0)
		for g: Ground in s.units:
			draw_circle(_spot(g.pos.x, g.pos.z), 2.5, Color(Hud.FOE, k))
		var now := i == _stop
		draw_circle(p, 17.0 + (4.0 * sin(_t * 6.0) if now else 0.0), Color(Hud.FOE, k) if now else Color(0.3, 0.07, 0.06, k))
		draw_arc(p, 19.0, 0, TAU, 32, Color(1, 1, 1, k), 2.0)
		draw_string(_font, p + Vector2(-20, 8), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 40, 22, Color(1, 1, 1, k))
		if now:
			draw_string_outline(_font, p + Vector2(-120, -28), s.title, HORIZONTAL_ALIGNMENT_CENTER, 240, 20, 6, Color(0, 0, 0, 0.7))
			draw_string(_font, p + Vector2(-120, -28), s.title, HORIZONTAL_ALIGNMENT_CENTER, 240, 20, Color.WHITE)
		last = p
