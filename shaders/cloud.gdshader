shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;
// 雲團：每團知道自己在整朵雲的哪個方向，受光面亮、底部暗、逆光時鑲銀邊；邊緣隨時間翻捲。
// INSTANCE_CUSTOM = 在雲中的方向 xyz、亂數

global uniform vec3 air_light;
uniform float shade = 1.0;
uniform vec3 sun_dir = vec3(0.4, 0.5, 0.7);      // 指向太陽
uniform vec3 sun_tint : source_color = vec3(1.0, 0.95, 0.86);
uniform vec3 deep : source_color = vec3(0.47, 0.55, 0.68);
uniform float silver = 1.0;
uniform float thin = 0.0;                         // 0 飽滿，1 快散開
uniform sampler2D puff : source_color, filter_linear_mipmap;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying vec3 lump;
varying float seed;
varying vec2 spin;

void vertex() {
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	sx *= 1.0 + 0.05 * sin(TIME * 0.11 + INSTANCE_CUSTOM.w * 30.0);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * sx, INV_VIEW_MATRIX[1] * sy, INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	lump = INSTANCE_CUSTOM.xyz;
	seed = INSTANCE_CUSTOM.w;
	float a = seed * 6.28;
	spin = vec2(cos(a), sin(a));
}

void fragment() {
	vec2 q = UV - 0.5;
	vec4 c = texture(puff, mat2(vec2(spin.x, spin.y), vec2(-spin.y, spin.x)) * q + 0.5);
	float curl = texture(noise, q * 0.42 + vec2(seed * 7.0, seed * 3.0) + TIME * vec2(0.0016, -0.0022)).r;
	float body = smoothstep(0.0, 0.62, c.a * 1.25 - curl * (0.34 + thin * 0.3));
	float dist = length(VERTEX);
	vec2 r = q * 2.0;
	body *= 1.0 - smoothstep(0.82, 0.98, length(r));      // 貼圖轉過角度，角落會取到隔壁
	vec3 ball = (INV_VIEW_MATRIX * vec4(r.x, -r.y, sqrt(max(0.05, 1.0 - dot(r, r))) * 0.8, 0.0)).xyz;
	vec3 n = normalize(lump * 1.5 + ball * 0.6 + vec3(0.0, (curl - 0.5) * 1.2, 0.0));
	float lit = smoothstep(-0.35, 0.8, dot(n, sun_dir));
	lit *= mix(0.55, 1.0, smoothstep(-0.55, 0.25, lump.y + ball.y * 0.3));      // 底部照不到光
	vec3 eye = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	float rim = pow(max(dot(eye, sun_dir), 0.0), 10.0) * (1.0 - body * 0.75);
	vec3 col = mix(deep, sun_tint * 1.06, lit) + sun_tint * rim * 0.9 * silver;
	ALBEDO = col * COLOR.rgb * shade * air_light;
	// 靠近鏡頭時淡出，避免整片白；遠處融入霧氣
	ALPHA = body * COLOR.a * smoothstep(40.0, 260.0, dist) * (1.0 - smoothstep(17000.0, 25000.0, dist));
}
