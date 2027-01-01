shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// 膨脹的爆風殼：只有邊緣看得見，帶著被壓縮的空氣紋路

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
instance uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.6, 1.0);
instance uniform float age = 0.0;
varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rim = pow(1.0 - ndv, 2.6);
	float n = texture(noise, vec2(atan(at.z, at.x) * 0.9, at.y * 0.8) + age * 0.15).r;
	float near_cam = smoothstep(20.0, 90.0, length(VERTEX));
	ALBEDO = mix(tint.rgb, vec3(1.0), rim * 0.5) * 1.35;
	ALPHA = (rim * (0.55 + 0.7 * n) + 0.05 * smoothstep(0.5, 0.7, n)) * tint.a * pow(1.0 - age, 1.5) * near_cam;
}
