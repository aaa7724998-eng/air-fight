class_name TargetMesh
extends RefCounted
## 八種優先目標的模型：預警雷達、電戰車、反飛彈陣地、前進指揮所、軌道高射砲、陸上堡壘、防空巡洋艦、敵方預警機。
## 比一般單位大一號，各有一個遠遠就看得出的輪廓和動作。-z 是前方，y = 0 是地面或海面，單位為公尺。

const KINDS := ["EWR", "JAMMER", "ABM", "COMMAND", "RAILAA", "FORTRESS", "CRUISER", "EYE"]
const SAND := Color(0.43, 0.39, 0.29)
const STEEL := Color(0.29, 0.3, 0.29)
const DARK := Color(0.09, 0.095, 0.1)
const BAND := Color(0.46, 0.11, 0.08)
const AMBER := Color(1.0, 0.55, 0.12, 0.5)      ## alpha 0.5 = 自發光
const RED := Color(1.0, 0.13, 0.08, 0.5)
const COIL := Color(0.3, 0.75, 1.0, 0.5)

## 會動的零件：[網格, 位置, 節點名]
const PARTS := {
	"EWR": [["EWR_HEAD", Vector3(0, 21, 0), "Spin"]],
	"JAMMER": [["JAMMER_HEAD", Vector3(0, 13.5, 8), "Spin"]],
	"ABM": [["ABM_HEAD", Vector3(0, 15, 0), "Spin"]],
	"COMMAND": [["COMMAND_DISH", Vector3(-26, 12.2, 17), "Spin"]],
	"RAILAA": [["RAILAA_GUN", Vector3(0, 13, 0), "Gun"]],
	"FORTRESS": [["FORTRESS_TURRET", Vector3(0, 17.5, -13), "Gun"], ["FORTRESS_TURRET", Vector3(0, 21.5, 12), "Gun2"], ["FORTRESS_RADAR", Vector3(0, 33.5, -1), "Spin"]],
	"CRUISER": [["CRUISER_RADAR", Vector3(0, 51.5, 7), "Spin"]],
	"EYE": [["EYE_DISH", Vector3(0, 11.4, 6), "Spin"]],
}
const SPIN := {"EWR": 0.7, "JAMMER": 2.4, "ABM": 1.5, "COMMAND": 0.35, "FORTRESS": 2.0, "CRUISER": 1.3, "EYE": 1.1}
const RAIL_CHARGE := 3.0      ## 充能秒數，算發光強度用


static func add_parts(parent: Node3D, g: Ground) -> void:
	for p: Array in PARTS[g.kind]:
		var mi := UnitMesh._part(parent, p[0])
		mi.position = p[1]
		mi.name = p[2]
	if g.place == "air":
		for mi: Node3D in parent.get_children():
			mi.position = mi.position * 1.4 + Vector3.UP * 6.0
			mi.scale = Vector3.ONE * 1.4


## 指揮所的旗：國旗只畫一次成貼圖，飄動交給著色器
static func raise_flag(parent: Node3D, nation: int) -> void:
	var mi := MeshInstance3D.new()
	var sheet := SubViewport.new()
	sheet.size = Vector2i(192, 128)
	sheet.render_target_update_mode = SubViewport.UPDATE_ONCE
	var canvas := Control.new()
	canvas.size = Vector2(192, 128)
	canvas.draw.connect(func() -> void: Flag.draw(canvas, Rect2(0, 0, 192, 128), nation))
	sheet.add_child(canvas)
	mi.add_child(sheet)
	var quad := PlaneMesh.new()
	quad.orientation = PlaneMesh.FACE_Z
	quad.size = Vector2(15, 10)
	quad.subdivide_width = 10
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/flag.gdshader")
	m.set_shader_parameter("cloth", sheet.get_texture())
	quad.material = m
	mi.mesh = quad
	mi.position = FLAG_AT + Vector3(7.6, 4.6, 0)
	mi.name = "Flag"
	parent.add_child(mi)


static func animate(n: Node3D, g: Ground, clock: float) -> void:
	var t := clock + g.home.x * 0.01      # 同種單位不要同步轉
	if n.has_node("Spin"):
		n.get_node("Spin").rotation.y = t * float(SPIN[g.kind])
	match g.kind:
		"RAILAA":
			var gun: MeshInstance3D = n.get_node("Gun")
			var hot := clampf(1.0 - g.charge / RAIL_CHARGE, 0.0, 1.0) if g.charge > 0.0 else 0.0
			gun.set_instance_shader_parameter("glow", 0.12 + hot * hot * 2.6 + (hot * 0.5 * sin(clock * 40.0) if hot > 0.6 else 0.0))
			var want := Vector2(sin(t * 0.21) * 0.9, 1.0 + sin(t * 0.33) * 0.16)      # 平時緩緩掃視天空
			if n.has_meta("aim"):
				var to: Vector3 = n.global_transform.affine_inverse() * (n.get_meta("aim") as Vector3) - gun.position
				want = Vector2(atan2(-to.x, -to.z), clampf(atan2(to.y, Vector2(to.x, to.z).length()), 0.1, 1.45))
			gun.rotation = Vector3(lerpf(gun.rotation.x, want.y, 0.06), lerp_angle(gun.rotation.y, want.x, 0.06), 0)
		"FORTRESS":
			n.get_node("Gun").rotation.y = sin(t * 0.4) * 1.1
			n.get_node("Gun2").rotation.y = PI + sin(t * 0.31 + 1.7) * 1.2


