class_name World
extends Node3D
## 天空、海面、島嶼、雲。

## 氣候： [天頂, 地平線, 霧, 低地, 高地, 岩石, 沙灘, 陽光]
const CLIMATES := [
	[Color(0.09, 0.27, 0.55), Color(0.72, 0.8, 0.86), Color(0.68, 0.77, 0.85), Color(0.2, 0.32, 0.16), Color(0.32, 0.38, 0.2), Color(0.4, 0.37, 0.33), Color(0.72, 0.66, 0.5), Color(1.0, 0.93, 0.82)],
	[Color(0.16, 0.34, 0.56), Color(0.9, 0.8, 0.66), Color(0.86, 0.77, 0.64), Color(0.62, 0.48, 0.3), Color(0.7, 0.5, 0.32), Color(0.5, 0.33, 0.23), Color(0.82, 0.72, 0.52), Color(1.0, 0.88, 0.7)],
	[Color(0.2, 0.33, 0.5), Color(0.8, 0.84, 0.88), Color(0.77, 0.82, 0.87), Color(0.72, 0.77, 0.8), Color(0.9, 0.93, 0.96), Color(0.36, 0.38, 0.42), Color(0.5, 0.52, 0.52), Color(0.95, 0.96, 1.0)],
]

var ocean: MeshInstance3D
var climate := 0
var env := Environment.new()             ## 以下給 Weather 調整
var sky := ProceduralSkyMaterial.new()
var sun := DirectionalLight3D.new()
var fog := 0.00005                       ## 霧的基本濃度；鑽進雲裡時會在這之上加濃
var _cloud_mat := ShaderMaterial.new()
var _hideouts: Array = []                ## 有遮蔽作用的雲 [中心, 半徑]
var _inside := 0.0


func _init(c := 0) -> void:
	climate = c


func _ready() -> void:
	var look: Array = CLIMATES[climate]
	var sky_mat := sky
	sky_mat.sky_top_color = look[0]
	sky_mat.sky_horizon_color = look[1]
	sky_mat.sky_curve = 0.11
	sky_mat.ground_bottom_color = look[1].lerp(Color(0.5, 0.62, 0.74), 0.5)   # 海面盡頭以下與霧同色，避免黑帶
	sky_mat.ground_horizon_color = look[1]
	sky_mat.ground_curve = 0.3
	sky_mat.sun_angle_max = 22.0
	sky_mat.sky_cover = _stars()
	sky_mat.sky_cover_modulate = Color(0, 0, 0, 0)
	var dome := Sky.new()
	dome.sky_material = sky_mat
	dome.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = dome
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = look[2]
	env.fog_density = 0.00005
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_hdr_threshold = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun.rotation_degrees = Vector3(-32, 140, 0)
	sun.light_color = look[7]
	sun.light_energy = 1.5
	add_child(sun)

	var n := FastNoiseLite.new()
	n.frequency = 0.02
	n.fractal_octaves = 4
	var tex := NoiseTexture2D.new()
	tex.noise = n
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.as_normal_map = true
	tex.bump_strength = 5.0
	var om := _sea_mat
	om.shader = load("res://shaders/ocean.gdshader")
	om.set_shader_parameter("waves", tex)
	var plane := PlaneMesh.new()
	plane.size = Vector2(90000, 90000)
	plane.material = om
	ocean = MeshInstance3D.new()
	ocean.mesh = plane
	add_child(ocean)

	Land.plan(climate)
	for i in Terrain.ISLANDS.size():
		_island(i)
	_ranges()
	_clouds()


const TIGHT := 0.4      ## 主島網格往戰場中心集中的程度，1 = 均勻

var _sea_mat := ShaderMaterial.new()
var _soil: Array[ShaderMaterial] = []      ## 要跟著更新雲影的地表材質


