shader_type spatial;
uniform float wind_time=0.;
render_mode cull_disabled, specular_disabled;
#include "res://mill_3d/cutaway.gdshaderinc"

instance uniform float tree_limit = 0.;
varying vec3 place;
varying float foliage;

void vertex() {
	foliage = 1.-step(.75,COLOR.a);
	place=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	float wave=dot(place.xz,vec2(.65,.41))-wind_time*1.68;
	float pulse=dot(place,vec3(2.43,3.83,-1.73))-wind_time*3.12;
	VERTEX.xyz+=vec3(.047*sin(wave)+.013*sin(pulse),.009*cos(pulse),.023*cos(wave*.83))*foliage;
}

float seed(vec3 q) {
	q = fract(q*vec3(.1031,.1013,.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}

float wash(vec2 p) {
	vec2 i=floor(p);
	vec2 f=smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(seed(vec3(i,1.)),seed(vec3(i+vec2(1.,0.),1.)),f.x),
		mix(seed(vec3(i+vec2(0.,1.),1.)),seed(vec3(i+1.,1.)),f.x),f.y);
}

// 三个投影面各自取短叶笔触，斜视树冠不再把叶纹拉成条带。
float leaves(vec2 p){
	float hue=wash(p*2.36+wash(p*4.6)*.32);
	vec2 cell=p*vec2(5.5,8.8)+hue*1.29;
	float fade=1.-smoothstep(.26,1.1,length(fwidth(cell)));
	cell.x+=.5*mod(floor(cell.y),2.);
	float tint=seed(vec3(floor(cell),3.));
	vec2 leaf=fract(cell)-.5;
	leaf.y+=leaf.x*(tint-.5)*1.37;
	float brush=1.-smoothstep(.25,.475,abs(leaf.y)*1.41+leaf.x*leaf.x*1.92);
	float tips=brush*fade*(tint-.35)*.362;
	return tips+.162*(hue-.5)+.092*(smoothstep(.46,.57,hue+tips)-.5);
}

void fragment() {
	if (tree_limit<=0. || -VERTEX.z<tree_limit){
		if (tree_limit>0. && -VERTEX.z<2.35 && dot(INV_VIEW_MATRIX[2].xyz,window_dir)>.997) discard;
		if (hidden_by_camera(SCREEN_UV,INV_VIEW_MATRIX[2].xyz,FRAGCOORD.xy)) discard;
	}
	vec3 ink = COLOR.rgb;
	vec2 p=vec2(place.x+.72*place.z,place.y+.24*place.x-.3*place.z);
	vec3 normal=mat3(INV_VIEW_MATRIX)*NORMAL;
	float sun=smoothstep(-.58,.84,normal.y);
	if(foliage>.4) {
		// 大片冷暖团块上叠错位的短叶，远处只留综合色。
		vec3 weights=normal*normal;
		float tint=dot(weights,vec3(leaves(place.zy),leaves(place.xz),leaves(place.xy)));
		ink*=mix(vec3(.81,.85,.92),vec3(1.08,1.05,.95),sun);
		ink+=vec3(1.,.84,.38)*tint;
		ink.b+=.047*(1.-sun);
	} else if(ink.r<.69) {
		vec2 line=vec2((place.x+place.z*.64)*19.,place.y*1.26);
		float vein=wash(line+wash(p*1.55)*2.);
		ink+=vec3(.156,.109,.076)*(vein-.52);
	}
	ALBEDO = pow(max(ink,vec3(.01)),vec3(2.2));
	ROUGHNESS = 1.;
}
