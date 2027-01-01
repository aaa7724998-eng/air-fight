class_name MapScreen
extends Control
## 世界地圖：時間一直走，所有戰線同時在打。左上是時鐘與變速，左側是緊急通報，下方是新聞跑馬燈，
## 右側面板有四頁：戰局、編隊、外交、日報。

signal attack_requested(province: int)
signal sortie_requested
signal defend_requested
signal evac_requested
signal quick_requested

const PANEL_W := 430.0
const INK := Color(0.02, 0.04, 0.07, 0.94)
const GOLD := Color("ffc44d")
const BLUE := Color("1f7fb0")
const RED := Color("b0382c")
const GREY := Color(1, 1, 1, 0.12)
const SPEEDS := [0.0, 0.7, 2.5, 7.0]          ## 現實一秒 = 世界幾小時
const SPEED_NAMES := ["暫停", "慢", "快", "極快"]
const PAGES := ["戰局", "編隊", "外交", "日報"]
const FORCE_COLORS := [Color("a8d08a"), Color("7fc4ff"), Color("ffffff")]

var campaign: Campaign          ## null = 還在選國家
var sel := -1                   ## 選中的省份；選國家時是國家編號
var page := 0
var speed := 1
var moving := {}                ## 正在調動的兵力：{"kind", "from"}，等玩家點目的地
var reply := ""                 ## 外交對象的回覆
var _font: Font = load("res://assets/fonts/NotoSansTC-subset.ttf")
var _tex: Texture2D = load("res://assets/world/provinces.png")
var _ids: Image
var _pic := TextureRect.new()
var _mat := ShaderMaterial.new()
var _fx := MapFx.new()          ## 戰火、箭頭、部隊圖示
var _front_t := 0.0
var _extra := Extra.new()      ## 報紙號外
var _over := Control.new()      ## 名稱、戰火、箭頭畫在地圖上層
var _side := PanelContainer.new()
var _bar := HBoxContainer.new()
var _clock := Label.new()
var _speed_btns: Array[Button] = []
var _cards := VBoxContainer.new()
var _map := Rect2()
var _t := 0.0
var _fresh := {}                ## 剛易主的省份 -> 剩餘發亮秒數
var copilot := false            ## 副駕模式：總部的 AI 決定一切，玩家等出擊命令
var _hq_hour := -1
var campaign_seen: Campaign
var _was: Array = []           ## 上一小時各省 [是否我方, 兵力或戰線]
var _lit := {}                 ## 亮燈的省份 -> 顏色
var _lit_t := {}
var _light_hour := -1
var _known: Array[int] = []     ## 上次畫出來的歸屬，用來找出易主的省份
var _seen_alerts := 0
var _seen_offers := 0
var _last_hour := -1
var _ticker := 0.0


func _init() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.018, 0.06, 0.115)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bg)
	_ids = _tex.get_image()
	if _ids.is_compressed():
		_ids.decompress()
	_mat.shader = load("res://shaders/world_map.gdshader")
	_mat.set_shader_parameter("tex", _tex)
	_pic.texture = _tex
	_pic.material = _mat
	_pic.stretch_mode = TextureRect.STRETCH_SCALE
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_pic)
	_fx.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_fx.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_fx)
	_over.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_over.mouse_filter = MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_over)
	add_child(_over)
	var box := StyleBoxFlat.new()
	box.bg_color = INK
	box.border_color = Color(1, 1, 1, 0.12)
	box.border_width_left = 2
	box.content_margin_left = 18
	box.content_margin_right = 14
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	_side.add_theme_stylebox_override("panel", box)
	add_child(_side)
	_bar.add_theme_constant_override("separation", 6)
	add_child(_bar)
	_clock.add_theme_font_size_override("font_size", 24)
	_clock.custom_minimum_size.x = 232
	_bar.add_child(_clock)
	for i in SPEEDS.size():
		var b := _button(_bar, SPEED_NAMES[i], BLUE, func() -> void:
			speed = i
			_mark_speed(), 42.0)
		b.custom_minimum_size.x = 66
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_speed_btns.append(b)
	_cards.add_theme_constant_override("separation", 6)
	add_child(_cards)
	add_child(_extra)
	resized.connect(_layout)
	_layout()
	_mark_speed()
	open(campaign)


func _mark_speed() -> void:
	for i in _speed_btns.size():
		_speed_btns[i].modulate = Color.WHITE if i == speed else Color(1, 1, 1, 0.45)


func pause() -> void:
	speed = 0
	_mark_speed()


## 換到某場戰役（或 null = 選國家），易主的省份會閃一下
func open(c: Campaign) -> void:
	campaign = c
	sel = -1
	moving = {}
	reply = ""
	page = 0
	_bar.visible = c != null
	if c and c != campaign_seen:      # 剛開始或讀檔：舊聞不再出號外
		campaign_seen = c
		for f: Dictionary in c.feed:
			f.seen = true
	_cards.visible = c != null
	if c == null:
		sel = 0
	else:
		_seen_alerts = c.alerts.size()
		_seen_offers = c.offers.size()
		if copilot:
			speed = 2
			_hq_hour = -1
			_mark_speed()
		elif not c.alerts.is_empty():
			sel = c.alerts[0].to
			speed = 0
			_mark_speed()
	_sync(c == null)
	_rebuild()


## 比對歸屬，剛易主的省份發亮
func _sync(plain := false) -> void:
	var now: Array[int] = []
	for i in WorldData.PROVINCES.size():
		now.append(campaign.owner[i] if campaign else WorldData.PROVINCES[i].nation)
	if plain:
		_fresh.clear()
	elif _known.size() == now.size():
		for i in now.size():
			if now[i] != _known[i]:
				_fresh[i] = 5.0
	_known = now
	_paint()


func _layout() -> void:
	var m := Hud.safe_margins(self)
	var w := PANEL_W + m.y - 28.0
	_side.position = Vector2(size.x - w, 0)
	_side.size = Vector2(w, size.y)
	var room := Vector2(size.x - w - (m.x - 28.0), size.y - 34.0 - 48.0)
	var k := minf(room.x / WorldData.SIZE.x, room.y / WorldData.SIZE.y)
	var s := Vector2(WorldData.SIZE) * k
	_map = Rect2(Vector2(m.x - 28.0, 48.0) + (room - s) * 0.5, s)
	_pic.position = _map.position
	_pic.size = _map.size
	_bar.position = Vector2(m.x, 8)
	_cards.position = Vector2(m.x, 58)


