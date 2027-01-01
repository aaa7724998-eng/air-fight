shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;
// 持續冒出的煙柱：每團煙自己沿著柱子上升、變大、變淡，CPU 不用管。INSTANCE_CUSTOM = 相位、風偏、高度、粗細

global uniform vec3 air_light;
uniform sampler2D puff : source_color, filter_linear_mipmap;
varying float age;
varying vec2 uv_turn;

void vertex() {
	age = fract(TIME * 0.045 + INSTANCE_CUSTOM.x);
	float rise = INSTANCE_CUSTOM.z * pow(age, 0.8);
	float size = INSTANCE_CUSTOM.w * mix(0.35, 2.3, sqrt(age));
	vec3 c = MODEL_MATRIX[3].xyz + vec3(INSTANCE_CUSTOM.y * age * age, rise, INSTANCE_CUSTOM.y * 0.45 * age * age + sin(age * 9.0 + INSTANCE_CUSTOM.x * 40.0) * size * 0.16);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2], vec4(c, 1.0));
	float a = INSTANCE_CUSTOM.x * 50.0 + TIME * 0.05;
	uv_turn = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * (UV - 0.5) + 0.5;
}

void fragment() {
	vec4 c = texture(puff, uv_turn);
	ALBEDO = COLOR.rgb * (1.15 - UV.y * 0.5) * air_light;
	ALPHA = c.a * (1.0 - smoothstep(0.41, 0.49, distance(uv_turn, vec2(0.5)))) * COLOR.a * smoothstep(0.0, 0.06, age) * pow(1.0 - age, 1.1);
}
