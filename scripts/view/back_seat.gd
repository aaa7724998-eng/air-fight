class_name BackSeat
extends Node3D
## 燕子座機的雙座座艙，從後座武器官的眼睛看出去：前座的頭盔與椅背、自己的儀表與兩側握把、罩框、後視鏡、整片玻璃罩。
## 掛在機身網格底下（機體座標，-z 是機頭），只有玩家坐在後座時才顯示。眼睛位置是 PlaneMeshBuilder.EYE_BACK。

const PANEL := Color(0.19, 0.205, 0.215)
const DARK := Color(0.085, 0.09, 0.096)
const FRAME := Color(0.25, 0.275, 0.295)
const LAMP := Color(0.75, 0.95, 0.8, 0.5)
const RED := Color(0.85, 0.2, 0.12, 0.5)
const AMBER := Color(0.95, 0.65, 0.15, 0.5)
const SUIT := Color(0.2, 0.235, 0.2)
const SHELL := Color(0.16, 0.19, 0.245)      ## 燕子頭盔的深夜藍灰
const JADE := Color(0.25, 0.75, 0.6)
const TURRET := Vector3(0, 0.66, 4.9)      ## 尾部機砲塔的軸心，在兩片垂尾之間
const GESTURE := 1.5                       ## 手勢長度（秒）
const SHOULDER := Vector3(0.25, -0.15, 0.0)
const AT_REST := Vector3(0.41, -0.27, -0.46)      ## 右手平常握著側桿
const NECK := Vector3(0, 1.03, -3.27)

const LOW := 0.09      ## 前座椅背壓低多少，讓後座看得過去

static var _mat: ShaderMaterial
static var _meshes := {}

var _head := Node3D.new()
var _body := Node3D.new()
var _look := Vector2.ZERO       ## 燕子的頭：左右、上下
var _look_v := Vector2.ZERO
var _sway := Vector3.ZERO
var _sway_v := Vector3.ZERO
var _glance := 0.0
var _rest := Vector2.ZERO
var _sign := ""                 ## 正在比的手勢
var _sign_t := 0.0
var _sign_dir := Vector3.FORWARD
var _hand := AT_REST
var _upper: MeshInstance3D
var _fore: MeshInstance3D
var _hands := {}
var _my_fist: Node3D
var _my_seat: MeshInstance3D
var _gunner: MeshInstance3D


## 座艙全部零件共用的材質；警示燈和熱焰彈的光也寫在這裡
static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/cockpit.gdshader")
		_mat.set_shader_parameter("noise", World.ground_noise())
	return _mat


func _init() -> void:
	name = "Back"
	_part(self, "cabin")
	_body.position = NECK
	_part(_body, "torso")
	_head.position = Vector3(0, 0.03, 0)
	_part(_head, "helmet")
	_body.add_child(_head)
	add_child(_body)
	_upper = _part(_body, "upper")
	_fore = _part(_body, "fore")
	for k: String in ["fist", "thumb", "point", "open"]:
		_hands[k] = _part(_body, "hand_" + k)
		_hands[k].hide()
	_my_fist = _part(self, "my_fist")
	_my_fist.hide()
	_my_seat = _part(self, "my_seat")
	_gunner = _part(self, "gunner")
	_gunner.hide()
	var glass := _part(self, "glass")
	glass.sorting_offset = 50.0


static func _part(parent: Node3D, id: String) -> MeshInstance3D:
	if not _meshes.has(id):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_uv(Vector2.ZERO)
		match id:
			"cabin": _cabin(st)
			"helmet": _helmet(st)
			"torso": _torso(st)
			"upper", "fore": UnitMesh._rod(st, Vector3.ZERO, Vector3.FORWARD, 0.062 if id == "upper" else 0.052, SUIT.darkened(0.08) if id == "upper" else SUIT, 10)
			"hand_fist", "hand_thumb", "hand_point", "hand_open": _glove(st, id.trim_prefix("hand_"))
			"my_fist": _own_fist(st)
			"my_seat": _own_seat(st)
			"gunner": _gunner_post(st)
			"glass": _shell(st, Color.WHITE)
		st.generate_normals()
		var mesh := st.commit()
		if id == "glass":
			var m := ShaderMaterial.new()
			m.shader = load("res://shaders/canopy_glass.gdshader")
			m.set_shader_parameter("noise", World.ground_noise())
			mesh.surface_set_material(0, m)
		else:
			mesh.surface_set_material(0, material())
		_meshes[id] = mesh
	var mi := MeshInstance3D.new()
	mi.mesh = _meshes[id]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## 每幀呼叫。at 是燕子正在看的方向（機體座標，零 = 沒有特定目標），g 是機體座標的過載（1 = 平飛）
func animate(at: Vector3, g: Vector3, dt: float) -> void:
	dt = minf(dt, 0.05)
	_glance -= dt
	if _glance <= 0.0:      # 沒事也會掃視儀表和左右天空
		_glance = randf_range(0.7, 2.4)
		_rest = [Vector2(0, -0.08), Vector2(0.75, 0.1), Vector2(-0.75, 0.1), Vector2(0.2, -0.38), Vector2(-0.25, -0.35), Vector2(0, 0.3)][randi() % 6]
	var want := _rest
	if at.length_squared() > 0.01:
		var d := at.normalized()
		want = Vector2(clampf(atan2(-d.x, -d.z), -1.55, 1.55), clampf(asin(clampf(d.y, -1.0, 1.0)), -0.45, 0.95))
	_look_v += ((want - _look) * 130.0 - _look_v * 20.0) * dt
	_look += _look_v * dt
	# 過載把人往椅子裡壓、往側邊甩；彈簧收回來
	var push := Vector3(clampf(-g.x * 0.014, -0.06, 0.06), clampf(-(g.y - 1.0) * 0.0062, -0.055, 0.025), clampf(g.z * 0.012, -0.05, 0.05))
	_sway_v += ((push - _sway) * 160.0 - _sway_v * 15.0) * dt
	_sway += _sway_v * dt
	_body.position = NECK + _sway
	_body.rotation = Vector3(-_sway.z * 1.6, _look.x * 0.16, -_sway.x * 2.6)
	_head.rotation = Vector3(_look.y + _sway.y * 2.2, _look.x * 0.84, -_sway.x * 2.0)
	_act(dt)


