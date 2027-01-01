class_name PodView
extends ColorRect
## 導引莢艙的全螢幕熱影像。加到介面底下、其他 HUD 元件之前，之後只要改 strength（0~1）。
## 會一併切換 thermal 全域參數，讓戰車、設施和飛機在畫面裡發白。

var strength := 0.0:
	set(v):
		strength = clampf(v, 0.0, 1.0)
		visible = strength > 0.001
		_mat.set_shader_parameter("strength", strength)
		RenderingServer.global_shader_parameter_set("thermal", strength)

var _mat := ShaderMaterial.new()


func _init() -> void:
	_mat.shader = load("res://shaders/pod.gdshader")
	material = _mat
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	hide()


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("thermal", 0.0)