# ---------------------------------------------------------------- 時間

func _process(dt: float) -> void:
	if not visible:
		return
	_t += dt
	_mat.set_shader_parameter("pulse", 0.5 + 0.5 * sin(_t * 4.0))
	for i: int in _fresh.keys():
		_fresh[i] -= dt
		if _fresh[i] <= 0.0:
			_fresh.erase(i)
			_paint()
	_fx.begin()
	if campaign:
		_run(minf(dt, 0.1))
		MapFx.set_clock(_mat, fmod(campaign.clock, 24.0), 0.5)
		_draw_war(dt)
		_draw_squads()
	_over.queue_redraw()


func _run(dt: float) -> void:
	var c := campaign
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):      # 手指按著時不重建面板，否則按鈕會在放開前消失
		return
	var over := not c.alive() or c.provinces(c.nation).size() >= Campaign.HEGEMONY and not c.crowned
	if speed > 0 and not over and moving.is_empty() and (not copilot or c.sortie.is_empty()):
		c.tick(dt * SPEEDS[speed])
	if copilot and not over:
		_hq(c)
	_ticker += dt
	_headlines()
	_clock.text = "第 %d 天　%02d:%02d　%s" % [c.day(), c.hour(), int(c.clock * 60.0) % 60 / 10 * 10, "夜" if c.night() else "晝"]
	if not copilot and (c.alerts.size() > _seen_alerts or c.offers.size() > _seen_offers):      # 有急報就自動停下來
		speed = 0
		_mark_speed()
		if c.alerts.size() > _seen_alerts:
			sel = c.alerts[-1].to
			page = 0
		else:
			page = 2
		_sync()
		_rebuild()
	if c.alerts.size() != _seen_alerts or c.offers.size() != _seen_offers:
		_seen_alerts = c.alerts.size()
		_seen_offers = c.offers.size()
		_rebuild()
	if int(c.clock) != _last_hour:
		_last_hour = int(c.clock)
		if range(c.owner.size()).any(func(i: int) -> bool: return c.owner[i] != _known[i]):
			_sync()
			_rebuild()
		elif _last_hour % 6 == 0:
			_paint()
			_rebuild()
			if _last_hour % 24 == 0:
				c.save()
		_update_cards()


## 總部每小時想一次；決定出擊時時間停下來，等玩家登機
func _hq(c: Campaign) -> void:
	if int(c.clock) == _hq_hour:
		return
	_hq_hour = int(c.clock)
	c.seated = true
	if HighCommand.think(c):
		sel = c.sortie.at
		page = 0
		c.save()
		_sync()
		_rebuild()


## 副駕的主頁：出擊命令、登機鈕；沒有命令時顯示世界局勢
func _page_seat(v: VBoxContainer) -> void:
	var c := campaign
	if c.sortie.is_empty():
		if sel >= 0 and not c.mine(sel):
			_enemy(v)
			return
		_overview(v)
		_gap(v)
		var rest: float = c.rested[BattleSim.ACE_SQUAD] - c.clock
		_label(v, "燕子的座機整備中，還要 %d 小時。" % ceili(rest) if rest > 0.0 else ("正在移防到前線。" if not c.going[BattleSim.ACE_SQUAD].is_empty() else "等待總部命令……"), 22, GOLD)
		return
	var o: Dictionary = c.sortie
	for a: Dictionary in c.alerts:
		if o.kind != "attack" and a.to == o.at:
			c.threat = a
	var m := c.attack_mission(o.at) if o.kind == "attack" else (c.evac_mission() if o.kind == "evac" else c.defend_mission())
	_label(v, "出擊命令", 20, GOLD)
	_label(v, "%s　%s" % [Campaign.info(o.at).name, m.title()], 32)
	_label(v, "高塔：「%s。」" % o.why, 20, Hud.ALLY)
	_label(v, "%s%s　%s　%s" % [Campaign.WEATHER_NAMES[m.weather], "　夜間" if m.night else "", Theater.STYLE_NAMES[m.style if m.style != "" else Theater.style(o.at)], "推進 %d/%d" % [m.stage, c.depth(o.at)] if o.kind == "attack" else "剩 %d 小時" % maxi(0, ceili(o.until - c.clock))], 18)
	# 這趟要做的事，照順序列出來
	var steps: Array = ["清開退路", m.title(), "擊退追兵"] if m.kind == Theater.Kind.EVAC else ["攔截第一波", m.title(), "擊退第二波", "反擊敵方前進陣地", "擊退反撲"] if m.defend else ["突破外圍巡邏", "依序清掉" + "、".join(Theater.assets(m).map(func(k: String) -> String: return Ground.TYPES[k][0])), m.title()] + (["掩護部隊佔領"] if Theater.occupied(m.kind) else []) + ["擊退反撲"]
	for i in steps.size():
		_label(v, "%d　%s" % [i + 1, steps[i]], 19, Color.WHITE if i < steps.size() - 1 else Hud.FOE)
	if m.shadow_text() != "":
		_label(v, "確認 %s" % m.shadow_text(), 20, Hud.FOE)
	if m.boss >= 0:
		_label(v, "敵方王牌「%s」：%s" % [Campaign.BOSSES[m.boss].nick, Campaign.BOSSES[m.boss].desc], 20, Hud.FOE)
	var who := HighCommand.team(c, o.at, m)
	_label(v, "同行：" + "、".join(range(who.size()).filter(func(q: int) -> bool: return who[q] != 0).map(unit_name)), 18, Hud.ALLY)
	_button(v, "登機", RED, func() -> void: sortie_requested.emit(), 74.0)


## 座機頁：用功勳升級後座裝備
func _page_kit(v: VBoxContainer) -> void:
	var c := campaign
	_label(v, "夜燕　後座", 27)
	_label(v, "功勳 %d　出擊 %d　勝 %d　命中 %d　閃過 %d" % [c.merit, c.log_seat.sorties, c.log_seat.wins, c.log_seat.hits, c.log_seat.dodges], 18, Hud.ALLY)
	for i in 4:
		var top := c.kit[i] >= Campaign.KIT_COST.size()
		_hire_row(v, "%s　%d 級" % [Campaign.KIT_NAMES[i], c.kit[i]], Color.WHITE, "" if top else "升級 %d" % Campaign.KIT_COST[c.kit[i]], true, c.can_kit(i), c.buy_kit.bind(i))
		_label(v, Campaign.KIT_DESC[i], 16, Color(1, 1, 1, 0.55))


