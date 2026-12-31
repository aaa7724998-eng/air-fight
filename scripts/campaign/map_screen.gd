class_name MapScreen
extends Control
## 世界地圖畫面：選國家、選目標、整備、升級。右側面板顯示國情與選中的省份。

signal attack_requested(province: int)
signal defend_requested
signal quick_requested

const PANEL_W := 410.0
const INK := Color(0.02, 0.04, 0.07, 0.94)
const GOLD := Color("ffc44d")

var campaign: Campaign          ## null = 還在選國家
var sel := -1                   ## 選中的省份；選國家時是國家編號
var _font: Font = load("res://assets/fonts/NotoSansTC-subset.ttf")
var _tex: Texture2D = load("res://assets/world/provinces.png")
var _ids: Image
var _pic := TextureRect.new()
var _mat := ShaderMaterial.new()
var _over := Control.new()      ## 名稱、航線、箭頭畫在地圖上層
var _side := PanelContainer.new()
var _map := Rect2()
var _t := 0.0
var muster := false             ## 正在看「編隊與招募」頁
var moving := {}                ## 正在調動的兵力：{"kind", "from"}，等玩家點目的地
var _fresh := {}                ## 剛易主的省份 -> 剩餘發亮秒數
var _known: Array[int] = []     ## 上次畫出來的歸屬，用來找出易主的省份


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
	_over.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_over.mouse_filter = MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_over)
	add_child(_over)
	var box := StyleBoxFlat.new()
	box.bg_color = INK
	box.border_color = Color(1, 1, 1, 0.12)
	box.border_width_left = 2
	box.content_margin_left = 20
	box.content_margin_right = 16
	box.content_margin_top = 14
	box.content_margin_bottom = 14
	_side.add_theme_stylebox_override("panel", box)
	add_child(_side)
	resized.connect(_layout)
	_layout()
	open(campaign)


## 換到某場戰役（或 null = 選國家），易主的省份會閃一下
func open(c: Campaign) -> void:
	campaign = c
	sel = -1
	moving = {}
	muster = false
	var now: Array[int] = []
	for i in WorldData.PROVINCES.size():
		now.append(c.owner[i] if c else WorldData.PROVINCES[i].nation)
	_fresh.clear()
	if _known.size() == now.size() and c:
		for i in now.size():
			if now[i] != _known[i]:
				_fresh[i] = 5.0
	_known = now
	if c == null:
		sel = 0
	elif not c.threat.is_empty():
		sel = c.threat.to
	_paint()
	_rebuild()


func _layout() -> void:
	var m := Hud.safe_margins(self)
	var w := PANEL_W + m.y - 28.0
	_side.position = Vector2(size.x - w, 0)
	_side.size = Vector2(w, size.y)
	var room := Vector2(size.x - w - (m.x - 28.0), size.y)
	var k := minf(room.x / WorldData.SIZE.x, room.y / WorldData.SIZE.y)
	var s := Vector2(WorldData.SIZE) * k
	_map = Rect2(Vector2(m.x - 28.0, 0) + (room - s) * 0.5, s)
	_pic.position = _map.position
	_pic.size = _map.size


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
	_over.queue_redraw()


## 更新各省顏色與發亮狀態
func _paint() -> void:
	var colors := PackedColorArray()
	var owners := PackedInt32Array()
	var glow := PackedFloat32Array()
	for i in 32:
		var n: int = _known[i] if i < _known.size() else 0
		colors.append(Campaign.NATIONS[n].color)
		owners.append(n)
		var g := 0.0
		if i < _known.size():
			if campaign == null:
				g = 2.0 if n == sel else 0.0
			elif i == sel:
				g = 2.0
			elif _fresh.has(i):
				g = 3.0
			elif campaign.can_attack(i):
				g = 1.0
		glow.append(g)
	_mat.set_shader_parameter("colors", colors)
	_mat.set_shader_parameter("owners", owners)
	_mat.set_shader_parameter("glow", glow)


# ---------------------------------------------------------------- 操作

