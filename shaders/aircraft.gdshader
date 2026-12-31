shader_type spatial;
render_mode cull_disabled;
// 機體塗裝：雙色迷彩、面板接縫、油污、低視度識別標誌。
// 頂點色 alpha 區分材質：1 = 迷彩底漆，0.6 = 識別色，0.2 = 裸金屬

uniform vec3 paint_a : source_color = vec3(0.47, 0.51, 0.55);
uniform vec3 paint_b : source_color = vec3(0.33, 0.37, 0.42);
uniform vec3 belly : source_color = vec3(0.6, 0.63, 0.66);
uniform float splinter = 0.0;     // 0 = 柔邊雲狀迷彩，1 = 硬邊折線迷彩
uniform float gale = 0.0;         // 1 = ACE 隊：珍珠白底、墨筆風紋、翡翠細線
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying vec3 at;
varying vec3 face;

void vertex() {
	at = VERTEX;
	face = NORMAL;
}

// 抗鋸齒細線；遠到不足一個像素就淡掉，不會閃爍
float seam(float v, float every, float w) {
	float d = abs(fract(v / every + 0.5) - 0.5) * every;
	float px = max(fwidth(v), 0.0001);
	return (1.0 - smoothstep(w, w + px, d)) * clamp(w * 2.5 / px, 0.0, 1.0);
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

	if (gale > 0.5) {
		// 風紋從機首往翼尖掃，飛白沿筆畫方向拉長
		float reach = abs(at.x) + abs(at.y) * 0.5;
		float flow = reach * 0.62 - at.z * 0.2 + 0.5 * sin(at.z * 0.55 + reach * 0.5);
		float dry = texture(noise, vec2(flow * 0.9, at.z * 0.03 + at.x * 0.02)).r;
		float t = fract(flow * 0.72 + 0.2);
		float ink = smoothstep(0.52, 0.6, t + (dry - 0.5) * 0.5) * (1.0 - smoothstep(0.86, 0.93, t + (dry - 0.5) * 0.18));
		ink *= smoothstep(-6.5, -4.0, at.z);
		float jade = smoothstep(0.4, 0.42, t) * (1.0 - smoothstep(0.45, 0.47, t)) * smoothstep(-5.5, -3.5, at.z);
		col = mix(col, vec3(0.025, 0.035, 0.045), ink * 0.92);
		col = mix(col, vec3(0.02, 0.42, 0.3), jade);
	}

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
	// 翼面識別標誌：圓環內的三角
	vec2 m = vec2(abs(at.x) - 3.75, at.z - 1.95);
	if (flat_top && splinter < 0.5 && gale < 0.5) {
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
}