## 大事件出號外；一次補很多新聞時（打完仗回來）只登最大的兩則
func _headlines() -> void:
	var c := campaign
	if c.feed.is_empty() or c.feed[-1].get("seen", false):
		return
	var fresh := []
	for f: Dictionary in c.feed:
		if not f.get("seen", false):
			f.seen = true
			var e := NewsDesk.extra(c, f)
			if not e.is_empty():
				fresh.append([f.text, e[1], e[0]])
	for e: Array in fresh.slice(-2):
		_extra.show_extra(e[0], e[1], e[2])


## 左側的緊急通報卡：點一下看詳情
func _update_cards() -> void:
	for x in _cards.get_children():
		x.queue_free()
	for a: Dictionary in [] if copilot else campaign.alerts:
		var b := _button(_cards, "！%s告急　剩 %d 小時" % [Campaign.info(a.to).name, maxi(0, ceili(a.until - campaign.clock))], RED, func() -> void:
			sel = a.to
			page = 0
			_paint()
			_rebuild(), 46.0)
		b.custom_minimum_size.x = 250
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN


## 更新各省顏色與發亮狀態
func _paint() -> void:
	var colors := PackedColorArray()
	var owners := PackedInt32Array()
	var glow := PackedFloat32Array()
	for i in 32:
		var n: int = _known[i] if i < _known.size() else 0
		var col: Color = Campaign.NATIONS[n].color
		if campaign and page == 2 and i < _known.size():      # 外交頁：用顏色看交情
			col = _mood(n)
		colors.append(col)
		owners.append(n)
		var g := 0.0
		if i < _known.size():
			if campaign == null:
				g = 2.0 if n == sel else 0.0
			elif i == sel:
				g = 2.0
			elif _fresh.has(i):
				g = 3.0
			elif campaign.can_attack(i) and page != 2:
				g = 1.0
		glow.append(g)
	_mat.set_shader_parameter("colors", colors)
	_mat.set_shader_parameter("owners", owners)
	_mat.set_shader_parameter("glow", glow)


func _mood(n: int) -> Color:
	if n == campaign.nation:
		return Color("4a90e0")
	match campaign.stance[campaign.nation][n]:
		-1: return Color("c8362c")
		1: return Color("2fa866")
	return Color("8d6a2a").lerp(Color("5f7f8f"), clampf((campaign.relation[campaign.nation][n] + 60.0) / 100.0, 0.0, 1.0))


# ---------------------------------------------------------------- 操作

func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		var i := province_at(ev.position)
		if campaign == null:
			if i >= 0:
				sel = WorldData.PROVINCES[i].nation
		elif not moving.is_empty():
			if i >= 0 and campaign.shift(moving.kind, moving.from, i):
				campaign.save()
				sel = i
			moving = {}
		else:
			sel = i
			if page != 2:
				page = 0
		_paint()
		_rebuild()


## 點到海上時找附近的陸地，小島才點得到
func province_at(p: Vector2) -> int:
	var uv := (p - _map.position) / _map.size
	var c := Vector2i(uv * Vector2(WorldData.SIZE))
	for r: int in [0, 6, 14, 24]:
		for k in (1 if r == 0 else 12):
			var q := c + Vector2i(Vector2.from_angle(TAU * k / 12.0) * r)
			if Rect2i(Vector2i.ZERO, WorldData.SIZE).has_point(q):
				var id := roundi(_ids.get_pixelv(q).r * 255.0)
				if id < WorldData.PROVINCES.size():
					return id
	return -1


## 省份標籤在畫面上的位置
func spot(i: int) -> Vector2:
	return _map.position + WorldData.PROVINCES[i].pos * _map.size.x / WorldData.SIZE.x


# ---------------------------------------------------------------- 地圖上層

func _text(p: Vector2, s: String, sz: int, c: Color) -> void:
	_over.draw_string_outline(_font, p + Vector2(-100, 0), s, HORIZONTAL_ALIGNMENT_CENTER, 200, sz, 6, Color(0, 0.02, 0.05, 0.8))
	_over.draw_string(_font, p + Vector2(-100, 0), s, HORIZONTAL_ALIGNMENT_CENTER, 200, sz, c)


func _draw_over() -> void:
	for l: Array in WorldData.SEA_LINKS:
		_over.draw_dashed_line(spot(l[0]), spot(l[1]), Color(0.7, 0.9, 1.0, 0.22), 1.5, 7.0)
	for i in WorldData.PROVINCES.size():
		_draw_province(i)
	if campaign:
		_squad_names()
		_draw_ticker()


