class_name BattleView
extends Node3D
## 把 BattleSim 的狀態畫成 3D，並負責自動運鏡。

const PLANE_SCALE := 2.4
const ACCENTS := [Color("4fb3ff"), Color("ffd34f"), Color("ff5a4a"), Color("6fe08a")]

var sim: BattleSim
var sfx: Sfx
var cam := Camera3D.new()
var follow: Fighter            ## 玩家指定要跟的人；null = 自動
var subject: Fighter

var _planes := {}              ## Fighter -> Node3D
var _trails := {}              ## Fighter -> Array[Ribbon]
var _smoke := {}               ## Fighter -> Ribbon
var _missiles := {}            ## Missile -> {node, trail}
var _fx: Array[Dictionary] = []
var _loose: Array[Ribbon] = [] ## 已脫離主體、等待消散的拖尾
var _quad := QuadMesh.new()
var _tracer := MeshInstance3D.new()
var _tracer_mesh := ImmediateMesh.new()
var _gun_t := 0.0
var _cut_t := 0.0
var _hold := 0.0               ## 停在墜毀點的剩餘時間
var _hold_at := Vector3.ZERO
var _cam_dir := Vector3.FORWARD
var _shake := 0.0
var _snap := true
var _clock := 0.0


func setup(battle: BattleSim, sound: Sfx) -> void:
	sim = battle
	sfx = sound
	cam.far = 26000.0
	cam.near = 1.0
	cam.fov = 62.0
	add_child(cam)
	cam.make_current()
	_tracer.mesh = _tracer_mesh
	_tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tracer.custom_aabb = AABB(Vector3.ONE * -12000, Vector3.ONE * 24000)
	_tracer.material_override = _glow(Color(1.0, 0.85, 0.45), 3.0)
	add_child(_tracer)
	for f in sim.fighters:
		var enemy := f.team == 1
		var mi := MeshInstance3D.new()
		mi.mesh = PlaneMeshBuilder.build(enemy, Color("c0392b") if enemy else ACCENTS[f.id])
		mi.scale = Vector3.ONE * PLANE_SCALE
		var burner := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.75
		cone.bottom_radius = 0.0
		cone.height = 4.5
		cone.radial_segments = 8
		cone.material = _glow(Color(1.0, 0.5, 0.2), 1.5)
		burner.mesh = cone
		burner.rotation_degrees.x = -90
		burner.position = Vector3(0, 0, 9.0)
		burner.name = "Burner"
		mi.add_child(burner)
		var pivot := Node3D.new()
		pivot.add_child(mi)
		add_child(pivot)
		_planes[f] = pivot
		_trails[f] = [_ribbon(1.1, Color(1, 1, 1, 0.5), 1.5), _ribbon(1.1, Color(1, 1, 1, 0.5), 1.5)]
		_smoke[f] = null
	subject = sim.fighters[2]


func _ribbon(width: float, color: Color, fade: float, grow := 0.0) -> Ribbon:
	var r := Ribbon.new()
	r.width = width
	r.color = color
	r.fade_time = fade
	r.grow = grow
	add_child(r)
	return r


func _glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(c.r * energy, c.g * energy, c.b * energy)
	return m


func handle(e: Dictionary) -> void:
	match e.type:
		"launch":
			sfx.play_at("launch", e.who.pos, cam.global_position, 0.0)
		"missile_in":
			if e.who == subject and e.who.team == 0:
				sfx.play("alarm", -12.0)
		"boom":
			_explode(e.pos, 0.6)
		"flare":
			for i in 5:
				var f: Fighter = e.who
				var v := f.vel() * 0.55 + f.basis.x * randf_range(-45, 45) - f.basis.y * randf_range(25, 60)
				_add_ball(f.pos, v, Color(1.0, 0.8, 0.5), 10.0, 3.5, 2.5, true)
		"down":
			var f: Fighter = e.who
			_explode(e.pos, 1.5)
			for i in 6:
				var dir := Vector3(randf_range(-1, 1), randf_range(-0.2, 1), randf_range(-1, 1)).normalized()
				var r := _ribbon(5.0, Color(0.14, 0.13, 0.13, 0.75), 1.8, 14.0)
				_fx.append({"kind": "debris", "pos": e.pos, "vel": f.vel() * 0.5 + dir * randf_range(40, 110), "t": 0.0,
					"life": randf_range(1.6, 3.4), "trail": r})
			if f.fate == Fighter.Fate.EJECTED:
				_parachute(e.pos + Vector3.UP * 25.0)
			_drop_trails(f)
			if f == subject:
				_hold = 2.4
				_hold_at = e.pos
			elif f.team == 0 and follow == null:
				_hold = 0.0
		"withdrawn":
			_drop_trails(e.who)
		"kill", "kill_multi":
			if follow == null and e.who.team == 0 and _hold <= 0.0 and not (subject and subject.team == 0 and subject.in_danger()):
				_cut(e.who)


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
		_add_ball(at + d * 0.4, d * 1.2, Color(1.0, randf_range(0.28, 0.5), 0.08), randf_range(34, 60) * power, randf_range(0.6, 1.1), 1.5, false)
	_shake = maxf(_shake, clampf(power * 1.2 - at.distance_to(cam.global_position) / 700.0, 0.0, 1.4))


