shader_type canvas_item;

// 三块踏板使用地图尺寸。所有采样在木料局部坐标中，变焦时节疤不会游走。
float hash(vec2 p) {
	vec3 a = fract(p.xyx * vec3(.1031,.1030,.0973));
	a += dot(a,a.yzx+33.33);
	return fract((a.x+a.y)*a.z);
}
float noise(vec2 p) {
	vec2 q = floor(p);
	vec2 f = smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(hash(q),hash(q+vec2(1,0)),f.x),mix(hash(q+vec2(0,1)),hash(q+1.),f.x),f.y);
}
float plank(vec2 p, float radius) {
	vec2 q = abs(p) - vec2(116.5,33.5) + radius;
	return length(max(q,0.)) + min(max(q.x,q.y),0.) - radius;
}
vec3 grain(vec2 p,float i) {
	vec2 d = (p-vec2(80.-57.*i,31.)) * vec2(.38,1.);
	float r = length(d);
	float sweep = .82*noise(p*vec2(.018,.083)+i*24.)+.56*sin(.044*p.x+3.2*i);
	float y = p.y + sweep - 1.7*d.y*exp(-r*.18);
	vec2 q = vec2(p.x,y);
	float g = noise(q*vec2(.027,.41)+i*3.);
	float streaks = noise(q*vec2(.085,1.15)+i*41.);
	float cut = sin(y*1.73+.38*g+.7*sin(.12*y));
	float pore = smoothstep(.68,.92,streaks);
	float broad = noise(q*vec2(.014,.077)+i*25.);
	vec3 tint = mix(vec3(.67,.437,.30),vec3(.955,.815,.615),.56*broad+.28*g+.16*streaks);
	tint += .025*cut-.038*pore+.048*(noise(2.1*p)-.5);
	tint += .05*(1.-smoothstep(0.,49.,p.y));
	float knot = 1.-smoothstep(0.,12.,r);
	tint -= knot*(.024+.115*pow(.5+.5*sin(3.6*r+.8*g),4.));
	tint -= vec3(.23,.21,.17)*(1.-smoothstep(1.,2.4,r));
	tint -= .095*smoothstep(92.,138.,p.x);
	return tint;
}
void fragment() {
	vec2 p = UV * vec2(238.,184.)-vec2(98.,93.);
	vec4 out_color = vec4(0.);
	for(int j=0;j<3;j++){
		float i = float(j);
		vec2 a = p-vec2(20.5,-57.5+i*56.);
		float d = plank(a,28.);
		if (d<.3) {
			float face = plank(a+vec2(1.5,4.),27.)+5.;
			vec3 wood = grain(vec2(p.x,a.y+33.5),i);
			float ao = smoothstep(22.,33.,a.y);
			wood -= .082*ao;
			float bevel = clamp(.5*(plank(a+vec2(.55,3.2),27.)-plank(a+vec2(2.45,4.8),27.)),-1.,1.);
			wood += vec3(.17,.14,.105)*bevel*(1.-smoothstep(.1,3.,abs(face)));
			vec3 side = wood*vec3(.69,.60,.56)+.018*sin(a.y*2.6+noise(a));
			side += .04*noise(p*vec2(.48,.08));
			vec3 paint = mix(wood,side,smoothstep(-.22,.4,face));
			paint = mix(paint,vec3(.33,.205,.18),smoothstep(-1.6,-.3,d));
			out_color = vec4(paint,1.-smoothstep(-.55,.3,d));
		}
	}
	COLOR = vec4(out_color.rgb,out_color.a * COLOR.a);
}
