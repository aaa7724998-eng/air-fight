shader_type spatial;
// 佈景方塊：牆面自動長出窗戶，屋頂和小物件保持素面

global uniform float night;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying vec3 at;
varying vec3 face;
varying vec3 size;
varying flat vec3 tint;

void vertex() {
	size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	at = VERTEX * size;
	face = NORMAL;
	tint = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	vec3 col = tint;
	float n = texture(noise, (at.xz + at.yy) * 0.013 + tint.rg * 7.0).r;
	col *= 0.7 + 0.55 * n;
	ROUGHNESS = 0.9;
	if (abs(face.y) < 0.5 && size.x > 18.0 && size.x < 60.0 && size.y > 16.0) {
		vec2 uv = vec2(abs(face.x) > 0.5 ? at.z : at.x, size.y * 0.5 - at.y);      // 從屋簷往下數樓層
		vec2 cell = fract(uv / vec2(4.4, 4.2));
		vec2 px = fwidth(uv) / vec2(4.4, 4.2);
		float w = smoothstep(0.24 - px.x, 0.24 + px.x, cell.x) * (1.0 - smoothstep(0.76 - px.x, 0.76 + px.x, cell.x))
			* smoothstep(0.32 - px.y, 0.32 + px.y, cell.y) * (1.0 - smoothstep(0.76 - px.y, 0.76 + px.y, cell.y));
		w = mix(w, 0.23, smoothstep(0.25, 0.6, max(px.x, px.y)));
		col = mix(col, vec3(0.03, 0.045, 0.06), w * 0.85);
		ROUGHNESS = mix(0.9, 0.25, w);
		vec2 room = floor(uv / vec2(4.4, 4.2)) + floor(tint.rg * 91.0) + floor(size.xz);
		float lit = step(0.52, fract(sin(dot(room, vec2(12.99, 78.23))) * 43758.5));      // 夜裡半數窗戶亮著
		EMISSION = vec3(1.0, 0.72, 0.36) * w * mix(lit, 0.3, smoothstep(0.25, 0.6, max(px.x, px.y))) * night * 1.1;
	}
	ALBEDO = col;
	SPECULAR = 0.4;
}
