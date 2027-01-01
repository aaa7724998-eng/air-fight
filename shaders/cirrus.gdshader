shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// 一萬多公尺高的卷雲：被高空風拉成絲，慢慢移動

global uniform vec3 air_light;
uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float amount = 0.6;
uniform vec2 wind = vec2(1.0, 0.3);
varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 w = normalize(wind);
	vec2 p = vec2(dot(at.xz, w), dot(at.xz, vec2(-w.y, w.x)));
	p.x += TIME * 28.0;
	float field = texture(noise, p / vec2(52000.0, 38000.0)).r;
	float bend = texture(noise, p / 21000.0 + 0.3).r;
	float hair = texture(noise, vec2(p.x / 30000.0, p.y / 3600.0 + bend * 0.3)).r;
	float fine = texture(noise, vec2(p.x / 9000.0, p.y / 1100.0 + bend * 0.5)).r;
	float a = smoothstep(0.46, 0.72, field) * smoothstep(0.3, 1.0, hair * 0.72 + fine * 0.3);
	float far = distance(at.xz, CAMERA_POSITION_WORLD.xz);
	ALBEDO = vec3(0.97, 0.98, 1.0) * air_light;
	ALPHA = a * amount * (1.0 - smoothstep(20000.0, 42000.0, far));
}
