// 暖灰明暗与柔和毛边，沿用模型顶点色。
vec3 wool_surface(vec3 base_color, vec3 normal_view, vec3 view_dir) {
	float facing = clamp(dot(normal_view, view_dir), 0.0, 1.0);
	// 暖灰：侧转处略微压暗并偏暖，正对和贴边都回到顶点色，轮廓不出现暗线。
	float lum = dot(base_color, vec3(0.2126, 0.7152, 0.0722));
	vec3 warm_gray = vec3(lum) * vec3(1.03, 0.96, 0.90) * 0.86;
	float side = 4.0 * facing * (1.0 - facing);
	vec3 col = mix(base_color, warm_gray, 0.4 * side);
	// 毛边：越贴视线越亮，幅度很小。
	float rim = pow(1.0 - facing, 2.8);
	return col * (1.0 + 0.06 * rim);
}
