shader_type canvas_item;
// 座艙罩上的水珠與被氣流往後拉的水痕。不讀取畫面（手機上很貴），只畫亮暗邊緣

uniform float amount = 0.0;
uniform float speed = 1.0;
uniform vec3 light = vec3(1.0);

float h(vec2 p) {
	return fract(sin(dot(p, vec2(41.7, 289.3))) * 43758.5453);
}

void fragment() {
	vec2 uv = (UV - vec2(0.5, 0.62)) * vec2(2.17, 1.0);
	float r = length(uv);
	float ang = atan(uv.y, uv.x);
	vec4 sum = vec4(0.0);
	for (int layer = 0; layer < 2; layer++) {
		float lanes = 46.0 + float(layer) * 31.0;      // 水痕由前方中心向外放射
		float lane = floor(ang / 6.2831853 * lanes);
		float seed = h(vec2(lane, float(layer) * 7.0));
		float run = r * (1.5 + seed) - TIME * speed * (0.22 + seed * 0.5) + seed * 19.0;
		float cell = floor(run);
		float f = fract(run);
		if (h(vec2(lane, cell + 3.0)) > amount * 0.5) continue;
		float mid = 0.5 + 0.22 * sin(run * 3.0 + seed * 9.0);
		float across = abs(fract(ang / 6.2831853 * lanes) - mid) * r * 6.28 / lanes * 60.0;
		float drop = smoothstep(1.0, 0.35, length(vec2(across * 1.25, (f - 0.86) * 13.0)));
		float tail = smoothstep(0.55, 0.0, across) * smoothstep(0.1, 0.84, f) * step(f, 0.86) * 0.17;
		float rim = drop * smoothstep(0.2, 0.9, across + (f - 0.86) * 3.0);
		sum += vec4(vec3(0.75, 0.82, 0.88) + rim * 0.6, 1.0) * (drop * 0.3 + tail) * smoothstep(0.12, 0.45, r);
	}
	COLOR = vec4(sum.rgb / max(sum.a, 0.001) * light, min(sum.a, 0.6));
}