## 高度和地表分布分成一列一列，丟給各個核心同時算
func _island(idx: int) -> void:
	var at: Vector2 = Terrain.ISLANDS[idx][0]
	var radius: float = Terrain.ISLANDS[idx][1]
	var main := idx == Terrain.BASE_ISLAND
	var RES := clampi(int(radius / 45.0), 200, 288) if main else 96
	var tight := TIGHT if main and radius > 6000.0 else 1.0
	var N := RES + 1
	var axis := PackedFloat32Array()
	for i in N:
		axis.append(Land.warp(float(i) / RES * 2.0 - 1.0, tight) * radius)
	Terrain.island_height(idx, 0, 0)      # 先在主執行緒建好雜訊
	var rows := []
	rows.resize(N)
	var job := WorkerThreadPool.add_group_task(func(z: int) -> void:
		var row := PackedFloat32Array()
		row.resize(N)
		for x in N:
			row[x] = Terrain.island_height(idx, axis[x], axis[z])
		rows[z] = row, N, -1, true)
	WorkerThreadPool.wait_for_group_task_completion(job)
	var h := PackedFloat32Array()
	for r: PackedFloat32Array in rows:
		h.append_array(r)
	if main:
		Land.remember(h, RES, radius)
	var parts := []
	parts.resize(N)
	job = WorkerThreadPool.add_group_task(func(z: int) -> void: parts[z] = _row(z, N, axis, h, main), N, -1, true)
	WorkerThreadPool.wait_for_group_task_completion(job)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var depth := PackedByteArray()
	var index := PackedInt32Array()
	for p: Array in parts:
		verts.append_array(p[0])
		normals.append_array(p[1])
		colors.append_array(p[2])
		depth.append_array(p[3])
		index.append_array(p[4])
	if main:
		Land._cover = colors
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = verts
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_COLOR] = colors
	data[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	mesh.surface_set_material(0, _soil_mat(Terrain.ISLANDS[idx][2]))
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = Vector3(at.x, 0, at.y)
	add_child(mi)

	var shore := ShaderMaterial.new()
	shore.shader = load("res://shaders/shore.gdshader")
	shore.set_shader_parameter("depth_map", ImageTexture.create_from_image(Image.create_from_data(N, N, false, Image.FORMAT_L8, depth)))
	shore.set_shader_parameter("noise", ground_noise())
	shore.set_shader_parameter("tight", tight)
	shore.render_priority = -2      # 先畫淺灘，雲才會蓋在上面
	var sheet := PlaneMesh.new()
	sheet.size = Vector2.ONE * radius * 2.0
	sheet.material = shore
	var water := MeshInstance3D.new()
	water.mesh = sheet
	water.position = Vector3(at.x, 0.8, at.y)
	add_child(water)


static func _row(z: int, N: int, axis: PackedFloat32Array, h: PackedFloat32Array, main: bool) -> Array:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var depth := PackedByteArray()
	var index := PackedInt32Array()
	var last := N - 1
	for x in N:
		var i := z * N + x
		var y := h[i]
		var x0 := maxi(x - 1, 0)
		var x1 := mini(x + 1, last)
		var z0 := maxi(z - 1, 0)
		var z1 := mini(z + 1, last)
		var up := Vector3(-(h[z * N + x1] - h[z * N + x0]) / (axis[x1] - axis[x0]), 1.0, -(h[z1 * N + x] - h[z0 * N + x]) / (axis[z1] - axis[z0])).normalized()
		verts.append(Vector3(axis[x], y if y > 0.0 else y * 9.0, axis[z]))      # 水下加深，海岸線才乾淨
		normals.append(up)
		colors.append(Land.cover(axis[x], axis[z], y, 1.0 - up.y, main))
		depth.append(int(clampf(1.0 + y / 17.0, 0.0, 1.0) * 255.0))
		if x < last and z < last and maxf(maxf(y, h[i + 1]), maxf(h[i + N], h[i + N + 1])) > -5.0:
			index.append_array([i, i + 1, i + N + 1, i, i + N + 1, i + N])
	return [verts, normals, colors, depth, index]


func _soil_mat(height: float) -> ShaderMaterial:
	var look: Array = CLIMATES[climate]
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/terrain.gdshader")
	mat.set_shader_parameter("low", look[3])
	mat.set_shader_parameter("high", look[4])
	mat.set_shader_parameter("rock", look[5])
	mat.set_shader_parameter("sand", look[6])
	mat.set_shader_parameter("peak", maxf(height, 300.0))
	mat.set_shader_parameter("noise", ground_noise())
	mat.set_shader_parameter("bumps", ground_bumps())
	mat.set_shader_parameter("dry", 1.0 if climate == 1 else 0.0)
	mat.set_shader_parameter("snow", [680.0, 99999.0, -200.0][climate])
	mat.set_shader_parameter("origin", Vector2(Terrain.BASE.x, Terrain.BASE.z))
	_soil.append(mat)
	return mat


## 海平線上的遠山：戰場外圍一圈起伏的稜線，隔著空氣只剩淡淡的層次
func _ranges() -> void:
	var n := FastNoiseLite.new()
	n.seed = Terrain.place + 60
	n.frequency = 1.0
	n.fractal_octaves = 4
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color(0.4, 0, 0, 0))
	var open := 0.12 if Terrain.shape in ["sea", "isles", "bay"] else -0.22      # 臨海的戰場只有幾段看得到陸地
	for ring in 2:
		var far := 23500.0 + ring * 4200.0
		var tall := [900.0, 1900.0][ring] as float
		var top := func(k: int, out: float) -> Vector3:
			var a := TAU * k / 200.0
			var d := Vector3(cos(a), 0, sin(a))
			var gate := smoothstep(open, open + 0.3, n.get_noise_2d(d.x * 0.9 + ring * 7.0, d.z * 0.9))
			var y := (0.45 + 0.75 * absf(n.get_noise_2d(d.x * 6.0 + ring * 3.0, d.z * 6.0)) + 0.35 * n.get_noise_2d(d.x * 19.0, d.z * 19.0)) * tall * gate
			return d * (far + out * 2600.0) + Vector3.UP * (y * (1.0 - absf(out)) - 60.0 + 40.0 * gate)
		for k in 200:
			for side: float in [-1.0, 0.0]:
				var q := [top.call(k, side), top.call(k + 1, side), top.call(k + 1, side + 1.0), top.call(k, side + 1.0)]
				if maxf(maxf(q[0].y, q[1].y), maxf(q[2].y, q[3].y)) < 0.0:
					continue
				for i: int in [0, 1, 2, 0, 2, 3]:
					st.add_vertex(q[i])
	st.index()
	st.generate_normals(true)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _soil_mat(1500.0)
	if climate == 0:
		_soil[-1].set_shader_parameter("snow", 1500.0)
	mi.position = Vector3(0, 0, -2000)
	add_child(mi)


