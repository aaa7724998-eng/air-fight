class_name Ribbon
extends MeshInstance3D
## 面向鏡頭的拖尾（凝結尾、飛彈煙）。

var max_points := 36
var spacing := 14.0
var width := 1.2
var grow := 0.0          ## 尾端額外變寬
var color := Color.WHITE
var fade_time := 2.0
var emitting := true
var _pts: PackedVector3Array = []
var _age: PackedFloat32Array = []
var _im := ImmediateMesh.new()

static var _mat: StandardMaterial3D


func _init() -> void:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.vertex_color_use_as_albedo = true
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var soft := Gradient.new()      # 兩側柔邊，看起來是水氣而不是紙帶
		soft.offsets = [0.0, 0.25, 0.5, 0.75, 1.0]
		soft.colors = [Color(1, 1, 1, 0), Color(1, 1, 1, 0.5), Color.WHITE, Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)]
		var tex := GradientTexture1D.new()
		tex.gradient = soft
		tex.width = 64
		_mat.albedo_texture = tex
		_mat.texture_repeat = false
	mesh = _im
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 16384.0


## 重用前清空
func reset() -> void:
	_pts.clear()
	_age.clear()
	_im.clear_surfaces()
	max_points = 36
	spacing = 14.0
	emitting = true
	show()


## 回傳 false 代表已完全消散
func advance(head: Vector3, dt: float, cam: Vector3) -> bool:
	for i in _age.size():
		_age[i] += dt
	while not _age.is_empty() and (_age[0] > fade_time or _pts.size() > max_points):
		_age.remove_at(0)
		_pts.remove_at(0)
	if emitting and (_pts.is_empty() or _pts[-1].distance_to(head) > spacing):
		_pts.append(head)
		_age.append(0.0)
	_im.clear_surfaces()
	var n := _pts.size()
	if n < 2:
		return emitting or n > 0
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var total := n + (1 if emitting else 0)
	for i in total:
		var p := head if i == n else _pts[i]
		var q := head if i + 1 >= n and emitting else _pts[mini(i + 1, n - 1)]
		var o := _pts[maxi(i - 1, 0)]
		var side := (q - o).cross(cam - p).normalized()
		var k := 0.0 if i == n else clampf(_age[i] / fade_time, 0.0, 1.0)
		var w := (width + grow * k) * 0.75      # 柔邊會顯得細，補寬一點
		var c := color
		c.a *= (1.0 - k) * (0.0 if i == 0 else 1.0) * smoothstep(45.0, 190.0, cam.distance_to(p))   # 貼近鏡頭時淡出
		_im.surface_set_color(c)
		_im.surface_set_uv(Vector2(0, 0.5))
		_im.surface_add_vertex(p + side * w)
		_im.surface_set_color(c)
		_im.surface_set_uv(Vector2(1, 0.5))
		_im.surface_add_vertex(p - side * w)
	_im.surface_end()
	return true
