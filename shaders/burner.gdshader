shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// 後燃器火焰：核心白熱、外圍依敵我偏藍或偏紅、馬赫環；power 是油門

instance uniform float power = 1.0;
instance uniform float foe = 0.0;      // 0 = 我方偏藍，1 = 敵方偏紅
varying float along;

void vertex() {
	along = UV.y * 2.0;      // 圓柱側面佔貼圖上半，0 = 噴口，1 = 尾端
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float core = pow(facing, 2.0);
	float fade = pow(clamp(1.0 - along, 0.0, 1.0), 1.4);
	float rings = 0.65 + 0.35 * cos(along * 34.0 - TIME * 3.0) * (1.0 - along);
	float flick = 0.9 + 0.1 * sin(TIME * 71.0 + along * 9.0);
	vec3 cool = mix(vec3(0.1, 0.34, 1.0) * 1.7, vec3(0.72, 0.9, 1.0) * 2.2, core * (1.0 - along) * (1.0 - along));
	vec3 angry = mix(vec3(1.0, 0.16, 0.05) * 1.7, vec3(1.0, 0.72, 0.5) * 2.2, core * (1.0 - along) * (1.0 - along));
	ALBEDO = mix(cool, angry, foe) * flick;
	ALPHA = clamp(core * fade * rings * power * 1.5, 0.0, 0.95);
}
