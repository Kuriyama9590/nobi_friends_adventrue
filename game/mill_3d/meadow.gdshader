shader_type spatial;
render_mode specular_disabled;

// 草色、石缝与树叶漏下来的光共用世界坐标，河道两边的纹理不会沿岸线断开。
uniform bool mill = true;
varying vec2 field;

void vertex() {
	field = (MODEL_MATRIX * vec4(VERTEX,1.)).xz;
}

vec3 seed(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031,.103,.0973));
	q += dot(q,q.yxz+33.33);
	return fract((q.xxy+q.yzz)*q.zyx);
}

float mottling(vec2 p) {
	vec2 base = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.-2.*f);
	return mix(mix(seed(base).x,seed(base+vec2(1.,0.)).x,f.x),
		mix(seed(base+vec2(0.,1.)).x,seed(base+1.).x,f.x),f.y)-.5;
}

float rounded(vec2 p,vec2 half_size,float radius) {
	vec2 d = abs(p)-half_size+radius;
	return length(max(d,vec2(0.)))+min(max(d.x,d.y),0.)-radius;
}

vec3 stones(vec2 p,float cloud,float clump,float grain,float edge) {
	// 不同排稍微错缝。棱角上留磨亮的一线，剥落处显出潮湿的泥和苔。
	vec2 q = p+vec2(clump,cloud)*.046+grain*.012;
	float row = floor(q.y/.46);
	vec3 layout = seed(vec2(row,13.));
	vec2 size = vec2(.64+layout.x*.29,.46);
	q /= size;
	q.x += layout.z+.51*row;
	vec3 slab = seed(floor(q));
	vec2 local = (fract(q)-.5)*size;
	float bevel = .048+slab.x*.079;
	float d = rounded(local,size*.5,bevel)+.012*grain+.004*clump;
	vec2 outward = normalize(sign(local)*max(vec2(.00001),abs(local)-size*.5+bevel));
	float light = dot(outward,vec2(-.78,-.62));
	float lip = 1.-smoothstep(.002,.045,abs(d+.022));
	vec3 rock = mix(vec3(.705,.596,.466),vec3(.958,.877,.711),.17+.63*slab.y);
	rock += vec3(.115,.046,-.022)*(slab.z-.5);
	rock += .048*cloud+.068*clump+.078*grain;
	rock += light*(.013+.113*lip)-.053*lip;
	float moss = smoothstep(.28,.65,clump+.49*grain+.12*slab.z+.23*edge);
	vec3 clay = mix(vec3(.552,.465,.342),vec3(.402,.481,.216),moss);
	float face = smoothstep(.003,.022,-d-.023*moss);
	return mix(clay+.094*grain,rock,face);
}

void fragment() {
	vec2 p = field;
	vec2 house = mill ? vec2(6.90,5.) : vec2(4.45,3.60);
	float cloud = mottling(p*.29);
	float turf = mottling(p*.83+vec2(11.,39.));
	float clump = mottling(p*3.9);
	float grain = mottling(p*32.3);
	float blade = mottling(p*vec2(22.,8.)+vec2(clump*.78+p.y*3.3,2.1));
	float meadow = smoothstep(-.50,.49,.84*cloud+.61*turf+.21*clump);
	vec3 greens = mix(vec3(.315,.533,.318),vec3(.766,.803,.391),meadow);
	greens += vec3(.98,.90,.47)*(.112*clump+.131*blade+.070*grain);
	float bank = abs(p.x-9.)-1.75;
	if (mill) {
		greens = mix(vec3(.306,.427,.27)+.12*clump,greens,smoothstep(.01,.91,bank+.23*turf));
	}
	// 门前扇形的小院渐窄，接上穿过草地的石径。
	float z = p.y-house.y;
	float bend = sin(.36*z)*smoothstep(2.,8.,z);
	float path = abs(p.x+bend*.73)-1.41-min(.49,max(0.,(4.-z)*.11));
	float apron = rounded(vec2(p.x+.17,z-.74),vec2(house.x-.47,2.24),1.28);
	float road = max(-z-1.,min(path,apron));
	float rough = .37*turf+.25*clump+.145*blade+.06*grain;
	float rim = smoothstep(-.52,.23,road+rough);
	vec3 stone = stones(p,cloud,clump,grain,rim);
	float cover = smoothstep(-.16,.18,road+rough);
	vec3 earth = mix(stone,mix(vec3(.694,.584,.397)+.13*grain,greens,.47),rim*.8);
	vec3 paint = mix(earth,greens,cover);
	// 墙脚的接触暗部不依赖阴影贴图精度，远离房屋时给草尖留下斑驳日光。
	float foot = rounded(p,house,.14);
	float fringe = smoothstep(1.1,5.8,foot);
	float gaps = smoothstep(.03,.40,turf+.42*clump+.28*cloud);
	paint *= 1.+fringe*(.145*gaps-.046);
	paint *= mix(vec3(.66,.68,.71),vec3(1.),smoothstep(-.14,.77,foot));
	ALBEDO = pow(max(paint,vec3(.005)),vec3(2.2));
	ROUGHNESS = 1.;
}
