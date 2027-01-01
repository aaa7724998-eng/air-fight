class_name Arms
extends RefCounted
## 特殊武器的模型：燕子機腹的軌道砲、四種王牌飛彈、砲擊留下的彈坑。飛彈原點在中央，-z 是前方。

const HULL := Color(0.17, 0.2, 0.26)
const STEEL := Color(0.36, 0.4, 0.45)
const DARK := Color(0.08, 0.085, 0.095)
const ARC := Color(0.25, 0.68, 1.0, 0.5)      ## alpha 0.5 = 自發光，亮度由 glow 控制
const MUZZLE := Vector3(0, -0.86, -9.7)       ## 砲口（機體座標）

static var _cache := {}


static func _make(id: String, draw: Callable) -> ArrayMesh:
	if not _cache.has(id):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		draw.call(st)
		st.generate_normals()
		_cache[id] = st.commit()
		_cache[id].surface_set_material(0, UnitMesh.material())
	return _cache[id]


## 機腹固定座：整流罩、兩側電容與粗纜線
static func rail_mount() -> ArrayMesh:
	return _make("mount", func(st: SurfaceTool) -> void:
		PlaneMeshBuilder._loft(st, 0.0, -0.72, [[-4.4, 0.05, 0.1, 0.05, 4.0], [-3.6, 0.34, 0.22, 0.2, 5.0], [1.6, 0.4, 0.24, 0.26, 5.0], [3.2, 0.2, 0.16, 0.1, 4.0], [3.3, 0.02, 0.02, 0.02, 2.0]], HULL, 16)
		for s: float in [-1.0, 1.0]:
			for k in 4:
				var at := Vector3(s * 0.46, -0.76, -2.9 + k * 1.05)
				UnitMesh._rod(st, at, at + Vector3(0, 0, 0.72), 0.13, STEEL.darkened(0.3), 10)
				UnitMesh._rod(st, at + Vector3(0, 0, 0.28), at + Vector3(0, 0, 0.44), 0.14, ARC, 10))


## 一側的砲軌，充能時左右分開；前端伸出機鼻之外
static func rail_half(s: float) -> ArrayMesh:
	return _make("rail%d" % int(s), func(st: SurfaceTool) -> void:
		UnitMesh._box(st, Vector3(0.11, 0.3, 7.9), Vector3(s * 0.13, -0.86, -5.6), STEEL.darkened(0.42))
		UnitMesh._wedge(st, Vector2(0.11, 0.9), Vector2(0.05, 0.5), 0.1, Vector3(s * 0.13, -0.71, -9.1), STEEL.darkened(0.25), -0.1)
		UnitMesh._box(st, Vector3(0.03, 0.1, 7.7), Vector3(s * 0.065, -0.86, -5.6), ARC)
		UnitMesh._box(st, Vector3(0.02, 0.07, 7.5), Vector3(s * 0.19, -0.79, -5.6), ARC)      # 外側導光條，從機外看得到充能
		UnitMesh._box(st, Vector3(0.02, 0.05, 7.5), Vector3(s * 0.19, -0.95, -5.6), ARC)
		for k in 7:      # 束縛箍
			UnitMesh._box(st, Vector3(0.17, 0.37, 0.16), Vector3(s * 0.15, -0.86, -2.6 - k * 1.0), HULL.lightened(0.07))
			UnitMesh._box(st, Vector3(0.014, 0.22, 0.09), Vector3(s * 0.242, -0.86, -2.6 - k * 1.0), ARC))


static func missile(kind: int) -> ArrayMesh:
	var draw: Callable = {Missile.Kind.LANCE: _lance, Missile.Kind.MULTI: _multi, Missile.Kind.AGILE: _agile}.get(kind, _burst)
	return _make("missile%d" % kind, draw)


static func _tube(st: SurfaceTool, secs: Array, col: Color) -> void:
	PlaneMeshBuilder._loft(st, 0.0, 0.0, secs, col, 12)
	st.set_smooth_group(-1)


static func _fins(st: SurfaceTool, n: int, z: float, span: float, chord: float, sweep: float, r: float, col: Color, turn := 0.0) -> void:
	st.set_smooth_group(-1)
	for i in n:
		var d := Vector3(cos(TAU * (i + 0.5) / n + turn), sin(TAU * (i + 0.5) / n + turn), 0)
		PlaneMeshBuilder._quad(st, d * r + Vector3(0, 0, z), d * (r + span) + Vector3(0, 0, z + sweep), d * (r + span) + Vector3(0, 0, z + chord), d * r + Vector3(0, 0, z + chord), col)


## 長程：十三公尺的細長箭，尾段粗大的加力器，貫穿全身的長鰭
static func _lance(st: SurfaceTool) -> void:
	_tube(st, [[-7.0, 0.01, 0.01, 0.01, 2.0], [-5.6, 0.2, 0.2, 0.2, 2.0], [-4.6, 0.27, 0.27, 0.27, 2.0], [1.4, 0.27, 0.27, 0.27, 2.0]], UnitMesh.WHITE)
	_tube(st, [[1.4, 0.27, 0.27, 0.27, 2.0], [2.0, 0.46, 0.46, 0.46, 2.0], [6.0, 0.46, 0.46, 0.46, 2.0], [6.3, 0.34, 0.34, 0.34, 2.0], [6.31, 0.01, 0.01, 0.01, 2.0]], DARK.lightened(0.15))
	_tube(st, [[-3.2, 0.28, 0.28, 0.28, 2.0], [-2.9, 0.28, 0.28, 0.28, 2.0]], ARC)
	_fins(st, 4, -2.4, 0.34, 4.2, 2.2, 0.26, STEEL)
	_fins(st, 4, 4.4, 0.85, 1.7, 0.9, 0.45, STEEL.darkened(0.2))


