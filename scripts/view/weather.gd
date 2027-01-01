class_name Weather
extends Node3D
## 天氣與夜間。建立後呼叫 set_weather(種類, 強度) 與 set_night(0~1)，會平滑過渡。
## 種類： clear 晴、cloudy 多雲、rain 雨、storm 雷雨、fog 霧、snow 雪。純畫面，不影響模擬。

signal lightning(pos: Vector3)      ## 打雷的位置，給音效用

## 各種天氣： [天空變灰, 雲幕濃度, 能見度倍率（越大越霧）, 陽光, 雨, 雪, 灰階明暗]
const KINDS := {
	"clear": [0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 1.0],
	"cloudy": [0.55, 0.72, 1.35, 0.62, 0.0, 0.0, 0.92],
	"rain": [0.88, 0.95, 2.7, 0.34, 1.0, 0.0, 0.66],
	"storm": [1.0, 1.0, 3.2, 0.2, 1.0, 0.0, 0.42],
	"fog": [0.8, 0.5, 6.5, 0.5, 0.0, 0.0, 1.0],
	"snow": [0.85, 0.9, 4.0, 0.5, 0.0, 1.0, 0.98],
}
const NIGHT_TOP := Color(0.014, 0.026, 0.066)
const NIGHT_LOW := Color(0.07, 0.105, 0.175)
const RAIN_FALL := Vector3(6.0, -34.0, 3.0)
const SNOW_FALL := Vector3(5.0, -5.5, 2.0)

var kind := "clear"
var sfx: Sfx
var cockpit := false                ## 座艙視角時才顯示擋風罩上的水痕
var _world: World
var _now: Array = [0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 1.0]
var _goal: Array = _now.duplicate()
var _night := 0.0
var _night_goal := 0.0
var _deck_mat := ShaderMaterial.new()
var _drops := ShaderMaterial.new()
var _fall := MultiMeshInstance3D.new()
var _glass := ColorRect.new()
var _glass_mat := ShaderMaterial.new()
var _bolt := MeshInstance3D.new()
var _bolt_mat := StandardMaterial3D.new()
var _flash := 0.0
var _next_bolt := 4.0
var _drift := Vector3.ZERO
var _eye := Vector3.ZERO
var _speed := Vector3.ZERO


func _init(world: World) -> void:
	_world = world


func _ready() -> void:
	_deck_mat.render_priority = -1
	_deck_mat.shader = load("res://shaders/overcast.gdshader")
	_deck_mat.set_shader_parameter("noise", World.ground_noise())
	var sheet := PlaneMesh.new()
	sheet.size = Vector2.ONE * 64000.0
	sheet.material = _deck_mat
	var deck := MeshInstance3D.new()
	deck.mesh = sheet
	deck.position.y = 6400.0
	deck.name = "Deck"
	add_child(deck)

	_drops.shader = load("res://shaders/precipitation.gdshader")
	var quad := QuadMesh.new()
	quad.material = _drops
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = 1100
	_fall.multimesh = mm
	_fall.custom_aabb = AABB(Vector3.ONE * -30000.0, Vector3.ONE * 60000.0)
	_fall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_fall)

	_bolt_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bolt_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bolt_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bolt_mat.disable_fog = true
	_bolt.mesh = ImmediateMesh.new()
	_bolt.material_override = _bolt_mat
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bolt)

	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	_glass_mat.shader = load("res://shaders/windshield.gdshader")
	_glass.material = _glass_mat
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glass.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_glass)
	_apply(0.0)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("night", 0.0)
	RenderingServer.global_shader_parameter_set("air_light", Vector3.ONE)


## strength 0~1；now = true 立刻切換（開場用），否則約 8 秒過渡
func set_weather(k: String, strength := 1.0, now := false) -> void:
	if k == "cloud":      # 任務資料裡的寫法
		k = "cloudy"
	kind = k
	_goal = []
	for i in KINDS.clear.size():
		_goal.append(lerpf(KINDS.clear[i], KINDS[k][i], clampf(strength, 0.0, 1.0)))
	if now:
		_now = _goal.duplicate()
	if is_inside_tree():
		_apply(0.0)