## 燕子對後座比手勢。kind： fist 伸拳等著、bump 碰拳、rear 拇指往後比、point 指向 dir（機體座標）、flare 握拳張開、nod、shake、fist 碰拳
func gesture(kind: String, dir := Vector3.FORWARD) -> void:
	_sign = kind
	_sign_t = 0.0
	_sign_dir = dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD


## 玩家轉身往後看：自己的椅背不擋視線，改成握住砲塔控制握把
func face_back(on: bool) -> void:
	_my_seat.visible = not on
	_gunner.visible = on


func _act(dt: float) -> void:
	_sign_t += dt
	var t := _sign_t
	var long := 3.3 if _sign == "fist" else GESTURE      # 伸拳等人碰，要停久一點
	var on := _sign != "" and t < long
	var k := smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(long - 0.28, long, t)) if on else 0.0
	var goal := AT_REST
	var aim := Vector3.FORWARD
	var up := Vector3.UP
	var pose := "fist"
	var wave := sin((t - 0.2) * TAU * 1.9)
	match _sign if on else "":
		"rear":      # 手舉在頭盔右側，拇指朝後用力比兩下
			goal = Vector3(0.3, 0.27, 0.06 + maxf(wave, -0.3) * 0.09)
			aim = Vector3(-0.12, 0.8, 0.6 + maxf(wave, -0.4) * 0.35).normalized()      # 斜向後上，從後座看得到整根拇指
			up = Vector3.BACK
			pose = "thumb"
			_head.rotation.y = lerpf(_head.rotation.y, -1.15, k)
		"point":      # 手臂伸向那個方向，手指對準
			aim = (_sign_dir * Vector3(1.7, 1.7, 0.8) + Vector3(0, 0.62, 0)).normalized()      # 誇張一點，正前方的目標才不會只剩一個點
			goal = Vector3(0.24, 0.25, 0.0) + aim * (0.13 + 0.05 * wave)
			pose = "point"
			_head.rotation.y = lerpf(_head.rotation.y, clampf(atan2(-_sign_dir.x, -_sign_dir.z), -1.4, 1.4), k)
		"flare":      # 握拳、張開、再握拳、再張開
			goal = Vector3(0.315, 0.29, 0.04)
			aim = Vector3.UP
			up = Vector3.BACK
			pose = "open" if fmod(t, 0.62) > 0.3 else "fist"
			if pose == "open":
				goal.y += 0.03
		"fist", "bump":      # 拳頭往後伸，停在玩家面前等著碰；bump 是真的碰上
			goal = Vector3(0.235, 0.215, 0.4)
			if _sign == "fist":      # 等待時輕輕往前遞
				goal.z += maxf(sin(t * TAU * 0.9), 0.0) * 0.035
			else:
				goal.z -= exp(-absf(t - 0.42) * 14.0) * 0.03
			aim = Vector3.BACK
			_head.rotation.y = lerpf(_head.rotation.y, -0.95, k)
			_body.rotation.y = lerpf(_body.rotation.y, -0.35, k)
		"nod":
			_head.rotation.x += sin(t * TAU * 1.7) * 0.42 * k
			_body.rotation.x += sin(t * TAU * 1.7) * 0.05 * k
			goal = AT_REST
			k = 0.0
		"shake":
			_head.rotation.y = lerpf(_head.rotation.y, 0.0, k) + sin(t * TAU * 2.0) * 0.62 * k
			k = 0.0
	_hand = _hand.lerp(AT_REST.lerp(goal, k), 1.0 - exp(-26.0 * dt))
	# 兩節手臂：由肩膀和手的位置反推手肘
	var reach := _hand - SHOULDER
	var d := clampf(reach.length(), 0.08, 0.6)
	var mid := SHOULDER + reach * 0.5
	var bend := sqrt(maxf(0.31 * 0.31 - d * d * 0.25, 0.0))
	var out := (Vector3(0.9, -0.55, 0.1) - reach.normalized() * Vector3(0.9, -0.55, 0.1).dot(reach.normalized())).normalized()
	var elbow := mid + out * bend
	_bone(_upper, SHOULDER, elbow)
	_bone(_fore, elbow, _hand)
	var show := pose if k > 0.3 else "fist"
	for id: String in _hands:
		_hands[id].visible = id == show
	var h: MeshInstance3D = _hands[show]
	var rest := Basis.looking_at(Vector3.FORWARD)
	if absf(aim.dot(up)) > 0.97:
		up = Vector3.BACK
	h.transform = Transform3D(Basis(rest.get_rotation_quaternion().slerp(Basis.looking_at(aim, up).get_rotation_quaternion(), k)).scaled(Vector3.ONE * lerpf(1.0, 1.3, k)), _hand)
	# 碰拳：玩家的拳頭迎上去，碰到時輕輕一彈
	_my_fist.visible = on and _sign == "bump"
	if _my_fist.visible:
		var meet := smoothstep(0.0, 0.38, t) * (1.0 - smoothstep(0.95, 1.4, t))
		var hit := exp(-absf(t - 0.42) * 16.0) * 0.02
		_my_fist.position = Vector3(0.33, 0.95, -2.1).lerp(_body.transform * _hand + Vector3(0.02, -0.005, 0.155 + hit), meet)