static var _bumps: NoiseTexture2D


## 地表凹凸：稜線狀雜訊轉成的法線貼圖
static func ground_bumps() -> NoiseTexture2D:
	if _bumps == null:
		var n := FastNoiseLite.new()
		n.seed = 9
		n.frequency = 0.011
		n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
		n.fractal_octaves = 5
		_bumps = NoiseTexture2D.new()
		_bumps.noise = n
		_bumps.seamless = true
		_bumps.as_normal_map = true
		_bumps.bump_strength = 9.0
		_bumps.width = 512
		_bumps.height = 512
	return _bumps


static var _ground_noise: NoiseTexture2D


## 地表、浪花、跑道共用的雜訊貼圖
static func ground_noise() -> NoiseTexture2D:
	if _ground_noise == null:
		var n := FastNoiseLite.new()
		n.frequency = 0.013
		n.fractal_octaves = 5
		_ground_noise = NoiseTexture2D.new()
		_ground_noise.noise = n
		_ground_noise.seamless = true
		_ground_noise.width = 512
		_ground_noise.height = 512
	return _ground_noise


static var _puff: ImageTexture


## 柔邊煙團貼圖，雲和爆炸共用
static func puff_texture() -> ImageTexture:
	if _puff:
		return _puff
	var img := Image.create(128, 128, true, Image.FORMAT_RGBA8)
	var n := FastNoiseLite.new()
	n.frequency = 0.022
	n.fractal_octaves = 4
	for y in 128:
		for x in 128:
			var r := Vector2(x - 63.5, y - 63.5).length() / 63.5
			var a := clampf((1.0 - r) * 1.5 + n.get_noise_2d(x, y) * 0.9 - 0.12, 0.0, 1.0) * smoothstep(1.0, 0.75, r)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	_puff = ImageTexture.create_from_image(img)
	return _puff


