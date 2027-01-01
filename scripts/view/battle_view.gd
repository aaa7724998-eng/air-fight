class_name BattleView
extends Node3D
## 把 BattleSim 的狀態畫成 3D，並負責自動運鏡。

const PLANE_SCALE := 2.4
const ACCENTS := [Color("4fb3ff"), Color("ffd34f"), Color("ff5a4a"), Color("6fe08a")]

const JADE := Color(0.45, 0.95, 0.78, 0.42)      ## ACE 隊的氣流

const SMOKE := Color(0.2, 0.18, 0.18, 0.42)       ## SHADOW 22 的氣流
## 敵我一眼可辨：尾跡、噴焰、飛彈、曳光彈都跟著陣營走，我方藍、敵方紅
const SIDE := [Color(0.5, 0.77, 1.0), Color(1.0, 0.42, 0.33)]

var sim: BattleSim
var sfx: Sfx
var cam := Camera3D.new()
var rig: CameraRig

var _planes := {}              ## Fighter -> Node3D
var _trails := {}              ## Fighter -> Array[Ribbon]
var _boost := {}               ## 正在衝刺的飛機 -> 剩餘秒數
var _hulls := {}               ## 機體網格快取
var _smoke := {}               ## Fighter -> Ribbon
var _missiles := {}            ## Missile -> {node, trail}
var _fx: Array[Dictionary] = []
var _loose: Array[Ribbon] = [] ## 已脫離主體、等待消散的拖尾
var _quad := QuadMesh.new()
var _muzzle_mat := _sprite(Color(1.0, 0.62, 0.3), 1.35)
var _canopy := PlaneMeshBuilder.build_canopy()
var _inside := PlaneMeshBuilder.build_cockpit()
var _rocket := PlaneMeshBuilder.build_missile()
var _jet := _jet_mesh()
var _ring := _ring_mesh()
var _tracer := MeshInstance3D.new()
var _tracer_mesh := ImmediateMesh.new()
var _gun_t := 0.0
var _streaks := MeshInstance3D.new()      ## 掠過鏡頭的氣流線，給高空一點速度感
var _streak_mesh := ImmediateMesh.new()
var _specks := PackedVector3Array()
var _last_eye := Vector3.ZERO
var _clock := 0.0
var _sites := {}               ## Ground -> Node3D
var _burn_t := 0.0
var ambience: Ambience
const SPRITES := 640           ## 同時最多幾團煙火
var _sprites := MultiMesh.new()
var _spare: Array[Ribbon] = [] ## 用完的拖尾，留著重用
var _warm_node: Node3D         ## 預熱用，把每種特效材質先畫幾幀
var _warm_left := 6
var _flak_heard := 0.0
var _barrage_t := 0.0
var _burst := {}               ## 已經炸開過的高射砲彈
var _rush := ColorRect.new()
var _rush_k := 0.0
var _rush_flash := 0.0
var _alarm_t := 0.0            ## 警示燈與心跳的相位
var _alarm := 0.0
var _blaze := Vector3.ZERO     ## 照進座艙的光
var _beacon: MeshInstance3D
var _spent: Array[MeshInstance3D] = []
var _turret_t := 0.0
var _turret_side := 1.0
var _surge := 0.0              ## 全攻擊模式換階段時的爆發
var _flow := 0.0
var _rail_open := 0.0
var _rail_heat := 0.0
var _rail_kick := 0.0
var _pits: Array[MeshInstance3D] = []
var _shell: SphereMesh
var _beam_mesh: ArrayMesh
var _volley := 0               ## 剛齊射的飛彈，還有幾枚要畫成藍白粗尾
var _awacs: Node3D             ## 預警機，在我方後方高空繞圈，純佈景


## 顏色跟著個性走，任何小隊都看得出誰是菜鳥、誰是狂人
static func accent(f: Fighter) -> Color:
	if f.wind:      # 玩家這一隊用我方的藍，紅色留給敵人
		return ACCENTS[0]
	var i := ["vet", "rookie", "ace", "care"].find(f.persona)
	return ACCENTS[i] if i >= 0 else Color("ff6b5a")


static func _air(f: Fighter) -> Color:
	if f.team == 1:
		return Color(SMOKE if f.drift else JADE, 0.5).lerp(Color(1.0, 0.24, 0.18, 0.5), 0.6)
	return SMOKE if f.drift else JADE


## 操縱面跟著桿量動。只更新看得到細節的距離，而且變化夠大才送，64 架也不重
func _steer(f: Fighter, body: Node3D, eye: Vector3) -> void:
	if eye.distance_squared_to(f.pos) > 4.0e6:
		return
	var s: Variant = f.get("stick")
	var hand: Vector3 = s if s is Vector3 else Vector3(clampf(f.roll_v / 2.6, -1.0, 1.0), clampf(f.turn_accel.dot(f.basis.y) / 150.0, -0.4, 1.0), clampf(f.turn_accel.dot(f.basis.x) / 90.0, -1.0, 1.0))
	var now := Vector4(hand.x, hand.y, hand.z, clampf(-f.throttle, 0.0, 1.0))
	var old: Vector4 = body.get_meta("stick", Vector4.INF)
	if (now - old).length_squared() < 0.0003:
		return
	body.set_meta("stick", now)
	(body as MeshInstance3D).set_instance_shader_parameter("stick", now)
	if f.wind:
		for part: String in ["WingL", "WingR"]:
			(body.get_node(part) as MeshInstance3D).set_instance_shader_parameter("stick", now)


## ACE 隊員的專長，決定機體外形
static func _job(f: Fighter) -> int:
	if not f.wind or f.prime:
		return 0
	var j: Variant = f.get("job")
	return clampi(j, 0, 3) if j is int else maxi(["雨傘", "節拍", "紙鶴"].find(f.nick) + 1, 0)


## 有專屬機體的我方小隊
static func _role(f: Fighter) -> int:
	if f.boss:
		return 10 + f.boss
	return f.flight if f.team == 0 and not f.npc and f.flight in [PlaneMeshBuilder.HAMMER, PlaneMeshBuilder.ALBATROSS] else 0


func setup(battle: BattleSim, sound: Sfx) -> void:
	sim = battle
	sfx = sound
	cam.far = 38000.0
	cam.near = 0.2
	add_child(cam)
	cam.make_current()
	_tracer.mesh = _tracer_mesh
	_tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tracer.custom_aabb = AABB(Vector3.ONE * -12000, Vector3.ONE * 24000)
	_tracer.material_override = _glow(Color.WHITE, 1.5)
	_tracer.material_override.vertex_color_use_as_albedo = true
	_tracer.material_override.vertex_color_is_srgb = true
	_tracer.material_override.cull_mode = BaseMaterial3D.CULL_DISABLED   # 單面會永遠背對鏡頭而看不見
	add_child(_tracer)
	_streaks.mesh = _streak_mesh
	_streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_streaks.custom_aabb = _tracer.custom_aabb
	var air := _glow(Color.WHITE, 1.0)
	air.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	air.vertex_color_use_as_albedo = true
	air.cull_mode = BaseMaterial3D.CULL_DISABLED
	_streaks.material_override = air
	add_child(_streaks)
	for i in 70:
		_specks.append(Vector3(randf(), randf(), randf()))
	_muster()
	_setup_sprites()
	_build_base()
	add_child(Scenery.new(sim))
	ambience = Ambience.new(self)
	add_child(ambience)
	if sim.mission.awacs > 0:
		_awacs = Node3D.new()
		_awacs.scale = Vector3.ONE * 1.8
		for id: String in ["AWACS", "DISH"]:
			var part := MeshInstance3D.new()
			part.mesh = UnitMesh.mesh(id)
			part.name = id
			_awacs.add_child(part)
		_awacs.get_node("DISH").position = Vector3(0, 9.4, 7)
		add_child(_awacs)
	rig = CameraRig.new(sim, cam, self)
	var layer := CanvasLayer.new()      # 王牌時刻的藍邊，在介面底下
	layer.layer = 0
	_rush.material = ShaderMaterial.new()
	_rush.material.shader = load("res://shaders/rush.gdshader")
	_rush.material.set_shader_parameter("noise", World.ground_noise())
	_rush.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rush.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rush.hide()
	layer.add_child(_rush)
	add_child(layer)
	_warm_up()


## 反撲和增援會在戰鬥中途才加入，隨時補上還沒有模型的飛機，否則會變成看不見的敵機
func _muster() -> void:
	if _planes.size() == sim.fighters.size():
		return
	for f in sim.fighters:
		if not _planes.has(f):
			_enlist(f)


## 同一種機體共用網格，中途加入時不用現場重算
func _hull(f: Fighter) -> ArrayMesh:
	var enemy := f.team == 1
	var tint := Color("c0392b") if enemy else accent(f)
	var key := [enemy, tint, f.wind, f.shadow, f.drift, f.prime, _role(f), _job(f)]
	if not _hulls.has(key):
		_hulls[key] = PlaneMeshBuilder.build(enemy, tint, f.wind, f.shadow, f.drift, f.prime, _role(f), _job(f))
	return _hulls[key]


func _enlist(f: Fighter) -> void:
	var enemy := f.team == 1
	var mi := MeshInstance3D.new()
	mi.mesh = _hull(f)
	mi.scale = Vector3.ONE * PLANE_SCALE
	if f.wind:       # 可變後掠翼是獨立零件，每幀依 sweep 轉動
		for side: float in [-1.0, 1.0]:
			var wing := MeshInstance3D.new()
			wing.mesh = PlaneMeshBuilder.build_wing(side, f.prime, _job(f))
			wing.name = "WingL" if side < 0.0 else "WingR"
			mi.add_child(wing)
	var burner := Node3D.new()
	burner.name = "Burner"
	for at: Vector3 in PlaneMeshBuilder.nozzles(_job(f)):
		var jet := MeshInstance3D.new()
		jet.mesh = _jet
		jet.rotation_degrees.x = -90
		jet.position = at + Vector3(0, 0, 2.2)
		jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		burner.add_child(jet)
	mi.add_child(burner)
	for ground: bool in [false, true]:      # 掛彈：剩幾枚就顯示幾枚，模型共用
		var rack := MultiMeshInstance3D.new()
		rack.multimesh = PlaneMeshBuilder.stores(enemy, ground, f.wind or _role(f) > 10, _job(f))
		rack.name = "Agm" if ground else "Aam"
		mi.add_child(rack)
	var muzzle := MeshInstance3D.new()          # 槍口火焰，開火時閃爍
	muzzle.mesh = _quad
	muzzle.material_override = _muzzle_mat
	muzzle.position = Vector3(0.9, 0.35, -6.2)
	muzzle.name = "Muzzle"
	muzzle.hide()
	mi.add_child(muzzle)
	var canopy := MeshInstance3D.new()
	canopy.mesh = BackSeat.canopy() if f.prime and not enemy else _canopy
	canopy.name = "Canopy"
	mi.add_child(canopy)
	if not enemy or sim.is_duel:
		var inside := MeshInstance3D.new()
		inside.mesh = _inside
		inside.name = "Cockpit"
		inside.hide()
		mi.add_child(inside)
	if f.prime and not enemy:
		var back := BackSeat.new()
		back.hide()
		mi.add_child(back)
		for id: String in ["RailMount", "RailL", "RailR"]:
			var rail := MeshInstance3D.new()
			rail.mesh = Arms.rail_mount() if id == "RailMount" else Arms.rail_half(-1.0 if id == "RailL" else 1.0)
			rail.name = id
			mi.add_child(rail)
		for id: String in ["TurretBase", "Turret"]:
			var gun := MeshInstance3D.new()
			gun.mesh = BackSeat.turret_base() if id == "TurretBase" else BackSeat.turret_gun()
			gun.name = id
			if id == "Turret":
				gun.position = BackSeat.TURRET
				gun.scale = Vector3.ONE * 1.15
				gun.basis = Basis.looking_at(Vector3.BACK)
			mi.add_child(gun)
	var pivot := Node3D.new()
	pivot.add_child(mi)
	add_child(pivot)
	_planes[f] = pivot
	for jet: MeshInstance3D in burner.get_children():
		jet.set_instance_shader_parameter("foe", float(f.team))
	mi.set_meta("full", Vector2i(maxi(f.missiles, 1), maxi(f.agm, 1)))
	_new_trails(f)


## 尾跡。截擊機會重複使用，墜毀後再上場時要重新配一組
func _new_trails(f: Fighter) -> void:
	var mark: Color = SIDE[f.team].lerp(Color.WHITE, 0.25)
	_trails[f] = [_ribbon(1.3, Color(mark, 0.55), 2.3), _ribbon(1.3, Color(mark, 0.55), 2.3)]
	if _role(f) > 10:
		for r: Ribbon in _trails[f]:
			r.color = Color(PlaneMeshBuilder.BOSSES[_role(f)][6], 0.7).lerp(Color(SIDE[f.team], 0.7), 0.55)
	if f.wind or f.drift:      # 翼尖是有色長尾，另有四條只在側滑時出現的氣流
		_trails[f] = [_ribbon(1.8, _air(f), 3.2, 3.0), _ribbon(1.8, _air(f), 3.2, 3.0)]
		for i in 4:
			_trails[f].append(_ribbon(4.0, Color(0.93, 1.0, 0.98, 0.0), 0.9, 16.0))
		for r: Ribbon in _trails[f]:
			r.max_points = 70
	if BattleSim.is_ace(f):      # 王牌的尾跡更粗、更亮、留得更久
		for k in 2:
			_trails[f][k].width = 2.3
			_trails[f][k].fade_time = 6.0
			_trails[f][k].max_points = 110
	_smoke[f] = null


