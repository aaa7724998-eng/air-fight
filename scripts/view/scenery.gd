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
		_town(Vector2(-1150, -750), 48)
		_town(Vector2(1250, -650), 40)
		if sim.mission.defend:
			_town(Vector2(0, -760), 56)
	elif Terrain.shape in ["bay", "isles", "valley"]:
		_town(Vector2(-950, -520), 26)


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


func _town(centre: Vector2, count: int) -> void:
	var list := []
	for i in count * 3:
		if list.size() >= count * 2:
			break
		var p := centre + Vector2(_rng.randi_range(-7, 7) * 56.0, _rng.randi_range(-4, 4) * 56.0)
		if _blocked(p):
			continue
		_taken.append(p)
		var ground := Terrain.height(Terrain.BASE + Vector3(p.x, 0, p.y))
		if ground < 20.0 or ground > Terrain.BASE.y + 120.0:
			continue
		var near := 1.0 - p.distance_to(centre) / 520.0
		var tall := _rng.randf_range(9.0, 16.0) + maxf(near, 0.0) * _rng.randf_range(0.0, 46.0)
		var size := Vector3(_rng.randf_range(22, 38), tall + 12.0, _rng.randf_range(20, 34))
		var wall: Color = WALLS[_rng.randi() % WALLS.size()]
		list.append([size, Vector3(p.x, ground + tall * 0.5 - 6.0, p.y), wall])
		list.append([Vector3(size.x * 0.96, 1.6, size.z * 0.96), Vector3(p.x, ground + tall + 0.6, p.y), Color(0.33, 0.23, 0.19) if tall < 18.0 else wall.darkened(0.45)])
	_boxes(list)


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
