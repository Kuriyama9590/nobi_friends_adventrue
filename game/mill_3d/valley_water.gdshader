shader_type spatial;
render_mode depth_draw_never, specular_disabled;

uniform sampler2D chart : filter_linear, repeat_disable;
uniform vec2 extent;
uniform float span;
uniform bool canal_open = false;
varying vec2 field;

void vertex() {
	field = (MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}

float scatter(vec2 p) {
	vec3 n = fract(p.xyx*vec3(.1031,.103,.0973));
	n += dot(n,n.yzx+33.33);
	return fract((n.x+n.y)*n.z);
}

float current(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f*f*(3.-2.*f);
	return mix(mix(scatter(i),scatter(i+vec2(1.,0.)),f.x),
		mix(scatter(i+vec2(0.,1.)),scatter(i+1.),f.x),f.y)-.5;
}

void fragment() {
	vec2 course = texture(chart,field/extent).ga;
	float bank = (.5-course.x)*span;
	float angle = (course.y-.5)*6.2831853;
	float reach = smoothstep(46.,50.,field.y)*(1.-smoothstep(94.,99.,field.x));
	float speed = mix(.71,canal_open ? 1.18 : .29,reach);
	vec2 flow = vec2(cos(angle),sin(angle))*speed;
	// 两组交叠的流纹周期性重排，转弯时波峰不会随运行时长被拉成长丝。
	float phase = fract(TIME*.32);
	float offset = fract(phase+.5);
	vec2 p = field*vec2(1.64,1.);
	vec2 a = p-flow*phase*3.125*vec2(1.64,1.);
	vec2 b = p-flow*offset*3.125*vec2(1.64,1.)+17.;
	float k = abs(phase*2.-1.);
	float swell = mix(current(a*1.2),current(b*1.2),k);
	float ripple = mix(current(a*3.9+swell),current(b*3.9+swell),k);
	vec2 run = (p+vec2(swell*.08,ripple*.071))*vec2(7.3,18.);
	float line = current(run+vec2(.93*TIME,-4.9*TIME));
	float shoal = current(field*vec2(4.6,2.4))+.46*current(field*11.);
	float depth = smoothstep(.03,1.72,bank+.21*shoal);
	float sparkle = smoothstep(.32,.59,line+.38*ripple+.26*swell);
	float crest = 1.-smoothstep(.006,.032,abs(ripple+.12*line-.21));
	float foam = 1.-smoothstep(.01,.068,abs(bank-.29-.21*shoal-.15*swell));
	vec3 pool = mix(vec3(.14,.59,.46),vec3(.012,.217,.318),depth);
	pool += vec3(.056,.196,.23)*(swell+.66*ripple+.29*line);
	pool += vec3(.29,.58,.45)*(crest*.24+foam*.66);
	ALBEDO = mix(max(pool,vec3(.003)),vec3(.82,1.,.97),sparkle);
	ROUGHNESS = .83;
	ALPHA = clamp(.41+.41*depth+.12*line+.29*foam+.63*sparkle,.35,.97);
}