## 尾焰錐體，著色器負責畫火焰
static func _jet_mesh() -> CylinderMesh:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.4
	cone.bottom_radius = 0.12
	cone.height = 4.4
	cone.radial_segments = 14
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/burner.gdshader")
	cone.material = m
	return cone


func _block(parent: Node3D, sz: Vector3, at: Vector3, c: Color) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = sz
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	b.material = m
	mi.mesh = b
	mi.position = at
	parent.add_child(mi)


func _piece(parent: Node3D, mesh: Mesh, at: Vector3, c: Color, metal := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85 - metal * 0.4
	m.metallic = metal
	mi.material_override = m
	parent.add_child(mi)
	return mi


func _drum(top: float, bottom: float, height: float, sides := 18) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.radial_segments = sides
	c.rings = 1
	return c


func _strip(parent: Node3D, sz: Vector2, at: Vector3, runway: bool) -> void:
	var b := BoxMesh.new()
	b.size = Vector3(sz.x, 3, sz.y)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/runway.gdshader")
	m.set_shader_parameter("half_size", sz * 0.5)
	m.set_shader_parameter("major", 1.0 if runway else 0.0)
	m.set_shader_parameter("noise", World.ground_noise())
	b.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.position = at
	parent.add_child(mi)


func _build_base() -> void:
	var concrete := Color(0.46, 0.45, 0.42)
	var steel := Color(0.35, 0.39, 0.37)
	for g in sim.grounds:
		var n := Node3D.new()
		n.position = Vector3(g.pos.x, Terrain.BASE.y, g.pos.z)
		if g.kind in UnitMesh.KINDS:
			n.position = g.pos - Vector3.UP * 6.0
			_raise_unit(n, g)
			add_child(n)
			_sites[g] = n
			continue
		add_child(n)
		_sites[g] = n
		match g.kind:
			"RUNWAY":
				_strip(n, Vector2(1250, 70), Vector3(0, 1, 0), true)
				_strip(n, Vector2(900, 26), Vector3(0, 0.6, 105), false)
				for x: float in [-420.0, 0.0, 420.0]:
					_block(n, Vector3(26, 2.4, 60), Vector3(x, 0.6, 63), Color(0.2, 0.2, 0.195))
			"HANGAR":
				_block(n, Vector3(190, 2.5, 110), Vector3(0, 0.5, 12), Color(0.3, 0.3, 0.29))
				for i in 3:      # 半圓拱頂機庫
					var x := (i - 1) * 56.0
					var arch := _piece(n, _drum(23, 23, 60, 24), Vector3(x, 1, 0), steel, 0.3)
					arch.rotation_degrees.x = 90
					_block(n, Vector3(34, 15, 1), Vector3(x, 8.5, 30.2), Color(0.1, 0.11, 0.11))
					_block(n, Vector3(34, 15, 1), Vector3(x, 8.5, -30.2), Color(0.1, 0.11, 0.11))
			"TOWER":
				_block(n, Vector3(50, 12, 30), Vector3(0, 6, 16), concrete)
				_block(n, Vector3(20, 4, 12), Vector3(-8, 14, 16), concrete.darkened(0.2))
				_piece(n, _drum(5.5, 7.0, 58), Vector3(0, 29, 0), concrete.lightened(0.2))
				_piece(n, _drum(13, 9, 5, 12), Vector3(0, 60, 0), concrete)
				_piece(n, _drum(14, 11.5, 8, 12), Vector3(0, 66.5, 0), Color(0.05, 0.09, 0.1), 0.8)
				_piece(n, _drum(13, 14.5, 2, 12), Vector3(0, 71.5, 0), concrete)
				_piece(n, _drum(0.3, 0.6, 16, 6), Vector3(3, 80, 0), Color(0.7, 0.2, 0.15))
			"FUEL":
				_block(n, Vector3(100, 3, 100), Vector3(0, 0.5, 0), Color(0.33, 0.32, 0.3))
				for i in 4:
					var at := Vector3((i % 2) * 44.0 - 22.0, 12, (i / 2) * 44.0 - 22.0)
					_piece(n, _drum(17, 17, 22, 24), at, Color(0.68, 0.68, 0.64), 0.2)
					_piece(n, _drum(2, 17.4, 4, 24), at + Vector3.UP * 13, Color(0.58, 0.58, 0.55), 0.2)
			_:
				var olive := Color(0.21, 0.24, 0.15)
				_piece(n, _drum(17, 24, 5, 10), Vector3(0, 1, 0), Color(0.35, 0.3, 0.21))      # 沙包掩體
				_block(n, Vector3(12, 6, 20), Vector3(0, 6, 0), olive)
				for i in 4 if g.kind == "SAM" else 2:
					var tube := _piece(n, _drum(1.5, 1.5, 19, 8) if g.kind == "SAM" else _drum(0.7, 1.0, 20, 8),
						Vector3((i - (1.5 if g.kind == "SAM" else 0.5)) * 4.0, 15, -2), olive.lightened(0.15) if g.kind == "SAM" else Color(0.12, 0.12, 0.12))
					tube.rotation_degrees.x = -35


func _raise_unit(n: Node3D, g: Ground) -> void:
	UnitMesh.build(n, g)
	if g.asset:
		_power_on(n, g)
	if g.kind == "COMMAND":
		var names := Campaign.NATIONS.map(func(k: Dictionary) -> String: return k.name)
		TargetMesh.raise_flag(n, names.find(sim.mission.foe) if g.team else -1)


## 重點目標運作中的樣子，遠遠就看得出它還活著：反飛彈陣地罩著穹頂、雷達掃過扇面、指揮所射出通訊光
func _power_on(n: Node3D, g: Ground) -> void:
	var mi := MeshInstance3D.new()
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/field.gdshader")
	m.render_priority = 1
	match g.kind:
		"ABM", "CRUISER":
			var dome := SphereMesh.new()
			dome.radius = 620.0
			dome.height = 620.0
			dome.is_hemisphere = true
			dome.radial_segments = 48
			dome.rings = 16
			mi.mesh = dome
		"EWR", "EYE":
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for i in 10:      # 六十度的掃描扇面，前緣最亮
				var a := i / 10.0
				var b := (i + 1) / 10.0
				var tall := 0.0 if g.kind == "EYE" else 340.0
				for v: Array in [[a, 0.0], [b, 1.0], [a, 1.0]]:
					var ang := -float(v[0]) * 1.05
					st.set_uv(Vector2(1.0 - v[0], v[1] * 0.92))
					st.add_vertex(Vector3(sin(ang), 0, -cos(ang)) * (float(v[1]) * 1900.0) + Vector3.UP * (30.0 + tall * float(v[1])))
			mi.mesh = st.commit()
			m.set_shader_parameter("mode", 1)
		"COMMAND", "JAMMER", "RAILAA", "FORTRESS":
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for d: Vector3 in [Vector3.RIGHT * 16.0, Vector3.BACK * 16.0]:
				for v: Array in [[-1, 0], [1, 0], [1, 1], [-1, 0], [1, 1], [-1, 1]]:
					st.set_uv(Vector2(v[0] * 0.5 + 0.5, v[1]))
					st.add_vertex(d * float(v[0]) + Vector3.UP * (20.0 + 900.0 * float(v[1])))
			mi.mesh = st.commit()
			m.set_shader_parameter("mode", 2)
			m.set_shader_parameter("gain", 0.7)
		_:
			mi.free()
			return
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "Field"
	n.add_child(mi)


func _power_off(g: Ground) -> void:
	var field: Node = _sites[g].get_node_or_null("Field")
	if field:
		_sites[g].remove_child(field)
		field.queue_free()


## 摧毀後燻黑壓扁，持續冒煙
func _wreck_site(g: Ground) -> void:
	if g.kind == "EYE":      # 還在天上，交給 _going_down 帶著火掉下去
		_explode(g.pos, 2.2)
		return
	_power_off(g)
	for mi: MeshInstance3D in _sites[g].get_children():
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.07, 0.065, 0.06)
		mi.material_override = m
	if g.kind == "RUNWAY":
		for i in 4:
			_explode(g.pos + Vector3((i - 1.5) * 260.0, 10, 0), 0.7)
	else:
		_sites[g].scale.y = 0.45
	_explode(g.pos + Vector3.UP * 20.0, 2.2 if g.kind == "FUEL" else 1.5)


func _ribbon(width: float, color: Color, fade: float, grow := 0.0) -> Ribbon:
	var r: Ribbon = _spare.pop_back() if not _spare.is_empty() else Ribbon.new()
	r.reset()
	r.width = width
	r.color = color
	r.fade_time = fade
	r.grow = grow
	if r.get_parent() == null:
		add_child(r)
	return r


func _glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(c.r * energy, c.g * energy, c.b * energy)
	return m


## 永遠面向鏡頭的柔邊光團
func _sprite(c: Color, energy: float) -> StandardMaterial3D:
	var m := _glow(c, energy)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = World.puff_texture()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	return m