func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		var i := province_at(ev.position)
		if not moving.is_empty():
			if i >= 0 and campaign.shift(moving.kind, moving.from, i):
				campaign.save()
				sel = i
			moving = {}
			_paint()
			_rebuild()
		elif i < 0 and campaign and campaign.threat.is_empty():      # 點海面取消選取
			sel = -1
			_paint()
			_rebuild()
		elif i >= 0:
			muster = false
			sel = i if campaign else int(WorldData.PROVINCES[i].nation)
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
		var p: Dictionary = WorldData.PROVINCES[i]
		var at := spot(i)
		var hot := campaign != null and campaign.can_attack(i)
		if p.capital:
			_star(at + Vector2(0, -18), 11.0, GOLD if p.nation == _known[i] else Color(0.75, 0.75, 0.75))
		elif p.landmark != "":
			_over.draw_colored_polygon([at + Vector2(0, -26), at + Vector2(8, -12), at + Vector2(-8, -12)], Color(1, 1, 1, 0.85))
		_text(at + Vector2(0, 6), p.name, 19 if p.capital else 17, Color.WHITE if i == sel or hot or campaign == null else Color(1, 1, 1, 0.82))
		if campaign and campaign.mine(i):            # 我方兵力與駐紮的精英
			var dim := moving.is_empty() or campaign.can_shift(moving.kind, moving.from, i)
			var kinds := [0, 1, 2] if Campaign.coastal(i) else [0, 2]
			for x in kinds.size():
				var k: int = kinds[x]
				var n := campaign.force(k, i)
				_text(at + Vector2((x - (kinds.size() - 1) * 0.5) * 32.0, 23), "%s%d" % [["陸", "海", "空"][k], n], 16, Color([Color("a8d08a"), Color("7fc4ff"), Color("ffffff")][k], (1.0 if n > 0 else 0.45) * (1.0 if dim else 0.3)))
			var here := range(Campaign.UNITS).filter(func(q: int) -> bool: return campaign.hired[q] == 1 and campaign.bases[q] == i)
			if not here.is_empty():
				_text(at + Vector2(0, -30 if p.capital or p.landmark != "" else -16), "、".join(here.map(func(q: int) -> String: return _unit(q))), 14, GOLD)
		if campaign and campaign.siege[i] > 0:       # 推進進度條
			var total := campaign.depth(i)
			for k in total:
				var bar := Rect2(at + Vector2((k - total * 0.5) * 12.0 + 1.0, 28), Vector2(10, 5))
				_over.draw_rect(bar.grow(1.0), Color(0, 0, 0, 0.6))
				_over.draw_rect(bar, Campaign.NATIONS[campaign.siege_by[i]].color.lightened(0.3) if k < campaign.siege[i] else Color(1, 1, 1, 0.25))
		if campaign and not campaign.mine(i):        # 駐軍小隊數
			var n := campaign.garrison[i]
			for k in n:
				_over.draw_rect(Rect2(at + Vector2((k - n * 0.5) * 9.0 + 1.0, 13), Vector2(7, 7)), Hud.FOE if hot else Color(1, 1, 1, 0.55))
	if campaign and not campaign.threat.is_empty():
		var a := spot(campaign.threat.from)
		var b := spot(campaign.threat.to)
		var dir := a.direction_to(b)
		var tip := b - dir * 18.0
		_over.draw_line(a, tip, Color(0, 0, 0, 0.6), 11.0)
		_over.draw_line(a, tip, Hud.FOE, 6.0)
		var head := a.lerp(tip, fmod(_t * 0.7, 1.0))
		_over.draw_circle(head, 6.0, Color.WHITE)
		_over.draw_colored_polygon([tip + dir * 16.0, tip + dir.orthogonal() * 12.0, tip - dir.orthogonal() * 12.0], Hud.FOE)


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


const BLUE := Color("1f7fb0")
const RED := Color("b0382c")
const GREY := Color(1, 1, 1, 0.12)