static func draw(st: SurfaceTool, id: String) -> void:
	match id:
		"EWR": _ewr(st)
		"EWR_HEAD": _ewr_head(st)
		"JAMMER": _jammer(st)
		"JAMMER_HEAD": _jammer_head(st)
		"ABM": _abm(st)
		"ABM_HEAD": _abm_head(st)
		"COMMAND": _command(st)
		"COMMAND_DISH": _command_dish(st)
		"RAILAA": _railaa(st)
		"RAILAA_GUN": _railaa_gun(st)
		"FORTRESS": _fortress(st)
		"FORTRESS_TURRET": _fortress_turret(st)
		"FORTRESS_RADAR": _bar_radar(st, 15.0, 4.2, SAND.darkened(0.2))
		"CRUISER": _cruiser(st)
		"CRUISER_RADAR": _bar_radar(st, 13.0, 5.0, UnitMesh.SHIP_FOE[0].lightened(0.12))
		"EYE": _eye(st)
		"EYE_DISH": _eye_dish(st)


# ---------------------------------------------------------------- 共用零件

static func _box(st: SurfaceTool, size: Vector3, at: Vector3, col: Color, tilt := 0.0) -> void:
	UnitMesh._box(st, size, at, col, tilt)


static func _wedge(st: SurfaceTool, low: Vector2, top: Vector2, height: float, at: Vector3, col: Color, shift := 0.0) -> void:
	UnitMesh._wedge(st, low, top, height, at, col, shift)


static func _rod(st: SurfaceTool, a: Vector3, b: Vector3, r: float, col: Color, sides := 6) -> void:
	UnitMesh._rod(st, a, b, r, col, sides)


## 重型越野底盤，車頭朝 -z
static func _carrier(st: SurfaceTool, at: Vector3, length: float, axles: int, col: Color) -> void:
	_box(st, Vector3(4.6, 1.5, length), at + Vector3(0, 3.4, 0), DARK)
	for s: float in [-1.0, 1.0]:
		for i in axles:
			UnitMesh._wheel(st, at + Vector3(s * 3.7, 1.9, lerpf(-length * 0.5 + 3.0, length * 0.5 - 2.6, float(i) / (axles - 1))), 1.9, 1.6)
	var nose := at.z - length * 0.5 + 2.4
	_wedge(st, Vector2(8.0, 5.4), Vector2(7.2, 3.8), 5.0, Vector3(at.x, at.y + 3.8, nose), col, 0.5)
	_box(st, Vector3(6.6, 1.7, 0.4), Vector3(at.x, at.y + 7.3, nose - 1.95), UnitMesh.GLASS, 10.0)
	for s: float in [-1.0, 1.0]:
		_box(st, Vector3(1.1, 0.7, 0.3), Vector3(at.x + s * 2.9, at.y + 4.9, nose - 2.75), AMBER)


## 環形土堤
static func _berm(st: SurfaceTool, r: float, h := 4.0) -> void:
	UnitMesh._lathe(st, Vector3.ZERO, [[-3.0, r + 7.0], [h, r + 1.5], [h, r - 0.5], [0.6, r - 5.0], [0.5, 0.1]], Color(0.36, 0.32, 0.21), 22)


## 桿形旋轉雷達，紅燈在兩端
static func _bar_radar(st: SurfaceTool, w: float, h: float, col: Color) -> void:
	UnitMesh._lathe(st, Vector3.ZERO, [[-2.0, 1.4], [1.0, 1.1]], DARK, 8)
	for s: float in [-1.0, 1.0]:
		_box(st, Vector3(w, h, 0.8), Vector3(0, 1.0 + h * 0.5, s * 0.9), col, s * 8.0)
	for i in 5:
		_box(st, Vector3(0.35, h, 1.0), Vector3((i - 2) * w * 0.23, 1.0 + h * 0.5, -1.2), DARK, -8.0)
	for s: float in [-1.0, 1.0]:
		_box(st, Vector3(0.7, 0.7, 0.7), Vector3(s * w * 0.5, 1.4 + h, 0), RED)


# ---------------------------------------------------------------- 預警雷達：三十四公尺寬的平板天線在塔座上旋轉

