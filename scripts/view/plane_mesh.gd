class_name PlaneMeshBuilder
extends RefCounted
## 用程式產生原創低多邊形戰機，機頭朝 -Z，長度約 16。

static func build(enemy: bool, accent: Color) -> ArrayMesh:
	var body := Color(0.33, 0.27, 0.27) if enemy else Color(0.55, 0.63, 0.71)
	var dark := body.darkened(0.35)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	# 機身剖面： z, 半寬, 上, 下
	var secs := [[-8.6, 0.05, 0.0, -0.05], [-6.6, 0.5, 0.42, -0.4], [-4.0, 0.85, 0.75, -0.6],
		[-1.0, 1.35, 0.8, -0.75], [3.0, 1.55, 0.7, -0.7], [7.0, 1.1, 0.5, -0.5]]
	for i in secs.size() - 1:
		var a := _ring(secs[i])
		var b := _ring(secs[i + 1])
		for k in a.size():
			var n := (k + 1) % a.size()
			_quad(st, a[k], b[k], b[n], a[n], accent if i == 0 else body)
	var tail := _ring(secs[-1])
	for k in range(1, tail.size() - 1):
		_tri(st, tail[0], tail[k + 1], tail[k], Color(0.08, 0.08, 0.09))
	for s: float in [-1.0, 1.0]:
		# 主翼：敵機前掠三角翼，我方後掠翼，剪影好分辨
		if enemy:
			_plate(st, Vector3(s * 1.1, 0, -2.4), Vector3(s * 5.8, 0, 4.6), Vector3(s * 5.8, 0, 5.6), Vector3(s * 1.2, 0, 5.4), body, 0.16)
			_plate(st, Vector3(s * 0.7, 0.25, -5.0), Vector3(s * 2.5, 0.25, -3.6), Vector3(s * 2.5, 0.25, -3.1), Vector3(s * 0.8, 0.25, -3.4), dark, 0.1)
		else:
			_plate(st, Vector3(s * 1.1, 0, -2.6), Vector3(s * 6.2, -0.1, 2.0), Vector3(s * 6.2, -0.1, 3.4), Vector3(s * 1.3, 0, 3.2), body, 0.18)
			_plate(st, Vector3(s * 5.5, -0.09, 1.37), Vector3(s * 6.25, -0.1, 2.05), Vector3(s * 6.25, -0.1, 3.42), Vector3(s * 5.5, -0.09, 3.32), accent, 0.24)
			_plate(st, Vector3(s * 1.0, 0, 4.4), Vector3(s * 3.4, 0, 6.8), Vector3(s * 3.4, 0, 7.8), Vector3(s * 0.9, 0, 7.2), dark, 0.12)
		# 雙垂尾
		_plate(st, Vector3(s * 0.95, 0.5, 2.9), Vector3(s * 1.7, 3.0, 6.0), Vector3(s * 1.7, 3.0, 7.2), Vector3(s * 0.95, 0.4, 6.6), accent, 0.12)
		# 進氣道
		_quad(st, Vector3(s * 1.0, 0.3, -2.6), Vector3(s * 1.75, 0.2, -1.6), Vector3(s * 1.75, -0.7, -1.6), Vector3(s * 0.9, -0.7, -2.3), dark)
	return _finish(st)