func handle(e: Dictionary) -> void:
	_muster()
	match e.type:
		"launch":
			sfx.play_at("launch", e.who.pos, cam.global_position, 0.0)
		"rifle":
			sfx.play_at("launch", e.who.pos, cam.global_position, 0.0)
		"ground_down":
			_wreck_site(e.ground)
		"ground_hit":
			_add_ball(e.pos, Vector3.UP * 20.0, Color(1.0, 0.7, 0.35), randf_range(10, 18), 0.25, 1.5, false)
		"missile_in", "sam":
			if e.type == "sam":
				sfx.play_at("launch", e.pos, cam.global_position, 0.0)
			if e.who == rig.subject and e.who.team == 0:
				sfx.play("alarm", -12.0)
		"clash":
			_clash(e.who, e.target)
		"wave":
			ambience.arrive(e.team)
		"cloud_escape":
			ambience.cloud_burst(e.who)
		"boss_in":
			var layer := CanvasLayer.new()
			layer.layer = 2
			add_child(layer)
			layer.add_to_group("boss_card")
			BossCard.present(layer, e.id).tree_exited.connect(layer.queue_free)
		"stunt":
			_gust(e.who)
		"shell":
			ambience.shell(e.pos, e.to)
		"asset_down":
			_asset_down(e.pos, e.kind)
		"shielded":
			_shielded(e.pos)
		"rail_charge":
			_aim_rail(e)
			_add_ball(e.pos + Vector3.UP * 34.0, Vector3.ZERO, Color(0.55, 0.8, 1.0), 60.0, 2.9, 2.5, true)
		"rail":
			_aim_rail(e)
			sfx.play_at("boom", e.pos, cam.global_position, 4.0)
			var beam := _ribbon(7.0, Color(0.7, 0.9, 1.0, 0.95), 0.9)
			for i in 24:
				beam.advance(e.pos.lerp(e.to, i / 23.0), 0.001, cam.global_position)
			beam.emitting = false
			_loose.append(beam)
		"rail_own":
			_rail_shot(e.who, e.pos, e.to)
		"shield":                     # 雨傘擋掉飛彈
			_add_ring(e.pos, cam.global_basis, Vector3.ZERO, SIDE[0], 90.0, 0.6, 0.9)
			_add_ball(e.pos, Vector3.ZERO, Color(0.6, 0.85, 1.0), 30.0, 0.4, 2.2, true)
			sfx.play_at("boom", e.pos, cam.global_position, -4.0)
		"snipe":
			sfx.play_at("launch", e.who.pos, cam.global_position, 2.0)
		"charge":
			_add_ring(e.who.pos - e.who.fwd() * 12.0, Basis.looking_at(e.who.fwd()), e.who.vel() * 0.6, SIDE[0], 110.0, 0.8, 0.9)
			sfx.play_at("launch", e.who.pos, cam.global_position, 0.0)
		"special":                    # 王牌的特殊飛彈：離架時一圈震波，遠遠就看得出不一樣
			sfx.play_at("launch", e.who.pos, cam.global_position, 5.0)
			_add_ring(e.who.pos + e.who.fwd() * 15.0, Basis.looking_at(e.who.fwd()), e.who.vel(), SIDE[e.who.team], 120.0, 0.7, 0.9)
			if e.kind == Missile.Kind.LANCE or e.kind == Missile.Kind.BURST:
				_add_ring(e.who.pos - e.who.fwd() * 20.0, Basis.looking_at(e.who.fwd()), e.who.vel() * 0.6, SIDE[e.who.team], 190.0, 1.0, 0.7)
		"lance":
			sfx.play_at("launch", e.who.pos, cam.global_position, 4.0)
			_add_ring(e.who.pos + e.who.fwd() * 20.0, Basis.looking_at(e.who.fwd()), e.who.vel(), SIDE[e.who.team], 110.0, 0.7, 0.8)
			_blaze = _blaze.max(Vector3(1.6, 1.5, 1.3))
			rig.shake(0.5)
		"rush":
			_surge = 1.0
		"rush_end":
			_surge = 0.0
			if e.get("broken"):
				_blaze = Vector3(3.0, 0.8, 0.5)
		"shield":                     # 雨傘替座機擋下一枚：在飛彈和自己之間撐開一面傘形的光盾
			var f: Fighter = e.who
			var way := f.pos.direction_to(e.pos)
			_shock(e.pos, 85.0, 0.9, Color(0.35, 0.85, 1.0, 1.0))
			_explode(e.pos, 0.9)
			for i in 3:
				_add_ring(f.pos.lerp(e.pos, 0.4 + i * 0.25), Basis.looking_at(way if absf(way.y) < 0.98 else Vector3.FORWARD), f.vel() * 0.7, Color(0.4, 0.9, 0.95), 130.0 - i * 32.0, 1.0 + i * 0.15, 1.0)
			for i in 12:      # 兩側莢艙同時打光
				var s := 1.0 if i % 2 else -1.0
				_add_ball(f.pos + f.basis.x * s * 6.0, f.vel() * 0.85 + f.basis.x * s * randf_range(40, 95) + f.basis.y * randf_range(-30, 45), Color(1.0, 0.88, 0.66), 9.0, randf_range(1.6, 2.6), 2.0, true)
		"snipe":                      # 紙鶴的遠距射擊：鏡頭一閃，長煙筆直拉向地面
			var f: Fighter = e.who
			sfx.play_at("launch", f.pos, cam.global_position, 5.0)
			_add_ball(f.pos + f.basis * Vector3(0, 4.7, -5.5), f.vel(), Color(0.55, 1.0, 0.85), 46.0, 0.45, 3.0, true)
			_add_ring(f.pos + f.fwd() * 18.0, Basis.looking_at(f.fwd()), f.vel(), Color(0.45, 1.0, 0.8), 125.0, 0.8, 0.9)
			for i in 5:
				_add_ball(f.pos - f.basis.y * 4.0 - f.fwd() * i * 6.0, f.vel() * 0.8 - f.fwd() * 40.0, Color(0.9, 0.93, 0.95), 20.0, 1.3, 1.0, false)
		"charge":                     # 節拍衝進敵群：噴焰暴長，身後留下一串音爆環
			var f: Fighter = e.who
			_boost[f] = 4.0
			sfx.play_at("boom", f.pos, cam.global_position, 2.0)
			for i in 4:
				_add_ring(f.pos - f.fwd() * (10.0 + i * 34.0), Basis.looking_at(f.fwd()), f.vel() * 0.35, SIDE[0], 60.0 + i * 26.0, 0.7 + i * 0.16, 1.0)
		"qte_hit":
			_add_ball(e.pos, Vector3.ZERO, Color(1.0, 0.85, 0.5), 22.0, 0.2, 2.4, true)
		"qte_miss":
			_blaze = Vector3(4.0, 1.6, 0.6)
			rig.shake(1.4)
		"bomb":
			_explode(e.pos, 1.1)
		"unit_spawn":
			var n := Node3D.new()
			n.position = e.ground.pos - Vector3.UP * 6.0
			_raise_unit(n, e.ground)
			add_child(n)
			_sites[e.ground] = n
		"flak":
			_flak(e.pos, 1.5)
		"intercept":
			_flak(e.pos, 0.8)
		"bomber_down":
			_explode(e.pos, 2.2)
		"airship_down":
			for i in 5:
				_explode(e.pos + Vector3(randf_range(-40, 40), randf_range(-8, 14), (i - 2) * 45.0), randf_range(1.0, 1.8))
		"breach":
			_explode(e.pos, 1.2)
		"icbm":
			_explode(e.pos, 1.6)
			for g: Ground in _sites:      # 井裡那枚升空
				if g.pos == e.pos and _sites[g].has_node("Icbm"):
					_sites[g].get_node("Icbm").hide()
			var rocket := MeshInstance3D.new()
			rocket.mesh = UnitMesh.mesh("ICBM")
			rocket.position = e.pos
			add_child(rocket)
			var plume := _ribbon(16.0, Color(0.95, 0.95, 0.95, 0.85), 8.0, 45.0)
			plume.max_points = 120
			_fx.append({"kind": "icbm", "node": rocket, "pos": e.pos, "vel": Vector3.UP * 12.0, "t": 0.0, "life": 14.0, "trail": plume})
		"boom":
			_explode(e.pos, 0.6)
		"flare":
			var f: Fighter = e.who
			for i in 8:        # 向兩側扇形灑出，拖著白煙
				var x := (i - 3.5) / 3.5
				var v := f.vel() * 0.85 + f.basis.x * x * 85.0 - f.basis.y * (55.0 - absf(x) * 25.0) + f.basis.z * randf_range(0, 30)
				_add_ball(f.pos, v, Color(1.0, 0.86, 0.66), 8.0, 3.2, 1.5, true)
				_fx.append({"kind": "debris", "pos": f.pos, "vel": v, "t": 0.0, "life": 2.2,
					"trail": _ribbon(1.6, Color(0.95, 0.95, 0.95, 0.5), 1.3, 6.0)})
			sfx.play_at("launch", f.pos, cam.global_position, -10.0)
			if f == sim.seat:      # 就在自己旁邊：兩側噴出，照亮整個座艙
				_blaze = Vector3(3.6, 2.3, 1.1)
				for s: float in [-1.0, 1.0]:
					for i in 5:
						_add_ball(f.pos + f.basis * Vector3(s * 7.0, -2.0, 4.0 + i * 4.0), f.vel() + f.basis * Vector3(s * (62.0 + i * 16.0), 20.0 - i * 9.0, 26.0 + i * 14.0), Color(1.0, 0.88, 0.66), 7.0, 1.5, 2.2, true)
				rig.shake(0.35)
		"evaded":
			if e.who == sim.seat and e.who != null:
				_near_miss(e.who)
		"called":
			rig.shake(0.5)
		"gesture":      # at 可以是世界位置，也可以是單位方向
			var f: Fighter = e.who if e.get("who") else sim.seat
			if f and _planes.has(f) and _planes[f].get_child(0).has_node("Back"):
				var at: Variant = e.get("at")
				var dir := Vector3.FORWARD
				if at is Vector3:
					dir = f.basis.inverse() * ((at as Vector3) if (at as Vector3).length() < 2.0 else f.pos.direction_to(at))
				(_planes[f].get_child(0).get_node("Back") as BackSeat).gesture(e.kind, dir)
		"op_stage":
			_raise_beacon(e.pos)
		"op_done":
			_beacon_done(e.pos)
		"unleash":
			_rush_flash = 0.55
			_surge = 1.0
			if sim.seat and _planes.has(sim.seat) and _planes[sim.seat].get_child(0).has_node("Back"):      # 這一刻拳頭才真的碰上
				(_planes[sim.seat].get_child(0).get_node("Back") as BackSeat).gesture("bump")
		"released":
			_volley = maxi(int(e.get("count", 1)) * 2, 1)
			_rush_flash = 1.0
			_blaze = Vector3(1.6, 2.4, 4.2)
			rig.shake(1.3)
			var f: Fighter = e.who
			sfx.play_at("launch", f.pos, cam.global_position, 6.0)
			for i in 3:
				_add_ring(f.pos + f.fwd() * (20.0 + i * 50.0), Basis.looking_at(f.fwd()), f.vel() * (1.0 + i * 0.1), SIDE[0], 70.0 + i * 55.0, 0.7 + i * 0.2, 0.9)
			for i in 14:
				var out := f.basis.x * randf_range(-1, 1) + f.basis.y * randf_range(-0.9, 0.2)
				_add_ball(f.pos + out * 9.0, f.vel() * 0.72 + out * 60.0, Color(0.86, 0.9, 0.96), randf_range(18, 34), randf_range(0.8, 1.6), 1.0, false)
		"down":
			var f: Fighter = e.who
			var killer: Fighter = e.get("target")
			var ace := killer != null and BattleSim.is_ace(killer)
			_explode(e.pos, 2.6 if ace else 1.5)
			_plunge(e.pos, f.vel(), ace)
			if ace:
				_add_ring(e.pos, cam.global_basis, f.vel() * 0.3, SIDE[killer.team], 230.0, 0.9, 0.8)
			for i in 6:
				var dir := Vector3(randf_range(-1, 1), randf_range(-0.2, 1), randf_range(-1, 1)).normalized()
				var r := _ribbon(5.0, Color(0.14, 0.13, 0.13, 0.75), 1.8, 14.0)
				_fx.append({"kind": "debris", "pos": e.pos, "vel": f.vel() * 0.5 + dir * randf_range(40, 110), "t": 0.0,
					"life": randf_range(1.6, 3.4), "trail": r})
			if f.fate == Fighter.Fate.EJECTED:
				_parachute(e.pos + Vector3.UP * 25.0)
			_drop_trails(f)
		"slaughter":      # 王牌一口氣掃掉三架：他的航跡炸亮，戰場為之一震
			var by: Fighter = e.who
			for i in 3:
				_add_ring(by.pos - by.fwd() * (i * 60.0), Basis.looking_at(by.fwd()), by.vel() * 0.4, SIDE[by.team], 190.0 + i * 90.0, 1.0 + i * 0.25, 0.8)
			for r: Ribbon in _trails[by].slice(0, 2):
				r.color.a = 1.0
			sfx.play_at("boom", by.pos, cam.global_position, 5.0)
			rig.shake(2.5 - by.pos.distance_to(cam.global_position) / 900.0)
		"withdrawn":
			_drop_trails(e.who)
		"gun_hit":
			var f: Fighter = e.who
			var at: Vector3 = f.pos + (e.pos - f.pos).limit_length(10.0)
			_add_ball(at, f.vel() * 0.9, Color(1.0, 0.6, 0.2), randf_range(12, 20), 0.2, 2.0, false)
	rig.handle(e)


func _drop_trails(f: Fighter) -> void:
	for r: Ribbon in _trails[f]:
		r.emitting = false
		_loose.append(r)
	_trails[f] = []
	if _smoke[f]:
		_smoke[f].emitting = false
		_loose.append(_smoke[f])
		_smoke[f] = null


func _explode(at: Vector3, power: float) -> void:
	sfx.play_at("boom", at, cam.global_position, 3.0 if power > 1.0 else -2.0)
	_add_ball(at, Vector3.ZERO, Color(1.0, 0.9, 0.7), 80.0 * power, 0.25, 3.0, false)
	for i in int(5 * power):
		var d := Vector3(randf_range(-1, 1), randf_range(-0.4, 1), randf_range(-1, 1)) * 30.0 * power
		_add_ball(at + d * 0.5, d * 0.6, Color(0.1, 0.095, 0.095), randf_range(45, 75) * power, randf_range(1.4, 2.4), 1.0, false)
	for i in int(12 * power):
		var d := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 26.0 * power
		_add_ball(at + d * 0.4, d * 1.2, Color(1.0, randf_range(0.5, 0.68), 0.12), randf_range(34, 60) * power, randf_range(1.0, 1.9), 1.7, false, true)
	rig.shake(power * 1.2 - at.distance_to(cam.global_position) / 700.0)


