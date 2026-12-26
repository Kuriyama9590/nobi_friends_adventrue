shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;

// 雪地反光填亮下半张脸，主光固定朝向后院的灯串，绕着雪人走时明暗也跟着表面。
uniform float dusk = 0.0;
uniform float shine = 0.0;
varying vec3 snow_tint;

void vertex() {
	vec3 c = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		c = c * (c * (c * 0.305306 + 0.682171) + 0.012523);
	}
	vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	float key = smoothstep(-0.8, 0.95, dot(n, vec3(-0.48, 0.69, 0.54)));
	vec3 bounce = mix(vec3(0.57, 0.64, 0.79), vec3(0.35, 0.43, 0.65), dusk);
	vec3 warm = mix(vec3(1.04, 1.01, 0.99), vec3(0.96, 0.87, 0.81), dusk);
	snow_tint = c * mix(bounce, warm, key);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float edge = 1.0 - clamp(dot(VIEW, n), 0.0, 1.0);
	float glint = smoothstep(0.96, 1.0, dot(n, vec3(-0.30, 0.37, 0.88)));
	ALBEDO = snow_tint + vec3(0.68, 0.80, 1.0) * edge * edge * 0.085
		+ vec3(1.0, 0.91, 0.74) * shine * glint;
}
