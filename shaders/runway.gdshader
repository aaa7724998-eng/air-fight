shader_type spatial;
// 跑道與滑行道：中線、邊線、端線、胎痕、補丁。half_size 是半長與半寬（公尺）

uniform vec2 half_size = vec2(625.0, 35.0);
uniform float major = 1.0;       // 1 = 跑道，0 = 滑行道
global uniform float night;
uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 at;

void vertex() {
	at = VERTEX;
}

float band(float v, float w) {
	float px = max(fwidth(v), 0.001);
	return (1.0 - smoothstep(w, w + px, abs(v))) * min(1.0, w * 2.0 / px);
}

void fragment() {
	float n = texture(noise, at.xz / 160.0).r;
	float slab = texture(noise, floor(at.xz / vec2(48.0, 18.0)) * 0.37).r;
	vec3 col = mix(vec3(0.075, 0.078, 0.083), vec3(0.17, 0.17, 0.165), 1.0 - major) * (0.65 + 0.4 * n + 0.45 * slab);
	float x = abs(at.x);
	float z = abs(at.z);
	float touch = smoothstep(560.0, 470.0, x) * smoothstep(250.0, 380.0, x) * exp(-z * z / 90.0);
	col *= 1.0 - 0.6 * touch * major * (0.6 + 0.6 * n);
	float paint = 0.0;
	if (major > 0.5) {
		paint = band(at.z, 0.7) * step(fract(at.x / 60.0), 0.55) * step(x, half_size.x - 70.0);
		paint = max(paint, band(z - half_size.y + 4.0, 0.7));
		paint = max(paint, step(half_size.x - 50.0, x) * step(x, half_size.x - 12.0) * step(z, half_size.y - 7.0) * step(0.5, fract(z / 5.6)));
		paint = max(paint, step(abs(x - half_size.x + 170.0), 24.0) * step(abs(z - 11.0), 4.0));
		ALBEDO = mix(col, vec3(0.72), paint * (0.55 + 0.4 * n));
	} else {
		paint = max(band(at.z, 0.5), band(z - half_size.y + 2.0, 0.4));
		ALBEDO = mix(col, vec3(0.65, 0.48, 0.08), paint * 0.8);
	}
	float edge_lamp = step(abs(z - half_size.y + 1.6), 1.1) * step(fract(at.x / 30.0), 0.075);      // 夜間跑道邊燈
	EMISSION = (major > 0.5 ? vec3(1.0, 0.86, 0.6) : vec3(0.15, 0.35, 1.0)) * edge_lamp * night * 6.0;
	ROUGHNESS = 0.9;
}