func _rebuild() -> void:
	for c in _side.get_children():
		c.name = "old"
		c.queue_free()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	_side.add_child(v)
	if campaign == null:
		_nation_panel(v)
	else:
		_state_panel(v)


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
	_label(v, n.name, 40, n.color.lightened(0.25))
	_label(v, "難度　%s" % n.hard, 24, GOLD)
	_label(v, n.desc, 22, Color(1, 1, 1, 0.88))
	var homes := WorldData.PROVINCES.filter(func(p: Dictionary) -> bool: return p.nation == sel)
	var value := 0
	for p: Dictionary in homes:
		value += p.value
	_label(v, "領土 %d 省　週收入 %d\n起始資金 %d" % [homes.size(), value * 6, n.funds], 22, Color(0.75, 0.87, 0.95))
	_label(v, "首都　%s" % homes.filter(func(p: Dictionary) -> bool: return p.capital)[0].name, 22, Color(0.75, 0.87, 0.95))
	_gap(v)
	_label(v, "點地圖上的國家來切換", 19, Color(1, 1, 1, 0.5))
	_button(v, "以%s開戰" % n.short, BLUE, _begin)
	if Campaign.has_save():
		_button(v, "繼續上次的戰役", GREY, func() -> void:
			var c := Campaign.load_save()
			if c:
				open(c), 60.0)
	_button(v, "單場出擊", GREY, func() -> void: quick_requested.emit(), 52.0)


func _begin() -> void:
	var c := Campaign.start(sel)
	c.save()
	open(c)


func _state_panel(v: VBoxContainer) -> void:
	var c := campaign
	var n: Dictionary = Campaign.NATIONS[c.nation]
	var own := c.provinces(c.nation).size()
	_label(v, "%s　第 %d 週" % [n.short, c.turn], 28, n.color.lightened(0.25))
	_label(v, "領土 %d/%d　資金 %d（+%d）" % [own, WorldData.PROVINCES.size(), c.funds, c.income(c.nation)], 21, Color(0.8, 0.9, 0.96))
	if not c.alive() or (own >= Campaign.HEGEMONY and not c.crowned):
		_finale(v, own)
		return
	_rule(v)
	var full := c.aces() == 4
	var roster := sel < 0 and c.threat.is_empty()      # 選了省份就把版面讓給省份資訊
	_label(v, "ACE 隊　全員到齊　不死王牌" if full else "ACE 隊　%d/4　再贏 %d 場有人歸隊" % [c.aces(), Campaign.ACE_WINS[c.aces()] - c.wins], 21, GOLD)
	if not full and roster:
		_label(v, "ACE 隊到齊後，就能招募其他小隊。", 19, Color(1, 1, 1, 0.6))
	if muster and roster:
		_muster(v)
		return
	if roster and full:
		_button(v, "編隊與招募", BLUE, func() -> void:
			muster = true
			_rebuild(), 54.0)
	_rule(v)
	if not c.threat.is_empty():
		_threat(v)
	elif sel >= 0:
		_province(v)
	else:
		_label(v, "預備隊 %d　本週還能調動 %d 次\n點我方省份部署陸海空軍、讓精英移防。" % [c.reserve, c.shifts], 20, Color(0.8, 0.9, 0.96))
		_label(v, "點閃爍的敵國省份來擬定作戰。\n一階段一階段推進，全部攻破就能拿下。", 21, Color(1, 1, 1, 0.75))
	_gap(v)
	for s: String in c.news.slice(-5) if sel < 0 else ([] if c.mine(sel) else c.news.slice(-2)):
		_label(v, s, 18, Color(1, 1, 1, 0.62))
	if c.threat.is_empty():
		_button(v, "整備一週（+%d）" % (c.income(c.nation) * 3 / 2), GREY, func() -> void:
			c.rest()
			c.end_turn()
			c.save()
			open(c), 58.0)
	_button(v, "回到選國畫面", Color(1, 1, 1, 0.06), func() -> void: open(null), 44.0)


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


const KIND_NAMES := ["戰鬥機", "戰鬥機", "戰鬥機", "", "打擊機", "艦載機"]


