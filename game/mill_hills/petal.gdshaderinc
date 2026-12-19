// 五版山镇草叶与花瓣的片段色函数：无纹理、不读 TIME、不依赖其他全局符号。
// ink 是 Kit 的 sRGB 顶点色，lift 0..1 由根到梢，hue 0..1 是世界斑块；返回线性 ALBEDO。
vec3 meadow_ink(vec3 ink, float lift, float hue) {
	vec3 lin = pow(clamp(ink, vec3(0.0), vec3(1.0)), vec3(2.2));
	// 严格 g>r 才算叶片；r>=g（花瓣与花心）都走原色。
	float leaf = 1.0 - step(ink.g, ink.r);
	float t = smoothstep(0.0, 1.0, clamp(lift, 0.0, 1.0));
	float h = clamp(hue, 0.0, 1.0);
	// 草根柔和偏暗偏冷，嫩梢按斑块在冷绿与暖黄绿之间小幅摆动。
	vec3 root = lin * vec3(0.42, 0.50, 0.48) + vec3(0.004, 0.010, 0.012);
	vec3 tip = lin * mix(vec3(1.04, 1.09, 0.95), vec3(1.13, 1.08, 0.84), h);
	vec3 grass = mix(root, tip, t);
	grass = mix(grass, grass * vec3(1.10, 1.06, 0.82) + vec3(0.012, 0.010, 0.0), 0.45 * smoothstep(0.55, 1.0, t));
	grass *= 0.96 + 0.08 * h;
	// 花瓣与花心保留原色，只在根部略收一点。
	vec3 flower = lin * mix(0.93, 1.03, t) * mix(vec3(1.0), vec3(1.02, 1.0, 0.97), h);
	vec3 col = mix(flower, grass, leaf);
	// 软肩：按最亮通道整体收束，保持色相干净，高光不溢出成发光。
	float peak = max(col.r, max(col.g, col.b));
	return col * min(1.0, 0.94 / max(peak, 0.0001));
}
