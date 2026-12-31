class_name BattleView
extends Node3D
## 把 BattleSim 的狀態畫成 3D，並負責自動運鏡。

const PLANE_SCALE := 2.4
const ACCENTS := [Color("4fb3ff"), Color("ffd34f"), Color("ff5a4a"), Color("6fe08a")]

var sim: BattleSim
var sfx: Sfx
var cam := Camera3D.new()
var rig: CameraRig

var _planes := {}              ## Fighter -> Node3D
var _trails := {}              ## Fighter -> Array[Ribbon]
var _smoke := {}               ## Fighter -> Ribbon
var _missiles := {}            ## Missile -> {node, trail}
var _fx: Array[Dictionary] = []
var _loose: Array[Ribbon] = [] ## 已脫離主體、等待消散的拖尾
var _quad := QuadMesh.new()
var _muzzle_mat := _sprite(Color(1.0, 0.6, 0.18), 1.8)
var _canopy := PlaneMeshBuilder.build_canopy()
var _inside := PlaneMeshBuilder.build_cockpit()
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


## 顏色跟著個性走，任何小隊都看得出誰是菜鳥、誰是狂人
static func accent(f: Fighter) -> Color:
	var i := ["vet", "rookie", "ace", "care"].find(f.persona)
	return ACCENTS[i] if i >= 0 else Color("ff6b5a")


func setup(battle: BattleSim, sound: Sfx) -> void:
	sim = battle
	sfx = sound
	cam.far = 26000.0
	cam.near = 0.2
	add_child(cam)
	cam.make_current()
	_tracer.mesh = _tracer_mesh
	_tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tracer.custom_aabb = AABB(Vector3.ONE * -12000, Vector3.ONE * 24000)
	_tracer.material_override = _glow(Color(1.0, 0.42, 0.06), 1.5)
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
	for f in sim.fighters:
		var enemy := f.team == 1
		var mi := MeshInstance3D.new()
		mi.mesh = PlaneMeshBuilder.build(enemy, Color("c0392b") if enemy else accent(f))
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
		var muzzle := MeshInstance3D.new()          # 槍口火焰，開火時閃爍
		muzzle.mesh = _quad
		muzzle.material_override = _muzzle_mat
		muzzle.position = Vector3(0.9, 0.35, -6.2)
		muzzle.name = "Muzzle"
		muzzle.hide()
		mi.add_child(muzzle)
		var canopy := MeshInstance3D.new()
		canopy.mesh = _canopy
		canopy.name = "Canopy"
		mi.add_child(canopy)
		if not enemy or sim.is_duel:
			var inside := MeshInstance3D.new()
			inside.mesh = _inside
			inside.name = "Cockpit"
			inside.hide()
			mi.add_child(inside)
		var pivot := Node3D.new()
		pivot.add_child(mi)
		add_child(pivot)
		_planes[f] = pivot
		_trails[f] = [_ribbon(1.3, Color(1, 1, 1, 0.55), 1.6), _ribbon(1.3, Color(1, 1, 1, 0.55), 1.6)]
		_smoke[f] = null
	_build_base()
	rig = CameraRig.new(sim, cam, self)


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


func _build_base() -> void:
	var grey := Color(0.62, 0.63, 0.62)
	for g in sim.grounds:
		var n := Node3D.new()
		n.position = Vector3(g.pos.x, Terrain.BASE.y, g.pos.z)
		add_child(n)
		_sites[g] = n
		match g.kind:
			"RUNWAY":
				_block(n, Vector3(1250, 3, 70), Vector3(0, 1, 0), Color(0.17, 0.18, 0.2))
				_block(n, Vector3(900, 2.4, 40), Vector3(0, 1, 105), Color(0.24, 0.25, 0.26))
				for i in 13:
					_block(n, Vector3(46, 1, 4), Vector3((i - 6) * 92.0, 3.0, 0), Color(0.9, 0.9, 0.86))
			"HANGAR":
				for i in 3:
					_block(n, Vector3(46, 24, 60), Vector3((i - 1) * 56.0, 12, 0), grey)
					_block(n, Vector3(38, 6, 60), Vector3((i - 1) * 56.0, 26, 0), Color(0.36, 0.42, 0.46))
			"TOWER":
				_block(n, Vector3(50, 14, 34), Vector3(0, 7, 14), grey)
				_block(n, Vector3(13, 62, 13), Vector3(0, 31, 0), Color(0.8, 0.8, 0.77))
				_block(n, Vector3(26, 11, 26), Vector3(0, 66, 0), Color(0.12, 0.22, 0.28))
			"FUEL":
				for i in 4:
					var mi := MeshInstance3D.new()
					var c := CylinderMesh.new()
					c.top_radius = 17.0
					c.bottom_radius = 17.0
					c.height = 24.0
					c.radial_segments = 14
					var m := StandardMaterial3D.new()
					m.albedo_color = Color(0.86, 0.85, 0.8)
					c.material = m
					mi.mesh = c
					mi.position = Vector3((i % 2) * 44.0 - 22.0, 12, (i / 2) * 44.0 - 22.0)
					n.add_child(mi)
			_:
				_block(n, Vector3(26, 8, 26), Vector3(0, 4, 0), Color(0.3, 0.33, 0.22))
				for i in 2:
					_block(n, Vector3(4, 26 if g.kind == "SAM" else 16, 4), Vector3(i * 10.0 - 5.0, 18, 0), Color(0.75, 0.75, 0.7))


## 摧毀後燻黑壓扁，持續冒煙
func _wreck_site(g: Ground) -> void:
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


## 永遠面向鏡頭的柔邊光團
func _sprite(c: Color, energy: float) -> StandardMaterial3D:
	var m := _glow(c, energy)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = World.puff_texture()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	return m


