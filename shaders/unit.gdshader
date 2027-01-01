shader_type spatial;
render_mode cull_disabled;
// 車輛、艦船、建築共用：頂點色加上風化、雨痕和貼地的陰影

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
global uniform float thermal;
instance uniform float glow = 1.0;      // 自發光倍率，軌道高射砲充能時調高
varying vec3 at;
varying vec3 face;

void vertex() {
	at = VERTEX;
	face = NORMAL;
}

void fragment() {
	vec3 col = pow(COLOR.rgb, vec3(2.2));
	float wall = 1.0 - abs(face.y);
	float streak = texture(noise, vec2((at.x + at.z) * 0.06, at.y * 0.008)).r;      // 垂直面的雨痕
	float blotch = texture(noise, (at.xz + at.yy * 0.5) * 0.021).r;
	col *= mix(0.8 + 0.38 * blotch, 0.74 + 0.48 * streak, wall);
	col *= 0.62 + 0.38 * smoothstep(-1.0, 5.0, at.y);
	ALBEDO = col;
	bool glass = COLOR.b < 0.15 && COLOR.b > COLOR.r * 1.6;
	ROUGHNESS = glass ? 0.12 : 0.78 + 0.2 * (blotch - 0.5);
	METALLIC = glass ? 0.6 : 0.08;
	SPECULAR = 0.4;
	if (COLOR.a < 0.6) {      // 頂點色 alpha 0.5 = 自發光（噴口、升力口）
		EMISSION = pow(COLOR.rgb, vec3(2.2)) * 2.6 * glow;
	}
	EMISSION += vec3(0.75 + 0.5 * blotch) * 1.6 * thermal;      // 熱影像裡發白
}
