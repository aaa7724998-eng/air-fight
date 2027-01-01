shader_type spatial;
// 地表：草地、森林、農田、濕地、岩壁、雪、沙灘和街道。大範圍的分布寫在頂點色，近看的細節由雜訊補上

global uniform float night;
uniform vec3 low : source_color;
uniform vec3 high : source_color;
uniform vec3 rock : source_color;
uniform vec3 sand : source_color;
uniform float peak = 500.0;
uniform float dry = 0.0;        // 沙漠：沙丘紋和帶狀岩層
uniform float snow = 99999.0;   // 雪線高度
uniform vec2 origin;            // 戰場中心，街區對齊用
uniform vec2 cloud_shift = vec2(0.0);
uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bumps : filter_linear_mipmap_anisotropic, repeat_enable, hint_normal;
uniform sampler2D cloud_map : filter_linear, repeat_disable, hint_default_black;
varying vec3 at;
varying vec3 up;
varying vec4 cover;      // 森林、農田、濕潤、城市

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = NORMAL;
	cover = COLOR;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float broad = texture(noise, at.xz / 2600.0).r;
	float mid = texture(noise, at.zx / 610.0).r;
	float fine = texture(noise, at.xz / 95.0).r;
	vec2 b1 = texture(bumps, at.xz / 1500.0).xy - 0.5;
	vec2 b2 = texture(bumps, at.zx / 260.0).yx - 0.5;
	vec3 n0 = normalize(up);
	float steep = 1.0 - n0.y;
	float wild = 1.0 - max(cover.g, smoothstep(0.03, 0.1, cover.a));
	float rough = smoothstep(0.004, 0.09, steep) * wild;      // 坡越陡，溝壑越深；田地和街道保持平整
	vec3 n = normalize(n0 + vec3(b1.x, 0.0, b1.y) * rough * 1.5 + vec3(b2.x, 0.0, b2.y) * (0.08 * wild + rough * 0.7));
	float cut = 1.0 - n.y;
	float hollow = clamp(0.5 + (b1.x + b1.y) * 1.2, 0.0, 1.0);

	// 草地：濕處翠綠、高處枯黃
	vec3 col = mix(low, high, clamp(at.y / peak + (broad - 0.5) * 0.9, 0.0, 1.0));
	col *= 0.68 + 0.42 * mid + 0.24 * fine;
	col = mix(col, col * vec3(1.35, 1.12, 0.72), smoothstep(0.5, 0.72, broad) * wild * 0.6);
	col = mix(col, mix(vec3(0.055, 0.105, 0.035), vec3(0.09, 0.13, 0.045), mid), smoothstep(0.35, 0.95, cover.b + (mid - 0.5) * 0.5) * wild * step(0.0, snow));
	if (dry > 0.5) {      // 風蝕紋
		float dune = sin((at.x * 0.8 + at.z * 0.45) * 0.045 + broad * 26.0 + mid * 5.0);
		col *= 1.0 + dune * 0.1 * (1.0 - smoothstep(0.05, 0.16, steep)) * (1.0 - cover.b);
	}

	// 農田：大小不一的田塊，田埂略深
	if (cover.g > 0.02) {
		mat2 rot = mat2(vec2(cos(0.35), sin(0.35)), vec2(-sin(0.35), cos(0.35)));
		vec2 cell = vec2(250.0, 160.0);
		vec2 f = rot * at.xz / cell;
		f.x += floor(f.y) * 0.37;
		vec2 id = floor(f);
		float pick = hash(id);
		vec3 crop = pick < 0.26 ? vec3(0.21, 0.175, 0.065) : (pick < 0.52 ? vec3(0.05, 0.1, 0.026) : (pick < 0.68 ? vec3(0.115, 0.08, 0.05) : (pick < 0.86 ? vec3(0.09, 0.135, 0.04) : vec3(0.16, 0.18, 0.05))));
		vec2 e = min(fract(f), 1.0 - fract(f)) * cell;
		float inside = smoothstep(2.0, 6.0, min(e.x, e.y));
		float rows = 0.9 + 0.1 * sin(e.x * 0.9) * clamp(1.0 - fwidth(e.x) * 0.4, 0.0, 1.0);
		float land = smoothstep(0.3, 0.5, cover.g + (hash(id + 7.0) - 0.5) * 0.5);
		col = mix(col, crop * (0.72 + 0.55 * fine) * mix(0.42, rows, inside), land);
	}

	// 森林：樹冠一團一團，邊緣參差
	float trees = smoothstep(0.42, 0.58, cover.r + (mid - 0.5) * 0.9 + (fine - 0.5) * 0.5);
	float crown = texture(noise, at.xz / 41.0).r;
	vec3 leaf = mix(vec3(0.02, 0.045, 0.018), vec3(0.045, 0.085, 0.025), crown * 0.8 + broad * 0.3);
	col = mix(col, leaf * (0.5 + 1.0 * crown), trees * 0.95);

	// 岩壁：依高度分層，溝底暗、稜上亮
	float cliff = smoothstep(0.13, 0.27, cut + (mid - 0.5) * 0.14 + (fine - 0.5) * 0.1);
	float strata = 0.72 + 0.56 * texture(noise, vec2((at.x + at.z) / 1400.0, at.y / mix(95.0, 46.0, dry))).r;
	vec3 stone = rock * strata * (0.62 + 0.5 * fine + 0.4 * hollow);
	stone = mix(stone, stone * vec3(1.16, 0.9, 0.76), dry * smoothstep(0.35, 0.65, fract(at.y / 130.0 + broad)));
	col = mix(col, stone, cliff * wild);

	// 雪：高處和緩坡積得住，陡壁露出岩石
	float cap = smoothstep(snow - 120.0, snow + 160.0, at.y + (mid - 0.5) * 190.0 + (hollow - 0.5) * 150.0) * (1.0 - smoothstep(0.2, 0.42, cut));
	cap *= 1.0 - trees * 0.55 * step(snow, 0.0) - cover.g * 0.25 * step(snow, 0.0);
	col = mix(col, vec3(0.74, 0.79, 0.86) * (0.84 + 0.2 * fine), clamp(cap, 0.0, 1.0));

	// 沙灘與泥灘
	float beach = 1.0 - smoothstep(5.0, 13.0, at.y + (mid - 0.5) * 14.0);
	col = mix(col, mix(sand, vec3(0.17, 0.15, 0.1), smoothstep(0.6, 0.9, cover.b) * 0.6) * (0.75 + 0.35 * fine), beach * 0.9);
	col = mix(col, sand * 0.42, 1.0 - smoothstep(0.0, 4.0, at.y));      // 潮濕的水線

	// 街道：六十四公尺一格，每四格一條大道；夜裡路燈連成線
	float town = smoothstep(0.03, 0.1, cover.a + (fine - 0.5) * 0.04);
	if (town > 0.0) {
		vec2 g = (at.xz - origin) / 64.0;
		vec2 e = abs(fract(g) - 0.5) * 64.0;      // 0 = 街廓中央，32 = 路中心
		vec2 main_road = step(abs(fract(floor(g + 0.5) / 4.0)), vec2(0.1));
		vec2 px = fwidth(at.xz);
		float half_w = 5.5;
		vec2 road = smoothstep(32.0 - half_w - main_road * 4.0 - px, 32.0 - half_w - main_road * 4.0 + px, e);
		float street = max(road.x, road.y);
		float block = hash(floor(g));
		vec3 yard = mix(vec3(0.2, 0.19, 0.175), vec3(0.1, 0.13, 0.07), step(cover.a * 1.3 + 0.12, block)) * (0.7 + 0.6 * fine);
		vec3 paved = mix(yard, vec3(0.062, 0.063, 0.067) * (0.8 + 0.5 * fine), street);
		col = mix(col, paved, town * step(4.0, at.y));
		cliff *= 1.0 - town;
		vec2 along = abs(fract(at.zx / 21.0) - 0.5);
		float lamp = max(road.x * smoothstep(0.3, 0.0, along.x), road.y * smoothstep(0.3, 0.0, along.y));
		EMISSION = vec3(1.0, 0.62, 0.26) * mix(lamp, street * 0.3, smoothstep(4.0, 12.0, max(px.x, px.y))) * town * night * (0.3 + cover.a * 0.9) * step(4.0, at.y);
	}

	float shade = texture(cloud_map, (at.xz - cloud_shift) / 40000.0 + 0.5).r;      // 雲影慢慢掃過地面
	ALBEDO = col * (1.0 - shade * 0.55) * (1.0 - trees * 0.12);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = mix(0.95, 0.7, cap);
	SPECULAR = 0.2;
}
