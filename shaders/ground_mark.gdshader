shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// 貼在地面或海面的記號：飛機的影子、艦船的航跡。INSTANCE_CUSTOM.x：0 = 影子，1 = 航跡

global uniform float night;
global uniform vec3 air_light;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying flat float wake;
varying vec3 at;

void vertex() {
	wake = INSTANCE_CUSTOM.x;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.996, 1.0);      // 稍微拉近，不和地面搶深度
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;      // y = -1 是機頭或艦艏
	if (wake < 0.5) {
		float body = 1.0 - smoothstep(0.05, 0.16, abs(p.x)) ;
		float span = clamp((p.y + 0.35) * 0.95, 0.0, 0.82);
		float wing = (1.0 - smoothstep(span - 0.1, span + 0.06, abs(p.x))) * step(-0.35, p.y) * (1.0 - smoothstep(0.42, 0.6, p.y));
		float shape = max(body * (1.0 - smoothstep(0.75, 0.95, abs(p.y))), wing);
		ALBEDO = vec3(0.01, 0.015, 0.025);
		ALPHA = shape * COLOR.a * (1.0 - night * 0.8);
	} else {
		float down = (p.y + 1.0) * 0.5;
		float n = texture(noise, at.xz / 90.0 + vec2(TIME * 0.02)).r;
		float arms = exp(-pow((abs(p.x) - 0.12 - down * 0.72) * 9.0, 2.0)) * (1.0 - down);
		float churn = (1.0 - smoothstep(0.1, 0.24, abs(p.x))) * exp(-down * 2.6);
		ALBEDO = vec3(0.86, 0.92, 0.95) * max(air_light, vec3(0.2));
		ALPHA = clamp((arms * 0.7 + churn) * smoothstep(0.3, 0.62, n + 0.16), 0.0, 0.85) * COLOR.a * (1.0 - smoothstep(0.55, 1.0, down)) * smoothstep(0.0, 0.06, down);
	}
}
