class_name UnitMesh
extends RefCounted
## 地面、海上與低空單位的模型。每種只合成一份網格並重複使用，一個單位一次繪製（會動的旋翼另算）。

const KINDS := ["CRANE", "DEPOT", "BUNKER", "RADAR", "POWER", "RAILGUN", "SILO", "TANK", "SPAA", "TRUCK",
	"CARRIER", "DESTROYER", "CARGO", "LANDER", "HELI", "DRONE"]
const OLIVE := Color(0.24, 0.27, 0.17)
const STEEL := Color(0.4, 0.44, 0.47)
const DARK := Color(0.13, 0.14, 0.15)
const CONCRETE := Color(0.47, 0.46, 0.42)
const RUST := Color(0.45, 0.22, 0.15)
const ALLY := Color(0.2, 0.3, 0.4)

static var _cache := {}
static var _mat: StandardMaterial3D


## 每塊： [尺寸, 中心位置, 顏色, 繞 x 軸傾斜角度（可省略）]；-z 是前方
static func _parts(kind: String, ally: bool) -> Array:
	var body := ALLY if ally else OLIVE
	match kind:
		"TANK": return [[Vector3(9, 3, 16), Vector3(0, 2, 0), body.darkened(0.3)], [Vector3(10, 2.5, 17), Vector3(0, 4, 0), body],
			[Vector3(6.5, 3, 8), Vector3(0, 6.6, 1), body.lightened(0.08)], [Vector3(1, 1, 12), Vector3(0, 7, -8), DARK]]
		"SPAA": return [[Vector3(9, 5, 16), Vector3(0, 3, 0), body], [Vector3(7, 4, 7), Vector3(0, 7.5, 1), body.lightened(0.1)],
			[Vector3(0.8, 0.8, 11), Vector3(-3, 9.5, -5), DARK, 30], [Vector3(0.8, 0.8, 11), Vector3(3, 9.5, -5), DARK, 30]]
		"TRUCK": return [[Vector3(7, 2, 18), Vector3(0, 2, 0), DARK], [Vector3(7, 6, 5), Vector3(0, 6, -6.5), body], [Vector3(7.5, 7, 12), Vector3(0, 6.5, 3), body.lightened(0.15)]]
		"BUNKER": return [[Vector3(34, 9, 26), Vector3(0, 4, 0), CONCRETE], [Vector3(26, 5, 20), Vector3(0, 10.5, 0), CONCRETE.darkened(0.15)], [Vector3(20, 1.6, 1), Vector3(0, 10.5, 10.2), DARK]]
		"CRANE": return [[Vector3(4, 60, 4), Vector3(-14, 30, -14), RUST], [Vector3(4, 60, 4), Vector3(14, 30, -14), RUST], [Vector3(4, 60, 4), Vector3(-14, 30, 14), RUST],
			[Vector3(4, 60, 4), Vector3(14, 30, 14), RUST], [Vector3(6, 6, 130), Vector3(0, 62, 25), RUST.lightened(0.15)], [Vector3(34, 5, 34), Vector3(0, 58, 0), RUST], [Vector3(10, 8, 12), Vector3(0, 55, 60), DARK]]
		"DEPOT": return [[Vector3(130, 24, 60), Vector3(0, 12, 0), STEEL], [Vector3(134, 3, 64), Vector3(0, 25, 0), RUST], [Vector3(24, 16, 2), Vector3(-35, 8, 30.5), DARK], [Vector3(24, 16, 2), Vector3(35, 8, 30.5), DARK]]
		"RADAR": return [[Vector3(26, 14, 26), Vector3(0, 7, 0), CONCRETE], [Vector3(4, 20, 4), Vector3(0, 22, 0), STEEL], [Vector3(40, 18, 2), Vector3(0, 36, 0), STEEL.lightened(0.2), -12]]
		"POWER": return [[Vector3(70, 20, 44), Vector3(0, 10, 0), CONCRETE], [Vector3(12, 52, 12), Vector3(-22, 26, -8), CONCRETE.lightened(0.15)], [Vector3(12, 52, 12), Vector3(2, 26, -8), CONCRETE.lightened(0.15)], [Vector3(20, 12, 40), Vector3(48, 6, 0), STEEL]]
		"RAILGUN": return [[Vector3(80, 10, 80), Vector3(0, 5, 0), CONCRETE], [Vector3(38, 20, 44), Vector3(0, 20, 6), STEEL.darkened(0.2)],
			[Vector3(5, 7, 130), Vector3(-6, 52, 40), DARK, -28], [Vector3(5, 7, 130), Vector3(6, 52, 40), DARK, -28], [Vector3(20, 14, 24), Vector3(0, 30, 0), STEEL]]
		"SILO": return [[Vector3(56, 4, 56), Vector3(0, 2, 0), CONCRETE], [Vector3(26, 5, 26), Vector3(0, 4, 0), DARK], [Vector3(10, 34, 10), Vector3(0, 14, 0), Color(0.75, 0.76, 0.74)], [Vector3(5, 8, 5), Vector3(0, 35, 0), RUST], [Vector3(28, 3, 28), Vector3(0, 12, -30), STEEL, 70]]
		"CARRIER": return [[Vector3(44, 26, 300), Vector3(0, 4, 0), STEEL.darkened(0.25)], [Vector3(74, 4, 310), Vector3(-4, 19, 0), DARK.lightened(0.1)], [Vector3(14, 34, 50), Vector3(27, 38, 20), STEEL],
			[Vector3(3, 26, 3), Vector3(27, 66, 20), STEEL], [Vector3(2, 0.4, 260), Vector3(-10, 21.3, 0), Color(0.8, 0.78, 0.6)]]
		"DESTROYER": return [[Vector3(20, 16, 150), Vector3(0, 3, 0), STEEL.darkened(0.1)], [Vector3(16, 18, 44), Vector3(0, 19, 2), STEEL], [Vector3(10, 12, 12), Vector3(0, 34, -8), STEEL.lightened(0.1)],
			[Vector3(2, 22, 2), Vector3(0, 48, 0), DARK], [Vector3(7, 6, 9), Vector3(0, 14, -46), STEEL.lightened(0.1)], [Vector3(1.4, 1.4, 16), Vector3(0, 15, -57), DARK]]
		"CARGO": return [[Vector3(30, 20, 180), Vector3(0, 4, 0), RUST.darkened(0.2)], [Vector3(28, 26, 22), Vector3(0, 26, 72), Color(0.72, 0.72, 0.68)], [Vector3(26, 14, 60), Vector3(0, 21, -40), OLIVE.lightened(0.2)], [Vector3(26, 11, 50), Vector3(0, 19, 25), RUST]]
		"LANDER": return [[Vector3(16, 6, 40), Vector3(0, 2, 0), STEEL.darkened(0.2)], [Vector3(2, 8, 36), Vector3(-8, 7, 0), STEEL], [Vector3(2, 8, 36), Vector3(8, 7, 0), STEEL], [Vector3(12, 10, 8), Vector3(0, 10, 15), STEEL.lightened(0.1)], [Vector3(16, 10, 1.5), Vector3(0, 8, -20), DARK, 20]]
		"HELI": return [[Vector3(5, 6, 17), Vector3(0, 0, -2), OLIVE.darkened(0.2)], [Vector3(3.6, 3, 6), Vector3(0, 0.6, -10), DARK], [Vector3(1.8, 2, 20), Vector3(0, 1, 15), OLIVE.darkened(0.2)], [Vector3(1, 7, 3.4), Vector3(0, 4, 24), OLIVE], [Vector3(15, 1, 3), Vector3(0, -1, -1), OLIVE.darkened(0.3)]]
		"DRONE": return [[Vector3(2.4, 2, 11), Vector3.ZERO, DARK], [Vector3(20, 0.7, 4), Vector3(0, 0.5, 1), STEEL], [Vector3(6, 3, 1), Vector3(0, 1.6, 6), DARK]]
	return []


