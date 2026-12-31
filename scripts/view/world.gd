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


func _init(c := 0) -> void:
	climate = c


func _ready() -> void:
	var look: Array = CLIMATES[climate]
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = look[0]
	sky_mat.sky_horizon_color = look[1]
	sky_mat.sky_curve = 0.11
	sky_mat.ground_bottom_color = look[1].lerp(Color(0.5, 0.62, 0.74), 0.5)   # 海面盡頭以下與霧同色，避免黑帶
	sky_mat.ground_horizon_color = look[1]
	sky_mat.ground_curve = 0.3
	sky_mat.sun_angle_max = 22.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = look[2]
	env.fog_density = 0.00007
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_hdr_threshold = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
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
	var om := ShaderMaterial.new()
	om.shader = load("res://shaders/ocean.gdshader")
	om.set_shader_parameter("waves", tex)
	var plane := PlaneMesh.new()
	plane.size = Vector2(60000, 60000)
	plane.material = om
	ocean = MeshInstance3D.new()
	ocean.mesh = plane
	add_child(ocean)

	for i in Terrain.ISLANDS.size():
		_island(i)
	_clouds()


func _island(idx: int) -> void:
	var at: Vector2 = Terrain.ISLANDS[idx][0]
	var radius: float = Terrain.ISLANDS[idx][1]
	var height: float = Terrain.ISLANDS[idx][2]
	var RES := clampi(int(radius / 52.0), 96, 176)      # 大陸塊要更密，否則台地邊緣會糊掉
	var look: Array = CLIMATES[climate]
	var h := PackedFloat32Array()
	h.resize((RES + 1) * (RES + 1))
	for z in RES + 1:
		for x in RES + 1:
			h[z * (RES + 1) + x] = Terrain.island_height(idx, (float(x) / RES * 2.0 - 1.0) * radius, (float(z) / RES * 2.0 - 1.0) * radius)
	var N := RES + 1
	var step := radius * 2.0 / RES
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	verts.resize(N * N)
	normals.resize(N * N)
	var depth := PackedByteArray()
	depth.resize(N * N)
	for z in N:
		for x in N:
			var i := z * N + x
			verts[i] = Vector3(x * step - radius, h[i] if h[i] > 0.0 else h[i] * 9.0, z * step - radius)      # 水下加深，海岸線才乾淨
			var dx := h[i + 1 if x < RES else i] - h[i - 1 if x > 0 else i]
			var dz := h[i + N if z < RES else i] - h[i - N if z > 0 else i]
			normals[i] = Vector3(-dx, 2.0 * step, -dz).normalized()
			depth[i] = int(clampf(1.0 + h[i] / 17.0, 0.0, 1.0) * 255.0)
	var index := PackedInt32Array()
	for z in RES:
		for x in RES:
			var i := z * N + x
			if maxf(maxf(h[i], h[i + 1]), maxf(h[i + N], h[i + N + 1])) > -5.0:
				index.append_array([i, i + 1, i + N + 1, i, i + N + 1, i + N])
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = verts
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/terrain.gdshader")
	mat.set_shader_parameter("low", look[3])
	mat.set_shader_parameter("high", look[4])
	mat.set_shader_parameter("rock", look[5])
	mat.set_shader_parameter("sand", look[6])
	mat.set_shader_parameter("peak", height)
	mat.set_shader_parameter("woods", [1.0, 0.12, 0.6][climate])
	mat.set_shader_parameter("noise", ground_noise())
	mat.set_shader_parameter("farms", 1.0 if Terrain.shape == "plain" and climate != 2 else 0.0)
	mat.set_shader_parameter("snow", 620.0 if Terrain.shape in ["mountain", "crater"] and climate == 0 else 99999.0)
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = Vector3(at.x, 0, at.y)
	add_child(mi)

	var shore := ShaderMaterial.new()
	shore.shader = load("res://shaders/shore.gdshader")
	shore.set_shader_parameter("depth_map", ImageTexture.create_from_image(Image.create_from_data(N, N, false, Image.FORMAT_L8, depth)))
	shore.set_shader_parameter("noise", ground_noise())
	var sheet := PlaneMesh.new()
	sheet.size = Vector2.ONE * radius * 2.0
	sheet.material = shore
	var water := MeshInstance3D.new()
	water.mesh = sheet
	water.position = Vector3(at.x, 0.8, at.y)
	add_child(water)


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


func _clouds() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/cloud.gdshader")
	mat.set_shader_parameter("puff", puff_texture())
	var quad := QuadMesh.new()
	quad.material = mat
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	const CLOUDS := 60
	const PUFFS := 9
	mm.instance_count = CLOUDS * PUFFS
	for c in CLOUDS:
		var centre := Vector3(rng.randf_range(-10000, 10000), rng.randf_range(1100, 2000), rng.randf_range(-10000, 10000))
		if c % 4 == 0:
			centre.y = rng.randf_range(2900, 4200)
		var size := rng.randf_range(330, 800)
		for p in PUFFS:
			var at := centre + Vector3(rng.randf_range(-1, 1) * size, rng.randf_range(-0.1, 0.22) * size, rng.randf_range(-0.6, 0.6) * size)
			var s := size * rng.randf_range(0.5, 1.1)
			mm.set_instance_transform(c * PUFFS + p, Transform3D(Basis.from_scale(Vector3(s, s * 0.6, 1)), at))
			var g := rng.randf_range(0.93, 1.0)
			mm.set_instance_color(c * PUFFS + p, Color(g, g, g, rng.randf_range(0.5, 0.85)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-12000, 0, -12000), Vector3(24000, 6000, 24000))
	add_child(mi)