## 把單位長度的骨頭擺到兩點之間
static func _bone(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var v := b - a
	var turn := Basis.looking_at(v.normalized(), Vector3.RIGHT if absf(v.normalized().y) > 0.95 else Vector3.UP)
	mi.transform = Transform3D(turn * Basis.from_scale(Vector3(1, 1, v.length())), a)


# ---------------------------------------------------------------- 模型

static func _box(st: SurfaceTool, c: Vector3, size: Vector3, col: Color) -> void:
	PlaneMeshBuilder._box(st, c, size, col)


static func _slab(st: SurfaceTool, c: Vector3, turn: Basis, size: Vector3, col: Color) -> void:
	PlaneMeshBuilder._slab(st, c, turn, size, col)


static func _cabin(st: SurfaceTool) -> void:
	st.set_smooth_group(-1)
	_back_panel(st)
	_sides(st)
	_front_cabin(st)
	_frames(st)
	_mirrors(st)


## 後座儀表：左雷達、中央導引莢艙、右地圖，上方遮光罩
static func _back_panel(st: SurfaceTool) -> void:
	var face := Basis(Vector3.RIGHT, -0.42)
	var mid := Vector3(0, 0.925, -2.6)
	_slab(st, mid, face, Vector3(0.96, 0.36, 0.06), PANEL)
	for s: float in [-1.0, 1.0]:
		var c := mid + face * Vector3(s * 0.315, 0.015, 0.036)
		_slab(st, c, face, Vector3(0.272, 0.272, 0.024), DARK)
		PlaneMeshBuilder._screen(st, c + face * Vector3(0, 0, 0.0135), face, 0.218, 0.218, 0 if s < 0.0 else 2)
		for k in 5:
			var off := (k - 2) * 0.044
			for q: Vector3 in [Vector3(off, 0.1225, 0.014), Vector3(off, -0.1225, 0.014), Vector3(0.1225, off, 0.014), Vector3(-0.1225, off, 0.014)]:
				_slab(st, c + face * q, face, Vector3(0.02, 0.012, 0.01) if absf(q.y) > 0.12 else Vector3(0.012, 0.02, 0.01), Color(0.4, 0.43, 0.43, 0.5))
	var c := mid + face * Vector3(0, 0.03, 0.04)
	_slab(st, c, face, Vector3(0.325, 0.252, 0.03), DARK)
	PlaneMeshBuilder._screen(st, c + face * Vector3(0, 0, 0.0165), face, 0.29, 0.215, 7)
	for k in 7:      # 中央螢幕下方的警示燈列
		_slab(st, mid + face * Vector3((k - 3) * 0.042, -0.128, 0.034), face, Vector3(0.034, 0.022, 0.01), [LAMP, AMBER, LAMP, RED, LAMP, AMBER, LAMP][k])
	for k in 9:      # 一整排開關
		_slab(st, mid + face * Vector3((k - 4) * 0.033, -0.16, 0.042), face * Basis(Vector3.RIGHT, 0.5 if k % 3 else -0.5), Vector3(0.008, 0.008, 0.032), Color(0.55, 0.57, 0.57))
	# 遮光罩，中間低一點好讓視線越過去看前座
	for i in 10:
		var a0 := lerpf(-1.0, 1.0, i / 10.0)
		var a1 := lerpf(-1.0, 1.0, (i + 1) / 10.0)
		var y0 := 1.1 - a0 * a0 * 0.05
		var y1 := 1.1 - a1 * a1 * 0.05
		var p := [Vector3(a0 * 0.5, y0, -2.5), Vector3(a1 * 0.5, y1, -2.5), Vector3(a1 * 0.46, y1 + 0.005, -2.83), Vector3(a0 * 0.46, y0 + 0.005, -2.83)]
		PlaneMeshBuilder._quad(st, p[0], p[1], p[2], p[3], DARK)
		PlaneMeshBuilder._quad(st, p[0], p[0] - Vector3(0, 0.035, 0.012), p[1] - Vector3(0, 0.035, 0.012), p[1], FRAME.darkened(0.35))
	_box(st, Vector3(0, 0.86, -2.72), Vector3(0.94, 0.42, 0.1), DARK)


## 兩側：控制桿、握把、面板、扶手
static func _sides(st: SurfaceTool) -> void:
	for s: float in [-1.0, 1.0]:
		_box(st, Vector3(s * 0.43, 0.8, -1.9), Vector3(0.22, 0.14, 1.3), PANEL)
		for k in 5:
			_box(st, Vector3(s * 0.43, 0.876, -2.32 + k * 0.215), Vector3(0.19, 0.012, 0.18), DARK)
			for j in 6:
				var at := Vector3(s * 0.43 + (j % 3 - 1) * 0.056, 0.89, -2.36 + k * 0.215 + (j / 3) * 0.078)
				if (k + j) % 5 == 0:      # 旋鈕
					_box(st, at, Vector3(0.034, 0.03, 0.034), Color(0.3, 0.315, 0.32))
				else:
					_box(st, at, Vector3(0.028, 0.02, 0.026), LAMP if (j + k) % 4 == 0 else (AMBER if (j * 3 + k) % 11 == 0 else Color(0.33, 0.35, 0.36, 0.5)))
		_box(st, Vector3(s * 0.555, 1.0, -2.3), Vector3(0.05, 0.05, 3.2), FRAME)      # 艙罩下緣的導軌
		_box(st, Vector3(s * 0.575, 0.88, -2.3), Vector3(0.03, 0.22, 3.2), FRAME.darkened(0.4))
		for k in 7:      # 罩緣的鎖扣
			_box(st, Vector3(s * 0.535, 1.0, -3.6 + k * 0.38), Vector3(0.02, 0.034, 0.05), FRAME.lightened(0.15))
		# 手控器：武器官左右手各握一支
		var foot := Vector3(s * 0.27, 0.8, -2.28)
		_slab(st, foot, Basis.IDENTITY, Vector3(0.1, 0.08, 0.12), DARK)
		for k in 4:      # 防塵套
			_slab(st, foot + Vector3(0, 0.05 + k * 0.014, 0), Basis(Vector3.UP, k * 0.3), Vector3(0.075 - k * 0.01, 0.014, 0.075 - k * 0.01), DARK.lightened(0.05 * (k % 2)))
		var grip := Basis(Vector3.BACK, -s * 0.14) * Basis(Vector3.RIGHT, -0.22)
		_slab(st, foot + Vector3(0, 0.15, 0.015), grip, Vector3(0.042, 0.14, 0.05), DARK.lightened(0.04))
		_slab(st, foot + Vector3(0, 0.228, 0.0), grip, Vector3(0.062, 0.05, 0.078), FRAME.darkened(0.35))
		_slab(st, foot + Vector3(s * 0.012, 0.258, 0.012), grip, Vector3(0.018, 0.014, 0.018), RED)
		_slab(st, foot + Vector3(-s * 0.016, 0.256, -0.01), grip, Vector3(0.016, 0.012, 0.022), Color(0.6, 0.62, 0.62))
		_slab(st, foot + Vector3(0, 0.2, -0.036), grip, Vector3(0.018, 0.034, 0.014), FRAME)
		# 罩框上的拉把
		for k: float in [-0.05, 0.05]:
			_box(st, Vector3(s * 0.495, 1.2, -2.66 + k), Vector3(0.05, 0.014, 0.014), FRAME)
		_box(st, Vector3(s * 0.474, 1.2, -2.66), Vector3(0.016, 0.02, 0.12), Color(0.72, 0.58, 0.14))
	_box(st, Vector3(0, 0.845, -1.95), Vector3(0.66, 0.02, 1.3), Color(0.06, 0.064, 0.068))      # 地板
	_limbs(st)
	# 膝板：夾著地圖與手寫目標
	_slab(st, Vector3(-0.14, 1.05, -2.02), Basis(Vector3.UP, 0.1) * Basis(Vector3.RIGHT, 0.06), Vector3(0.13, 0.012, 0.18), Color(0.5, 0.48, 0.4))


## 玩家自己的手腳：大腿、前臂、握住手控器的手套
static func _limbs(st: SurfaceTool) -> void:
	for s: float in [-1.0, 1.0]:
		UnitMesh._rod(st, Vector3(s * 0.11, 0.93, -1.55), Vector3(s * 0.14, 0.955, -2.2), 0.085, SUIT, 12)
		UnitMesh._rod(st, Vector3(s * 0.14, 0.955, -2.2), Vector3(s * 0.14, 0.72, -2.45), 0.07, SUIT.darkened(0.15), 10)
		st.set_smooth_group(-1)
		_slab(st, Vector3(s * 0.145, 1.03, -2.0), Basis(Vector3.RIGHT, 0.04), Vector3(0.11, 0.016, 0.16), SUIT.darkened(0.3))      # 大腿口袋
		var wrist := Vector3(s * 0.315, 0.99, -2.17)
		UnitMesh._rod(st, Vector3(s * 0.43, 1.02, -1.66), wrist, 0.05, SUIT, 12)
		UnitMesh._rod(st, wrist.lerp(Vector3(s * 0.43, 1.02, -1.66), 0.18), wrist, 0.056, SUIT.darkened(0.25), 12)
		st.set_smooth_group(-1)
		var glove := Color(0.13, 0.135, 0.14)
		var turn := Basis(Vector3.UP, s * 0.5) * Basis(Vector3.RIGHT, 0.18)
		_slab(st, Vector3(s * 0.292, 0.975, -2.245), turn, Vector3(0.078, 0.062, 0.1), glove)
		for k in 4:      # 手指扣著握把
			_slab(st, Vector3(s * (0.268 + 0.0 * k), 0.992 - k * 0.021, -2.318), turn, Vector3(0.07, 0.018, 0.044), glove.lightened(0.04 * (k % 2)))
		_slab(st, Vector3(s * 0.246, 1.022, -2.262), Basis(Vector3.UP, s * 0.9), Vector3(0.026, 0.024, 0.07), glove.lightened(0.05))      # 拇指


## 前座：椅背、滑軌、頭枕、拉環，再過去是前座儀表的背影
static func _front_cabin(st: SurfaceTool) -> void:
	var lean := Basis(Vector3.RIGHT, 0.1)
	_slab(st, Vector3(0, 0.84 - LOW, -2.97), lean, Vector3(0.4, 0.54, 0.1), Color(0.17, 0.185, 0.16))
	_slab(st, Vector3(0, 1.145 - LOW, -2.955), lean, Vector3(0.25, 0.13, 0.09), Color(0.23, 0.185, 0.14))
	for s: float in [-1.0, 1.0]:
		_slab(st, Vector3(s * 0.155, 1.0 - LOW, -2.9), lean, Vector3(0.045, 0.52, 0.07), DARK)
		_slab(st, Vector3(s * 0.155, 1.24 - LOW, -2.885), lean, Vector3(0.06, 0.05, 0.085), FRAME)
		for k in 3:
			_slab(st, Vector3(s * 0.155, 1.05 + k * 0.06 - LOW, -2.858), lean, Vector3(0.03, 0.012, 0.008), FRAME.lightened(0.1))
		_box(st, Vector3(s * 0.06, 1.222 - LOW, -2.95), Vector3(0.075, 0.022, 0.03), Color(0.74, 0.6, 0.12))      # 彈射拉環
		_box(st, Vector3(s * 0.45, 0.72, -3.5), Vector3(0.22, 0.12, 1.2), PANEL)
	_slab(st, Vector3(0, 1.11 - LOW, -2.902), lean, Vector3(0.2, 0.06, 0.012), Color(0.55, 0.5, 0.2))      # 救生傘標籤
	_slab(st, Vector3(0, 1.0 - LOW, -2.912), lean, Vector3(0.14, 0.1, 0.02), DARK)
	# 前座遮光罩與抬頭顯示器框
	for i in 8:
		var a0 := lerpf(-1.0, 1.0, i / 8.0)
		var a1 := lerpf(-1.0, 1.0, (i + 1) / 8.0)
		var y0 := 1.0 - a0 * a0 * 0.1
		var y1 := 1.0 - a1 * a1 * 0.1
		PlaneMeshBuilder._quad(st, Vector3(a0 * 0.52, y0, -4.05), Vector3(a1 * 0.52, y1, -4.05), Vector3(a1 * 0.4, y1 - 0.05, -4.85), Vector3(a0 * 0.4, y0 - 0.05, -4.85), DARK)
		PlaneMeshBuilder._quad(st, Vector3(a0 * 0.52, y0, -4.05), Vector3(a0 * 0.52, 0.6, -4.1), Vector3(a1 * 0.52, 0.6, -4.1), Vector3(a1 * 0.52, y1, -4.05), PANEL)
	for s: float in [-1.0, 1.0]:
		_slab(st, Vector3(s * 0.115, 1.1, -4.42), Basis(Vector3.RIGHT, 0.5), Vector3(0.012, 0.22, 0.014), FRAME)
		PlaneMeshBuilder._screen(st, Vector3(s * 0.33, 0.86, -4.07), Basis.IDENTITY, 0.2, 0.2, 0 if s < 0.0 else 2)


## 罩框：前擋風、兩座之間、後座後方，三道弧
static func _frames(st: SurfaceTool) -> void:
	for arch: Array in [[-4.3, 0.5, 0.93, 0.27, 0.02], [-2.7, 0.545, 0.97, 0.74, 0.019], [-1.28, 0.52, 0.97, 0.62, 0.034]]:
		var prev := Vector3.ZERO
		var prev_out := Vector3.ZERO
		for k in 29:
			var a := PI * k / 28.0
			var p := Vector3(cos(a) * float(arch[1]), float(arch[2]) + sin(a) * float(arch[3]), arch[0])
			var out := Vector3(cos(a), sin(a), 0) * float(arch[4])
			if k > 0:
				var z := Vector3(0, 0, float(arch[4]) * 1.1)
				PlaneMeshBuilder._quad(st, prev - z, p - z, p + z, prev + z, FRAME.darkened(0.25))
				PlaneMeshBuilder._quad(st, prev + z, p + z, p + out, prev + prev_out, FRAME)
				PlaneMeshBuilder._quad(st, prev - z, prev + prev_out, p + out, p - z, FRAME)
				if k % 4 == 2:
					_box(st, p.lerp(prev, 0.5) + z * 1.05, Vector3(0.01, 0.01, 0.006), FRAME.lightened(0.25))      # 鉚釘
			prev = p
			prev_out = out
	# 後座後方：隔板、罩後段的設備架，轉身往後看時在視野下緣
	_box(st, Vector3(0, 0.99, -1.1), Vector3(0.9, 0.3, 0.06), DARK)
	_box(st, Vector3(0, 1.0, -0.55), Vector3(0.78, 0.06, 1.05), FRAME.darkened(0.45))
	for b: Array in [[Vector3(-0.22, 1.075, -0.7), Vector3(0.24, 0.1, 0.34), PANEL], [Vector3(0.2, 1.06, -0.62), Vector3(0.28, 0.07, 0.5), FRAME.darkened(0.3)], [Vector3(-0.18, 1.06, -0.25), Vector3(0.3, 0.07, 0.26), DARK], [Vector3(0.22, 1.1, -0.8), Vector3(0.05, 0.03, 0.05), AMBER], [Vector3(-0.28, 1.135, -0.6), Vector3(0.05, 0.02, 0.05), LAMP]]:
		_box(st, b[0], b[1], b[2])
	for s: float in [-1.0, 1.0]:      # 支撐罩子的油壓桿
		UnitMesh._rod(st, Vector3(s * 0.4, 1.02, -1.0), Vector3(s * 0.47, 1.3, -1.26), 0.014, FRAME.lightened(0.2), 6)
		st.set_smooth_group(-1)
	UnitMesh._rod(st, Vector3(-0.05, 1.05, -0.9), Vector3(0.02, 1.05, -0.1), 0.018, Color(0.5, 0.2, 0.1), 6)
	st.set_smooth_group(-1)


## 後視鏡：角度設定成剛好把機尾映進後座的眼睛，畫面由著色器算出天空、地平線和雙垂尾
static func _mirrors(st: SurfaceTool) -> void:
	for m: Array in [[Vector3(-0.36, 1.48, -2.66), 0.19, 0.085], [Vector3(0.36, 1.48, -2.66), 0.19, 0.085], [Vector3(0, 1.665, -2.66), 0.2, 0.06]]:
		var c: Vector3 = m[0]
		var n := (c.direction_to(PlaneMeshBuilder.EYE_BACK) + Vector3(0, 0.02, 1).normalized()).normalized()
		var x := Vector3.UP.cross(n).normalized()
		var turn := Basis(x, n.cross(x), n)
		_slab(st, c - n * 0.014, turn, Vector3(float(m[1]) + 0.022, float(m[2]) + 0.022, 0.024), DARK)
		PlaneMeshBuilder._screen(st, c, turn, m[1], m[2], 6)
		PlaneMeshBuilder._box(st, c + Vector3(signf(c.x) * 0.05, 0.045, -0.03), Vector3(0.02, 0.05, 0.03), FRAME)


## 自己的椅背和頭枕
static func _own_seat(st: SurfaceTool) -> void:
	for s: float in [-1.0, 1.0]:
		_slab(st, Vector3(s * 0.17, 1.14, -1.42), Basis(Vector3.RIGHT, 0.12), Vector3(0.05, 0.7, 0.08), DARK)
	_slab(st, Vector3(0, 1.3, -1.5), Basis(Vector3.RIGHT, 0.12), Vector3(0.27, 0.2, 0.1), Color(0.23, 0.185, 0.14))


## 轉身操作尾砲：隔板上的控制台、雙握把和握著它的手
static func _gunner_post(st: SurfaceTool) -> void:
	st.set_smooth_group(-1)
	_slab(st, Vector3(0, 1.12, -1.24), Basis(Vector3.RIGHT, 0.5), Vector3(0.3, 0.04, 0.14), DARK)
	_slab(st, Vector3(0, 1.145, -1.245), Basis(Vector3.RIGHT, 0.5), Vector3(0.1, 0.02, 0.06), RED)
	UnitMesh._rod(st, Vector3(-0.2, 1.17, -1.3), Vector3(0.2, 1.17, -1.3), 0.016, FRAME, 8)
	for s: float in [-1.0, 1.0]:
		UnitMesh._rod(st, Vector3(s * 0.2, 1.12, -1.3), Vector3(s * 0.2, 1.27, -1.33), 0.022, DARK.lightened(0.05), 8)
		st.set_smooth_group(-1)
		_box(st, Vector3(s * 0.2, 1.275, -1.33), Vector3(0.03, 0.014, 0.03), RED)
		UnitMesh._rod(st, Vector3(s * 0.36, 1.03, -1.72), Vector3(s * 0.235, 1.17, -1.4), 0.048, SUIT, 12)
		st.set_smooth_group(-1)
		var glove := Color(0.13, 0.135, 0.14)
		_slab(st, Vector3(s * 0.215, 1.19, -1.36), Basis(Vector3.UP, -s * 0.3) * Basis(Vector3.RIGHT, -0.3), Vector3(0.07, 0.09, 0.07), glove)
		for k in 4:
			_slab(st, Vector3(s * 0.192, 1.225 - k * 0.023, -1.305), Basis.IDENTITY, Vector3(0.062, 0.019, 0.036), glove.lightened(0.05 * (k % 2)))


## 手套，原點在手腕，-z 是手指方向，+y 是手背
static func _glove(st: SurfaceTool, pose: String) -> void:
	st.set_smooth_group(-1)
	var c := Color(0.3, 0.32, 0.29)      # 比飛行服亮一階，從後座才看得清楚
	var pad := Color(0.17, 0.18, 0.18)
	_slab(st, Vector3(0, 0, -0.045), Basis.IDENTITY, Vector3(0.084, 0.05, 0.085), c)
	_slab(st, Vector3(0, 0.027, -0.045), Basis.IDENTITY, Vector3(0.06, 0.01, 0.055), JADE.darkened(0.3))      # 手背的玉色護片
	UnitMesh._rod(st, Vector3(0, 0, 0.05), Vector3(0, 0, -0.005), 0.047, pad, 12)
	st.set_smooth_group(-1)
	for k in 4:
		var x := (k - 1.5) * 0.022
		if pose == "open":
			var turn := Basis(Vector3.UP, -(k - 1.5) * 0.2)
			_slab(st, Vector3(x, 0, -0.088) + turn * Vector3(0, 0.002, -0.045), turn, Vector3(0.019, 0.02, 0.095), c.lightened(0.06 * (k % 2)))
		elif pose == "point" and k == 1:
			_slab(st, Vector3(x, 0.006, -0.145), Basis.IDENTITY, Vector3(0.022, 0.022, 0.12), c.lightened(0.12))
		else:      # 收進掌心
			_slab(st, Vector3(x, -0.004, -0.095), Basis.IDENTITY, Vector3(0.02, 0.046, 0.03), c.lightened(0.06 * (k % 2)))
			_slab(st, Vector3(x, -0.034, -0.07), Basis.IDENTITY, Vector3(0.02, 0.02, 0.05), pad)
	if pose == "thumb":      # 拇指順著 -z 伸直，其他手指握拳
		_slab(st, Vector3(-0.04, 0.022, -0.135), Basis(Vector3.UP, 0.08), Vector3(0.028, 0.028, 0.12), c.lightened(0.14))
	elif pose == "open":
		_slab(st, Vector3(-0.066, 0, -0.06), Basis(Vector3.UP, 0.8), Vector3(0.024, 0.024, 0.085), c.lightened(0.1))
	else:
		_slab(st, Vector3(-0.03, -0.03, -0.09), Basis(Vector3.UP, -0.9), Vector3(0.024, 0.024, 0.06), c.lightened(0.1))


## 玩家自己的拳頭與前臂，原點在拳面
static func _own_fist(st: SurfaceTool) -> void:
	st.set_smooth_group(-1)
	var glove := Color(0.15, 0.155, 0.16)
	_slab(st, Vector3(0, 0, 0.06), Basis.IDENTITY, Vector3(0.1, 0.062, 0.095), glove)
	for k in 4:
		_slab(st, Vector3((k - 1.5) * 0.025, -0.004, 0.012), Basis.IDENTITY, Vector3(0.023, 0.056, 0.036), glove.lightened(0.05 + 0.04 * (k % 2)))
	UnitMesh._rod(st, Vector3(0, -0.005, 0.1), Vector3(0.06, -0.14, 0.42), 0.055, SUIT, 12)
	UnitMesh._rod(st, Vector3(0, -0.005, 0.1), Vector3(0.012, -0.03, 0.16), 0.06, SUIT.darkened(0.25), 12)


## 尾部機砲塔：固定的座圈與機背蜂群發射口
static func turret_base() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Color(0.17, 0.2, 0.26)
	UnitMesh._lathe(st, TURRET, [[-0.4, 0.44], [-0.1, 0.4], [-0.04, 0.34]], c.darkened(0.25), 18)
	for s: float in [-1.0, 1.0]:      # 蜂群飛彈發射口，兩列小蓋
		UnitMesh._box(st, Vector3(0.44, 0.1, 1.7), Vector3(s * 0.42, 0.86, 1.9), c)
		for k in 6:
			UnitMesh._box(st, Vector3(0.15, 0.03, 0.2), Vector3(s * 0.42 + (k % 2 - 0.5) * 0.2, 0.92, 1.35 + (k / 2) * 0.5), DARK)
	_skin(st, c)
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, UnitMesh.material())
	return mesh