## 鏡頭在雲裡時整片變白，出雲立刻放晴；雲隨風移動，厚薄也慢慢改變
func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var deep := 0.0
	var drift := Terrain.cloud_drift
	_fluff.position = drift
	_age += dt
	if cam:
		var eye := cam.global_position - drift
		for c: Array in _hideouts:
			var off: Vector3 = (eye - c[0]) / float(c[1])
			off.y /= 0.62
			deep = maxf(deep, 1.0 - smoothstep(0.62, 0.95, off.length()))
		_sort_t -= dt
		if _sort_t <= 0.0:
			_sort_t = 0.22
			_sort_clouds(eye)
	_inside = move_toward(_inside, deep, dt * 3.5)
	env.fog_density = lerpf(fog, 0.011 * (0.8 + 0.35 * sin(_age * 7.0) * sin(_age * 2.3)), _inside * _inside)      # 雲裡濃淡不均，看得出在往前衝
	env.fog_sky_affect = _inside
	_cloud_mat.set_shader_parameter("thin", 0.35 + 0.35 * sin(_age * 0.021 + climate))
	_cloud_mat.set_shader_parameter("sun_dir", sun.global_basis.z)
	_cloud_mat.set_shader_parameter("sun_tint", sun.light_color.lerp(Color.WHITE, 0.35).lerp(Color(0.66, 0.69, 0.74), _dull))
	_cloud_mat.set_shader_parameter("deep", (Color(0.6, 0.55, 0.58) if climate == 1 else Color(0.47, 0.55, 0.68)).lerp(Color(0.34, 0.37, 0.43), _dull))
	_cloud_mat.set_shader_parameter("silver", 1.0 - _dull)
	_sea_mat.set_shader_parameter("rim", sky.ground_horizon_color.lerp(env.fog_light_color, _inside))
	_sea_mat.set_shader_parameter("mist", env.fog_light_color)
	_sea_mat.set_shader_parameter("density", env.fog_density)
	for m in _soil:
		m.set_shader_parameter("cloud_shift", Vector2(drift.x, drift.z))


## 雲的明暗，陰天時由 Weather 調暗
func cloud_shade(k: float) -> void:
	_cloud_mat.set_shader_parameter("shade", k)
	_dull = clampf((1.0 - k) / 0.35, 0.0, 1.0)      # 陰天時受光面和暗部都收成灰色
	_cirrus.set_shader_parameter("amount", 0.6 * smoothstep(0.6, 1.0, k))


## 星空貼圖，夜裡疊在天空上
static func _stars() -> ImageTexture:
	var img := Image.create(2048, 1024, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 2200:
		var y := int(acos(rng.randf_range(-0.15, 1.0)) / PI * 1023.0)      # 天頂不會擠成一團
		var b := pow(rng.randf(), 5.0) * 0.75 + 0.1
		img.set_pixel(rng.randi() % 2048, y, Color(b * rng.randf_range(0.8, 1.0), b * 0.93, b))
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------- 雲

const FLOATS := 20                       ## MultiMesh 每個實例的資料量：變換 12、顏色 4、自訂 4
const LOOKS: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]

