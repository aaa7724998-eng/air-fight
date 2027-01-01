shader_type spatial;
render_mode specular_schlick_ggx;

uniform vec3 deep : source_color = vec3(0.012, 0.09, 0.17);
uniform vec3 shallow : source_color = vec3(0.05, 0.24, 0.34);
uniform sampler2D waves : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 rim : source_color = vec3(0.72, 0.8, 0.86);      // 海天交界的顏色，每幀跟著天空
uniform vec3 mist : source_color = vec3(0.68, 0.77, 0.85);
uniform float density = 0.00005;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 a = texture(waves, world.xz / 420.0 + TIME * 0.006).xyz;
	vec3 b = texture(waves, world.zx / 1350.0 - TIME * 0.004).xyz;
	NORMAL_MAP = mix(a, b, 0.5);
	NORMAL_MAP_DEPTH = 0.55;
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(deep, shallow, f * 0.8 + (b.x - 0.5) * 0.5);
	float away = smoothstep(13000.0, 34000.0, length(VERTEX));      // 遠處融進天空，看不到海面的邊
	FOG = vec4(mix(mist, rim, away), max(1.0 - exp(-length(VERTEX) * density), away));
	ROUGHNESS = mix(0.28, 1.0, away);
	SPECULAR = 0.6 * (1.0 - away);
}
