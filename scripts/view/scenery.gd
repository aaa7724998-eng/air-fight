class_name Scenery
extends Node3D
## 戰場上不參與戰鬥的佈景：碼頭、貨櫃、道路、城鎮。依地形樣式與戰鬥類型擺設，全用 MultiMesh 合併繪製。

const WALLS := [Color(0.62, 0.59, 0.53), Color(0.54, 0.52, 0.49), Color(0.66, 0.62, 0.55), Color(0.47, 0.47, 0.47), Color(0.56, 0.47, 0.4)]

var _taken: Array[Vector2] = []      ## 單位所在（相對戰場中心），佈景要讓開
var _lanes: Array = []               ## 移動路線 [起點, 終點]
var _rng := RandomNumberGenerator.new()


func _init(sim: BattleSim) -> void:
	_rng.seed = hash([sim.mission.place, 31])
	for g in sim.grounds:
		var a := Vector2(g.pos.x - Terrain.BASE.x, g.pos.z - Terrain.BASE.z)
		_taken.append(a)
		if g.moving:
			_lanes.append([a, Vector2(g.goal.x - Terrain.BASE.x, g.goal.z - Terrain.BASE.z)])
	var kind := sim.mission.kind
	if Terrain.shape == "bay":
		_harbour(kind == Theater.Kind.PORT)
	match kind:
		Theater.Kind.PUSH, Theater.Kind.ARMOR:
			var across := Terrain.shape == "valley"
			for x: float in [-65.0, 65.0]:
				_road([Vector2(-2900, x), Vector2(500, x)] if across else [Vector2(x, 2900), Vector2(x, -500)])
		Theater.Kind.EVAC:
			for x: float in [-90.0, 0.0, 90.0]:
				_road([Vector2(x, 3700), Vector2(x, -200)])
		Theater.Kind.CONVOY:
			_road([Vector2(-3500, 0), Vector2(3500, 0)])
		Theater.Kind.RAILGUN, Theater.Kind.MISSILE:
			_road([Vector2(-600, 90), Vector2(600, 90)])
			_road([Vector2(0, 90), Vector2(60, 800)])
	if Terrain.shape == "plain" or sim.mission.defend and Terrain.shape != "sea":
		_road([Vector2(-2400, -420), Vector2(2400, -420)])
	if Terrain.BASE_ISLAND >= 0:
		_countryside()


func _harbour(busy: bool) -> void:
	var y := Terrain.BASE.y
	var quay := UnitMesh.CONCRETE.darkened(0.22)
	var boxes := [[Vector3(1560, 64, 170), Vector3(0, y - 31, 630), quay]]
	for x: float in [-210.0, 210.0]:
		boxes.append([Vector3(46, 56, 300), Vector3(x, y - 29, 860), quay])
	for i in 14:
		boxes.append([Vector3(8, 60, 5), Vector3(-740 + i * 114.0, y - 31, 717), UnitMesh.DARK])
	if busy:
		for x: float in [-560.0, -290.0, 130.0, 560.0]:      # 貨櫃堆場
			for i in 24:
				for k in _rng.randi_range(0, 3):
					boxes.append([Vector3(13.5, 5.8, 5.8), Vector3(x + (i % 6) * 15.0, y + 3.8 + k * 5.9, 400 + (i / 6) * 9.0), UnitMesh.CONTAINERS[_rng.randi() % 5]])
	_boxes(boxes)
	_road([Vector2(-760, 480), Vector2(760, 480)])
	_road([Vector2(0, 480), Vector2(0, 260)])


# ---------------------------------------------------------------- 城鎮與郊野

const ROOFS := [Color(0.42, 0.22, 0.16), Color(0.36, 0.25, 0.2), Color(0.3, 0.31, 0.33), Color(0.45, 0.3, 0.2)]
const TREE_RANGE := 4200.0

var _rotors: Array[Node3D] = []
var _train: MultiMesh
var _track := PackedVector3Array()
var _ride := 0.0
var _smoke := []      ## [位置, 顏色, 高度, 粗細, 風偏]


func _countryside() -> void:
	for c: Array in Land.cities:
		_city(c[0], c[1], c[2], c[3])
	_links()
	_works()
	_turbines()
	_forest()
	if not _smoke.is_empty():
		add_child(plume(_smoke))