static func _ewr(st: SurfaceTool) -> void:
	UnitMesh._lathe(st, Vector3.ZERO, [[-3.0, 34.0], [1.4, 32.0], [1.4, 0.1]], UnitMesh.CONCRETE.darkened(0.2), 24)
	_wedge(st, Vector2(17, 17), Vector2(11, 11), 14, Vector3(0, 1.0, 0), SAND)
	UnitMesh._lathe(st, Vector3.ZERO, [[14.5, 6.6], [18.5, 5.8]], STEEL, 16)
	for a in 4:      # 斜撐
		var d := Vector3(cos(PI * 0.25 + a * PI * 0.5), 0, sin(PI * 0.25 + a * PI * 0.5))
		_rod(st, d * 21.0 + Vector3.UP * 1.5, d * 5.0 + Vector3.UP * 14.0, 0.9, STEEL, 6)
		_box(st, Vector3(4.5, 1.6, 4.5), d * 21.0 + Vector3.UP * 1.8, DARK)
	_carrier(st, Vector3(25, 0.6, 6), 21.0, 4, SAND)
	_box(st, Vector3(7.4, 6.4, 12.5), Vector3(25, 8.0, 9.4), SAND.darkened(0.12))
	_box(st, Vector3(7.5, 0.9, 12.6), Vector3(25, 9.6, 9.4), BAND)
	_rod(st, Vector3(21, 3, 6), Vector3(6, 3, 2), 0.35, DARK, 5)
	for z: float in [-6.0, 6.0]:      # 發電機
		_box(st, Vector3(7, 5, 8), Vector3(-24, 4, z), STEEL.lightened(0.05))
		_box(st, Vector3(0.4, 3, 5), Vector3(-27.6, 4.4, z), DARK)
		_rod(st, Vector3(-24, 6, z + 2), Vector3(-24, 10, z + 2), 0.5, DARK, 6)


static func _ewr_head(st: SurfaceTool) -> void:
	UnitMesh._lathe(st, Vector3.ZERO, [[-3.0, 5.2], [1.0, 4.6]], DARK, 16)
	_box(st, Vector3(8, 7, 9), Vector3(0, 4, 3), SAND.darkened(0.15))
	_box(st, Vector3(35, 21, 1.8), Vector3(0, 14.0, -4.5), SAND.lightened(0.04), 9.0)
	_box(st, Vector3(33, 19, 0.5), Vector3(0, 13.9, -5.75), DARK.lightened(0.07), 9.0)
	for i in 9:      # 天線單元
		_box(st, Vector3(0.45, 18.6, 0.6), Vector3((i - 4) * 3.7, 13.85, -6.05), SAND.lightened(0.18), 9.0)
	for i in 4:
		var y := 7.0 + i * 4.6
		_box(st, Vector3(33, 0.45, 0.6), Vector3(0, y, -6.05 - (13.9 - y) * 0.158), SAND.lightened(0.18))
	for s: float in [-1.0, 1.0]:
		_rod(st, Vector3(s * 3.5, 4, 7), Vector3(s * 13, 20, -2.2), 0.6, STEEL, 6)
		_rod(st, Vector3(s * 3.5, 1, 5), Vector3(s * 14, 6, -2.5), 0.6, STEEL, 6)
		_box(st, Vector3(1.1, 1.1, 1.1), Vector3(s * 17, 25.4, -2.6), RED)
	_box(st, Vector3(14, 1.6, 2.4), Vector3(0, 26, -2.6), STEEL)      # 頂上的敵我識別天線


# ---------------------------------------------------------------- 電戰干擾車：三根高天線桿像倒插的魚骨

static func _jammer(st: SurfaceTool) -> void:
	_carrier(st, Vector3.ZERO, 32.0, 6, STEEL.darkened(0.1))
	_box(st, Vector3(8.0, 7.4, 21), Vector3(0, 8.0, 4), STEEL.darkened(0.12))
	_box(st, Vector3(8.15, 0.8, 21.1), Vector3(0, 10.0, 4), BAND)
	for s: float in [-1.0, 1.0]:
		for i in 3:
			_box(st, Vector3(0.3, 2.6, 4.4), Vector3(s * 4.1, 7.2, -2.0 + i * 6.0), DARK)
			_box(st, Vector3(0.35, 0.3, 1.4), Vector3(s * 4.15, 5.3, -2.0 + i * 6.0), AMBER)
		for z: float in [-7.0, 13.0]:      # 支腳
			_rod(st, Vector3(s * 3, 4, z), Vector3(s * 9.5, 0.6, z), 0.5, DARK, 5)
			UnitMesh._lathe(st, Vector3(s * 9.5, 0.2, z), [[0.0, 1.6], [0.6, 1.4]], DARK, 8)
	for m: Array in [[Vector3(-3, 11, -4), 27.0], [Vector3(3, 11, -4), 27.0], [Vector3(0, 11, 13.6), 34.0]]:
		var foot: Vector3 = m[0]
		var top := foot + Vector3(foot.x * 1.2, m[1], 0)
		_rod(st, foot, foot.lerp(top, 0.5), 0.6, STEEL.lightened(0.2), 7)
		_rod(st, foot.lerp(top, 0.5), top, 0.35, STEEL.lightened(0.3), 6)
		for i in 7:      # 由下往上漸短的對數週期天線
			var w := 7.4 - i * 0.85
			var p := foot.lerp(top, 0.42 + i * 0.09)
			_rod(st, p - Vector3.RIGHT * w, p + Vector3.RIGHT * w, 0.16, UnitMesh.WHITE.darkened(0.15), 4)
			_rod(st, p - Vector3.BACK * w * 0.7, p + Vector3.BACK * w * 0.7, 0.16, UnitMesh.WHITE.darkened(0.15), 4)
		_box(st, Vector3(0.9, 0.9, 0.9), top, RED)


