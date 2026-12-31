shader_type spatial;
render_mode cull_disabled;
// 道路：柏油、中央虛線、路肩塵土。UV.x 橫向 0~1，UV.y 為沿路公尺數

uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;

void fragment() {
	float n = texture(noise, vec2(UV.x * 0.12, UV.y / 150.0)).r;
	float side = abs(UV.x - 0.5) * 2.0;
	vec3 col = vec3(0.075, 0.075, 0.078) * (0.7 + 0.7 * n);
	float px = max(fwidth(UV.x), 0.001);
	float dash = (1.0 - smoothstep(0.012, 0.012 + px, abs(UV.x - 0.5))) * step(fract(UV.y / 24.0), 0.5) * min(1.0, 0.024 / px);
	col = mix(col, vec3(0.6), dash * 0.8);
	col = mix(col, vec3(0.17, 0.14, 0.095), smoothstep(0.72, 0.95, side + (n - 0.5) * 0.4));
	ALBEDO = col;
	ROUGHNESS = 0.95;
}
