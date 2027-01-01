shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// 從裡面看出去的座艙罩：邊緣反光、細刮痕、陽光掃過時的亮斑，平常幾乎看不見

global uniform vec3 air_light;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 sun_dir = vec3(0.4, 0.5, 0.7);
varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float edge = pow(1.0 - ndv, 3.0);
	vec3 eye = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz);
	float sun = max(dot(eye, sun_dir), 0.0);
	float hair = texture(noise, vec2(at.z * 0.35 + at.x * 2.0, at.y * 9.0)).r;
	float scratch = smoothstep(0.62, 0.72, hair) * pow(sun, 24.0);
	float smear = texture(noise, at.zy * 0.45).r * 0.05;
	float bloom = pow(sun, 160.0) * 0.35;
	ALBEDO = mix(vec3(0.62, 0.74, 0.84), vec3(1.0, 0.95, 0.85), clamp(scratch + bloom, 0.0, 1.0)) * air_light;
	ALPHA = clamp(edge * 0.2 + smear * 0.55 + scratch * 0.3 + bloom, 0.0, 0.6);
}