func set_night(amount: float, now := false) -> void:
	_night_goal = clampf(amount, 0.0, 1.0)
	if now:
		_night = _night_goal
	if is_inside_tree():
		_apply(0.0)


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)      # 卡一下也不會把閃電整個跳過
	for i in _now.size():
		_now[i] = move_toward(_now[i], _goal[i], dt * absf(_goal[i] - _now[i]) * 0.5 + dt * 0.01)
	_night = move_toward(_night, _night_goal, dt * 0.08)
	_apply(dt)


func _apply(dt: float) -> void:
	var grey: float = _now[0]
	var look: Array = World.CLIMATES[_world.climate]
	var dull := Color(0.56, 0.6, 0.65) * float(_now[6])
	var low := (look[1] as Color).lerp(Color(0.7, 0.735, 0.77) * float(_now[6]), grey)
	var top := (look[0] as Color).lerp(dull, grey)
	var haze := (look[2] as Color).lerp(Color(0.68, 0.72, 0.76) * float(_now[6]), grey)
	top = top.lerp(NIGHT_TOP, _night)
	low = low.lerp(NIGHT_LOW, _night)
	haze = haze.lerp(NIGHT_LOW * 0.9, _night)
	_flash = maxf(0.0, _flash - dt * (3.2 if _flash > 0.35 else 1.1))
	var lit := _flash * _flash
	var sky := _world.sky
	sky.sky_top_color = top + Color(0.3, 0.34, 0.42) * lit
	sky.sky_horizon_color = low + Color(0.3, 0.34, 0.42) * lit
	sky.ground_horizon_color = low + Color(0.3, 0.34, 0.42) * lit
	sky.ground_bottom_color = low + Color(0.3, 0.34, 0.42) * lit
	sky.sky_cover_modulate = Color(1, 1, 1, 1) * _night * (1.0 - grey)
	var env := _world.env
	env.fog_light_color = haze + Color(0.22, 0.25, 0.32) * lit
	_world.fog = 0.00005 * float(_now[2])
	env.ambient_light_energy = lerpf(0.9, 2.3, _night) + lit * 1.6
	var sun := _world.sun
	sun.light_color = (look[7] as Color).lerp(Color(0.55, 0.68, 1.0), _night)      # 夜裡當作月光
	sun.light_energy = maxf(lerpf(1.5, 0.62, _night) * float(_now[3]), 0.36 * _night)      # 夜裡再暗也看得見機體輪廓
	var air := lerpf(1.0, 0.13, _night) * lerpf(1.0, 0.72, grey * (1.0 - float(_now[6]) * 0.5))
	var vapour := Vector3(air, air * lerpf(1.0, 1.12, _night), air * lerpf(1.0, 1.42, _night)) + Vector3(0.5, 0.56, 0.7) * lit
	RenderingServer.global_shader_parameter_set("night", _night)
	RenderingServer.global_shader_parameter_set("air_light", vapour)
	_world.cloud_shade(lerpf(1.0, 0.55, grey * (1.0 - float(_now[6]) * 0.6)))
	get_node("Deck").visible = _now[1] > 0.02
	_deck_mat.set_shader_parameter("cover", _now[1])
	_deck_mat.set_shader_parameter("shade", dull.lerp(NIGHT_LOW * 0.7, _night))
	_deck_mat.set_shader_parameter("horizon", low)
	_deck_mat.set_shader_parameter("flash", lit)
	_precipitate(dt)
	_storm(dt)


