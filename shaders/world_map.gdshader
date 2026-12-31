shader_type canvas_item;
// 世界地圖：依省份編號上色。tex 的 R = 省份、G = 地形明暗、B = 離岸距離。

uniform sampler2D tex : filter_nearest, repeat_disable;
uniform vec4 colors[32];      // 每個省份目前的顏色
uniform int owners[32];
uniform float glow[32];       // 0 無、1 可進攻、2 選中、3 剛易主
uniform float pulse = 0.0;

int id_at(vec2 uv) {
	return int(texture(tex, uv).r * 255.0 + 0.5);
}

vec3 shade_at(vec2 uv, vec2 px) {
	vec4 t = texture(tex, uv);
	int id = int(t.r * 255.0 + 0.5);
	if (id > 31) {
		// 海：越近岸越亮，加等深線
		float d = t.b;
		vec3 c = mix(vec3(0.05, 0.2, 0.29), vec3(0.018, 0.06, 0.115), smoothstep(0.0, 0.75, d));
		c += vec3(0.02, 0.05, 0.06) * smoothstep(0.86, 1.0, abs(fract(d * 7.0) * 2.0 - 1.0)) * (1.0 - d);
		return c;
	}
	vec3 c = colors[id].rgb * mix(0.3, 0.86, t.g);
	float edge = 0.0;
	float nation = 0.0;
	float coast = 0.0;
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.7853982;
		vec2 dir = vec2(cos(a), sin(a)) * px;
		int near = id_at(uv + dir * 1.1);
		int far = id_at(uv + dir * 2.6);
		if (near > 31) coast = 1.0;
		else if (near != id) edge = 1.0;
		if (far <= 31 && owners[far] != owners[id]) nation = 1.0;
	}
	float g = glow[id];
	if (g > 0.5 && g < 1.5) c += vec3(0.16, 0.12, 0.02) * pulse;
	if (g > 1.5) c = mix(c, vec3(1.0), 0.18 + 0.12 * pulse);
	if (g > 2.5) c = mix(c, vec3(1.0, 0.95, 0.7), 0.35 * pulse);
	c = mix(c, c * 0.5, edge);
	c = mix(c, vec3(0.02, 0.03, 0.05), nation * 0.85);
	c = mix(c, colors[id].rgb * 1.15 + 0.12, coast * 0.75);
	return c;
}

void fragment() {
	// 四點取樣，海岸線放大後不會鋸齒
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec2 q = vec2(dFdx(UV.x), dFdy(UV.y)) * 0.27;
	vec3 c = shade_at(UV + vec2(q.x, q.y), px) + shade_at(UV + vec2(-q.x, q.y), px)
		+ shade_at(UV + vec2(q.x, -q.y), px) + shade_at(UV + vec2(-q.x, -q.y), px);
	c *= 0.25;
	// 經緯線
	vec2 g = abs(fract(UV * vec2(14.0, 9.0)) - 0.5);
	vec2 w = vec2(14.0, 9.0) * px * 0.7;
	c += vec3(0.05, 0.08, 0.1) * max(step(0.5 - w.x, g.x), step(0.5 - w.y, g.y)) * 0.55;
	COLOR = vec4(c, 1.0);
}