static func _mesh(kind: String, ally := false) -> ArrayMesh:
	var id := kind + str(ally)
	if _cache.has(id):
		return _cache[id]
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.8
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Array in _parts(kind, ally):
		var box := BoxMesh.new()
		box.size = p[0]
		var data := box.get_mesh_arrays()
		var at := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(p[3] if p.size() > 3 else 0.0)), p[1])
		for i: int in data[Mesh.ARRAY_INDEX]:
			st.set_color(p[2])
			st.set_normal(at.basis * data[Mesh.ARRAY_NORMAL][i])
			st.add_vertex(at * data[Mesh.ARRAY_VERTEX][i])
	st.set_material(_mat)
	_cache[id] = st.commit()
	return _cache[id]


static func build(parent: Node3D, g: Ground) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh(g.kind, g.team == 0)
	if g.place == "air":
		mi.position.y = 6.0
		mi.scale = Vector3.ONE * 1.4
	parent.add_child(mi)
	if g.kind == "HELI":
		var rotor := MeshInstance3D.new()
		var blades := BoxMesh.new()
		blades.size = Vector3(34, 0.4, 1.6)
		blades.material = _mat
		rotor.mesh = blades
		rotor.position.y = 12.0
		rotor.name = "Rotor"
		parent.add_child(rotor)


static func animate(n: Node3D, g: Ground, clock: float) -> void:
	if g.kind == "HELI":
		n.get_node("Rotor").rotation.y = clock * 30.0