static func _jammer_head(st: SurfaceTool) -> void:
	UnitMesh._lathe(st, Vector3.ZERO, [[-2.0, 2.0], [1.2, 1.6]], DARK, 10)
	for s: float in [-1.0, 1.0]:
		_box(st, Vector3(6.2, 5.2, 1.0), Vector3(s * 0.4, 3.4, s * 2.6), STEEL.lightened(0.12), s * 14.0)
		for i in 3:
			_rod(st, Vector3((i - 1) * 1.9 + s * 0.4, 3.4, s * 2.8), Vector3((i - 1) * 1.9 + s * 0.4, 4.0, s * 5.2), 0.55, DARK, 7)


# ---------------------------------------------------------------- 反飛彈陣地：兩座直立發射箱夾著追蹤雷達

static func _abm(st: SurfaceTool) -> void:
	_berm(st, 34.0)
	_box(st, Vector3(56, 1.0, 34), Vector3(0, 0.7, 0), UnitMesh.CONCRETE.darkened(0.25))
	for s: float in [-1.0, 1.0]:
		var x := s * 18.5
		_carrier(st, Vector3(x, 0.8, 0), 26.0, 5, SAND)
		for i in 4:      # 2×2 直立發射箱
			var at := Vector3(x + (i % 2 - 0.5) * 5.0, 4.8, 2.6 + (i / 2) * 5.0)
			_box(st, Vector3(4.5, 21, 4.5), at + Vector3.UP * 10.5, SAND.lightened(0.05))
			_box(st, Vector3(4.7, 1.1, 4.7), at + Vector3.UP * 17.5, BAND)
			_box(st, Vector3(4.7, 0.6, 4.7), at + Vector3.UP * 7.0, SAND.darkened(0.25))
			UnitMesh._lathe(st, at + Vector3.UP * 21.0, [[0.0, 1.9], [0.5, 1.7], [1.5, 0.15]], UnitMesh.WHITE, 10)      # 露出的彈頭
		_rod(st, Vector3(x, 5, -7), Vector3(x, 17, 0.4), 0.8, STEEL, 7)      # 起豎油壓桿
		for z: float in [-9.0, 11.5]:
			_rod(st, Vector3(x - 7.5, 1.0, z), Vector3(x + 7.5, 3.6, z), 0.45, DARK, 5)
	_wedge(st, Vector2(13, 15), Vector2(9, 10), 11, Vector3(0, 1, 0), SAND.darkened(0.08))
	UnitMesh._lathe(st, Vector3.ZERO, [[12.0, 4.6], [13.6, 4.2]], DARK, 14)


static func _abm_head(st: SurfaceTool) -> void:
	_wedge(st, Vector2(9.5, 7.5), Vector2(8.5, 3.6), 11, Vector3(0, -1.0, 0), SAND, 1.6)
	UnitMesh._wedge(st, Vector2(7.6, 0.5), Vector2(7.0, 0.5), 8.6, Vector3(0, 0.4, -2.3), DARK.lightened(0.05), 0.0, 17.5)
	for i in 3:
		UnitMesh._wedge(st, Vector2(6.8, 0.4), Vector2(6.8, 0.4), 0.35, Vector3(0, 2.2 + i * 2.5, -2.95 + (i - 1) * 0.78), AMBER, 0.0, 17.5)
	_box(st, Vector3(2.2, 2.2, 2.2), Vector3(0, 11, 1.4), STEEL)
	_rod(st, Vector3(0, 12, 1.4), Vector3(0, 16, 1.4), 0.2, DARK, 4)


# ---------------------------------------------------------------- 前進指揮所：三頂大帳篷、高天線塔、指揮車、旗桿

const FLAG_AT := Vector3(8, 22, 25)


