shader_type spatial;
render_mode specular_disabled;

varying vec3 place;
varying float height;

float random_at(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031,.103,.0973));
	q += dot(q,q.yxz+33.33);
	return fract((q.x+q.y)*q.z);
}

float leaves(vec2 p) {
	vec2 i = floor(p);
	vec2 w = fract(p);
	w = w*w*(3.-2.*w);
	return mix(mix(random_at(i),random_at(i+vec2(1.,0.)),w.x),
		mix(random_at(i+vec2(0.,1.)),random_at(i+1.),w.x),w.y)-.5;
}

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	height = VERTEX.y;
	float lobes = leaves(VERTEX.xz*2.8+root.xz)+leaves(VERTEX.zy*3.4+root.xy);
	VERTEX *= 1.+.175*lobes;
	place = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

// 三个方向共同取样，冠顶和靠镜头的一面都有完整、圆短的叶斑。
float foliage(vec3 p) {
	return .63*(leaves(p.xz)+leaves(p.zy+12.4)+leaves(p.yx-16.7));
}

void fragment() {
	float broad = foliage(place*2.8);
	float flecks = foliage(place*8.3);
	float shade = .32*broad+.24*flecks;
	float sun = smoothstep(-.77,1.,height+shade*1.51);
	vec3 hue = mix(COLOR.rgb*vec3(.65,.76,.86),COLOR.rgb*vec3(1.16,1.10,1.02),sun);
	hue += vec3(.095,.096,.034)*smoothstep(.11,.24,flecks+broad*.32)*sun;
	hue += shade*.34;
	ALBEDO = pow(max(hue,vec3(.01)),vec3(2.2));
	ROUGHNESS = 1.;
}
