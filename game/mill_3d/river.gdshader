shader_type spatial;
render_mode cull_disabled, depth_draw_never, specular_disabled;

varying vec2 stream;

float scatter(vec2 p) {
	vec3 n = fract(p.xyx*vec3(.1031,.103,.0973));
	n += dot(n,n.yzx+33.33);
	return fract((n.x+n.y)*n.z);
}

float current(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.-2.*f);
	return mix(mix(scatter(i),scatter(i+vec2(1.,0.)),f.x),
		mix(scatter(i+vec2(0.,1.)),scatter(i+vec2(1.)),f.x),f.y)-.5;
}

void vertex() {
	stream = VERTEX.xz;
}

void fragment() {
	vec2 p = stream;
	// 河床的深浅固定，细浪叠在向南漂移的长波上。
	float distance_to_bank = 1.75 - abs(p.x);
	float shoal = current(p*vec2(4.6,2.4)) + .5*current(p*11.);
	float depth = smoothstep(.03,1.31,distance_to_bank+.23*shoal);
	vec2 run = p-vec2(0.,TIME*.73);
	float swell = current(run*vec2(2.6,1.4));
	float ripple = current((run+swell*.105)*vec2(8.,3.2)+vec2(.28*TIME,.22*TIME));
	vec2 refraction = vec2(swell*.18+ripple*.07,ripple*.12);
	float line = current((run+refraction)*vec2(13.,24.)+vec2(.31*TIME,6.3*TIME));
	float glints = current((run+refraction)*vec2(26.,48.)+vec2(0.,13.4*TIME));
	float sparkle = smoothstep(.35,.55,line+glints*.5+ripple*.27);
	float crest = 1.-smoothstep(.006,.039,abs(ripple+.09*line-.22));
	float lacing = 1.-smoothstep(.01,.065,abs(distance_to_bank-.26-.26*shoal-.14*swell));
	vec3 pool = mix(vec3(.139,.57,.423),vec3(.014,.197,.295),depth);
	pool += vec3(.056,.195,.23)*(swell+.63*ripple+.39*line+glints*.18);
	pool += vec3(.25,.53,.45)*(crest*.31+lacing*.63);
	pool = mix(pool,vec3(.82,1.,.97),sparkle);
	ALBEDO = max(pool,vec3(.003));
	ROUGHNESS = .83;
	ALPHA = clamp(.44+.37*depth+.13*line+.27*lacing+.65*sparkle,.35,.97);
}
