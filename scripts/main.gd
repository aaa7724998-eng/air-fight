extends Node3D
## 流程控制：世界地圖 → 作戰計劃 → 戰鬥 → 結算 → 領土轉移。

const STEP := 1.0 / 60.0
const INTRO := [
	"沉穩可靠。隊長從不抗命，會把隊員一個個帶回來。",
	"火力兇猛。隊長不愛護航也不愛撤退，可能抗命。",
	"面面俱到。隊長顧人，什麼任務都能扛。",
	"轉得最緊、最會閃，被打下來也一定生還。燕子駕駛世界唯一的空優機「夜燕」。",
	"打擊機。耐打，對地飛彈是別隊的兩倍，但空戰不拿手。",
	"艦載機。從艦隊起飛，打軍艦特別痛，只能到沿海作戰。",
]
const ROLES := [["攻擊", Squad.Order.AUTO], ["掩護", Squad.Order.ESCORT], ["待命", Squad.Order.HOLD], ["留守", Squad.Order.NONE]]

var sim: BattleSim
var radio: RadioDirector
var view: BattleView
var hud: Hud
var sfx := Sfx.new()
var music := Music.new()
var battle_seed := -1          ## 測試時可指定
var show_brief := false         ## 測試時也要播簡報
var level := -1                ## 測試時可指定敵情強度 0~2
var mission: Mission
var copilot := true             ## 玩家是燕子的副駕，指揮由 AI 接手；false = 舊的指揮官模式（測試用）
var campaign: Campaign          ## null = 單場出擊
var _pod: PodView             ## 導引莢艙的熱影像
var _down_t := 0.0             ## 副駕跳傘後經過的秒數
var target := -1               ## 正在進攻的省份
var map: MapScreen
var _world: World
var _weather: Weather
var _land := ""                ## 目前的地形，換戰場才重建
var roles: Array = [Squad.Order.AUTO, Squad.Order.AUTO, Squad.Order.NONE, Squad.Order.AUTO, Squad.Order.NONE, Squad.Order.NONE]
var _ui := CanvasLayer.new()
var _panel: Control
var _acc := 0.0
var _end_t := 0.0
var _paused := false
var _cam_mode := 0             ## 換場後保留鏡頭模式


func _ready() -> void:
	get_tree().quit_on_go_back = false
	add_child(sfx)
	add_child(music)
	_load_settings()
	add_child(_ui)
	_scout()
	_new_battle()
	_show_map(null)


func _load_settings() -> void:
	var c := ConfigFile.new()
	if c.load(Music.SETTINGS) == OK:
		Mission.crowd_setting = c.get_value("battle", "crowd", 12)


func _next_crowd() -> void:
	var at := Mission.CROWDS.find(Mission.crowd_setting)
	Mission.crowd_setting = Mission.CROWDS[(at + 1) % Mission.CROWDS.size()]
	var c := ConfigFile.new()
	c.load(Music.SETTINGS)
	c.set_value("battle", "crowd", Mission.crowd_setting)
	c.save(Music.SETTINGS)


## 地圖、一般空戰、強敵當前各一首
func _pick_music(on_map: bool) -> void:
	if on_map or _panel and not _paused:
		music.want("map")
		return
	var danger := sim.airship(1) != null or sim.mission.defend and sim.front < 50.0 \
		or sim.squads.any(func(q: Squad) -> bool: return q.team == 1 and not q.hidden and q.members[0].shadow > 0 and q.members[0].shadow < 100 and not q.active().is_empty())
	music.want("peril" if danger else "battle")


## 取得一份新的敵情
func _scout() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = battle_seed if battle_seed >= 0 else randi()
	mission = Mission.generate(rng, level if level >= 0 else [0, 0, 1, 1, 2][rng.randi() % 5])
	if battle_seed < 0:             # 單場出擊：隨機挑一個省份的戰場
		mission.place = Theater.any_place(rng)
		mission.kind = Theater.kind(mission.place)
		mission.base_name = Campaign.info(mission.place).name
		mission.climate = Campaign.info(mission.place).climate
		mission.allies = Mission.crowd_setting
		mission.foes = Mission.crowd_setting
		mission.fleet = 3
		mission.tanks = 12
		mission.crowd = Mission.crowd_setting
		mission.surprise(rng, true)
		mission.muddle(rng)
		mission.weather = ["clear", "cloud", "rain", "storm", "fog"][rng.randi() % 5]
		mission.night = rng.randf() < 0.25
		mission.boss = [-1, -1, 0, 2, 3, 4, 5][rng.randi() % 7]
		mission.airship = 1
		if copilot:
			mission.entry = Vector2.from_angle(rng.randf() * TAU)
			mission.stage = 1
			mission.cap = 2
			mission.reserve = 1