## 戰火與箭頭：所有國家的戰線都畫，不只玩家的
func _draw_war(dt: float) -> void:
	var c := campaign
	var fronts := []
	for j in c.owner.size():
		var heat := GeneralStaff.heat(c, j)
		if heat <= 0.0 and c.siege[j] < 0.05:
			continue
		var by: int = c.siege_by[j]
		var main_from := -1
		for i: int in Campaign.info(j).near:
			if c.orders[i] != j or not c.at_war(c.owner[i], c.owner[j]):
				continue
			var bend := 0.16 if i < j else -0.16
			_fx.draw_arrow(spot(i), spot(j), Campaign.NATIONS[c.owner[i]].color, clampf(0.25 + c.siege[j] / c.depth(j), 0.0, 1.0), bend)
			_fx.draw_unit(MapFx.along(spot(i), spot(j), fmod(_t * 0.13 + i * 0.3, 1.0), bend), MapFx.Unit.ARMY if c.forces[0][i] >= c.forces[1][i] else MapFx.Unit.FLEET, Campaign.NATIONS[c.owner[i]].color, spot(i).direction_to(spot(j)), false, clampf(c.forces[0][i] / 5.0, 0.15, 1.0))
			if c.owner[i] == by and (main_from < 0 or c.forces[0][i] > c.forces[0][main_from]):
				main_from = i
		if main_from < 0 and by >= 0:
			for i: int in Campaign.info(j).near:
				if c.owner[i] == by:
					main_from = i
		if by < 0 or main_from < 0:
			_fx.draw_battle(spot(j), clampf(heat * 0.4, 0.1, 1.0))
			continue
		var taken := clampf(c.siege[j] / c.depth(j), 0.0, 1.0)
		var from: Vector2 = WorldData.PROVINCES[main_from].pos
		fronts.append({"province": j, "from": from, "color": Campaign.NATIONS[by].color, "taken": taken, "heat": clampf(heat * 0.6, 0.15, 1.0)})
		if heat > 0.0:
			var line := MapFx.front_point(_ids, j, from, taken)
			_fx.draw_battle(_map.position + line * _map.size.x / WorldData.SIZE.x, clampf(heat * 0.5, 0.2, 1.0), "air" if c.forces[2][j] > c.forces[0][j] + 1.0 else "land")
	_front_t -= dt
	if _front_t <= 0.0:
		_front_t = 0.25
		MapFx.set_fronts(_mat, _ids, fronts)
	for t: Dictionary in c.trails:    # 部隊調動
		var k := clampf((c.clock - t.t) / 9.0, 0.0, 1.0)
		var unit: int = [MapFx.Unit.ARMY, MapFx.Unit.FLEET, MapFx.Unit.WING][t.k]
		_fx.draw_unit(MapFx.along(spot(t.a), spot(t.b), k, 0.08), unit, Campaign.NATIONS[t.n].color.lightened(0.15), spot(t.a).direction_to(spot(t.b)), false, 0.5)
	for a: Dictionary in c.alerts:
		_fx.draw_ping(spot(a.to), Hud.FOE)
	_lights(dt)


## 戰況燈：我方部隊傷亡亮藍燈，敵方陣地被我方攻破亮紅燈
func _lights(dt: float) -> void:
	var c := campaign
	for i in c.owner.size():
		var mine := c.mine(i)
		var now: float = c.forces[0][i] + c.forces[1][i] + c.forces[2][i] if mine else c.siege[i]
		if _was.size() == c.owner.size() and _was[i][0] == mine:
			var d: float = now - _was[i][1]
			if mine and d < -0.03 and c.siege_by[i] >= 0 and c.siege_by[i] != c.nation:
				_lit[i] = Hud.LOSS
				_lit_t[i] = 1.6
			elif not mine and c.siege_by[i] == c.nation and int(now) > int(_was[i][1]):
				_lit[i] = Hud.STRUCK
				_lit_t[i] = 4.0
	if int(c.clock) != _light_hour or _was.is_empty():
		_light_hour = int(c.clock)
		_was = range(c.owner.size()).map(func(i: int) -> Array: return [c.mine(i), c.forces[0][i] + c.forces[1][i] + c.forces[2][i] if c.mine(i) else c.siege[i]])
	for i: int in _lit_t.keys():
		_lit_t[i] -= dt
		if _lit_t[i] <= 0.0:
			_lit_t.erase(i)
		else:
			_fx.draw_ping(spot(i), _lit[i])


func _draw_province(i: int) -> void:
	var p: Dictionary = WorldData.PROVINCES[i]
	var c := campaign
	var at := spot(i)
	var hot := c != null and c.can_attack(i)
	if p.capital:
		_star(at + Vector2(0, -18), 11.0, GOLD if p.nation == _known[i] else Color(0.75, 0.75, 0.75))
	elif p.landmark != "":
		_over.draw_colored_polygon([at + Vector2(0, -26), at + Vector2(8, -12), at + Vector2(-8, -12)], Color(1, 1, 1, 0.85))
	_text(at + Vector2(0, 6), p.name, 19 if p.capital else 17, Color.WHITE if i == sel or hot or c == null else Color(1, 1, 1, 0.82))
	if c == null:
		return
	if c.mine(i):                     # 我方兵力
		var dim := moving.is_empty() or c.can_shift(moving.kind, moving.from, i)
		var kinds := [0, 1, 2] if Campaign.coastal(i) else [0, 2]
		for x in kinds.size():
			var k: int = kinds[x]
			var n := c.force(k, i)
			_text(at + Vector2((x - (kinds.size() - 1) * 0.5) * 32.0, 23), "%s%d" % [["陸", "海", "空"][k], n], 16, Color(FORCE_COLORS[k], (1.0 if n > 0 else 0.45) * (1.0 if dim else 0.3)))
	else:                             # 敵方精銳小隊數
		var n := c.garrison[i]
		for k in n:
			_over.draw_rect(Rect2(at + Vector2((k - n * 0.5) * 9.0 + 1.0, 13), Vector2(7, 7)), Hud.FOE if hot else Color(1, 1, 1, 0.55))
	if c.siege[i] > 0.05 and c.siege_by[i] >= 0:       # 推進進度條，連續填滿
		var total := c.depth(i)
		var w := total * 13.0
		var bar := Rect2(at + Vector2(-w * 0.5, 28), Vector2(w, 5))
		_over.draw_rect(bar.grow(1.5), Color(0, 0, 0, 0.65))
		_over.draw_rect(Rect2(bar.position, Vector2(w * clampf(c.siege[i] / total, 0.0, 1.0), 5)), Campaign.NATIONS[c.siege_by[i]].color.lightened(0.3))
		for k in range(1, total):
			_over.draw_rect(Rect2(bar.position + Vector2(k * 13.0 - 0.5, 0), Vector2(1, 5)), Color(0, 0, 0, 0.8))
	if i == c.objective:              # 玩家指定的主攻方向
		_over.draw_arc(at, 30.0, _t, _t + TAU * 0.8, 24, GOLD, 2.5)
	if c.stretched[i] > c.clock:
		_text(at + Vector2(0, -32), "補給拉長", 13, Color("ffb37a"))
	var sky := c.weather(i)
	if sky in ["storm", "fog", "snow", "rain"]:
		_text(at + Vector2(34, -14), Campaign.WEATHER_NAMES[sky], 13, Color(0.75, 0.88, 1.0, 0.85))


