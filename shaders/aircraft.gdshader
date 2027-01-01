shader_type spatial;
render_mode cull_disabled;
// 機體塗裝：雙色迷彩、面板接縫、油污、低視度識別標誌。
// 頂點色 alpha 區分材質：1 = 迷彩底漆，0.6 = 識別色，0.2 = 裸金屬

uniform vec3 paint_a : source_color = vec3(0.47, 0.51, 0.55);
uniform vec3 paint_b : source_color = vec3(0.33, 0.37, 0.42);
uniform vec3 belly : source_color = vec3(0.6, 0.63, 0.66);
uniform float splinter = 0.0;     // 0 = 柔邊雲狀迷彩，1 = 硬邊折線迷彩
uniform float gale = 0.0;         // 1 = ACE 隊：午夜藍灰霧面金屬，只有一條翡翠細線
uniform float ash = 0.0;          // SHADOW：黑煙從機尾往前吞沒灰白機身；數值越大燻得越深
uniform float ember = 0.0;        // 1 = SHADOW 22，編號改成暗紅
uniform int number = 0;           // 機身編號，0 = 不畫
uniform int crest = 0;            // 各國王牌的記號：1 日晷 2 鐵冬 3 白后 4 信風 5 獨眼鯊
uniform vec3 trim : source_color = vec3(1.0);
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
global uniform float thermal;
instance uniform vec4 stick = vec4(0.0);      // 滾轉（正 = 右）、俯仰（正 = 拉）、偏航（正 = 右）、減速板 0~1
varying vec3 at;
varying vec3 face;

void vertex() {
	at = VERTEX;
	face = NORMAL;
	// 操縱面：CUSTOM0.xyz = 轉動方向乘上離鉸鏈的距離，w = 種類（PlaneMeshBuilder.Ctrl）
	int part = int(CUSTOM0.w + 0.5);
	if (part > 0) {
		float side = sign(VERTEX.x);
		float a = 0.0;      // 正 = 後緣往上（垂尾往右）
		if (part == 1) a = stick.x * side * 0.42;
		else if (part == 2) a = -max(stick.y, 0.0) * 0.3 - stick.w * 0.35;
		else if (part == 3) a = stick.y * 0.36 + stick.x * side * 0.34;
		else if (part == 4) a = stick.y * 0.4 + stick.x * side * 0.16;
		else if (part == 5) a = -stick.y * 0.42;
		else if (part == 6) a = stick.z * 0.45;
		else if (part == 7) a = stick.z * 0.32 + stick.y * sign(CUSTOM0.y) * 0.34;
		else a = stick.w * 1.05;
		VERTEX += CUSTOM0.xyz * sin(a);
		if (part != 4 && part != 5) VERTEX.z -= (1.0 - cos(a)) * length(CUSTOM0.xyz);
		vec3 lift = normalize(CUSTOM0.xyz + vec3(0.0, 0.0001, 0.0));
		NORMAL = normalize(NORMAL - vec3(0.0, 0.0, 1.0) * dot(NORMAL, lift) * sin(a) * 0.9);
	}
}

// 抗鋸齒細線；遠到不足一個像素就淡掉，不會閃爍
float seam(float v, float every, float w) {
	float d = abs(fract(v / every + 0.5) - 0.5) * every;
	float px = max(fwidth(v), 0.0001);
	return (1.0 - smoothstep(w, w + px, d)) * clamp(w * 2.5 / px, 0.0, 1.0);
}

float bar(vec2 p, vec2 c, vec2 h, float px) {
	vec2 d = abs(p - c) - h;
	return 1.0 - smoothstep(0.0, px, max(d.x, d.y));
}