func _new_battle() -> void:
	if view:
		view.queue_free()
		hud.queue_free()
		sim.dispose()
	var land := "%d/%d/%s/%d/%s/%s" % [mission.place, mission.climate, mission.style, mission.stage, mission.weather, mission.night]
	if land != _land:
		_land = land
		Terrain.prepare(mission.place, mission.style, mission.stage)
		Terrain.make_clouds(mission.place + mission.stage * 31, mission.weather)
		if _world:
			_world.queue_free()
		_world = World.new(mission.climate)
		add_child(_world)
		if _weather:
			_weather.queue_free()
		_weather = Weather.new(_world)
		_weather.sfx = sfx
		add_child(_weather)
		_weather.set_weather("cloudy" if mission.weather == "cloud" else mission.weather, 1.0, true)
		_weather.set_night(1.0 if mission.night else 0.0, true)
	sim = BattleSim.new(battle_seed if battle_seed >= 0 else randi(), mission, roles)
	if copilot:
		roles[BattleSim.ACE_SQUAD] = Squad.Order.AUTO if roles[BattleSim.ACE_SQUAD] == Squad.Order.NONE else roles[BattleSim.ACE_SQUAD]
		sim.board(campaign.kit if campaign else [1, 1, 1, 1])
	_down_t = 0.0
	radio = RadioDirector.new(sim)
	view = BattleView.new()
	add_child(view)
	view.setup(sim, sfx)
	view.night = 1.0 if mission.night else 0.0
	if copilot and _pod == null:
		_pod = PodView.new()
		_ui.add_child(_pod)
		_ui.move_child(_pod, 0)
	hud = CopilotHud.new() if copilot else Hud.new()
	if copilot:
		(hud as CopilotHud).teach = battle_seed < 0 and (campaign == null or campaign.log_seat.sorties < 2)
	_ui.add_child(hud)
	hud.setup(sim, view)
	if copilot and _cam_mode == CameraRig.Mode.DIRECTOR:
		_cam_mode = CameraRig.Mode.COCKPIT
	view.rig.set_mode(_cam_mode)
	hud.mode_changed.connect(func(m: int) -> void:
		_cam_mode = m
		view.rig.set_mode(m))
	hud.hide()
	radio.line_started.connect(func(who: String, nick: String, persona: String, text: String, dur: float) -> void:
		hud.say(who, nick, persona, text, dur)
		sfx.radio(dur))
	hud.command_given.connect(func(cmd: int, squad: Squad, aim: Object) -> void:
		if sim.command(cmd, squad, aim):
			sfx.play("order", -4.0))
	hud.divert_requested.connect(func(squad: Squad) -> void:
		if sim.divert(squad):
			sfx.play("order", -4.0))
	hud.request_answered.connect(func(squad: Squad) -> void:
		if sim.answer_request(squad):
			sfx.play("order", -4.0))
	hud.support_requested.connect(func(kind: int) -> void:
		if sim.call_support(kind):
			sfx.play("order", -4.0))
	hud.follow_requested.connect(view.rig.set_follow)
	hud.pause_requested.connect(_show_pause)
	_acc = 0.0
	_end_t = 0.0


func _exit_tree() -> void:
	sim.dispose()