## 移防中的精英小隊沿路飛行
func _draw_squads() -> void:
	var c := campaign
	for q in Campaign.UNITS:
		var g: Dictionary = c.going[q]
		if c.hired[q] == 0 or g.is_empty():
			continue
		var k := clampf((c.clock - g.start) / maxf(g.eta - g.start, 0.1), 0.0, 1.0)
		_fx.draw_unit(MapFx.along(spot(g.from), spot(g.to), k, 0.12), MapFx.Unit.AIRSHIP if q == Campaign.AIRSHIP else (MapFx.Unit.ACE if q == BattleSim.ACE_SQUAD else MapFx.Unit.WING), GOLD, spot(g.from).direction_to(spot(g.to)), true)


func _squad_names() -> void:
	var c := campaign
	var stack := {}
	for q in Campaign.UNITS:
		if c.hired[q] == 0:
			continue
		var g: Dictionary = c.going[q]
		if not g.is_empty():
			var k := clampf((c.clock - g.start) / maxf(g.eta - g.start, 0.1), 0.0, 1.0)
			_text(MapFx.along(spot(g.from), spot(g.to), k, 0.12) + Vector2(0, -16), unit_name(q), 14, GOLD)
			continue
		var at: int = c.bases[q]
		stack[at] = stack.get(at, []) + [unit_name(q)]
	for at: int in stack:
		var p: Dictionary = WorldData.PROVINCES[at]
		var names: Array = stack[at]
		_text(spot(at) + Vector2(0, -31 if p.capital or p.landmark != "" else -17), "、".join(names) if names.size() <= 3 else "%s 等 %d 隊" % [names[0] if BattleSim.ALLY_FLIGHTS[3] not in names else "ACE", names.size()], 14, GOLD)