## 翼套上表面的高度，和 PlaneMeshBuilder 夜燕的翼套同一組數字；貼片才會服貼
static func _top(x: float, z: float) -> float:
	var k := clampf((absf(x) - 0.3) / 2.3, 0.0, 1.0)
	var c := clampf(inverse_lerp(lerpf(-5.5, 0.835, k), lerpf(3.6, 2.5, k), z), 0.0, 1.0)
	var th := lerpf(0.0, 0.62, c / 0.1) if c < 0.1 else (lerpf(0.62, 1.0, (c - 0.1) / 0.32) if c < 0.42 else lerpf(1.0, 0.0, (c - 0.42) / 0.58))
	return lerpf(0.14, 0.12, k) + 0.5 * lerpf(0.34, 0.26, k) * th


## 貼著翼面的長條，由前到後分段
static func _patch(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, col: Color, lift := 0.01) -> void:
	st.set_smooth_group(-1)
	var n := maxi(1, int((z1 - z0) / 0.4))
	for i in n:
		var a := lerpf(z0, z1, float(i) / n)
		var b := lerpf(z0, z1, float(i + 1) / n)
		PlaneMeshBuilder._quad(st, Vector3(x0, _top(x0, a) + lift, a), Vector3(x1, _top(x1, a) + lift, a), Vector3(x1, _top(x1, b) + lift, b), Vector3(x0, _top(x0, b) + lift, b), col)


