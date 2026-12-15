shader_type canvas_item;
render_mode unshaded;

// 板面顺纹切开，年轮遇节疤绕行。篷布用相互垂直的细线和慢起伏的折痕。
uniform sampler2D grain : filter_linear, repeat_enable;
uniform bool vertical = false;
uniform bool linen = false;
uniform bool deck = false;
varying vec2 at;

void vertex() {
	at = VERTEX;
}

float sample_grain(vec2 p) {
	return texture(grain,p/512.0).r-0.5;
}

void fragment() {
	vec2 p = vertical ? at.yx : at;
	float sun = sample_grain(at*0.096);
	float mottling = sample_grain(at*0.42+sun*17.0);
	float flecks = sample_grain(p*3.9);
	float tint = 0.34*sun+0.19*mottling+0.17*flecks;
	if (linen) {
		float fold = cos(p.x*0.087 + mottling*0.34 + sin(p.y*0.038)*0.84);
		float seam = sin(p.x*2.0)*sin(p.y*2.8)*0.029;
		tint += 0.051*fold+seam;
		// 篷檐下的阴影从顶部向下淡去。
		tint -= 0.18*smoothstep(-195.0,-176.0,p.y)*(1.0-smoothstep(-176.0,-130.0,p.y));
	} else {
		float warm = smoothstep(0.0,0.22,COLOR.r-COLOR.b);
		vec2 k = mod(p+vec2(85.0,37.0),vec2(193.0,86.0))-vec2(96.5,43.0);
		float core = length(k*vec2(0.36,1.0));
		float rings = p.y + 9.0*sample_grain(p*vec2(0.053,0.22));
		rings += 0.8*k.y*exp(-0.004*core*core);
		float fibres = sample_grain(vec2(p.x*0.14,rings*3.65));
		float veins = sample_grain(vec2(p.x*0.23,rings*7.4));
		float knot = cos(core*2.0)*exp(-0.01*core*core);
		tint += warm*(fibres*0.34+veins*0.16+knot*0.073-0.073);
		if (vertical) {
			tint -= 0.13*smoothstep(58.0,131.0,abs(p.x));
		}
		if (deck) {
			float wall = 1.0-smoothstep(-5.0,45.0,p.y+27.0-0.09*p.x);
			float roof = smoothstep(-200.0,-153.0,p.x)*(1.0-smoothstep(72.0,124.0,p.x));
			tint -= 0.23*roof*wall;
			tint -= 0.12*smoothstep(60.0,136.0,p.y);
		}
	}
	vec3 dye = mix(COLOR.rgb,vec3(dot(COLOR.rgb,vec3(0.24,0.68,0.08))),0.16);
	COLOR.rgb = clamp(dye*(1.0+tint)+vec3(0.006,0.009,0.015),vec3(0.0),vec3(1.0));
}
