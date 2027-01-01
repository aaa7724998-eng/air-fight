class_name PlaneMeshBuilder
extends RefCounted
## 用程式產生原創噴射戰機，機頭朝 -Z，長度約 16。

## 頂點色 alpha 告訴塗裝著色器這是哪種表面
const PAINT := Color(1, 1, 1, 1)
const METAL := Color(0.3, 0.29, 0.28, 0.2)
const DARK := Color(0.07, 0.07, 0.08, 0.2)
const NOZZLES := [Vector3(-0.95, -0.15, 8.1), Vector3(0.95, -0.15, 8.1)]   ## 尾焰位置
const RING := 18

## ACE 隊員的專長機體，數值和 Fighter.Job 相同
const GUARD := 1           ## 雨傘：寬厚的護衛機，兩側大型熱焰彈莢艙
const STRIKER := 2         ## 節拍：細長的搶攻機，鴨翼與粗大噴口
const SNIPER := 3          ## 紙鶴：長翼展狙擊機，機背感測艙與機腹長程彈
const JADE := Color(0.25, 0.75, 0.6, 0.6)
## 中央機身寬高倍率、引擎間距與粗細，依 job
const FRAMES := [[1.0, 1.0, 0.98, 1.0], [1.3, 1.1, 1.24, 1.08], [0.8, 0.94, 0.8, 1.2], [0.96, 1.0, 0.96, 0.94]]

const HAMMER := 4          ## 重錘隊：對地打擊機
const ALBATROSS := 5       ## 信天翁隊：艦載機
## 各國王牌（role = 10 + Fighter.boss）
const SUNDIAL := 11        ## 赫利昂「日晷」：遠距狙擊
const IRON_WINTER := 12    ## 伏洛斯「鐵冬」：重裝甲
const WHITE_QUEEN := 13    ## 薩維亞「白后」：決鬥者
const TRADE_WIND := 14     ## 艾斯塔「信風」：極速
const SHARK := 15          ## 拉岡「獨眼鯊」：海盜
## [底色, 迷彩副色, 機腹, 記號色, 尾尖識別色, 翼尖位置, 翼尖尾跡色]
const BOSSES := {
	SUNDIAL: [Color(0.55, 0.52, 0.45), Color(0.5, 0.47, 0.41), Color(0.62, 0.61, 0.57), Color(0.24, 0.17, 0.1), Color(0.72, 0.52, 0.22), Vector3(7.7, 0.15, 3.9), Color(0.95, 0.85, 0.6)],
	IRON_WINTER: [Color(0.31, 0.33, 0.35), Color(0.25, 0.27, 0.29), Color(0.36, 0.38, 0.4), Color(0.8, 0.86, 0.9), Color(0.5, 0.13, 0.11), Vector3(5.6, -0.1, 3.2), Color(0.8, 0.9, 1.0)],
	WHITE_QUEEN: [Color(0.78, 0.76, 0.71), Color(0.74, 0.72, 0.675), Color(0.7, 0.69, 0.665), Color(0.62, 0.45, 0.16), Color(0.62, 0.45, 0.16), Vector3(6.35, 1.95, 6.9), Color(1.0, 0.94, 0.78)],
	TRADE_WIND: [Color(0.3, 0.42, 0.42), Color(0.27, 0.385, 0.39), Color(0.5, 0.58, 0.58), Color(0.72, 0.86, 0.82), Color(0.72, 0.86, 0.82), Vector3(4.0, -0.1, 6.3), Color(0.6, 1.0, 0.85)],
	SHARK: [Color(0.225, 0.22, 0.29), Color(0.19, 0.19, 0.25), Color(0.55, 0.55, 0.58), Color(0.035, 0.03, 0.04), Color(0.4, 0.22, 0.5), Vector3(5.8, -1.1, 3.9), Color(0.75, 0.65, 0.95)],
}

## 操縱面種類，寫進頂點的 CUSTOM0.w，由 aircraft.gdshader 依 stick 轉動
enum Ctrl { NONE, AILERON, FLAP, ELEVON, TAIL, CANARD, RUDDER, VTAIL, BRAKE }
const HINGE := 0.74        ## 後緣操縱面的鉸鏈在弦長的這個位置

static var _noise: NoiseTexture2D
static var _stores := {}


## 翼尖位置（機體座標，右側），凝結尾從這裡拉出
static func wingtip(enemy: bool, wind := false, prime := false, sweep := 0.0, role := 0, job := 0) -> Vector3:
	if role in BOSSES:
		return BOSSES[role][5]
	if role:
		return Vector3(6.3, 0.05, 1.6) if role == HAMMER else Vector3(6.6, 0.25, 3.0)
	if wind:
		var w: Array = SWING[0 if prime else 1 + job]
		return wing_pose(1.0, sweep, prime, job) * ((w[3] as Vector3).lerp(w[4], 0.5))
	return Vector3(5.8 if enemy else 6.2, 0, 3.4)


## ACE 隊的可變後掠翼。活動翼以「收成三角形」的姿勢建模，展開時繞樞軸往前轉。
## 順序：夜燕、通用隊員、雨傘、節拍、紙鶴。[樞軸, 展開角度, 前緣根, 前緣尖, 後緣尖, 後緣根, 根部厚度]
const SWING := [
	[Vector3(1.57, 0.0, 1.21), 48.0, Vector3(2.29, 0.12, -0.01), Vector3(4.9, 0.1, 7.15), Vector3(4.35, 0.1, 7.75), Vector3(0.1, 0.12, 1.85), 0.2],
	[Vector3(1.385, 0.0, 0.86), 40.0, Vector3(1.86, 0.12, -0.24), Vector3(4.5, 0.1, 5.4), Vector3(4.1, 0.1, 6.1), Vector3(0.12, 0.12, 1.45), 0.2],
	[Vector3(1.9, 0.0, 1.0), 38.0, Vector3(2.75, 0.12, -0.5), Vector3(6.1, 0.1, 5.3), Vector3(5.5, 0.1, 7.1), Vector3(0.3, 0.12, 2.3), 0.34],
	[Vector3(1.15, 0.0, 1.5), 30.0, Vector3(1.62, 0.12, 0.5), Vector3(3.35, 0.1, 5.2), Vector3(3.0, 0.1, 6.1), Vector3(0.1, 0.12, 2.3), 0.15],
	[Vector3(1.5, 0.0, 0.7), 62.0, Vector3(2.05, 0.12, -0.45), Vector3(5.0, 0.1, 9.3), Vector3(4.55, 0.1, 9.75), Vector3(0.15, 0.12, 1.5), 0.2],
]


static func wing_pose(side: float, sweep: float, prime: bool, job := 0) -> Transform3D:
	var w: Array = SWING[0 if prime else 1 + job]
	var turn := Basis(Vector3.UP, side * deg_to_rad(w[1]) * (1.0 - clampf(sweep, 0.0, 1.0)))
	var at: Vector3 = (w[0] as Vector3) * Vector3(side, 1, 1)
	return Transform3D(turn, at - turn * at)


static func build_wing(side: float, prime: bool, job := 0) -> ArrayMesh:
	var st := _begin()
	var w: Array = SWING[0 if prime else 1 + job]
	var m := Vector3(side, 1, 1)
	_wing(st, (w[2] as Vector3) * m, (w[3] as Vector3) * m, (w[4] as Vector3) * m, (w[5] as Vector3) * m, w[6], 0.07, PAINT, JADE if job == SNIPER else PAINT, 0.95 if job == SNIPER else 1.0, [[0.42, 0.92, Ctrl.AILERON]])
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, _paint(false, true, 0, false, prime))
	return mesh


## 噴口位置，左右各一
static func nozzles(job := 0) -> Array:
	return [Vector3(-float(FRAMES[job][2]) + 0.03, -0.15, 8.1), Vector3(float(FRAMES[job][2]) - 0.03, -0.15, 8.1)] if job else NOZZLES