## 探頭和回頭時近看得到的機身表面：罩緣外側、檢修蓋、加油口、渦流片
static func _skin(st: SurfaceTool, c: Color) -> void:
	var line := Color(0.07, 0.08, 0.1)
	var paint := Color(0.5, 0.54, 0.58)
	for s: float in [-1.0, 1.0]:
		# 罩緣外側：蒙皮、密封條、鉚釘、救援標示
		UnitMesh._box(st, Vector3(0.03, 0.36, 3.3), Vector3(s * 0.598, 0.8, -2.3), c)
		UnitMesh._box(st, Vector3(0.036, 0.022, 3.3), Vector3(s * 0.6, 0.985, -2.3), DARK)
		for k in 17:
			for y: float in [0.94, 0.72]:
				UnitMesh._box(st, Vector3(0.008, 0.016, 0.016), Vector3(s * 0.616, y, -3.85 + k * 0.194), paint.darkened(0.25))
		for k in 3:
			UnitMesh._box(st, Vector3(0.006, 0.012, 0.3 - k * 0.07), Vector3(s * 0.616, 0.87 - k * 0.03, -1.55), paint)
		for k in 2:      # 黃黑警示條
			UnitMesh._box(st, Vector3(0.006, 0.05, 0.05), Vector3(s * 0.616, 0.84, -2.9 + k * 0.1), Color(0.72, 0.56, 0.12))
		UnitMesh._box(st, Vector3(0.02, 0.07, 0.16), Vector3(s * 0.612, 0.83, -2.1), c.darkened(0.3))      # 外部開艙把手
		UnitMesh._box(st, Vector3(0.024, 0.016, 0.1), Vector3(s * 0.62, 0.83, -2.1), paint)
		# 檢修蓋：細縫框與四角螺絲
		for q: Array in [[1.36, 1.72, -0.95, -0.25], [1.4, 1.95, 0.35, 1.0], [0.74, 1.0, -2.45, -2.05]]:
			for e: Array in [[q[0], q[1], q[2], q[2] + 0.014], [q[0], q[1], q[3] - 0.014, q[3]], [q[0], q[0] + 0.014, q[2], q[3]], [q[1] - 0.014, q[1], q[2], q[3]]]:
				_patch(st, s * float(e[0]), s * float(e[1]), e[2], e[3], line, 0.012)
			for x: float in [float(q[0]) + 0.05, float(q[1]) - 0.05]:
				for z: float in [float(q[2]) + 0.05, float(q[3]) - 0.05]:
					_patch(st, s * (x - 0.01), s * (x + 0.01), z - 0.01, z + 0.01, paint.darkened(0.2), 0.014)
		_patch(st, s * 1.8, s * 1.86, -0.55, 0.05, Color(0.16, 0.3, 0.26, 0.5), 0.014)      # 編隊燈
		for k in 5:      # 翼套前緣的渦流片
			var at := Vector3(s * (0.74 + k * 0.06), 0, -3.35 + k * 0.17)
			at.y = _top(at.x, at.z) + 0.025
			UnitMesh._box(st, Vector3(0.012, 0.06, 0.13), at, c.lightened(0.12))
	UnitMesh._lathe(st, Vector3(1.15, _top(1.15, -1.75) + 0.005, -1.75), [[0.0, 0.1], [0.016, 0.095]], Color(0.42, 0.13, 0.1), 14)      # 空中加油口
	UnitMesh._lathe(st, Vector3(1.15, _top(1.15, -1.75) + 0.012, -1.75), [[0.012, 0.062], [0.018, 0.058]], paint.darkened(0.4), 14)


