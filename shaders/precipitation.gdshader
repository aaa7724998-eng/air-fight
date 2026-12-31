shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// 雨絲與雪花：固定數量的小片在鏡頭四周的方盒裡循環，位置全在 GPU 算

global uniform vec3 air_light;
uniform vec3 drift = vec3(0.0);       // 粒子相對世界累積的位移（只需要對盒子取餘數）
uniform vec3 streak = vec3(0.0, -1.0, 0.0);     // 相對鏡頭的拖影向量（公尺）
uniform float half_box = 26.0;
uniform float width = 0.02;
uniform float amount = 1.0;
uniform float flake = 0.0;            // 1 = 雪花（圓點），0 = 雨絲
uniform vec4 tint : source_color = vec4(0.75, 0.82, 0.9, 0.35);
varying float fade;

float h(float n) {
	return fract(sin(n * 91.3458) * 47453.5453);
}

void vertex() {
	float id = float(INSTANCE_ID);
	vec3 seat = vec3(h(id + 0.1), h(id + 7.7), h(id + 13.3)) * half_box * 2.0;
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 p = mod(seat + drift - cam, half_box * 2.0) - half_box;      // 相對鏡頭
	vec3 along = streak;
	vec3 side = normalize(cross(along, p) + vec3(0.0001));
	float d = length(p);
	float w = width * (0.6 + d * 0.055);
	vec3 up = mix(along * 0.5, normalize(cross(side, p) + vec3(0.0001)) * w, flake);
	vec3 at = cam + p + side * VERTEX.x * 2.0 * w + up * VERTEX.y * 2.0;
	fade = smoothstep(half_box, half_box * 0.6, d) * smoothstep(0.7, 3.0, d) * step(h(id + 3.3), amount);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
}

void fragment() {
	float soft = 1.0 - abs(UV.x * 2.0 - 1.0);
	float dot_shape = 1.0 - smoothstep(0.25, 1.0, length(UV * 2.0 - 1.0));
	ALBEDO = tint.rgb * max(air_light, vec3(0.3));
	ALPHA = tint.a * fade * mix(soft, dot_shape, flake);
}
