shader_type canvas_item;
// 世界地圖：依省份編號上色。tex 的 R = 省份、G = 地形明暗、B = 離岸距離。

uniform sampler2D tex : filter_nearest, repeat_disable;
uniform vec4 colors[32];      // 每個省份目前的顏色
uniform int owners[32];
uniform float glow[32];       // 0 無、1 可進攻、2 選中、3 剛易主
uniform float pulse = 0.0;
// 以下由 MapFx 設定，沒設定時不影響畫面
uniform float war[32];        // 交戰激烈程度 0~1
uniform vec4 invader[32];     // 進攻方顏色
uniform vec4 front[32];       // xy = 推進方向，z = 前線在該方向上的位置（地圖像素），w = 1 表示有戰線
uniform float hour = -1.0;    // 0~24，負值 = 不分日夜
uniform float overcast = 0.0; // 飄過地圖的雲影濃度
const vec2 MAP = vec2(1120.0, 720.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// 省份內的佔領區與火線
vec3 battlefield(vec3 c, int id, vec2 uv, float relief) {
	if (front[id].w < 0.5) return c;
	vec2 p = uv * MAP;
	float ragged = (value_noise(p * 0.09) - 0.5) * 22.0 + (value_noise(p * 0.3 + TIME * 0.12) - 0.5) * 6.0;
	float ahead = dot(p, front[id].xy) - front[id].z + ragged;      // 負 = 已被攻下
	float taken = 1.0 - smoothstep(-1.5, 1.5, ahead);
	vec3 mine = invader[id].rgb * mix(0.34, 0.95, relief);
	mine *= 0.86 + 0.14 * step(0.5, fract((p.x + p.y) * 0.14));       // 佔領區斜線
	c = mix(c, mine, taken * 0.92);
	float scorched = exp(-abs(ahead) * 0.085) * war[id];
	c = mix(c, c * 0.42, scorched * 0.8);
	float flicker = 0.55 + 0.45 * value_noise(vec2(TIME * 5.0, dot(p, vec2(-front[id].y, front[id].x)) * 0.12));
	c += vec3(1.0, 0.42, 0.1) * exp(-ahead * ahead * 0.16) * (0.35 + 0.65 * war[id]) * flicker * 1.25;
	return c;
}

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
	vec3 c = battlefield(colors[id].rgb * mix(0.3, 0.86, t.g), id, uv, t.g);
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
	bool land = id_at(UV) <= 31;
	if (!land) {      // 海面粼光
		float w = value_noise(UV * MAP * 0.16 + vec2(TIME * 0.35, TIME * 0.2)) * value_noise(UV * MAP * 0.23 - vec2(TIME * 0.25, 0.0));
		c += vec3(0.05, 0.1, 0.12) * smoothstep(0.42, 0.75, w);
	}
	if (overcast > 0.0) {
		vec2 q2 = UV * vec2(5.0, 3.2) - vec2(TIME * 0.018, TIME * 0.006);
		float cover = value_noise(q2) * 0.6 + value_noise(q2 * 2.3) * 0.3 + value_noise(q2 * 5.1) * 0.12;
		c *= 1.0 - 0.38 * overcast * smoothstep(0.48, 0.72, cover);
	}
	if (hour >= 0.0) {      // 日夜線由東往西掃過
		float local = fract((hour + (UV.x - 0.5) * 7.0) / 24.0) * 24.0;
		float day = smoothstep(4.8, 7.2, local) * (1.0 - smoothstep(17.2, 19.8, local));
		float dusk = exp(-pow(local - 6.0, 2.0) * 0.7) + exp(-pow(local - 18.5, 2.0) * 0.7);
		c = mix(c * vec3(0.47, 0.54, 0.74), c, day) + vec3(0.09, 0.035, 0.0) * dusk * (land ? 1.0 : 0.6);
		if (land) {      // 城市燈火
			vec2 cell = floor(UV * MAP / 5.0);
			float lamp = step(0.955, hash(cell)) * step(0.5, value_noise(cell * 0.11 + 3.0));
			vec2 d = fract(UV * MAP / 5.0) - 0.5;
			c += vec3(1.0, 0.76, 0.38) * lamp * (1.0 - smoothstep(0.08, 0.34, length(d))) * (1.0 - day) * 0.85;
		}
	}
	COLOR = vec4(c, 1.0);
}