## 會轉的砲塔頭，-z 是射擊方向。砲管頂點 alpha 0.5，由 glow 控制發紅
static func turret_gun() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Color(0.21, 0.245, 0.31)
	PlaneMeshBuilder._loft(st, 0.0, 0.05, [[-0.44, 0.02, 0.02, 0.02, 2.0], [-0.4, 0.17, 0.07, 0.12, 2.6], [-0.2, 0.25, 0.12, 0.16, 2.6], [0.12, 0.27, 0.13, 0.16, 2.6], [0.4, 0.17, 0.09, 0.12, 2.4], [0.46, 0.02, 0.02, 0.02, 2.0]], c, 18)
	for s: float in [-1.0, 1.0]:
		UnitMesh._rod(st, Vector3(s * 0.15, 0.08, -0.2), Vector3(s * 0.15, 0.08, -0.75), 0.075, DARK, 10)
		UnitMesh._rod(st, Vector3(s * 0.15, 0.08, -0.7), Vector3(s * 0.15, 0.08, -1.75), 0.042, Color(0.17, 0.06, 0.04, 0.5), 10)
		UnitMesh._rod(st, Vector3(s * 0.15, 0.08, -1.68), Vector3(s * 0.15, 0.08, -1.86), 0.06, DARK, 10)
	UnitMesh._box(st, Vector3(0.1, 0.05, 0.14), Vector3(0, 0.19, -0.1), DARK)
	UnitMesh._box(st, Vector3(0.06, 0.03, 0.02), Vector3(0, 0.19, -0.18), Color(0.9, 0.2, 0.12))
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, UnitMesh.material())
	return mesh


