shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform sampler2D paper_ink : source_color, filter_linear_mipmap, repeat_disable;
instance uniform float written : hint_range(0.0,1.0) = 1.0;

uniform vec2 drawing_range = vec2(0.0);

void fragment() {
	vec4 stroke = texture(paper_ink,UV);
	float tip = mix(0.116,0.883,clamp(written * 1.24,0.,1.));
	// 字写完再给「碗」添两道横线。
	if (drawing_range.y > 0.) {
		tip = mix(drawing_range.x, drawing_range.y, written);
	} else if (UV.y > 0.854) {
		float start = UV.y > 0.868 ? 0.91 : 0.81;
		tip = mix(0.675,0.894,clamp((written-start)*11.,0.,1.));
	}
	ALBEDO=stroke.rgb;
	ALPHA=stroke.a*(1.-smoothstep(tip-.003,tip+.002,UV.x));
}
