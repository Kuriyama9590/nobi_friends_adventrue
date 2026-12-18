shader_type spatial;
render_mode cull_disabled, specular_disabled;
varying vec2 local;
float hash(vec2 p){return fract(sin(dot(p,vec2(46.26,27.61)))*4375.5);}
float noise_at(vec2 p){
	vec2 i=floor(p),f=smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
}
#include "res://mill_hills/water.gdshaderinc"
void vertex(){ local=VERTEX.xz; }
void fragment(){
	vec3 eye=mat3(INV_VIEW_MATRIX)*VIEW;
	float r=length(local);
	float lip=1.-smoothstep(2.92,3.52,r);
	vec3 c=shallows(local,.38*lip,.56+.39*lip,eye,.48,crest(local,water_time));
	float ripple=sin(r*15.-3.2*water_time+noise_at(local*3.));
	c+=.045*ripple;
	ALBEDO=c*c;
	EMISSION=c*vec3(.037,.133,.174);
	ROUGHNESS=1.;
}
