shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// 抬頭顯示器的反射玻璃：正看幾乎透明，斜看帶綠色反光
void fragment() {
	float edge = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.0);
	vec2 b = min(UV, 1.0 - UV);
	float rim = 1.0 - smoothstep(0.0, 0.03, min(b.x, b.y));
	ALBEDO = vec3(0.35, 0.6, 0.48);
	ALPHA = 0.045 + 0.28 * edge + rim * 0.22;
	ROUGHNESS = 0.05;
	SPECULAR = 0.5;
}