var _banks: Array = []                   ## 每朵雲預先排好的資料：六個觀看方向各一份、遠看用的精簡版
var _puffs := MultiMesh.new()
var _fluff := MultiMeshInstance3D.new()
var _sort_t := 0.0
var _cirrus := ShaderMaterial.new()
var _age := 0.0
var _dull := 0.0


## 照 Terrain.clouds 畫（模擬用同一份來遮蔽）。低層扁平、中層是平底堆疊的積雲、高層往上長
func _clouds() -> void:
	_cloud_mat.shader = load("res://shaders/cloud.gdshader")
	_cloud_mat.set_shader_parameter("puff", puff_texture())
	_cloud_mat.set_shader_parameter("noise", ground_noise())
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	_hideouts = Terrain.clouds
	if _hideouts.is_empty():
		for c in 40:
			_hideouts.append([Vector3(rng.randf_range(-14000, 14000), rng.randf_range(1400, 4600), rng.randf_range(-14000, 14000)), rng.randf_range(380, 1100)])
	var total := 0
	for c: Array in _hideouts:
		_banks.append(_bank(c[0], c[1], rng))
		total += _banks[-1][0].size() / FLOATS
	var quad := QuadMesh.new()
	quad.material = _cloud_mat
	_puffs.transform_format = MultiMesh.TRANSFORM_3D
	_puffs.use_colors = true
	_puffs.use_custom_data = true
	_puffs.mesh = quad
	_puffs.instance_count = total
	_puffs.visible_instance_count = 0
	_fluff.multimesh = _puffs
	_fluff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fluff.custom_aabb = AABB(Vector3(-30000, -2000, -30000), Vector3(60000, 14000, 60000))
	add_child(_fluff)
	_shadow_map()

	_cirrus.render_priority = -1
	_cirrus.shader = load("res://shaders/cirrus.gdshader")
	_cirrus.set_shader_parameter("noise", ground_noise())
	_cirrus.set_shader_parameter("wind", Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)))
	var sheet := PlaneMesh.new()
	sheet.size = Vector2.ONE * 90000.0
	sheet.material = _cirrus
	var veil := MeshInstance3D.new()
	veil.mesh = sheet
	veil.position.y = 12500.0
	add_child(veil)


## 一朵雲的所有雲團 [位置（相對雲心、以半徑為 1）, 大小]，整體不超出遮蔽判定的橢球
func _heap(y: float, radius: float, rng: RandomNumberGenerator) -> Array:
	var out := []
	var n := clampi(int(8.0 + radius / 55.0), 13, 30)
	if y < 2400.0:      # 雲海：鋪開的薄層，偶爾隆起
		for i in n:
			var d := Vector2.from_angle(i * 2.4) * sqrt((i + 0.5) / n) * 0.86
			out.append([Vector3(d.x, rng.randf_range(-0.16, 0.1) + 0.2 * float(rng.randf() < 0.22), d.y), rng.randf_range(0.55, 0.85)])
		return out
	for i in int(n * 0.36):      # 平底
		var d := Vector2.from_angle(i * 2.4) * sqrt((i + 0.5) / (n * 0.36)) * 0.74
		out.append([Vector3(d.x, rng.randf_range(-0.34, -0.24), d.y), rng.randf_range(0.5, 0.72)])
	var heads := []      # 幾個往上鼓的雲頭，大小不一
	for i in 2 + int(radius > 700.0) + int(radius > 1100.0):
		var d := Vector2.from_angle(rng.randf() * TAU) * (0.0 if i == 0 else rng.randf_range(0.3, 0.52))
		heads.append([Vector3(d.x, 0.1 if i == 0 else rng.randf_range(-0.1, 0.02), d.y), 0.42 if i == 0 else rng.randf_range(0.24, 0.34)])
	while out.size() < n:
		var h: Array = heads[out.size() % heads.size()]
		var d := Vector3(rng.randfn(), absf(rng.randfn()) * 1.1 - 0.25, rng.randfn()).normalized()
		out.append([h[0] + d * float(h[1]) * Vector3(1, 0.95, 1), rng.randf_range(0.34, 0.56) * (0.75 + float(h[1]))])
	return out