## 燕子的頭盔，原點在脖子。深夜藍灰的殼、一道玉色細線、後腦的夜視鏡座
static func _helmet(st: SurfaceTool) -> void:
	var up := 0.135
	PlaneMeshBuilder._loft(st, 0.0, up, [[-0.175, 0.07, 0.075, 0.06, 2.0], [-0.155, 0.112, 0.118, 0.095, 2.1], [-0.1, 0.142, 0.152, 0.13, 2.1], [0.0, 0.153, 0.168, 0.14, 2.1],
		[0.08, 0.144, 0.155, 0.13, 2.1], [0.14, 0.112, 0.118, 0.105, 2.0], [0.172, 0.05, 0.055, 0.05, 2.0], [0.176, 0.002, 0.002, 0.002, 2.0]], SHELL, 24)
	PlaneMeshBuilder._loft(st, 0.0, up, [[-0.19, 0.03, 0.03, 0.05, 2.1], [-0.172, 0.108, 0.085, 0.07, 2.1], [-0.155, 0.126, 0.108, 0.085, 2.1], [-0.1, 0.153, 0.125, 0.09, 2.1], [-0.04, 0.16, 0.118, 0.08, 2.1], [-0.036, 0.15, 0.1, 0.07, 2.1]], Color(0.04, 0.1, 0.1), 24)      # 遮陽鏡，包到兩側
	st.set_smooth_group(-1)
	for i in 14:      # 從額頭繞到後腦的細線
		var a0 := lerpf(-0.5, PI * 0.86, i / 14.0)
		var a1 := lerpf(-0.5, PI * 0.86, (i + 1) / 14.0)
		var p0 := Vector3(0, up + 0.171 * sin(a0 * 0.92 + 0.35), -0.177 * cos(a0 * 0.92 + 0.35))
		var p1 := Vector3(0, up + 0.171 * sin(a1 * 0.92 + 0.35), -0.177 * cos(a1 * 0.92 + 0.35))
		PlaneMeshBuilder._quad(st, p0 - Vector3.RIGHT * 0.007, p1 - Vector3.RIGHT * 0.007, p1 + Vector3.RIGHT * 0.007, p0 + Vector3.RIGHT * 0.007, JADE)
	for s: float in [-1.0, 1.0]:
		for r: Array in [[0.11, 0.163, 0.056, SHELL.darkened(0.25)], [0.12, 0.17, 0.04, SHELL.lightened(0.08)], [0.12, 0.174, 0.016, JADE.darkened(0.35)]]:      # 耳罩
			UnitMesh._rod(st, Vector3(s * float(r[0]), up - 0.03, 0.01), Vector3(s * float(r[1]), up - 0.03, 0.01), r[2], r[3], 16)
		st.set_smooth_group(-1)
		# 後腦的燕尾記號
		PlaneMeshBuilder._tri(st, Vector3(s * 0.004, up + 0.035, 0.179), Vector3(s * 0.062, up + 0.07, 0.166), Vector3(s * 0.012, up + 0.06, 0.18), JADE)
		PlaneMeshBuilder._tri(st, Vector3(0, up + 0.05, 0.18), Vector3(s * 0.026, up - 0.02, 0.18), Vector3(s * 0.004, up + 0.015, 0.181), JADE)
	_slab(st, Vector3(0, up - 0.09, 0.14), Basis(Vector3.RIGHT, 0.35), Vector3(0.13, 0.05, 0.03), DARK)
	PlaneMeshBuilder._loft(st, 0.0, up - 0.075, [[-0.24, 0.03, 0.03, 0.04, 2.0], [-0.21, 0.055, 0.05, 0.06, 2.2], [-0.13, 0.075, 0.05, 0.075, 2.3]], Color(0.12, 0.13, 0.14), 12)      # 氧氣面罩
	PlaneMeshBuilder._loft(st, 0.0, 0.0, [[-0.075, 0.07, 0.06, 0.07, 2.0], [0.075, 0.075, 0.06, 0.07, 2.0]], DARK, 12)


