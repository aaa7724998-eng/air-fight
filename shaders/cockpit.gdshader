shader_type spatial;
render_mode cull_disabled;
// 座艙內裝。頂點色 alpha：1 = 一般表面，0.8 = 顯示器（COLOR.r 選頁面），0.5 = 夜間背光的按鍵，0.3 = 抬頭顯示器玻璃（另一份材質）
// 顯示器的姿態、航向、位置都從 MODEL_MATRIX 算，不需要程式每幀更新

global uniform float night;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
global uniform vec3 air_light;
uniform float alarm = 0.0;                // 飛彈來襲的紅燈，0~1 閃爍
uniform vec3 blaze = vec3(0.0);           // 艙外的閃光（熱焰彈、齊射），從兩側照進來
varying vec3 at;
varying vec3 face;
varying flat vec3 viewer;
varying flat vec3 nose;
varying flat vec3 wing;
varying flat vec3 spot;

void vertex() {
	at = VERTEX;
	face = NORMAL;
	viewer = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	nose = -normalize(MODEL_MATRIX[2].xyz);
	wing = normalize(MODEL_MATRIX[0].xyz);
	spot = MODEL_MATRIX[3].xyz;
}

float stroke(float d, float w) {
	float px = max(fwidth(d), 0.0005);
	return 1.0 - smoothstep(w, w + px, abs(d));
}

// 姿態儀：天地球、俯仰刻度、機翼符號
vec3 attitude(vec2 p) {
	float pitch = asin(clamp(nose.y, -1.0, 1.0));
	vec3 level = normalize(cross(nose, vec3(0.0, 1.0, 0.0)) + vec3(0.00001));
	float roll = atan(dot(wing, cross(level, nose)), dot(wing, level));
	vec2 q = mat2(vec2(cos(roll), sin(roll)), vec2(-sin(roll), cos(roll))) * p;
	float h = q.y + pitch * 0.95;
	vec3 c = mix(vec3(0.16, 0.09, 0.035), vec3(0.03, 0.15, 0.32), smoothstep(-0.006, 0.006, h));
	c += vec3(0.8) * stroke(h, 0.008);
	float rung = abs(fract(h / 0.166 + 0.5) - 0.5) * 0.166;
	c += vec3(0.6) * stroke(rung, 0.004) * step(abs(q.x), 0.11 + 0.07 * step(0.5, fract(h / 0.332))) * step(0.02, abs(h)) * step(abs(p.y), 0.36);
	float bar = max(stroke(p.y, 0.012) * step(0.1, abs(p.x)) * step(abs(p.x), 0.27), stroke(length(p), 0.014));
	return mix(c, vec3(1.0, 0.72, 0.1), bar);
}

// 雷達：扇形掃描與回波
vec3 radar(vec2 p) {
	vec2 q = p + vec2(0.0, 0.42);
	float r = length(q);
	float a = atan(q.x, q.y);
	float fan = step(abs(a), 0.95) * step(r, 0.86);
	float rings = stroke(fract(r / 0.215 + 0.5) - 0.5, 0.012);
	float sweep = sin(TIME * 1.7) * 0.95;
	float trail = exp(-abs(a - sweep) * 5.0);
	vec3 c = vec3(0.0, 0.2, 0.08) * fan * (0.25 + trail) + vec3(0.08, 0.6, 0.25) * rings * fan * 0.5;
	c += vec3(0.1, 0.7, 0.3) * max(stroke(abs(a) - 0.95, 0.008) * step(r, 0.86), stroke(a, 0.004) * step(r, 0.86) * 0.4);
	for (int i = 0; i < 5; i++) {
		float k = float(i);
		vec2 blip = vec2(sin(k * 2.4 + TIME * 0.05 + spot.x * 0.0004) * 0.3, 0.02 + 0.36 * fract(k * 0.37 + spot.z * 0.00006));
		float d = max(abs(p.x - blip.x), abs(p.y - blip.y));
		c += vec3(0.4, 1.0, 0.5) * step(d, 0.018) * (0.45 + 0.8 * exp(-abs(atan(blip.x, blip.y + 0.42) - sweep) * 3.0));
	}
	return c;
}

// 移動地圖：地面格線隨位置捲動、機頭朝上
vec3 chart(vec2 p) {
	float head = atan(nose.x, -nose.z);
	vec2 w = mat2(vec2(cos(head), sin(head)), vec2(-sin(head), cos(head))) * vec2(p.x, -p.y) * 5200.0 + spot.xz;
	float n = texture(noise, w / 14000.0).r;
	vec3 c = mix(vec3(0.015, 0.07, 0.13), vec3(0.06, 0.13, 0.06), smoothstep(0.5, 0.53, n));
	c += vec3(0.1, 0.25, 0.2) * stroke(n - 0.515, 0.006);
	vec2 g = abs(fract(w / 1500.0) - 0.5) - 0.5;
	c += vec3(0.05, 0.16, 0.16) * max(stroke(g.x, 0.012), stroke(g.y, 0.012));
	c += vec3(0.2, 0.75, 0.7) * max(stroke(length(p) - 0.2, 0.004), stroke(length(p) - 0.4, 0.004)) * 0.6;
	float jet = max(1.0 - step(0.0, abs(p.x) * 2.2 - (0.05 - p.y)) - step(p.y, -0.04), 0.0) * step(abs(p.y), 0.06);
	return mix(c, vec3(1.0), jet);
}