static func _floor(p: Vector2) -> float:
	return Land.surface(p, World.TIGHT if Terrain.ISLANDS[Terrain.BASE_ISLAND][1] > 6000.0 else 1.0)


## 街廓和地表著色器畫的街道對齊：六十四公尺一格，路中心在格線上
func _city(centre: Vector2, radius: float, _dense: float, capital: bool) -> void:
	var list := []
	var n := int(radius * 1.2 / Land.BLOCK)
	var mid := Vector2i((centre / Land.BLOCK).floor())
	for gz in range(mid.y - n, mid.y + n + 1):
		for gx in range(mid.x - n, mid.x + n + 1):
			var p := (Vector2(gx, gz) + Vector2(0.5, 0.5)) * Land.BLOCK
			var k := Land.urban(p)
			if k < 0.07 or _rng.randf() > 0.55 + k * 0.6 or _blocked(p):
				continue
			var y := _floor(p)
			if y < 5.0 or absf(_floor(p + Vector2(28, 28)) - _floor(p - Vector2(28, 28))) > 14.0:
				continue
			var core := clampf(1.0 - p.distance_to(centre) / (radius * 0.55), 0.0, 1.0)
			if _rng.randf() < core * 1.3 * k and radius > 500.0:      # 市中心的高樓：底座加塔身
				var tall := _rng.randf_range(38.0, 75.0) + core * core * _rng.randf_range(20.0, 190.0 if capital else 70.0)
				var w := _rng.randf_range(24.0, 34.0)
				var wall: Color = [Color(0.5, 0.53, 0.56), Color(0.36, 0.41, 0.46), Color(0.6, 0.58, 0.53), Color(0.44, 0.44, 0.45)][_rng.randi() % 4]
				_lot(list, p, y, Vector3(46, 14, 46), wall.darkened(0.15))
				_lot(list, p, y, Vector3(w, tall, w * _rng.randf_range(0.8, 1.15)), wall)
				if tall > 90.0:
					_lot(list, p, y + tall, Vector3(w * 0.6, tall * 0.14, w * 0.6), wall.darkened(0.1))
				continue
			for q: Vector2 in ([Vector2(-13, -13), Vector2(13, -12), Vector2(-12, 13), Vector2(13, 13)] if k < 0.6 else [Vector2(-12, 0), Vector2(13, 0)]):
				if _rng.randf() < 0.18:
					continue
				var size := Vector3(_rng.randf_range(15, 22), _rng.randf_range(7.0, 11.0) + k * _rng.randf_range(4.0, 26.0), _rng.randf_range(15, 22) if k < 0.6 else _rng.randf_range(34, 48))
				var wall: Color = WALLS[_rng.randi() % WALLS.size()]
				_lot(list, p + q, y, size, wall)
				list.append([Vector3(size.x + 1.0, 1.8, size.z + 1.0), Vector3(p.x + q.x, y + size.y + 0.4, p.y + q.y), ROOFS[_rng.randi() % 4] if size.y < 16.0 else wall.darkened(0.45)])
	if capital:      # 首都地標：逐層收縮的高塔，遠遠就認得出來
		var y := _floor(centre)
		var stone := Color(0.68, 0.66, 0.6)
		for t: Array in [[150.0, 12.0, 0.0], [96.0, 46.0, 12.0], [64.0, 96.0, 58.0], [42.0, 90.0, 154.0], [22.0, 54.0, 244.0], [6.0, 60.0, 298.0]]:
			list.append([Vector3(t[0], t[1], t[0]), Vector3(centre.x, y + float(t[2]) + float(t[1]) * 0.5, centre.y), stone])
	_boxes(list)


func _lot(list: Array, p: Vector2, y: float, size: Vector3, wall: Color) -> void:
	list.append([size + Vector3(0, 10, 0), Vector3(p.x, y + size.y * 0.5 - 5.0, p.y), wall])


