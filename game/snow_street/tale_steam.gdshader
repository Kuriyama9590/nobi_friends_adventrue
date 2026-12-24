shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;

// 几缕很薄的水汽，沿着开口向上散开。进度由演出时钟提供，暂停时不走。
instance uniform float moment = 0.0;
instance uniform float warmth = 1.0;

void fragment() {
	float y = 1.0 - UV.y;
	float wisps = 0.;
	for (int i = 0; i < 3; i++) {
		float idx = float(i);
		float phase = y * 8.0 - moment * 3.45 + idx * 2.35;
		float x = (idx - 1.) * .187 + .5 + .08*y*sin(phase) + .12*y*y;
		float r = (.017 + .089*y) * (.87 + .12*cos(phase * 1.2));
		float strand = 1. - smoothstep(.0, r * 1.72, abs(UV.x-x));
		wisps += strand * (.68 + .31*sin(phase * 1.55));
	}
	ALBEDO = vec3(1.,.94,.85);
	ALPHA = .32 * wisps * smoothstep(.00,.16,y) * (1.0-smoothstep(.17,1.,y)) * warmth;
}