func _process(real: float) -> void:
	real = minf(real, 0.1)
	var on_map := map != null and map.visible
	_pick_music(on_map)
	get_viewport().disable_3d = on_map          # 看地圖時不用畫 3D，省電
	if on_map:
		return
	if _paused or _panel:
		if not _paused:
			view.render(0.0, real, 1.0)
		return
	var dt := real * view.rig.pace()
	if copilot and not sim.seat.flying() and sim.result == BattleSim.Result.ONGOING:
		_down_t += real
		if _down_t > 3.5:              # 我們跳傘了：剩下的由別隊打完，快轉帶過
			hud.show_toast("你和燕子跳傘獲救，聯隊繼續作戰……")
			for i in 40:
				if sim.result == BattleSim.Result.ONGOING:
					sim.step(STEP)
					for e in sim.drain():
						view.handle(e)
						hud.handle(e)
	if sim.result == BattleSim.Result.ONGOING:
		_acc += dt
		_acc = minf(_acc, STEP * 3.0)       # 卡頓後最多補三步，寧可慢一點也不要越補越卡
		while _acc >= STEP:
			_acc -= STEP
			sim.step(STEP)
			for e in sim.drain():
				radio.handle(e)
				view.handle(e)
				hud.handle(e)
			if sim.result != BattleSim.Result.ONGOING:
				_acc = STEP
				break
	else:
		_end_t += real
		if (_end_t > 3.0 and radio.idle()) or _end_t > 14.0:
			_show_result()
			return
	var a := clampf(_acc / STEP, 0.0, 1.0)
	radio.update(real)
	_weather.cockpit = view.rig.in_cockpit()
	if _pod:
		_pod.strength = move_toward(_pod.strength, 1.0 if view.rig.shot == CameraRig.Shot.POD else 0.0, real * 6.0)
	view.render(dt, real, a)
	hud.tick(real, a)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if map and map.visible and map.campaign:      # 在世界地圖上離開：先存檔，回來時停在原地
			map.campaign.save()
			map.pause()
		if _paused and what == NOTIFICATION_WM_GO_BACK_REQUEST:
			_close_panel()
		elif _panel == null and hud and hud.visible:
			_show_pause()
		elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
			get_tree().quit()


# ---------------------------------------------------------------- 選單

func _open_panel(shade: float) -> VBoxContainer:
	if _pod:
		_pod.strength = 0.0
	for card in get_tree().get_nodes_in_group("boss_card"):      # 離開戰場時，王牌名牌不要留在別的畫面上
		card.queue_free()
	_close_panel()
	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.04, 0.08, shade)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(bg)
	_panel = bg
	hud.hide()
	if map:
		map.hide()
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.add_child(c)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	c.add_child(v)
	return v


func _close_panel() -> void:
	if _panel:
		_panel.queue_free()
		_panel = null
	_paused = false
	hud.show()


func _label(parent: Node, text: String, sz: int, color := Color.WHITE, width := 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", color)
	if width > 0.0:
		l.custom_minimum_size.x = width
	else:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l


func _button(parent: Node, text: String, action: Callable, primary := true) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(300, 84)
	b.add_theme_font_size_override("font_size", 32)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var s := StyleBoxFlat.new()
		s.bg_color = Color("1f7fb0") if primary else Color(1, 1, 1, 0.12)
		if state == "pressed":
			s.bg_color = s.bg_color.darkened(0.3)
		s.set_corner_radius_all(8)
		b.add_theme_stylebox_override(state, s)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _row(parent: Node) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 24)
	parent.add_child(h)
	return h


## 作戰計劃要列出的小隊：ACE 隊排第一，還沒招募的不列
func _lineup() -> Array:
	return [3, 0, 1, 2, 4, 5].filter(func(i: int) -> bool: return campaign == null or campaign.ready(i, mission.place))


## 已招募但這場去不了的小隊，一行說明原因
func _absent() -> String:
	var out := []
	if campaign:
		for i in Campaign.SQUADS:
			if campaign.hired[i] == 1 and not campaign.ready(i, mission.place):
				out.append("%s（%s）" % [BattleSim.ALLY_FLIGHTS[i], "缺 %d 架" % campaign.lost[i] if campaign.lost[i] > 0 else campaign.why_not(i, mission.place)])
	return "、".join(out)


