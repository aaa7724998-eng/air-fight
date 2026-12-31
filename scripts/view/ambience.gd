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
