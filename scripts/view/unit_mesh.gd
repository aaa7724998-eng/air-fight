class_name UnitMesh
extends RefCounted
## 地面、海上與低空單位的模型。每種只合成一份網格並重複使用，一個單位一次繪製（旋翼和待發飛彈另算）。
## -z 是前方，y = 0 是地面或海面，單位為公尺。

const KINDS := ["CRANE", "DEPOT", "BUNKER", "RADAR", "POWER", "RAILGUN", "SILO", "TANK", "SPAA", "TRUCK",
	"CARRIER", "DESTROYER", "CARGO", "LANDER", "HELI", "DRONE", "AIRSHIP", "BOMBER", "BATTLESHIP",
	"EWR", "JAMMER", "ABM", "COMMAND", "RAILAA", "FORTRESS", "CRUISER", "EYE"]
const OLIVE := Color(0.3, 0.31, 0.2)
const NAVY := Color(0.42, 0.46, 0.49)
const DARK := Color(0.09, 0.095, 0.1)
const CONCRETE := Color(0.52, 0.51, 0.47)
const RUST := Color(0.5, 0.22, 0.13)
const WHITE := Color(0.8, 0.8, 0.77)
const GLASS := Color(0.05, 0.09, 0.11)
const ALLY := Color(0.36, 0.44, 0.52)
const CONTAINERS := [Color(0.5, 0.2, 0.13), Color(0.16, 0.3, 0.42), Color(0.55, 0.42, 0.16), Color(0.25, 0.36, 0.26), Color(0.55, 0.55, 0.52)]

static var _cache := {}
static var _mat: ShaderMaterial


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/unit.gdshader")
		_mat.set_shader_parameter("noise", World.ground_noise())
	return _mat


static func build(parent: Node3D, g: Ground) -> void:
	var lift := g.kind == "HELI" and g.team == 0      # 我方的直升機是空降部隊
	var mi := _part(parent, "TRANSPORT" if lift else g.kind + ("_ALLY" if g.team == 0 else ""))
	if g.place == "air" and g.kind != "AIRSHIP":
		mi.position.y = 6.0
		mi.scale = Vector3.ONE * 1.4
	if g.kind in TargetMesh.KINDS:
		mi.position = Vector3.ZERO
		TargetMesh.add_parts(parent, g)
		return
	if lift:      # 前後兩具旋翼，後面那具較高
		for spot: Vector3 in [Vector3(0, 5.4, -9.6), Vector3(0, 7.9, 9.8)]:
			var rotor := _part(parent, "ROTOR")
			rotor.position = Vector3(0, 6, 0) + spot * 1.4
			rotor.scale = Vector3(1.1, 1.4, 1.1)
			rotor.name = "Rotor" if spot.z < 0.0 else "Rotor2"
	elif g.kind == "HELI":
		var rotor := _part(parent, "ROTOR")
		rotor.position = Vector3(0, 6.0 + 4.9 * 1.4, -1.5 * 1.4)
		rotor.scale = Vector3.ONE * 1.4
		rotor.name = "Rotor"
	if g.kind == "SILO":
		_part(parent, "ICBM").name = "Icbm"
	if g.kind == "AIRSHIP" and g.team == 0:
		for spot: Vector3 in FANS:
			var fan := _part(parent, "FAN")
			fan.position = spot
			fan.name = "Fan%d" % fan.get_index()


static func animate(n: Node3D, g: Ground, clock: float) -> void:
	if g.kind in TargetMesh.KINDS:
		TargetMesh.animate(n, g, clock)
		return
	if g.kind == "HELI":
		n.get_node("Rotor").rotation.y = clock * 30.0
		if n.has_node("Rotor2"):
			n.get_node("Rotor2").rotation.y = -clock * 30.0
	elif g.kind == "AIRSHIP":
		for part in n.get_children():
			if part.name.begins_with("Fan"):
				part.rotation.y = clock * 9.0