static func _command(st: SurfaceTool) -> void:
	_box(st, Vector3(84, 1.0, 66), Vector3(0, 0.2, 2), Color(0.38, 0.34, 0.24))
	var cloth := Color(0.36, 0.36, 0.23)
	for t: Array in [[Vector3(-24, 0.6, -10), 1.0], [Vector3(2, 0.6, -14), 1.3], [Vector3(27, 0.6, -10), 1.0]]:
		var at: Vector3 = t[0]
		var k: float = t[1]
		UnitMesh._wedge(st, Vector2(19, 26) * k, Vector2(17, 25) * k, 5.0 * k, at, cloth.darkened(0.1))
		UnitMesh._wedge(st, Vector2(21, 27) * k, Vector2(1.0, 24) * k, 6.5 * k, at + Vector3.UP * 5.0 * k, cloth.lightened(0.05))
		_box(st, Vector3(6, 4.4, 0.6) * k, at + Vector3(0, 2.4 * k, 13.2 * k), DARK)
		_box(st, Vector3(1.4, 0.5, 0.8) * k, at + Vector3(0, 5.2 * k, 13.4 * k), AMBER)
	for x: float in [-11.0, 15.0]:      # 帳篷間的連通道
		_box(st, Vector3(9, 5, 6), Vector3(x, 3, -12), cloth.darkened(0.18))
	# 天線塔
	var base := Vector3(37, 0.6, 20)
	for i in 3:
		var a := TAU * i / 3.0
		var d := Vector3(cos(a), 0, sin(a))
		_rod(st, base + d * 3.4, base + d * 0.7 + Vector3.UP * 50, 0.4, STEEL.lightened(0.1), 5)
		_rod(st, base + d * 17.0, base + Vector3.UP * 38, 0.12, DARK, 3)
	for y: float in [8.0, 17.0, 26.0, 35.0, 44.0]:
		UnitMesh._lathe(st, base + Vector3.UP * y, [[0.0, lerpf(3.0, 1.0, y / 50.0)], [0.6, lerpf(2.9, 0.9, y / 50.0)]], BAND if int(y) % 2 else UnitMesh.WHITE, 6)
	for y: float in [38.0, 45.0]:
		_box(st, Vector3(9, 0.5, 0.5), base + Vector3.UP * y, STEEL)
		_box(st, Vector3(0.5, 0.5, 9), base + Vector3.UP * y, STEEL)
	_rod(st, base + Vector3.UP * 50, base + Vector3.UP * 60, 0.25, UnitMesh.WHITE, 4)
	_box(st, Vector3(1.1, 1.1, 1.1), base + Vector3.UP * 60, RED)
	# 指揮車與衛星天線座
	for c: Array in [[Vector3(-26, 0.6, 17), 20.0], [Vector3(19, 0.6, 17), 18.0]]:
		var at: Vector3 = c[0]
		_carrier(st, at, c[1], 4, SAND.darkened(0.15))
		_box(st, Vector3(7.6, 6.0, float(c[1]) - 7.0), at + Vector3(0, 6.9, 3.0), SAND.darkened(0.22))
	UnitMesh._lathe(st, Vector3(-26, 10.4, 17), [[0.0, 1.9], [2.0, 1.5]], DARK, 10)
	_rod(st, Vector3(FLAG_AT.x, 0, FLAG_AT.z), FLAG_AT + Vector3.UP * 10, 0.35, UnitMesh.WHITE, 6)
	for i in 14:      # 沙包牆
		_box(st, Vector3(5.6, 2.6, 2.6), Vector3(-37 + i * 5.8, 1.5, 34), Color(0.45, 0.39, 0.27).darkened(0.08 * (i % 3)))


static func _command_dish(st: SurfaceTool) -> void:
	var c := UnitMesh.WHITE
	st.set_smooth_group(0)
	var turn := Basis(Vector3.RIGHT, deg_to_rad(-52))
	for ring in 3:      # 朝斜上方的碟面
		for k in 16:
			var q: PackedVector3Array = []
			for v: Vector2 in [Vector2(ring, k), Vector2(ring, k + 1), Vector2(ring + 1, k + 1), Vector2(ring + 1, k)]:
				var r := v.x * 2.6
				q.append(Vector3(0, 6.5, 0) + turn * Vector3(cos(TAU * v.y / 16.0) * r, r * r * 0.045, sin(TAU * v.y / 16.0) * r))
			PlaneMeshBuilder._quad(st, q[0], q[1], q[2], q[3], c)
	_rod(st, Vector3.ZERO, Vector3(0, 6.5, 0), 0.8, STEEL, 7)
	_rod(st, Vector3(0, 6.5, 0), Vector3(0, 6.5, 0) + turn * Vector3.UP * 6.0, 0.25, DARK, 4)
	_box(st, Vector3.ONE * 1.1, Vector3(0, 6.5, 0) + turn * Vector3.UP * 6.0, AMBER)


# ---------------------------------------------------------------- 軌道高射砲：六十公尺的雙軌砲管指向天空