## 編隊與招募：小隊、預警機、空中戰艦
func _muster(v: VBoxContainer) -> void:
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
	var fixing := c.airship > 0 and c.turn < c.airship_back
	_hire_row(v, "蒼穹號　空中戰艦" + ("　修理中" if fixing else ("　%d 級" % c.airship if c.airship > 0 else "")), Hud.FOE if fixing else (Color.WHITE if c.airship > 0 else dim),
		"" if top_ship else "%s %d" % ["升級" if c.airship > 0 else "建造", Campaign.AIRSHIP_COST[c.airship]], c.airship == 0, c.can_airship(), c.build_airship)
	_label(v, "打擊機：對地火力加倍、耐打。艦載機：要駐紮在有海軍的沿海省份，專剋軍艦。空中戰艦：緩緩飛入戰場，火力強大。", 18, Color(1, 1, 1, 0.7))
	_gap(v)
	_button(v, "返回", GREY, func() -> void:
		muster = false
		_rebuild(), 56.0)


func _threat(v: VBoxContainer) -> void:
	var c := campaign
	var foe: Dictionary = Campaign.NATIONS[c.owner[c.threat.from]]
	_label(v, "%s遭到攻擊！" % Campaign.info(c.threat.to).name, 28, Hud.FOE)
	_label(v, "%s派出 %d 個小隊，從%s來犯。" % [foe.short, c.threat.squads, Campaign.info(c.threat.from).name], 21)
	var seen := c.defend_mission().shadow_text()
	_label(v, "%s：%s。" % [c.defend_mission().title(), c.defend_mission().help()], 20, GOLD)
	if seen != "":
		_label(v, "確認 %s！" % seen, 21, GOLD)
	var near := range(Campaign.SQUADS).filter(func(q: int) -> bool: return c.ready(q, c.threat.to))
	_label(v, "守軍　陸 %d　海 %d　空 %d\n趕得到的精英：%s" % [c.force(0, c.threat.to), c.force(1, c.threat.to), c.force(2, c.threat.to),
		"沒有" if near.is_empty() else "、".join(near.map(func(q: int) -> String: return BattleSim.ALLY_FLIGHTS[q]))], 20, Color.WHITE if not near.is_empty() else Hud.FOE)
	var go := _button(v, "出擊攔截", RED, func() -> void: defend_requested.emit())
	go.disabled = near.is_empty()
	_button(v, "交給守軍（守住機率 %d%%）" % roundi(c.ground_odds() * 100), GREY, ground_defence, 54.0)


func ground_defence() -> void:
	campaign.defend_by_ground()
	campaign.save()
	open(campaign)


func _province(v: VBoxContainer) -> void:
	var c := campaign
	var p := Campaign.info(sel)
	var who: Dictionary = Campaign.NATIONS[c.owner[sel]]
	_label(v, p.name + ("　首都" if p.capital else ("　" + p.landmark if p.landmark != "" else "")), 28)
	_label(v, "%s　%s　週收入 %d" % [who.short, ["溫帶", "沙漠", "寒帶"][p.climate], p.value * 6], 21, who.color.lightened(0.25))
	if c.mine(sel):
		_deploy(v)
		return
	var m := c.attack_mission(sel)
	_label(v, "推進 %d/%d　下一階段：%s　%s\n駐軍 %d 隊　%s、%s飛行員\n防空飛彈 %d　防空砲 %d" % [m.stage, c.depth(sel), m.title(), Theater.STYLE_NAMES[m.style], m.seen("cap") + m.seen("reserve"), Mission.TIERS[m.tier][0], m.pilots(), m.seen("sam"), m.seen("aaa")], 21)
	if c.strain[c.owner[sel]] > 5.0:
		_label(v, "%s空軍耗損嚴重，補充變慢 %d%%" % [who.short, roundi(c.weakness(c.owner[sel]) * 100.0)], 19, Hud.GOOD)
	if m.shadow_text() != "":
		_label(v, "確認 %s" % m.shadow_text(), 21, Hud.FOE)
	if p.capital and p.nation == c.owner[sel]:
		_label(v, "攻下首都，接壤的省份會軍心動搖，各讓出一個階段。", 19, GOLD)
	_label(v, "敵方正規軍　陸 %d　海 %d　空 %d" % [c.force(0, sel), c.force(1, sel), c.force(2, sel)], 19, Color(1, 1, 1, 0.75))
	if c.can_attack(sel):
		var target := sel
		var near := range(Campaign.SQUADS).filter(func(q: int) -> bool: return c.ready(q, target))
		_label(v, "航程內的精英：%s" % ("沒有，先讓他們移防到附近" if near.is_empty() else "、".join(near.map(func(q: int) -> String: return BattleSim.ALLY_FLIGHTS[q]))), 19, Color(0.8, 0.9, 0.96) if not near.is_empty() else Hud.FOE)
		_button(v, "擬定作戰", RED, func() -> void: attack_requested.emit(target)).disabled = near.is_empty()
	else:
		_label(v, "沒有和我方領土相鄰，還打不到。", 20, Color(1, 1, 1, 0.55))