## 下方新聞跑馬燈，輪播最近的頭條
func _draw_ticker() -> void:
	var c := campaign
	if c.feed.is_empty():
		return
	var big := c.feed.slice(-8)
	var f: Dictionary = big[big.size() - 1 - int(_ticker / 5.0) % big.size()]
	var y := size.y - 34.0
	var w := _side.position.x
	_over.draw_rect(Rect2(0, y, w, 34), Color(0.02, 0.03, 0.05, 0.88))
	_over.draw_rect(Rect2(0, y, 118, 34), RED if f.kind == "alert" else BLUE)
	_over.draw_string(_font, Vector2(14, y + 24), "世界日報", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
	_over.draw_string(_font, Vector2(132, y + 24), "第 %d 天　%s" % [int(f.t / 24.0) + 1, f.text], HORIZONTAL_ALIGNMENT_LEFT, w - 140, 20, NewsDesk.COLORS.get(f.kind, Color.WHITE))


static func unit_name(q: int) -> String:
	return "蒼穹號" if q == Campaign.AIRSHIP else BattleSim.ALLY_FLIGHTS[q]


func _star(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		pts.append(c + Vector2.from_angle(-PI / 2 + TAU * i / 10.0) * (r if i % 2 == 0 else r * 0.45))
	_over.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	_over.draw_polyline(pts, Color(0, 0, 0, 0.7), 1.5)


# ---------------------------------------------------------------- 側邊面板

func _label(parent: Node, text: String, sz: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(l)
	return l


func _button(parent: Node, text: String, color: Color, action: Callable, h := 72.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = h
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 26 if h > 60.0 else 21)
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var s := StyleBoxFlat.new()
		s.bg_color = color if state != "disabled" else Color(1, 1, 1, 0.06)
		if state == "pressed":
			s.bg_color = color.darkened(0.3)
		s.set_corner_radius_all(8)
		b.add_theme_stylebox_override(state, s)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


## 國旗加一行字
func _flag_row(v: Node, n: int, text: String, sz: int, color: Color, h := 24.0) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var f := Control.new()
	f.custom_minimum_size = Vector2(h * 1.5, h)
	f.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	f.draw.connect(func() -> void: Flag.draw(f, Rect2(Vector2.ZERO, f.custom_minimum_size), n))
	row.add_child(f)
	_label(row, text, sz, color)


func _rebuild() -> void:
	for x in _side.get_children():
		x.name = "old"
		x.queue_free()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_side.add_child(v)
	if campaign == null:
		_nation_panel(v)
		return
	_update_cards()
	var c := campaign
	var own := c.provinces(c.nation).size()
	if not c.alive() or own >= Campaign.HEGEMONY and not c.crowned:
		_finale(v, own)
		return
	_label(v, "領土 %d　資金 %d（日 +%d）　預備隊 %d" % [own, c.funds, c.income(c.nation), c.reserve], 18, Color(0.8, 0.9, 0.96))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 5)
	v.add_child(tabs)
	for i in PAGES.size():
		if copilot and i == 2:          # 外交由總部處理
			continue
		var b := _button(tabs, ("座機" if copilot and i == 1 else ("命令" if copilot and i == 0 else PAGES[i])) + ("！" if i == 2 and not c.offers.is_empty() else ""), BLUE if i == page else GREY, func() -> void:
			page = i
			reply = ""
			_paint()
			_rebuild(), 44.0)
		b.name = "Tab_%d" % i
	_rule(v)
	match page:
		0 when copilot: _page_seat(v)
		1 when copilot: _page_kit(v)
		0: _page_war(v)
		1: _page_units(v)
		2: _page_diplomacy(v)
		3: _page_news(v)
	_gap(v)
	_button(v, "回到選國畫面", Color(1, 1, 1, 0.06), func() -> void:
		c.save()
		open(null), 38.0)


func _gap(v: Node) -> void:
	var g := Control.new()
	g.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(g)


func _rule(v: Node) -> void:
	var r := ColorRect.new()
	r.color = Color(1, 1, 1, 0.14)
	r.custom_minimum_size.y = 2
	v.add_child(r)


func _nation_panel(v: VBoxContainer) -> void:
	var n: Dictionary = Campaign.NATIONS[sel]
	_label(v, "選擇你的國家", 24, Color(1, 1, 1, 0.7))
	_flag_row(v, sel, n.name, 34, n.color.lightened(0.25), 56.0)
	_label(v, "難度　%s" % n.hard, 24, GOLD)
	_label(v, n.desc, 22, Color(1, 1, 1, 0.88))
	var homes := WorldData.PROVINCES.filter(func(p: Dictionary) -> bool: return p.nation == sel)
	var value := 0
	for p: Dictionary in homes:
		value += p.value
	_label(v, "領土 %d 省　日收入 %d\n起始資金 %d" % [homes.size(), value * 6, n.funds], 22, Color(0.75, 0.87, 0.95))
	_label(v, "首都　%s" % homes.filter(func(p: Dictionary) -> bool: return p.capital)[0].name, 22, Color(0.75, 0.87, 0.95))
	_gap(v)
	_label(v, "點地圖上的國家來切換", 19, Color(1, 1, 1, 0.5))
	_button(v, "以%s開戰" % n.short, BLUE, _begin)
	if Campaign.has_save() and Campaign.load_save() == null:
		_label(v, "手機裡是舊版的戰役存檔，新版世界規則不同，無法接續。", 17, Hud.FOE)
	elif Campaign.has_save():
		_button(v, "繼續上次的戰役", GREY, func() -> void:
			var c := Campaign.load_save()
			if c:
				open(c), 60.0)
	_button(v, "單場出擊", GREY, func() -> void: quick_requested.emit(), 52.0)


func _begin() -> void:
	var c := Campaign.start(sel)
	c.save()
	speed = 1
	_mark_speed()
	open(c)


# ---------------------------------------------------------------- 戰局頁

func _page_war(v: VBoxContainer) -> void:
	var c := campaign
	for a: Dictionary in c.alerts:
		if a.to == sel:
			_alert(v, a)
			return
	if sel < 0:
		_overview(v)
	elif c.mine(sel):
		_deploy(v)
	else:
		_enemy(v)


## 沒選省份時：世界局勢
func _overview(v: VBoxContainer) -> void:
	var c := campaign
	_label(v, "世界局勢", 26)
	for n in Campaign.NATIONS.size():
		var own := c.provinces(n).size()
		var info: Dictionary = Campaign.NATIONS[n]
		if own == 0:
			_label(v, "%s　已滅亡" % info.short, 18, Color(1, 1, 1, 0.35))
			continue
		var wars := range(Campaign.NATIONS.size()).filter(func(x: int) -> bool: return c.at_war(n, x)).map(func(x: int) -> String: return Campaign.NATIONS[x].short)
		_flag_row(v, n, "%s　%d 省　國力 %d%s" % [info.short, own, roundi(c.strength(n)), "　交戰：" + "、".join(wars) if not wars.is_empty() else "　未參戰"], 18, info.color.lightened(0.3))
	_rule(v)
	_label(v, "仗由總部指揮。輪到 ACE 隊出擊時，會通知你登機。" if copilot else "點省份看詳情。閃爍的是現在能進攻的敵省。\n陸海軍由參謀部自動作戰，你可以指定主攻方向、下令固守或撤退。", 18, Color(1, 1, 1, 0.65))


## 我方省份遭到攻擊：攔截、掩護撤退、交給守軍、直接放棄
func _alert(v: VBoxContainer, a: Dictionary) -> void:
	var c := campaign
	var foe: Dictionary = Campaign.NATIONS[c.owner[a.from]]
	c.threat = a
	var m := c.defend_mission()
	_label(v, "%s告急！剩 %d 小時" % [Campaign.info(a.to).name, maxi(0, ceili(a.until - c.clock))], 26, Hud.FOE)
	_label(v, "%s從%s派出 %d 隊。%s　%s%s" % [foe.short, Campaign.info(a.from).name, a.squads, m.title(), Campaign.WEATHER_NAMES[m.weather], "　夜間" if m.night else ""], 19)
	if m.shadow_text() != "":
		_label(v, "確認 %s！" % m.shadow_text(), 20, GOLD)
	if m.boss >= 0:
		_label(v, "敵方王牌「%s」領軍" % Campaign.BOSSES[m.boss].nick, 20, GOLD)
	_label(v, "守軍　陸 %d　海 %d　空 %d　外圍陣地 %d/%d" % [c.force(0, a.to), c.force(1, a.to), c.force(2, a.to), c.depth(a.to) - ceili(c.siege[a.to]), c.depth(a.to)], 18)
	var near := _able(a.to)
	_label(v, "趕得到的精英：%s" % ("沒有" if near.is_empty() else "、".join(near)), 18, Color.WHITE if not near.is_empty() else Hud.FOE)
	var go := func(signal_out: Signal) -> void:
		c.threat = a
		signal_out.emit()
	_button(v, "出擊攔截", RED, go.bind(defend_requested), 58.0).disabled = near.is_empty()
	_button(v, "掩護撤退（讓出土地，保住部隊）", BLUE, go.bind(evac_requested), 50.0).disabled = near.is_empty() or c.provinces(c.nation).size() < 2
	_button(v, "交給守軍（守住機率 %d%%）" % roundi(c.ground_odds(a) * 100), GREY, func() -> void:
		c.threat = a
		c.defend_by_ground()
		_after(), 46.0)
	_button(v, "立刻放棄（只撤出一半部隊）", GREY, func() -> void:
		c.threat = a
		c.retreat(a.to, false)
		_after(), 46.0).disabled = c.provinces(c.nation).size() < 2
	_label(v, "撤退會拉長敵人的補給線，五天內他們的攻勢減半，是反攻的好時機。", 16, Color(1, 1, 1, 0.6))


func ground_defence() -> void:
	campaign.defend_by_ground()
	_after()


func _after() -> void:
	campaign.save()
	sel = -1
	_sync()
	_rebuild()


func _able(at: int) -> Array:
	return range(Campaign.SQUADS).filter(func(q: int) -> bool: return campaign.ready(q, at)).map(unit_name)


## 敵國或中立國省份
func _enemy(v: VBoxContainer) -> void:
	var c := campaign
	var p := Campaign.info(sel)
	var n: int = c.owner[sel]
	var who: Dictionary = Campaign.NATIONS[n]
	_label(v, p.name + ("　首都" if p.capital else ("　" + p.landmark if p.landmark != "" else "")), 27)
	_label(v, "%s（%s）　%s　%s　日收入 %d" % [who.short, Diplomacy.word(c, c.nation, n), ["溫帶", "沙漠", "寒帶"][p.climate], Campaign.WEATHER_NAMES[c.weather(sel)], p.value * 6], 18, who.color.lightened(0.25))
	_label(v, "正規軍　陸 %d　海 %d　空 %d" % [c.force(0, sel), c.force(1, sel), c.force(2, sel)], 18, Color(1, 1, 1, 0.75))
	if not c.at_war(c.nation, n):
		_label(v, "我國和%s沒有在交戰。要進攻得先到外交頁宣戰。" % who.short, 18, Color(1, 1, 1, 0.6))
		return
	if c.strain[n] > 5.0:
		_label(v, "%s空軍耗損嚴重，補充變慢 %d%%" % [who.short, roundi(c.weakness(n) * 100.0)], 18, Hud.GOOD)
	if copilot:
		_label(v, "精銳 %d 隊" % c.garrison[sel], 18, Color(1, 1, 1, 0.75))
		return
	if not c.can_attack(sel):
		_label(v, "沒有和我方領土相鄰，還打不到。", 18, Color(1, 1, 1, 0.55))
		return
	var m := c.attack_mission(sel)
	_label(v, "推進 %d/%d　%s（%s）\n精銳 %d 隊　%s、%s飛行員\n防空飛彈 %d　防空砲 %d" % [m.stage, c.depth(sel), m.title(), Theater.STYLE_NAMES[m.style], m.seen("cap") + m.seen("reserve"), Mission.TIERS[m.tier][0], m.pilots(), m.seen("sam"), m.seen("aaa")], 19)
	var first := Theater.assets(m)
	if not first.is_empty():
		_label(v, "先打：" + "、".join(first.map(func(k: String) -> String: return Ground.TYPES[k][0])), 19, Hud.FOE)
	if m.shadow_text() != "":
		_label(v, "確認 %s" % m.shadow_text(), 19, Hud.FOE)
	if m.boss >= 0:
		_label(v, "敵方王牌「%s」坐鎮：%s" % [Campaign.BOSSES[m.boss].nick, Campaign.BOSSES[m.boss].desc], 19, GOLD)
	var near := _able(sel)
	_label(v, "能出擊的精英：%s" % ("沒有" if near.is_empty() else "、".join(near)), 18, Color(0.8, 0.9, 0.96) if not near.is_empty() else Hud.FOE)
	var target := sel
	_button(v, "擬定作戰", RED, func() -> void: attack_requested.emit(target), 60.0).disabled = near.is_empty()
	var mark := c.objective == sel
	_button(v, "取消主攻方向" if mark else "設為陸海軍主攻方向", BLUE, func() -> void:
		c.objective = -1 if mark else target
		GeneralStaff.think(c, c.nation)
		c.save()
		_rebuild(), 46.0)


## 我方省份：部署正規軍、讓精英小隊移防
func _deploy(v: VBoxContainer) -> void:
	var c := campaign
	var at := sel
	_label(v, Campaign.info(at).name + ("　前線" if c.is_border(at) else ""), 27)
	if not moving.is_empty():
		_label(v, "把一支%s調到哪裡？\n點一個我方省份，點別處取消。\n（選擇期間時間暫停）" % Campaign.FORCE_NAMES[moving.kind], 22, GOLD)
		return
	_label(v, "%s　日收入 %d%s" % [Campaign.WEATHER_NAMES[c.weather(at)], Campaign.info(at).value * 6, "　正在向%s進攻" % Campaign.info(c.orders[at]).name if c.orders[at] >= 0 else ""], 18, Color(0.8, 0.9, 0.96))
	for k in 3:
		if k == Campaign.Force.SEA and not Campaign.coastal(at):
			continue
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		v.add_child(h)
		_label(h, "%s %.1f" % [Campaign.FORCE_NAMES[k], c.forces[k][at]], 21).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var add := _button(h, "增援", BLUE, func() -> void:
			if c.reinforce(k, at):
				c.save()
				_rebuild(), 44.0)
		add.disabled = not c.can_reinforce(k, at)
		add.name = "Add_%d" % k
		var out := _button(h, "調出", GREY, func() -> void:
			moving = {"kind": k, "from": at}
			_rebuild(), 44.0)
		out.disabled = c.forces[k][at] < 1.0
		out.name = "Out_%d" % k
	var hold := c.posture[at] == 0
	_button(v, "指示：固守，不主動出擊" if hold else "指示：由參謀部決定攻守", GREY, func() -> void:
		c.posture[at] = 1 if hold else 0
		GeneralStaff.think(c, c.nation)
		_rebuild(), 42.0)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	v.add_child(grid)
	for q: int in [3, 0, 1, 2, 4, 5, 6]:
		if c.hired[q] == 0:
			continue
		var text := "調%s來" % unit_name(q)
		if not c.going[q].is_empty():
			text = "%s移防中 %d 時" % [unit_name(q), ceili(c.going[q].eta - c.clock)]
		elif c.bases[q] == at:
			text = "%s%s" % [unit_name(q), "整備 %d 時" % ceili(c.rested[q] - c.clock) if c.rested[q] > c.clock else "在此待命"]
		elif c.can_rebase(q, at):
			text = "調%s來（%d 時）" % [unit_name(q), ceili(Campaign.HOP_HOURS * c.hops(c.bases[q], at))]
		var b := _button(grid, text, Color("8a6a1e"), func() -> void:
			if c.rebase(q, at):
				c.save()
				_rebuild(), 42.0)
		b.add_theme_font_size_override("font_size", 18)
		b.disabled = not c.can_rebase(q, at)
		b.name = "Base_%d" % q


# ---------------------------------------------------------------- 編隊頁

const KIND_NAMES := ["戰鬥機", "戰鬥機", "戰鬥機", "", "打擊機", "艦載機"]


## 一列：名稱、狀態、右側的招募或升級鈕
func _hire_row(v: Node, text: String, color: Color, label: String, primary: bool, enabled: bool, action: Callable) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)
	_label(h, text, 20, color).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if label == "":
		return
	var b := _button(h, label, BLUE if primary else Color("8a6a1e"), func() -> void:
		if action.call():
			campaign.save()
			_rebuild(), 46.0)
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.custom_minimum_size.x = 128
	b.disabled = not enabled


## 編隊與招募：小隊、預警機、空中戰艦
func _page_units(v: VBoxContainer) -> void:
	var c := campaign
	var dim := Color(1, 1, 1, 0.6)
	for i: int in [0, 1, 2, 4, 5]:
		var who := "%s　%s" % [BattleSim.ALLY_FLIGHTS[i], KIND_NAMES[i]]
		if c.hired[i] == 0:
			_hire_row(v, who, dim, "招募 %d" % c.hire_cost(), true, c.can_hire(i), c.hire.bind(i))
		else:
			var top := c.gear[i] >= Campaign.GEAR_COST.size()
			var state: String = Campaign.GEAR_NAMES[c.gear[i]] if c.lost[i] == 0 else "缺 %d 架" % c.lost[i]
			_hire_row(v, "%s　%s" % [who, state], Color.WHITE if c.lost[i] == 0 else Hud.FOE, "" if top else "升級 %d" % Campaign.GEAR_COST[c.gear[i]], false, c.can_upgrade(i), c.upgrade.bind(i))
	var top_eye := c.awacs >= Campaign.AWACS_COST.size()
	_hire_row(v, "天眼　預警機" + ("　%d 級" % c.awacs if c.awacs > 0 else ""), Color.WHITE if c.awacs > 0 else dim,
		"" if top_eye else "%s %d" % ["升級" if c.awacs > 0 else "招募", Campaign.AWACS_COST[c.awacs]], c.awacs == 0, c.can_awacs(), c.hire_awacs)
	var top_ship := c.airship >= Campaign.AIRSHIP_COST.size()
	var fixing := c.airship > 0 and c.clock < c.airship_back
	_hire_row(v, "蒼穹號　空中戰艦" + ("　修理中" if fixing else ("　%d 級" % c.airship if c.airship > 0 else "")), Hud.FOE if fixing else (Color.WHITE if c.airship > 0 else dim),
		"" if top_ship else "%s %d" % ["升級" if c.airship > 0 else "建造", Campaign.AIRSHIP_COST[c.airship]], c.airship == 0, c.can_airship(), c.build_airship)
	_label(v, "打擊機：對地火力加倍、耐打。艦載機：要駐紮在有海軍的沿海省份，專剋軍艦。空中戰艦：緩緩飛入戰場，火力強大。", 18, Color(1, 1, 1, 0.7))


# ---------------------------------------------------------------- 外交頁

func _page_diplomacy(v: VBoxContainer) -> void:
	var c := campaign
	for o: Dictionary in c.offers:    # 別國的提議優先
		_label(v, Diplomacy.offer_text(o), 19, GOLD)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		v.add_child(h)
		for yes: bool in [true, false]:
			_button(h, "接受" if yes else "拒絕", Color("2a7d4f") if yes else GREY, func() -> void:
				Diplomacy.answer(c, o, yes)
				c.save()
				_after(), 44.0).name = "Offer_%s" % ("yes" if yes else "no")
	var n := c.owner[sel] if sel >= 0 else -1
	if n < 0 or n == c.nation:
		_label(v, "點地圖上的國家來交涉。\n紅＝交戰　綠＝同盟　灰＝中立", 18, Color(1, 1, 1, 0.7))
		for x in Campaign.NATIONS.size():
			if x != c.nation and not c.provinces(x).is_empty():
				_flag_row(v, x, "%s　%s　交情 %d" % [Campaign.NATIONS[x].short, Diplomacy.word(c, c.nation, x), roundi(c.relation[c.nation][x])], 20, _mood(x).lightened(0.35))
		return
	var who: Dictionary = Campaign.NATIONS[n]
	_flag_row(v, n, who.name, 27, who.color.lightened(0.25), 40.0)
	_label(v, "與我國：%s　交情 %d\n國力 %d　厭戰 %d%%" % [Diplomacy.word(c, c.nation, n), roundi(c.relation[c.nation][n]), roundi(c.strength(n)), roundi(c.weary[n])], 19)
	for x in Campaign.NATIONS.size():
		if x not in [n, c.nation] and not c.provinces(x).is_empty() and c.stance[n][x] != 0:
			_label(v, "對%s：%s" % [Campaign.NATIONS[x].short, Diplomacy.word(c, n, x)], 17, Color(1, 1, 1, 0.7))
	if reply != "":
		_label(v, reply, 20, GOLD)
	if c.clock < c.envoy_at:
		_label(v, "使節在路上，%d 小時後才能再出發。" % ceili(c.envoy_at - c.clock), 17, Color(1, 1, 1, 0.55))
	for what: String in ["gift", "truce", "pact", "joint", "war"]:
		if what == "joint" and c.stance[c.nation][n] != 1 or what == "truce" and not c.at_war(c.nation, n) or what in ["gift", "pact", "war"] and c.at_war(c.nation, n):
			continue
		var b := _button(v, Diplomacy.ACTS[what] + ("（%d）" % Diplomacy.GIFT if what == "gift" else ""), RED if what == "war" else BLUE, func() -> void:
			reply = Diplomacy.act(c, n, what)
			c.save()
			_paint()
			_rebuild(), 46.0)
		b.disabled = not Diplomacy.can_act(c, n, what)
		b.name = "Act_" + what


# ---------------------------------------------------------------- 日報頁

func _page_news(v: VBoxContainer) -> void:
	var c := campaign
	_label(v, "世界日報　第 %d 天" % c.day(), 25)
	var list := c.feed.duplicate()
	list.reverse()
	var shown := 0
	for f: Dictionary in list:
		if shown >= 11:
			break
		shown += 1
		_label(v, "%s%s" % ["■ " if f.big else "", f.text], 19 if f.big else 17, NewsDesk.COLORS.get(f.kind, Color.WHITE))


func _finale(v: VBoxContainer, own: int) -> void:
	var c := campaign
	if own == 0:
		_label(v, "國家滅亡", 40, Hud.FOE)
		_label(v, "撐了 %d 天。最後一座機場失守，ACE 隊與王國一同走入歷史。" % c.day(), 22)
		_gap(v)
		_button(v, "重新開始", BLUE, func() -> void:
			Campaign.erase()
			open(null))
		return
	_label(v, "稱霸世界", 40, GOLD)
	_label(v, "第 %d 天，%s控制了 %d 個省份，再也沒有國家能單獨對抗你。" % [c.day(), Campaign.NATIONS[c.nation].name, own], 22)
	_gap(v)
	_button(v, "繼續征服", BLUE, func() -> void:
		c.crowned = true
		c.save()
		open(c))
	_button(v, "開始新的戰役", GREY, func() -> void:
		Campaign.erase()
		open(null), 58.0)
