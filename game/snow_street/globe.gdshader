shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// 客厅水晶球与壁炉雪景球共用同一层玻璃。正面留清，窗光只落在两侧。
void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float nv = clamp(dot(n, v), 0.0, 1.0);
	float fres = pow(1.0 - nv, 3.2);
	float l1 = exp(-pow(abs(n.x + 0.67 - n.y * 0.22) * 14.0, 2.0))
		* smoothstep(0.05, 0.45, n.y) * (1.0 - smoothstep(0.58, 0.86, n.y)) * smoothstep(0.15, 0.65, n.z);
	float l2 = exp(-pow(abs(n.x - 0.78 + n.y * 0.12) * 27.0, 2.0))
		* smoothstep(0.0, 0.30, n.y) * (1.0 - smoothstep(0.35, 0.65, n.y)) * smoothstep(0.10, 0.60, n.z);
	float crown = smoothstep(0.88, 0.985, dot(n, normalize(vec3(0.18, 0.86, 0.47))));
	float window = smoothstep(0.984, 0.995, dot(n, normalize(vec3(-0.42, 0.65, 0.61))));
	float sheen = l1 * 0.65 + l2 * 0.43 + crown * 0.17 + window * 0.50;
	vec3 col = mix(vec3(0.46, 0.76, 0.80), vec3(0.88, 0.95, 0.97), clamp(sheen + fres * 0.5, 0.0, 1.0));
	ALBEDO = min(col, vec3(0.90));
	ALPHA = clamp(0.020 + fres * 0.46 + sheen * 0.47, 0.0, 0.56);
}
