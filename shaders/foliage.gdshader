shader_type spatial;
render_mode cull_disabled;
// 樹叢：頂點色 alpha 是離地高度的比例，越高越亮、隨風輕擺

varying float tall;

void vertex() {
	tall = COLOR.a;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.x += sin(TIME * 1.3 + w.x * 0.05 + w.z * 0.07) * tall * tall * 0.35;
}

void fragment() {
	ALBEDO = COLOR.rgb * COLOR.rgb * (0.22 + 0.7 * tall);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
