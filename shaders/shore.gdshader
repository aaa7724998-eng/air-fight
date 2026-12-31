shader_type spatial;
render_mode depth_draw_never, shadows_disabled;
// 島嶼周圍的淺灘與浪花，蓋在海面上一層

uniform sampler2D depth_map : filter_linear, repeat_disable;     // 1 = 海平面，0 = 深水
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// 沿視線往鏡頭拉近一點點：畫面位置不變，但遠處不再和海面搶深度而出現橫紋
	POSITION = PROJECTION_MATRIX * vec4((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.997, 1.0);
}

void fragment() {
	float d = texture(depth_map, UV).r;
	float n = texture(noise, at.xz / 330.0 + TIME * 0.004).r;
	float shallow = smoothstep(0.08, 0.95, d);
	float wave = sin((1.0 - d) * 26.0 + TIME * 0.7 + n * 7.0);
	float foam = smoothstep(0.55, 0.95, d + (n - 0.5) * 0.5) * smoothstep(0.25, 0.95, wave);
	foam = max(foam, smoothstep(0.88, 0.98, d + (n - 0.5) * 0.25));
	ALBEDO = mix(vec3(0.03, 0.2, 0.22), vec3(0.85, 0.9, 0.92), foam * 0.85);
	ALPHA = max(shallow * 0.55, foam * 0.75) * (1.0 - smoothstep(0.95, 1.0, d));      // 陸地上不畫，沙灘才露得出來
	ROUGHNESS = mix(0.25, 0.8, foam);
}
