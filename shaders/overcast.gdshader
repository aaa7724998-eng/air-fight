shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// 高空雲幕：蓋住天空的一層，風會吹動，閃電時從裡面亮起來

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float cover = 0.0;
uniform vec3 shade : source_color = vec3(0.5, 0.54, 0.6);
uniform vec3 horizon : source_color = vec3(0.7, 0.75, 0.8);
uniform float flash = 0.0;
uniform vec2 flash_at = vec2(0.0);
varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = at.xz / 15000.0;
	float n = texture(noise, uv + TIME * 0.0011).r * 0.62 + texture(noise, uv * 3.1 - TIME * 0.0017).r * 0.38;
	float body = smoothstep(1.0 - cover * 1.05, 1.32 - cover * 0.95, n + 0.32);
	float far = smoothstep(6000.0, 26000.0, distance(at.xz, CAMERA_POSITION_WORLD.xz));
	vec3 col = shade * (0.62 + 0.62 * n);
	col += vec3(0.75, 0.82, 1.0) * flash * exp(-distance(at.xz, flash_at) / 4200.0) * 1.6;
	ALBEDO = mix(col, horizon, far);
	ALPHA = body * (1.0 - far * far);
}