static func build(enemy: bool, accent: Color, wind := false, shadow := 0, top := false, prime := false, role := 0, job := 0) -> ArrayMesh:
	if role in BOSSES:
		accent = BOSSES[role][4]
	var mark := Color(accent.r, accent.g, accent.b, 0.6)
	var st := _begin()
	# 中央機身剖面： z, 半寬, 上, 下, 方正程度（2 = 橢圓）
	var fr: Array = FRAMES[job]
	var hull := [[-8.6, 0.02, 0.02, 0.02, 2.0], [-8.2, 0.14, 0.12, 0.13, 2.0], [-7.4, 0.31, 0.27, 0.29, 2.0],
		[-6.4, 0.48, 0.41, 0.42, 2.0], [-5.2, 0.62, 0.55, 0.55, 2.1], [-4.0, 0.72, 0.64, 0.64, 2.3],
		[-2.6, 0.8, 0.7, 0.66, 2.4], [-1.2, 0.86, 0.95, 0.66, 2.2], [0.5, 0.85, 0.92, 0.62, 2.2],
		[2.6, 0.8, 0.8, 0.56, 2.2], [5.0, 0.62, 0.56, 0.42, 2.2], [7.0, 0.3, 0.3, 0.24, 2.0], [8.4, 0.08, 0.08, 0.06, 2.0]]
	for h: Array in hull:
		h[1] *= fr[0]
		h[3] *= fr[1]
		if job == STRIKER and h[0] < -5.5:      # 針一樣往前伸的機鼻
			h[0] = -5.5 + (float(h[0]) + 5.5) * 1.55
	_loft(st, 0.0, 0.0, hull, PAINT)
	if prime:
		_belly_brakes(st)
	else:
		_brake(st)
	for s: float in [-1.0, 1.0]:
		# 進氣道到引擎艙，由方變圓
		var ex: float = fr[2]
		var er: float = fr[3]
		for part: Array in [[[[-2.5, 0.44, 0.34, 0.52, 7.0], [-1.2, 0.5, 0.4, 0.58, 5.0], [1.0, 0.56, 0.46, 0.58, 3.4], [3.8, 0.6, 0.54, 0.58, 2.5], [6.4, 0.6, 0.58, 0.58, 2.0], [7.2, 0.56, 0.56, 0.56, 2.0]], PAINT],
				[[[-2.52, 0.38, 0.28, 0.46, 7.0], [-2.5, 0.01, 0.01, 0.01, 7.0]], DARK],
				[[[7.1, 0.53, 0.53, 0.53, 2.0], [7.7, 0.54, 0.54, 0.54, 2.0], [8.3, 0.42, 0.42, 0.42, 2.0], [8.28, 0.38, 0.38, 0.38, 2.0], [7.5, 0.4, 0.4, 0.4, 2.0]], METAL],
				[[[7.5, 0.4, 0.4, 0.4, 2.0], [7.49, 0.01, 0.01, 0.01, 2.0]], DARK]]:
			for h: Array in part[0]:
				for k in [1, 2, 3]:
					h[k] *= er
			_loft(st, s * (ex if part[1] == PAINT or float(part[0][0][0]) < 0.0 else ex - 0.03), -0.15, part[0], part[1])
		if prime:      # 夜燕：固定的翼套與水平尾翼，和收起的活動翼（build_wing）拼成一整片三角形
			_wing(st, Vector3(s * 0.3, 0.14, -5.5), Vector3(s * 2.6, 0.12, 0.835), Vector3(s * 2.6, 0.12, 2.5), Vector3(s * 0.8, 0.14, 3.6), 0.34, 0.26, PAINT, PAINT, 1.0)
			_wing(st, Vector3(s * 1.3, -0.02, 3.5), Vector3(s * 4.2, 0.0, 7.35), Vector3(s * 4.35, 0.0, 8.05), Vector3(s * 1.3, -0.02, 7.7), 0.16, 0.05, PAINT, PAINT, 1.0, [[0.0, 1.0, Ctrl.TAIL]])
			_wing(st, Vector3(s * 1.3, 0.25, 3.6), Vector3(s * 2.0, 2.3, 6.4), Vector3(s * 2.0, 2.3, 7.3), Vector3(s * 1.3, 0.25, 6.9), 0.16, 0.05, PAINT, mark, 0.92, [[0.1, 0.84, Ctrl.RUDDER]])
		elif wind and job:
			_wingman(st, job, s, mark)
		elif wind:     # ACE 隊員：同樣是可變後掠翼，但較短小，單片垂尾
			_wing(st, Vector3(s * 0.4, 0.14, -3.4), Vector3(s * 2.2, 0.12, 0.48), Vector3(s * 2.2, 0.12, 2.0), Vector3(s * 0.8, 0.14, 3.0), 0.34, 0.26, PAINT, PAINT, 1.0)
			_wing(st, Vector3(s * 1.3, -0.02, 2.75), Vector3(s * 4.05, 0.0, 5.95), Vector3(s * 4.15, 0.0, 6.7), Vector3(s * 1.3, -0.02, 6.7), 0.16, 0.05, PAINT, PAINT, 1.0, [[0.0, 1.0, Ctrl.TAIL]])
			_wing(st, Vector3(s * 1.2, -0.55, 4.4), Vector3(s * 1.7, -1.5, 6.0), Vector3(s * 1.7, -1.5, 6.7), Vector3(s * 1.2, -0.55, 6.5), 0.1, 0.04, PAINT, PAINT, 1.0)
			if s > 0.0:
				_wing(st, Vector3(0, 0.7, 2.0), Vector3(0, 3.5, 6.2), Vector3(0, 3.5, 7.5), Vector3(0, 0.3, 7.0), 0.24, 0.06, PAINT, mark, 0.92, [[0.1, 0.84, Ctrl.RUDDER]])
		elif role in BOSSES:
			_boss_wings(st, role, s, mark)
		elif role == HAMMER:      # 粗短直翼、方正雙尾、肩部裝甲，機鼻一門重砲
			_wing(st, Vector3(s * 1.0, -0.05, -1.7), Vector3(s * 6.3, 0.05, -0.5), Vector3(s * 6.3, 0.05, 1.7), Vector3(s * 1.0, -0.05, 2.7), 0.5, 0.3, PAINT, mark, 0.92, [[0.07, 0.48, Ctrl.FLAP], [0.52, 0.87, Ctrl.AILERON]])
			_wing(st, Vector3(s * 1.2, 0.05, 5.4), Vector3(s * 3.6, 0.1, 6.0), Vector3(s * 3.6, 0.1, 7.8), Vector3(s * 1.2, 0.05, 7.9), 0.22, 0.16, PAINT, PAINT, 1.0, [[0.0, 1.0, Ctrl.TAIL]])
			_wing(st, Vector3(s * 3.6, -0.6, 5.8), Vector3(s * 3.75, 2.3, 6.4), Vector3(s * 3.75, 2.3, 7.9), Vector3(s * 3.6, -0.6, 8.0), 0.2, 0.14, PAINT, mark, 0.86, [[0.1, 0.84, Ctrl.RUDDER]])
			_loft(st, s * 0.98, 0.35, [[-1.8, 0.1, 0.1, 0.1, 2.0], [-1.2, 0.62, 0.5, 0.3, 3.0], [2.4, 0.66, 0.52, 0.3, 3.0], [5.6, 0.5, 0.36, 0.2, 2.6]], PAINT, 12)
			_loft(st, s * 3.4, -0.36, [[-0.9, 0.05, 0.05, 0.05, 2.0], [-0.4, 0.3, 0.26, 0.26, 2.2], [2.4, 0.3, 0.26, 0.26, 2.2], [3.2, 0.05, 0.05, 0.05, 2.0]], PAINT, 10)      # 起落架艙
			if s > 0.0:
				_loft(st, 0.0, -0.5, [[-9.1, 0.11, 0.11, 0.11, 2.0], [-6.2, 0.13, 0.13, 0.13, 2.0]], METAL, 8)
				_loft(st, 0.0, -0.42, [[-7.2, 0.2, 0.2, 0.2, 2.0], [-6.4, 0.42, 0.3, 0.42, 2.4], [-2.4, 0.6, 0.3, 0.44, 2.6], [-1.6, 0.3, 0.1, 0.2, 2.0]], PAINT, 12)
		elif role == ALBATROSS:   # 海鷗式彎折長翼、單片高垂尾、著艦鉤
			_wing(st, Vector3(s * 0.62, 0.1, -4.2), Vector3(s * 1.7, 0.0, -1.8), Vector3(s * 1.7, 0.0, 0.5), Vector3(s * 0.7, 0.1, 0.5), 0.1, 0.1, PAINT, PAINT, 1.0)
			_wing(st, Vector3(s * 1.0, 0.1, -2.2), Vector3(s * 2.9, -0.42, -0.6), Vector3(s * 2.9, -0.42, 2.6), Vector3(s * 1.0, 0.1, 3.3), 0.36, 0.24, PAINT, PAINT, 1.0, [[0.1, 0.94, Ctrl.FLAP]])
			_wing(st, Vector3(s * 2.9, -0.42, -0.6), Vector3(s * 6.6, 0.25, 1.9), Vector3(s * 6.6, 0.25, 3.0), Vector3(s * 2.9, -0.42, 2.6), 0.24, 0.08, PAINT, mark, 0.9, [[0.1, 0.8, Ctrl.AILERON]])
			_wing(st, Vector3(s * 1.4, -0.1, 4.9), Vector3(s * 3.9, 0.15, 6.7), Vector3(s * 3.9, 0.15, 7.7), Vector3(s * 1.4, -0.1, 7.6), 0.15, 0.06, PAINT, PAINT, 1.0, [[0.0, 1.0, Ctrl.TAIL]])
			if s > 0.0:
				_wing(st, Vector3(0, 0.6, 2.4), Vector3(0, 3.7, 6.0), Vector3(0, 3.7, 7.6), Vector3(0, 0.3, 7.4), 0.24, 0.07, PAINT, mark, 0.8, [[0.1, 0.84, Ctrl.RUDDER]])
				_loft(st, 0.0, -0.62, [[4.6, 0.07, 0.07, 0.07, 2.0], [8.9, 0.07, 0.07, 0.07, 2.0]], METAL, 6)
		elif shadow:   # SHADOW：鑽石翼、沒有前翼、大幅外傾的 V 形尾
			_wing(st, Vector3(s * 0.62, 0.1, -4.4), Vector3(s * 1.6, 0.03, -1.9), Vector3(s * 1.6, 0.03, 0.5), Vector3(s * 0.7, 0.1, 0.5), 0.1, 0.1, PAINT, PAINT, 1.0)
			_wing(st, Vector3(s * 1.0, 0, -2.5), Vector3(s * 5.8, -0.05, 2.3), Vector3(s * 5.8, -0.05, 3.3), Vector3(s * 1.0, 0, 5.2), 0.32, 0.07, PAINT, PAINT, 1.0, [[0.08, 0.44, Ctrl.ELEVON], [0.48, 0.86, Ctrl.ELEVON]])
			_wing(st, Vector3(s * 1.1, 0.25, 3.8), Vector3(s * 2.9, 2.6, 6.5), Vector3(s * 2.9, 2.6, 7.6), Vector3(s * 1.1, 0.25, 7.6), 0.17, 0.05, PAINT, PAINT, 1.0, [[0.1, 0.84, Ctrl.VTAIL]])
		elif enemy:      # 前翼加大三角翼，剪影和我方分得開
			_wing(st, Vector3(s * 1.0, 0, -2.4), Vector3(s * 5.8, -0.05, 4.4), Vector3(s * 5.8, -0.05, 5.5), Vector3(s * 1.0, 0, 5.6), 0.3, 0.07, PAINT, mark, 0.88, [[0.08, 0.44, Ctrl.ELEVON], [0.48, 0.86, Ctrl.ELEVON]])
			_wing(st, Vector3(s * 0.62, 0.22, -4.9), Vector3(s * 2.6, 0.3, -3.5), Vector3(s * 2.6, 0.3, -3.0), Vector3(s * 0.7, 0.22, -3.2), 0.1, 0.04, PAINT, PAINT, 1.0, [[0.0, 1.0, Ctrl.CANARD]])
			_wing(st, Vector3(s * 1.15, 0.3, 3.4), Vector3(s * 1.75, 3.0, 6.7), Vector3(s * 1.75, 3.0, 7.7), Vector3(s * 1.15, 0.3, 7.2), 0.16, 0.05, PAINT, mark, 0.6, [[0.1, 0.84, Ctrl.RUDDER]])
		else:
			_wing(st, Vector3(s * 0.62, 0.12, -4.6), Vector3(s * 1.75, 0.03, -1.7), Vector3(s * 1.75, 0.03, 0.5), Vector3(s * 0.7, 0.12, 0.5), 0.1, 0.1, PAINT, PAINT, 1.0)   # 翼前緣延伸
			_wing(st, Vector3(s * 1.0, 0.02, -2.0), Vector3(s * 6.2, -0.1, 2.0), Vector3(s * 6.2, -0.1, 3.4), Vector3(s * 1.0, 0.02, 3.5), 0.34, 0.08, PAINT, mark, 0.9, [[0.07, 0.48, Ctrl.FLAP], [0.52, 0.87, Ctrl.AILERON]])
			_wing(st, Vector3(s * 1.4, -0.12, 4.9), Vector3(s * 3.7, -0.16, 7.1), Vector3(s * 3.7, -0.16, 8.1), Vector3(s * 1.4, -0.12, 7.7), 0.14, 0.05, PAINT, PAINT, 1.0, [[0.0, 1.0, Ctrl.TAIL]])
			_wing(st, Vector3(s * 1.1, 0.25, 2.9), Vector3(s * 1.85, 3.0, 5.7), Vector3(s * 1.85, 3.0, 6.9), Vector3(s * 1.1, 0.25, 6.4), 0.17, 0.05, PAINT, mark, 0.6, [[0.1, 0.84, Ctrl.RUDDER]])
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, _paint(enemy, wind, shadow, top, prime, role))
	return mesh


