shader_type canvas_item;

uniform sampler2D pressure : filter_linear, repeat_disable;
uniform vec2 origin;
uniform vec2 span;

void vertex() {
	// UV 存的是叶根的世界坐标，风、脚印和镜头缩放互相独立。
	vec2 root = UV;
	vec2 bend = (textureLod(pressure, (root - origin) / span, 0.0).rg - 128.0 / 255.0) * 2.5;
	float h = max(0.0, root.y - VERTEX.y);
	float flex = smoothstep(0.0, 24.0, h);
	float gust = sin(TIME * 1.2 - 0.006 * root.x - 0.002 * root.y);
	float ripple = sin(TIME * 3.9 - 0.047 * root.x + 0.028 * root.y);
	float wind = (0.17 + 0.28 * gust + 0.08 * ripple) * (1.0 - bend.y);
	VERTEX.x += h * (wind * (0.42 + flex * 0.63) + 1.08 * bend.x);
	VERTEX.y += h * (0.18 * wind + 0.78 * bend.y);
	COLOR.rgb *= 1.0 + flex * (0.1 * gust + 0.035 * ripple - 0.15 * bend.y);
}
