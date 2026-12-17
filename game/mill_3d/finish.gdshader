shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "res://mill_3d/cutaway.gdshaderinc"
varying vec3 pos;
// 不透明木构用顶点色的第四通道区分灯芯和窗玻璃。试样默认白天。
uniform float window_light : hint_range(0.,1.) = 0.;

float hash(vec2 p) {
	vec3 q=fract(vec3(p.xyx)*vec3(.1031,.103,.0973));
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float noise2(vec2 p){
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y)-.5;
}

void vertex() {
	pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment() {
	if (hidden_by_camera(SCREEN_UV,INV_VIEW_MATRIX[2].xyz,FRAGCOORD.xy)) discard;
	vec3 ink=COLOR.rgb;
	vec2 p=pos.xy+pos.z*vec2(.49,.81);
	float mottling=noise2(p*4.)*.14+noise2(p*23.)*.095+noise2(p*91.)*.085;
	float timber=step(ink.b*1.15,ink.g)*step(ink.g*1.2,ink.r)*step(ink.r,.84);
	float wave=noise2(UV*vec2(1.4,6.));
	float grain=noise2(UV*vec2(2.,61.)+wave*3.);
	float cuts=noise2(UV*vec2(3.,21.)+wave*1.4);
	float patina=mottling+timber*(.29*grain+.22*cuts);
	vec3 coat=pow(ink,vec3(2.2))*(1.+patina);
	coat*=mix(vec3(.72,.73,.77),vec3(1.),smoothstep(-.12,.89,pos.y));
	ALBEDO=coat;
	float lit=window_light*(1.-COLOR.a);
	EMISSION=vec3(1.36,.63,.14)*lit;
	ALBEDO*=1.-lit;
	ROUGHNESS=1.;
}