static func _railaa(st: SurfaceTool) -> void:
	UnitMesh._lathe(st, Vector3.ZERO, [[-3.0, 33.0], [1.6, 30.0], [1.6, 22.0], [3.2, 21.0], [3.2, 0.1]], UnitMesh.CONCRETE.darkened(0.12), 24)
	UnitMesh._lathe(st, Vector3.ZERO, [[3.2, 16.0], [7.0, 14.5], [8.0, 12.0]], STEEL.darkened(0.2), 20)
	for a in 6:      # 環繞的電容塔，粗纜線接到砲座
		var d := Vector3(cos(TAU * a / 6.0 + 0.5), 0, sin(TAU * a / 6.0 + 0.5))
		UnitMesh._lathe(st, d * 25.0, [[1.6, 3.6], [11.0, 3.6], [12.0, 2.6], [13.6, 2.2]], STEEL.lightened(0.04), 10)
		UnitMesh._lathe(st, d * 25.0, [[7.6, 3.75], [8.5, 3.75]], COIL, 10)
		UnitMesh._lathe(st, d * 25.0, [[4.0, 3.75], [5.4, 3.75]], BAND, 10)
		_rod(st, d * 22.0 + Vector3.UP * 4.0, d * 13.0 + Vector3.UP * 6.0, 0.8, DARK, 6)


## 樞軸在原點，砲管朝 -z；仰角由 rotation.x 決定
static func _railaa_gun(st: SurfaceTool) -> void:
	_box(st, Vector3(13, 10, 17), Vector3(0, 0, 4), STEEL)
	_box(st, Vector3(13.2, 1.4, 17.2), Vector3(0, 3.2, 4), BAND)
	_box(st, Vector3(9, 7, 6), Vector3(0, 0, 15), STEEL.darkened(0.25))
	for s: float in [-1.0, 1.0]:
		UnitMesh._rod(st, Vector3(s * 6, 0, 0), Vector3(s * 9.5, 0, 0), 4.0, DARK, 12)
		_box(st, Vector3(2.4, 5.6, 58), Vector3(s * 3.1, 0, -33), DARK.lightened(0.1))
		_box(st, Vector3(0.7, 1.0, 57), Vector3(s * 1.7, 0, -33), COIL)
		_box(st, Vector3(0.4, 0.8, 50), Vector3(s * 4.4, 1.0, -30), COIL)
		_wedge(st, Vector2(2.4, 5), Vector2(1.0, 2), 4.0, Vector3(s * 3.1, 1.6, -60), STEEL.lightened(0.1))
	for i in 6:
		_box(st, Vector3(9.4, 7.8 - i * 0.35, 1.8), Vector3(0, 0, -10.0 - i * 9.0), STEEL.lightened(0.08))


# ---------------------------------------------------------------- 陸上堡壘：四組履帶扛著階梯狀艦體

static func _fortress(st: SurfaceTool) -> void:
	var c := SAND.darkened(0.12)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var at := Vector3(x * 13.5, 0, z * 17.5)
			_wedge(st, Vector2(8.5, 20), Vector2(8.5, 29), 4.2, at, DARK)
			_wedge(st, Vector2(8.5, 29), Vector2(8.5, 24), 2.2, at + Vector3.UP * 4.2, DARK)
			for i in 6:
				UnitMesh._wheel(st, at + Vector3(x * 4.2, 2.6, (i - 2.5) * 4.2), 2.0, 0.8)
			for i in 9:
				_box(st, Vector3(8.8, 0.5, 0.9), at + Vector3(0, 6.5, (i - 4) * 2.7), STEEL.darkened(0.3))      # 履帶板
			_box(st, Vector3(1.0, 3.4, 27), at + Vector3(x * 4.9, 6.2, 0), c.darkened(0.1))
	_wedge(st, Vector2(17, 62), Vector2(20, 68), 5, Vector3(0, 3, 0), c.darkened(0.3))
	_wedge(st, Vector2(37, 70), Vector2(31, 60), 6.5, Vector3(0, 7.5, 0), c)
	_box(st, Vector3(36.6, 1.1, 40), Vector3(0, 9.2, 0), BAND)
	_wedge(st, Vector2(26, 46), Vector2(20, 40), 3.6, Vector3(0, 14, 2), c.lightened(0.04))
	_wedge(st, Vector2(17, 20), Vector2(15, 17), 4.0, Vector3(0, 17.5, 12), c)
	_wedge(st, Vector2(9, 9), Vector2(6, 6), 14, Vector3(0, 17.5, -1), c.darkened(0.08))      # 指揮塔
	_box(st, Vector3(7.8, 1.3, 7.8), Vector3(0, 28.4, -1), UnitMesh.GLASS)
	_wedge(st, Vector2(26, 4), Vector2(24, 1.5), 4.5, Vector3(0, 7.5, -35), c.darkened(0.15), 1.4)      # 前鏟
	for s: float in [-1.0, 1.0]:
		for i in 3:      # 舷側近迫砲
			var at := Vector3(s * 14.0, 14.2, -20.0 + i * 20.0)
			UnitMesh._lathe(st, at, [[0.0, 2.6], [1.8, 2.3], [3.0, 1.2]], c.lightened(0.08), 10)
			for k: float in [-0.5, 0.5]:
				_rod(st, at + Vector3(0, 1.8, k), at + Vector3(s * 5.0, 5.6, k - 1.0), 0.26, DARK, 5)
		_box(st, Vector3(1.0, 1.0, 1.0), Vector3(s * 11, 11.4, -35.0), AMBER)
		_rod(st, Vector3(s * 7, 13, 30), Vector3(s * 7, 21, 32), 1.3, DARK, 8)      # 排氣管
		_box(st, Vector3(0.4, 1.4, 30), Vector3(s * 11.8, 15.8, 2), DARK)


