class_name Ribbon
extends MeshInstance3D
## 面向鏡頭的拖尾（凝結尾、飛彈煙）。只有長出新的一段時才重建網格，其餘交給 ribbon.gdshader。

var max_points := 26
var spacing := 26.0
var width := 1.2
var grow := 0.0          ## 尾端額外變寬
var color := Color.WHITE
var fade_time := 2.0
var emitting := true
var _pts: PackedVector3Array = []
var _born: PackedFloat32Array = []
var _clock := 0.0
var _live := false       ## 網格目前是否含有跟著機身走的端點
var _tint := Color(0, 0, 0, -1)
var _mesh := ArrayMesh.new()

static var _mat: ShaderMaterial


func _init() -> void:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/ribbon.gdshader")
	mesh = _mesh
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -20000.0, Vector3.ONE * 40000.0)


## 重用前清空
func reset() -> void:
	_pts.clear()
	_born.clear()
	_mesh.clear_surfaces()
	_live = false
	_clock = 0.0
	_tint = Color(0, 0, 0, -1)      # 寬度和顏色也要重新送給著色器
	max_points = 26
	spacing = 26.0
	emitting = true
	show()


## 回傳 false 代表已完全消散
func advance(head: Vector3, dt: float, _cam: Vector3) -> bool:
	_clock += dt
	var dirty := _live != emitting
	if emitting:
		var far := INF if _pts.is_empty() else _pts[-1].distance_to(head)
		if far > spacing or far > 4.0 and _clock - _born[-1] > 0.12:      # 飛得慢的碎片改看時間
			_pts.append(head)
			_born.append(_clock)
			dirty = true
	elif _pts.is_empty() or _clock - _born[-1] > fade_time:
		return false
	if dirty:
		var old := maxi(0, _pts.size() - max_points)
		while old < _born.size() - 1 and _clock - _born[old + 1] > fade_time:
			old += 1
		if old > 0:
			_pts = _pts.slice(old)
			_born = _born.slice(old)
		_rebuild()
	if emitting:
		set_instance_shader_parameter("head", head)
	set_instance_shader_parameter("now", _clock)
	if color != _tint:
		_tint = color
		set_instance_shader_parameter("tint", color)
		set_instance_shader_parameter("shape", Vector3(width, grow, fade_time))
	return true


func _rebuild() -> void:
	_live = emitting
	_mesh.clear_surfaces()
	var n := _pts.size()
	var total := n + int(emitting)
	if total < 2 or n == 0:
		return
	var pos := PackedVector3Array()
	var dir := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	pos.resize(total * 2)
	dir.resize(total * 2)
	uv.resize(total * 2)
	uv2.resize(total * 2)
	for i in total:
		var tip := i == n
		var p := _pts[n - 1] if tip else _pts[i]
		var d := Vector3.UP if tip else _pts[mini(i + 1, n - 1)] - _pts[maxi(i - 1, 0)]
		if d == Vector3.ZERO:
			d = Vector3.UP
		var at := 0.0 if tip else _born[i]
		var mark := Vector2(1.0 if tip else 0.0, 1.0 if i == 0 else 0.0)
		for s in 2:
			var v := i * 2 + s
			pos[v] = p
			dir[v] = d
			uv[v] = Vector2(s, at)
			uv2[v] = mark
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = pos
	data[Mesh.ARRAY_NORMAL] = dir
	data[Mesh.ARRAY_TEX_UV] = uv
	data[Mesh.ARRAY_TEX_UV2] = uv2
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, data)