## 肩膀、手臂、背帶，原點在脖子
static func _torso(st: SurfaceTool) -> void:
	PlaneMeshBuilder._loft(st, 0.0, -0.2, [[-0.16, 0.05, 0.05, 0.2, 2.2], [-0.13, 0.2, 0.15, 0.25, 2.6], [0.0, 0.275, 0.17, 0.3, 2.6], [0.12, 0.25, 0.15, 0.3, 2.6], [0.15, 0.1, 0.05, 0.2, 2.2]], SUIT, 20)
	st.set_smooth_group(-1)
	for s: float in [-1.0, 1.0]:
		var shoulder := Vector3(s * 0.25, -0.16, 0.0)
		var elbow := Vector3(s * 0.36, -0.36, -0.14)
		var hand := Vector3(s * 0.41, -0.27, -0.46)
		if s < 0.0:      # 右手另外做，會比手勢
			UnitMesh._rod(st, shoulder, elbow, 0.062, SUIT.darkened(0.08), 9)
			UnitMesh._rod(st, elbow, hand, 0.05, SUIT, 9)
			st.set_smooth_group(-1)
			_slab(st, hand, Basis.IDENTITY, Vector3(0.075, 0.07, 0.1), DARK.lightened(0.1))
		_slab(st, Vector3(s * 0.095, -0.03, 0.06), Basis(Vector3.BACK, -s * 0.5) * Basis(Vector3.RIGHT, -0.5), Vector3(0.045, 0.02, 0.2), Color(0.42, 0.4, 0.28))      # 背帶
		_slab(st, Vector3(s * 0.235, -0.085, 0.0), Basis(Vector3.BACK, -s * 0.5), Vector3(0.09, 0.012, 0.075), JADE.darkened(0.45))      # 臂章


## 雙座座艙罩的外殼；外觀用不透明版，第一人稱用極淡的玻璃
static func _shell(st: SurfaceTool, col: Color) -> void:
	PlaneMeshBuilder._loft(st, 0.0, 0.42, [[-5.75, 0.02, 0.02, 0.02, 2.0], [-5.3, 0.3, 0.34, 0.1, 2.0], [-4.6, 0.46, 0.7, 0.1, 2.0], [-3.7, 0.54, 1.04, 0.1, 2.0], [-2.9, 0.565, 1.27, 0.1, 2.0],
		[-2.0, 0.565, 1.34, 0.1, 2.0], [-1.1, 0.5, 1.17, 0.1, 2.0], [-0.1, 0.4, 0.76, 0.1, 2.0], [1.2, 0.2, 0.48, 0.1, 2.0]], col, 24)


## 從外面看的雙座座艙罩：兩面表面，深色鍍膜玻璃與三道框
static func canopy() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_shell(st, Color.WHITE)
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, PlaneMeshBuilder.build_canopy().surface_get_material(0))
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f: Array in [[-4.66, 0.475, 0.72], [-2.76, 0.573, 1.3], [-1.16, 0.518, 1.2]]:
		PlaneMeshBuilder._loft(st, 0.0, 0.42, [[float(f[0]) - 0.055, f[1], float(f[2]) - 0.005, 0.1, 2.0], [float(f[0]) + 0.055, float(f[1]) + 0.004, float(f[2]) + 0.01, 0.1, 2.0]], Color(0.25, 0.27, 0.29), 24)
	st.generate_normals()
	st.commit(mesh)
	mesh.surface_set_material(1, PlaneMeshBuilder._plain())
	return mesh