func _add_ball(at: Vector3, v: Vector3, c: Color, size: float, life: float, energy: float, flare: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _quad
	var m := _glow(c, energy)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = World.puff_texture()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	mi.scale = Vector3.ONE * size * 0.3
	add_child(mi)
	_fx.append({"kind": "flare" if flare else "ball", "node": mi, "mat": m, "pos": at, "vel": v, "t": 0.0, "life": life, "size": size})


func _parachute(at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 2.0
	c.bottom_radius = 9.0
	c.height = 5.0
	c.radial_segments = 10
	mi.mesh = c
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.55, 0.2)
	mi.material_override = m
	mi.position = at
	add_child(mi)
	_fx.append({"kind": "chute", "node": mi, "pos": at, "vel": Vector3(4, -9, 0), "t": 0.0, "life": 60.0})


# ---------------------------------------------------------------- 每幀更新

func pose(f: Fighter, a: float) -> Vector3:
	return f.prev_pos.lerp(f.pos, a)


## dt = 遊戲時間（慢動作時會變小），real = 真實時間，a = 兩個模擬步之間的內插
func render(dt: float, real: float, a: float) -> void:
	_clock += dt
	_camera(dt, real, a)
	var eye := cam.global_position
	for f: Fighter in _planes:
		var node: Node3D = _planes[f]
		node.visible = f.flying()
		if not f.flying():
			continue
		node.position = pose(f, a)
		node.quaternion = f.prev_basis.get_rotation_quaternion().slerp(f.basis.get_rotation_quaternion(), a)
		var burner: Node3D = node.get_child(0).get_node("Burner")
		burner.scale = Vector3(1, clampf((f.speed - 190.0) / 80.0, 0.25, 2.0) * randf_range(0.85, 1.15), 1)
		for i in 2:
			var tip := Vector3((i * 2 - 1) * (5.8 if f.team == 1 else 6.2), 0, 3.4) * PLANE_SCALE
			_trails[f][i].advance(node.transform * tip, dt, eye)
		if f.hp / f.max_hp <= 0.35 and _smoke[f] == null:
			_smoke[f] = _ribbon(4.0, Color(0.12, 0.12, 0.12, 0.7), 2.4, 16.0)
		if _smoke[f]:
			_smoke[f].advance(node.transform * Vector3(0, 0, 15), dt, eye)
	_update_missiles(dt, a, eye)
	_loose = _loose.filter(func(r: Ribbon) -> bool:
		if r.advance(Vector3.ZERO, dt, eye):
			return true
		r.queue_free()
		return false)
	_update_fx(dt, eye)
	_update_tracers(dt, a, eye)


func _update_missiles(dt: float, a: float, eye: Vector3) -> void:
	for m in sim.missiles:
		if not _missiles.has(m):
			var mi := MeshInstance3D.new()
			var c := CylinderMesh.new()
			c.top_radius = 0.5
			c.bottom_radius = 0.5
			c.height = 8.0
			c.radial_segments = 6
			mi.mesh = c
			mi.rotation_degrees.x = 90
			var flame := MeshInstance3D.new()
			var s := SphereMesh.new()
			s.radius = 1.5
			s.height = 3.0
			s.radial_segments = 8
			s.rings = 4
			s.material = _glow(Color(1.0, 0.75, 0.4), 4.0)
			flame.mesh = s
			flame.position.z = 4.5
			var holder := Node3D.new()
			holder.add_child(mi)
			holder.add_child(flame)
			add_child(holder)
			var tr := _ribbon(2.6, Color(0.95, 0.95, 0.97, 0.8), 2.8, 8.0)
			tr.max_points = 110
			tr.spacing = 22.0
			_missiles[m] = {"node": holder, "trail": tr}
	for m: Missile in _missiles.keys():
		var v: Dictionary = _missiles[m]
		if m.dead:
			v.node.queue_free()
			v.trail.emitting = false
			_loose.append(v.trail)
			_missiles.erase(m)
			continue
		var p := m.prev_pos.lerp(m.pos, a)
		v.node.position = p
		v.node.basis = Basis.looking_at(m.dir, Vector3.UP if absf(m.dir.y) < 0.98 else Vector3.RIGHT)
		v.trail.advance(p - m.dir * 5.0, dt, eye)


func _update_fx(dt: float, eye: Vector3) -> void:
	var keep: Array[Dictionary] = []
	for e in _fx:
		e.t += dt
		if e.t >= e.life or e.pos.y < 0.0:
			if e.has("node"):
				e.node.queue_free()
			if e.has("trail"):
				e.trail.emitting = false
				_loose.append(e.trail)
			continue
		keep.append(e)
		var k: float = e.t / e.life
		e.pos += e.vel * dt
		if e.kind != "chute":
			e.vel *= exp(-0.9 * dt)
		if e.kind in ["debris", "flare"]:
			e.vel.y -= 55.0 * dt
		if e.has("node"):
			e.node.position = e.pos
		if e.kind == "debris":
			e.trail.advance(e.pos, dt, eye)
		elif e.kind == "flare":
			e.mat.albedo_color.a = 1.0 - k * k
			e.node.scale = Vector3.ONE * e.size * randf_range(0.8, 1.3)
		elif e.kind == "ball":
			e.mat.albedo_color.a = (1.0 - k) * 0.9
			e.node.scale = Vector3.ONE * e.size * (0.3 + 0.7 * sqrt(k))
	_fx = keep


func _update_tracers(dt: float, a: float, eye: Vector3) -> void:
	_tracer_mesh.clear_surfaces()
	_gun_t -= dt
	var shot := _gun_t <= 0.0
	if shot:
		_gun_t = 0.075
	var begun := false
	for f in sim.fighters:
		if not f.firing or not f.flying() or f.target == null:
			continue
		if shot:
			sfx.play_at("gun", f.pos, eye, -7.0)
		if not begun:
			_tracer_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			begun = true
		var from := pose(f, a) + f.fwd() * 18.0
		var dir := (pose(f.target, a) + f.target.vel() * 0.12 - from).normalized().lerp(f.fwd(), 0.25).normalized()
		for i in 5:
			var d := fmod(_clock * 1500.0 + i * 170.0, 850.0)
			var p := from + dir * d
			var side := dir.cross(eye - p).normalized() * 0.55
			var q := p + dir * 42.0
			for v: Vector3 in [p - side, p + side, q]:
				_tracer_mesh.surface_add_vertex(v)
	if begun:
		_tracer_mesh.surface_end()


# ---------------------------------------------------------------- 鏡頭

func _cut(f: Fighter) -> void:
	_cut_t = 0.0
	if f == subject:
		return
	subject = f
	_snap = true


func set_follow(f: Fighter) -> void:
	follow = f
	if f and f.flying():
		_hold = 0.0
		_cut(f)


## 分數越高越值得拍。偏好我方、有危險、正在開火的人
func _interest(f: Fighter) -> float:
	var s := randf() * 0.6
	if f.in_danger():
		s += 2.0
	if f.firing:
		s += 2.2
	if f.lock > 0.8:
		s += 1.0
	if f.hp / f.max_hp < 0.35:
		s += 0.8
	return s


func _camera(dt: float, real: float, a: float) -> void:
	_cut_t += dt
	if follow and not follow.flying():
		if _hold <= 0.0:
			follow = null
	if _hold > 0.0:
		_hold -= dt
		var to := (_hold_at - cam.global_position).normalized()
		_cam_dir = _cam_dir.slerp(to, 1.0 - exp(-5.0 * real)).normalized()
		_aim(_cam_dir, real)
		return
	if follow:
		if subject != follow:
			_cut(follow)
	elif subject == null or not subject.flying() or _cut_t > 7.0 or (_cut_t > 4.0 and _interest(subject) < 0.7):
		var best: Fighter
		var best_s := -1.0
		for f in sim.team_flying(0):
			var s := _interest(f) - (0.5 if f == subject else 0.0)
			if s > best_s:
				best_s = s
				best = f
		if best:
			_cut(best)
		_cut_t = 0.0
	if subject == null or not subject.flying():
		return
	var p := pose(subject, a)
	var fwd := subject.fwd()
	# 目標在前半球時，鏡頭朝目標偏，讓兩架同時入鏡
	var look := fwd
	if subject.target and subject.target.flying():
		var to := (subject.target.pos - subject.pos).normalized()
		var dot := fwd.dot(to)
		if dot > 0.1:
			look = fwd.slerp(to, 0.55 * clampf((dot - 0.1) * 1.6, 0.0, 1.0)).normalized()
	if _snap:
		_cam_dir = look
		_snap = false
	else:
		_cam_dir = _cam_dir.slerp(look, 1.0 - exp(-2.6 * dt)).normalized()
	var dist := 78.0 + (subject.speed - 230.0) * 0.12
	cam.global_position = p - _cam_dir * dist + Vector3.UP * 17.0
	cam.global_position.y = maxf(cam.global_position.y, 20.0)
	cam.fov = lerpf(cam.fov, 58.0 + clampf((subject.speed - 200.0) / 130.0, 0, 1) * 14.0, 1.0 - exp(-2.0 * real))
	_aim(_cam_dir, real)


func _aim(dir: Vector3, real: float) -> void:
	var up := Vector3.UP
	if _hold <= 0.0 and subject:
		up = Vector3.UP.lerp(subject.basis.y, 0.22).normalized()   # 輕微跟著壓坡度
	if absf(dir.dot(up)) > 0.98:
		up = cam.global_basis.y
	cam.global_basis = Basis.looking_at(dir, up)
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - real * 2.2)
		cam.rotate_object_local(Vector3.RIGHT, randf_range(-1, 1) * _shake * 0.018)
		cam.rotate_object_local(Vector3.UP, randf_range(-1, 1) * _shake * 0.018)