## 公路把城鎮串起來，遇到河就架橋；大城之間另有一條鐵路
func _links() -> void:
	var spans := []
	var hubs := Land.cities.duplicate()
	hubs.sort_custom(func(a: Array, b: Array) -> bool: return a[0].length() < b[0].length())
	var joined: Array[Vector2] = [Vector2(0, -420)]
	for c: Array in hubs:
		var from := joined[0]
		for j in joined:
			if j.distance_to(c[0]) < from.distance_to(c[0]):
				from = j
		joined.append(c[0])
		_ribbon(_path(from, c[0]), 8.0, false, spans)
	if hubs.size() >= 2:
		var far: Vector2 = hubs[-1][0]
		var a: Vector2 = hubs[0][0]
		_track = _ribbon(_path(a + Vector2(60, 90), a + (far - a) * 1.7), 3.4, true, spans)
		_add_train()
	_boxes(spans)


## 兩點間略帶彎曲的路線，避開基地
func _path(a: Vector2, b: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var side := (b - a).orthogonal() * _rng.randf_range(-0.14, 0.14)
	var n := maxi(3, int(a.distance_to(b) / 45.0))
	for i in n + 1:
		var t := float(i) / n
		out.append(a.lerp(b, t) + side * sin(t * PI) + side * 0.3 * sin(t * TAU))
	return out


## 貼著地形的帶狀路面；水上改走平直的橋面並立橋墩。回傳中線
func _ribbon(path: PackedVector2Array, half: float, rail: bool, spans: Array) -> PackedVector3Array:
	var n := path.size()
	var ys := PackedFloat32Array()
	for p in path:
		ys.append(_floor(p))
	var line := PackedVector3Array()
	for i in n:
		var y := 0.0
		for k in range(-2, 3):      # 路基比地面平順
			y += ys[clampi(i + k, 0, n - 1)] * 0.2
		line.append(Vector3(path[i].x, maxf(maxf(y, ys[i]) + 1.2, 15.0), path[i].y))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var run := 0.0
	var drawn := PackedVector3Array()
	for i in n - 1:
		var a := line[i]
		var b := line[i + 1]
		var deep := ys[i] < -7.5 and ys[i + 1] < -7.5 and _sea(path[i])
		if deep or absf(a.y - b.y) > 20.0 or maxf(a.y, b.y) > 420.0:      # 出海或太陡就到此為止
			if drawn.size() > 12:
				break
			drawn.clear()
			continue
		if drawn.is_empty():
			drawn.append(a)
		drawn.append(b)
		var d0 := (line[i + 1] - line[maxi(i - 1, 0)]).cross(Vector3.UP).normalized() * half
		var d1 := (line[mini(i + 2, n - 1)] - a).cross(Vector3.UP).normalized() * half
		var v := run + a.distance_to(b)
		for k: Array in [[a - d0, 0, run], [a + d0, 1, run], [b + d1, 1, v], [a - d0, 0, run], [b + d1, 1, v], [b - d1, 0, v]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(k[1], k[2]))
			st.add_vertex((k[0] as Vector3) + Vector3(Terrain.BASE.x, 0, Terrain.BASE.z))
		run = v
		if a.y - ys[i] > 7.0:      # 橋墩、橋面側牆
			spans.append([Vector3(half * 1.3, a.y - ys[i] + 12.0, 4.0), Vector3(a.x, (a.y + ys[i]) * 0.5 - 6.8, a.z), UnitMesh.CONCRETE])
	st.index()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	if mi.mesh.get_surface_count() == 0:
		mi.free()
		return PackedVector3Array()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/road.gdshader")
	mat.set_shader_parameter("noise", World.ground_noise())
	mat.set_shader_parameter("rail", 1.0 if rail else 0.0)
	mi.material_override = mat
	mi.visibility_range_end = 9000.0
	add_child(mi)
	return drawn


static func _sea(p: Vector2) -> bool:
	return Terrain.river_dist(p.x, p.y) > 30.0


func _add_train() -> void:
	if _track.size() < 20:
		return
	var box := BoxMesh.new()
	box.size = Vector3(4.4, 5.4, 22.0)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/building.gdshader")
	mat.set_shader_parameter("noise", World.ground_noise())
	box.material = mat
	_train = MultiMesh.new()
	_train.transform_format = MultiMesh.TRANSFORM_3D
	_train.use_colors = true
	_train.mesh = box
	_train.instance_count = 16
	for i in 16:
		_train.set_instance_color(i, Color(0.34, 0.12, 0.1) if i == 0 else UnitMesh.CONTAINERS[i % 5])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _train
	mi.custom_aabb = AABB(Vector3.ONE * -20000, Vector3.ONE * 40000)
	mi.visibility_range_end = 0.0
	add_child(mi)


## 工廠區：大廠房、儲槽、冒煙的高煙囪，擺在較大的城鎮外緣
func _works() -> void:
	var list := []
	for c: Array in Land.cities.slice(0, 3):
		for i in 12:
			var at: Vector2 = c[0] + Vector2.from_angle(_rng.randf() * TAU) * float(c[1]) * 1.2
			var y := _floor(at)
			if y < 9.0 or y > 260.0 or absf(_floor(at + Vector2(90, 0)) - y) > 9.0 or absf(_floor(at + Vector2(0, 90)) - y) > 9.0 or _blocked(at) or at.length() < 1300.0:
				continue
			for k in 3:
				_lot(list, at + Vector2(-64.0 + k * 62.0, 0), y, Vector3(52, 17 + k * 4, 92), Color(0.43, 0.46, 0.47))
				list.append([Vector3(54, 2, 94), Vector3(at.x - 64.0 + k * 62.0, y + 18 + k * 4, at.y), Color(0.3, 0.34, 0.37)])
			for k in 2:
				var foot := at + Vector2(-40.0 + k * 52.0, -74.0)
				for part: Array in [[9.0, 66.0, 0.0], [7.0, 40.0, 66.0], [7.4, 6.0, 92.0]]:
					list.append([Vector3(part[0], part[1], part[0]), Vector3(foot.x, y + float(part[2]) + float(part[1]) * 0.5 - 3.0, foot.y), Color(0.55, 0.2, 0.15) if part[2] == 92.0 else Color(0.62, 0.6, 0.56)])
				_smoke.append([Vector3(foot.x, y + 104.0, foot.y) + Vector3(Terrain.BASE.x, 0, Terrain.BASE.z), Color(0.8, 0.8, 0.8, 0.5), 420.0, 62.0, 380.0])
			_taken.append(at)
			break
	_boxes(list)


## 山脊或海岸上的風力發電機，葉片慢慢轉
func _turbines() -> void:
	var tower := SurfaceTool.new()
	tower.begin(Mesh.PRIMITIVE_TRIANGLES)
	UnitMesh._lathe(tower, Vector3.ZERO, [[-8.0, 2.6], [74.0, 1.5]], UnitMesh.WHITE, 8)
	UnitMesh._box(tower, Vector3(3.6, 3.6, 10), Vector3(0, 75.5, 1.5), UnitMesh.WHITE)
	tower.generate_normals()
	var blades := SurfaceTool.new()
	blades.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var d := Vector3(sin(TAU * i / 3.0), cos(TAU * i / 3.0), 0)
		var w := Vector3(d.y, -d.x, 0)
		PlaneMeshBuilder._quad(blades, d * 2.0 - w * 1.7, d * 42.0 - w * 0.4, d * 42.0 + w * 0.4, d * 2.0 + w * 1.7, UnitMesh.WHITE)
	blades.generate_normals()
	var post := tower.commit()
	var fan := blades.commit()
	for i in 260:
		if _rotors.size() >= 9:
			break
		var lead := Vector2(_rng.randf_range(-5200, 5200), _rng.randf_range(-5200, 3600))
		if not _rotors.is_empty() and _rotors.size() % 5 != 0:      # 成排
			var last := _rotors[-1].global_position if _rotors[-1].is_inside_tree() else _rotors[-1].position
			lead = Vector2(last.x - Terrain.BASE.x, last.z - Terrain.BASE.z) + Vector2(_rng.randf_range(150, 240), _rng.randf_range(-60, 60))
		var y := _floor(lead)
		if y < 30.0 or y > 620.0 or lead.length() < 1500.0 or Land.urban(lead) > 0.0 or _blocked(lead):
			if _rotors.size() % 5 != 0 and i % 7 == 6:
				_rotors.append(_rotors[-1])      # 這一排接不下去，換地方
			continue
		for part: Array in [[post, 0.0], [fan, 75.5]]:
			var mi := MeshInstance3D.new()
			mi.mesh = part[0]
			mi.material_override = UnitMesh.material()
			mi.position = Vector3(Terrain.BASE.x + lead.x, y + float(part[1]), Terrain.BASE.z + lead.y - (4.2 if part[1] > 0.0 else 0.0))
			mi.visibility_range_end = 6500.0
			add_child(mi)
			if part[1] > 0.0:
				_rotors.append(mi)


## 樹叢：一個實例是一小片林子，只畫四公里內的；更遠由地表顏色接手
func _forest() -> void:
	var cell := 1400.0
	var jobs := []
	for cz in range(-4, 4):
		for cx in range(-4, 4):
			jobs.append(Vector2(cx, cz) * cell)
	var found := []
	found.resize(jobs.size())
	var busy := _taken.duplicate()
	var lanes := _lanes
	var tight := World.TIGHT if Terrain.ISLANDS[Terrain.BASE_ISLAND][1] > 6000.0 else 1.0
	if Land._cover.is_empty():
		return
	var job := WorkerThreadPool.add_group_task(func(j: int) -> void:
		var r := RandomNumberGenerator.new()
		r.seed = j + 91
		var at := PackedFloat32Array()
		for k in 560:
			var p: Vector2 = jobs[j] + Vector2(r.randf(), r.randf()) * cell
			var roll := r.randf()
			var size := r.randf_range(0.75, 1.35)
			if p.length() < 950.0:
				continue
			var c := Land.cover_at(p, tight)
			if roll > c.r * 0.92 + 0.02 * float(c.a < 0.05 and Land.climate != 1):
				continue
			if lanes.any(func(l: Array) -> bool: return Geometry2D.get_closest_point_to_segment(p, l[0], l[1]).distance_to(p) < 60.0) or busy.any(func(t: Vector2) -> bool: return t.distance_to(p) < 70.0):
				continue
			var y := _floor(p)
			if y < 8.0 or y > 820.0:
				continue
			at.append_array([p.x, y - 1.5, p.y, r.randf() * TAU, size])
		found[j] = at, jobs.size(), -1, true)
	WorkerThreadPool.wait_for_group_task_completion(job)
	var mesh := _grove()
	for j in jobs.size():
		var at: PackedFloat32Array = found[j]
		if at.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = at.size() / 5
		for i in mm.instance_count:
			var b := Basis(Vector3.UP, at[i * 5 + 3]).scaled(Vector3.ONE * at[i * 5 + 4])
			mm.set_instance_transform(i, Transform3D(b, Vector3(at[i * 5] - jobs[j].x, at[i * 5 + 1], at[i * 5 + 2] - jobs[j].y)))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.position = Vector3(Terrain.BASE.x + jobs[j].x, 0, Terrain.BASE.z + jobs[j].y)
		mi.visibility_range_end = TREE_RANGE
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## 一小片林子，約四十個三角形：溫帶闊葉混針葉，寒帶積雪針葉，沙漠是矮灌叢
func _grove() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RandomNumberGenerator.new()
	r.seed = 4
	for i in 8:
		var at := Vector3.ZERO + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * 6.5 * sqrt(i)
		var h := r.randf_range(10.0, 15.5)
		var w := h * r.randf_range(0.26, 0.32)
		var col := Color(0.25, 0.36, 0.17).lerp(Color(0.38, 0.45, 0.2), r.randf())
		var belly := 0.06      # 最寬處的高度比例
		if Land.climate == 2:
			col = Color(0.3, 0.4, 0.36)
		elif Land.climate == 1:
			h *= 0.55
			w = h * 0.55
			belly = 0.3
			col = Color(0.42, 0.44, 0.24)
		elif i % 3 != 0:
			w = h * 0.46
			belly = 0.42
		var top := at + Vector3.UP * h
		for k in 5:
			var a := at + Vector3(cos(TAU * k / 5.0) * w, h * belly, sin(TAU * k / 5.0) * w)
			var b := at + Vector3(cos(TAU * (k + 1) / 5.0) * w, h * belly, sin(TAU * (k + 1) / 5.0) * w)
			var tip := Color(col, 1.0) if Land.climate != 2 else Color(0.86, 0.9, 0.94, 1.0)
			for v: Array in [[top, tip], [a, Color(col, 0.35)], [b, Color(col, 0.35)]] + ([[at, Color(col, 0.0)], [b, Color(col, 0.35)], [a, Color(col, 0.35)]] if belly > 0.1 and k % 2 == 0 else []):
				st.set_color(v[1])
				st.set_normal((((v[0] as Vector3) - at - Vector3.UP * h * 0.3).normalized() + Vector3.UP * 0.5).normalized())
				st.add_vertex(v[0])
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/foliage.gdshader")
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	return mesh


## 一批持續冒煙的煙柱，合成一個 MultiMesh。每項 [位置, 顏色, 高度, 粗細, 風偏]
static func plume(list: Array, each := 12) -> MultiMeshInstance3D:
	var quad := QuadMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/plume.gdshader")
	mat.set_shader_parameter("puff", World.puff_texture())
	quad.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = list.size() * each
	for i in mm.instance_count:
		var e: Array = list[i / each]
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, e[0]))
		mm.set_instance_color(i, e[1])
		mm.set_instance_custom_data(i, Color(float(i % each) / each + 0.013 * (i / each), e[4], e[2], e[3]))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3.ONE * -25000, Vector3.ONE * 50000)
	return mi


