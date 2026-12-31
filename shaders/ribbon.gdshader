shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
// 拖尾：CPU 只在長出新的一段時更新網格；朝向鏡頭、變寬、淡出都在這裡算。
// VERTEX 中心線上的點、NORMAL 走向、UV.x 左右側、UV.y 產生時間；UV2.x = 1 是跟著機身走的端點，UV2.y = 1 是尾端（透明）

global uniform vec3 air_light;
instance uniform vec3 head;          // 目前的端點
instance uniform float now = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform vec3 shape = vec3(1.2, 0.0, 2.0);     // 寬度、尾端額外變寬、消散秒數

varying float fade;

void vertex() {
	bool tip = UV2.x > 0.5;
	vec3 p = tip ? head : VERTEX;
	vec3 dir = tip ? head - VERTEX : NORMAL;      // 端點的 VERTEX 存的是前一個點
	float k = tip ? 0.0 : clamp((now - UV.y) / shape.z, 0.0, 1.0);
	vec3 side = cross(dir, CAMERA_POSITION_WORLD - p);
	side /= max(length(side), 0.0001);
	p += side * (shape.x + shape.y * k) * 0.75 * (UV.x < 0.5 ? 1.0 : -1.0);
	fade = (1.0 - k) * (1.0 - UV2.y) * smoothstep(45.0, 190.0, distance(CAMERA_POSITION_WORLD, p));   // 貼近鏡頭時淡出
	VERTEX = p;
}

void fragment() {
	ALBEDO = tint.rgb * max(air_light, vec3(0.3));
	ALPHA = tint.a * fade * (1.0 - abs(UV.x * 2.0 - 1.0));      // 兩側柔邊
}