## 雙聯高射砲塔，朝 -z 上仰
static func _fortress_turret(st: SurfaceTool) -> void:
	var c := SAND.lightened(0.02)
	UnitMesh._lathe(st, Vector3.ZERO, [[-1.0, 7.0], [1.0, 6.8]], DARK, 14)
	_wedge(st, Vector2(14, 14), Vector2(9.5, 9), 5.6, Vector3(0, 0.8, 1), c, 1.2)
	for s: float in [-1.0, 1.0]:
		var from := Vector3(s * 2.7, 3.6, -3)
		var to := from + Vector3(0, 15.5, -20)
		_rod(st, from, to, 0.62, DARK, 8)
		_rod(st, from, from.lerp(to, 0.35), 1.0, STEEL.darkened(0.2), 8)
		_rod(st, from.lerp(to, 0.94), to, 0.95, STEEL.darkened(0.2), 8)
		_box(st, Vector3(2.6, 3.2, 7), Vector3(s * 7.4, 4.2, 1.6), c.darkened(0.15), 14.0)      # 飛彈箱
		_box(st, Vector3(2.0, 2.4, 0.3), Vector3(s * 7.4, 5.1, -1.95), RED.darkened(0.3) * Color(1, 1, 1, 2), 14.0)


# ---------------------------------------------------------------- 防空巡洋艦：金字塔形高艦橋，四面相位陣列

static func _cruiser(st: SurfaceTool) -> void:
	var tone: Array = UnitMesh.SHIP_FOE
	var c: Color = tone[0]
	UnitMesh._ship_band(st, tone[2], -38, 14.4, 6.0, 13)
	UnitMesh._hull(st, [[-104, 1.2, 0.3], [-82, 8, 3.6], [-50, 13, 10.5], [50, 14, 12.6], [104, 11.5, 10]], 10.0, c.darkened(0.08), tone[1], 6.0)
	_wedge(st, Vector2(24, 62), Vector2(19, 54), 9, Vector3(0, 9.6, 2), c)
	_wedge(st, Vector2(20, 26), Vector2(9, 11), 27, Vector3(0, 18, -11), c.lightened(0.05), 1.0)      # 主塔
	_box(st, Vector3(17.4, 1.5, 0.8), Vector3(0, 23.4, -22.4), UnitMesh.GLASS, -14.0)
	for s: float in [-1.0, 1.0]:
		UnitMesh._wedge(st, Vector2(0.9, 9), Vector2(0.9, 8), 9, Vector3(s * 7.6, 27, -10.6), c.darkened(0.45))
		_box(st, Vector3(1.0, 0.6, 7), Vector3(s * 7.7, 37.2, -10.4), AMBER)
	UnitMesh._wedge(st, Vector2(9, 0.9), Vector2(8, 0.9), 9, Vector3(0, 28, -19.0), c.darkened(0.45), 0.0, 14.0)
	_rod(st, Vector3(0, 44, -10), Vector3(0, 60, -9), 0.6, c, 6)
	for y: float in [50.0, 55.0]:
		_box(st, Vector3(10, 0.6, 0.6), Vector3(0, y, -9.6), c)
	_box(st, Vector3.ONE * 1.2, Vector3(0, 60.4, -9), RED)
	_wedge(st, Vector2(15, 15), Vector2(7, 8), 31, Vector3(0, 18, 7), c.darkened(0.04))      # 後桅塔頂旋轉雷達
	_wedge(st, Vector2(13, 13), Vector2(9, 9), 12, Vector3(0, 18, 23), c.darkened(0.14), 1.6)
	_box(st, Vector3(7.5, 0.7, 7.5), Vector3(0, 30.2, 24.6), DARK)
	for bank: Array in [[-58.0, 8], [40.0, 8]]:      # 前後兩大片垂直發射井
		_box(st, Vector3(16, 2.6, 17), Vector3(0, 11.0, bank[0]), c.darkened(0.06))
		for i in 32:
			_box(st, Vector3(1.4, 0.3, 1.4), Vector3((i % 8 - 3.5) * 1.85, 12.4, float(bank[0]) + (i / 8 - 1.5) * 4.0), BAND if i % 8 in [0, 7] else DARK)
	for z: Array in [[-78.0, -1.0], [62.0, 1.0]]:
		var at := Vector3(0, 11.4 if z[1] > 0.0 else 12.6, z[0])
		_wedge(st, Vector2(8, 11), Vector2(4.6, 6), 5, at, c.lightened(0.06), -float(z[1]) * 0.8)
		for k: float in [-0.9, 0.9]:
			_rod(st, at + Vector3(k, 3, float(z[1]) * 3.0), at + Vector3(k, 7.0, float(z[1]) * 17.0), 0.42, DARK, 6)
	for s: float in [-1.0, 1.0]:
		for z: float in [-28.0, 30.0]:
			var at := Vector3(s * 11.0, 11.0, z)
			UnitMesh._lathe(st, at, [[0.0, 2.2], [3.0, 1.9], [5.4, 1.5], [6.4, 0.3]], UnitMesh.WHITE.darkened(0.2), 9)
			_rod(st, at + Vector3(s, 3.4, 0), at + Vector3(s * 5.5, 5.2, 0), 0.4, DARK, 6)
	UnitMesh._strip(st, Vector3(0, 10.2, 86), 20.0, 0.8, 0.0, UnitMesh.WHITE)
	UnitMesh._strip(st, Vector3(0, 10.2, 86), 0.8, 13.0, 0.0, UnitMesh.WHITE)