// 圓形備用儀表
vec3 gauge(vec2 p, float value) {
	float r = length(p);
	float a = atan(p.x, p.y);
	vec3 c = vec3(0.012);
	c += vec3(0.75) * step(abs(fract(a * 1.9098593 + 0.5) - 0.5), 0.05) * step(0.36, r) * step(r, 0.44);
	float t = a - value;
	c += vec3(1.0, 0.95, 0.85) * step(abs(r * sin(t)), 0.022) * step(0.0, r * cos(t)) * step(r, 0.36);
	c += vec3(0.3) * step(r, 0.05);
	return c * step(r, 0.47);
}

// 後視鏡：把視線反射到機尾，算出天空、地面、雙垂尾和機背的輪廓
vec3 mirror(vec2 p) {
	vec3 r = reflect(normalize(at - viewer), normalize(face));
	r = normalize(r + vec3(p.x * 0.7, p.y * 0.34, 0.0));      // 凸面鏡，視野放寬才照得到整個機尾
	vec3 w = normalize(wing * r.x + cross(-nose, wing) * r.y - nose * r.z);
	vec3 sky = mix(vec3(0.34, 0.44, 0.52), vec3(0.04, 0.13, 0.34), smoothstep(0.0, 0.6, w.y));
	vec3 land = mix(vec3(0.22, 0.29, 0.31), vec3(0.05, 0.085, 0.06), smoothstep(0.0, -0.4, w.y));
	vec3 c = mix(land, sky, smoothstep(-0.008, 0.008, w.y)) * air_light;
	if (r.z > 0.05) {
		vec3 tail = at + r * ((6.2 - at.z) / r.z);
		float x = abs(tail.x);
		float fin = step(abs(x - 1.3 - (tail.y - 0.25) * 0.34), mix(0.13, 0.05, clamp((tail.y - 0.25) * 0.5, 0.0, 1.0))) * step(0.2, tail.y) * step(tail.y, 2.3);
		float spine = step(tail.y, 0.95 - x * x * 0.3);
		c = mix(c, vec3(0.035, 0.045, 0.065) * (0.5 + air_light), max(fin, spine));
		c += vec3(0.08, 0.36, 0.75) * fin * step(2.14, tail.y);
	}
	return c * 0.85;
}

// 導引莢艙的待機畫面：灰階地面、瞄準框
vec3 pod(vec2 p) {
	float head = atan(nose.x, -nose.z);
	vec2 w = mat2(vec2(cos(head), sin(head)), vec2(-sin(head), cos(head))) * vec2(p.x, -p.y - 0.4) * 1600.0 + spot.xz;
	float n = texture(noise, w / 2600.0).r * 0.6 + texture(noise, w / 420.0).r * 0.4;
	vec3 c = vec3(smoothstep(0.25, 0.8, n)) * 0.32;
	vec2 q = abs(p);
	float frame = stroke(max(q.x, q.y) - 0.16, 0.005) * step(0.08, min(q.x, q.y));
	float cross_line = max(stroke(p.x, 0.003) * step(0.03, q.y) * step(q.y, 0.1), stroke(p.y, 0.003) * step(0.03, q.x) * step(q.x, 0.1));
	c += vec3(0.75, 0.9, 0.8) * max(frame, cross_line);
	c += vec3(0.7, 0.85, 0.75) * stroke(q.y - 0.42, 0.003) * step(q.x, 0.42);
	return c;
}

void fragment() {
	float kind = COLOR.a;
	vec3 col = pow(COLOR.rgb, vec3(2.2));
	ROUGHNESS = 0.82;
	SPECULAR = 0.3;
	if (kind > 0.7 && kind < 0.9) {
		vec2 p = UV - 0.5;
		p.y = -p.y;
		int page = int(COLOR.r * 10.0 + 0.5);
		vec3 lit;
		float gain = mix(1.15, 0.62, night);
		if (page == 6) { lit = mirror(p); gain = 1.0; }
		else if (page == 7) lit = pod(p);
		else if (page == 0) lit = radar(p);
		else if (page == 1) lit = attitude(p);
		else if (page == 2) lit = chart(p);
		else if (page == 3) lit = gauge(p, spot.y * 0.0018);
		else if (page == 4) lit = gauge(p, 0.6 + sin(TIME * 0.9) * 0.04 + nose.y);
		else lit = gauge(p, atan(nose.x, -nose.z));
		float scan = page == 6 ? 1.0 : 0.94 + 0.06 * sin(UV.y * 300.0);
		ALBEDO = vec3(0.008);
		EMISSION = lit * scan * gain;
		ROUGHNESS = 0.2;
	} else {
		float worn = texture(noise, vec2(at.x + at.z, at.y + at.z * 0.5) * 1.7).r;
		ALBEDO = col * (0.8 + 0.4 * worn);
		if (kind < 0.7) {
			EMISSION = col * (0.12 + 0.9 * night);
			ROUGHNESS = 0.5;
			EMISSION += vec3(1.0, 0.05, 0.02) * alarm * 1.6 * step(COLOR.g * 2.0, COLOR.r);      // 紅色燈號跟著亮滿
		}
		vec3 n = normalize(face);
		EMISSION += (col + 0.012) * vec3(1.0, 0.07, 0.035) * alarm * (1.6 + 1.6 * max(n.y, 0.0));
		EMISSION += (col + 0.01) * blaze * (0.35 + 1.3 * abs(n.x) + 0.4 * max(n.y, 0.0));
	}
}
