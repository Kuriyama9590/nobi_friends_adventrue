shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;

// 前院窗户的暖光落在雪上。压实的碎雪跟着原件滚，镜头移动时不在屏幕上游走。
uniform float dusk = 0.0;
uniform float shine = 0.0;
uniform bool pressed = false;
varying vec3 snow_tint;
varying vec3 snow_local;

float grain(vec3 p) {
	p = fract(p * vec3(0.1031, 0.11369, 0.13787));
	p += dot(p, p.yxz + 19.19);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	snow_local = VERTEX;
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
	if (pressed) {
		vec3 p = snow_local * 23.0;
		float detail = 1.0 - smoothstep(0.38, 1.05, length(fwidth(p)));
		float flakes = grain(floor(p)) - 0.5;
		float dents = sin(p.x * 0.74 + sin(p.z)) * sin(p.y + 0.65 * p.z + sin(p.x));
		ALBEDO *= 1.0 + (0.069 * flakes + 0.044 * dents) * detail;
	}
}
