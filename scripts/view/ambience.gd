class_name Ambience
extends Node3D
## 戰場的臨場感：地面互射的砲彈、水柱與塵土、低空飛行的影子、艦船航跡、殘骸火光。純視覺，由 BattleView 驅動。

const MARKS := 48
const SHADOW_TOP := 1100.0     ## 離地多高以內看得到影子

var _view: BattleView
var _shells: Array[Dictionary] = []
var _lines := ImmediateMesh.new()
var _marks := MultiMesh.new()
var _fire_t := 0.0
var _heard := -9.0
var _t := 0.0
var _cars: Array[Dictionary] = []      ## 撤退任務裡跟著車隊逃難的民車
var _car_mm: Array[MultiMesh] = []
var _dust_t := 0.0
var _lift_t := 6.0               ## 下一架撤離運輸機的倒數


func _init(view: BattleView) -> void:
	_view = view


func _ready() -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _lines
	mi.material_override = _view._tracer.material_override
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3.ONE * -20000.0, Vector3.ONE * 40000.0)
	add_child(mi)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/ground_mark.gdshader")
	mat.set_shader_parameter("noise", World.ground_noise())
	var sheet := PlaneMesh.new()
	sheet.size = Vector2.ONE
	sheet.material = mat
	_marks.transform_format = MultiMesh.TRANSFORM_3D
	_marks.use_colors = true
	_marks.use_custom_data = true
	_marks.mesh = sheet
	_marks.instance_count = MARKS
	_marks.visible_instance_count = 0
	var ground := MultiMeshInstance3D.new()
	ground.multimesh = _marks
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground.custom_aabb = mi.custom_aabb
	add_child(ground)
	for team in 2:      # 增援機先建好，趕到時才不會卡
		_flyer(team)
	if _view.sim.mission.kind == Theater.Kind.EVAC:
		_refugees()


