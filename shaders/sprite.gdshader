shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;
// 爆炸、煙、熱焰彈共用的柔邊光團，整批一次繪製。COLOR 可大於 1；
// INSTANCE_CUSTOM.x = 1 時貼近鏡頭不淡出，.y 是旋轉角度

global uniform vec3 air_light;
uniform sampler2D puff : source_color, filter_linear_mipmap;
varying flat float keep;

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	float a = INSTANCE_CUSTOM.y;
	vec2 p = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy * size;
	vec4 centre = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	POSITION = PROJECTION_MATRIX * (centre + vec4(p, 0.0, 0.0));
	VERTEX = (centre + vec4(p, 0.0, 0.0)).xyz;
	MODELVIEW_MATRIX = mat4(1.0);
	keep = INSTANCE_CUSTOM.x;
}

void fragment() {
	float hot = clamp((max(COLOR.r, max(COLOR.g, COLOR.b)) - 0.55) * 2.5, 0.0, 1.0);      // 火光自己會亮，煙要跟著天色變暗
	ALBEDO = COLOR.rgb * mix(air_light, vec3(1.0), hot);
	ALPHA = texture(puff, UV).a * COLOR.a * max(keep, smoothstep(50.0, 260.0, length(VERTEX)));
}