func _precipitate(dt: float) -> void:
	var rain: float = _now[4]
	var snow: float = _now[5]
	var cam := get_viewport().get_camera_3d()
	_fall.visible = maxf(rain, snow) > 0.02 and cam != null
	_glass.visible = cockpit and _fall.visible
	if not _fall.visible:
		return
	var white := snow > rain
	var fall := SNOW_FALL if white else RAIN_FALL
	var eye := cam.global_position
	if dt > 0.0:
		var v := (eye - _eye) / dt
		if v.length() < 1500.0:      # 換鏡頭的瞬間不算速度
			_speed = _speed.lerp(v, 1.0 - exp(-10.0 * dt))
	_eye = eye
	var box := 52.0
	_drift += fall * dt
	_drift = Vector3(fposmod(_drift.x, box), fposmod(_drift.y, box), fposmod(_drift.z, box))
	var rel := fall - _speed
	_drops.set_shader_parameter("drift", _drift)
	_drops.set_shader_parameter("half_box", box * 0.5)
	_drops.set_shader_parameter("streak", rel.normalized() * clampf(rel.length() * 0.026, 1.3, 6.0))
	_drops.set_shader_parameter("flake", 1.0 if white and rel.length() < 90.0 else 0.0)      # 飛得快時雪也拉成線
	_drops.set_shader_parameter("width", 0.055 if white else 0.018)
	_drops.set_shader_parameter("amount", maxf(rain, snow))
	_drops.set_shader_parameter("tint", Color(0.95, 0.97, 1.0, 0.8) if white else Color(0.72, 0.79, 0.87, lerpf(0.42, 0.17, smoothstep(60.0, 280.0, rel.length()))))      # 高速時雨絲變長，淡一點才不會蓋住戰況
	_glass_mat.set_shader_parameter("amount", rain if not white else snow * 0.35)
	_glass_mat.set_shader_parameter("speed", clampf(_speed.length() / 260.0, 0.4, 2.0))
	_glass_mat.set_shader_parameter("light", Vector3.ONE * lerpf(1.0, 0.35, _night))


func _storm(dt: float) -> void:
	_bolt_mat.albedo_color = Color(1.5, 1.7, 2.2, clampf(_flash * 1.8 - 0.5, 0.0, 1.0))
	_bolt.visible = _flash > 0.28
	if kind != "storm" or dt <= 0.0:
		return
	_next_bolt -= dt
	if _next_bolt <= 0.0:
		_next_bolt = randf_range(2.5, 11.0)
		strike()


## 立刻打一道閃電，位置在鏡頭前方遠處
func strike() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	var dir := Vector3(-cam.global_basis.z.x, 0, -cam.global_basis.z.z).normalized().rotated(Vector3.UP, randf_range(-0.9, 0.9))
	var foot := eye + dir * randf_range(3200.0, 8000.0)
	foot.y = maxf(Terrain.height(foot), 0.0)
	_flash = 1.0
	_deck_mat.set_shader_parameter("flash_at", Vector2(foot.x, foot.z))
	var im: ImmediateMesh = _bolt.mesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_branch(im, Vector3(foot.x + randf_range(-900, 900), 5200.0, foot.z + randf_range(-900, 900)), foot, 26.0, eye, 2)
	im.surface_end()
	lightning.emit(foot)
	if sfx:
		var wait := eye.distance_to(foot) / 1700.0      # 雷聲慢一點到
		get_tree().create_timer(wait).timeout.connect(func() -> void: sfx.play("boom", -7.0))


func _branch(im: ImmediateMesh, from: Vector3, to: Vector3, width: float, eye: Vector3, depth: int) -> void:
	var steps := 9 if depth == 2 else 5
	var p := from
	for i in steps:
		var q := from.lerp(to, float(i + 1) / steps)
		if i < steps - 1:
			q += Vector3(randf_range(-1, 1), randf_range(-0.4, 0.4), randf_range(-1, 1)) * from.distance_to(to) * 0.075
		var side := (q - p).cross(eye - p).normalized() * width * lerpf(1.0, 0.45, float(i) / steps)
		for v: Vector3 in [p - side, p + side, q + side, p - side, q + side, q - side]:
			im.surface_add_vertex(v)
		if depth > 0 and randf() < 0.5:
			_branch(im, q, q + Vector3(randf_range(-1, 1), randf_range(-1.3, -0.4), randf_range(-1, 1)) * from.distance_to(to) * 0.26, width * 0.45, eye, depth - 1)
		p = q