## 作戰計劃：看敵情、分配任務、決定打不打
func _show_briefing() -> void:
	var v := _open_panel(0.72)
	var tight := _lineup().size() > 3       # 小隊多時縮排版，才放得進一個畫面
	v.add_theme_constant_override("separation", 4 if tight else 12)
	var step := "（第 %d/%d 階段）" % [mission.stage + 1, campaign.depth(target)] if campaign and not mission.defend else ""
	_label(v, "%s：%s%s" % [mission.base_name, mission.title(), step], 34 if tight else 44)
	_label(v, mission.help(), 20 if tight else 23, WARN_TEXT)
	var tier: String = Mission.TIERS[mission.tier][0]
	if mission.defend:
		_label(v, "敵情　%s來犯 %d 隊、後續 %d 波　%s、%s飛行員　撐過 %d 秒或打退所有波次就算守住，防線歸零就失守" % [mission.foe, mission.seen("cap"), mission.seen("reserve"), tier, mission.pilots(),
			BattleSim.DEFEND_TIME], 20 if tight else 24, Color(0.8, 0.88, 0.94))
	else:
		_label(v, "敵情　空中巡邏 %d 隊　待命增援 %d 隊　%s、%s飛行員　防空飛彈 %d 座　防空砲 %d 座" % [mission.seen("cap"), mission.seen("reserve"), tier,
			mission.pilots(), mission.seen("sam"), mission.seen("aaa")], 20 if tight else 24, Color(0.8, 0.88, 0.94))
	if mission.boss >= 0:
		_label(v, "敵方王牌「%s」出陣：%s" % [Campaign.BOSSES[mission.boss].nick, Campaign.BOSSES[mission.boss].desc], 23, WARN_TEXT)
	if mission.shadow_text() != "":
		_label(v, "警告　確認 %s%s" % [mission.shadow_text(), "　SHADOW 22 實力僅次於燕子" if Mission.TOP_SHADOW in mission.shadows else ""], 25, Hud.FOE)
	if not tight and mission.reserve > 0 and mission.kind not in [Theater.Kind.AIRFIELD, Theater.Kind.FLEET]:
		_label(v, "敵方增援會從戰場外陸續趕到", 21, Color(1, 1, 1, 0.6))
	for i in _lineup():
		var h := _row(v)
		h.alignment = BoxContainer.ALIGNMENT_BEGIN
		h.add_theme_constant_override("separation", 10)
		_label(h, BattleSim.ALLY_FLIGHTS[i], 25 if tight else 32, Hud.ALLY, 84)
		var col := VBoxContainer.new()
		col.custom_minimum_size.x = 500
		col.add_theme_constant_override("separation", 0)
		h.add_child(col)
		var names := _row(col)
		names.alignment = BoxContainer.ALIGNMENT_BEGIN
		names.add_theme_constant_override("separation", 14)
		for p: Dictionary in BattleSim.ROSTER[i].slice(0, mission.aces if i == BattleSim.ACE_SQUAD else 4):
			_label(names, p.nick, 23, Hud.ALLY)
		_label(names, "戰力 %d" % mission.squad_power(i), 21, Color(1, 1, 1, 0.6))
		if not tight:
			_label(col, INTRO[i], 20, Color(1, 1, 1, 0.75), 500)
		for d: Array in ROLES:
			var b := _button(h, d[0], func() -> void:
				if d[1] != Squad.Order.NONE and roles[i] == Squad.Order.NONE and roles.filter(func(o: int) -> bool: return o != Squad.Order.NONE).size() >= BattleSim.MAX_SORTIE:
					return            # 最多四隊同時出擊，要先讓別隊留守
				roles[i] = d[1]
				_show_briefing(), roles[i] == d[1])
			b.custom_minimum_size = Vector2(142, 44 if tight else 66)
			b.add_theme_font_size_override("font_size", 21 if tight else 25)
			b.name = "Role_%d_%d" % [i, d[1]]
			var grounded := campaign != null and not campaign.ready(i, mission.place)
			b.disabled = d[1] != Squad.Order.NONE and grounded
			if b.disabled:
				b.modulate.a = 0.35
	var notes := []
	if tight:
		notes.append("一場最多 %d 隊出擊" % BattleSim.MAX_SORTIE)
	if mission.airship > 0:
		notes.append("空中戰艦蒼穹號 %d 級隨隊" % mission.airship)
	if mission.awacs > 0:
		notes.append("預警機天眼 %d 級" % mission.awacs)
	notes.append(Campaign.WEATHER_NAMES[mission.weather] + ("、夜間" if mission.night else ""))
	notes.append("情報可信度 %d%%" % roundi(mission.trust() * 100.0))
	notes.append("空中支援 %d 次" % mission.support)
	if mission.allies + mission.foes > 0:
		notes.append("正規戰機 我方 %d、敵方 %d" % [mission.allies, mission.foes])
	if mission.kind == Theater.Kind.PUSH:
		notes.append("我方戰車 %d" % mission.tanks)
	if mission.fortify > 0:
		notes.append("陸軍加固防線")
	elif mission.fleet > 0 and not mission.defend:
		notes.append("艦隊先行砲擊")
	_label(v, "　".join(notes), 20, Color(0.8, 0.88, 0.94))
	if _absent() != "":
		_label(v, "無法出擊：" + _absent(), 18, Color(Hud.FOE, 0.9))
	var going := roles.any(func(o: int) -> bool: return o != Squad.Order.NONE)
	var p := mission.predict(roles)
	if not tight:
		_label(v, "軍力　我方 %d　對　敵方 %d" % [mission.our_power(roles), mission.enemy_power()], 26)
	var verdict := "沒有小隊出擊"
	if going:
		verdict = "預估成功率 %s　預估損失約 %.0f 架" % ["不到 5%" if p < 0.05 else "約 %d%%" % mini(95, roundi(p * 20.0) * 5), mission.predict_loss(roles)]
	_label(v, verdict, 30, Hud.GOOD if p > 0.65 else (WARN_TEXT if p > 0.35 else Hud.FOE))
	var foot := _row(v)
	foot.add_theme_constant_override("separation", 24)
	if campaign:
		_button(foot, "返回地圖", _show_map.bind(campaign), false)
	else:
		_button(foot, "回到世界地圖", _show_map.bind(null), false)
		_button(foot, "放棄，換下一個目標", func() -> void:
			_scout()
			_show_briefing(), false)
	var go := _button(foot, "執行計劃", _brief)
	go.disabled = not going
	if tight:
		for c: Button in foot.get_children():
			c.custom_minimum_size.y = 64


