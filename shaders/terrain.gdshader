shader_type spatial;
// 島嶼地表：依高度、坡度和雜訊混合沙灘、草地、樹林、岩石

uniform vec3 low : source_color;
uniform vec3 high : source_color;
uniform vec3 rock : source_color;
uniform vec3 sand : source_color;
uniform float peak = 500.0;
uniform float woods = 1.0;      // 樹林多寡，沙漠和雪地較少
uniform float farms = 0.0;      // 平原的農田
uniform float snow = 99999.0;   // 雪線高度
uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 at;
varying vec3 up;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = NORMAL;
}

void fragment() {
	float broad = texture(noise, at.xz / 2600.0).r;
	float mid = texture(noise, at.zx / 610.0).r;
	float fine = texture(noise, at.xz / 95.0).r;
	float steep = 1.0 - normalize(up).y;
	vec3 col = mix(low, high, clamp(at.y / peak + (broad - 0.5) * 0.9, 0.0, 1.0));
	col *= 0.72 + 0.56 * mid;
	float land = 0.0;
	if (farms > 0.0) {      // 大小不一的田塊，田埂略深
		vec2 f = mat2(vec2(0.94, 0.34), vec2(-0.34, 0.94)) * at.xz / vec2(310.0, 210.0);
		f.x += floor(f.y) * 0.37;
		vec2 id = floor(f);
		float pick = fract(sin(dot(id, vec2(127.1, 311.7))) * 43758.5);
		vec3 crop = pick < 0.3 ? vec3(0.2, 0.17, 0.06) : (pick < 0.55 ? vec3(0.055, 0.1, 0.025) : (pick < 0.75 ? vec3(0.12, 0.08, 0.045) : vec3(0.09, 0.13, 0.04)));
		vec2 e = min(fract(f), 1.0 - fract(f)) * vec2(310.0, 210.0);
		float inside = smoothstep(2.0, 6.0, min(e.x, e.y));
		float rows = 0.9 + 0.1 * sin(e.x * 0.9) * clamp(1.0 - fwidth(e.x) * 0.4, 0.0, 1.0);
		land = (1.0 - smoothstep(0.05, 0.12, steep)) * farms * step(0.12, fract(pick * 7.13)) * step(18.0, at.y);
		col = mix(col, crop * (0.75 + 0.5 * fine) * mix(0.55, rows, inside), land);
	}
	// 樹林：成片分布，邊緣用細雜訊打散
	float forest = smoothstep(0.5, 0.58, broad * 0.55 + mid * 0.35 + fine * 0.2) * woods;
	forest *= 1.0 - land * 0.93;
	forest *= 1.0 - smoothstep(0.55, 0.85, at.y / peak);
	col = mix(col, low * vec3(0.42, 0.5, 0.42) * (0.6 + 0.8 * fine), forest * 0.85);
	float cliff = smoothstep(0.16, 0.3, steep + (mid - 0.5) * 0.16 + (fine - 0.5) * 0.1);
	float strata = 0.8 + 0.4 * texture(noise, vec2((at.x + at.z) / 900.0, at.y / 70.0)).r;
	col = mix(col, rock * strata * (0.7 + 0.6 * fine), cliff);
	float cap = smoothstep(snow - 90.0, snow + 90.0, at.y + (mid - 0.5) * 260.0) * (1.0 - smoothstep(0.3, 0.55, steep));
	col = mix(col, vec3(0.78, 0.82, 0.87) * (0.85 + 0.2 * fine), cap);
	float beach = 1.0 - smoothstep(7.0, 15.0, at.y + (mid - 0.5) * 14.0);
	col = mix(col, sand * (0.8 + 0.35 * fine), beach);
	col = mix(col, sand * 0.5, 1.0 - smoothstep(0.0, 4.0, at.y));      // 潮濕的水線
	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