## 優先目標被毀：連環爆炸、貼地的震波、久久不散的煙柱，各種目標再加上自己的樣子
func _asset_down(at: Vector3, kind: String) -> void:
	var air := kind == "EYE"
	if not air:      # 之後整場都冒著的大黑煙，遠遠就知道那裡已經清掉
		add_child(Scenery.plume([[at, Color(0.05, 0.046, 0.045, 0.9), 1700.0, 190.0, 620.0]], 18))
	var sea := kind == "CRUISER"
	var span := {"FORTRESS": 34.0, "CRUISER": 80.0, "COMMAND": 38.0, "EYE": 30.0}.get(kind, 26.0) as float
	var spark := Color(0.6, 0.85, 1.0) if kind in ["RAILAA", "JAMMER", "EWR"] else Color(1.0, 0.86, 0.62)
	_add_ball(at, Vector3.ZERO, spark, 620.0, 0.35, 3.4, false)
	_add_ball(at, Vector3.ZERO, spark, 300.0, 0.9, 2.2, true)
	_explode(at + Vector3.UP * 14.0, 3.2)
	var flat := Basis(Vector3.RIGHT, PI * 0.5)
	_add_ring(at + Vector3.UP * 6.0, flat, Vector3.ZERO, Color(1.0, 0.92, 0.8), 620.0, 1.5, 0.75)
	_add_ring(at + Vector3.UP * 30.0, flat, Vector3.UP * 25.0, spark, 340.0, 1.1, 0.6)
	for i in 6:      # 殉爆，沿著目標往外散開
		var off := Vector3(randf_range(-1, 1), randf_range(0.1, 0.7), randf_range(-1, 1)) * span
		_fx.append({"kind": "fuse", "pos": at + off, "vel": Vector3.ZERO, "t": 0.0, "life": 0.35 + i * randf_range(0.28, 0.42), "power": randf_range(1.0, 2.0)})
	for i in 10:      # 拋出的殘骸
		var a := TAU * i / 10.0 + randf_range(-0.3, 0.3)
		var v := Vector3(cos(a), 0, sin(a)) * randf_range(60, 150) + Vector3.UP * randf_range(-20 if air else 70, 170)
		_fx.append({"kind": "debris", "pos": at + Vector3.UP * 12.0, "vel": v, "t": 0.0, "life": randf_range(2.4, 4.6),
			"trail": _ribbon(8.0, Color(0.13, 0.12, 0.12, 0.8), 3.2, 16.0)})
	if not air:
		for i in 14:      # 蕈狀煙柱：柱身往上升，頂端攤開
			var up := i / 13.0
			_add_ball(at + Vector3(randf_range(-14, 14), 20 + up * 60.0, randf_range(-14, 14)), Vector3(randf_range(-16, 16) * up, 40 + up * 125.0, randf_range(-16, 16) * up),
				Color(0.1, 0.092, 0.088), lerpf(90, 210, up), randf_range(6.0, 9.5), 1.0, false)
		for i in 16:      # 貼地滾開的塵土，海上則是水霧
			var out := Vector3(cos(TAU * i / 16.0), 0.06, sin(TAU * i / 16.0))
			_add_ball(at + out * 30.0 + Vector3.UP * 8.0, out * randf_range(120, 190), Color(0.72, 0.78, 0.82) if sea else Color(0.36, 0.31, 0.23), randf_range(60, 100), randf_range(2.2, 3.4), 1.0, false)
	if kind in ["ABM", "FORTRESS", "CRUISER"]:      # 彈藥殉爆：飛彈亂竄
		for i in 4:
			var v := Vector3(randf_range(-1, 1), randf_range(0.5, 1.4), randf_range(-1, 1)).normalized() * randf_range(230, 340)
			_fx.append({"kind": "debris", "pos": at + Vector3.UP * 18.0, "vel": v, "t": 0.0, "life": randf_range(1.6, 2.8), "trail": _ribbon(6.0, Color(0.95, 0.93, 0.9, 0.85), 3.4, 9.0)})
	rig.shake(6.0 - at.distance_to(cam.global_position) / 900.0)


## 我方飛彈被攔下：反飛彈陣地升起一道白煙，在半空炸出冷白色的環
func _shielded(at: Vector3) -> void:
	var from: Ground = null
	for g: Ground in _sites:
		if g.kind == "ABM" and g.alive() and g.pos.distance_squared_to(at) < 8.1e7 and (from == null or g.pos.distance_squared_to(at) < from.pos.distance_squared_to(at)):
			from = g
	if from:
		var trail := _ribbon(3.6, Color(0.96, 0.97, 1.0, 0.85), 2.6, 7.0)
		var foot := from.pos + Vector3(18.5 * (1 if randf() < 0.5 else -1), 20, 5)
		var bend := Vector3(foot.x, lerpf(foot.y, at.y, 0.75) + 60.0, foot.z)      # 先直上再轉向
		for i in 26:
			var k := i / 25.0
			trail.advance(foot.lerp(bend, k).lerp(bend.lerp(at, k), k), 0.001, cam.global_position)
		trail.emitting = false
		_loose.append(trail)
		_add_ball(foot, Vector3.UP * 30.0, Color(1.0, 0.85, 0.6), 46.0, 0.5, 2.2, false)
		for i in 4:
			_add_ball(foot, Vector3(randf_range(-30, 30), 8, randf_range(-30, 30)), Color(0.7, 0.7, 0.68), randf_range(34, 54), 2.0, 1.0, false)
	_add_ball(at, Vector3.ZERO, Color(0.8, 0.92, 1.0), 150.0, 0.2, 3.2, false)
	_add_ring(at, cam.global_basis, Vector3.ZERO, Color(0.8, 0.92, 1.0), 95.0, 0.7, 0.7)
	_flak(at, 1.9)
	for i in 5:
		var v := Vector3(randf_range(-1, 1), randf_range(-0.6, 0.8), randf_range(-1, 1)).normalized() * randf_range(60, 120)
		_fx.append({"kind": "debris", "pos": at, "vel": v, "t": 0.0, "life": randf_range(0.7, 1.4), "trail": _ribbon(2.0, Color(0.9, 0.92, 0.95, 0.7), 0.9, 5.0)})


## 軌道高射砲對準這一發的目標；事件沒有 to 就維持掃視
func _aim_rail(e: Dictionary) -> void:
	if not e.has("to"):
		return
	for g: Ground in _sites:
		if g.kind == "RAILAA" and g.pos.distance_squared_to(e.pos) < 3600.0:
			_sites[g].set_meta("aim", e.to)


## 煙火團只是一筆資料，由 _update_fx 寫進同一份 MultiMesh，不建立節點和材質
func _add_ball(at: Vector3, v: Vector3, c: Color, size: float, life: float, energy: float, flare: bool, fire := false) -> void:
	_fx.append({"kind": "flare" if flare else "ball", "pos": at, "vel": v, "t": 0.0, "life": life, "size": size, "fire": fire,
		"tint": Color(c.r * energy, c.g * energy, c.b * energy), "spin": randf() * TAU})


## 高射砲彈在空中炸開：一閃之後留下一團慢慢散開的黑煙
func _flak(at: Vector3, size: float) -> void:
	_add_ball(at, Vector3.ZERO, Color(1.0, 0.72, 0.36), 26.0 * size, 0.13, 2.4, false)
	for i in 2:
		_add_ball(at + Vector3(randf_range(-7, 7), randf_range(-5, 7), randf_range(-7, 7)) * size, Vector3(6, 3, 2), Color(0.075, 0.07, 0.068),
			randf_range(30, 42) * size, randf_range(2.6, 3.8), 1.0, false)
	if _clock - _flak_heard > 0.22 and at.distance_squared_to(cam.global_position) < 2.5e6:
		_flak_heard = _clock
		sfx.play_at("boom", at, cam.global_position, -13.0)


## 防空火網：我方飛機進入防空砲射程時，周圍不斷炸開。純視覺，命中與傷害仍由模擬的子彈決定
func _barrage(dt: float) -> void:
	_barrage_t -= dt
	if dt <= 0.0 or _barrage_t > 0.0:
		return
	_barrage_t = randf_range(0.1, 0.24)
	var guns := sim.grounds.filter(func(g: Ground) -> bool: return g.team == 1 and g.weapon == "AAA" and g.alive())
	if guns.is_empty():
		return
	var gun: Ground = guns.pick_random()
	var near := sim.fighters.filter(func(f: Fighter) -> bool: return f.team == 0 and f.flying() and f.pos.distance_squared_to(gun.pos) < 5.8e6)
	if near.is_empty():
		return
	var f: Fighter = near.pick_random()
	var off := Vector3(randf_range(-1, 1), randf_range(-0.7, 0.7), randf_range(-1, 1)).normalized() * randf_range(75, 230)
	_flak(f.pos + f.vel() * 0.35 + off, randf_range(0.7, 1.15))


func _setup_sprites() -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/sprite.gdshader")
	m.set_shader_parameter("puff", World.puff_texture())
	m.render_priority = 1
	var quad := QuadMesh.new()
	quad.material = m
	_sprites.transform_format = MultiMesh.TRANSFORM_3D
	_sprites.use_colors = true
	_sprites.use_custom_data = true
	_sprites.mesh = quad
	_sprites.instance_count = SPRITES
	_sprites.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _sprites
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3.ONE * -20000, Vector3.ONE * 40000)
	add_child(mi)


## 戰鬥中才會出現的東西先縮到看不見、在鏡頭前畫幾幀，免得第一次出現時才編譯而卡一下
func _warm_up() -> void:
	_warm_node = Node3D.new()
	_warm_node.position = Vector3(0, 0, -6)
	_warm_node.scale = Vector3.ONE * 0.0005
	cam.add_child(_warm_node)
	for i in 2:
		_add_ring(Vector3.ZERO, Basis.IDENTITY, Vector3.ZERO, Color.WHITE, 1.0, 0.5)
		_fx.pop_back().node.reparent(_warm_node, false)
	_parachute(Vector3.ZERO)
	_fx.pop_back().node.reparent(_warm_node, false)
	_new_missile().reparent(_warm_node, false)
	_shock(Vector3.ZERO, 1.0, 1.0, Color.WHITE)
	_fx.pop_back().node.reparent(_warm_node, false)
	for kind in [Missile.Kind.LANCE, Missile.Kind.MULTI, Missile.Kind.AGILE, Missile.Kind.BURST]:      # 先算好網格
		Arms.missile(kind)
	Arms.crater()
	for mesh: Mesh in [_inside, _canopy] + ["BOMBER", "BOMBER_ALLY", "AIRSHIP", "TRANSPORT", "TROOPS", "ROTOR", "HELI", "TRUCK_ALLY"].map(UnitMesh.mesh):      # 中途才進場的單位也先建好
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		_warm_node.add_child(mi)
	for kind: String in TargetMesh.KINDS:      # 優先目標可能中途才出現，網格先算好（合計約 30 毫秒）
		UnitMesh.mesh(kind)
		for part: Array in TargetMesh.PARTS[kind]:
			UnitMesh.mesh(part[0])
	var flash := MeshInstance3D.new()
	flash.mesh = _quad
	flash.material_override = _muzzle_mat
	_warm_node.add_child(flash)
	for i in 14:      # 先備好一批拖尾，第一次灑熱焰彈就不用現做
		var r := _ribbon(1.0, Color.WHITE, 1.0)
		r.emitting = false
		_loose.append(r)


func _parachute(at: Vector3) -> void:
	var eye := cam.global_position
	if eye.distance_to(at) < 65.0:      # 別在鏡頭旁邊張開，否則整個畫面被飛行員擋住
		at = eye + (eye.direction_to(at - Vector3.UP * 25.0) * 65.0 + Vector3.UP * 8.0)
	var mi := MeshInstance3D.new()
	mi.mesh = UnitMesh.mesh("CHUTE")
	mi.position = at
	add_child(mi)
	_fx.append({"kind": "chute", "node": mi, "pos": at, "vel": Vector3(4, -9, 0), "t": 0.0, "life": 60.0})


# ---------------------------------------------------------------- 每幀更新

func pose(f: Fighter, a: float) -> Vector3:
	return f.prev_pos.lerp(f.pos, a)


func plane_basis(f: Fighter, a: float) -> Basis:
	return Basis(f.prev_basis.get_rotation_quaternion().slerp(f.basis.get_rotation_quaternion(), a))


## 飛彈目前的位置，給鏡頭跟拍
func missile_pos(m: Missile, a: float) -> Vector3:
	return m.prev_pos.lerp(m.pos, a)


