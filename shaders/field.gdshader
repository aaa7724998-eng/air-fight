shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// 重點目標運作中的能量場。mode 0 = 防護穹頂（邊緣亮、格網流動），1 = 雷達掃描扇面，2 = 直立的通訊光柱

uniform vec3 tint : source_color = vec3(1.0, 0.25, 0.16);
uniform int mode = 0;
uniform float gain = 1.0;
varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	float a = 0.0;
	float dist = length(VERTEX);
	if (mode == 0) {
		float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 3.0);
		vec2 g = vec2(atan(at.z, at.x) * 11.46, at.y * 0.02);
		vec2 e = abs(fract(g + vec2(floor(g.y) * 0.5, 0.0)) - 0.5);
		vec2 px = fwidth(g);
		float net = (1.0 - smoothstep(0.02, 0.02 + px.x * 1.5, 0.5 - e.x)) + (1.0 - smoothstep(0.03, 0.03 + px.y * 1.5, 0.5 - e.y));
		float sweep = smoothstep(0.86, 1.0, fract(at.y / 900.0 - TIME * 0.22));
		a = rim * 0.3 + net * 0.055 * (1.0 - smoothstep(0.3, 0.8, px.y)) + sweep * 0.1;
		a *= smoothstep(0.0, 60.0, dist - 60.0);
	} else if (mode == 1) {
		a = pow(UV.x, 2.4) * (1.0 - UV.y) * 0.5 + smoothstep(0.985, 1.0, UV.x) * 0.6 * (1.0 - UV.y);
	} else {
		a = pow(1.0 - abs(UV.x - 0.5) * 2.0, 2.0) * (1.0 - UV.y) * (0.25 + 0.75 * smoothstep(0.8, 1.0, fract(UV.y * 3.0 + TIME * -0.0 - TIME * 0.7)));
	}
	ALBEDO = tint * a * gain;
}
