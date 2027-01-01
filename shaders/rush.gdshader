shader_type canvas_item;
// 王牌時刻：畫面邊緣染藍、向外拉出的光絲，中央保持清楚

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float flash : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 q = UV - 0.5;
	float r = length(q * vec2(1.25, 1.0));
	float a = atan(q.y, q.x);
	float streak = texture(noise, vec2(a * 1.9, r * 0.35 - TIME * 0.5)).r * texture(noise, vec2(a * 5.1 + 0.3, r * 0.2 - TIME * 0.9)).r;
	float edge = smoothstep(0.3, 0.78, r);
	float beat = 0.88 + 0.12 * sin(TIME * 5.0);
	float ray = smoothstep(0.2, 0.42, streak) * smoothstep(0.26, 0.6, r);
	vec3 blue = mix(vec3(0.03, 0.22, 0.85), vec3(0.55, 0.85, 1.0), ray);
	float alpha = clamp(edge * 0.72 * beat + ray * 0.4, 0.0, 0.92) * strength;
	COLOR = vec4(mix(blue, vec3(0.85, 0.95, 1.0), flash), max(alpha, flash * 0.75));
}