## 陣前簡報，講完才起飛。測試時（battle_seed >= 0）直接開打
func _brief() -> void:
	_new_battle()
	_close_panel()
	if battle_seed >= 0 and not show_brief:
		return
	hud.hide()
	var b := BriefScreen.new(mission, roles)
	b.op = sim.op
	b.sfx = sfx
	_ui.add_child(b)
	_panel = b
	b.finished.connect(_close_panel)


const WARN_TEXT := Color("ffc44d")


func _show_pause() -> void:
	var v := _open_panel(0.7)
	_paused = true
	_label(v, "暫停", 48)
	_button(v, "繼續", _close_panel)
	_button(v, "音樂：%s" % ("開" if Music.enabled else "關"), func() -> void:
		music.toggle()
		_show_pause(), false)
	_button(v, "戰場規模：%s（下一場生效）" % Mission.CROWD_NAMES[Mission.CROWDS.find(Mission.crowd_setting)], func() -> void:
		_next_crowd()
		_show_pause(), false)
	var mute := AudioServer.is_bus_mute(0)
	_button(v, "開啟聲音" if mute else "關閉聲音", func() -> void:
		AudioServer.set_bus_mute(0, not mute)
		_show_pause(), false)
	_button(v, "放棄這場，回到世界地圖" if campaign else "放棄這場，回到作戰計劃", _next_mission, false)


## 中途放棄：戰役裡算這場打輸，已經掉的飛機照算
func _next_mission() -> void:
	if campaign:
		_settle(false)
		_show_map(campaign)
		return
	if copilot:
		_show_map(null)
		return
	_scout()
	_new_battle()
	_show_briefing()


# ---------------------------------------------------------------- 世界地圖

func _show_map(c: Campaign) -> void:
	_close_panel()
	hud.hide()
	campaign = c
	if map == null:
		map = MapScreen.new()
		map.copilot = copilot
		if campaign:
			campaign.seated = copilot
		map.campaign = c
		_ui.add_child(map)
		map.attack_requested.connect(func(i: int) -> void:
			campaign = map.campaign
			target = i
			_plan(campaign.attack_mission(i)))
		map.defend_requested.connect(func() -> void:
			campaign = map.campaign
			target = -1
			_plan(campaign.defend_mission()))
		map.evac_requested.connect(func() -> void:
			campaign = map.campaign
			target = -1
			_plan(campaign.evac_mission()))
		map.sortie_requested.connect(_scramble)
		map.quick_requested.connect(func() -> void:
			campaign = null
			_scout()
			if copilot:
				roles = [Squad.Order.AUTO, Squad.Order.NONE, Squad.Order.NONE, Squad.Order.AUTO, Squad.Order.AUTO, Squad.Order.NONE]
				_brief()
				return
			_show_briefing())
	else:
		if c:
			c.seated = copilot
		map.open(c)
	map.show()