func handle(e: Dictionary) -> void:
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
		"boom":
			_explode(e.pos, 0.6)
		"flare":
			var f: Fighter = e.who
			for i in 8:        # 向兩側扇形灑出，拖著白煙
				var x := (i - 3.5) / 3.5
				var v := f.vel() * 0.85 + f.basis.x * x * 85.0 - f.basis.y * (55.0 - absf(x) * 25.0) + f.basis.z * randf_range(0, 30)
				_add_ball(f.pos, v, Color(1.0, 0.62, 0.25), 12.0, 3.2, 2.2, true)
				_fx.append({"kind": "debris", "pos": f.pos, "vel": v, "t": 0.0, "life": 2.2,
					"trail": _ribbon(1.6, Color(0.95, 0.95, 0.95, 0.5), 1.3, 6.0)})
			sfx.play_at("launch", f.pos, cam.global_position, -10.0)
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
		_add_ball(at + d * 0.4, d * 1.2, Color(1.0, randf_range(0.28, 0.5), 0.08), randf_range(34, 60) * power, randf_range(0.6, 1.1), 1.5, false)
	rig.shake(power * 1.2 - at.distance_to(cam.global_position) / 700.0)


func _add_ball(at: Vector3, v: Vector3, c: Color, size: float, life: float, energy: float, flare: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _quad
	var m := _sprite(c, energy)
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


func plane_basis(f: Fighter, a: float) -> Basis:
	return Basis(f.prev_basis.get_rotation_quaternion().slerp(f.basis.get_rotation_quaternion(), a))


## 飛彈目前的位置，給鏡頭跟拍
func missile_pos(m: Missile, a: float) -> Vector3:
	return m.prev_pos.lerp(m.pos, a)


## dt = 遊戲時間（慢動作時會變小），real = 真實時間，a = 兩個模擬步之間的內插
func render(dt: float, real: float, a: float) -> void:
	_clock += dt
	rig.update(dt, real, a)
	var eye := cam.global_position
	for f: Fighter in _planes:
		var node: Node3D = _planes[f]
		node.visible = f.flying()
		if not f.flying():
			continue
		node.position = pose(f, a)
		node.basis = plane_basis(f, a)
		var body: Node3D = node.get_child(0)
		if sim.new_chase and not f.inert:      # 拉桿時機頭先抬起來，航跡才跟上，不會像在軌道上滑
			var aoa := clampf(f.turn_accel.dot(f.basis.y) / maxf(f.speed, 1.0) / BattleSim.TURN_RATE, -0.3, 1.2) * 0.2
			body.rotation.x = lerpf(body.rotation.x, 0.0 if rig.in_cockpit() and f == rig.subject else aoa, 1.0 - exp(-8.0 * dt))
		var muzzle: Node3D = body.get_node("Muzzle")
		muzzle.visible = f.firing and dt > 0.0 and fmod(_clock, 0.075) < 0.045
		muzzle.scale = Vector3.ONE * randf_range(3.8, 6.0)
		if body.has_node("Cockpit"):
			var inside := rig.in_cockpit() and f == rig.subject
			body.get_node("Cockpit").visible = inside
			body.get_node("Canopy").visible = not inside
		var burner: Node3D = node.get_child(0).get_node("Burner")
		burner.scale = Vector3(1, clampf(f.throttle * 1.5, 0.2, 1.6) * randf_range(0.85, 1.15), 1)
		for i in 2:
			var tip := Vector3((i * 2 - 1) * (5.8 if f.team == 1 else 6.2), 0, 3.4) * PLANE_SCALE
			# 拉高 G 時翼尖凝結尾才明顯，機動一眼看得出來
			_trails[f][i].color.a = move_toward(_trails[f][i].color.a, 0.7 if f.accel < -12.0 else 0.22, dt * 1.5)
			_trails[f][i].advance(node.transform * tip, dt, eye)
		if f.hp / f.max_hp <= 0.35 and _smoke[f] == null:
			_smoke[f] = _ribbon(4.0, Color(0.12, 0.12, 0.12, 0.7), 2.4, 16.0)
		if _smoke[f]:
			_smoke[f].advance(node.transform * Vector3(0, 0, 15), dt, eye)
	_burn_t -= dt
	if _burn_t <= 0.0:
		_burn_t = 0.8
		for g: Ground in _sites:
			if not g.alive():
				_add_ball(g.pos + Vector3(randf_range(-15, 15), 15, randf_range(-15, 15)), Vector3(18, 60, 6), Color(0.09, 0.085, 0.085),
					170.0 if g.kind != "SAM" and g.kind != "AAA" else 80.0, 5.5, 1.0, false)
	_update_missiles(dt, a, eye)
	_loose = _loose.filter(func(r: Ribbon) -> bool:
		if r.advance(Vector3.ZERO, dt, eye):
			return true
		r.queue_free()
		return false)
	_update_fx(dt, eye)
	_update_tracers(dt, a, eye)
	_update_streaks(dt, eye)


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


## 氣流線固定在世界座標，鏡頭移動越快拖得越長
func _update_streaks(dt: float, eye: Vector3) -> void:
	_streak_mesh.clear_surfaces()
	var move := eye - _last_eye
	_last_eye = eye
	if dt <= 0.0:
		return
	var v := move / dt
	if v.length() < 120.0 or v.length() > 1500.0:      # 固定機位或剛換鏡頭
		return
	const BOX := 170.0
	var trail := v * 0.03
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
		var tail := head - dir * 34.0
		var side := dir.cross(eye - head).normalized() * clampf(eye.distance_to(head) * 0.0045, 0.6, 3.2)
		for v: Vector3 in [head - side, head + side, tail]:
			_tracer_mesh.surface_add_vertex(v)
	if begun:
		_tracer_mesh.surface_end()