func _process(dt: float) -> void:
	for r in _rotors:
		r.rotation.z += dt * 0.9 / maxi(1, _rotors.count(r))
	if _train == null:
		return
	_ride = fmod(_ride + dt * 0.75, _track.size() - 1.0)
	for i in _train.instance_count:
		var t := fposmod(_ride - i * 0.53, _track.size() - 1.0)
		var k := mini(int(t), _track.size() - 2)      # 浮點誤差可能剛好落在終點
		var at := _track[k].lerp(_track[k + 1], t - k) + Vector3(Terrain.BASE.x, 3.6, Terrain.BASE.z)
		_train.set_instance_transform(i, Transform3D(Basis.looking_at((_track[k + 1] - _track[k]).normalized()), at))


func _blocked(p: Vector2) -> bool:
	for t in _taken:
		if t.distance_to(p) < 55.0:
			return true
	for l: Array in _lanes:
		if Geometry2D.get_closest_point_to_segment(p, l[0], l[1]).distance_to(p) < 45.0:
			return true
	return absf(p.x) < 700.0 and p.y > -330.0 and p.y < 330.0 or absf(p.y + 420.0) < 32.0      # 基地範圍與橫向道路


## [尺寸, 相對戰場中心的位置（y 為絕對高度）, 顏色]
func _boxes(list: Array) -> void:
	if list.is_empty():
		return
	var box := BoxMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/building.gdshader")
	mat.set_shader_parameter("noise", World.ground_noise())
	box.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = box
	mm.instance_count = list.size()
	for i in list.size():
		var at: Vector3 = list[i][1]
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(list[i][0]), Vector3(Terrain.BASE.x + at.x, at.y, Terrain.BASE.z + at.z)))
		mm.set_instance_color(i, list[i][2])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	add_child(mi)


## 貼著地形走的道路
func _road(points: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a: Vector2 = points[0]
	var b: Vector2 = points[1]
	var n := int(a.distance_to(b) / 40.0) + 1
	var w := (b - a).orthogonal().normalized() * 9.0
	var prev: PackedVector3Array = []
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		var row: PackedVector3Array = []
		for s: float in [-1.0, 1.0]:
			var q := Terrain.BASE + Vector3(p.x + w.x * s, 0, p.y + w.y * s)
			q.y = Terrain.height(q) + 1.6
			row.append(q)
		if i > 0 and minf(row[0].y, prev[0].y) > 6.0:
			var v := p.distance_to(a)
			var u := v - a.distance_to(b) / n
			for k: Array in [[prev[0], 0, u], [prev[1], 1, u], [row[1], 1, v], [prev[0], 0, u], [row[1], 1, v], [row[0], 0, v]]:
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(k[1], k[2]))
				st.add_vertex(k[0])
		prev = row
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	if mi.mesh.get_surface_count() == 0:
		mi.free()
		return
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/road.gdshader")
	mat.set_shader_parameter("noise", World.ground_noise())
	mi.material_override = mat
	add_child(mi)
