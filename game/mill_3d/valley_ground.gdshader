shader_type spatial;
render_mode specular_disabled;

// chart 的 RGB 是道路、河槽与石院的有符号距离，正值在外。
uniform sampler2D chart : filter_linear, repeat_disable;
uniform vec2 extent;
uniform float span;
varying vec2 field;

void vertex() {
	field = (MODEL_MATRIX*vec4(VERTEX,1.)).xz;
	float bank = (textureLod(chart,field/extent,0.).g-.5)*span;
	// 水线在 -0.18 m 处。磨坊墙下留一个陡槽，让斗板完全入水。
	float wheel = 1.-smoothstep(1.8,2.8,length((field-vec2(41.52,36.))*vec2(1.5,1.)));
	float depth = max(.0,-bank);
	VERTEX.y -= .18*(1.-smoothstep(0.,.26,bank))+.88*smoothstep(0.,mix(1.02,.26,wheel),depth);
}

vec3 seed(vec2 i) {
	vec3 v = fract(i.xyx*vec3(.1031,.103,.0973));
	v += dot(v,v.yzx+33.33);
	return fract((v.xxy+v.yzz)*v.zyx);
}

float noise2(vec2 v) {
	vec2 i = floor(v), f = fract(v);
	f = f*f*(3.-2.*f);
	return mix(mix(seed(i).x,seed(i+vec2(1.,0.)).x,f.x),
		mix(seed(i+vec2(0.,1.)).x,seed(i+1.).x,f.x),f.y)-.5;
}

// 石板逐排错缝，靠沟槽一侧留出湿苔和被车轮压亮的棱边。
vec3 pavement(vec2 p,float grain,float lump,float rim,bool court) {
	float height = court ? .395 : .48;
	float row = floor(p.y/height);
	vec2 size = vec2(height*(1.36+seed(vec2(row,21.)).x*.63),height);
	vec2 q = p/size+vec2(row*.5,0.);
	vec3 slab = seed(floor(q));
	float bevel = .035+slab.x*.067;
	vec2 local = (fract(q)-.5)*size;
	vec2 corner = abs(local)-size*.5+bevel;
	float d = length(max(corner,vec2(0.)))+min(max(corner.x,corner.y),0.)-bevel+.013*grain;
	float moss = smoothstep(.16,.56,lump+.47*grain+.25*rim);
	vec3 soil = mix(vec3(.58,.47,.32),vec3(.37,.46,.23),moss);
	vec3 hue = mix(vec3(.71,.59,.48),vec3(.96,.86,.69),.18+.62*slab.y);
	hue += (slab.z-.5)*vec3(.105,.04,-.055);
	float lit = dot(normalize(sign(local)*max(corner,vec2(.0001))+vec2(.000001)),vec2(-.78,-.62));
	hue += (.083*lit-.054)*(1.-smoothstep(.003,.038,abs(d+.024)));
	float blur = min(.12,fwidth(p.x)+fwidth(p.y))*.41;
	float face = smoothstep(.006-blur,.022+blur,-d-.016*moss);
	return mix(soil,hue,face)+grain*.075+lump*.073;
}

void fragment() {
	vec2 p = field;
	vec3 dist = (texture(chart,p/extent).rgb-.5)*span;
	float cloud = noise2(p*.26);
	float tuft = noise2(p*.85+13.7);
	float lump = noise2(p*4.3);
	float grain = noise2(p*34.2);
	float blade = noise2(p*vec2(24.,8.)+vec2(p.y*2.6+lump,.89));
	float tone = smoothstep(-.48,.51,.84*cloud+.6*tuft+.19*lump);
	vec3 turf = mix(vec3(.31,.523,.32),vec3(.78,.81,.41),tone);
	turf += vec3(.98,.90,.47)*(.112*lump+.138*blade+.08*grain);
	// 西南角保留平面图的两片麦田。沿垄种麦，垄间露出深色泥土。
	vec2 wheat = abs(p-vec2(7.,97.))-vec2(5.,11.);
	vec2 hill = abs(p-vec2(9.5,125.5))-vec2(7.5,8.5);
	float plot = min(max(wheat.x,wheat.y),max(hill.x,hill.y));
	float ridge = cos((p.x-2.)*6.2831853/(p.y<113. ? 1.66667 : 2.5));
	vec3 soil = vec3(.77,.55,.294)-.12*ridge+.14*tuft+.11*lump+.12*grain;
	turf = mix(soil,turf,smoothstep(-.44,.21,plot+.34*lump));
	float rough = .38*tuft+.22*lump+.123*blade+.04*grain;
	float rim = smoothstep(-.58,.06,dist.r+rough);
	float court = 1.-smoothstep(-1.1,.37,dist.b+rough*1.46);
	float pave = max(1.-rim,court);
	vec2 q = p+vec2(lump,cloud)*.036+grain*.012;
	vec3 rock = pavement(q,grain,lump,rim,dist.b<.0 && dist.r>.0);
	// 两条横向大街铺浅石，中间走出两道车辙。院落换成偏红的暖砖。
	float lane = min(abs(p.y-55.),abs(p.y-113.));
	float rut = 1.-smoothstep(.022,.16,abs(lane-.82+.045*tuft+.032*cloud));
	rock *= vec3(1.,1.,1.)-court*vec3(.01,.065,.078)-.19*rut*(.72+tuft*.46+grain*.38);
	vec3 verge = mix(vec3(.73,.60,.42)+.14*grain,turf,.42);
	vec3 paint = mix(mix(turf,verge,1.-smoothstep(-.12,.18,dist.r+rough)),rock,pave);
	vec3 bed = mix(vec3(.33,.49,.43),vec3(.58,.54,.36),smoothstep(-.92,.04,dist.g));
	paint = mix(bed+.12*lump+.12*grain,paint,smoothstep(-.01,.82,dist.g+.2*tuft));
	ALBEDO = pow(max(paint,vec3(.005)),vec3(2.2));
	ROUGHNESS = 1.;
}