// 方正的軍用字體，p 在 0~1 之間（y 向上），寬高比約 0.6
float digit(int n, vec2 p, float px) {
	const int SEGS[10] = int[10](119, 36, 93, 109, 46, 107, 123, 37, 127, 111);     // 上、左上、右上、中、左下、右下、下
	int m = SEGS[n];
	float v = 0.0;
	if ((m & 1) > 0) v = max(v, bar(p, vec2(0.3, 0.93), vec2(0.3, 0.07), px));
	if ((m & 2) > 0) v = max(v, bar(p, vec2(0.07, 0.72), vec2(0.07, 0.28), px));
	if ((m & 4) > 0) v = max(v, bar(p, vec2(0.53, 0.72), vec2(0.07, 0.28), px));
	if ((m & 8) > 0) v = max(v, bar(p, vec2(0.3, 0.5), vec2(0.3, 0.07), px));
	if ((m & 16) > 0) v = max(v, bar(p, vec2(0.07, 0.28), vec2(0.07, 0.28), px));
	if ((m & 32) > 0) v = max(v, bar(p, vec2(0.53, 0.28), vec2(0.07, 0.28), px));
	if ((m & 64) > 0) v = max(v, bar(p, vec2(0.3, 0.07), vec2(0.3, 0.07), px));
	return v;
}

// 以 p 為中心寫出整個編號，字高 1
float digits(int n, vec2 p) {
	float px = max(fwidth(p.y), 0.001);
	int count = n > 99 ? 3 : 2;
	float x = p.x + float(count) * 0.4 - 0.1;
	int slot = int(floor(x / 0.8));
	if (slot < 0 || slot >= count || abs(p.y) > 0.5 + px) return 0.0;
	int k = count - 1 - slot;
	int d = k == 2 ? n / 100 : (k == 1 ? (n / 10) % 10 : n % 10);
	return digit(d, vec2(x - float(slot) * 0.8, p.y + 0.5), px);
}