static func _paint(enemy: bool, wind: bool, shadow: int, top: bool, prime: bool, role := 0) -> ShaderMaterial:
	if _noise == null:
		var n := FastNoiseLite.new()
		n.frequency = 0.016
		n.fractal_octaves = 4
		_noise = NoiseTexture2D.new()
		_noise.noise = n
		_noise.seamless = true
		_noise.width = 256
		_noise.height = 256
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/aircraft.gdshader")
	mat.set_shader_parameter("noise", _noise)
	if wind:
		mat.set_shader_parameter("paint_a", Color(0.27, 0.31, 0.365))
		mat.set_shader_parameter("paint_b", Color(0.23, 0.265, 0.315))
		mat.set_shader_parameter("belly", Color(0.34, 0.375, 0.42))
		mat.set_shader_parameter("gale", 2.0 if prime else 1.0)
	elif role in BOSSES:
		var look: Array = BOSSES[role]
		mat.set_shader_parameter("paint_a", look[0])
		mat.set_shader_parameter("paint_b", look[1])
		mat.set_shader_parameter("belly", look[2])
		mat.set_shader_parameter("trim", look[3])
		mat.set_shader_parameter("crest", role - 10)
	elif role == HAMMER:
		mat.set_shader_parameter("paint_a", Color(0.37, 0.4, 0.36))
		mat.set_shader_parameter("paint_b", Color(0.26, 0.29, 0.27))
		mat.set_shader_parameter("belly", Color(0.42, 0.45, 0.45))
	elif role == ALBATROSS:
		mat.set_shader_parameter("paint_a", Color(0.64, 0.68, 0.7))
		mat.set_shader_parameter("paint_b", Color(0.58, 0.62, 0.65))
		mat.set_shader_parameter("belly", Color(0.84, 0.86, 0.86))
	elif shadow:
		mat.set_shader_parameter("paint_a", Color(0.74, 0.725, 0.69))
		mat.set_shader_parameter("paint_b", Color(0.69, 0.675, 0.64))
		mat.set_shader_parameter("belly", Color(0.56, 0.55, 0.53))
		mat.set_shader_parameter("ash", 2.0 if top else 0.3)
		mat.set_shader_parameter("ember", 1.0 if top else 0.0)
		mat.set_shader_parameter("number", shadow)
	elif enemy:
		mat.set_shader_parameter("paint_a", Color(0.36, 0.33, 0.28))
		mat.set_shader_parameter("paint_b", Color(0.19, 0.19, 0.18))
		mat.set_shader_parameter("belly", Color(0.4, 0.42, 0.43))
		mat.set_shader_parameter("splinter", 1.0)
	return mat


