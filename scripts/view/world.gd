class_name World
extends Node3D
## 天空、海面、島嶼、雲。

var ocean: MeshInstance3D


func _ready() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.09, 0.27, 0.55)
	sky_mat.sky_horizon_color = Color(0.72, 0.8, 0.86)
	sky_mat.sky_curve = 0.11
	sky_mat.ground_bottom_color = Color(0.6, 0.7, 0.79)   # 海面盡頭以下與霧同色，避免黑帶
	sky_mat.ground_horizon_color = Color(0.72, 0.8, 0.86)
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
	env.fog_light_color = Color(0.68, 0.77, 0.85)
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
	sun.light_color = Color(1.0, 0.93, 0.82)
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

	for d: Array in [[Vector2(-1500, -900), 1900.0, 620.0, 3], [Vector2(2700, 1400), 1300.0, 420.0, 8],
			[Vector2(900, -4300), 2300.0, 850.0, 14], [Vector2(-4600, 3000), 1700.0, 560.0, 21]]:
		_island(d[0], d[1], d[2], d[3])
	_clouds()


func _island(at: Vector2, radius: float, height: float, noise_seed: int) -> void:
	var n := FastNoiseLite.new()
	n.seed = noise_seed
	n.frequency = 1.6 / radius
	n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	n.fractal_octaves = 5
	const RES := 72
	var h := PackedFloat32Array()
	h.resize((RES + 1) * (RES + 1))
	for z in RES + 1:
		for x in RES + 1:
			var p := Vector2(x, z) / RES * 2.0 - Vector2.ONE
			var fall := clampf(1.0 - p.length() * (1.0 + 0.25 * n.get_noise_2d(p.x * radius * 0.5, 999.0)), 0.0, 1.0)
			var v := 0.5 + 0.5 * n.get_noise_2d(p.x * radius, p.y * radius)
			h[z * (RES + 1) + x] = fall * fall * (3.0 - 2.0 * fall) * (0.25 + v) * height - 18.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for z in RES:
		for x in RES:
			var q: Array[Vector3] = []
			for o: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				q.append(Vector3((float(x + o.x) / RES * 2.0 - 1.0) * radius, h[(z + o.y) * (RES + 1) + x + o.x],
					(float(z + o.y) / RES * 2.0 - 1.0) * radius))
			if maxf(maxf(q[0].y, q[1].y), maxf(q[2].y, q[3].y)) < -5.0:
				continue
			for t: Array in [[0, 1, 2], [0, 2, 3]]:
				var a := q[t[0]]
				var b := q[t[1]]
				var c := q[t[2]]
				var up := absf((b - a).cross(c - a).normalized().y)
				var y := (a.y + b.y + c.y) / 3.0
				var col := Color(0.2, 0.32, 0.16).lerp(Color(0.32, 0.38, 0.2), clampf(y / height, 0, 1))
				if up < 0.78:
					col = Color(0.4, 0.37, 0.33)
				if y < 10.0:
					col = Color(0.72, 0.66, 0.5)
				for v: Vector3 in [a, b, c]:
					st.set_color(col)
					st.add_vertex(v)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.position = Vector3(at.x, 0, at.y)
	add_child(mi)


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
	const CLOUDS := 46
	const PUFFS := 6
	mm.instance_count = CLOUDS * PUFFS
	for c in CLOUDS:
		var centre := Vector3(rng.randf_range(-8000, 8000), rng.randf_range(900, 1500), rng.randf_range(-8000, 8000))
		if c % 4 == 0:
			centre.y = rng.randf_range(2300, 3100)
		var size := rng.randf_range(330, 800)
		for p in PUFFS:
			var at := centre + Vector3(rng.randf_range(-1, 1) * size, rng.randf_range(-0.1, 0.22) * size, rng.randf_range(-0.6, 0.6) * size)
			var s := size * rng.randf_range(0.7, 1.25)
			mm.set_instance_transform(c * PUFFS + p, Transform3D(Basis.from_scale(Vector3(s, s * 0.6, 1)), at))
			var g := rng.randf_range(0.93, 1.0)
			mm.set_instance_color(c * PUFFS + p, Color(g, g, g, rng.randf_range(0.5, 0.85)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-10000, 0, -10000), Vector3(20000, 5000, 20000))
	add_child(mi)