## dt = 遊戲時間（慢動作時會變小），real = 真實時間，a = 兩個模擬步之間的內插
func render(dt: float, real: float, a: float) -> void:
	_clock += dt
	if _warm_node:
		_warm_left -= 1
		if _warm_left <= 0:
			_warm_node.queue_free()
			_warm_node = null
	_muster()
	for f: Fighter in _boost.keys():
		_boost[f] -= dt
		if _trails.has(f) and _trails[f].size() > 1:
			for k in 2:
				_trails[f][k].width = 4.2 if _boost[f] > 0.0 else 2.3
		if _boost[f] <= 0.0:
			_boost.erase(f)
	rig.update(dt, real, a)
	var eye := cam.global_position
	for f: Fighter in _planes:
		var node: Node3D = _planes[f]
		node.visible = f.flying()
		if not f.flying():
			continue
		if _trails[f].is_empty():
			_new_trails(f)
		node.position = pose(f, a)
		node.basis = plane_basis(f, a)
		if f.npc and eye.distance_squared_to(f.pos) > 3.0e7 and _trails[f][0].emitting:      # 5.5 公里外的正規軍只剩一個小點，細節不更新
			continue
		var body: Node3D = node.get_child(0)
		if sim.new_chase and not f.inert:      # 拉桿時機頭先抬起來，航跡才跟上，不會像在軌道上滑
			var aoa := clampf(f.turn_accel.dot(f.basis.y) / maxf(f.speed, 1.0) / BattleSim.TURN_RATE, -0.3, 1.2) * 0.2
			body.rotation.x = lerpf(body.rotation.x, 0.0 if rig.in_cockpit() and f == rig.subject else aoa, 1.0 - exp(-8.0 * dt))
		_steer(f, body, eye)
		var muzzle: Node3D = body.get_node("Muzzle")
		muzzle.visible = f.firing and dt > 0.0 and fmod(_clock, 0.075) < 0.045
		muzzle.scale = Vector3.ONE * randf_range(1.8, 3.0)
		if body.has_node("Cockpit"):
			var inside := rig.in_cockpit() and f == rig.subject
			var rear := inside and f == sim.seat
			body.get_node("Cockpit").visible = inside and not rear
			if body.has_node("Back"):
				body.get_node("Back").visible = rear
				if f == sim.seat:
					_tail_gun(f, body, dt)
					_rail_gun(body, dt)
				if rear:
					(body.get_node("Back") as BackSeat).face_back(cam.global_basis.z.dot(node.basis.z.normalized()) < -0.15)
					_crew(f, body.get_node("Back"), a, dt)
			body.get_node("Canopy").visible = not inside
		for jet: MeshInstance3D in body.get_node("Burner").get_children():
			var length := clampf(f.throttle * 1.3, 0.25, 1.4) * randf_range(0.94, 1.06)
			if _boost.has(f):      # 節拍衝刺：後燃器全開
				length *= 1.9
			var bore: float = [1.0, 1.05, 1.5, 0.9][_job(f)]
			jet.scale = Vector3(bore, length, bore)
			jet.position.z = PlaneMeshBuilder.NOZZLES[0].z + 2.2 * length      # 縮短時仍貼著噴口
			jet.set_instance_shader_parameter("power", clampf(f.throttle * 1.6 - 0.35, 0.12, 1.25))
		if f.wind:
			body.get_node("WingL").transform = PlaneMeshBuilder.wing_pose(-1.0, f.sweep, f.prime, _job(f))
			body.get_node("WingR").transform = PlaneMeshBuilder.wing_pose(1.0, f.sweep, f.prime, _job(f))
		var aam: MultiMesh = body.get_node("Aam").multimesh
		var agm: MultiMesh = body.get_node("Agm").multimesh
		var full: Vector2i = body.get_meta("full")      # 掛架照比例減少，打完剛好全空
		if f.missiles > full.x or f.agm > full.y:
			full = Vector2i(maxi(full.x, f.missiles), maxi(full.y, f.agm))
			body.set_meta("full", full)
		aam.visible_instance_count = mini(ceili(float(f.missiles) / full.x * aam.instance_count), aam.instance_count)
		agm.visible_instance_count = mini(ceili(float(f.agm) / full.y * agm.instance_count), agm.instance_count)
		for i in 2:
			var tip := PlaneMeshBuilder.wingtip(f.team == 1, f.wind, f.prime, f.sweep, _role(f), _job(f)) * PLANE_SCALE
			tip.x *= i * 2 - 1
			# 拉高 G 時翼尖凝結尾才明顯，機動一眼看得出來
			_trails[f][i].color.a = move_toward(_trails[f][i].color.a, 0.7 if f.accel < -12.0 else (0.6 if BattleSim.is_ace(f) else 0.3), dt * 1.5)
			_trails[f][i].advance(node.transform * tip, dt, eye)
		if f.wind or f.drift:
			_slip_air(f, node.transform, dt, eye)
		_wounds(f, node, dt, eye)
	_seat_feel(dt, real, eye)
	_update_beacon(dt)
	_move_sites(dt)
	_barrage(dt)
	if _awacs:
		var turn := _clock * 0.07
		_awacs.position = Vector3(cos(turn) * 1500.0, 3900.0, 6800.0 + sin(turn) * 1500.0)
		_awacs.rotation = Vector3(0, PI - turn, 0.22)
		_awacs.get_node("DISH").rotation.y = _clock * 0.6
	_burn_t -= dt
	if _burn_t <= 0.0:
		_burn_t = 0.8
		for g: Ground in _sites:
			if g.hp <= 0.0 and g.place == "land":
				_add_ball(g.pos + Vector3(randf_range(-15, 15), 15, randf_range(-15, 15)), Vector3(18, 60, 6), Color(0.09, 0.085, 0.085),
					170.0 if g.kind != "SAM" and g.kind != "AAA" else 80.0, 5.5, 1.0, false)
	_update_missiles(dt, a, eye)
	_loose = _loose.filter(func(r: Ribbon) -> bool:
		if r.advance(Vector3.ZERO, dt, eye):
			return true
		r.hide()
		_spare.append(r)
		return false)
	ambience.update(dt, eye)
	_update_fx(dt, eye)
	_update_tracers(dt, a, eye)
	_update_streaks(dt, eye)


## 任務光柱：同時只有一道，下一個目標下達時換位置
func _raise_beacon(at: Vector3) -> void:
	if _beacon and _beacon.get_meta("done", 0.0) == 0.0:
		_beacon.queue_free()
	elif _beacon:      # 上一道還在炸開，讓它自己消完
		_spent.append(_beacon)
	_beacon = null
	var tube := CylinderMesh.new()
	tube.top_radius = 1.0
	tube.bottom_radius = 1.0
	tube.height = 1.0
	tube.cap_top = false
	tube.cap_bottom = false
	tube.radial_segments = 24
	tube.rings = 1
	var st := SurfaceTool.new()      # 底部移到原點，著色器再拉高
	st.append_from(tube, 0, Transform3D(Basis.IDENTITY, Vector3.UP * 0.5))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/beacon.gdshader")
	m.render_priority = 2
	m.set_shader_parameter("born", 0.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-700, 0, -700), Vector3(1400, 14000, 1400))
	mi.position = Vector3(at.x, maxf(Terrain.height(at), 0.0) - 5.0, at.z)
	add_child(mi)
	_beacon = mi
	for i in 3:
		_add_ring(mi.position + Vector3.UP * (30.0 + i * 120.0), Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO, Color(1.0, 0.3, 0.2), 420.0 - i * 90.0, 1.4 + i * 0.3, 0.8)


func _beacon_done(at: Vector3) -> void:
	if _beacon == null:
		return
	_beacon.set_meta("done", 0.001)
	for i in 4:
		_add_ring(_beacon.position + Vector3.UP * (20.0 + i * 220.0), Basis(Vector3.RIGHT, PI * 0.5), Vector3.UP * 40.0, Color(0.35, 0.75, 1.0), 760.0 - i * 110.0, 1.8 + i * 0.2, 0.9)
	_add_ball(at + Vector3.UP * 30.0, Vector3.ZERO, Color(0.4, 0.75, 1.0), 420.0, 0.5, 2.6, true)


func _update_beacon(dt: float) -> void:
	_spent = _spent.filter(func(b: MeshInstance3D) -> bool: return _age_beacon(b, dt))
	if _beacon and not _age_beacon(_beacon, dt):
		_beacon = null


## 回傳 false 表示已經消失
func _age_beacon(b: MeshInstance3D, dt: float) -> bool:
	var m: ShaderMaterial = b.material_override
	var born := minf(b.get_meta("born", 0.0) + dt * 1.8, 1.0)
	b.set_meta("born", born)
	m.set_shader_parameter("born", ease(born, 0.35))
	var done: float = b.get_meta("done", 0.0)
	if done > 0.0:
		done += dt / 1.5
		b.set_meta("done", done)
		m.set_shader_parameter("done", done)
		if done >= 1.0:
			b.queue_free()
			return false
	return true


## 尾部機砲塔：轉向 sim.turret_dir；開火時兩管輪流噴火、拋殼，打久了砲管燒紅
func _tail_gun(f: Fighter, body: Node3D, dt: float) -> void:
	var gun: MeshInstance3D = body.get_node("Turret")
	var to: Variant = sim.get("turret_dir")
	var aim := Vector3.BACK
	if to is Vector3 and (to as Vector3).length_squared() > 0.01:
		aim = (f.basis.inverse() * (to as Vector3)).normalized()
		aim.y = maxf(aim.y, -0.28)      # 不會打到自己的機背
	var turn := gun.basis.get_rotation_quaternion().slerp(Basis.looking_at(aim.normalized(), Vector3.UP if absf(aim.y) < 0.97 else Vector3.FORWARD).get_rotation_quaternion(), 1.0 - exp(-22.0 * dt))
	gun.basis = Basis(turn).scaled(Vector3.ONE * 1.15)
	var heat: Variant = sim.get("gun_heat")
	gun.set_instance_shader_parameter("glow", pow(heat, 2.2) * 3.4 if heat is float else 0.0)
	var hot: Variant = sim.get("turret_hot")
	gun.position = BackSeat.TURRET
	if not (hot is float and hot > 0.0) or dt <= 0.0:
		return
	_turret_t -= dt
	if _turret_t > 0.0:
		return
	_turret_t = 0.045
	_turret_side = -_turret_side
	gun.position = BackSeat.TURRET + gun.basis.z * 0.07      # 後座力
	var world := body.global_transform * gun.transform
	world.origin -= f.vel() * dt      # 火花這一幀還會再往前走一步
	var tip := world * Vector3(_turret_side * 0.15, 0.08, -2.0)
	_add_ball(tip, f.vel(), Color(1.0, 0.78, 0.42), randf_range(1.5, 2.4), 0.05, 2.6, true)
	_add_ball(tip, f.vel() * 0.94, Color(0.5, 0.5, 0.52), 0.9, 0.35, 1.0, false)
	_add_ball(world * Vector3(_turret_side * 0.4, 0.1, 0.0), f.vel() * 0.9 + world.basis.x.normalized() * _turret_side * 9.0 + f.basis.y * 7.0, Color(0.95, 0.66, 0.22), 0.34, 0.9, 1.3, false)
	_blaze = _blaze.max(Vector3(0.9, 0.55, 0.25))
	sfx.play_at("gun", f.pos, cam.global_position, -3.0)


## 前座的燕子：看向正在處理的東西，身體隨過載晃動
func _crew(f: Fighter, back: BackSeat, a: float, dt: float) -> void:
	var at := Vector3.ZERO
	var m := sim.incoming(f)
	var foe: Fighter = f.threat if f.threat and f.threat.flying() else (f.target if f.target and f.target.flying() else null)
	if m:
		at = missile_pos(m, a)
	elif foe:
		at = pose(foe, a)
	elif f.goal and f.goal.alive():
		at = f.goal.pos
	var look := f.basis.inverse() * (at - f.pos) if at != Vector3.ZERO else Vector3.ZERO
	var pull := f.basis.inverse() * f.turn_accel * (8.0 / maxf(f.speed * BattleSim.TURN_RATE, 1.0))
	back.animate(look, pull + Vector3.UP, dt)


## 坐在後座的身體感：飛彈逼近時紅燈越閃越快、機身跟著震；熱焰彈和齊射的光照進艙內；王牌時刻的藍邊
func _seat_feel(dt: float, real: float, eye: Vector3) -> void:
	var f := sim.seat
	var near := 1.0e9
	if f and f.flying():
		for m in sim.missiles:
			if m.target == f and not m.dead:
				near = minf(near, m.pos.distance_to(f.pos))
	var hot := near < 9000.0
	var urge := 1.0 - clampf(near / 3200.0, 0.0, 1.0)
	_alarm_t += real * lerpf(1.7, 5.5, urge)
	var beat := pow(maxf(sin(_alarm_t * TAU), 0.0), 0.6)
	_alarm = move_toward(_alarm, beat * lerpf(0.55, 1.0, urge) if hot else 0.0, real * 14.0)
	_blaze *= exp(-3.2 * real)
	if hot and rig.in_cockpit() and rig.subject == f:
		rig.shake(0.1 + 0.34 * urge * beat)
	var mat := BackSeat.material()
	mat.set_shader_parameter("alarm", _alarm)
	mat.set_shader_parameter("blaze", _blaze)
	var wild := sim.rush != BattleSim.Rush.NONE
	_rush_k = move_toward(_rush_k, 1.0 if wild else 0.0, real * (4.0 if wild else 1.6))
	_surge = move_toward(_surge, 0.0, real * 0.75)
	_flow += real * (0.16 + _surge * 0.5 + (0.22 if sim.rush == BattleSim.Rush.DIVE else 0.0))
	if f and wild and _trails.has(f) and _trails[f].size() > 1:      # 全攻擊時翼尖拉出亮藍長帶，機外看特別明顯
		for k in 2:
			_trails[f][k].color = Color(0.45, 0.82, 1.0, 1.0)
			_trails[f][k].width = 3.4
	elif f and _trails.has(f) and _trails[f].size() > 1 and _trails[f][0].width > 3.0:
		for k in 2:
			_trails[f][k].color = _air(f)
			_trails[f][k].width = 2.3
	_rush_flash = move_toward(_rush_flash, 0.0, real * 2.4)
	_rush.visible = (_rush_k > 0.001 or _rush_flash > 0.001) and rig.subject == f
	if _rush.visible:
		_rush.material.set_shader_parameter("strength", _rush_k)
		_rush.material.set_shader_parameter("surge", _surge * _surge)
		_rush.material.set_shader_parameter("flow", _flow)
		_rush.material.set_shader_parameter("flash", _rush_flash * _rush_flash)