## 一架飛機的掛彈位置，每架各一份，用 visible_instance_count 控制顯示幾枚
static func stores(enemy: bool, ground: bool, wind: bool, job := 0) -> MultiMesh:
	var spots: Array[Vector3] = []
	if wind:      # 機翼會動，飛彈改貼在機腹和翼套下
		spots.assign([Vector3(0.98, -0.88, 3.4), Vector3(-0.98, -0.88, 3.4)] if ground else
			[Vector3(2.15, -0.16, 1.0), Vector3(-2.15, -0.16, 1.0), Vector3(0.98, -0.88, 0.2), Vector3(-0.98, -0.88, 0.2)])
		for i in spots.size():
			spots[i].x *= [1.0, 1.24, 0.78, 1.0][job]
	else:
		for k in 4 if ground else 8:
			var x := (2.2 if ground else 4.9) - (k / 2) * (-0.75 if ground else 0.75)
			spots.append(Vector3(x * (-1.0 if k % 2 == 0 else 1.0), -0.42, lerpf(1.6, 3.6, (x - 1.3) / 4.5) + (0.8 if enemy else -0.6)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _store_mesh(ground, wind)
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, spots[i]))
	return mm


static func _store_mesh(ground: bool, wind: bool) -> ArrayMesh:
	var key := [ground, wind]
	if _stores.has(key):
		return _stores[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_store(st, Vector3.ZERO, 0.1 if wind else (0.13 if ground else 0.075), 2.3 if ground else 2.6, Color(0.36, 0.39, 0.43) if wind else Color(0.78, 0.79, 0.78))
	if not wind:
		_box(st, Vector3(0, 0.22, 0), Vector3(0.07, 0.3, 1.1), Color(0.36, 0.38, 0.4))
	_stores[key] = _finish(st)
	return _stores[key]


## 飛行中的飛彈，機頭朝 -Z，長約 8
static func build_missile() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_store(st, Vector3.ZERO, 0.3, 8.0)
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, _plain())
	return mesh


static func _store(st: SurfaceTool, c: Vector3, r: float, length: float, grey := Color(0.78, 0.79, 0.78)) -> void:
	var h := length * 0.5
	_loft(st, c.x, c.y, [[c.z - h, 0.01, 0.01, 0.01, 2.0], [c.z - h * 0.86, r * 0.75, r * 0.75, r * 0.75, 2.0], [c.z - h * 0.7, r, r, r, 2.0]], Color(0.2, 0.2, 0.21), 8)
	_loft(st, c.x, c.y, [[c.z - h * 0.7, r, r, r, 2.0], [c.z + h, r, r, r, 2.0], [c.z + h + 0.01, 0.01, 0.01, 0.01, 2.0]], grey, 8)
	st.set_smooth_group(-1)
	for i in 4:
		var d := Vector3(cos(PI * (i * 0.5 + 0.25)), sin(PI * (i * 0.5 + 0.25)), 0)
		for f: Array in [[-0.45, 0.3, 2.4], [0.62, 0.34, 3.2]]:      # 前後兩組彈翼
			var z := c.z + h * float(f[0])
			var back := Vector3(0, 0, h * float(f[1]))
			var at := Vector3(c.x, c.y, z)
			_quad(st, at + d * r, at + d * r * float(f[2]) + back * 0.6, at + d * r * float(f[2]) + back, at + d * r + back, grey)


## 光滑的管狀外形，截面為超橢圓
static func _loft(st: SurfaceTool, cx: float, cy: float, secs: Array, col: Color, sides := RING) -> void:
	st.set_smooth_group(0)
	var prev: PackedVector3Array = []
	for s: Array in secs:
		var ring: PackedVector3Array = []
		for k in sides:
			var a := TAU * k / sides
			var p := 2.0 / float(s[4])
			var y := signf(sin(a)) * pow(absf(sin(a)), p) * float(s[2] if sin(a) > 0.0 else s[3])
			ring.append(Vector3(cx + signf(cos(a)) * pow(absf(cos(a)), p) * float(s[1]), cy + y, s[0]))
		if not prev.is_empty():
			for k in sides:
				var n := (k + 1) % sides
				_quad(st, prev[k], ring[k], ring[n], prev[n], col)
		prev = ring


## 帶操縱面資料的網格要先宣告自訂欄位
static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	st.set_custom(0, Color(0, 0, 0, 0))
	return st


## ctrl 每項 [翼展起點, 終點, Ctrl]。TAIL 和 CANARD 整片轉動，其餘是後緣的一段
static func _wing(st: SurfaceTool, root_le: Vector3, tip_le: Vector3, tip_te: Vector3, root_te: Vector3, thick_root: float, thick_tip: float,
		col: Color, tip_col: Color, split: float, ctrl: Array = []) -> void:
	st.set_smooth_group(-1)
	var up := (tip_le - root_le).cross(root_te - root_le).normalized()
	var lift := up if up.x + up.y * 100.0 * float(absf(up.y) > 0.75) >= 0.0 else -up      # 正方向：水平面朝上，垂尾朝右
	var cuts := [0.0, 1.0]
	if split < 1.0:
		cuts.append(split)
	for c: Array in ctrl:
		for k: float in [c[0], c[1]]:
			if not cuts.has(k):
				cuts.append(k)
	cuts.sort()
	for n in cuts.size() - 1:
		var from: float = cuts[n]
		var to: float = cuts[n + 1]
		var kind := Ctrl.NONE
		for c: Array in ctrl:
			if from >= float(c[0]) - 0.001 and to <= float(c[1]) + 0.001:
				kind = c[2]
		var whole := kind == Ctrl.TAIL or kind == Ctrl.CANARD
		var chord := [0.0, 0.1, 0.42, 1.0]
		var thick := [0.0, 0.62, 1.0, 0.0]
		if kind != Ctrl.NONE and not whole:
			chord = [0.0, 0.1, 0.42, HINGE, 1.0]
			thick = [0.0, 0.62, 1.0, 0.46, 0.0]
		var paint := col if to <= split + 0.001 else tip_col
		for side: float in [1.0, -1.0]:
			for i in chord.size() - 1:
				var p: PackedVector3Array = []
				var move: Array[Color] = []
				for q: Vector2 in [Vector2(from, i), Vector2(to, i), Vector2(to, i + 1), Vector2(from, i + 1)]:
					var k := int(q.y)
					var le := root_le.lerp(tip_le, q.x)
					var te := root_te.lerp(tip_te, q.x)
					p.append(le.lerp(te, chord[k]) + up * side * float(thick[k]) * lerpf(thick_root, thick_tip, q.x) * 0.5)
					var arm := (float(chord[k]) - (0.45 if whole else HINGE)) * le.distance_to(te)
					if kind == Ctrl.NONE or not whole and (i < chord.size() - 2 or arm < 0.0):
						move.append(Color(0, 0, 0, 0))
					else:
						move.append(Color(lift.x * arm, lift.y * arm, lift.z * arm, kind))
				for k: int in ([3, 2, 1, 3, 1, 0] if side > 0.0 else [0, 1, 2, 0, 2, 3]):
					if not ctrl.is_empty():      # 單位模型也用這個函式，那些網格沒有自訂欄位
						st.set_custom(0, move[k])
					st.set_color(paint)
					st.add_vertex(p[k])
	# 翼尖封口
	var a := tip_le.lerp(tip_te, 0.42) + up * thick_tip * 0.5
	var b := tip_le.lerp(tip_te, 0.42) - up * thick_tip * 0.5
	var tip_kind: int = ctrl[0][2] if not ctrl.is_empty() and ctrl[0][2] in [Ctrl.TAIL, Ctrl.CANARD] else 0
	var long := tip_le.distance_to(tip_te)
	var ends := [tip_le, a, tip_te, tip_le, tip_te, b]
	for k in 6:
		var arm: float = [-0.45, -0.03, 0.55, -0.45, 0.55, -0.03][k] * long
		if not ctrl.is_empty():
			st.set_custom(0, Color(lift.x * arm, lift.y * arm, lift.z * arm, tip_kind) if tip_kind else Color(0, 0, 0, 0))
		st.set_color(tip_col)
		st.add_vertex(ends[k])
	if not ctrl.is_empty():
		st.set_custom(0, Color(0, 0, 0, 0))


