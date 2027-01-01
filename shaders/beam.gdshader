shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// 軌道砲光束：沿 +y 長 1 的帶子，永遠轉向鏡頭。白熱的芯、外圍電弧翻捲，隨 age 由粗變細、斷成碎絲

uniform vec3 tint : source_color = vec3(0.32, 0.72, 1.0);
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
instance uniform float age = 0.0;
instance uniform float reach = 1000.0;
instance uniform float girth = 9.0;
varying float along;

void vertex() {
	along = VERTEX.y;
	vec3 axis = normalize(MODEL_MATRIX[1].xyz);
	vec3 p = MODEL_MATRIX[3].xyz + axis * VERTEX.y * reach;
	vec3 look = CAMERA_POSITION_WORLD - p;
	float far = length(look);
	vec3 side = normalize(cross(axis, look));
	float w = max(girth * (1.0 - age * 0.55), far * 0.0035);      // 遠看也不會細到消失
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p + side * VERTEX.x * w, 1.0)).xyz;
}

void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float m = along * reach / 60.0;
	float curl = texture(noise, vec2(m * 0.07 - TIME * 1.4, age * 0.9)).r - 0.5;
	float core = 1.0 - smoothstep(0.04, 0.17 * (1.0 - age) + 0.05, abs(x));
	float arc = 1.0 - smoothstep(0.02, 0.1, abs(x - curl * 1.9));
	float arc2 = 1.0 - smoothstep(0.02, 0.09, abs(x + (texture(noise, vec2(m * 0.05 + 0.4, TIME * 0.9)).r - 0.5) * 2.2));
	float haze = pow(1.0 - abs(x), 2.5) * 0.45;
	float torn = smoothstep(age * 1.25 - 0.3, age * 1.25, texture(noise, vec2(m * 0.11, 0.3)).r);
	float fade = pow(1.0 - age, 1.4);
	ALBEDO = mix(tint * 1.7, vec3(2.6), clamp(core, 0.0, 1.0));
	ALPHA = clamp((core * torn + (arc + arc2) * 0.75 * torn + haze) * fade, 0.0, 1.0);
}