## 特殊飛彈的彈體、尾焰和煙跡。遠看靠煙跡分辨：長程筆直粗白、多目標一節一節、高機動螺旋、空爆又黑又濃
func _dress(m: Missile, holder: Node3D, tr: Ribbon) -> void:
	var body: MeshInstance3D = holder.get_child(0)
	var flame: MeshInstance3D = holder.get_child(1)
	body.mesh = Arms.missile(m.kind)
	holder.scale = Vector3.ONE * 1.5
	var tint: Color = SIDE[m.team].lerp(Color.WHITE, 0.25)
	tr.max_points = 190
	match m.kind:
		Missile.Kind.LANCE:
			flame.position.z = 10.0
			flame.scale = Vector3(1.5, 2.6, 1.5)
			tr.width = 5.2
			tr.grow = 15.0
			tr.fade_time = 8.0
			tr.color = Color(tint.lerp(Color.WHITE, 0.45), 1.0)
		Missile.Kind.MULTI:
			flame.position.z = 5.0
			tr.width = 1.5
			tr.grow = 5.0
			tr.fade_time = 3.2
			tr.color = Color(tint, 0.8)
		Missile.Kind.AGILE:
			flame.position.z = 4.6
			flame.scale = Vector3(0.7, 1.0, 0.7)
			tr.width = 2.1
			tr.grow = 3.4
			tr.fade_time = 3.8
			tr.spacing = 8.0
			tr.max_points = 260
			tr.color = Color(tint, 0.95)
		Missile.Kind.BURST:
			flame.position.z = 6.4
			flame.scale = Vector3(1.4, 1.7, 1.4)
			tr.width = 6.0
			tr.grow = 26.0
			tr.fade_time = 6.0
			tr.color = Color(Color(0.16, 0.14, 0.14).lerp(SIDE[m.team], 0.22), 0.92)


## 特殊飛彈命中或引爆時各自的樣子
func _special_blast(m: Missile) -> void:
	var tint: Color = SIDE[m.team]
	match m.kind:
		Missile.Kind.LANCE:      # 貫穿：亮點之後火舌沿原方向噴出去
			_add_ball(m.pos, Vector3.ZERO, Color(1.0, 0.95, 0.85), 260.0, 0.3, 3.0, true)
			for i in 9:
				_add_ball(m.pos + m.dir * i * 16.0, m.dir * (90.0 + i * 46.0), Color(1.0, 0.62, 0.2), 52.0 - i * 3.5, 0.9 + i * 0.07, 1.8, false, true)
			_add_ring(m.pos, Basis.looking_at(m.dir if absf(m.dir.y) < 0.98 else Vector3.FORWARD), m.dir * 60.0, tint, 170.0, 0.9, 0.9)
		Missile.Kind.MULTI:      # 連續幾個小爆炸散開
			for i in 5:
				_fx.append({"kind": "fuse", "pos": m.pos + Vector3(randf_range(-38, 38), randf_range(-26, 26), randf_range(-38, 38)), "vel": Vector3.ZERO, "t": 0.0, "life": 0.07 + i * 0.09, "power": 0.5})
		Missile.Kind.AGILE:      # 兩道交叉的細環
			_add_ball(m.pos, Vector3.ZERO, Color(0.9, 0.97, 1.0), 150.0, 0.18, 3.2, true)
			_add_ring(m.pos, Basis(Vector3.UP, 0.8), Vector3.ZERO, tint, 105.0, 0.55, 1.0)
			_add_ring(m.pos, Basis(Vector3.RIGHT, 1.3), Vector3.ZERO, tint, 105.0, 0.55, 1.0)
		Missile.Kind.BURST:      # 整片空間被掀開：殼狀爆風、火環、久留的黑煙
			_shock(m.pos, 120.0, 1.3, Color(1.0, 0.72, 0.45, 1.0))
			_shock(m.pos, 120.0, 0.8, Color(tint, 0.9))
			_add_ball(m.pos, Vector3.ZERO, Color(1.0, 0.85, 0.6), 380.0, 0.35, 3.0, false)
			_explode(m.pos, 2.2)
			for i in 18:
				var d := Vector3(cos(TAU * i / 18.0), randf_range(-0.12, 0.12), sin(TAU * i / 18.0))
				_add_ball(m.pos + d * 40.0, d * randf_range(150, 200), Color(1.0, 0.5, 0.14), randf_range(34, 50), randf_range(1.3, 2.0), 1.7, false, true)


func _shock(at: Vector3, size: float, life: float, tint: Color) -> void:
	if _shell == null:
		_shell = SphereMesh.new()
		_shell.radius = 1.0
		_shell.height = 2.0
		_shell.radial_segments = 32
		_shell.rings = 16
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/shock.gdshader")
		mat.set_shader_parameter("noise", World.ground_noise())
		mat.render_priority = 2
		_shell.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = _shell
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	mi.scale = Vector3.ONE * 0.01
	mi.set_instance_shader_parameter("tint", tint)
	add_child(mi)
	_fx.append({"kind": "shock", "node": mi, "pos": at, "vel": Vector3.ZERO, "t": 0.0, "life": life, "size": size})


## 燕子的軌道砲：砲口電光、光束貫穿到地面、爆風掀起一圈土浪，留下彈坑
func _rail_shot(f: Fighter, pos: Vector3, to: Vector3) -> void:
	var from := pos
	if _planes.has(f):
		from = _planes[f].get_child(0).global_transform * Arms.MUZZLE
	_rail_heat = 0.0
	_rail_kick = 1.0
	sfx.play_at("boom", pos, cam.global_position, 6.0)
	if _beam_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for v: Array in [[-1, 0], [1, 0], [1, 1], [-1, 0], [1, 1], [-1, 1]]:
			st.set_uv(Vector2(v[0] * 0.5 + 0.5, v[1]))
			st.add_vertex(Vector3(v[0], v[1], 0))
		_beam_mesh = st.commit()
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/beam.gdshader")
		mat.set_shader_parameter("noise", World.ground_noise())
		mat.render_priority = 2
		_beam_mesh.surface_set_material(0, mat)
	var beam := MeshInstance3D.new()
	beam.mesh = _beam_mesh
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.custom_aabb = AABB(Vector3(-50, -50, -50), Vector3(100, from.distance_to(to) + 100.0, 100))
	var axis := from.direction_to(to)
	var side := axis.cross(Vector3.UP if absf(axis.y) < 0.95 else Vector3.RIGHT).normalized()
	beam.transform = Transform3D(Basis(side, axis, side.cross(axis)), from)
	beam.set_instance_shader_parameter("reach", from.distance_to(to))
	add_child(beam)
	_fx.append({"kind": "beam", "node": beam, "pos": from, "vel": Vector3.ZERO, "t": 0.0, "life": 0.8})
	_add_ball(from, f.vel(), Color(0.6, 0.86, 1.0), 46.0, 0.14, 3.2, true)
	for i in 3:
		_add_ring(from + axis * (10.0 + i * 42.0), Basis.looking_at(axis if absf(axis.y) < 0.98 else Vector3.FORWARD), f.vel() * 0.8, Color(0.55, 0.85, 1.0), 46.0 + i * 22.0, 0.45 + i * 0.12, 1.0)
	_blaze = _blaze.max(Vector3(1.2, 2.0, 3.4))
	rig.shake(0.9)
	# 地面
	var ground := Terrain.height(to)
	var foot := Vector3(to.x, maxf(ground, 0.0), to.z)
	_add_ball(foot + Vector3.UP * 12.0, Vector3.ZERO, Color(0.7, 0.9, 1.0), 420.0, 0.26, 3.2, false)
	_shock(foot, 190.0, 0.9, Color(0.6, 0.85, 1.0, 1.0))
	_add_ring(foot + Vector3.UP * 7.0, Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO, Color(0.85, 0.94, 1.0), 380.0, 1.0, 0.8)
	_explode(foot + Vector3.UP * 8.0, 1.8)
	var wet := ground <= 0.5
	for i in 16:      # 貼地外推的土浪，海上是水霧
		var d := Vector3(cos(TAU * i / 16.0), 0.1, sin(TAU * i / 16.0))
		_add_ball(foot + d * 24.0 + Vector3.UP * 6.0, d * randf_range(120, 170), Color(0.78, 0.84, 0.88) if wet else Color(0.33, 0.28, 0.2), randf_range(36, 62), randf_range(1.6, 2.6), 1.0, false)
	for i in 8:      # 往上噴的土柱
		_add_ball(foot, Vector3(randf_range(-22, 22), randf_range(90, 230), randf_range(-22, 22)), Color(0.8, 0.86, 0.9) if wet else Color(0.2, 0.165, 0.12), randf_range(28, 46), randf_range(1.4, 2.3), 1.0, false)
	if wet:
		return
	var pit := MeshInstance3D.new()
	pit.mesh = Arms.crater()
	var up := Vector3(Terrain.height(foot - Vector3(25, 0, 0)) - Terrain.height(foot + Vector3(25, 0, 0)), 50.0, Terrain.height(foot - Vector3(0, 0, 25)) - Terrain.height(foot + Vector3(0, 0, 25))).normalized()
	var x := up.cross(Vector3.BACK).normalized()
	pit.transform = Transform3D(Basis(x, up, x.cross(up)).rotated(up, randf() * TAU), foot)
	pit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pit.visibility_range_end = 7000.0
	add_child(pit)
	_pits.append(pit)
	if _pits.size() > 16:
		_pits.pop_front().queue_free()


## 機腹軌道砲：俯衝時兩軌分開、電容亮起；每一發之後先暗掉再充起來，砲身後座
func _rail_gun(body: Node3D, dt: float) -> void:
	var live := sim.rush == BattleSim.Rush.DIVE and sim.rail_left > 0
	_rail_open = move_toward(_rail_open, 1.0 if live else 0.0, dt * 2.2)
	_rail_heat = move_toward(_rail_heat, 1.0 if live else 0.0, dt * (2.4 if live else 1.2))
	_rail_kick = move_toward(_rail_kick, 0.0, dt * 3.6)
	var glow := 0.05 + _rail_heat * _rail_heat * (2.2 + 0.7 * sin(_clock * 46.0) * _rail_heat)
	for id: String in ["RailMount", "RailL", "RailR"]:
		var mi: MeshInstance3D = body.get_node(id)
		mi.set_instance_shader_parameter("glow", glow)
		if id != "RailMount":
			mi.position = Vector3((-1.0 if id == "RailL" else 1.0) * _rail_open * 0.075, 0, _rail_kick * 0.55)
	if live and _rail_heat > 0.5 and randf() < dt * 30.0:      # 軌間跳動的電花
		_add_ball(body.global_transform * Vector3(0, -0.86, randf_range(-9.5, -3.0)) - sim.seat.vel() * dt, sim.seat.vel(), Color(0.55, 0.85, 1.0), randf_range(1.6, 3.4), 0.07, 3.0, true)


## 甩掉的飛彈從座艙罩旁邊擦過去，拖著一道煙衝到前方
func _near_miss(f: Fighter) -> void:
	var s := 1.0 if randf() < 0.5 else -1.0
	var mi := MeshInstance3D.new()
	mi.mesh = _rocket
	mi.basis = Basis.looking_at(f.fwd()).scaled(Vector3.ONE * 1.6)
	add_child(mi)
	var from := f.pos + f.basis * Vector3(s * 24.0, 11.0, 210.0)
	_fx.append({"kind": "flyby", "node": mi, "pos": from, "vel": f.vel() + f.basis * Vector3(-s * 7.0, 4.0, -430.0), "t": 0.0, "life": 2.6,
		"trail": _ribbon(2.4, Color(SIDE[1].lerp(Color.WHITE, 0.5), 0.9), 2.6, 9.0)})
	sfx.play_at("launch", f.pos, cam.global_position, 4.0)
	rig.shake(0.9)


## 不看數字也知道傷得多重：七成以下一縷薄煙，三成五以下濃煙帶火，快墜毀時開始掉碎片
func _wounds(f: Fighter, node: Node3D, dt: float, eye: Vector3) -> void:
	var left := f.hp / f.max_hp
	if left > 0.7:
		if _smoke[f]:      # 補給修好了
			_smoke[f].emitting = false
			_loose.append(_smoke[f])
			_smoke[f] = null
		return
	if _smoke[f] == null:
		_smoke[f] = _ribbon(2.2, Color(0.75, 0.75, 0.76, 0.32), 1.5, 9.0)
	var r: Ribbon = _smoke[f]
	var bad := 1.0 - smoothstep(0.2, 0.4, left)
	r.width = lerpf(2.2, 5.5, bad)
	r.grow = lerpf(9.0, 24.0, bad)
	r.fade_time = lerpf(2.1, 4.6, bad)
	r.color = Color(0.72, 0.72, 0.73, 0.32).lerp(Color(0.07, 0.065, 0.065, 0.85), bad)
	var tail := node.transform * Vector3(0, 0, 15)
	r.advance(tail, dt, eye)
	if left > 0.35 or dt <= 0.0 or eye.distance_squared_to(f.pos) > 2.5e7:
		return
	if randf() < dt * lerpf(9.0, 20.0, 1.0 - left / 0.35):
		_add_ball(tail - node.basis.z.normalized() * 9.0, f.vel() * 0.82, Color(1.0, randf_range(0.45, 0.62), 0.12), randf_range(8, 15), 0.4, 2.0, false, true)
	if left < 0.15 and randf() < dt * 1.6:
		_fx.append({"kind": "debris", "pos": tail, "vel": f.vel() * 0.6 + Vector3(randf_range(-30, 30), randf_range(-10, 30), randf_range(-30, 30)), "t": 0.0, "life": randf_range(0.8, 1.6),
			"trail": _ribbon(1.2, Color(0.16, 0.14, 0.13, 0.8), 0.8, 4.0)})


