shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled, fog_disabled;
// 任務光柱：從地面直通高空，離得越遠畫得越粗，幾公里外、雲層上方都看得到。done 0→1 時由紅轉藍、炸開消失

uniform vec3 tint : source_color = vec3(1.0, 0.16, 0.1);
uniform float done = 0.0;
uniform float born = 1.0;
varying float high;
varying vec3 away;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	float d = distance(CAMERA_POSITION_WORLD.xz, foot.xz);
	float r = clamp(d * 0.011, 28.0, 190.0) * (1.0 + done * 5.0) * born;
	high = VERTEX.y;
	VERTEX.xz *= r;
	VERTEX.y *= 14000.0;
	away = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float core = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 2.2);
	float y = high * 14000.0;
	float pulse = smoothstep(0.72, 1.0, fract(y / 900.0 - TIME * 0.55));
	float fade = pow(1.0 - high, 1.6) * smoothstep(0.0, 0.002, high + 0.001);
	float near_cam = smoothstep(150.0, 900.0, length(away));      // 飛進光柱裡不要整片紅
	vec3 c = mix(tint, vec3(0.2, 0.62, 1.0), smoothstep(0.0, 0.25, done));
	ALBEDO = c * (1.15 + 1.1 * pulse + done * 1.5);
	ALPHA = clamp(core * fade * (0.5 + 0.45 * pulse) * mix(0.25, 1.0, near_cam) * (1.0 - smoothstep(0.3, 1.0, done)), 0.0, 0.95);
}