static func _part(parent: Node3D, id: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(id)
	parent.add_child(mi)
	return mi


static func mesh(id: String) -> ArrayMesh:
	if not _cache.has(id):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		match id.trim_suffix("_ALLY"):
			"TANK": _tank(st, ALLY if id.ends_with("_ALLY") else OLIVE, id.ends_with("_ALLY"))
			"SPAA": _spaa(st)
			"TRUCK": _truck(st, id.ends_with("_ALLY"))
			"CIVCAR": _civ_car(st)
			"CIVVAN": _civ_van(st)
			"LIFTER": _lifter(st)
			"BUNKER": _bunker(st)
			"CRANE": _crane(st)
			"DEPOT": _depot(st)
			"RADAR": _radar(st)
			"POWER": _power(st)
			"RAILGUN": _railgun(st)
			"SILO": _silo(st)
			"ICBM": _lathe(st, Vector3.ZERO, [[2.0, 3.6], [6.0, 4.6], [30.0, 4.6], [31.0, 3.9], [40.0, 3.9], [46.0, 2.2], [50.0, 0.05]], WHITE, 14)
			"CARRIER": _carrier(st, id.ends_with("_ALLY"))
			"DESTROYER": _destroyer(st, id.ends_with("_ALLY"))
			"BATTLESHIP": _battleship(st, id.ends_with("_ALLY"))
			"TRANSPORT": _transport(st)
			"TROOPS": _troops(st)
			"CARGO": _cargo(st)
			"LANDER": _lander(st)
			"HELI": _heli(st)
			"ROTOR": _rotor(st)
			"DRONE": _drone(st)
			"AIRSHIP": _airship(st) if id.ends_with("_ALLY") else _dreadnought(st)
			"BOMBER": _bomber(st)
			"AWACS": _awacs(st)
			"DISH": _dish(st)
			"CHUTE": _chute(st)
			"FAN": _fan(st)
			_: TargetMesh.draw(st, id.trim_suffix("_ALLY"))
		st.generate_normals()
		_cache[id] = st.commit()
		_cache[id].surface_set_material(0, material())
	return _cache[id]


# ---------------------------------------------------------------- 基本形狀

static func _box(st: SurfaceTool, size: Vector3, at: Vector3, col: Color, tilt := 0.0) -> void:
	_wedge(st, Vector2(size.x, size.z), Vector2(size.x, size.z), size.y, at - Vector3.UP * size.y * 0.5, col, 0.0, tilt)


## 上下大小不同的方台；at 是底面中心，shift 讓頂面前後偏移，tilt 以幾何中心繞 x 軸傾斜
static func _wedge(st: SurfaceTool, low: Vector2, top: Vector2, height: float, at: Vector3, col: Color, shift := 0.0, tilt := 0.0) -> void:
	st.set_smooth_group(-1)
	var p: PackedVector3Array = []
	var turn := Basis(Vector3.RIGHT, deg_to_rad(tilt))
	for layer in 2:
		var s := low if layer == 0 else top
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			p.append(at + Vector3.UP * height * 0.5 + turn * Vector3(c.x * s.x * 0.5, height * (layer - 0.5), c.y * s.y * 0.5 + shift * layer))
	for f: Array in [[4, 5, 6, 7], [3, 2, 1, 0], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]:
		PlaneMeshBuilder._quad(st, p[f[0]], p[f[1]], p[f[2]], p[f[3]], col)


## 直立的迴轉體，profile 為 [高度, 半徑]，頂端封口
static func _lathe(st: SurfaceTool, at: Vector3, profile: Array, col: Color, sides := 12) -> void:
	st.set_smooth_group(0)
	for i in profile.size() - 1:
		for k in sides:
			var a := TAU * k / sides
			var b := TAU * (k + 1) / sides
			var q: PackedVector3Array = []
			for c: Vector2 in [Vector2(i, a), Vector2(i, b), Vector2(i + 1, b), Vector2(i + 1, a)]:
				var s: Array = profile[int(c.x)]
				q.append(at + Vector3(cos(c.y) * float(s[1]), s[0], sin(c.y) * float(s[1])))
			PlaneMeshBuilder._quad(st, q[0], q[1], q[2], q[3], col)
	st.set_smooth_group(-1)
	var last: Array = profile[-1]
	for k in sides:
		var a := TAU * k / sides
		var b := TAU * (k + 1) / sides
		PlaneMeshBuilder._tri(st, at + Vector3.UP * float(last[0]), at + Vector3(cos(a) * float(last[1]), last[0], sin(a) * float(last[1])),
			at + Vector3(cos(b) * float(last[1]), last[0], sin(b) * float(last[1])), col)


## 兩點之間的桿件
static func _rod(st: SurfaceTool, a: Vector3, b: Vector3, r: float, col: Color, sides := 6) -> void:
	st.set_smooth_group(0)
	var d := (b - a).normalized()
	var u := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized() * r
	var v := d.cross(u)
	for k in sides:
		var p := u * cos(TAU * k / sides) + v * sin(TAU * k / sides)
		var q := u * cos(TAU * (k + 1) / sides) + v * sin(TAU * (k + 1) / sides)
		PlaneMeshBuilder._quad(st, a + p, b + p, b + q, a + q, col)
		PlaneMeshBuilder._tri(st, b, b + q, b + p, col)


## 側放的輪子
static func _wheel(st: SurfaceTool, at: Vector3, r: float, width: float) -> void:
	_rod(st, at - Vector3.RIGHT * width * 0.5, at + Vector3.RIGHT * width * 0.5, r, DARK, 10)


## 船殼。stations 為 [z, 甲板半寬, 水線半寬]，由船頭到船尾
static func _hull(st: SurfaceTool, stations: Array, deck: float, col: Color, deck_col: Color, sheer := 0.0) -> void:
	st.set_smooth_group(-1)
	var first: float = stations[0][0]
	var n := stations.size()
	var rows: Array[PackedVector3Array] = []
	for s: Array in stations:
		var y := deck + sheer * maxf(0.0, 1.0 - (float(s[0]) - first) / absf(first * 0.8))
		rows.append(PackedVector3Array([Vector3(s[1], y, s[0]), Vector3(s[2], 1.2, float(s[0]) + (5.0 if s == stations[0] else 0.0)), Vector3(float(s[2]) * 0.9, -10.0, float(s[0]) + (8.0 if s == stations[0] else 0.0))]))
	for i in n - 1:
		for side: float in [1.0, -1.0]:
			var m := Vector3(side, 1, 1)
			for k in 2:
				PlaneMeshBuilder._quad(st, rows[i][k] * m, rows[i + 1][k] * m, rows[i + 1][k + 1] * m, rows[i][k + 1] * m, col if k == 0 else RUST.darkened(0.35))
		var flip := Vector3(-1, 1, 1)
		PlaneMeshBuilder._quad(st, rows[i][0] * flip, rows[i][0], rows[i + 1][0], rows[i + 1][0] * flip, deck_col)
	var stern := rows[n - 1]
	var f := Vector3(-1, 1, 1)
	PlaneMeshBuilder._quad(st, stern[0], stern[0] * f, stern[2] * f, stern[2], col)


# ---------------------------------------------------------------- 陸上

static func _chassis(st: SurfaceTool, c: Color) -> void:
	for s: float in [-1.0, 1.0]:
		_wedge(st, Vector2(2.4, 12.5), Vector2(2.4, 16.0), 2.6, Vector3(s * 3.9, 0.3, 0), DARK)
		for i in 6:
			_wheel(st, Vector3(s * 4.95, 1.35, -5.4 + i * 2.15), 1.0, 0.5)
		_box(st, Vector3(0.35, 1.5, 15.0), Vector3(s * 5.15, 3.2, 0.2), c.darkened(0.12))      # 側裙
	_wedge(st, Vector2(6.0, 14.5), Vector2(6.0, 16.5), 1.8, Vector3(0, 1.2, 0), c.darkened(0.25))
	_wedge(st, Vector2(10.0, 16.8), Vector2(9.4, 12.4), 1.5, Vector3(0, 3.0, 0), c, 1.0)


static func _tank(st: SurfaceTool, c: Color, ally: bool) -> void:
	_chassis(st, c)
	_wedge(st, Vector2(7.6, 9.0), Vector2(5.4, 5.6), 2.3, Vector3(0, 4.5, 0.6), c.lightened(0.05), 0.9)
	_box(st, Vector3(6.4, 1.5, 2.2), Vector3(0, 5.6, 5.4), c.darkened(0.2))                    # 砲塔後置物籃
	_box(st, Vector3(2.0, 1.4, 2.0), Vector3(0, 5.6, -3.9), c.darkened(0.1))
	_rod(st, Vector3(0, 5.7, -4.5), Vector3(0, 6.2, -14.5), 0.36, c.darkened(0.35), 8)
	_rod(st, Vector3(0, 5.92, -8.8), Vector3(0, 6.02, -10.8), 0.56, c.darkened(0.35), 8)
	_lathe(st, Vector3(1.4, 6.7, 1.6), [[0.0, 1.0], [0.6, 0.9]], c.darkened(0.15), 8)
	_rod(st, Vector3(-2.0, 6.7, 4.0), Vector3(-2.0, 11.0, 4.6), 0.07, DARK, 3)
	_box(st, Vector3(7.5, 0.5, 3.0), Vector3(0, 4.7, 6.6), DARK)                             # 引擎散熱
	if ally:      # 我方：砲塔頂的淺色識別板，俯瞰時分得出敵我
		_box(st, Vector3(3.4, 0.12, 2.4), Vector3(-0.4, 6.9, 2.8), Color(0.45, 0.75, 0.95))


static func _spaa(st: SurfaceTool) -> void:
	_chassis(st, OLIVE)
	_wedge(st, Vector2(6.4, 7.0), Vector2(5.0, 5.4), 3.6, Vector3(0, 4.5, 0.6), OLIVE.lightened(0.06))
	for s: float in [-1.0, 1.0]:
		_box(st, Vector3(1.5, 2.0, 4.0), Vector3(s * 3.7, 7.0, 0.0), OLIVE.darkened(0.15))
		for k: float in [-0.35, 0.35]:
			_rod(st, Vector3(s * 3.7 + k, 7.2, -1.5), Vector3(s * 3.7 + k, 12.2, -9.5), 0.18, DARK, 6)
	_rod(st, Vector3(0, 8.0, 3.0), Vector3(0, 10.6, 3.0), 0.3, DARK)
	_box(st, Vector3(5.0, 1.8, 0.4), Vector3(0, 11.4, 3.0), OLIVE.lightened(0.2), -12.0)


static func _truck(st: SurfaceTool, ally := false) -> void:
	var paint := Color(0.62, 0.66, 0.68) if ally else OLIVE      # 我方撤退車隊是徵用的民用卡車
	_box(st, Vector3(3.4, 1.0, 17.0), Vector3(0, 2.2, 0), DARK)
	for s: float in [-1.0, 1.0]:
		for z: float in [-6.2, 0.6, 3.4, 6.2]:
			_wheel(st, Vector3(s * 2.9, 1.3, z), 1.3, 1.1)
	_wedge(st, Vector2(6.0, 4.6), Vector2(5.4, 3.0), 4.6, Vector3(0, 2.6, -6.4), paint, 0.6)
	_box(st, Vector3(4.8, 1.5, 0.3), Vector3(0, 5.7, -7.9), GLASS, 12.0)
	_box(st, Vector3(6.4, 1.6, 12.0), Vector3(0, 3.6, 2.6), paint.darkened(0.15))
	PlaneMeshBuilder._loft(st, 0.0, 4.4, [[-3.4, 0.05, 0.05, 0.05, 2.6], [-3.38, 3.1, 3.7, 0.2, 2.6], [8.6, 3.1, 3.7, 0.2, 2.6], [8.62, 0.05, 0.05, 0.05, 2.6]],
		Color(0.3, 0.42, 0.52) if ally else Color(0.42, 0.4, 0.29), 14)      # 帆布篷


static func _bunker(st: SurfaceTool) -> void:
	_wedge(st, Vector2(52, 44), Vector2(36, 28), 5.0, Vector3(0, -1.5, 0), Color(0.33, 0.31, 0.2))      # 覆土
	_wedge(st, Vector2(34, 26), Vector2(29, 21), 6.5, Vector3(0, 2.5, 0), CONCRETE)
	_wedge(st, Vector2(25, 18), Vector2(21, 14), 3.6, Vector3(0, 9.0, 0), CONCRETE.darkened(0.12))
	_box(st, Vector3(19, 1.3, 1.6), Vector3(0, 10.4, 8.2), DARK)
	_box(st, Vector3(24, 1.3, 1.6), Vector3(0, 6.8, 11.6), DARK)
	_rod(st, Vector3(0, 10.4, 8.0), Vector3(0, 11.0, 17.0), 0.7, DARK, 8)
	_lathe(st, Vector3(-6, 12.6, -2), [[0.0, 2.6], [1.2, 2.2], [1.9, 0.6]], OLIVE.darkened(0.2), 10)
	_rod(st, Vector3(8, 12, -4), Vector3(8, 24, -4), 0.15, DARK, 3)


static func _crane(st: SurfaceTool) -> void:
	var c := Color(0.62, 0.3, 0.12)
	for x: float in [-14.0, 14.0]:
		for z: float in [-14.0, 14.0]:
			_box(st, Vector3(2.6, 56, 2.6), Vector3(x, 28, z), c)
			_box(st, Vector3(4, 3, 8), Vector3(x, 1.5, z), DARK)
		_rod(st, Vector3(x, 16, -14), Vector3(x, 54, 14), 0.8, c.darkened(0.1), 4)
		_box(st, Vector3(2, 2.4, 28), Vector3(x, 16, 0), c)
		_box(st, Vector3(2.4, 4, 104), Vector3(x * 0.35, 58, 24), c.lightened(0.06))              # 雙樑吊臂伸向海面
		_rod(st, Vector3(x * 0.35, 82, -8), Vector3(x * 0.35, 60, 72), 0.5, c, 4)
		_rod(st, Vector3(x * 0.35, 82, -8), Vector3(x * 0.35, 60, -26), 0.5, c, 4)
		_rod(st, Vector3(x, 56, -14), Vector3(x * 0.35, 83, -8), 1.0, c, 4)
	for z: float in [-14.0, 14.0]:
		_box(st, Vector3(30, 3, 2.6), Vector3(0, 55, z), c)
	_box(st, Vector3(12, 8, 13), Vector3(0, 64, -18), WHITE.darkened(0.1))
	_box(st, Vector3(7, 4, 6), Vector3(0, 54.5, 50), DARK)
	for x: float in [-2.5, 2.5]:
		_rod(st, Vector3(x, 53, 50), Vector3(x, 33, 50), 0.12, DARK, 3)
	_box(st, Vector3(6, 6, 15), Vector3(0, 30, 50), CONTAINERS[1])


static func _depot(st: SurfaceTool) -> void:
	_box(st, Vector3(150, 1.6, 92), Vector3(0, 0.3, 4), CONCRETE.darkened(0.3))
	_box(st, Vector3(130, 17, 60), Vector3(0, 9, 0), Color(0.5, 0.52, 0.5))
	for i in 5:      # 鋸齒形屋頂，立面是採光窗
		_wedge(st, Vector2(26, 60), Vector2(1, 60), 8.0, Vector3((i - 2) * 26.0, 17.5, 0), Color(0.36, 0.25, 0.21))
	for i in 5:
		_box(st, Vector3(14, 11, 1), Vector3((i - 2) * 25.0, 6.5, 30.3), DARK.lightened(0.12))
		_box(st, Vector3(16, 0.6, 5), Vector3((i - 2) * 25.0, 13.0, 32), Color(0.36, 0.25, 0.21))
	for i in 9:
		_box(st, Vector3(6, 6, 14), Vector3(-58 + i * 13.0, 4.0 + (6.0 if i % 3 == 0 else 0.0), 44), CONTAINERS[i % 5])
		if i % 3 == 0:
			_box(st, Vector3(6, 6, 14), Vector3(-58 + i * 13.0, 4.0, 44), CONTAINERS[(i + 2) % 5])


static func _radar(st: SurfaceTool) -> void:
	_box(st, Vector3(44, 1.6, 40), Vector3(0, 0.3, 0), CONCRETE.darkened(0.25))
	_wedge(st, Vector2(28, 24), Vector2(24, 20), 11, Vector3(0, 0.6, 0), CONCRETE)
	_box(st, Vector3(18, 2.2, 0.6), Vector3(0, 7.5, 11.4), GLASS)
	_lathe(st, Vector3(-15, 1, -14), [[0.0, 5.0], [5.0, 5.0], [6.0, 6.4], [10.0, 7.4], [14.0, 6.0], [17.0, 2.6], [17.7, 0.1]], WHITE, 14)      # 天線罩
	for s: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			_rod(st, Vector3(s * 5, 11, z * 5), Vector3(s * 2, 26, z * 2), 0.5, NAVY, 4)
	_lathe(st, Vector3(0, 26, 0), [[0.0, 3.4], [3.0, 3.0]], NAVY.darkened(0.2), 10)
	for i in 7:      # 弧形天線面
		var a := (i - 3) * 0.17
		_wedge(st, Vector2(6.0, 1.0), Vector2(6.0, 1.0), 15.0, Vector3(sin(a) * 34.0, 29.0 - absf(i - 3) * 0.0, cos(a) * 34.0 - 31.0), NAVY.lightened(0.18), 0.0, -10.0)
	_rod(st, Vector3(0, 30, 3), Vector3(0, 33, 15), 0.5, NAVY, 4)
	_box(st, Vector3(5, 3, 2), Vector3(0, 33.5, 15.5), DARK)


static func _power(st: SurfaceTool) -> void:
	_box(st, Vector3(104, 1.6, 66), Vector3(8, 0.3, 0), CONCRETE.darkened(0.3))
	for x: float in [-24.0, 6.0]:      # 冷卻塔
		_lathe(st, Vector3(x, 0, -12), [[0.0, 14.5], [8.0, 12.6], [18.0, 10.6], [28.0, 9.7], [36.0, 9.9], [42.0, 10.8], [41.0, 9.8], [30.0, 8.6]], CONCRETE.lightened(0.12), 20)
	_box(st, Vector3(52, 16, 20), Vector3(-8, 8, 18), Color(0.48, 0.5, 0.49))
	_box(st, Vector3(48, 2.4, 0.6), Vector3(-8, 12, 28.2), GLASS)
	_lathe(st, Vector3(26, 0, 18), [[0.0, 2.6], [54.0, 1.8]], WHITE, 10)
	_lathe(st, Vector3(26, 0, 18), [[44.0, 2.15], [49.0, 2.05]], RUST, 10)
	for i in 6:      # 變電場
		var at := Vector3(38 + (i % 2) * 13.0, 0, -18 + (i / 2) * 16.0)
		_box(st, Vector3(6.5, 6, 8), at + Vector3.UP * 4.0, NAVY.darkened(0.2))
		for k: float in [-2.0, 0.0, 2.0]:
			_rod(st, at + Vector3(k, 7, 0), at + Vector3(k, 11, 0), 0.35, WHITE, 5)
	for z: float in [-24.0, 22.0]:
		_rod(st, Vector3(56, 0, z), Vector3(56, 26, z), 0.7, NAVY, 4)
		_box(st, Vector3(16, 0.8, 0.8), Vector3(56, 22, z), NAVY)


## 仰角 28 度，砲口朝 +z（來犯方向）
static func _railgun(st: SurfaceTool) -> void:
	_lathe(st, Vector3.ZERO, [[-2.0, 52.0], [4.0, 48.0], [5.0, 44.0], [5.0, 34.0], [9.0, 32.0], [10.0, 28.0]], CONCRETE, 24)
	_lathe(st, Vector3.ZERO, [[10.0, 25.0], [15.0, 24.0]], NAVY.darkened(0.35), 20)
	var dir := Vector3(0, sin(deg_to_rad(28)), cos(deg_to_rad(28)))
	var from := Vector3(0, 24, -14)
	for s: float in [-1.0, 1.0]:
		_wedge(st, Vector2(7, 34), Vector2(5, 15), 21, Vector3(s * 14, 14, 0), NAVY.darkened(0.15))
		_box(st, Vector3(3.4, 7.5, 118), from + dir * 58.0 + Vector3(s * 5.4, 0, 0), DARK.lightened(0.09), -28.0)
		_box(st, Vector3(1.0, 1.2, 116), from + dir * 58.0 + Vector3(s * 3.2, 0, 0), Color(0.25, 0.55, 0.75), -28.0)      # 導軌
		for k in 4:      # 電容組
			_box(st, Vector3(9, 9, 7), Vector3(s * 38, 9, -21 + k * 13.0), NAVY.darkened(0.25))
			_rod(st, Vector3(s * 34, 12, -21 + k * 13.0), Vector3(s * 15, 17, -8 + k * 5.0), 0.8, DARK, 5)
	for i in 8:      # 束縛箍
		_box(st, Vector3(16, 13 - i * 0.5, 3.4), from + dir * (12.0 + i * 14.5), NAVY.darkened(0.05), -28.0)
	_box(st, Vector3(15, 14, 22), from - dir * 4.0, NAVY.darkened(0.25), -28.0)


static func _silo(st: SurfaceTool) -> void:
	_box(st, Vector3(62, 2.4, 62), Vector3(0, 0.4, 0), CONCRETE.darkened(0.15))
	_lathe(st, Vector3.ZERO, [[1.5, 15.0], [4.5, 13.5], [4.5, 9.0], [-3.0, 8.5]], CONCRETE.lightened(0.08), 20)
	_lathe(st, Vector3.ZERO, [[1.7, 8.8], [1.8, 0.1]], DARK, 16)
	_box(st, Vector3(26, 4, 26), Vector3(0, 14.5, -24), NAVY.darkened(0.2), 72.0)              # 掀開的井蓋
	for s: float in [-1.0, 1.0]:
		_rod(st, Vector3(s * 9, 3, -13), Vector3(s * 9, 16, -22), 0.9, WHITE, 6)
		_box(st, Vector3(3, 0.3, 60), Vector3(s * 28, 1.8, 0), Color(0.65, 0.5, 0.1))
	for x: float in [16.0, 21.0]:      # 檢修塔
		for z: float in [-3.0, 3.0]:
			_box(st, Vector3(0.9, 40, 0.9), Vector3(x, 21, z), RUST)
	for y: float in [10.0, 20.0, 30.0, 40.0]:
		_box(st, Vector3(12, 0.8, 7), Vector3(15.5, y, 0), RUST.lightened(0.08))
	_box(st, Vector3(12, 6, 9), Vector3(-22, 4.4, 20), CONCRETE)


# ---------------------------------------------------------------- 海上

## 艦艇配色：我方淺藍灰、藍色識別帶；敵方暗褐灰、暗紅甲板
const SHIP_ALLY := [Color(0.53, 0.6, 0.66), Color(0.31, 0.38, 0.45), Color(0.15, 0.42, 0.68)]
const SHIP_FOE := [Color(0.35, 0.335, 0.325), Color(0.33, 0.185, 0.15), Color(0.5, 0.11, 0.08)]


## 兩舷艦艏的識別帶
static func _ship_band(st: SurfaceTool, col: Color, z: float, half: float, height: float, width: float) -> void:
	for s: float in [-1.0, 1.0]:
		_box(st, Vector3(0.5, height, width), Vector3(s * half, height * 0.5 + 2.4, z), col)


static func _carrier(st: SurfaceTool, ally: bool) -> void:
	var tone: Array = SHIP_ALLY if ally else SHIP_FOE
	var hull: Color = tone[0]
	var deck: Color = Color(0.22, 0.26, 0.3) if ally else Color(0.21, 0.17, 0.155)
	_ship_band(st, tone[2], -30, 21.6, 9.0, 24)
	_hull(st, [[-152, 9, 0.6], [-120, 17, 9], [-70, 21, 17], [60, 22, 19], [130, 21, 18], [148, 20, 16]], 15.0, hull.darkened(0.12), deck)
	# 飛行甲板：左舷外張的斜角甲板
	st.set_smooth_group(-1)
	var edge := [Vector2(-13, -155), Vector2(13, -155), Vector2(24, -95), Vector2(33, -60), Vector2(34, 95), Vector2(26, 120), Vector2(24, 154),
		Vector2(-22, 154), Vector2(-32, 118), Vector2(-42, 40), Vector2(-40, -20), Vector2(-24, -62), Vector2(-19, -110)]
	var mid := Vector3(0, 20, 0)
	for i in edge.size():
		var a := Vector3(edge[i].x, 20, edge[i].y)
		var b := Vector3(edge[(i + 1) % edge.size()].x, 20, edge[(i + 1) % edge.size()].y)
		PlaneMeshBuilder._tri(st, mid, a, b, deck)
		PlaneMeshBuilder._quad(st, a, a - Vector3.UP * 3.0, b - Vector3.UP * 3.0, b, hull.darkened(0.2))
		PlaneMeshBuilder._quad(st, a - Vector3.UP * 3.0, Vector3(a.x * 0.55, 10, a.z * 0.97), Vector3(b.x * 0.55, 10, b.z * 0.97), b - Vector3.UP * 3.0, hull.darkened(0.3))
	for i in 11:      # 降落區中線與彈射軌
		_strip(st, Vector3(lerpf(2.0, -27.0, i / 11.0), 20.15, lerpf(140, -28, i / 11.0)), 9.0, 0.9, 0.17, WHITE)
	_strip(st, Vector3(-3, 20.15, 56), 176.0, 0.5, 0.17, Color(0.6, 0.5, 0.15), -10.0)
	_strip(st, Vector3(-3, 20.15, 56), 176.0, 0.5, 0.17, Color(0.6, 0.5, 0.15), 10.0)
	for x: float in [-7.0, 8.0]:
		_strip(st, Vector3(x, 20.15, -100), 92.0, 0.7, 0.0, DARK)
	for z: float in [-46.0, 62.0]:
		_strip(st, Vector3(28, 20.12, z), 24.0, 13.0, 0.0, deck.lightened(0.09))      # 升降機
	# 艦島
	_wedge(st, Vector2(11, 44), Vector2(9, 36), 13, Vector3(27, 20, 12), hull)
	_wedge(st, Vector2(12, 20), Vector2(10, 16), 9, Vector3(26.5, 33, 2), hull.lightened(0.04))
	_box(st, Vector3(12.4, 1.8, 17), Vector3(26.4, 39, 1), GLASS)
	_wedge(st, Vector2(7, 9), Vector2(5, 7), 7, Vector3(27, 33, 21), hull.darkened(0.15))
	_rod(st, Vector3(26.5, 42, 5), Vector3(26.5, 66, 6), 0.8, hull, 6)
	_box(st, Vector3(9, 0.6, 0.6), Vector3(26.5, 56, 5.6), hull)
	_box(st, Vector3(8, 4.4, 0.8), Vector3(26.5, 47, 1.5), hull.lightened(0.15), 8.0)
	_lathe(st, Vector3(27, 40, 22), [[0.0, 1.6], [2.0, 2.4], [4.6, 0.2]], WHITE, 10)
	for p: Vector3 in [Vector3(25, 0, -72), Vector3(26, 0, -34), Vector3(27, 0, -22), Vector3(29, 0, 84), Vector3(20, 0, 102), Vector3(-16, 0, 134), Vector3(18, 0, 138)]:
		_parked(st, Vector3(p.x, 21.2, p.z))


## 甲板上的細長標線
static func _strip(st: SurfaceTool, c: Vector3, length: float, width: float, slope: float, col: Color, side := 0.0) -> void:
	st.set_smooth_group(-1)
	var d := Vector3(slope, 0, 1).normalized() if side == 0.0 else Vector3(0.17, 0, 1).normalized()
	var w := Vector3(d.z, 0, -d.x)
	c += w * side
	PlaneMeshBuilder._quad(st, c - d * length * 0.5 - w * width * 0.5, c - d * length * 0.5 + w * width * 0.5, c + d * length * 0.5 + w * width * 0.5, c + d * length * 0.5 - w * width * 0.5, col)


## 停在甲板上的飛機，只求遠看像
static func _parked(st: SurfaceTool, at: Vector3) -> void:
	var c := Color(0.45, 0.48, 0.5)
	_wedge(st, Vector2(1.8, 15), Vector2(1.2, 9), 1.8, at - Vector3.UP * 0.9, c, 1.0)
	st.set_smooth_group(-1)
	for s: float in [-1.0, 1.0]:
		PlaneMeshBuilder._quad(st, at + Vector3(s * 0.8, 0, -3), at + Vector3(s * 5.6, 0, 2.6), at + Vector3(s * 5.6, 0, 4), at + Vector3(s * 0.8, 0, 4.6), c)
		PlaneMeshBuilder._tri(st, at + Vector3(s, 0.4, 4), at + Vector3(s * 1.8, 3.4, 7.4), at + Vector3(s, 0.4, 7.6), c.darkened(0.2))


static func _destroyer(st: SurfaceTool, ally: bool) -> void:
	var tone: Array = SHIP_ALLY if ally else SHIP_FOE
	var c: Color = tone[0]
	_ship_band(st, tone[2], -26, 10.4, 5.0, 9)
	_hull(st, [[-76, 1.2, 0.3], [-58, 7, 3], [-34, 10, 8], [40, 10.5, 9.5], [75, 9, 8]], 8.5, c.darkened(0.08), tone[1], 5.0)
	_wedge(st, Vector2(17, 40), Vector2(13, 32), 9, Vector3(0, 8, -6), c, 1.0)
	_wedge(st, Vector2(15, 17), Vector2(11, 11), 8, Vector3(0, 17, -14), c.lightened(0.04), 0.8)
	_box(st, Vector3(12.4, 1.5, 0.8), Vector3(0, 22, -20.4), GLASS, -18.0)
	for s: float in [-1.0, 1.0]:      # 相位陣列雷達面板
		_box(st, Vector3(0.6, 4.4, 4.6), Vector3(s * 6.9, 20.2, -13), c.darkened(0.3))
	_wedge(st, Vector2(5, 5), Vector2(1.4, 1.4), 20, Vector3(0, 24, -9), c.darkened(0.05), 1.5)
	_box(st, Vector3(9, 0.6, 0.8), Vector3(0, 35, -8), c)
	_lathe(st, Vector3(0, 43.5, -7.4), [[0.0, 1.0], [1.6, 1.5], [3.0, 0.1]], WHITE, 8)
	_wedge(st, Vector2(9, 10), Vector2(6, 7), 9, Vector3(0, 16.5, 10), c.darkened(0.12), 1.0)      # 煙囪
	_box(st, Vector3(5, 0.6, 5.6), Vector3(0, 25.6, 11), DARK)
	_wedge(st, Vector2(15, 22), Vector2(12, 19), 8, Vector3(0, 8, 34), c)                          # 機庫
	_box(st, Vector3(8, 6, 0.5), Vector3(0, 11.4, 44.6), DARK.lightened(0.15))
	_strip(st, Vector3(0, 8.65, 60), 15.0, 0.6, 0.0, WHITE)
	_strip(st, Vector3(0, 8.65, 60), 0.6, 9.0, 0.0, WHITE)
	_wedge(st, Vector2(5.6, 7.5), Vector2(3, 4), 4, Vector3(0, 10, -47), c.lightened(0.04), 0.6)      # 主砲
	_rod(st, Vector3(0, 12.4, -49), Vector3(0, 14.4, -61), 0.4, DARK, 6)
	for i in 8:      # 垂直發射系統
		_box(st, Vector3(1.8, 0.3, 1.8), Vector3((i % 4 - 1.5) * 2.4, 10.2, -36 + (i / 4) * 2.6), DARK)
	for s: float in [-1.0, 1.0]:
		_box(st, Vector3(1.8, 1.8, 7), Vector3(s * 6, 11, 21), c.darkened(0.2))


## 戰艦，長約 260 公尺：三座三聯裝主砲、層疊高塔、兩舷副砲
static func _battleship(st: SurfaceTool, ally: bool) -> void:
	var tone: Array = SHIP_ALLY if ally else SHIP_FOE
	var c: Color = tone[0]
	_hull(st, [[-132, 1.6, 0.4], [-104, 9, 4], [-66, 15.5, 12], [-10, 18, 16.5], [66, 17.5, 16], [112, 13, 11.5], [130, 8, 7]], 11.0, c.darkened(0.08), tone[1], 7.0)
	_ship_band(st, tone[2], -52, 16.6, 6.5, 14)
	_box(st, Vector3(37, 3.4, 116), Vector3(0, 4.6, 12), c.darkened(0.2))      # 舷側裝甲帶
	_wedge(st, Vector2(26, 92), Vector2(21, 82), 6, Vector3(0, 11, 14), c)
	_wedge(st, Vector2(15, 24), Vector2(15, 24), 5.5, Vector3(0, 11, -44), c.darkened(0.06))
	_big_turret(st, Vector3(0, 12.2, -73), -1.0, c)
	_big_turret(st, Vector3(0, 17.0, -45), -1.0, c)
	_big_turret(st, Vector3(0, 11.6, 83), 1.0, c)
	# 前塔
	_wedge(st, Vector2(17, 24), Vector2(13, 18), 11, Vector3(0, 17, -14), c.lightened(0.03), 1.0)
	_wedge(st, Vector2(12, 15), Vector2(9, 11), 10, Vector3(0, 28, -13), c, 0.6)
	_wedge(st, Vector2(8, 9), Vector2(6, 7), 9, Vector3(0, 38, -12), c.lightened(0.05), 0.4)
	for row: Array in [[14.0, 24.5, -23.2, -20.0], [10.0, 34.6, -19.0, -14.0], [6.6, 43.6, -15.6, -8.0]]:
		_box(st, Vector3(row[0], 1.5, 0.8), Vector3(0, row[1], row[2]), GLASS, row[3])
	_box(st, Vector3(15, 1.8, 2.4), Vector3(0, 48, -11.6), c.darkened(0.15))      # 測距儀
	_rod(st, Vector3(0, 47, -9), Vector3(0, 64, -8), 0.6, c.darkened(0.2), 6)
	_box(st, Vector3(10, 0.6, 0.7), Vector3(0, 57, -8.4), c.darkened(0.2))
	# 煙囪與後艦橋
	_wedge(st, Vector2(11, 15), Vector2(8, 11), 19, Vector3(0, 17, 14), c.darkened(0.12), 2.0)
	_box(st, Vector3(6.6, 0.8, 9), Vector3(0, 36, 16), DARK)
	_wedge(st, Vector2(13, 15), Vector2(9, 11), 14, Vector3(0, 17, 41), c)
	_box(st, Vector3(10, 1.6, 2.0), Vector3(0, 32, 41), c.darkened(0.15))
	for s: float in [-1.0, 1.0]:
		for i in 4:      # 副砲
			var at := Vector3(s * 14.6, 14.0, -14.0 + i * 19.0)
			_wedge(st, Vector2(6.5, 7.5), Vector2(4.8, 5.4), 4, at, c.lightened(0.05))
			for k: float in [-1.0, 1.0]:
				_rod(st, at + Vector3(s * 2.0, 2.4, k), at + Vector3(s * 9.5, 5.4, k - 1.2), 0.36, DARK, 6)
		_box(st, Vector3(2.4, 2.4, 9), Vector3(s * 9.5, 19, 26), c.darkened(0.25))
	_strip(st, Vector3(0, 11.2, 113), 13.0, 0.8, 0.0, WHITE)
	_strip(st, Vector3(0, 11.2, 113), 0.8, 11.0, 0.0, WHITE)


## 三聯裝主砲塔，side = -1 朝艦艏
static func _big_turret(st: SurfaceTool, at: Vector3, side: float, c: Color) -> void:
	_lathe(st, at, [[-1.6, 7.4], [0.6, 7.4]], c.darkened(0.25), 16)
	_wedge(st, Vector2(15, 17), Vector2(11.5, 11.5), 5.4, at + Vector3(0, 0.6, -side * 1.5), c.lightened(0.05), -side * 1.6)
	for x: float in [-3.6, 0.0, 3.6]:
		_rod(st, at + Vector3(x, 3.4, side * 5.0), at + Vector3(x, 6.4, side * 27.0), 0.72, DARK, 8)
		_rod(st, at + Vector3(x, 3.4, side * 5.0), at + Vector3(x, 4.4, side * 12.0), 1.1, c.darkened(0.3), 8)


static func _cargo(st: SurfaceTool) -> void:
	_hull(st, [[-90, 2, 0.4], [-74, 11, 6], [-52, 15, 13], [62, 15, 14], [90, 13, 11]], 13.0, Color(0.22, 0.12, 0.1), Color(0.35, 0.2, 0.16), 4.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for bay in 8:
		for row in 4:
			var tall := rng.randi_range(1, 3)
			for k in tall:
				_box(st, Vector3(6.2, 5.6, 14.0), Vector3((row - 1.5) * 6.6, 16.2 + k * 5.7, -62 + bay * 15.0), CONTAINERS[rng.randi() % 5])
	_box(st, Vector3(26, 24, 13), Vector3(0, 25, 70), WHITE)
	_box(st, Vector3(30, 4, 11), Vector3(0, 38, 69), WHITE.darkened(0.06))
	_box(st, Vector3(28, 1.8, 0.6), Vector3(0, 38.6, 63.4), GLASS)
	for y: float in [18.0, 23.0, 28.0, 33.0]:
		_box(st, Vector3(22, 1.2, 0.4), Vector3(0, y, 63.4), GLASS)
	_wedge(st, Vector2(8, 7), Vector2(6, 5), 13, Vector3(0, 30, 81), RUST)
	_rod(st, Vector3(0, 40, 69), Vector3(0, 52, 69), 0.5, WHITE, 5)


static func _lander(st: SurfaceTool) -> void:
	var c := NAVY.darkened(0.1)
	_wedge(st, Vector2(13, 34), Vector2(16, 38), 5, Vector3(0, -1.5, 0), c.darkened(0.2))
	for s: float in [-1.0, 1.0]:
		_wedge(st, Vector2(2.2, 37), Vector2(1.6, 36), 5.5, Vector3(s * 7.2, 3, 0), c)
	_box(st, Vector3(13, 8, 1.2), Vector3(0, 6.2, -20), c.darkened(0.3), 22.0)      # 前跳板
	_wedge(st, Vector2(12, 7), Vector2(9, 5), 6, Vector3(0, 6, 14), c.lightened(0.05))
	_box(st, Vector3(8.6, 1.2, 0.4), Vector3(0, 10.2, 10.9), GLASS)
	_rod(st, Vector3(0, 12, 15), Vector3(0, 19, 15), 0.25, DARK, 4)
	_box(st, Vector3(7, 3.4, 11), Vector3(0, 5.0, -4), OLIVE)                          # 艙內車輛
	_box(st, Vector3(4.6, 2, 5), Vector3(0, 7.4, -3), OLIVE.lightened(0.05))


# ---------------------------------------------------------------- 低空

static func _heli(st: SurfaceTool) -> void:
	var c := OLIVE.darkened(0.25)
	PlaneMeshBuilder._loft(st, 0.0, 0.0, [[-12.6, 0.2, 0.2, 0.3, 2.0], [-11.6, 1.0, 0.7, 1.0, 2.2], [-9.0, 1.5, 1.2, 1.7, 2.4], [-5.0, 1.9, 2.0, 2.0, 2.8], [2.0, 2.0, 2.3, 2.0, 3.0],
		[5.5, 1.4, 1.9, 1.1, 2.4], [9.0, 0.8, 1.5, 0.0, 2.0], [22.0, 0.45, 1.3, -0.4, 2.0], [23.5, 0.1, 1.0, -0.6, 2.0]], c, 12)
	for z: Array in [[-8.8, 1.0, 1.7], [-5.6, 1.7, 2.3]]:      # 前後兩段階梯式座艙
		_wedge(st, Vector2(2.3, 4.0), Vector2(1.5, 1.8), float(z[2]), Vector3(0, z[1], z[0]), GLASS, 0.4)
	for s: float in [-1.0, 1.0]:
		_wedge(st, Vector2(1.7, 7.0), Vector2(1.4, 5.0), 1.7, Vector3(s * 1.6, 1.9, 0.4), c.darkened(0.15))
		_box(st, Vector3(5.4, 0.4, 2.6), Vector3(s * 4.3, 0.1, -1.0), c)
		for x: float in [4.0, 6.0]:
			_rod(st, Vector3(s * x, -0.9, -3.4), Vector3(s * x, -0.9, 1.6), 0.75, DARK.lightened(0.08), 8)
		_rod(st, Vector3(s * 1.7, -1.6, -4.0), Vector3(s * 2.6, -3.4, -4.4), 0.25, DARK, 4)
		_wheel(st, Vector3(s * 2.7, -3.6, -4.4), 0.8, 0.6)
		_box(st, Vector3(3.0, 0.25, 1.4), Vector3(s * 1.9, 1.0, 20.5), c)
	_rod(st, Vector3(0, -1.6, -10.4), Vector3(0, -2.0, -14.4), 0.2, DARK, 5)
	_wedge(st, Vector2(0.6, 3.6), Vector2(0.4, 2.0), 5.4, Vector3(0, 0.8, 22.4), c, 1.6)
	_rod(st, Vector3(0, 2.0, -1.5), Vector3(0, 4.9, -1.5), 0.45, DARK, 6)
	for a in 2:
		var d := Vector3(0, cos(a * PI * 0.5 + 0.4), sin(a * PI * 0.5 + 0.4)) * 3.0
		_rod(st, Vector3(0.8, 5.4, 24.2) - d, Vector3(0.8, 5.4, 24.2) + d, 0.16, DARK, 4)


static func _rotor(st: SurfaceTool) -> void:
	_lathe(st, Vector3.ZERO, [[-0.4, 0.9], [0.5, 0.7]], DARK, 8)
	st.set_smooth_group(-1)
	for i in 5:
		var d := Vector3(cos(TAU * i / 5.0), 0, sin(TAU * i / 5.0))
		var w := Vector3(-d.z, 0, d.x) * 0.45
		PlaneMeshBuilder._quad(st, d * 0.8 - w, d * 14.0 - w + Vector3.DOWN * 0.3, d * 14.0 + w + Vector3.DOWN * 0.3, d * 0.8 + w, DARK)


static func _drone(st: SurfaceTool) -> void:
	var c := Color(0.5, 0.52, 0.52)
	PlaneMeshBuilder._loft(st, 0.0, 0.0, [[-6.4, 0.2, 0.3, 0.2, 2.0], [-5.4, 0.75, 1.0, 0.6, 2.0], [-3.4, 0.85, 1.05, 0.7, 2.0], [1.0, 0.65, 0.65, 0.6, 2.0], [4.6, 0.6, 0.6, 0.55, 2.0], [5.6, 0.2, 0.2, 0.2, 2.0]], c, 10)
	for s: float in [-1.0, 1.0]:
		PlaneMeshBuilder._wing(st, Vector3(s * 0.5, 0.1, -1.4), Vector3(s * 10.2, 0.5, 0.2), Vector3(s * 10.2, 0.5, 1.0), Vector3(s * 0.5, 0.1, 1.0), 0.28, 0.1, c, c, 1.0)
		PlaneMeshBuilder._wing(st, Vector3(s * 0.3, 0.2, 3.4), Vector3(s * 2.9, 2.5, 4.9), Vector3(s * 2.9, 2.5, 5.9), Vector3(s * 0.3, 0.2, 5.2), 0.16, 0.07, c.darkened(0.15), c, 1.0)
		_rod(st, Vector3(s * 3.2, -0.5, -2.0), Vector3(s * 3.2, -0.5, 0.6), 0.2, DARK, 5)
	_lathe(st, Vector3(0, -1.2, -4.0), [[0.0, 0.3], [0.3, 0.5], [0.7, 0.5]], DARK, 8)
	_rod(st, Vector3(-1.7, 0, 5.8), Vector3(1.7, 0, 5.8), 0.12, DARK, 4)


## 重轟炸機，長約 95 公尺：細長機身、大後掠主翼、翼下兩組雙聯發動機
static func _bomber(st: SurfaceTool) -> void:
	var c := Color(0.4, 0.43, 0.46)
	PlaneMeshBuilder._loft(st, 0.0, 0.0, [[-48.0, 0.1, 0.1, 0.1, 2.0], [-45.0, 1.5, 1.3, 1.5, 2.0], [-39.0, 2.9, 2.9, 2.7, 2.1], [-30.0, 3.3, 3.4, 3.2, 2.2], [20.0, 3.3, 3.3, 3.2, 2.3],
		[36.0, 2.1, 2.8, 1.4, 2.0], [47.0, 0.4, 1.4, 0.0, 2.0]], c, 16)
	_wedge(st, Vector2(4.2, 5.0), Vector2(3.0, 1.8), 1.7, Vector3(0, 2.1, -38.0), GLASS, 0.9)
	for s: float in [-1.0, 1.0]:
		PlaneMeshBuilder._wing(st, Vector3(s * 2.6, 1.2, -16), Vector3(s * 45, 3.0, 17), Vector3(s * 45, 3.0, 21.5), Vector3(s * 2.6, 1.2, 6), 2.2, 0.6, c, c, 1.0)
		PlaneMeshBuilder._wing(st, Vector3(s * 1.4, 1.6, 33), Vector3(s * 16, 2.4, 43), Vector3(s * 16, 2.4, 47), Vector3(s * 1.4, 1.6, 43.5), 0.9, 0.3, c, c, 1.0)
		for k: Array in [[13.0, -8.0], [26.0, 2.0]]:
			for d: float in [-1.55, 1.55]:
				PlaneMeshBuilder._loft(st, s * float(k[0]) + d, -1.7, [[float(k[1]) - 5.0, 1.0, 1.0, 1.0, 2.0], [float(k[1]) - 3.0, 1.45, 1.45, 1.45, 2.0], [float(k[1]) + 3.0, 1.3, 1.3, 1.3, 2.0], [float(k[1]) + 5.5, 0.8, 0.8, 0.8, 2.0], [float(k[1]) + 5.4, 0.05, 0.05, 0.05, 2.0]], c.darkened(0.2), 10)
				PlaneMeshBuilder._loft(st, s * float(k[0]) + d, -1.7, [[float(k[1]) - 5.05, 0.9, 0.9, 0.9, 2.0], [float(k[1]) - 5.0, 0.05, 0.05, 0.05, 2.0]], DARK, 10)
			_wedge(st, Vector2(0.7, 7.0), Vector2(0.7, 8.0), 3.4, Vector3(s * float(k[0]), -1.2, float(k[1]) + 1.5), c.darkened(0.1))
	PlaneMeshBuilder._wing(st, Vector3(0, 2.4, 27), Vector3(0, 14.5, 42), Vector3(0, 14.5, 47), Vector3(0, 2.0, 44), 1.0, 0.35, c, c, 1.0)
	_box(st, Vector3(3.6, 0.2, 24), Vector3(0, -3.25, 0), DARK)      # 打開的彈艙
	for s: float in [-1.0, 1.0]:
		_box(st, Vector3(0.2, 2.4, 24), Vector3(s * 2.1, -4.1, 0), c.darkened(0.15))


## 預警機，長約 48 公尺；旋轉雷達罩是另一份網格 DISH，放在 (0, 9.4, 7)
static func _awacs(st: SurfaceTool) -> void:
	var c := Color(0.62, 0.65, 0.67)
	PlaneMeshBuilder._loft(st, 0.0, 0.0, [[-24.0, 0.1, 0.1, 0.1, 2.0], [-23.0, 1.0, 0.8, 1.0, 2.0], [-20.0, 2.2, 2.1, 2.0, 2.0], [-16.0, 2.6, 2.7, 2.6, 2.0], [10.0, 2.6, 2.7, 2.6, 2.0], [23.0, 0.7, 2.3, -0.4, 2.0], [24.5, 0.1, 1.8, -0.9, 2.0]], c, 16)
	_wedge(st, Vector2(3.4, 2.6), Vector2(2.7, 0.8), 1.3, Vector3(0, 1.5, -19.2), GLASS, 0.7)
	for s: float in [-1.0, 1.0]:
		PlaneMeshBuilder._wing(st, Vector3(s * 2.0, 1.9, -7), Vector3(s * 23, 2.6, -1.5), Vector3(s * 23, 2.6, 1.6), Vector3(s * 2.0, 1.9, 1.5), 1.2, 0.4, c, c, 1.0)
		PlaneMeshBuilder._wing(st, Vector3(s * 0.8, 1.6, 17), Vector3(s * 9, 2.0, 21), Vector3(s * 9, 2.0, 23.6), Vector3(s * 0.8, 1.6, 22.5), 0.5, 0.2, c, c, 1.0)
		PlaneMeshBuilder._wing(st, Vector3(s * 9, 0.4, 20.6), Vector3(s * 9, 6.0, 22), Vector3(s * 9, 6.0, 24), Vector3(s * 9, 0.4, 24), 0.4, 0.2, c, c, 1.0)
		for x: float in [7.5, 14.5]:
			PlaneMeshBuilder._loft(st, s * x, 0.2, [[-11.5, 0.8, 0.8, 0.8, 2.0], [-10.0, 1.15, 1.15, 1.15, 2.0], [-5.5, 1.0, 1.0, 1.0, 2.0], [-3.0, 0.55, 0.55, 0.55, 2.0], [-3.05, 0.05, 0.05, 0.05, 2.0]], c.darkened(0.12), 10)
			PlaneMeshBuilder._loft(st, s * x, 0.2, [[-11.55, 0.72, 0.72, 0.72, 2.0], [-11.5, 0.05, 0.05, 0.05, 2.0]], DARK, 10)
		_rod(st, Vector3(s * 1.3, 2.2, 5), Vector3(s * 0.7, 8.6, 7), 0.45, c.darkened(0.1), 6)
	_box(st, Vector3(5.3, 0.35, 30), Vector3(0, 0.3, -3), Color(0.25, 0.32, 0.4))      # 機身細飾線


static func _dish(st: SurfaceTool) -> void:
	_lathe(st, Vector3.ZERO, [[-0.9, 0.5], [-0.8, 5.0], [0.0, 8.0], [0.8, 5.0], [0.9, 0.5]], Color(0.3, 0.33, 0.36), 28)
	_box(st, Vector3(15.4, 0.5, 1.6), Vector3.ZERO, Color(0.72, 0.73, 0.72))


## 降落傘：傘衣、傘繩、飛行員合成一份
static func _chute(st: SurfaceTool) -> void:
	var cloth := Color(0.78, 0.74, 0.64)
	_lathe(st, Vector3.ZERO, [[0.0, 7.9], [2.2, 7.5], [4.4, 6.2], [6.2, 3.9], [7.0, 1.0], [7.1, 0.1]], cloth, 16)
	for i in 8:
		var a := TAU * i / 8.0
		_rod(st, Vector3(cos(a) * 7.8, 0, sin(a) * 7.8), Vector3(0, -13, 0), 0.05, DARK, 3)
	_lathe(st, Vector3(0, -15.4, 0), [[0.0, 0.2], [0.3, 0.55], [1.6, 0.6], [2.0, 0.3], [2.2, 0.4], [2.6, 0.35], [2.8, 0.05]], Color(0.26, 0.3, 0.2), 8)


## 空中戰艦「蒼穹號」，長約 260 公尺：寬扁的升力艦身，左右浮筒各有兩具升力風扇，艦底主砲塔，側舷防空砲
const FANS := [Vector3(-56, 9.5, -38), Vector3(56, 9.5, -38), Vector3(-56, 9.5, 44), Vector3(56, 9.5, 44)]


static func _airship(st: SurfaceTool) -> void:
	var c := Color(0.45, 0.5, 0.55)
	var low := c.darkened(0.3)
	# 主艦身
	PlaneMeshBuilder._loft(st, 0.0, 0.0, [[-132.0, 1.0, 1.0, 1.0, 2.0], [-124.0, 8.0, 3.5, 5.0, 2.4], [-100.0, 17.0, 7.5, 9.5, 2.8], [-60.0, 25.0, 11.5, 13.0, 3.2], [10.0, 29.0, 13.0, 14.0, 3.4],
		[80.0, 27.0, 12.0, 12.0, 3.2], [116.0, 20.0, 9.0, 7.5, 2.8], [126.0, 16.0, 7.0, 5.5, 2.6]], c, 24)
	_box(st, Vector3(29, 8, 1.5), Vector3(0, 0.6, 126), DARK)
	for x: float in [-9.5, 0.0, 9.5]:      # 艦尾推進器
		PlaneMeshBuilder._loft(st, x, 0.6, [[124.0, 4.3, 4.3, 4.3, 2.0], [133.0, 3.5, 3.5, 3.5, 2.0], [132.8, 3.0, 3.0, 3.0, 2.0], [126.0, 0.1, 0.1, 0.1, 2.0]], low, 14)
	for s: float in [-1.0, 1.0]:
		# 浮筒與連接翼
		PlaneMeshBuilder._loft(st, s * 56.0, 2.0, [[-84.0, 0.5, 0.5, 0.5, 2.0], [-78.0, 6.0, 3.6, 4.5, 2.4], [-60.0, 14.5, 6.6, 7.5, 3.0], [66.0, 14.5, 6.6, 7.5, 3.0], [88.0, 8.0, 4.2, 5.0, 2.6], [94.0, 5.5, 3.2, 3.6, 2.4]], c.lightened(0.05), 18)
		PlaneMeshBuilder._loft(st, s * 56.0, 2.0, [[94.0, 5.2, 3.0, 3.4, 2.4], [94.1, 0.1, 0.1, 0.1, 2.0]], DARK, 18)
		for z: float in [-38.0, 44.0]:
			PlaneMeshBuilder._wing(st, Vector3(s * 22, 3.0, z - 17), Vector3(s * 46, 3.0, z - 11), Vector3(s * 46, 3.0, z + 11), Vector3(s * 22, 3.0, z + 17), 6.0, 5.0, c.darkened(0.08), c, 1.0)
			_lathe(st, Vector3(s * 56, 7.0, z), [[0.0, 12.6], [2.6, 12.0], [2.6, 10.8], [0.6, 10.6]], low, 24)      # 風扇環
		PlaneMeshBuilder._wing(st, Vector3(s * 58, 6, 58), Vector3(s * 66, 36, 84), Vector3(s * 66, 36, 95), Vector3(s * 58, 5, 91), 2.6, 0.9, c, Color(0.2, 0.42, 0.62), 0.82)
		# 側舷防空砲座
		for i in 5:
			var at := Vector3(s * 27.0, 7.5, -52.0 + i * 30.0)
			_lathe(st, at, [[-3.0, 4.2], [0.8, 4.2], [1.2, 3.0], [3.0, 2.4]], low, 10)
			for k: float in [-0.7, 0.7]:
				_rod(st, at + Vector3(0, 2.2, k), at + Vector3(s * 8.5, 6.0, k - 2.0), 0.35, DARK, 6)
		_box(st, Vector3(0.4, 1.5, 78), Vector3(s * 28.6, -1.0, 24), GLASS)      # 舷窗列
		_box(st, Vector3(1.0, 1.1, 110), Vector3(s * 14.0, 12.4, 6), Color(0.62, 0.64, 0.62))      # 甲板邊線
	# 艦橋
	_wedge(st, Vector2(22, 48), Vector2(17, 38), 9, Vector3(0, 11, 50), c.darkened(0.05), 1.0)
	_wedge(st, Vector2(15, 24), Vector2(11, 17), 8, Vector3(0, 20, 44), c.lightened(0.06), 1.0)
	_box(st, Vector3(12.8, 1.8, 0.8), Vector3(0, 25.6, 33.2), GLASS, -14.0)
	for s: float in [-1.0, 1.0]:
		_box(st, Vector3(0.6, 1.8, 14), Vector3(s * 6.4, 25.2, 43), GLASS)
	_rod(st, Vector3(0, 28, 48), Vector3(0, 46, 50), 0.7, NAVY, 6)
	_box(st, Vector3(13, 4.5, 1.0), Vector3(0, 35, 47), NAVY.lightened(0.12), 6.0)
	_lathe(st, Vector3(0, 20, 64), [[0.0, 3.0], [2.5, 4.2], [6.0, 2.8], [7.4, 0.2]], WHITE, 12)
	# 前甲板飛彈垂直發射井
	for i in 12:
		_box(st, Vector3(3.4, 0.5, 3.4), Vector3((i % 4 - 1.5) * 5.2, 12.6, -34 + (i / 4) * 5.4), DARK)
	_box(st, Vector3(24, 0.5, 20), Vector3(0, 12.35, -28.6), low)
	# 艦底主砲塔，砲管朝前
	_lathe(st, Vector3(0, -22, -34), [[0.0, 7.0], [2.5, 11.0], [8.5, 12.5], [10.5, 11.5]], low, 18)
	for x: float in [-3.4, 3.4]:
		_rod(st, Vector3(x, -18, -42), Vector3(x, -20.5, -98), 1.5, DARK, 10)
		_rod(st, Vector3(x, -18, -42), Vector3(x, -18.8, -60), 2.3, low.darkened(0.2), 10)
	# 腹部鰭
	PlaneMeshBuilder._wing(st, Vector3(0, -10, 74), Vector3(0, -25, 96), Vector3(0, -25, 108), Vector3(0, -8, 112), 2.4, 0.9, c.darkened(0.1), c, 1.0)


static func _fan(st: SurfaceTool) -> void:
	_lathe(st, Vector3.ZERO, [[-1.0, 1.8], [0.6, 1.5], [1.4, 0.3]], DARK, 10)
	st.set_smooth_group(-1)
	for i in 7:
		var d := Vector3(cos(TAU * i / 7.0), 0, sin(TAU * i / 7.0))
		var w := Vector3(-d.z, 0.35, d.x) * 1.5
		PlaneMeshBuilder._quad(st, d * 1.4 - w * 0.5, d * 10.4 - w, d * 10.4 + w, d * 1.4 + w * 0.5, NAVY.darkened(0.45))


## 空降運輸直升機：前後雙旋翼、方正貨艙、尾門
static func _transport(st: SurfaceTool) -> void:
	var c := Color(0.36, 0.42, 0.45)
	PlaneMeshBuilder._loft(st, 0.0, 0.0, [[-15.0, 0.6, 0.4, 0.9, 2.2], [-14.0, 1.7, 1.2, 2.0, 2.6], [-11.0, 2.4, 2.5, 2.5, 3.6], [7.5, 2.4, 2.6, 2.5, 4.2], [11.5, 2.2, 2.7, 0.6, 3.2], [14.5, 1.2, 2.6, -0.9, 2.6]], c, 16)
	_box(st, Vector3(3.2, 1.5, 0.5), Vector3(0, 1.0, -13.7), GLASS, 32.0)
	_wedge(st, Vector2(3.0, 5.5), Vector2(1.9, 3.0), 2.8, Vector3(0, 2.2, -9.6), c.darkened(0.1))
	_wedge(st, Vector2(2.6, 7.5), Vector2(1.7, 3.6), 5.4, Vector3(0, 2.2, 9.8), c.darkened(0.1), 0.6)
	_box(st, Vector3(3.9, 0.35, 6.0), Vector3(0, -1.5, 11.0), c.darkened(0.3), -26.0)      # 尾門
	for s: float in [-1.0, 1.0]:
		PlaneMeshBuilder._loft(st, s * 2.8, -1.7, [[-7.0, 0.1, 0.1, 0.1, 2.0], [-6.0, 0.9, 0.8, 0.8, 2.4], [7.0, 0.9, 0.8, 0.8, 2.4], [8.0, 0.1, 0.1, 0.1, 2.0]], c.darkened(0.12), 10)
		PlaneMeshBuilder._loft(st, s * 2.2, 3.9, [[5.8, 0.75, 0.75, 0.75, 2.0], [10.2, 0.6, 0.6, 0.6, 2.0], [10.25, 0.1, 0.1, 0.1, 2.0]], DARK.lightened(0.1), 10)
		for z: float in [-6.5, 6.0]:
			_wheel(st, Vector3(s * 2.9, -3.1, z), 0.9, 0.8)
		for i in 5:
			_box(st, Vector3(0.12, 0.8, 0.8), Vector3(s * 2.42, 0.6, -7.4 + i * 3.2), GLASS)
		_box(st, Vector3(0.14, 1.3, 3.0), Vector3(s * 2.45, 0.2, 9.0), Color(0.2, 0.5, 0.78))      # 我方識別塊


## 下機後散開警戒的士兵
static func _troops(st: SurfaceTool) -> void:
	var c := Color(0.27, 0.32, 0.24)
	for i in 12:
		var a := TAU * i / 12.0 + 0.2
		var at := Vector3(cos(a) * (15.0 + (i % 3) * 4.0), 0, sin(a) * (19.0 + (i % 2) * 5.0))
		_wedge(st, Vector2(1.0, 0.8), Vector2(1.3, 0.8), 2.4, at, c)
		_lathe(st, at + Vector3.UP * 2.4, [[0.0, 0.35], [0.4, 0.5], [0.9, 0.3]], c.darkened(0.2), 6)
		_rod(st, at + Vector3(0, 1.7, 0), at + Vector3(cos(a) * 1.8, 1.9, sin(a) * 1.8), 0.13, DARK, 4)


## 敵方空中戰艦：菱形截面的刀狀艦身、分叉艦艏、大三角翼、橘紅升力口。和圓潤的蒼穹號完全相反
static func _dreadnought(st: SurfaceTool) -> void:
	var c := Color(0.235, 0.22, 0.225)
	var red := Color(0.46, 0.1, 0.075)
	var glow := Color(1.0, 0.4, 0.1, 0.5)
	PlaneMeshBuilder._loft(st, 0.0, 0.0, [[-104.0, 5.0, 3.0, 5.0, 1.2], [-70.0, 17.0, 10.0, 15.0, 1.15], [-10.0, 25.0, 15.0, 23.0, 1.15], [60.0, 23.0, 14.0, 19.0, 1.15], [108.0, 13.0, 8.0, 9.0, 1.2], [122.0, 9.0, 6.0, 6.0, 1.3]], c, 24)
	_box(st, Vector3(13, 6, 0.8), Vector3(0, 0, 122.2), glow)
	for s: float in [-1.0, 1.0]:
		PlaneMeshBuilder._loft(st, s * 13.0, -1.0, [[-150.0, 0.2, 0.2, 0.2, 1.2], [-128.0, 3.0, 3.5, 5.0, 1.15], [-96.0, 6.0, 6.0, 9.0, 1.15], [-62.0, 6.0, 5.0, 7.0, 1.2]], c.lightened(0.05), 14)      # 分叉艦艏
		PlaneMeshBuilder._wing(st, Vector3(s * 16, 0, -34), Vector3(s * 88, -13, 66), Vector3(s * 88, -13, 82), Vector3(s * 16, 0, 78), 13.0, 3.0, c, red, 0.93)
		PlaneMeshBuilder._wing(st, Vector3(s * 14, 5, 62), Vector3(s * 31, 40, 102), Vector3(s * 31, 40, 112), Vector3(s * 14, 5, 106), 3.4, 1.0, c, red, 0.8)
		for i in 3:      # 翼下升力口
			var x := 30.0 + i * 17.0
			var y := -10.2 - i * 2.3
			_wedge(st, Vector2(12, 20), Vector2(14, 26), 5, Vector3(s * x, y - 1.0, 40 + i * 9.0), c.darkened(0.3))
			_box(st, Vector3(8.5, 0.5, 15), Vector3(s * x, y - 1.2, 40 + i * 9.0), glow)
			_lathe(st, Vector3(s * x, y + 12.6 - i * 0.6, 34 + i * 10.0), [[-5.0, 4.4], [1.0, 4.2], [3.0, 2.6]], c.darkened(0.3), 10)      # 翼面砲塔
			_rod(st, Vector3(s * x, y + 14.0 - i * 0.6, 32 + i * 10.0), Vector3(s * x, y + 18.0 - i * 0.6, 19 + i * 10.0), 0.6, DARK, 6)
		_box(st, Vector3(0.7, 2.0, 92), Vector3(s * 23.6, 0.2, 12), red)      # 腰線
	# 層疊尖塔
	_wedge(st, Vector2(17, 46), Vector2(11, 32), 12, Vector3(0, 11, 38), c.lightened(0.05), 3.0)
	_wedge(st, Vector2(10, 22), Vector2(6, 13), 14, Vector3(0, 23, 42), c, 3.0)
	_wedge(st, Vector2(5, 9), Vector2(1.2, 2.0), 20, Vector3(0, 37, 47), c.darkened(0.1), 3.0)
	_box(st, Vector3(7.4, 1.3, 0.8), Vector3(0, 33.4, 34.2), glow, -18.0)
	# 艦底龍骨長砲
	_wedge(st, Vector2(7, 62), Vector2(12, 84), 9, Vector3(0, -30, -6), c.darkened(0.2))
	for x: float in [-1.7, 1.7]:
		_box(st, Vector3(1.4, 3.2, 86), Vector3(x, -27, -74), DARK)
	_box(st, Vector3(1.6, 1.6, 78), Vector3(0, -27, -70), glow)


## 逃難的小客車，車頂綁著行李；底色為白，由 MultiMesh 的個別顏色上色
static func _civ_car(st: SurfaceTool) -> void:
	_wedge(st, Vector2(4.4, 10.0), Vector2(4.2, 9.6), 1.9, Vector3(0, 0.9, 0), WHITE)
	_wedge(st, Vector2(4.0, 5.8), Vector2(3.3, 3.8), 1.7, Vector3(0, 2.8, 0.5), GLASS)
	_box(st, Vector3(3.3, 0.2, 3.9), Vector3(0, 4.55, 0.5), WHITE)
	for b: Array in [[Vector3(1.7, 0.9, 1.6), Vector3(-0.6, 5.1, 0.0), RUST], [Vector3(1.3, 1.2, 1.3), Vector3(0.8, 5.2, 1.2), Color(0.3, 0.34, 0.24)], [Vector3(2.4, 0.5, 1.0), Vector3(0, 5.0, 2.1), Color(0.55, 0.5, 0.4)]]:
		_box(st, b[0], b[1], b[2])
	for s: float in [-1.0, 1.0]:
		for z: float in [-3.1, 3.1]:
			_wheel(st, Vector3(s * 2.0, 0.95, z), 0.95, 0.7)


## 廂型車與小巴
static func _civ_van(st: SurfaceTool) -> void:
	_wedge(st, Vector2(5.0, 14.0), Vector2(4.6, 13.2), 5.2, Vector3(0, 1.0, 0), WHITE)
	_box(st, Vector3(5.1, 1.5, 9.4), Vector3(0, 4.6, 1.0), GLASS)
	_box(st, Vector3(4.2, 1.6, 0.3), Vector3(0, 4.5, -6.85), GLASS)
	_box(st, Vector3(3.8, 1.1, 6.0), Vector3(0, 6.7, 1.4), Color(0.5, 0.42, 0.3))
	for s: float in [-1.0, 1.0]:
		for z: float in [-4.4, 4.4]:
			_wheel(st, Vector3(s * 2.2, 1.1, z), 1.1, 0.9)


## 撤退用的運輸機：上單翼、粗胖機身、上翹的尾門，四具渦槳
static func _lifter(st: SurfaceTool) -> void:
	var c := Color(0.47, 0.52, 0.55)
	PlaneMeshBuilder._loft(st, 0.0, 0.0, [[-19.0, 0.2, 0.2, 0.3, 2.0], [-17.8, 1.6, 1.3, 1.6, 2.2], [-14.5, 2.9, 2.9, 2.8, 2.4], [6.0, 2.9, 2.9, 2.9, 2.6], [13.0, 2.0, 2.8, 0.4, 2.4], [20.0, 0.6, 2.4, -1.2, 2.0], [21.0, 0.1, 2.0, -1.6, 2.0]], c, 16)
	_wedge(st, Vector2(3.6, 2.6), Vector2(3.0, 1.0), 1.3, Vector3(0, 1.8, -15.6), GLASS, 0.7)
	for s: float in [-1.0, 1.0]:
		PlaneMeshBuilder._wing(st, Vector3(0, 3.0, -4.6), Vector3(s * 21, 3.1, -2.4), Vector3(s * 21, 3.1, 0.0), Vector3(0, 3.0, 1.4), 1.2, 0.4, c, c, 1.0)
		PlaneMeshBuilder._wing(st, Vector3(0, 2.2, 15), Vector3(s * 8.5, 2.6, 17.6), Vector3(s * 8.5, 2.6, 19.8), Vector3(0, 2.2, 20), 0.5, 0.2, c, c, 1.0)
		for x: float in [6.2, 12.2]:
			PlaneMeshBuilder._loft(st, s * x, 2.6, [[-9.0, 0.2, 0.2, 0.2, 2.0], [-8.2, 0.75, 0.8, 0.8, 2.0], [-3.0, 0.7, 0.8, 0.8, 2.0], [-0.5, 0.2, 0.3, 0.3, 2.0]], c.darkened(0.15), 10)
			st.set_smooth_group(-1)
			for k in 6:      # 槳葉
				var d := Vector3(cos(TAU * k / 6.0), sin(TAU * k / 6.0), 0)
				var w := Vector3(-d.y, d.x, 0) * 0.22
				PlaneMeshBuilder._quad(st, Vector3(s * x, 2.6, -8.7) + d * 0.3 - w, Vector3(s * x, 2.6, -8.7) + d * 2.7 - w, Vector3(s * x, 2.6, -8.7) + d * 2.7 + w, Vector3(s * x, 2.6, -8.7) + d * 0.3 + w, DARK)
		_box(st, Vector3(0.9, 1.5, 6.0), Vector3(s * 3.0, -2.3, 0), c.darkened(0.12))
	PlaneMeshBuilder._wing(st, Vector3(0, 2.2, 12), Vector3(0, 10.2, 17.4), Vector3(0, 10.2, 20.6), Vector3(0, 1.6, 20.4), 0.7, 0.3, c, Color(0.2, 0.46, 0.7), 0.82)