## 被擊落的飛機拖著黑煙一路栽下去；王牌動手時更多、更久，天上會掛滿墜落的軌跡
func _plunge(at: Vector3, v: Vector3, by_ace: bool) -> void:
	var r := _ribbon(7.0 if by_ace else 5.0, Color(0.06, 0.055, 0.055, 0.88), 9.0 if by_ace else 4.5, 26.0)
	r.max_points = 120
	r.spacing = 34.0
	_fx.append({"kind": "wreck", "pos": at, "vel": v * 0.7, "t": 0.0, "life": 13.0 if by_ace else 7.0, "trail": r})


## 會動的單位跟著模擬走；沉船慢慢下沉，墜毀的直升機和無人機直接消失
func _move_sites(dt: float) -> void:
	for g: Ground in _sites:
		var n: Node3D = _sites[g]
		if g.kind not in UnitMesh.KINDS:
			continue
		var big := g.kind in ["AIRSHIP", "BOMBER", "EYE"]
		if g.gone and g.kind == "HELI" and g.team == 0:
			_touch_down(g, n, dt)
		elif g.gone or g.hp <= 0.0 and g.place == "air" and not big:
			n.hide()
		elif big and g.hp <= 0.0:
			_going_down(g, n, dt)
		elif g.hp <= 0.0:
			if g.place == "sea":
				n.position.y -= dt * 2.5
				n.rotation.z = minf(n.rotation.z + dt * 0.03, 0.5)
		else:
			if g.kind in ["EWR", "EYE"] and n.has_node("Field"):
				n.get_node("Field").rotation.y = n.get_node("Spin").rotation.y
			n.position = g.pos - Vector3.UP * 6.0
			n.rotation.y = atan2(-g.heading.x, -g.heading.z)
			UnitMesh.animate(n, g, _clock)
			if g.kind == "AIRSHIP":
				_ship_smoke(g, n, dt)
			elif g.kind == "JAMMER":
				_jam_waves(g, n, dt)


## 電戰車向外推出一圈圈干擾波，靠近時看得到空氣在抖
func _jam_waves(g: Ground, n: Node3D, dt: float) -> void:
	if dt <= 0.0 or g.pos.distance_squared_to(cam.global_position) > 1.0e8:
		return
	var t: float = n.get_meta("jam", 0.0) - dt
	if t <= 0.0:
		t = 0.7
		var tilt := Basis(Vector3.RIGHT, PI * 0.5 + randf_range(-0.12, 0.12))
		_add_ring(n.position + Vector3.UP * 44.0, tilt, Vector3.UP * 5.0, Color(1.0, 0.4, 0.5), randf_range(420, 620), 2.6, 0.5)
	n.set_meta("jam", t)


## 受損冒煙：血量低於六成開始，越低越濃，從固定的幾個破口冒出來
func _ship_smoke(g: Ground, n: Node3D, dt: float) -> void:
	if not n.has_meta("full"):
		n.set_meta("full", g.hp if g.team else BattleSim.AIRSHIP_HP * (1.0 + 0.35 * (sim.mission.airship - 1)))
	var hurt := 1.0 - g.hp / float(n.get_meta("full"))
	if hurt < 0.4 or randf() > dt * 9.0 * hurt:
		return
	var hole: Vector3 = [Vector3(18, 13, 20), Vector3(-56, 9, 70), Vector3(-12, 13, -60), Vector3(56, 9, -66)][randi() % clampi(int(hurt * 5.0) - 1, 1, 4)]
	_add_ball(n.transform * hole, Vector3(randf_range(-6, 6), 26, 0) - g.heading * 30.0, Color(0.1, 0.095, 0.09), randf_range(38, 60), 3.6, 1.0, false)
	if randf() < 0.4:
		_add_ball(n.transform * hole, Vector3.UP * 10.0, Color(1.0, 0.55, 0.14), randf_range(12, 20), 0.5, 1.7, false, true)


## 空降部隊抵達：直升機降到地面，士兵下機散開
func _touch_down(g: Ground, n: Node3D, dt: float) -> void:
	if n.has_node("Troops"):
		return
	var floor := maxf(Terrain.height(n.position), 0.0) - 0.8
	n.position.y = move_toward(n.position.y, floor, dt * clampf((n.position.y - floor) * 0.6, 5.0, 45.0))
	n.position += g.heading * dt * clampf((n.position.y - floor) * 0.12, 0.0, 14.0)
	UnitMesh.animate(n, g, _clock)
	if n.position.y - floor < 26.0 and dt > 0.0 and randf() < dt * 14.0:      # 旋翼吹起的塵土
		var out := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
		_add_ball(Vector3(n.position.x, floor + 4.0, n.position.z) + out * 16.0, out * 26.0 + Vector3.UP * 3.0, Color(0.42, 0.37, 0.28), randf_range(16, 28), 1.6, 1.0, false)
	if n.position.y - floor < 0.05:
		var troops := MeshInstance3D.new()
		troops.mesh = UnitMesh.mesh("TROOPS")
		troops.position.y = 0.8
		troops.name = "Troops"
		n.add_child(troops)


## 轟炸機拖著黑煙墜落；蒼穹號是受損脫離，掉頭緩緩下降離開
func _going_down(g: Ground, n: Node3D, dt: float) -> void:
	if not n.visible or dt <= 0.0:
		return
	var t: float = n.get_meta("down", 0.0) + dt
	n.set_meta("down", t)
	if g.kind in ["BOMBER", "EYE"]:
		n.position += (g.heading * g.speed * 0.85 + Vector3.DOWN * minf(t * 42.0, 260.0)) * dt
		n.rotation.x = maxf(n.rotation.x - dt * 0.16, -0.9)
		n.rotation.z += dt * 0.5
		if n.position.y < maxf(Terrain.height(n.position), 0.0):
			_explode(n.position, 2.0)
			n.hide()
	elif g.team == 1:      # 敵方空中戰艦斷電下墜，沿途爆炸
		n.position += (g.heading * 40.0 + Vector3.DOWN * minf(t * 11.0, 120.0)) * dt
		n.rotation.x = maxf(n.rotation.x - dt * 0.035, -0.45)
		n.rotation.z += dt * 0.045
		if randf() < dt * 1.3:
			_explode(n.transform * Vector3(randf_range(-50, 50), 0, randf_range(-70, 90)), randf_range(0.8, 1.6))
		if n.position.y < maxf(Terrain.height(n.position), 0.0) - 25.0:
			for i in 4:
				_explode(n.position + Vector3(0, 30, (i - 1.5) * 50.0), 2.2)
			n.hide()
	else:
		n.position += (Vector3(0, -9, 0) + Vector3.BACK * minf(t * 6.0, 70.0)) * dt
		n.rotation.z = move_toward(n.rotation.z, 0.16, dt * 0.02)
		n.rotation.y = lerp_angle(n.rotation.y, PI, dt * 0.08)
	if randf() < dt * 11.0:
		_add_ball(n.position + Vector3(randf_range(-9, 9), 8, randf_range(-9, 9)), Vector3(0, 14, 0), Color(0.08, 0.075, 0.07), randf_range(45, 70), 4.0, 1.0, false)
		_add_ball(n.position, Vector3.ZERO, Color(1.0, 0.55, 0.14), 30.0, 0.6, 1.7, false, true)


## 機頭和航跡分開時，氣流從機翼整片剝離
func _slip_air(f: Fighter, at: Transform3D, dt: float, eye: Vector3) -> void:
	var slip := smoothstep(0.35, 0.95, f.fwd().angle_to(f.track))
	for i in 4:
		var r: Ribbon = _trails[f][i + 2]
		r.color.a = move_toward(r.color.a, slip * 0.36, dt * 3.0)
		r.advance(at * (Vector3([-4.2, -1.9, 1.9, 4.2][i], 0.2, [0.6, 3.0, 3.0, 0.6][i]) * PLANE_SCALE), dt, eye)


