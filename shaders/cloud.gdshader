shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;

global uniform vec3 air_light;
uniform float shade = 1.0;
uniform sampler2D puff : source_color, filter_linear_mipmap;

void vertex() {
	// 永遠面向鏡頭，保留各團雲的縮放
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * sx, INV_VIEW_MATRIX[1] * sy, INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec4 c = texture(puff, UV);
	float dist = length(VERTEX);
	ALBEDO = mix(vec3(0.72, 0.79, 0.88), vec3(1.0, 0.985, 0.95), 1.0 - UV.y) * COLOR.rgb * shade * air_light;
	// 靠近鏡頭時淡出，避免整片白；遠處融入霧氣
	ALPHA = c.a * COLOR.a * smoothstep(40.0, 260.0, dist) * (1.0 - smoothstep(9000.0, 14000.0, dist));
}
