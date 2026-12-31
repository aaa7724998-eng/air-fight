shader_type spatial;
render_mode cull_disabled;
// 旗桿上的旗：越靠外側飄得越大，褶皺處加上明暗

uniform sampler2D cloth : source_color, filter_linear;
varying float fold;

void vertex() {
	float out_ = UV.x;
	float a = TIME * 5.0 - out_ * 7.0 + UV.y * 1.3;
	VERTEX.z += sin(a) * out_ * 1.5;
	VERTEX.y -= out_ * out_ * 0.9;
	fold = cos(a) * out_;
}

void fragment() {
	ALBEDO = texture(cloth, UV).rgb * (0.86 + 0.2 * fold);
	ROUGHNESS = 0.9;
}