func _refugees() -> void:
	const PAINTS := [Color(0.95, 0.95, 0.93), Color(0.5, 0.2, 0.16), Color(0.3, 0.42, 0.55), Color(0.72, 0.66, 0.5), Color(0.38, 0.45, 0.36), Color(0.3, 0.3, 0.32)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for g: Ground in _view.sim.grounds:
		if g.team == 0 and g.kind == "TRUCK":
			for i in 4:      # 每輛卡車前後左右各有幾台小車
				_cars.append({"lead": g, "off": Vector2(rng.randf_range(-34, 34), -58.0 + i * 36.0 + rng.randf_range(-9, 9)), "van": rng.randf() < 0.3, "sway": rng.randf() * TAU, "paint": PAINTS[rng.randi() % PAINTS.size()]})
	for van in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = UnitMesh.mesh("CIVVAN" if van else "CIVCAR")
		mm.instance_count = _cars.size()
		mm.visible_instance_count = 0
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.custom_aabb = AABB(Vector3.ONE * -20000.0, Vector3.ONE * 40000.0)
		add_child(mi)
		_car_mm.append(mm)


func _drive(dt: float, eye: Vector3) -> void:
	if _cars.is_empty():
		return
	var n := [0, 0]
	_lift_t -= dt
	if _lift_t <= 0.0:      # 每隔一陣子有運輸機低空往後方撤離
		_lift_t = randf_range(22.0, 36.0)
		_airlift()
	_dust_t -= dt
	var puff := _dust_t <= 0.0 and dt > 0.0
	if puff:
		_dust_t = 0.16
	for c in _cars:
		var lead: Ground = c.lead
		if lead.gone:      # 已脫離戰場
			continue
		var fwd := lead.heading
		var side := fwd.cross(Vector3.UP)
		if lead.alive() or not c.has("at"):      # 帶頭的卡車被毀，跟著的車就停在路邊
			c.at = lead.pos + side * (c.off.x + sin(_t * 0.5 + c.sway) * 2.5) + fwd * (c.off.y + sin(_t * 0.23 + c.sway) * 7.0)
			c.dir = fwd
		var at: Vector3 = c.at
		at.y = Terrain.height(at) + 0.4
		var k := 1 if c.van else 0
		_car_mm[k].set_instance_transform(n[k], Transform3D(Basis.looking_at(c.dir), at))
		_car_mm[k].set_instance_color(n[k], c.paint)
		n[k] += 1
		if puff and lead.alive() and lead.moving and randf() < 0.13 and eye.distance_squared_to(at) < 9.0e6:
			_view._add_ball(at - c.dir * 8.0 + Vector3.UP * 3.0, -c.dir * 5.0 + Vector3.UP * 4.0, Color(0.45, 0.39, 0.29), randf_range(12, 21), 1.9, 1.0, false)
	for k in 2:
		_car_mm[k].visible_instance_count = n[k]


func _airlift() -> void:
	for i in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = UnitMesh.mesh("LIFTER")
		mi.basis = Basis(Vector3.UP, PI).scaled(Vector3.ONE * 1.7)      # 機頭朝 +z，往我方後方
		_view.add_child(mi)
		_view._fx.append({"kind": "flyby", "node": mi, "pos": Terrain.BASE + Vector3(-520.0 + i * 190.0, 430.0 + i * 45.0, -900.0 - i * 260.0), "vel": Vector3(0, 9, 165), "t": 0.0, "life": 42.0, "trail": _view._ribbon(3.0, Color(0.5, 0.5, 0.5, 0.3), 1.6, 6.0)})


## 增援趕到：一隊飛機拉著凝結尾高速通過上空。team 0 從我方後方來，1 從敵方後方來
func arrive(team: int) -> void:
	var dir := Vector3(0, 0, -1.0 if team == 0 else 1.0).rotated(Vector3.UP, randf_range(-0.25, 0.25))
	var side := dir.cross(Vector3.UP)
	var eye := _view.cam.global_position
	var mid := Vector3(eye.x, clampf(eye.y + 420.0, 1400.0, 5200.0), eye.z)
	var tint := Color(0.75, 0.92, 1.0, 0.8) if team == 0 else Color(1.0, 0.75, 0.66, 0.8)
	for i in 5:
		var off := side * (i - 2) * 95.0 - dir * absf(i - 2) * 80.0
		var mi := MeshInstance3D.new()
		mi.mesh = _flyer(team)
		mi.basis = Basis.looking_at(dir).scaled(Vector3.ONE * BattleView.PLANE_SCALE)
		_view.add_child(mi)
		var r := _view._ribbon(6.0, tint, 5.0, 16.0)
		r.max_points = 90
		r.spacing = 60.0
		_view._fx.append({"kind": "flyby", "node": mi, "pos": mid - dir * 2600.0 + off, "vel": dir * 850.0, "t": 0.0, "life": 8.5, "trail": r})
	_view.sfx.play_at("launch", mid, eye, -2.0)


static var _flyers := {}


static func _flyer(team: int) -> ArrayMesh:
	if not _flyers.has(team):
		_flyers[team] = PlaneMeshBuilder.build(team == 1, Color("c0392b") if team == 1 else Color("4fb3ff"))
	return _flyers[team]


## 鑽進雲裡：雲絮被機身撞開，向四周翻捲
func cloud_burst(f: Fighter) -> void:
	var dir := f.path()
	var side := dir.cross(Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized()
	for i in 14:
		var a := TAU * i / 14.0
		var out := side * cos(a) + dir.cross(side) * sin(a)
		_view._add_ball(f.pos + out * 16.0 + dir * randf_range(-20, 30), f.vel() * 0.22 + out * randf_range(35, 80), Color(0.93, 0.95, 0.98), randf_range(40, 75), randf_range(1.2, 2.0), 1.0, false)


## 一發砲彈：砲口火光、飛行軌跡、落點。距離遠或在海上的當作重砲，弧線高、水柱大
func shell(from: Vector3, to: Vector3) -> void:
	var span := from.distance_to(to)
	var heavy := span > 1300.0
	var miss := to + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * (45.0 if heavy else 14.0)
	_shells.append({"a": from, "b": miss, "t": 0.0, "life": clampf(span / (900.0 if heavy else 1500.0), 0.12, 4.0), "arc": span * (0.11 if heavy else 0.012), "heavy": heavy})
	var dir := from.direction_to(to)
	var k := 2.4 if heavy else 1.0
	_view._add_ball(from + dir * 9.0 * k, dir * 40.0, Color(1.0, 0.78, 0.42), 17.0 * k, 0.14, 2.3, false)
	_view._add_ball(from + dir * 12.0 * k, dir * 26.0 + Vector3.UP * 5.0, Color(0.5, 0.48, 0.45), 15.0 * k, 0.7, 1.0, false)


func _land(s: Dictionary) -> void:
	var at: Vector3 = s.b
	var k := 2.0 if s.heavy else 1.0
	if Terrain.height(at) < 2.0:      # 落在水裡：高聳的白色水柱
		at.y = 2.0
		for i in 6:      # 越高越細，互相重疊成一柱
			_view._add_ball(at + Vector3.UP * i * 5.0 * k, Vector3.UP * (8.0 + i * 13.0) * k, Color(0.84, 0.9, 0.93), (24.0 - i * 2.2) * k, 1.25 + i * 0.1, 1.0, false)
	else:
		_view._add_ball(at, Vector3.ZERO, Color(1.0, 0.66, 0.3), 15.0 * k, 0.16, 2.1, false)
		for i in 2:
			_view._add_ball(at + Vector3(randf_range(-6, 6), 3, randf_range(-6, 6)), Vector3(randf_range(-7, 7), 24.0 + i * 16.0, randf_range(-7, 7)), Color(0.3, 0.25, 0.18), (17.0 + i * 7.0) * k, 1.5, 1.0, false)
	if s.heavy and _t - _heard > 0.35:
		_heard = _t
		_view.sfx.play_at("boom", at, _view.cam.global_position, -9.0)


func update(dt: float, eye: Vector3) -> void:
	_t += dt
	_fly_shells(dt, eye)
	_draw_marks(eye)
	_drive(dt, eye)
	_fire_t -= dt
	if _fire_t <= 0.0 and dt > 0.0:      # 殘骸持續燃燒，夜裡特別醒目
		_fire_t = 0.22
		for g: Ground in _view._sites:
			if g.hp <= 0.0 and g.place == "land" and randf() < 0.42 and eye.distance_squared_to(g.pos) < 3.0e7:
				_view._add_ball(g.pos + Vector3(randf_range(-9, 9), 2, randf_range(-9, 9)), Vector3(3, 15, 1), Color(1.0, 0.5, 0.14), randf_range(11, 22), 0.75, 1.6, false, true)


func _fly_shells(dt: float, eye: Vector3) -> void:
	_lines.clear_surfaces()
	var keep: Array[Dictionary] = []
	for s in _shells:
		s.t += dt
		if s.t >= s.life:
			_land(s)
		else:
			keep.append(s)
	_shells = keep
	if keep.is_empty():
		return
	_lines.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in keep:
		var k: float = s.t / s.life
		var head := _path(s, k)
		var tail := _path(s, maxf(0.0, k - (0.07 if s.heavy else 60.0 / maxf(s.a.distance_to(s.b), 60.0))))
		var side := (head - tail).cross(eye - head).normalized() * clampf(eye.distance_to(head) * 0.0032, 0.7, 5.0) * (1.5 if s.heavy else 1.0)
		_lines.surface_set_color(Color(1.0, 0.6, 0.2) if s.heavy else Color(1.0, 0.75, 0.35))
		var waist := head.lerp(tail, 0.25)
		for v: Vector3 in [head, waist - side, waist + side, waist + side, waist - side, tail]:
			_lines.surface_add_vertex(v)
	_lines.surface_end()


func _path(s: Dictionary, k: float) -> Vector3:
	return (s.a as Vector3).lerp(s.b, k) + Vector3.UP * s.arc * 4.0 * k * (1.0 - k)


func _draw_marks(eye: Vector3) -> void:
	var n := 0
	for f: Fighter in _view._planes:      # 影子沿陽光方向落在地面
		if n >= MARKS - 8:
			break
		if not f.flying() or eye.distance_squared_to(f.pos) > 1.2e7:
			continue
		var p: Vector3 = _view._planes[f].position
		var up := p.y - maxf(Terrain.height(p), 0.0)
		if up > SHADOW_TOP:
			continue
		var foot := p + Vector3(-0.98, 0, 1.17) * up      # 對應 World 的太陽角度（-32, 140）
		foot.y = maxf(Terrain.height(foot), 0.0) + 2.5
		var fwd := f.fwd()
		var flat := Vector3(fwd.x, 0, fwd.z)
		if flat.length() < 0.2:
			continue
		var size := 38.0 + up * 0.03
		_marks.set_instance_transform(n, Transform3D(Basis.looking_at(flat.normalized()).scaled(Vector3.ONE * size), foot))
		_marks.set_instance_color(n, Color(1, 1, 1, 0.55 * (1.0 - up / SHADOW_TOP)))
		_marks.set_instance_custom_data(n, Color(0, 0, 0, 0))
		n += 1
	for g: Ground in _view._sites:      # 航跡從艦艏往後展開
		if n >= MARKS:
			break
		if g.place != "sea" or not g.moving or not g.alive():
			continue
		var long: float = {"CARRIER": 620.0, "BATTLESHIP": 560.0, "DESTROYER": 380.0, "LANDER": 170.0}.get(g.kind, 340.0)
		var at := g.pos - g.heading * (long * 0.5 - long * 0.18)
		_marks.set_instance_transform(n, Transform3D(Basis.looking_at(g.heading) * Basis.from_scale(Vector3(long * 0.42, 1, long)), Vector3(at.x, 1.6, at.z)))
		_marks.set_instance_color(n, Color(1, 1, 1, clampf(g.speed / 14.0, 0.45, 1.0)))
		_marks.set_instance_custom_data(n, Color(1, 0, 0, 0))
		n += 1
	_marks.visible_instance_count = n
