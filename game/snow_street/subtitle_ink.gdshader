shader_type canvas_item;

// 字幕逐字淡入：未进入 fade_rects 的字保持原样（COLOR 已由引擎乘好字体图集、描边与字色），
// 只对正在出现的几个字所在的 Label 本地包围盒乘上各自透明度，不改动文字排版与位置。
uniform int fade_count = 0;
uniform vec4 fade_rects[32];
uniform float fade_alphas[32];

varying vec2 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float factor = 1.0;
	for (int i = 0; i < 32; i++) {
		if (i >= fade_count) {
			break;
		}
		vec4 r = fade_rects[i];
		if (local_pos.x >= r.x && local_pos.x < r.x + r.z && local_pos.y >= r.y && local_pos.y < r.y + r.w) {
			factor = min(factor, fade_alphas[i]);
		}
	}
	if (factor < 1.0) {
		COLOR.a *= factor;
	}
}