## 燕子的座機：減速板在兩具引擎下方，往下打開，才不會擋住後座看正後方
static func _belly_brakes(st: SurfaceTool) -> void:
	st.set_smooth_group(-1)
	for s: float in [-1.0, 1.0]:
		for part: Array in [[0.0, PAINT], [0.035, METAL]]:
			var q := []
			for v: Vector2 in [Vector2(-0.3, 0), Vector2(0.3, 0), Vector2(0.27, 1), Vector2(-0.27, 1)]:
				q.append([Vector3(s * 0.98 + v.x, -0.75 + float(part[0]), lerpf(3.0, 4.7, v.y)), Color(0, -v.y * 1.7, 0, Ctrl.BRAKE)])
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.set_custom(0, q[k][1])
				st.set_color(part[1])
				st.add_vertex(q[k][0])
	st.set_custom(0, Color(0, 0, 0, 0))


## 機背減速板：平時貼齊機身，收油門時整片掀起
static func _brake(st: SurfaceTool) -> void:
	st.set_smooth_group(-1)
	for part: Array in [[0.0, PAINT], [-0.035, METAL]]:
		var q := []
		for v: Vector2 in [Vector2(-0.34, 0), Vector2(0.34, 0), Vector2(0.3, 1), Vector2(-0.3, 1)]:
			q.append([Vector3(v.x, lerpf(0.965, 0.9, v.y) + float(part[0]), lerpf(0.1, 2.0, v.y)), Color(0, v.y * 1.9, 0, Ctrl.BRAKE)])
		for k: int in ([0, 1, 2, 0, 2, 3] if part[0] == 0.0 else [2, 1, 0, 3, 2, 0]):
			st.set_custom(0, q[k][1])
			st.set_color(part[1])
			st.add_vertex(q[k][0])
	st.set_custom(0, Color(0, 0, 0, 0))


static func _finish(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, _plain())
	return mesh


static func _plain() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.metallic = 0.25
	mat.roughness = 0.5
	return mat


## 外觀用的座艙罩；第一人稱時要隱藏
static func build_canopy() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_loft(st, 0.0, 0.42, [[-5.75, 0.02, 0.02, 0.02, 2.0], [-5.3, 0.3, 0.36, 0.1, 2.0], [-4.6, 0.46, 0.76, 0.1, 2.0], [-3.7, 0.53, 1.0, 0.1, 2.0],
		[-2.8, 0.53, 0.98, 0.1, 2.0], [-1.9, 0.45, 0.78, 0.1, 2.0], [-1.0, 0.3, 0.5, 0.1, 2.0]], Color.WHITE, 20)
	st.generate_normals()
	var mesh := st.commit()
	var glass := StandardMaterial3D.new()      # 鍍膜深色玻璃，靠反射天空表現
	glass.albedo_color = Color(0.1, 0.095, 0.07)
	glass.metallic = 0.7
	glass.roughness = 0.08
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, glass)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_loft(st, 0.0, 0.42, [[-4.68, 0.47, 0.77, 0.1, 2.0], [-4.56, 0.485, 0.81, 0.1, 2.0]], Color(0.25, 0.27, 0.29), 20)
	st.generate_normals()
	st.commit(mesh)
	mesh.surface_set_material(1, _plain())
	return mesh


## 飛行員眼睛的位置（機體座標）
const EYE := Vector3(0, 1.2, -3.3)
## 後座武器官的眼睛，比前座高一階，看得過燕子的頭盔
const EYE_BACK := Vector3(0, 1.47, -1.95)