## 副駕：總部已經決定去哪裡、帶誰，直接進簡報
func _scramble() -> void:
	campaign = map.campaign
	campaign.seated = true
	var o: Dictionary = campaign.sortie
	target = o.at if o.kind == "attack" else -1
	for a: Dictionary in campaign.alerts:
		if o.kind != "attack" and a.to == o.at:
			campaign.threat = a
	mission = campaign.attack_mission(o.at) if o.kind == "attack" else (campaign.evac_mission() if o.kind == "evac" else campaign.defend_mission())
	for a: Dictionary in campaign.alerts:
		if a.to != mission.place and mission.other_front.is_empty():
			mission.other_front = {"to": a.to, "name": Campaign.info(a.to).name}
	mission.gears = campaign.gears()
	roles = HighCommand.team(campaign, o.at, mission)
	map.hide()
	_brief()


## 這場副駕賺到的功勳
func _merit(won: bool) -> int:
	return sim.score.kills * 4 + sim.score.ground * 4 + sim.score.dodges * 2 + sim.score.asks * 8 + sim.op.at * 6 + (30 if won else 0)


func _plan(m: Mission) -> void:
	mission = m
	for a: Dictionary in campaign.alerts:      # 別的省份同時告急：戰鬥中可以分兵去救
		if a.to != m.place and m.other_front.is_empty():
			m.other_front = {"to": a.to, "name": Campaign.info(a.to).name}
	mission.gears = campaign.gears()
	while roles.filter(func(o: int) -> bool: return o != Squad.Order.NONE).size() > BattleSim.MAX_SORTIE:
		roles[roles.rfind(roles.filter(func(o: int) -> bool: return o != Squad.Order.NONE)[-1])] = Squad.Order.NONE
	for i in roles.size():
		if not campaign.ready(i, m.place):
			roles[i] = Squad.Order.NONE
		elif roles[i] in [Squad.Order.AIR, Squad.Order.STRIKE]:
			roles[i] = Squad.Order.AUTO
	if roles.count(Squad.Order.NONE) == roles.size() and campaign.ready(BattleSim.ACE_SQUAD, m.place):
		roles[BattleSim.ACE_SQUAD] = Squad.Order.AUTO
	_show_briefing()


## 把戰果記進戰役：領土轉移、損失，然後其他國家行動
func _settle(won: bool) -> void:
	var losses := [0, 0, 0, 0, 0, 0]
	var regular := [0, 0]           # 雙方正規空軍的損失
	var downed := 0
	for f in sim.fighters:
		if f.npc:
			regular[f.team] += int(f.fate in [Fighter.Fate.KIA, Fighter.Fate.EJECTED])
			continue
		if f.fate in [Fighter.Fate.KIA, Fighter.Fate.EJECTED]:
			if f.team == 0:
				losses[f.flight] += 1
			else:
				downed += 1
	if copilot:
		campaign.merit += _merit(won)
		campaign.log_seat.sorties += 1
		campaign.log_seat.wins += int(won)
		campaign.log_seat.hits += sim.score.hits
		campaign.log_seat.dodges += sim.score.dodges
	campaign.news.clear()
	var foe: int = campaign.owner[campaign.threat.from] if mission.defend else campaign.owner[target]
	campaign.wear(mission.place, regular, mission.tanks - sim.column_left() if mission.kind == Theater.Kind.PUSH else 0, won)
	var spot := {} if campaign.threat.is_empty() else campaign.threat.duplicate()
	if mission.kind == Theater.Kind.EVAC:
		campaign._take_losses(losses)
		campaign.retreat(spot.to, won)
	elif mission.defend:
		campaign.finish_defence(won, losses)
	else:
		campaign.finish_attack(target, won, downed, losses)
	for sq in sim.squads:
		if sq.members[0].shadow and sq.members.all(func(f: Fighter) -> bool: return f.fate in [Fighter.Fate.KIA, Fighter.Fate.EJECTED]):
			campaign.shadow_down(sq.members[0].shadow)
	campaign.spoils(sim.bounty, foe, downed, regular[1])
	for f in sim.fighters:
		if f.boss > 0 and f.fate in [Fighter.Fate.KIA, Fighter.Fate.EJECTED]:
			campaign.boss_down(mission.boss)
	if sim.diverted:                  # 戰鬥中派去支援別條戰線的小隊
		for a: Dictionary in campaign.alerts.duplicate():
			if a.to == mission.other_front.to:
				campaign.threat = a
				campaign.finish_defence(campaign.rng.randf() < 0.85, [], true)
	var ship := sim.airship()
	if ship and not ship.alive():
		campaign.airship_wrecked()
	campaign.after_sortie(range(roles.size()).filter(func(i: int) -> bool: return roles[i] != Squad.Order.NONE) + ([Campaign.AIRSHIP] if mission.airship > 0 else []))
	campaign.save()


