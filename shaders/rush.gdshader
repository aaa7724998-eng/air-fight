shader_type canvas_item;
// 全攻擊模式的畫面邊緣。surge 是開始和轉換階段時的一下爆發；平時只留四角的藍與偶爾掠過的細絲，看一分鐘也不累

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float surge : hint_range(0.0, 1.0) = 0.0;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform float flow = 0.0;      // 光絲流動的累積量，俯衝時走得快

void fragment() {
	vec2 q = UV - 0.5;
	float r = length(q * vec2(1.2, 1.0));
	float a = atan(q.y, q.x);
	float corner = smoothstep(0.46, 0.8, r);
	float wide = smoothstep(0.3, 0.76, r);
	// 平時的細絲：稀疏、半透明、一條一條經過
	float lane = texture(noise, vec2(a * 3.3, 0.17)).r;
	float pass = texture(noise, vec2(a * 7.0 + 0.3, r * 0.22 - flow)).r;
	float thread = smoothstep(0.6, 0.74, pass) * smoothstep(0.45, 0.6, lane) * smoothstep(0.4, 0.66, r);
	// 爆發時整圈往外拉
	float burst = smoothstep(0.2, 0.42, texture(noise, vec2(a * 1.9, r * 0.35 - flow * 1.8)).r * texture(noise, vec2(a * 5.1 + 0.3, r * 0.2 - flow * 3.0)).r) * smoothstep(0.24, 0.6, r);
	float breath = 0.9 + 0.1 * sin(TIME * 1.6);
	float calm = corner * 0.42 * breath + thread * 0.3;
	float alpha = clamp(calm + (wide * 0.5 + burst * 0.5) * surge, 0.0, 0.9) * strength;
	vec3 blue = mix(vec3(0.03, 0.24, 0.8), vec3(0.6, 0.88, 1.0), clamp(thread + burst * surge, 0.0, 1.0));
	COLOR = vec4(mix(blue, vec3(0.85, 0.95, 1.0), flash), max(alpha, flash * 0.7));
}
