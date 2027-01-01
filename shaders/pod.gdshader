shader_type canvas_item;
// 導引莢艙的熱影像：把 3D 畫面轉成灰階，熱的東西發亮（單位和飛機由 thermal 全域參數負責變亮），加上掃描線、雜訊、暗角

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float strength : hint_range(0.0, 1.0) = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float line = floor(uv.y / SCREEN_PIXEL_SIZE.y / 3.0);
	float tick = floor(TIME * 24.0);
	uv.x += (hash(vec2(line, tick)) - 0.5) * 0.0011 + step(0.997, hash(vec2(floor(line / 9.0), tick))) * 0.006;      // 偶爾撕裂
	vec3 here = textureLod(screen, SCREEN_UV, 0.0).rgb;
	vec3 c = textureLod(screen, uv, 0.0).rgb;
	vec2 px = SCREEN_PIXEL_SIZE * 2.5;
	vec3 halo = (textureLod(screen, uv + vec2(px.x, 0.0), 0.0).rgb + textureLod(screen, uv - vec2(px.x, 0.0), 0.0).rgb
		+ textureLod(screen, uv + vec2(0.0, px.y), 0.0).rgb + textureLod(screen, uv - vec2(0.0, px.y), 0.0).rgb) * 0.25;
	float lum = dot(c, vec3(0.28, 0.5, 0.22));
	float soft = dot(halo, vec3(0.28, 0.5, 0.22));
	float cold = clamp((lum + (lum - soft) * 1.4 - 0.09) * 0.9, 0.0, 0.52);      // 地面壓暗並銳化
	float heat = smoothstep(0.78, 0.94, min(c.r, min(c.g, c.b)) * 0.5 + max(halo.r, max(halo.g, halo.b)) * 0.5);
	float v = max(cold, heat);
	v += (hash(floor(uv / SCREEN_PIXEL_SIZE / 2.0) + tick * 7.13) - 0.5) * 0.07;
	v *= 0.93 + 0.07 * sin(uv.y / SCREEN_PIXEL_SIZE.y * 2.1);
	vec2 q = UV - 0.5;
	float corner = max(abs(q.x) * 1.02, abs(q.y)) * 0.6 + length(q * vec2(1.0, 0.9)) * 0.55;
	v *= 1.0 - smoothstep(0.42, 0.63, corner) * 0.93;
	COLOR = vec4(mix(here, vec3(v * 0.97, v, v * 0.96), strength), 1.0);
}