## 第一人稱才顯示的座艙內裝：儀表板與會動的顯示器、遮光罩、側台、罩框、座椅
static func build_cockpit() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	st.set_uv(Vector2.ZERO)      # 顯示器要用貼圖座標，必須在第一個頂點之前宣告
	var panel := Color(0.2, 0.215, 0.225)
	var dark := Color(0.1, 0.105, 0.11)
	var frame := Color(0.27, 0.295, 0.315)
	var lamp := Color(0.75, 0.95, 0.8, 0.5)
	# 主儀表板，面向飛行員微微後仰
	var face := Basis(Vector3.RIGHT, -0.24)
	var mid := Vector3(0, 0.7, -4.24)
	_slab(st, mid, face, Vector3(1.0, 0.46, 0.08), panel)
	for i in 3:
		var c := mid + face * Vector3((i - 1) * 0.292, 0.04, 0.045)
		_slab(st, c, face, Vector3(0.272, 0.272, 0.03), dark)
		_screen(st, c + face * Vector3(0, 0, 0.0165), face, 0.215, 0.215, i)
		for k in 5:      # 螢幕四邊的按鍵
			var off := (k - 2) * 0.042
			for q: Vector3 in [Vector3(off, 0.1225, 0.018), Vector3(off, -0.1225, 0.018), Vector3(0.1225, off, 0.018), Vector3(-0.1225, off, 0.018)]:
				_slab(st, c + face * q, face, Vector3(0.018, 0.013, 0.01) if absf(q.y) > 0.12 else Vector3(0.013, 0.018, 0.01), Color(0.42, 0.45, 0.45, 0.5))
	for i in 3:      # 下排備用圓儀表
		var c := mid + face * Vector3((i - 1) * 0.15, -0.165, 0.042)
		_slab(st, c, face, Vector3(0.118, 0.118, 0.014), dark)
		_screen(st, c + face * Vector3(0, 0, 0.008), face, 0.108, 0.108, 3 + i)
	for s: float in [-1.0, 1.0]:      # 警示燈與開關
		for k in 3:
			_slab(st, mid + face * Vector3(s * (0.29 + k * 0.05), -0.15, 0.044), face, Vector3(0.036, 0.02, 0.01), [Color(0.95, 0.65, 0.15, 0.5), lamp, Color(0.85, 0.2, 0.12, 0.5)][k])
			_slab(st, mid + face * Vector3(s * (0.29 + k * 0.05), -0.19, 0.05), face, Vector3(0.01, 0.028, 0.026), frame)
	_box(st, Vector3(0, 0.5, -3.7), Vector3(1.1, 0.05, 2.0), dark)      # 地板與前圍
	_box(st, Vector3(0, 0.7, -4.4), Vector3(1.1, 0.5, 0.1), dark)
	# 遮光罩：弧面往前延伸
	for i in 8:
		var a0 := lerpf(-1.0, 1.0, i / 8.0)
		var a1 := lerpf(-1.0, 1.0, (i + 1) / 8.0)
		var y0 := 0.985 - a0 * a0 * 0.1
		var y1 := 0.985 - a1 * a1 * 0.1
		_quad(st, Vector3(a0 * 0.53, y0, -4.1), Vector3(a1 * 0.53, y1, -4.1), Vector3(a1 * 0.4, y1 - 0.05, -4.85), Vector3(a0 * 0.4, y0 - 0.05, -4.85), dark)
		_quad(st, Vector3(a0 * 0.53, y0, -4.1), Vector3(a0 * 0.53, y0 - 0.03, -4.1), Vector3(a1 * 0.53, y1 - 0.03, -4.1), Vector3(a1 * 0.53, y1, -4.1), frame.darkened(0.3))
	# 抬頭顯示器座
	_box(st, Vector3(0, 0.985, -4.42), Vector3(0.23, 0.05, 0.3), dark)
	_box(st, Vector3(0, 0.96, -4.17), Vector3(0.2, 0.1, 0.08), panel)
	for k in 8:
		_box(st, Vector3((k % 4 - 1.5) * 0.04, 0.975 - (k / 4) * 0.032, -4.126), Vector3(0.024, 0.018, 0.012), lamp)
	for s: float in [-1.0, 1.0]:
		_slab(st, Vector3(s * 0.112, 1.1, -4.44), Basis(Vector3.RIGHT, 0.5), Vector3(0.01, 0.24, 0.014), frame)
		# 側台、面板與按鍵
		_box(st, Vector3(s * 0.45, 0.6, -3.3), Vector3(0.24, 0.12, 1.7), panel)
		for k in 6:
			_box(st, Vector3(s * 0.45, 0.665, -3.9 + k * 0.2), Vector3(0.19, 0.012, 0.16), dark)
			for j in 6:
				_box(st, Vector3(s * 0.45 + (j % 3 - 1) * 0.055, 0.68, -3.94 + k * 0.2 + (j / 3) * 0.07), Vector3(0.024, 0.02, 0.024), lamp if (j + k) % 4 == 0 else Color(0.36, 0.38, 0.39, 0.5))
		_box(st, Vector3(s * 0.555, 0.79, -3.3), Vector3(0.05, 0.05, 2.2), frame)
		_box(st, Vector3(s * 0.575, 0.7, -3.3), Vector3(0.03, 0.2, 2.2), frame.darkened(0.35))
	# 左手節流閥、右手側桿
	_slab(st, Vector3(-0.4, 0.74, -3.72), Basis(Vector3.RIGHT, 0.3), Vector3(0.05, 0.15, 0.05), dark)
	_box(st, Vector3(-0.4, 0.82, -3.75), Vector3(0.09, 0.065, 0.13), frame.darkened(0.35))
	_slab(st, Vector3(0.42, 0.76, -3.75), Basis(Vector3.RIGHT, -0.16), Vector3(0.045, 0.19, 0.05), dark)
	_box(st, Vector3(0.42, 0.865, -3.77), Vector3(0.06, 0.05, 0.075), frame.darkened(0.35))
	_box(st, Vector3(0.42, 0.895, -3.76), Vector3(0.018, 0.012, 0.018), Color(0.85, 0.2, 0.12, 0.5))
	# 彈射座椅
	_box(st, Vector3(0, 0.62, -2.98), Vector3(0.42, 0.14, 0.5), Color(0.2, 0.22, 0.17))
	_slab(st, Vector3(0, 0.86, -2.7), Basis(Vector3.RIGHT, 0.12), Vector3(0.4, 0.56, 0.12), Color(0.18, 0.2, 0.16))
	_slab(st, Vector3(0, 1.2, -2.66), Basis(Vector3.RIGHT, 0.12), Vector3(0.27, 0.2, 0.12), Color(0.24, 0.19, 0.14))
	for s: float in [-1.0, 1.0]:
		_slab(st, Vector3(s * 0.16, 1.08, -2.62), Basis(Vector3.RIGHT, 0.12), Vector3(0.05, 0.62, 0.1), dark)
		_box(st, Vector3(s * 0.07, 1.33, -2.64), Vector3(0.09, 0.025, 0.03), Color(0.75, 0.6, 0.12))
	# 罩框：前後兩道圓弧，前框掛三面後視鏡
	for arch: Array in [[-4.24, 0.56, 0.026], [-2.35, 0.55, 0.038]]:
		var prev := Vector3.ZERO
		var prev_out := Vector3.ZERO
		for k in 25:
			var a := PI * k / 24.0
			var p := Vector3(cos(a) * float(arch[1]), 0.79 + sin(a) * 0.72, float(arch[0]))
			var out := Vector3(cos(a), sin(a), 0) * float(arch[2])
			if k > 0:
				var z := Vector3(0, 0, float(arch[2]) * 0.9)
				_quad(st, prev - z, p - z, p + z, prev + z, frame.darkened(0.2))
				_quad(st, prev + z, p + z, p + out, prev + prev_out, frame)
				_quad(st, prev - z, prev + prev_out, p + out, p - z, frame)
			prev = p
			prev_out = out
	for m: Array in [[0.0, 1.43, 0.0], [-0.33, 1.32, 0.55], [0.33, 1.32, -0.55]]:
		var turn := Basis(Vector3.BACK, float(m[2])) * Basis(Vector3.RIGHT, 0.2)
		_slab(st, Vector3(m[0], m[1], -4.17), turn, Vector3(0.17, 0.055, 0.02), frame.darkened(0.3))
		_slab(st, Vector3(m[0], m[1], -4.157), turn, Vector3(0.15, 0.04, 0.004), Color(0.5, 0.58, 0.66))
	st.generate_normals()
	var mesh := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/cockpit.gdshader")
	mat.set_shader_parameter("noise", World.ground_noise())
	mesh.surface_set_material(0, mat)
	st = SurfaceTool.new()      # 抬頭顯示器玻璃
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_screen(st, Vector3(0, 1.1, -4.44), Basis(Vector3.RIGHT, 0.5), 0.215, 0.23, 0)
	st.generate_normals()
	st.commit(mesh)
	var glass := ShaderMaterial.new()
	glass.shader = load("res://shaders/hud_glass.gdshader")
	mesh.surface_set_material(1, glass)
	return mesh