## 多目標：粗短的筒，頭部一圈感測窗，六片小鰭
static func _multi(st: SurfaceTool) -> void:
	_tube(st, [[-2.7, 0.1, 0.1, 0.1, 2.0], [-2.5, 0.36, 0.36, 0.36, 2.0], [-1.9, 0.46, 0.46, 0.46, 2.0], [2.5, 0.46, 0.46, 0.46, 2.0], [2.7, 0.3, 0.3, 0.3, 2.0], [2.71, 0.01, 0.01, 0.01, 2.0]], Color(0.52, 0.55, 0.5))
	for i in 6:
		var d := Vector3(cos(TAU * i / 6.0), sin(TAU * i / 6.0), 0)
		UnitMesh._box(st, Vector3(0.16, 0.16, 0.2), d * 0.4 + Vector3(0, 0, -2.05), ARC)
	_fins(st, 6, 1.5, 0.5, 1.0, 0.4, 0.45, STEEL)


## 高機動：短身、前後大十字翼，尾部四具側向噴口
static func _agile(st: SurfaceTool) -> void:
	_tube(st, [[-3.1, 0.02, 0.02, 0.02, 2.0], [-2.6, 0.2, 0.2, 0.2, 2.0], [-2.0, 0.27, 0.27, 0.27, 2.0], [2.6, 0.27, 0.27, 0.27, 2.0], [2.61, 0.01, 0.01, 0.01, 2.0]], DARK.lightened(0.12))
	_fins(st, 4, -1.9, 0.8, 0.8, 0.55, 0.26, UnitMesh.WHITE)
	_fins(st, 4, 1.2, 1.15, 1.4, 0.7, 0.26, UnitMesh.WHITE, PI * 0.25)
	for i in 4:
		var d := Vector3(cos(TAU * i / 4.0), sin(TAU * i / 4.0), 0)
		UnitMesh._rod(st, d * 0.24 + Vector3(0, 0, 2.0), d * 0.5 + Vector3(0, 0, 2.5), 0.1, ARC, 7)


## 空爆：腫大的彈頭、發亮的引信環，像飛行的重錘
static func _burst(st: SurfaceTool) -> void:
	_tube(st, [[-4.0, 0.06, 0.06, 0.06, 2.0], [-3.7, 0.5, 0.5, 0.5, 2.0], [-2.9, 0.82, 0.82, 0.82, 2.0], [-1.2, 0.82, 0.82, 0.82, 2.0], [-0.4, 0.46, 0.46, 0.46, 2.0]], Color(0.36, 0.33, 0.28))
	_tube(st, [[-0.4, 0.46, 0.46, 0.46, 2.0], [3.6, 0.46, 0.46, 0.46, 2.0], [3.61, 0.01, 0.01, 0.01, 2.0]], STEEL.darkened(0.25))
	_tube(st, [[-2.3, 0.85, 0.85, 0.85, 2.0], [-1.95, 0.85, 0.85, 0.85, 2.0]], Color(1.0, 0.5, 0.14, 0.5))
	_fins(st, 4, 2.2, 0.75, 1.4, 0.5, 0.45, DARK.lightened(0.1))


## 彈坑：翻起的土緣、焦黑的中心、放射狀噴濺，貼著地面
static func crater() -> ArrayMesh:
	return _make("crater", func(st: SurfaceTool) -> void:
		var char_ := Color(0.055, 0.05, 0.045)
		UnitMesh._lathe(st, Vector3.ZERO, [[-3.0, 30.0], [1.2, 24.0], [4.6, 17.0], [3.4, 13.5], [0.9, 7.0], [0.5, 0.1]], Color(0.15, 0.12, 0.085), 20)
		UnitMesh._lathe(st, Vector3.ZERO, [[3.5, 13.6], [1.1, 7.2], [0.7, 0.1]], char_, 20)
		var r := RandomNumberGenerator.new()
		r.seed = 3
		st.set_smooth_group(-1)
		for i in 11:
			var a := r.randf() * TAU
			var d := Vector3(cos(a), 0, sin(a))
			var w := Vector3(-d.z, 0, d.x) * r.randf_range(3.0, 7.5)
			var tip := d * r.randf_range(29.0, 52.0) + Vector3.UP * 0.8
			PlaneMeshBuilder._tri(st, d * 20.0 - w + Vector3.UP * 2.0, tip, d * 20.0 + w + Vector3.UP * 2.0, char_)
		for i in 16:
			var a := r.randf() * TAU
			UnitMesh._box(st, Vector3.ONE * r.randf_range(0.7, 2.0), Vector3(cos(a), 0.06, sin(a)) * r.randf_range(15.0, 40.0) + Vector3.UP * 1.0, Color(0.19, 0.16, 0.12)))