## 我方省份：部署正規軍、讓精英小隊移防
func _deploy(v: VBoxContainer) -> void:
	var c := campaign
	var at := sel
	if not moving.is_empty():
		_label(v, "把一支%s調到哪裡？\n點一個我方省份，點別處取消。" % Campaign.FORCE_NAMES[moving.kind], 24, GOLD)
		return
	_label(v, "預備隊 %d　本週還能調動 %d 次%s" % [c.reserve, c.shifts, "　前線" if c.is_border(at) else ""], 19, Color(0.8, 0.9, 0.96))
	for k in 3:
		if k == Campaign.Force.SEA and not Campaign.coastal(at):
			continue
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		v.add_child(h)
		_label(h, "%s %d" % [Campaign.FORCE_NAMES[k], c.force(k, at)], 23).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var add := _button(h, "增援", BLUE, func() -> void:
			if c.reinforce(k, at):
				c.save()
				_rebuild(), 46.0)
		add.disabled = not c.can_reinforce(k, at)
		add.name = "Add_%d" % k
		var out := _button(h, "調出", GREY, func() -> void:
			moving = {"kind": k, "from": at}
			_rebuild(), 46.0)
		out.disabled = c.shifts <= 0 or c.force(k, at) <= 0
		out.name = "Out_%d" % k
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	v.add_child(grid)
	for q: int in [3, 0, 1, 2, 4, 5, 6]:
		if c.hired[q] == 0:
			continue
		var text := "%s在此" % _unit(q) if c.bases[q] == at else ("%s已移防" if c.moved[q] == c.turn else "調%s來") % _unit(q)
		var b := _button(grid, text, Color("8a6a1e"), func() -> void:
			if c.rebase(q, at):
				c.save()
				_rebuild(), 44.0)
		b.disabled = not c.can_rebase(q, at)
		b.name = "Base_%d" % q


static func _unit(q: int) -> String:
	return "蒼穹號" if q == Campaign.AIRSHIP else BattleSim.ALLY_FLIGHTS[q]


func _finale(v: VBoxContainer, own: int) -> void:
	var c := campaign
	_rule(v)
	if own == 0:
		_label(v, "國家滅亡", 40, Hud.FOE)
		_label(v, "撐了 %d 週。最後一座機場失守，聯隊各自飛向流亡。" % c.turn, 22)
		_gap(v)
		_button(v, "重新開始", BLUE, func() -> void:
			Campaign.erase()
			open(null))
		return
	_label(v, "稱霸世界", 40, GOLD)
	_label(v, "第 %d 週，%s控制了 %d 個省份，再也沒有國家能單獨對抗你。" % [c.turn, Campaign.NATIONS[c.nation].name, own], 22)
	_gap(v)
	_button(v, "繼續征服", BLUE, func() -> void:
		c.crowned = true
		c.save()
		open(c))
	_button(v, "開始新的戰役", GREY, func() -> void:
		Campaign.erase()
		open(null), 58.0)
