class_name Ghost
extends RefCounted
## 透視頭盔：自己的機身擋住準星時，準星周圍的座艙與機身變成半透明，外圈維持實體，看得到輪廓也看得到外面。
## 做法是把原本的材質複製一份，加上網點鏤空，不用真的半透明，手機上不必排序也不會疊出髒色。

const ROLE := """
uniform float ghost = 0.0;
bool see_through(vec2 uv, vec2 px, vec2 view_size) {
	if (ghost < 0.01) return false;
	vec2 d = (uv - 0.5) * vec2(view_size.x / view_size.y, 1.0);
	float open = ghost * (1.0 - smoothstep(0.34, 0.72, length(d))) * 0.76;
	ivec2 q = ivec2(px) & ivec2(3);
	int m[16] = {0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5};
	return (float(m[q.y * 4 + q.x]) + 0.5) / 16.0 < open;
}
"""

static var _shaders := {}
var amount := 0.0
var _mats: Array[ShaderMaterial] = []
var _from: Array[ShaderMaterial] = []
var _slots := []               ## [網格, 第幾面, 透視材質]
var _on := false
var _warm := 0.6               ## 開場先換上一會兒，讓手機把著色器編譯好，之後第一次透視才不會卡


## 把這架飛機的材質換成可以透視的版本。艙罩玻璃、火焰本來就是透明的，不動
func _init(body: Node3D) -> void:
	var swap := {}
	var list: Array = [body] + body.find_children("*", "MeshInstance3D", true, false)
	for mi: MeshInstance3D in list:
		if mi.mesh == null or mi.material_override:
			continue
		for i in mi.mesh.get_surface_count():
			var was := mi.mesh.surface_get_material(i) as ShaderMaterial
			if was == null or was.shader.resource_path.get_file() not in ["aircraft.gdshader", "cockpit.gdshader", "unit.gdshader"]:
				continue
			if not swap.has(was):
				var now: ShaderMaterial = was.duplicate()
				now.shader = _patched(was.shader)
				swap[was] = now
				_mats.append(now)
				_from.append(was)
			_slots.append([mi, i, swap[was]])


static func _patched(s: Shader) -> Shader:
	if not _shaders.has(s):
		var n := Shader.new()
		n.code = s.code.replace("void fragment() {", ROLE + "\nvoid fragment() {\n\tif (see_through(SCREEN_UV, FRAGCOORD.xy, VIEWPORT_SIZE)) discard;")
		_shaders[s] = n
	return _shaders[s]


func update(want: float, dt: float) -> void:
	amount = move_toward(amount, want, dt * 4.5)
	_warm -= dt
	# 鏤空會讓 GPU 少掉提早剔除，只在真的需要透視時才換上
	var on := amount > 0.01 or _warm > 0.0
	if on != _on:
		_on = on
		for s: Array in _slots:
			s[0].set_surface_override_material(s[1], s[2] if on else null)
	if not on:
		return
	for i in _mats.size():
		_mats[i].set_shader_parameter("ghost", amount)
		if _from[i].shader.resource_path.ends_with("cockpit.gdshader"):      # 警示燈每幀寫在原本的材質上，跟著同步
			for k: String in ["alarm", "blaze"]:
				var v: Variant = _from[i].get_shader_parameter(k)
				if v != null:
					_mats[i].set_shader_parameter(k, v)