## 打贏這場就能拿下省份
func _last_stage() -> bool:
	return mission.stage + 1 >= campaign.depth(target)


## 副駕的結算：只講你和燕子做了什麼
func _copilot_result(v: VBoxContainer, won: bool) -> void:
	var d: Dictionary = sim.score
	_label(v, "完成命令 %d/%d　用時 %d:%02d" % [mini(sim.op.at, sim.op.total()), sim.op.total(), int(sim.time) / 60, int(sim.time) % 60], 28)
	_label(v, "你：擊落 %d 架　摧毀 %d 個地面目標　擋下飛彈 %d 枚　回應燕子 %d 次" % [d.kills, d.ground, d.dodges, d.asks], 28, Hud.ALLY)
	_label(v, "燕子：擊落 %d 架%s" % [maxi(0, sim.seat.kills - d.kills), "，跳傘獲救" if sim.seat.fate == Fighter.Fate.EJECTED else "，平安落地"], 26)
	# 隊友開口，燕子只回答一個字
	var good := won and sim.seat.fate != Fighter.Fate.EJECTED
	_label(v, "雨傘：「燕子，今天後座的%s嗎？」　燕子：「%s」" % ["還行" if good else "很吵", "是。" if good or sim.seat.fate == Fighter.Fate.EJECTED else "不是。"], 26, Hud.ALLY)
	if campaign:
		if won and not mission.defend:
			_label(v, "%s併入我國領土" % mission.base_name if _last_stage() else "戰線向前推進：%s第 %d/%d 階段" % [mission.base_name, mission.stage + 1, campaign.depth(target)], 26, Hud.GOOD)
		_label(v, "功勳 +%d（累計 %d），可以在地圖的「座機」頁升級後座裝備" % [_merit(won), campaign.merit + _merit(won)], 24, WARN_TEXT)
		_button(_row(v), "回到世界地圖", func() -> void:
			_settle(won)
			_show_map(campaign))
	else:
		var h := _row(v)
		_button(h, "再飛一場", func() -> void:
			_close_panel()
			_scout()
			_brief())
		_button(h, "回到世界地圖", func() -> void: _show_map(null), false)