# ---------------------------------------------------------------- 敵方預警機：暗色四發機，機背大圓盤

static func _eye(st: SurfaceTool) -> void:
	var c := Color(0.31, 0.3, 0.29)
	PlaneMeshBuilder._loft(st, 0.0, 0.0, [[-31.0, 0.1, 0.1, 0.1, 2.0], [-29.5, 1.5, 1.2, 1.5, 2.0], [-25.0, 2.9, 2.8, 2.7, 2.1], [-19.0, 3.3, 3.5, 3.3, 2.1], [14.0, 3.3, 3.5, 3.3, 2.1],
		[29.0, 1.0, 3.0, -0.6, 2.0], [31.5, 0.1, 2.3, -1.5, 2.0]], c, 18)
	_wedge(st, Vector2(4.4, 3.2), Vector2(3.4, 1.0), 1.7, Vector3(0, 1.9, -24.4), UnitMesh.GLASS, 0.8)
	for s: float in [-1.0, 1.0]:
		PlaneMeshBuilder._wing(st, Vector3(s * 2.6, 0.4, -12), Vector3(s * 33, 2.6, 7), Vector3(s * 33, 2.6, 10.5), Vector3(s * 2.6, 0.4, 4), 1.6, 0.5, c, BAND, 0.93)
		PlaneMeshBuilder._wing(st, Vector3(s * 0.6, 11.0, 26), Vector3(s * 12.5, 11.8, 31), Vector3(s * 12.5, 11.8, 34), Vector3(s * 0.6, 11.0, 32.5), 0.7, 0.3, c, c, 1.0)
		for k: Array in [[11.0, -6.5], [20.5, -0.5]]:
			PlaneMeshBuilder._loft(st, s * float(k[0]), -1.5, [[float(k[1]) - 4.5, 1.3, 1.3, 1.3, 2.0], [float(k[1]) - 2.5, 1.75, 1.75, 1.75, 2.0], [float(k[1]) + 2.5, 1.45, 1.45, 1.45, 2.0], [float(k[1]) + 5.0, 0.8, 0.8, 0.8, 2.0], [float(k[1]) + 4.9, 0.05, 0.05, 0.05, 2.0]], c.darkened(0.2), 12)
			PlaneMeshBuilder._loft(st, s * float(k[0]), -1.5, [[float(k[1]) - 4.55, 1.15, 1.15, 1.15, 2.0], [float(k[1]) - 4.5, 0.05, 0.05, 0.05, 2.0]], DARK, 12)
			_wedge(st, Vector2(0.6, 5.0), Vector2(0.6, 6.0), 2.4, Vector3(s * float(k[0]), -0.4, float(k[1]) + 1.0), c.darkened(0.1))
		_rod(st, Vector3(s * 2.0, 3.0, 4.0), Vector3(s * 1.0, 10.4, 6.0), 0.6, c.darkened(0.15), 6)
		_box(st, Vector3(0.3, 1.0, 34), Vector3(s * 3.25, 0.5, -3), BAND)
	PlaneMeshBuilder._wing(st, Vector3(0, 2.6, 19), Vector3(0, 12.4, 28), Vector3(0, 12.4, 33), Vector3(0, 2.4, 30.5), 0.9, 0.4, c, BAND, 0.7)
	_wedge(st, Vector2(3.0, 16), Vector2(4.0, 20), 1.6, Vector3(0, -4.6, -3), DARK.lightened(0.1))      # 腹部感測艙


static func _eye_dish(st: SurfaceTool) -> void:
	UnitMesh._lathe(st, Vector3.ZERO, [[-1.3, 0.6], [-1.1, 7.0], [-0.3, 11.2], [0.3, 11.2], [1.1, 7.0], [1.3, 0.6]], Color(0.17, 0.165, 0.16), 32)
	_box(st, Vector3(21.6, 0.7, 2.2), Vector3.ZERO, UnitMesh.WHITE.darkened(0.1))
	_box(st, Vector3(2.0, 0.4, 2.0), Vector3(0, 1.35, 0), RED)
