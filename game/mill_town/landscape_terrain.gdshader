shader_type canvas_item;

// 同一张无缝颗粒图在大范围铺出草坡明暗、路面的车辙与河床的细小反光。
uniform sampler2D paper : filter_linear, repeat_enable;
uniform int style = 0;
uniform float current = 1.0;
uniform vec4 footsteps[5];
varying vec2 at;
varying float runout;

float wash(vec2 p) {
	return texture(paper, p / 384.0).r - 0.5;
}

void vertex() {
	at = VERTEX;
	runout = 12000.0*COLOR.r;
	if (style==1) COLOR.r = COLOR.g * 1.19;
}

void fragment() {
	vec2 p = at * vec2(1.0,1.42);
	float field = wash(p * 0.068);
	float grain = wash(p * 0.54 + field * 25.0);
	float fibre = wash(p * 3.32);
	if (style == 0) {
		float cloud = wash(p*0.028 - TIME * vec2(0.67,0.22));
		// 同一阵风先过田埂，再拨动较细的草梢。脚底只压弯近处的草。
		float gust = wash(p*.046 - vec2(6.5,2.8)*TIME);
		float bend = 1.2*sin(p.x*.024+p.y*.032-2.1*TIME)+gust*8.;
		float pressure = 0.;
		for (int i=0;i<5;i++) {
			vec2 d = p-footsteps[i].xy*vec2(1.,1.42);
			float falloff = 1.-smoothstep(0.,2304.,dot(d,d));
			pressure=max(pressure,falloff);
			bend += (d.x*.42+footsteps[i].z*.024)*falloff;
		}
		float blades = wash(p * vec2(4.3,1.6) + vec2(p.y*0.47+bend,pressure*6.));
		float meadow = smoothstep(-0.24,0.28,field + grain * 0.55 + blades*0.25);
		COLOR.rgb *= mix(vec3(0.71,0.86,0.85),vec3(1.18,1.07,0.89),meadow);
		COLOR.rgb *= 1.-.18*pressure+.072*gust;
		COLOR.rgb += vec3(0.65,0.71,0.35)*(grain*0.23 + fibre*0.11 + blades*0.21 + cloud*0.29);
	} else if (style == 1) {
		float edge = abs(UV.x*2.0-1.0);
		float line = 1.0-smoothstep(0.025,0.14,abs(edge-0.47+grain*0.065));
		float worn = edge + grain*0.11 + field*0.09 + fibre*0.1;
		COLOR.rgb += vec3(1.0,0.85,0.67) * (field*0.13+grain*0.11+fibre*0.14-line*0.056);
		COLOR.rgb *= mix(1.0,0.78,smoothstep(0.77,0.99,worn));
		float ends = smoothstep(0.0,78.0,min(runout,UV.y*125.0));
		COLOR.a *= (1.0-smoothstep(0.83,1.0,worn))*ends;
	} else if (style == 2) {
		vec2 flow = vec2(UV.x*2.0,UV.y - TIME*current*0.36);
		float depth = max(min(UV.x,1.0-UV.x)*2.0,1.0-COLOR.a);
		float swell = wash(flow*98.0+grain*7.0);
		float wave = wash(vec2(0.24,1.25)*p-vec2(7.0,TIME*23.0)+swell*26.0);
		float shine = smoothstep(0.25,0.46,wave+swell*0.35);
		float surf = depth + wave*0.047 + grain*0.059 + swell*0.09;
		float ripple = 1.0-smoothstep(0.004,0.022,abs(surf-0.071));
		vec3 bed = mix(vec3(0.59,0.86,0.73),vec3(0.20,0.58,0.65),smoothstep(0.0,0.63,surf));
		bed += vec3(0.69,0.87,0.88)*(field*0.18 + swell*0.17 + wave*0.07 + shine*0.49 + ripple*0.46);
		COLOR.rgb *= bed;
		COLOR.a *= smoothstep(-0.03,0.05,surf);
	} else {
		float fibres = wash(p*vec2(0.37,3.4)+grain*1.3);
		COLOR.rgb *= 1.0+field*0.105+grain*0.13+fibre*0.12+fibres*0.10;
	}
}