static func _finish(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.metallic = 0.25
	mat.roughness = 0.45
	mesh.surface_set_material(0, mat)
	return mesh


## 外觀用的座艙罩；第一人稱時要隱藏
static func build_canopy() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var top := Vector3(0, 1.45, -3.6)
	var rim: Array[Vector3] = [Vector3(0, 0.5, -5.9), Vector3(0.55, 0.65, -4.2), Vector3(0.5, 0.75, -2.4),
		Vector3(0, 0.85, -1.0), Vector3(-0.5, 0.75, -2.4), Vector3(-0.55, 0.65, -4.2)]
	for k in rim.size():
		_tri(st, top, rim[k], rim[(k + 1) % rim.size()], Color(0.06, 0.12, 0.2))
	return _finish(st)


## 飛行員眼睛的位置（機體座標）
const EYE := Vector3(0, 1.2, -3.3)


## 第一人稱才顯示的座艙內裝：儀表板、罩框、側板、座椅
static func build_cockpit() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var panel := Color(0.09, 0.1, 0.11)
	var frame := Color(0.17, 0.19, 0.21)
	_box(st, Vector3(0, 0.72, -4.35), Vector3(0.92, 0.36, 0.3), panel)
	_box(st, Vector3(0, 0.92, -4.42), Vector3(0.7, 0.05, 0.42), Color(0.05, 0.05, 0.055))
	for x: float in [-0.24, 0.0, 0.24]:       # 多功能顯示器
		_box(st, Vector3(x, 0.74, -4.195), Vector3(0.19, 0.19, 0.02), Color(0.05, 0.3, 0.2))
	for s: float in [-1.0, 1.0]:
		_box(st, Vector3(s * 0.5, 0.76, -3.2), Vector3(0.1, 0.12, 2.3), frame)
		_box(st, Vector3(s * 0.1, 1.05, -4.5), Vector3(0.012, 0.24, 0.012), frame)   # 抬頭顯示器支架
	_box(st, Vector3(0, 1.0, -2.72), Vector3(0.34, 0.5, 0.12), Color(0.14, 0.13, 0.12))
	# 罩框：前後兩道拱
	for arch: Array in [[-4.25, 0.56, 0.035], [-2.35, 0.54, 0.05]]:
		var prev := Vector3.ZERO
		for k in 13:
			var a := PI * k / 12.0
			var p := Vector3(cos(a) * float(arch[1]), 0.78 + sin(a) * 0.72, float(arch[0]))
			if k > 0:
				var thick: float = arch[2]
				var out := Vector3(cos(a), sin(a), 0) * thick
				var b := PI * (k - 1) / 12.0
				var prev_out := Vector3(cos(b), sin(b), 0) * thick
				var z := Vector3(0, 0, thick)
				_quad(st, prev - z, p - z, p + z, prev + z, frame)
				_quad(st, prev + prev_out, p + out, p + z, prev + z, frame)
				_quad(st, prev + prev_out, p + out, p - z, prev - z, frame)
			prev = p
	return _finish(st)


static func _box(st: SurfaceTool, c: Vector3, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	for ax in 3:
		var n := Vector3.ZERO
		n[ax] = h[ax]
		var u := Vector3.ZERO
		u[(ax + 1) % 3] = h[(ax + 1) % 3]
		var v := Vector3.ZERO
		v[(ax + 2) % 3] = h[(ax + 2) % 3]
		for s: float in [-1.0, 1.0]:
			_quad(st, c + n * s - u - v, c + n * s + u - v, c + n * s + u + v, c + n * s - u + v, col)


static func _ring(s: Array) -> Array[Vector3]:
	var z: float = s[0]
	var w: float = s[1]
	var u: float = s[2]
	var d: float = s[3]
	return [Vector3(0, u, z), Vector3(w * 0.75, u * 0.6, z), Vector3(w, 0, z), Vector3(w * 0.7, d, z),
		Vector3(-w * 0.7, d, z), Vector3(-w, 0, z), Vector3(-w * 0.75, u * 0.6, z)]


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	for v: Vector3 in [a, b, c]:
		st.set_color(col)
		st.add_vertex(v)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri(st, a, b, c, col)
	_tri(st, a, c, d, col)


## 有厚度的翼面，沿翼面法線方向擠出
static func _plate(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, thick: float) -> void:
	var n := (b - a).cross(d - a).normalized() * thick * 0.5
	if n.y < 0.0 or (absf(n.y) < 0.01 and n.x < 0.0):
		n = -n
	_quad(st, a + n, b + n, c + n, d + n, col)
	_quad(st, a - n, d - n, c - n, b - n, col)
	var p: Array[Vector3] = [a, b, c, d]
	for i in 4:
		var q := p[(i + 1) % 4]
		_quad(st, p[i] + n, p[i] - n, q - n, q + n, col)