func _show_result() -> void:
	var v := _open_panel(0.78)
	v.add_theme_constant_override("separation", 14)
	var mine := sim.fighters.filter(func(f: Fighter) -> bool: return f.team == 0 and not f.npc)
	var count := func(fate: Fighter.Fate) -> int: return mine.filter(func(f: Fighter) -> bool: return f.fate == fate).size()
	var dead: int = count.call(Fighter.Fate.KIA)
	var lost: int = dead + count.call(Fighter.Fate.EJECTED)
	var won := sim.result == BattleSim.Result.WIN
	var title := "%s撤退成功" % mission.base_name if mission.kind == Theater.Kind.EVAC else "%s守住了" % mission.base_name if mission.defend else ("攻佔%s" if campaign and _last_stage() else "%s任務達成") % mission.base_name
	if sim.failure != "":
		title = sim.failure + "，任務失敗"
	elif sim.result == BattleSim.Result.DRAW:
		title = "燃料耗盡，任務失敗"
	elif sim.result == BattleSim.Result.LOSE:
		title = "防線崩潰，任務失敗" if mission.defend and sim.front <= 0.0 else "全隊撤離，任務失敗" if count.call(Fighter.Fate.WITHDRAWN) > 0 else "攻擊隊全數被擊落，任務失敗"
	_label(v, title, 50)
	if copilot:
		_copilot_result(v, won)
		return
	var downed := sim.fighters.filter(func(f: Fighter) -> bool: return f.team == 1 and f.fate in [Fighter.Fate.KIA, Fighter.Fate.EJECTED]).size()
	_label(v, "擊落敵機 %d" % downed if mission.defend else "摧毀目標 %d/%d　擊落敵機 %d" % [sim.base_total() - sim.base_left(), sim.base_total(), downed], 26, Color(0.8, 0.88, 0.94))
	_label(v, "損失 %d 架（出擊前預估 %.0f 架）" % [lost, mission.predict_loss(roles)], 32, Hud.GOOD if lost == 0 else WARN_TEXT)
	var shot := sim.fighters.filter(func(f: Fighter) -> bool: return f.team == 1 and f.fate in [Fighter.Fate.KIA, Fighter.Fate.EJECTED]).size()
	_label(v, "戰果獎金 +%d%s" % [sim.bounty, "　敵國損失 %d 架，補充會變慢" % shot if campaign and shot > 0 else ""], 26, Hud.GOOD)
	var cols := _row(v)
	cols.add_theme_constant_override("separation", 40)
	for sq in sim.squads:
		if sq.team != 0 or sq.index >= BattleSim.REGULAR:
			continue
		var col := VBoxContainer.new()
		cols.add_child(col)
		_label(col, "%s隊" % sq.name, 28, Hud.ALLY)
		for f in sq.members:
			var gone := f.fate == Fighter.Fate.KIA
			var h := _row(col)
			h.add_theme_constant_override("separation", 8)
			_label(h, f.nick, 25, Hud.ALLY.darkened(0.45 if gone else 0.0), 62)
			var bail := f.fate == Fighter.Fate.EJECTED
			_label(h, "陣亡" if gone else ("跳傘獲救" if bail else "平安返航"), 23, Hud.FOE if gone else (WARN_TEXT if bail else Color(0.7, 0.95, 0.8)), 110)
			_label(h, "擊落 %d" % f.kills if f.kills > 0 else "", 22, Color.WHITE, 80)
			_label(h, "救援 %d" % f.saves if f.saves > 0 else "", 22, Color(1, 1, 1, 0.7), 80)
	_label(v, "所有人都活著回來了。" if dead == 0 else "有 %d 個座位空了。" % dead, 27, WARN_TEXT)
	if campaign:
		var cost := lost * Campaign.PLANE_COST
		if won and not mission.defend and not _last_stage():
			_label(v, "戰線向前推進：%s第 %d/%d 階段。" % [mission.base_name, mission.stage + 1, campaign.depth(target)], 27, Hud.GOOD)
		elif won and not mission.defend:
			_label(v, "%s併入我國領土，日收入 +%d。" % [mission.base_name, Campaign.info(target).value * 6], 27, Hud.GOOD)
		elif mission.kind == Theater.Kind.EVAC:
			_label(v, "%s讓給敵軍，%s" % [mission.base_name, "部隊與居民平安撤出，敵人的補給線拉長了。" if won else "撤退途中損失慘重，只有一半部隊脫身。"], 25, Hud.GOOD if won else Hud.FOE)
		elif mission.defend and not won:
			_label(v, ("%s失守。" if campaign.siege[campaign.threat.to] + 0.9 >= campaign.depth(campaign.threat.to) else "%s的防線被突破，外圍陣地失守。") % mission.base_name, 27, Hud.FOE)
		if cost > 0:
			_label(v, "補充飛機需要 %d，不足時缺額的小隊無法出擊。" % cost, 22, Color(1, 1, 1, 0.7))
		_button(_row(v), "回到世界地圖", func() -> void:
			_settle(won)
			_show_map(campaign))
	else:
		_button(_row(v), "下一份敵情", _next_mission)