void fragment() {
	vec3 n = abs(normalize(face));
	bool flat_top = n.y > n.x;
	float side = flat_top ? at.x : at.y;
	vec2 p = vec2(side, at.z);
	float big = texture(noise, vec2(at.x + at.y * 0.4, at.z) * 0.045 + 0.13).r;
	float edge = abs(fract((at.x * 0.8 + at.z) * 0.16) - 0.5) + abs(fract((at.x - at.z * 0.7) * 0.11) - 0.5);
	float mask = mix(smoothstep(0.47, 0.53, big), smoothstep(0.48, 0.5, edge), splinter);
	vec3 col = mix(paint_a, paint_b, mask);
	col = mix(col, belly, smoothstep(-0.35, -0.65, face.y));

	float kind = COLOR.a;
	bool metal = kind < 0.4;
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	float rough = 0.52;
	float metallic = 0.15;
	if (metal) {
		col = tint * (0.75 + 0.5 * texture(noise, vec2(at.x + at.y, at.z * 0.3) * 0.5).r);
		rough = 0.38;
		metallic = 0.75;
	} else if (kind < 0.8) {
		col = tint * 0.72;
	}
	float grime = texture(noise, vec2(p.x * 0.35, p.y * 0.035)).r;      // 沿氣流拖長的髒污
	col *= 0.8 + 0.36 * grime;
	rough += (grime - 0.5) * 0.25;
	if (!metal) {
		float lines = max(seam(p.y + floor(p.x * 0.55) * 0.7, 2.1, 0.009), seam(p.x + 0.4, 1.8, 0.008));
		col *= 1.0 - 0.38 * lines;
	}
	if (crest > 0 && !metal) {
		float px = max(fwidth(at.z) + fwidth(at.x) * 0.5, 0.001);
		float x = abs(at.x);
		float line = 0.0;
		if (crest == 1 && flat_top) {      // 翼面上的晷盤：一圈細弧加刻度
			vec2 d = at.xz - vec2(0.0, 0.4);
			float r = length(d);
			float ticks = step(abs(fract(atan(d.x, d.y) * 3.8197186) - 0.5), 0.05) * step(3.55, r) * step(r, 3.95);
			line = max(1.0 - smoothstep(0.03, 0.03 + px, abs(r - 4.0)), ticks) * step(1.3, x);
		} else if (crest == 2) {           // 結在迎風面的霜
			float frost = texture(noise, vec2(at.x + at.y, at.z * 0.6) * 0.16).r;
			line = smoothstep(0.45, 1.05, frost * 0.55 + smoothstep(-3.2, -8.4, at.z) * 0.75) * 0.6;
		} else if (crest == 3 && flat_top) {      // 沿翼前緣的金線
			line = 1.0 - smoothstep(0.03, 0.03 + px, abs(at.z + 5.45 - 2.75 * x + 0.14 * x * x) * 0.5 + step(x, 0.72));
		} else if (crest == 4 && flat_top) {      // 機背一道貫穿的細線
			line = (1.0 - smoothstep(0.05, 0.05 + max(fwidth(at.x), 0.001), x)) * step(-1.0, at.z);
		} else if (crest == 5) {           // 上深下淺，側面三道鰓
			col = mix(col, belly, smoothstep(0.35, -0.25, face.y + (texture(noise, at.xz * 0.12).r - 0.5) * 0.5));
			line = step(abs(at.y), 0.32) * step(0.5, x) * step(x, 1.7) * step(abs(fract((at.z + at.y * 0.35 + 1.9) / 0.34) - 0.5), 0.16) * step(-1.9, at.z) * step(at.z, -0.88) * (flat_top ? 0.0 : 1.0);
		}
		col = mix(col, trim, line * 0.92 * (crest == 5 ? 1.0 : step(0.0, face.y + 0.2)));
	}
	if (gale > 0.5 && !metal) {
		rough -= 0.1;
		metallic = 0.45;
		// 唯一的細線：夜燕平行翼前緣，收翼時翼套和活動翼連成一線；其他隊員只在垂尾有一道
		float line = 0.0;
		if (gale > 1.5) {
			float px = max(fwidth(at.z) + fwidth(at.x) * 0.5, 0.001);
			line = 1.0 - smoothstep(0.026, 0.026 + px, abs((at.z + 5.3 - 2.745 * abs(at.x)) * 0.62) + step(abs(at.x), 0.75));
			line *= step(0.3, face.y);
		} else if (!flat_top && at.y > 1.2 && abs(at.x) < 0.3 && at.z > 2.0) {
			line = 1.0 - smoothstep(0.045, 0.045 + max(fwidth(at.y), 0.001), abs(at.y - 2.75));
		}
		col = mix(col, vec3(0.05, 0.42, 0.32), line * step(kind, 1.1) * step(0.8, kind) * 0.9);
	}
	if (ash > 0.0 && !metal) {
		float wisp = texture(noise, vec2((at.x + at.y * 0.7) * 0.11, at.z * 0.035)).r - 0.5;
		float edge_dark = smoothstep(3.6, 6.4, abs(at.x)) * 0.5;       // 翼端也燻黑
		float soot = smoothstep(1.5, 7.5, at.z + wisp * 6.0 + ash * 1.6 + edge_dark * 2.5);
		col = mix(col, vec3(0.022, 0.021, 0.022), soot * 0.93);
		rough = 0.68;
		metallic = 0.05;
		float mark = 0.0;
		if (flat_top && face.y > 0.2) {
			mark = digits(number, vec2(abs(at.x) - 2.7, 1.6 - at.z) / 1.15 * vec2(sign(at.x), 1.0));
		} else if (!flat_top && at.z > 4.0) {
			mark = digits(number, vec2(-sign(face.x) * (at.z - 6.0), at.y - 1.35) / 0.8);
		}
		col = mix(col, mix(vec3(0.05), vec3(0.42, 0.41, 0.38), smoothstep(0.3, 0.5, soot)) * mix(vec3(1.0), vec3(0.85, 0.09, 0.07), ember * step(0.3, soot)) + vec3(0.22, 0.0, 0.0) * ember * step(soot, 0.3), mark * 0.9);
	}
	// 翼面識別標誌：圓環內的三角
	vec2 m = vec2(abs(at.x) - 3.75, at.z - 1.95);
	if (flat_top && splinter < 0.5 && gale < 0.5 && ash == 0.0 && crest == 0) {
		float r = length(m);
		float px = max(fwidth(r), 0.001);
		float ring = 1.0 - smoothstep(0.045, 0.045 + px, abs(r - 0.5));
		float tri = 1.0 - smoothstep(0.0, px, max(m.y - 0.2, abs(m.x) * 0.87 - m.y * 0.5 - 0.17));
		col = mix(col, vec3(0.045, 0.06, 0.08), max(ring, tri * step(r, 0.5)) * 0.75);
	}
	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.2, 0.9);
	METALLIC = metallic;
	SPECULAR = 0.45;
	if (crest == 5 && kind < 0.8 && COLOR.r > 0.9) EMISSION = vec3(1.0, 0.07, 0.03) * 1.6;      // 獨眼鯊的眼睛
	EMISSION += vec3(1.7) * thermal;
}