## 可旋轉的方塊
static func _slab(st: SurfaceTool, c: Vector3, turn: Basis, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	for ax in 3:
		var n := Vector3.ZERO
		n[ax] = h[ax]
		var u := Vector3.ZERO
		u[(ax + 1) % 3] = h[(ax + 1) % 3]
		var v := Vector3.ZERO
		v[(ax + 2) % 3] = h[(ax + 2) % 3]
		for s: float in [-1.0, 1.0]:
			_quad(st, c + turn * (n * s - u - v), c + turn * (n * s + u - v), c + turn * (n * s + u + v), c + turn * (n * s - u + v), col)


## 帶 UV 的顯示面，page 見 cockpit.gdshader
static func _screen(st: SurfaceTool, c: Vector3, turn: Basis, w: float, h: float, page: int) -> void:
	for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
		st.set_color(Color(page * 0.1, 0, 0, 0.8))
		st.set_uv(q)
		st.add_vertex(c + turn * Vector3((q.x - 0.5) * w, (0.5 - q.y) * h, 0))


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


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	for v: Vector3 in [a, b, c]:
		st.set_color(col)
		st.add_vertex(v)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri(st, a, b, c, col)
	_tri(st, a, c, d, col)


## ACE 隊員各自的翼面與裝備，每側各呼叫一次
static func _wingman(st: SurfaceTool, job: int, s: float, mark: Color) -> void:
	match job:
		GUARD:
			_wing(st, Vector3(s * 0.5, 0.16, -4.4), Vector3(s * 3.1, 0.12, 0.1), Vector3(s * 3.1, 0.12, 2.6), Vector3(s * 0.9, 0.16, 3.6), 0.5, 0.4, PAINT, PAINT, 1.0)
			_wing(st, Vector3(s * 1.6, -0.02, 4.4), Vector3(s * 4.5, 0.0, 6.5), Vector3(s * 4.6, 0.0, 8.0), Vector3(s * 1.6, -0.02, 8.1), 0.22, 0.09, PAINT, PAINT, 1.0, [[0.0, 1.0, Ctrl.TAIL]])
			_wing(st, Vector3(s * 1.5, 0.3, 3.2), Vector3(s * 2.1, 2.1, 5.3), Vector3(s * 2.1, 2.1, 7.0), Vector3(s * 1.5, 0.3, 7.3), 0.26, 0.12, PAINT, JADE, 0.92, [[0.1, 0.84, Ctrl.RUDDER]])
			# 熱焰彈莢艙：翼套上下各一排發射管，是它最醒目的特徵
			_loft(st, s * 2.35, 0.42, [[-1.5, 0.05, 0.05, 0.05, 4.0], [-1.1, 0.42, 0.3, 0.26, 6.0], [2.9, 0.42, 0.3, 0.26, 6.0], [3.6, 0.2, 0.14, 0.12, 4.0], [3.61, 0.01, 0.01, 0.01, 2.0]], PAINT, 14)
			st.set_smooth_group(-1)
			for k in 7:
				for x: float in [-0.19, 0.19]:
					_box(st, Vector3(s * 2.35 + x, 0.725, -0.75 + k * 0.52), Vector3(0.25, 0.03, 0.36), DARK)
				_box(st, Vector3(s * 2.78, 0.42, -0.75 + k * 0.52), Vector3(0.03, 0.26, 0.36), DARK)
			_box(st, Vector3(s * 2.35, 0.44, -1.13), Vector3(0.6, 0.06, 0.04), JADE)
			# 肩部裝甲
			_loft(st, s * 0.62, 0.62, [[-1.0, 0.05, 0.05, 0.05, 4.0], [-0.5, 0.44, 0.34, 0.2, 5.0], [3.4, 0.46, 0.32, 0.2, 5.0], [4.8, 0.1, 0.08, 0.08, 4.0]], PAINT, 12)
		STRIKER:
			_wing(st, Vector3(s * 0.4, 0.12, -1.9), Vector3(s * 1.85, 0.12, 1.0), Vector3(s * 1.85, 0.12, 2.7), Vector3(s * 0.7, 0.12, 3.5), 0.26, 0.2, PAINT, PAINT, 1.0)
			_wing(st, Vector3(s * 0.5, 0.34, -4.6), Vector3(s * 2.5, 0.6, -2.7), Vector3(s * 2.5, 0.6, -2.15), Vector3(s * 0.5, 0.34, -2.9), 0.1, 0.04, PAINT, JADE, 0.9, [[0.0, 1.0, Ctrl.CANARD]])
			_wing(st, Vector3(s * 1.3, -0.05, 5.0), Vector3(s * 3.0, -0.1, 7.2), Vector3(s * 3.0, -0.1, 7.9), Vector3(s * 1.3, -0.05, 7.6), 0.14, 0.05, PAINT, PAINT, 1.0, [[0.0, 1.0, Ctrl.TAIL]])
			_wing(st, Vector3(s * 1.0, -0.7, 4.8), Vector3(s * 1.5, -1.75, 6.5), Vector3(s * 1.5, -1.75, 7.1), Vector3(s * 1.0, -0.7, 6.9), 0.12, 0.05, PAINT, mark, 0.9)
			_loft(st, s * 0.8, -0.15, [[7.3, 0.72, 0.72, 0.72, 2.0], [7.9, 0.74, 0.74, 0.74, 2.0], [8.5, 0.6, 0.6, 0.6, 2.0], [8.48, 0.54, 0.54, 0.54, 2.0], [7.9, 0.5, 0.5, 0.5, 2.0]], METAL)      # 外圈的大口徑噴口
			if s > 0.0:
				_wing(st, Vector3(0, 0.6, 1.0), Vector3(0, 3.1, 6.0), Vector3(0, 3.1, 7.0), Vector3(0, 0.3, 7.2), 0.2, 0.05, PAINT, JADE, 0.94, [[0.1, 0.84, Ctrl.RUDDER]])
				_loft(st, 0.0, 0.0, [[-12.6, 0.02, 0.02, 0.02, 2.0], [-10.1, 0.045, 0.045, 0.045, 2.0]], METAL, 8)
		SNIPER:
			_wing(st, Vector3(s * 0.4, 0.14, -3.2), Vector3(s * 2.35, 0.12, 0.35), Vector3(s * 2.35, 0.12, 2.0), Vector3(s * 0.8, 0.14, 3.0), 0.34, 0.26, PAINT, PAINT, 1.0)
			_wing(st, Vector3(s * 1.1, 0.25, 4.1), Vector3(s * 3.1, 2.5, 6.9), Vector3(s * 3.1, 2.5, 7.9), Vector3(s * 1.1, 0.25, 7.6), 0.18, 0.06, PAINT, JADE, 0.95, [[0.1, 0.84, Ctrl.VTAIL]])
			if s > 0.0:
				# 機背感測艙：架高的長水滴，前端是大鏡頭
				_loft(st, 0.0, 1.95, [[-1.9, 0.3, 0.3, 0.3, 2.0], [-1.6, 0.5, 0.46, 0.46, 2.0], [-0.6, 0.62, 0.56, 0.54, 2.2], [1.6, 0.58, 0.5, 0.5, 2.2], [4.4, 0.06, 0.06, 0.06, 2.0]], PAINT, 18)
				_loft(st, 0.0, 1.95, [[-1.96, 0.26, 0.26, 0.26, 2.0], [-2.12, 0.16, 0.16, 0.16, 2.0], [-2.16, 0.01, 0.01, 0.01, 2.0]], Color(0.03, 0.09, 0.12, 0.2), 16)
				_loft(st, 0.0, 1.95, [[-1.62, 0.52, 0.48, 0.48, 2.0], [-1.5, 0.535, 0.495, 0.49, 2.0]], JADE, 18)
				_wing(st, Vector3(0, 0.7, -0.5), Vector3(0, 1.6, -0.3), Vector3(0, 1.6, 1.9), Vector3(0, 0.7, 2.6), 0.26, 0.22, PAINT, PAINT, 1.0)
				_loft(st, 0.0, -0.62, [[-6.7, 0.16, 0.05, 0.16, 2.0], [-6.3, 0.27, 0.08, 0.28, 2.0], [-5.6, 0.25, 0.08, 0.2, 2.0], [-5.0, 0.05, 0.05, 0.05, 2.0]], DARK, 12)      # 機鼻下的瞄準鏡
				# 機腹一支長程飛彈
				_store(st, Vector3(0, -1.2, -1.3), 0.27, 9.6, Color(0.62, 0.65, 0.66))
				st.set_smooth_group(-1)
				_box(st, Vector3(0, -0.84, -0.6), Vector3(0.14, 0.42, 2.6), METAL)


## 王牌座機的翼面與外掛外形，每側各呼叫一次
static func _boss_wings(st: SurfaceTool, role: int, s: float, mark: Color) -> void:
	match role:
		SUNDIAL:      # 細長高展弦比主翼、晷針似的高垂尾、加長機鼻與背部感測艙
			_wing(st, Vector3(s * 0.55, 0.1, -5.0), Vector3(s * 1.5, 0.02, -1.6), Vector3(s * 1.5, 0.02, 0.8), Vector3(s * 0.7, 0.1, 0.8), 0.1, 0.1, PAINT, PAINT, 1.0)
			_wing(st, Vector3(s * 1.0, 0.0, -1.1), Vector3(s * 7.7, 0.15, 3.2), Vector3(s * 7.7, 0.15, 3.95), Vector3(s * 1.0, 0.0, 2.7), 0.36, 0.08, PAINT, mark, 0.95, [[0.07, 0.48, Ctrl.FLAP], [0.52, 0.87, Ctrl.AILERON]])
			_wing(st, Vector3(s * 1.4, -0.1, 5.4), Vector3(s * 3.9, -0.1, 7.2), Vector3(s * 3.9, -0.1, 7.8), Vector3(s * 1.4, -0.1, 7.3), 0.14, 0.05, PAINT, PAINT, 1.0, [[0.0, 1.0, Ctrl.TAIL]])
			if s > 0.0:
				_wing(st, Vector3(0, 0.7, 2.6), Vector3(0, 4.5, 6.9), Vector3(0, 4.5, 7.7), Vector3(0, 0.3, 7.3), 0.26, 0.06, PAINT, mark, 0.92, [[0.1, 0.84, Ctrl.RUDDER]])
				_loft(st, 0.0, 0.0, [[-11.6, 0.03, 0.03, 0.03, 2.0], [-8.4, 0.07, 0.07, 0.07, 2.0]], METAL, 8)
				_loft(st, 0.0, 0.86, [[-1.0, 0.05, 0.05, 0.05, 2.0], [0.0, 0.34, 0.34, 0.2, 2.4], [3.2, 0.34, 0.34, 0.2, 2.4], [4.4, 0.05, 0.05, 0.05, 2.0]], PAINT, 12)
		IRON_WINTER:      # 厚重截尖翼、四片垂尾、肩部與側面裝甲塊
			_wing(st, Vector3(s * 1.0, 0.0, -2.9), Vector3(s * 5.6, -0.1, 0.2), Vector3(s * 5.6, -0.1, 3.7), Vector3(s * 1.0, 0.0, 4.6), 0.62, 0.34, PAINT, PAINT, 1.0, [[0.07, 0.48, Ctrl.FLAP], [0.52, 0.87, Ctrl.AILERON]])
			_wing(st, Vector3(s * 1.4, -0.05, 5.3), Vector3(s * 4.0, -0.05, 6.4), Vector3(s * 4.0, -0.05, 8.2), Vector3(s * 1.4, -0.05, 8.1), 0.26, 0.18, PAINT, PAINT, 1.0, [[0.0, 1.0, Ctrl.TAIL]])
			_wing(st, Vector3(s * 1.2, 0.3, 3.0), Vector3(s * 1.7, 2.9, 5.2), Vector3(s * 1.7, 2.9, 7.2), Vector3(s * 1.2, 0.3, 7.4), 0.3, 0.18, PAINT, mark, 0.88, [[0.1, 0.84, Ctrl.RUDDER]])
			_wing(st, Vector3(s * 3.0, 0.05, 2.0), Vector3(s * 3.35, 1.9, 3.5), Vector3(s * 3.35, 1.9, 4.9), Vector3(s * 3.0, 0.05, 4.6), 0.24, 0.16, PAINT, PAINT, 1.0)
			_loft(st, s * 1.62, -0.1, [[-3.4, 0.05, 0.05, 0.05, 6.0], [-2.7, 0.3, 0.55, 0.62, 6.0], [4.4, 0.34, 0.6, 0.62, 6.0], [5.8, 0.1, 0.2, 0.2, 6.0]], PAINT, 12)
			_loft(st, s * 0.52, 0.5, [[-1.6, 0.05, 0.05, 0.05, 4.0], [-0.8, 0.42, 0.5, 0.2, 5.0], [3.4, 0.42, 0.42, 0.2, 5.0], [5.2, 0.1, 0.1, 0.1, 4.0]], PAINT, 12)
			_loft(st, s * 0.5, -0.05, [[-7.0, 0.05, 0.05, 0.05, 4.0], [-6.2, 0.22, 0.34, 0.36, 5.0], [-3.2, 0.36, 0.5, 0.52, 5.0]], PAINT, 12)
		WHITE_QUEEN:      # 一筆連到底的曲線翼，翼端揚起；小前翼像領巾
			_wing(st, Vector3(s * 0.45, 0.12, -5.4), Vector3(s * 2.2, 0.06, -0.75), Vector3(s * 2.2, 0.06, 4.3), Vector3(s * 0.7, 0.1, 4.6), 0.16, 0.26, PAINT, PAINT, 1.0, [[0.35, 0.96, Ctrl.ELEVON]])
			_wing(st, Vector3(s * 2.2, 0.06, -0.75), Vector3(s * 4.5, 0.22, 2.9), Vector3(s * 4.5, 0.22, 5.4), Vector3(s * 2.2, 0.06, 4.3), 0.26, 0.15, PAINT, PAINT, 1.0, [[0.05, 0.93, Ctrl.ELEVON]])
			_wing(st, Vector3(s * 4.5, 0.22, 2.9), Vector3(s * 5.9, 0.85, 5.1), Vector3(s * 5.9, 0.85, 6.3), Vector3(s * 4.5, 0.22, 5.4), 0.15, 0.09, PAINT, PAINT, 1.0)
			_wing(st, Vector3(s * 5.9, 0.85, 5.1), Vector3(s * 6.35, 1.95, 6.5), Vector3(s * 6.35, 1.95, 7.0), Vector3(s * 5.9, 0.85, 6.3), 0.09, 0.04, PAINT, mark, 0.6)
			_wing(st, Vector3(s * 0.4, 0.28, -6.5), Vector3(s * 1.9, 0.5, -5.2), Vector3(s * 1.9, 0.5, -4.9), Vector3(s * 0.55, 0.28, -5.4), 0.08, 0.04, PAINT, PAINT, 1.0, [[0.0, 1.0, Ctrl.CANARD]])
			_wing(st, Vector3(s * 1.15, 0.3, 4.0), Vector3(s * 2.1, 3.3, 7.4), Vector3(s * 2.1, 3.3, 8.0), Vector3(s * 1.15, 0.3, 6.9), 0.15, 0.04, PAINT, mark, 0.93, [[0.1, 0.84, Ctrl.RUDDER]])
		TRADE_WIND:       # 緊貼機身的箭形窄翼、長翼前緣、小 V 尾與腹鰭
			_wing(st, Vector3(s * 0.2, 0.05, -7.4), Vector3(s * 1.5, 0.0, -0.6), Vector3(s * 1.5, 0.0, 1.0), Vector3(s * 0.7, 0.05, 1.0), 0.08, 0.12, PAINT, PAINT, 1.0)
			_wing(st, Vector3(s * 1.5, 0.0, -0.6), Vector3(s * 4.0, -0.1, 5.7), Vector3(s * 4.0, -0.1, 6.5), Vector3(s * 1.2, 0.0, 6.0), 0.24, 0.06, PAINT, mark, 0.96, [[0.08, 0.84, Ctrl.ELEVON]])
			_wing(st, Vector3(s * 0.9, 0.35, 4.6), Vector3(s * 2.3, 1.9, 7.6), Vector3(s * 2.3, 1.9, 8.3), Vector3(s * 0.9, 0.35, 7.4), 0.13, 0.04, PAINT, PAINT, 1.0, [[0.1, 0.84, Ctrl.VTAIL]])
			_wing(st, Vector3(s * 1.1, -0.55, 4.6), Vector3(s * 1.55, -1.5, 6.9), Vector3(s * 1.55, -1.5, 7.6), Vector3(s * 1.1, -0.55, 6.9), 0.1, 0.04, PAINT, PAINT, 1.0)
			if s > 0.0:
				_loft(st, 0.0, 0.0, [[-10.4, 0.02, 0.02, 0.02, 2.0], [-8.2, 0.13, 0.11, 0.12, 2.0]], PAINT, 10)
		SHARK:            # 下垂胸鰭翼、背鰭、尾鰭；只有左側有一顆紅色光學「眼」
			_wing(st, Vector3(s * 1.0, 0.15, -2.0), Vector3(s * 5.8, -1.1, 3.0), Vector3(s * 5.5, -1.03, 4.0), Vector3(s * 1.0, 0.15, 3.0), 0.4, 0.09, PAINT, PAINT, 1.0, [[0.07, 0.48, Ctrl.FLAP], [0.52, 0.87, Ctrl.AILERON]])
			_wing(st, Vector3(s * 1.4, -0.05, 5.2), Vector3(s * 3.6, 0.5, 7.7), Vector3(s * 3.5, 0.48, 8.4), Vector3(s * 1.4, -0.05, 7.0), 0.16, 0.05, PAINT, PAINT, 1.0, [[0.0, 1.0, Ctrl.TAIL]])
			_loft(st, s * 0.36, -0.08, [[-8.0, 0.05, 0.05, 0.05, 2.0], [-7.2, 0.3, 0.3, 0.34, 2.2], [-5.4, 0.4, 0.4, 0.5, 2.3], [-3.4, 0.38, 0.3, 0.42, 2.3]], PAINT, 12)      # 鈍而寬的吻部
			if s > 0.0:
				_wing(st, Vector3(0, 0.75, 0.2), Vector3(0, 3.5, 4.4), Vector3(0, 3.25, 5.2), Vector3(0, 0.6, 3.6), 0.3, 0.07, PAINT, mark, 0.93)
				_wing(st, Vector3(0, 0.4, 5.6), Vector3(0, 2.1, 8.0), Vector3(0, 1.95, 8.6), Vector3(0, 0.2, 7.6), 0.18, 0.05, PAINT, PAINT, 1.0, [[0.1, 0.84, Ctrl.RUDDER]])
			else:
				_loft(st, -0.66, 0.22, [[-6.7, 0.06, 0.06, 0.06, 2.0], [-6.5, 0.24, 0.24, 0.24, 2.0], [-5.6, 0.2, 0.2, 0.2, 2.0], [-5.0, 0.03, 0.03, 0.03, 2.0]], METAL, 12)
				_loft(st, -0.68, 0.22, [[-6.78, 0.02, 0.02, 0.02, 2.0], [-6.72, 0.16, 0.16, 0.16, 2.0], [-6.6, 0.17, 0.17, 0.17, 2.0]], Color(1.0, 0.12, 0.06, 0.6), 12)