func _bank(centre: Vector3, radius: float, rng: RandomNumberGenerator) -> Array:
	var heap := _heap(centre.y, radius, rng)
	var made := []
	for i in heap.size():
		var at: Vector3 = heap[i][0]
		made.append([at, _pack(centre + at * radius, float(heap[i][1]) * radius * 1.42, at, 0.95, rng.randf())])
	var out := []
	for look in LOOKS:      # 由遠到近
		made.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Vector3).dot(look) > (b[0] as Vector3).dot(look))
		var all := PackedFloat32Array()
		for m: Array in made:
			all.append_array(m[1])
		out.append(all)
	var few := PackedFloat32Array()      # 遠看：三分之一的雲團，各放大一些
	heap.sort_custom(func(a: Array, b: Array) -> bool: return a[0].y < b[0].y)
	for i in range(0, heap.size(), 3):
		var at: Vector3 = heap[i][0]
		few.append_array(_pack(centre + at * radius, float(heap[i][1]) * radius * 1.9, at, 0.95, rng.randf()))
	out.append(few)
	return out


static func _pack(at: Vector3, size: float, lump: Vector3, alpha: float, r: float) -> PackedFloat32Array:
	return PackedFloat32Array([size, 0, 0, at.x, 0, size * 0.8, 0, at.y, 0, 0, 1, at.z, 1, 1, 1, alpha, lump.x, lump.y * 1.5, lump.z, r])


## 整朵雲由遠到近排好再送出；朵內的順序事先算好了，所以每次只是接起來
func _sort_clouds(eye: Vector3) -> void:
	var order := []
	for i in _hideouts.size():
		var off: Vector3 = _hideouts[i][0] - eye
		order.append([off.length_squared(), i, off])
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var all := PackedFloat32Array()
	for o: Array in order:
		if o[0] > 6.4e8:
			continue
		var pick := 6
		if o[0] < 6.4e7:
			var off: Vector3 = o[2]
			var axis := off.abs().max_axis_index()
			pick = axis * 2 + int(off[axis] < 0.0)
		all.append_array(_banks[o[1]][pick])
	var n := all.size() / FLOATS
	all.resize(_puffs.instance_count * FLOATS)
	_puffs.buffer = all
	_puffs.visible_instance_count = n


## 雲影貼圖：四十公里見方，只畫一次，之後跟著雲一起平移
func _shadow_map() -> void:
	var img := Image.create(256, 256, false, Image.FORMAT_L8)
	var slant := sun.basis.z / maxf(sun.basis.z.y, 0.2)
	for c: Array in _hideouts:
		var at: Vector3 = c[0]
		var p := (Vector2(at.x, at.z) - Vector2(slant.x, slant.z) * at.y) / 40000.0 * 256.0 + Vector2(128, 128)
		var r := float(c[1]) * 0.95 / 40000.0 * 256.0
		for y in range(maxi(int(p.y - r) - 1, 0), mini(int(p.y + r) + 2, 256)):
			for x in range(maxi(int(p.x - r) - 1, 0), mini(int(p.x + r) + 2, 256)):
				var k := (1.0 - smoothstep(0.35, 1.0, Vector2(x, y).distance_to(p) / r)) * 0.8
				img.set_pixel(x, y, Color(maxf(img.get_pixel(x, y).r, k), 0, 0))
	var tex := ImageTexture.create_from_image(img)
	for m in _soil:
		m.set_shader_parameter("cloud_map", tex)