## 大角度掉頭的瞬間：一圈沿航跡擴散的壓縮氣流，加上甩出去的水氣
func _gust(f: Fighter) -> void:
	var dir := f.path()
	var side := dir.cross(Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized()
	var tint := Color(_air(f), 1.0).lerp(Color.WHITE, 0.55 if f.wind else 0.1) if f.wind or f.drift else Color.WHITE
	for i in 2 if f.wind or f.drift else 1:
		_add_ring(f.pos, Basis(side, dir.cross(side), dir), f.vel() * (0.35 + 0.3 * i), tint, 62.0 - 18.0 * i, 0.8 + 0.3 * i)
	for i in 9:
		var a := TAU * i / 9.0
		var out := side * cos(a) + dir.cross(side) * sin(a)
		_add_ball(f.pos + out * 9.0, f.vel() * 0.5 + out * 42.0, Color(0.93, 0.98, 1.0), 22.0, 0.7, 1.0, false)


## 被逼退的瞬間：兩機之間一閃，扁平的衝擊環朝 ACE 的方向推開，火花四濺
func _clash(f: Fighter, by: Fighter) -> void:
	var push := (f.pos - by.pos).normalized()
	var at := f.pos - push * 12.0
	var side := push.cross(Vector3.UP if absf(push.y) < 0.95 else Vector3.RIGHT).normalized()
	_add_ring(at, Basis(side, push.cross(side), push), f.vel() * 0.8 + push * 60.0, Color(1.0, 0.93, 0.85), 58.0, 0.45, 0.9)
	_add_ball(at, f.vel() * 0.8, Color(1.0, 0.95, 0.88), 60.0, 0.22, 1.6, false)
	for i in 6:
		var a := TAU * i / 6.0 + randf()
		var out := (side * cos(a) + push.cross(side) * sin(a)) * 120.0 + push * randf_range(20, 90)
		_fx.append({"kind": "debris", "pos": at, "vel": f.vel() * 0.8 + out, "t": 0.0, "life": 0.45,
			"trail": _ribbon(1.6, Color(1.0, 0.8, 0.5, 0.9), 0.3)})
	if f == rig.subject or by == rig.subject:
		rig.shake(1.2)


func _add_ring(at: Vector3, facing: Basis, v: Vector3, tint: Color, size: float, life: float, peak := 0.45) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _ring
	var m := _glow(tint, 1.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.basis = facing
	mi.position = at
	mi.scale = Vector3.ONE * 0.01
	add_child(mi)
	_fx.append({"kind": "ring", "node": mi, "mat": m, "pos": at, "vel": v, "t": 0.0, "life": life, "size": size, "peak": peak})


## 圓環網格，內外緣透明；半徑 1
static func _ring_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 48:
		var a := Vector3(cos(TAU * i / 48.0), sin(TAU * i / 48.0), 0)
		var b := Vector3(cos(TAU * (i + 1) / 48.0), sin(TAU * (i + 1) / 48.0), 0)
		for band: Array in [[0.72, 0.0, 0.94, 1.0], [0.94, 1.0, 1.0, 0.0]]:
			for v: Array in [[a, 0], [b, 0], [b, 2], [a, 0], [b, 2], [a, 2]]:
				st.set_color(Color(1, 1, 1, band[v[1] + 1]))
				st.add_vertex(v[0] * float(band[v[1]]))
	return st.commit()


func _new_missile() -> Node3D:
	var holder := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _rocket
	holder.add_child(mi)
	var flame := MeshInstance3D.new()      # 和戰機同一種噴焰，縮細拉長
	flame.mesh = _jet
	flame.rotation_degrees.x = -90
	flame.position.z = 7.2
	flame.scale = Vector3(0.75, 1.45, 0.75)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.set_instance_shader_parameter("power", 1.3)
	holder.add_child(flame)
	add_child(holder)
	return holder


func _update_missiles(dt: float, a: float, eye: Vector3) -> void:
	for m in sim.missiles:
		if not _missiles.has(m):
			var holder := _new_missile()
			holder.get_child(1).set_instance_shader_parameter("foe", float(m.team))
			var tr := _ribbon(2.6, Color(SIDE[m.team].lerp(Color.WHITE, 0.45), 0.85), 2.8, 8.0)
			tr.max_points = 110
			tr.spacing = 22.0
			if _volley > 0 and m.owner and m.owner == sim.seat:      # 王牌時刻：一排藍白光尾同時散開
				_volley -= 1
				holder.scale = Vector3.ONE * 1.5
				tr.width = 4.2
				tr.grow = 15.0
				tr.fade_time = 6.0
				tr.color = Color(0.62, 0.86, 1.0, 0.95)
				tr.max_points = 160
				_add_ball(m.pos, m.dir * m.speed * 0.8, Color(0.6, 0.85, 1.0), 42.0, 0.45, 2.6, true)
			if m.get("swarm"):      # 蜂群飛彈：小、細白煙、轉得急，煙跡要密才畫得出弧線
				holder.scale = Vector3.ONE * 0.6
				tr.width = 0.9
				tr.grow = 3.4
				tr.fade_time = 2.4
				tr.spacing = 11.0
				tr.max_points = 120
				tr.color = Color(0.97, 0.98, 1.0, 0.9)
				if m.owner:
					var port := m.owner.pos + m.owner.basis * Vector3((1 if m.id % 2 else -1) * 1.0, 2.3, 4.6)
					_add_ball(port, m.owner.vel() + m.owner.basis.y * 26.0, Color(0.95, 0.95, 0.96), 7.0, 0.7, 1.0, false)
					_add_ball(port, m.owner.vel() + m.owner.basis.y * 10.0, Color(1.0, 0.8, 0.5), 5.0, 0.12, 2.4, true)
					sfx.play_at("launch", m.owner.pos, eye, -9.0)
					_blaze = _blaze.max(Vector3(0.8, 0.7, 0.55))
			if m.kind != Missile.Kind.IR:
				_dress(m, holder, tr)
			if m.salvo:      # 齊射：又粗又長的白煙，火焰也放大
				holder.scale = Vector3.ONE * 2.2
				tr.width = 8.0
				tr.grow = 26.0
				tr.fade_time = 7.0
				tr.color = Color(SIDE[m.team].lerp(Color.WHITE, 0.6), 0.95)
				tr.max_points = 200
			_missiles[m] = {"node": holder, "trail": tr, "size": holder.scale.x}
	for m: Missile in _missiles.keys():
		var v: Dictionary = _missiles[m]
		if m.dead:
			if m.kind != Missile.Kind.IR and m.life > 0.0:
				_special_blast(m)
			v.node.queue_free()
			v.trail.emitting = false
			_loose.append(v.trail)
			_missiles.erase(m)
			continue
		var p := m.prev_pos.lerp(m.pos, a)
		v.node.position = p
		v.node.basis = Basis.looking_at(m.dir, Vector3.UP if absf(m.dir.y) < 0.98 else Vector3.RIGHT).scaled(Vector3.ONE * float(v.size))
		var tail := p - m.dir * 5.0
		if m.kind == Missile.Kind.AGILE:      # 側向噴口讓它繞著航線打轉，煙跡是螺旋
			var phase := m.flown * 24.0 + m.id
			tail += (v.node.basis.x.normalized() * cos(phase) + v.node.basis.y.normalized() * sin(phase)) * 12.0
		elif m.kind == Missile.Kind.MULTI and dt > 0.0 and p.distance_to(v.get("bead", Vector3.INF)) > 65.0:      # 一節一節的煙團
			v.bead = p
			_add_ball(tail, Vector3.ZERO, SIDE[m.team].lerp(Color.WHITE, 0.3), 25.0, 3.0, 1.0, false)
		elif m.kind == Missile.Kind.BURST and dt > 0.0 and randf() < dt * 26.0:
			_add_ball(tail, m.dir * m.speed * 0.3, Color(1.0, 0.52, 0.14), randf_range(9, 15), 0.5, 1.9, false, true)
		v.trail.advance(tail, dt, eye)


func _update_fx(dt: float, eye: Vector3) -> void:
	var keep: Array[Dictionary] = []
	var n := 0
	var due: Array[Dictionary] = []
	var fires: Array[Dictionary] = []
	for e in _fx:
		e.t += dt
		if e.t >= e.life or e.pos.y < 0.0:
			if e.has("node"):
				e.node.queue_free()
			if e.has("trail"):
				e.trail.emitting = false
				_loose.append(e.trail)
			if e.kind == "fuse":
				due.append(e)
			continue
		keep.append(e)
		var k: float = e.t / e.life
		e.pos += e.vel * dt
		if e.kind not in ["chute", "flyby"]:
			e.vel *= exp(-0.9 * dt)
		if e.kind in ["debris", "flare"]:
			e.vel.y -= 55.0 * dt
		elif e.kind == "wreck":
			e.vel.y -= 62.0 * dt
			if randf() < dt * 14.0 and eye.distance_squared_to(e.pos) < 4.0e7:
				fires.append(e)
			if e.pos.y < maxf(Terrain.height(e.pos), 0.0) + 8.0:
				e.t = e.life
				due.append({"pos": e.pos, "power": 1.1})
		if e.has("node"):
			e.node.position = e.pos
		if e.kind == "beam":
			e.node.set_instance_shader_parameter("age", k)
		elif e.kind == "shock":
			e.node.scale = Vector3.ONE * e.size * (1.0 - pow(1.0 - k, 2.6))
			e.node.set_instance_shader_parameter("age", k)
		elif e.kind == "icbm":
			e.vel.y += 60.0 * dt
			e.trail.advance(e.pos, dt, eye)
		elif e.kind in ["debris", "flyby", "wreck"]:
			e.trail.advance(e.pos, dt, eye)
		elif e.kind == "flare":
			n = _draw_ball(n, e, Color(e.tint, 1.0 - k * k), e.size * randf_range(0.8, 1.3))
		elif e.kind == "ring":
			e.mat.albedo_color.a = (1.0 - k) * (1.0 - k) * e.peak
			e.node.scale = Vector3.ONE * e.size * (0.12 + 0.88 * sqrt(k))
		elif e.kind == "ball":
			var c: Color = e.tint
			if e.fire:      # 火球由亮橘冷卻成黑煙
				c = c.lerp(Color(0.07, 0.06, 0.055), smoothstep(0.05, 0.34, k))
			n = _draw_ball(n, e, Color(c, (1.0 - k) * 0.9), e.size * (0.3 + 0.7 * sqrt(k)))
	n = _nav_lights(n, eye)
	_sprites.visible_instance_count = n
	_fx = keep
	for e in due:
		_explode(e.pos, e.power)
	for e in fires:
		_add_ball(e.pos, e.vel * 0.5, Color(1.0, 0.55, 0.13), randf_range(12, 22), 0.6, 1.9, false, true)


## 夜間航行燈：左紅右綠，機尾白燈閃爍。由 Weather 設定 night
var night := 0.0


func _nav_lights(n: int, eye: Vector3) -> int:
	for f: Fighter in _planes:
		if not f.flying():
			continue
		var away := eye.distance_to(f.pos)
		if away > 700.0 and away < 12000.0:      # 遠處的機影只剩尾焰的顏色，仍看得出敵我
			n = _draw_ball(n, {"kind": "flare", "spin": 0.0, "pos": f.pos - f.fwd() * 16.0}, Color(SIDE[f.team] * 1.5, 0.85 * smoothstep(700.0, 1500.0, away)), clampf(away * (0.0085 if BattleSim.is_ace(f) else 0.0055), 4.0, 50.0))
		if f.resupply and away < 9000.0 and fmod(_clock + f.id * 0.37, 0.9) < 0.16:      # 回去補彈的會打閃光燈
			n = _draw_ball(n, {"kind": "flare", "spin": 0.0, "pos": f.pos + f.basis.y * 9.0}, Color(1.9, 1.7, 1.1, 1.0), clampf(away * 0.02, 12.0, 90.0))
		if night < 0.25 and not f.resupply or away > 4000.0:
			continue
		var node: Node3D = _planes[f]
		var tip := PlaneMeshBuilder.wingtip(f.team == 1, f.wind, f.prime, f.sweep, _role(f), _job(f)) * PLANE_SCALE
		var size := clampf(away * 0.006, 1.2, 9.0)
		var glow := maxf(night, float(f.resupply))
		n = _draw_ball(n, {"kind": "flare", "spin": 0.0, "pos": node.transform * (tip * Vector3(-1, 1, 1))}, Color(1.6, 0.16, 0.1, glow), size)
		n = _draw_ball(n, {"kind": "flare", "spin": 0.0, "pos": node.transform * tip}, Color(0.12, 1.5, 0.35, glow), size)
		if fmod(_clock + f.id * 0.37, 1.3) < 0.12:
			n = _draw_ball(n, {"kind": "flare", "spin": 0.0, "pos": node.transform * Vector3(0, 6, 14)}, Color(1.8, 1.8, 1.8, glow), size * 1.6)
	return n


func _draw_ball(i: int, e: Dictionary, c: Color, size: float) -> int:
	if i >= SPRITES:
		return i
	_sprites.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), e.pos))
	_sprites.set_instance_color(i, c)
	_sprites.set_instance_custom_data(i, Color(1.0 if e.kind == "flare" else 0.0, e.spin, 0, 0))
	return i + 1


## 氣流線固定在世界座標，鏡頭移動越快拖得越長
func _update_streaks(dt: float, eye: Vector3) -> void:
	_streak_mesh.clear_surfaces()
	var move := eye - _last_eye
	_last_eye = eye
	if dt <= 0.0:
		return
	var v := move / dt
	if v.length() < 80.0 or v.length() > 1500.0:      # 固定機位或剛換鏡頭
		return
	const BOX := 170.0
	var trail := v * 0.042
	_streak_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in _specks:
		var p := Vector3(fposmod(s.x * BOX - eye.x, BOX), fposmod(s.y * BOX - eye.y, BOX), fposmod(s.z * BOX - eye.z, BOX)) - Vector3.ONE * BOX * 0.5
		var d := p.length()
		if d < 14.0:
			continue
		var side := trail.cross(p).normalized() * 0.09
		var c := Color(1, 1, 1, 0.34 * clampf((BOX * 0.5 - d) / 30.0, 0.0, 1.0) * clampf((d - 14.0) / 20.0, 0.0, 1.0))
		for q: Vector3 in [p - side, p + side, p + trail]:
			_streak_mesh.surface_set_color(c)
			_streak_mesh.surface_add_vertex(eye + q)
	_streak_mesh.surface_end()


func _update_tracers(dt: float, a: float, eye: Vector3) -> void:
	_tracer_mesh.clear_surfaces()
	_gun_t -= dt
	var shot := _gun_t <= 0.0
	if shot:
		_gun_t = 0.075
	if shot:
		for f in sim.fighters:
			if f.firing and f.flying():
				sfx.play_at("gun", f.pos, eye, -7.0)
	# 每條曳光就是一發真的子彈，沿自己的直線飛
	var begun := false
	for b in sim.bullets:
		if not begun:
			_tracer_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			begun = true
		var head := b.prev_pos.lerp(b.pos, a)
		var dir := b.vel.normalized()
		var flak := b.owner == null      # 防空砲：更粗更長，顏色一樣跟著陣營
		var tail := head - dir * (95.0 if flak else 34.0)
		var side := dir.cross(eye - head).normalized() * clampf(eye.distance_to(head) * 0.0045, 0.6, 3.2) * (1.15 if flak else 1.0)
		_tracer_mesh.surface_set_color(Color(1.0, 0.2, 0.08) if b.team == 1 else Color(0.2, 0.62, 1.0))
		if flak and b.life < 0.14 and dt > 0.0 and b.get_instance_id() % 2 == 0 and not _burst.has(b.get_instance_id()):
			_burst[b.get_instance_id()] = true
			_flak(head, 1.0)
		var waist := head.lerp(tail, 0.22)      # 兩頭尖的梭形
		for v: Vector3 in [head, waist - side, waist + side, waist + side, waist - side, tail]:
			_tracer_mesh.surface_add_vertex(v)
	if sim.get("laser_on") and sim.seat and sim.get("laser_at") is Vector3:      # 導引雷射：機腹到目標的一條細紅線，末端一個亮點
		if not begun:
			_tracer_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			begun = true
		var from := pose(sim.seat, a) - sim.seat.basis.y * 3.0
		var spot: Vector3 = sim.get("laser_at")
		_tracer_mesh.surface_set_color(Color(1.0, 0.06, 0.05))
		var n := 12
		for i in n:
			var p := from.lerp(spot, float(i) / n)
			var q := from.lerp(spot, float(i + 1) / n)
			var s0 := (q - p).cross(eye - p).normalized() * clampf(eye.distance_to(p) * 0.0011, 0.05, 2.2)
			var s1 := (q - p).cross(eye - q).normalized() * clampf(eye.distance_to(q) * 0.0011, 0.05, 2.2)
			for v: Vector3 in [p - s0, p + s0, q + s1, p - s0, q + s1, q - s1]:
				_tracer_mesh.surface_add_vertex(v)
		if dt > 0.0:
			_add_ball(spot, Vector3.ZERO, Color(1.0, 0.12, 0.08), clampf(eye.distance_to(spot) * 0.012, 8.0, 60.0) * randf_range(0.8, 1.2), 0.05, 2.4, true)
	if begun:
		_tracer_mesh.surface_end()
	if _burst.size() > 600:
		_burst.clear()
